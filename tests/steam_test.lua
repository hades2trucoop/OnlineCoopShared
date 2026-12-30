local fork = files["game/guard.lua"] ~= nil
for name, text in pairs(files) do assert(load(text, name, "t", {})) end
local now, peers, queue, serial, loss, cut = 100, {}, {}, 0, 0, nil
local function run(env, name)
    return assert(load(files[name], "@"..name, "t", env))()
end
local function peer(slot)
    local env = {clock=function() return now end, slot=slot}
    for _, k in ipairs({"assert","type","next","pairs","ipairs","pcall","error","table","math","string","tonumber","tostring","select","coroutine","setmetatable","rawget"}) do env[k]=_G[k] end
    env.game=env
    local packets={}
    env.packets=packets
    local socket={gettime=env.clock}
    function socket.udp4()
        local sock={}
        function sock:settimeout() end
        function sock:setsockname(_, port) self.port=port==0 and 3000+slot or port return true end
        function sock:close() end
        function sock:receivefrom()
            if pollUdp then
                local data,src=pollUdp(slot)
                if not data then return nil,"timeout" end
                return data,"10.0.0."..src,src==1 and 27777 or 3000+src
            end
            local p=table.remove(packets,1)
            if not p then return nil,"timeout" end
            return p.data, "10.0.0."..p.src, p.port
        end
        function sock:sendto(data, ip, port)
            local dest=tonumber(ip:match("(%d+)$"))
            serial=serial+1
            if cut~=slot and dest~=cut and (serial*37)%100>=loss then
                local p={dest=dest,src=slot,port=self.port,data=data,time=now+0.02+(serial%3)*0.01}
                queue[#queue+1]=p
                if serial%7==0 then queue[#queue+1]=p end
            end
            return #data
        end
        return sock
    end
    local jump=0x74
    env.rom={socket=socket,memory={scan_pattern=function() return {is_null=function() return false end,add=function()
        return {get_byte=function() return jump end,patch_byte=function(_,v) return {apply=function() jump=v end} end} end} end}}
    env.config=run(env,"config.lua") env.config.HostAttacks=HOST_ATTACKS or false
    run(env,"net/codec.lua")
    run(env,"net/net.lua")
    env.MP_Net.init(socket,env.MP_Codec)
    local drain=env.MP_Net.drain
    env.received=0
    function env.MP_Net.drain()
        local inbox=drain()
        for _,item in ipairs(inbox) do
            if item.kind=="ev" and item.msg.e=="probe" then
                assert(item.msg.v==env.received+1)
                env.received=item.msg.v
            end
        end
        return inbox
    end
    if fork then run(env,"game/patterns.lua") run(env,"game/combat.lua") run(env,"game/guard.lua") if files["game/avatar.lua"] then if files["game/playerfx.lua"] then run(env,"game/playerfx.lua") end run(env,"game/avatar.lua") if files["game/pet.lua"] then run(env,"game/pet.lua") end if files["game/raised.lua"] then run(env,"game/raised.lua") end end end
    if files["game/party.lua"] then run(env,"game/party.lua") end for _,n in ipairs({"panel","together","effects","builds","gifts","stats","signal"}) do if files["game/"..n..".lua"] then run(env,"game/"..n..".lua") end end run(env,"game/sync.lua")
    assert(load([[
        GlobalVoiceLines={}
        function RandomFloat(lo,hi,r) if r then return lo+(hi-lo)*r:Random() end return hi/slot end
        function RandomInt(lo,hi,r) if r then return r:Random(lo,hi) end return lo+(slot-1)%(hi-lo+1) end
        function GetRandomValue(t,r) if t and #t>0 then return t[RandomInt(1,#t,r)] end end
        function StartEncounter(_,_,e) e.started=(e.started or 0)+1 end
        GetRandomArrayValue=GetRandomValue
        function DumbFireAttack(u,n)
            local d=GetWeaponAIData(u,n)
            local start=RandomFloat(d.DumbFireWakeUpDelayMin,d.DumbFireWakeUpDelayMax)
            wait()
            gust={start,RandomFloat(d.DumbFireIntervalMin,d.DumbFireIntervalMax)}
        end
        function IsEnemyWeaponEligible() return true end
        function IsEnemyWeaponForced() return false end
        function RemoveRandomValue(t,r) if t and #t>0 then return table.remove(t,RandomInt(1,#t,r)) end end
        function RemoveFirstValue(t) if t then return table.remove(t,1) end end
        function DeepCopyTable(t)
            if type(t)~="table" then return t end
            local b={} for k,v in pairs(t) do b[k]=DeepCopyTable(v) end return b
        end
        function GetIds() return {11,12,13,14,15} end
        function NumAlive() return 0 end
        function IsAIActive() return true end
        function IsLocationBlocked() return false end
        function GetCharmDuration() return 0 end
        function UnoccupySpawnPointOnDistance() end
        function AddToGroup() end
        ActiveEnemies={}
        spawned={}
        function SpawnUnit(a)
            spawned[#spawned+1]=a.Name..":"..tostring(a.DestinationId)
            local id=3000+#spawned
            pos[id]={X=slot*100+#spawned,Y=40}
            ActiveEnemies[id]={Name=a.Name}
            return id
        end
        function GetAngleBetween() return 65 end
        function IsGameStateEligible() return false end
        WeaponData, WeaponDataEnemies, ProjectileData = {}, {}, {}
        WeaponEffectData={}
        function OverwriteTableKeys(a,b) for k,v in pairs(b or {}) do a[k]=v end end
        function ShallowCopyTable(a) local b={} OverwriteTableKeys(b,a) return b end
        function IsEmpty(t) return not t or next(t)==nil end
        EnemyData={Guard={},Other={}}
        CurrentRun={Hero={ObjectId=1, Health=100, MaxHealth=100},CurrentRoom={Name="F_Combat08"},ProjectileRecord={}}
        MapState={}
        GameState={ProjectileRecord={}}
        shots, tasks, pos, animations, aiStarts = {}, {}, {}, {}, 0
        function thread(fn,...)
            local co=coroutine.create(fn)
            assert(coroutine.resume(co,...))
            if coroutine.status(co)=="suspended" then tasks[#tasks+1]=co end
        end
        function resumeTasks()
            for i=#tasks,1,-1 do
                local co=tasks[i]
                assert(coroutine.resume(co))
                if coroutine.status(co)=="dead" then table.remove(tasks,i) end
            end
        end
        function ExpireOnDelay() end
        function wait(duration)
            if (skyDelay and duration==3.2) or (gustDelay and duration==1) then
                local endAt=clock()+duration
                repeat coroutine.yield() until clock()>=endAt
            else coroutine.yield() end
        end
        local nextObject=1000
        function TableLength(t) return #t end
        function CalcOffset(a,d) return {X=math.cos(a)*d,Y=math.sin(a)*d} end
        function GetGameplayElapsedTimeMultiplier() return 1 end
        function GetBaseDataValue() return 200 end
        function StopSound() end
        function SpawnObstacle(a)
            nextObject=nextObject+1
            local src=pos[a.DestinationId] or {}
            pos[nextObject]={X=a.LocationX or src.X or 0,Y=a.LocationY or src.Y or 0,angle=0}
            return nextObject
        end
        function SetThingProperty() end
        function SetScale() end
        function SetColor() end
        function SetAlpha() end
        function CreateTextBox() end
        function ModifyTextBox() end
        function DestroyOnDelay(ids,delay)
            local at=clock()+(delay or 0)
            repeat wait() until clock()>=at
            pos[ids[1] ]=nil
        end
        function Destroy(a) pos[a.Id]=nil end
        function GetLocation(a) return pos[a.Id] end
        function GetAngle(a) return pos[a.Id].angle end
        function SetAngle(a) pos[a.Id].angle=a.Angle end
        function Teleport(a) pos[a.Id].X,pos[a.Id].Y=a.OffsetX,a.OffsetY end
        function GetDistance(a) return math.abs(pos[a.Id].X-pos[a.DestinationId].X) end
        function SetAnimation(a) animations[#animations+1]=a.Name end
        function CreateProjectileFromUnit(a)
            if a.Name=="PolyphemusLeapKnockback" then
                a.mark=assert(pos[a.DestinationId])
                assert(a.mark.X and a.mark.Y)
            end
            if a.Name=="ChronosRipple" then
                a.mark=assert(pos[a.DestinationId])
                assert(MapState.Reticles[a.DestinationId]=="ChronosRiftInteriorIn")
            end
            shots[#shots+1]=a return #shots end
        function IsCharmed() return false end
        function rescueFixture()
            local hero=CurrentRun.Hero
            hero.HeroTraitValuesCache={}
            hero.MaxMana=100
            hero.LastStands={}
            hero.Health=0
            CurrentRun.CurrentRoom.LastStandsUsed={}
            ActiveScreens,SessionMapState,WeaponSets,FrameState={},{},{},{}
        end
        function CancelFishing() end
        function ToggleCombatControl() end
        function HasHeroTraitValue() return false end
        function SetPlayerInvulnerable() end
        function ClearEffect() end
        function RunWeaponMethod() end
        function ExpireProjectiles() end
        function ConcatTableValues() return {} end
        function PlayerLastStandPresentationStart() end
        function PlayerLastStandPresentationEnd() end
        function round(x) return math.floor(x+0.5) end
        function IsHealthHidden() return false end
        function PlayerLastStandHealingPresentation() end
        function Heal(u,a) u.Health=u.Health+a.HealAmount end
        function ManaDelta() end
        function PlayerLastStandManaGainText() end
        function CallFunctionName() end
        function GetHeroTraitValues() return {} end
        function LowHealthBonusBuffStatePresentation() end
        function SetPlayerUnDarkside() end
        function SetPlayerVulnerable() end
        function SetUnitInvulnerable(u) u.InvulnerableFlags={transition=true} end
        function SetThreadWait() end
        function notifyExistingWaiters() end
        function killTaggedThreads() end
        function Halt() halts=(halts or 0)+1 end
        function CanAttack() return true end
        function GetTotalHeroTraitValue(name)
            if name=="LastStandHealFraction" then return 0 end
            return 1
        end
        function DoWeaponScreenshake() end
        function DoWeaponSounds() end
        function ApplyForce() end
        function AIWait(duration) if duration and duration>0 then coroutine.yield(duration) end end
        function OnAnyLoad() end
        function SetupAI() aiStarts=aiStarts+1 end
        function SetupUnit() end
        function CheckPlayerOnFirePowers() return 42 end
        function HeroHasTrait() return false end
        function HasEffect() return false end
        function GetExistingAnimationPriority() return 0 end
        function Stop() end
        function Track() end
        function StopTracking() end
        function EndPreAttackFx() end
        function CreateAnimation() return 44 end
        function PlaySound() return 101 end
        function Shake() end
        function Flash() end
        function AngleTowardTarget() end
        function Attach(a) attachedTo=a.DestinationId end
        function StopAnimation() end
        Color={White={}}
        function CalcEnemyWait(u,d) return d or 0 end
        function DamageEnemy(u,a) u.Health=u.Health-a.DamageAmount end
        function Kill(u) u.IsDead=true end
        -- Same rule as the game: the room's list wins on a save with no finished run.
        function IsBossDifficultyShrineUpgradeActive(source,args)
            args=args or {}
            local v=args.UseShrineUpgradesCache and CurrentRun.ShrineUpgradesCache or GameState.ShrineUpgrades
            return (v.BossDifficultyShrineUpgrade or 0)>=CurrentRun.EnteredBiomes
        end
        function OrbitId() end
        function SetTraitsOnLoot(loot)
            local forced=CurrentRun.CurrentRoom.ForceLootTableFirstRun
            loot.UpgradeOptions=forced or loot.own
            return loot.Name
        end
        function CreateHealthBar() end
        function UpdateHealthBar() end
        modutil={mod={Path={Wrap=function(name,wrap)
            local base=game[name]
            game[name]=function(...) return wrap(base,...) end
        end}}}
        function prime()
            local s=MP_Sync
            s.installHooks()
            s.route.runId="test"
            s.onStartRoom(CurrentRun.CurrentRoom)
            pos[1]={X=400,Y=0,angle=0}
            unit={Name="Guard",ObjectId=100+slot,MaxHealth=100,Health=100,ActivationFinished=true,
                StopAnimationsOnHitStun={},ExpireProjectileIdsOnHitStun={},MPSpawnKey="wave.1",MPWave=true,WeaponName="GuardMelee"}
            pos[unit.ObjectId]={X=5*slot,Y=1,angle=40}
            SetupUnit(unit)
            SetupAI(unit)
            data=GetWeaponAIData(unit)
        end
    ]],"@fixture","t",env))()
    for _,name in ipairs({"projectileP","projectileI","HandleSpawnerBurst","ProcessAttackSlots","ClearLootDrops","HandleHazardSpawns","HandleTrapChain","weapon","LightRanged","Hecate","Chronos","Scylla","Siren","InfestedCerberus","Polyphemus","Eris","Prometheus","TyphonTail","TyphonHead","SelectWeapon","ReachedAIStageEnd","DoAttack","AIFireWeapon","HasLastStand","CheckLastStand","PlayerLastStandHeal","AIHealthThresholdReached","GetTargetId","GetWeaponAIData","DoWeaponFire","ProcessFireProjecile","AIFireProjectile"}) do run(env,name) end
    local more={} for name in pairs(files) do if name:sub(1,2)=="x_" then more[#more+1]=name end end
    table.sort(more)
    for _,name in ipairs(more) do run(env,name) end
    return env
end
local function advance(n, combat)
    for i=1,n do
        now=now+0.02
        for j=#queue,1,-1 do
            local p=queue[j]
            if p.time<=now then
                local inbox=peers[p.dest].packets
                if sendUdp then sendUdp(p.src,p.dest,p.data) else inbox[#inbox+1]=p end
                table.remove(queue,j)
            end
        end
        for _,p in ipairs(peers) do
            p.MP_Net.pump()
            p.MP_Sync.processInbox()
            if combat and fork then p.MP_Guard.tick() end
            p.resumeTasks()
            assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | "))
        end
    end
end
for _,count in ipairs({2,3,4}) do
    queue,peers,loss={}, {}, 0
    for i=1,count do
        local p=peer(i)
        peers[i]=p
        local steamID=string.rep("0",16)..i
        local state=i~=1 and "invite" or nil
        local closed,left=false,false
        p.config.PlayerName="P"..i
        function p.require(module)
          assert(module=="CoopSteam")
          return function(cmd,id,data)
            if cmd=="poll" then local ev=state;state=nil;return ev,string.rep("0",16).."1"
            elseif cmd=="host" then assert(i==1)
             -- the bridge still sits in the lobby from before the scripts were reloaded
             if not closed and not left then left=true;return "Wait for the previous Steam lobby to close" end
             closed=false;state="host";return "ok"
            elseif cmd=="join" then assert(i~=1);state="guest";return "ok"
            elseif cmd=="send" then
             assert(not closed and type(id)=="string" and #id==17)
             local dest=tonumber(id:sub(-1))
             serial=serial+1
             if cut~=i and dest~=cut and (serial*37)%100>=loss then
               local q={dest=dest,src=i,port=27777,data=data,time=now+0.02+(serial%3)*0.01}
               queue[#queue+1]=q
               if serial%7==0 then queue[#queue+1]=q end
             end
             return "ok"
            elseif cmd=="receive" then
             local q=table.remove(p.packets,1)
             if q then return q.data,string.rep("0",16)..q.src end
            elseif cmd=="close" then closed=true
            elseif cmd=="menu" then return nil
            else error(cmd) end
          end
        end
        run(p,"net/steam.lua")
        if i==1 then
            p.MP_Net.partyBlock=function() return "Dream blocked" end
            p.MP_Net.steam.start("host")
            assert(not p.MP_Net.steam.pending and closed and p.MP_Net.status=="Dream blocked")
            closed=false p.MP_Net.partyBlock=nil
        end
        if i==1 then p.MP_Net.steam.start("host");assert(p.MP_Net.steam.pending and left and not closed,"old lobby kept") end
        advance(60)
        assert(p.MP_Net.viaSteam,p.MP_Net.status)
        advance(25)
    end
    local h,g=peers[1],peers[2]
    for i,p in ipairs(peers) do
        assert(p.MP_Net.count()==count)
        p.MP_Net.sendState({x=10*i,y=0,hp=100,m="F_Combat08",fr="test",ir=true,dp=1})
    end
    advance(12)
    for _,p in ipairs(peers) do
        p.prime()
        assert(p.unit.Health==100+75*(count-1),p.unit.Health)
    end
    advance(15,true)
    h.MP_Sync.ghosts[2]={id=22,x=10,y=0}
    h.pos[22]={X=10,Y=0}
    h.MP_Sync.remote[2].t=now
    local id=h.GetTargetId(h.unit,h.data)
    assert(id==(fork and 22 or 1),id)
    if fork then
        h.MP_Sync.remote[2].dead=true
        assert(h.GetTargetId(h.unit,h.data)==1)
        h.MP_Sync.remote[2].dead=false
        assert(h.GetTargetId(h.unit,{UseTargetId=33})==33)
        assert(h.CheckPlayerOnFirePowers({OwnerTable=h.CurrentRun.Hero,name="WeaponCast"})==42)
        assert(h.MP_Guard.activeAction()=="cast")
    end
    h.data.TargetId=id
    local attack=coroutine.create(h.DoAttack)
    local ok,delay=coroutine.resume(attack,h.unit,h.data)
    while coroutine.status(attack)=="suspended" do
        advance(math.max(1,math.floor((delay or 0)*50+0.5)),true)
        ok,delay=coroutine.resume(attack)
    end
    assert(ok,delay)
    advance(15,true)
    for i,p in ipairs(peers) do
        assert(#p.shots==((fork or i==1) and 1 or 0), "shots "..i.." "..#p.shots)
        if fork then
            assert(p.shots[1].Angle==40 and p.shots[1].Name=="GuardMelee")
            if i==2 then assert(p.shots[1].DestinationId==1,"wrong player targeted") end
            if i>2 then assert(p.shots[1].DestinationId~=1,"strike redirected to bystander") end
            assert(p.pos[p.unit.ObjectId].X==5)
        end
    end
    g.DamageEnemy(g.unit,{DamageAmount=12,AttackerTable=g.CurrentRun.Hero})
    advance(25,true)
    for _,p in ipairs(peers) do assert(p.unit.Health==100+75*(count-1)-12,p.unit.Health) end
    if fork then
        assert(g.aiStarts==0)
        for _,p in ipairs(peers) do
            p.SessionMapState={SpawnPointsUsed={}}
            p.EnemyData.Mine={Name="Mine"}
            p.EnemyData.Add={Name="Add"}
            local room=p.CurrentRun.CurrentRoom
            room.HazardData={ObstacleName="Mine",SpawnsPerBurstMin=2,SpawnsPerBurstMax=4}
            room.Encounter={InProgress=true}
            p.thread(p.HandleHazardSpawns,room,room.Encounter)
            p.thread(p.HandleSpawnerBurst,p.unit,{WeaponName="Burst",SpawnerOptions={"Mine","Add"},
                MaxActiveSpawns=5,SpawnsPerBurstMin=3,SpawnsPerBurstMax=5,SpawnRateMin=0.1,SpawnRateMax=0.5})
        end
        advance(22,true)
        for i,p in ipairs(peers) do
            p.CurrentRun.CurrentRoom.Encounter.Completed=true
            assert(#p.spawned>=12)
            assert(table.concat(p.spawned,"|")==table.concat(h.spawned,"|"),"hazard or summon mismatch")
            assert(p.RandomInt(1,10)==i,"leaked RNG")
        end
        advance(8,true)
        for _,p in ipairs(peers) do
            for i=1,#p.spawned do
                local keys=p.MP_Sync.room.summonKeys
                local entry=keys[3000+i]
                assert(entry and entry.key==h.MP_Sync.room.summonKeys[3000+i].key,"unstable burst key")
                assert(p.pos[3000+i].X==100+i,"spawn position mismatch "..i.." slot "..p.slot)
            end
        end
        local burstStart=#h.spawned
        for i,p in ipairs(peers) do
            p.NumAlive=function() return i==1 and 2 or 0 end
            p.unit.IsBoss=true
            p.thread(p.HandleSpawnerBurst,p.unit,{WeaponName="BossBurst",SpawnerOptions={"Mine","Add"},
                MaxActiveSpawns=5,SpawnsPerBurstMin=5,SpawnsPerBurstMax=5,SpawnRateMin=0.1,SpawnRateMax=0.5})
        end
        advance(30,true)
        for i,p in ipairs(peers) do
            assert(#p.spawned==burstStart+3,"wrong host cap "..#p.spawned.." start "..burstStart)
            assert(table.concat(p.spawned,"|")==table.concat(h.spawned,"|"),"boss option mismatch")
            p.unit.IsBoss=nil
            p.NumAlive=function() return 0 end
        end
        for caseIndex,spec in ipairs({{"LightRanged","LightRangedBolt"},{"Hecate","HecatePolymorph"},{"Chronos","ChronosDefense"},
            {"Scylla","ScyllaWhip"},{"InfestedCerberus","InfestedCerberusPoundL"},
            {"Polyphemus","PolyphemusKick"},{"Polyphemus","PolyphemusLeapKnockback"},{"Eris","ErisSpray"},{"Prometheus","PrometheusKick_Light"},
            {"TyphonHead","TyphonHeadTongueSlamA"}}) do
            for i,p in ipairs(peers) do
                local unit={Name=spec[1], ObjectId=600+10*caseIndex+i, MaxHealth=500, Health=500,
                    IsBoss=caseIndex>1, ActivationFinished=true,WeaponName=spec[2],ExpireProjectileIdsOnHitStun={}}
                p.EnemyData[spec[1]]={}
                p.pos[unit.ObjectId]={X=i*35,Y=15,angle=22}
                p.SetupUnit(unit)
                p.caseUnit=unit
                p.attackData=p.GetWeaponAIData(unit,spec[2])
                p.attackData.TargetId=1
                if spec[2]=="PolyphemusLeapKnockback" then
                    p.attackData.TargetId=12346
                    p.pos[12346]={}
                end
                if spec[1]=="Scylla" then p.attackData.ProjectileName="ScyllaWhip" end
                if spec[1]=="TyphonHead" then
                    p.attackData.ProjectileName="TyphonHeadTongueSlam"
                    p.attackData.TargetId=12345
                    p.pos[12345]={X=210,Y=120}
                end
                p.before=#p.shots
            end
            local pulse=spec[2]=="PolyphemusLeapKnockback"
            h.MP_Combat.begin(h.caseUnit,pulse and h.GetWeaponAIData(h.caseUnit,"PolyphemusLeap") or h.attackData)
            advance(35,true)
            assert(h.MP_Combat.direct(h.attackData),spec[2])
            for i=2,count do
                local p=peers[i]
                assert(p.caseUnit.RemoteAttack==1,spec[1])
                assert(math.abs(p.pos[p.caseUnit.ObjectId].X-35)<=1.01)
                p.AIFireProjectile(p.caseUnit,p.attackData,{Angle=15})
                assert(#p.shots==p.before,"duplicate local projectile")
            end
            local angles=pulse and {10,20,30,40,50,60,70} or {25,45,65}
            for i,angle in ipairs(angles) do
                if pulse then
                    h.pos[12346]=i<=4 and {X=111,Y=88} or {}
                    advance(6,true)
                end
                h.AIFireProjectile(h.caseUnit,h.attackData,{Angle=angle})
            end
            advance(20,true)
            h.caseAngle=h.shots[#h.shots].Angle
            for _,p in ipairs(peers) do
                if pulse then
                    for i=1,7 do
                        local t=p.shots[p.before+i].mark
                        assert(t.X==(i<=4 and 111 or 35) and t.Y==(i<=4 and 88 or 15),"incorrect leap center")
                    end
                end
                assert(#p.shots==p.before+#angles,spec[1].." projectile count "..#p.shots)
                assert(p.shots[#p.shots].Angle==h.caseAngle,spec[1].." angle")
                if pulse and p~=h then
                    local u=p.caseUnit
                    local pose=u.CombatPose
                    p.pos[12346]={X=35,Y=15}
                    pose.attack=u.RemoteAttack+1
                    p.AIFireProjectile(u,p.attackData,{Angle=30})
                    assert(#p.shots==p.before+7,"leap leaked between pose and wind")
                    pose.attack=u.RemoteAttack
                    u.InTransition=true
                    p.AIFireProjectile(u,p.attackData,{Angle=30})
                    assert(#p.shots==p.before+7,"leap leaked during transition")
                    u.InTransition=nil
                    u.CombatHostAt=now-1
                    p.AIFireProjectile(u,p.attackData,{Angle=30})
                    assert(#p.shots==p.before+8,"leap fallback lost")
                end
                if spec[1]=="Eris" and p~=h then
                    local u=p.caseUnit
                    local pose=u.CombatPose
                    pose.w="ErisGrenadeCluster01"
                    pose.attack=u.RemoteAttack+1
                    p.AIFireProjectile(u,p.attackData,{Angle=30})
                    assert(#p.shots==p.before+3,"guest spray leaked over grenades")
                    local spread=p.GetWeaponAIData(u,"ErisSpreadFire")
                    spread.TargetId=1
                    for tick=1,6 do
                        for index=1,#spread.AttackSlots do
                            spread.MPSlot=index
                            p.AIFireProjectile(u,spread,{Angle=30})
                        end
                    end
                    assert(#p.shots==p.before+3,"guest spread leaked over grenades")
                    u.CombatHostAt=now-1
                    p.AIFireProjectile(u,p.attackData,{Angle=30})
                    assert(#p.shots==p.before+4,"local fallback lost after silence")
                end
                if spec[1]=="Prometheus" and p~=h then
                    local u=p.caseUnit
                    local pillar=p.GetWeaponAIData(u,"PrometheusCastLine_P1") -- P3 inherits this projectile
                    pillar.TargetId=1
                    local oldHp,oldTime=u.Health,u.CombatHostAt
                    u.Health,u.CombatHostAt=1,now-2
                    assert(p.MP_Combat.direct(pillar),"unsupported pillar")
                    assert(p.MP_Combat.shot(u,pillar,{Angle=30})==true,"stray delayed pillar at remote health floor")
                    u.CombatHostAt=now-12
                    assert(not p.MP_Combat.shot(u,pillar,{Angle=30}),"pillar fallback lost")
                    u.Health,u.CombatHostAt=oldHp,oldTime
                    local upper=p.GetWeaponAIData(u,"PrometheusUppercut_Heavy")
                    upper.TargetId=1
                    u.CombatPose.w="PrometheusKick_P1"
                    p.thread(p.ProcessAttackSlots,u,upper)
                end
            end
            if spec[1]=="Prometheus" then
                advance(18,true)
                for _,p in ipairs(peers) do
                    assert(#p.shots==p.before+3,"late local uppercut "..p.slot.." "..#p.shots.." "..p.shots[#p.shots].Name.." "..tostring(p.caseUnit.WarnWeapon))
                    local u=p.caseUnit
                    p.MapState.Reticles={}
                    p.sky=p.GetWeaponAIData(u,"PrometheusCastCircle_P1")
                    p.sky.TargetId=1
                    u.WeaponName=p.sky.WeaponName
                    assert(p.MP_Combat.direct(p.sky))
                end
                h.MP_Combat.begin(h.caseUnit,h.sky)
                advance(22,true)
                for i,p in ipairs(peers) do
                    if i>1 then
                        p.savedGhost=p.MP_Sync.ghosts[1]
                        p.MP_Sync.ghosts[1]={id=922,x=10,y=0}
                        p.pos[922]={X=10,Y=0,angle=0}
                        p.MP_Sync.remote[1].t=now
                    end
                    p.skyDelay=true
                    p.thread(p.AIFireProjectile,p.caseUnit,p.sky)
                end
                advance(20,true)
                for _,p in ipairs(peers) do
                    assert(#p.shots==p.before+3 and p.attachedTo,"missing tracked warning "..p.slot.." "..tostring(p.attachedTo).." "..#p.shots.." "..tostring(p.caseUnit.LastShot).." "..tostring(p.ProjectileData.PrometheusSkyCast.AttachToTarget))
                end
                advance(170,true)
                for _,p in ipairs(peers) do
                    p.skyDelay=false
                    if p~=h then p.MP_Sync.ghosts[1]=p.savedGhost end
                    assert(#p.shots==p.before+4 and p.shots[#p.shots].Name=="PrometheusSkyCast","tracking attack missing or doubled")
                    assert(next(p.MapState.Reticles)==nil)
                end
            end
            for _,p in ipairs(peers) do
                p.caseUnit.IsDead=true
                p.shots={p.shots[1]}
            end
        end
        for i,p in ipairs(peers) do
            p.MapState.Reticles={}
            p.EnemyData.Chronos={}
            local u={Name="Chronos",ObjectId=470+i,AIStageActive=1,IsBoss=true,MaxHealth=500,Health=500,ActivationFinished=true,WeaponName="ChronosSwingRight"}
            p.pos[u.ObjectId]={X=i*20,Y=55,angle=30}
            p.SetupUnit(u)
            p.clockBoss=u
            p.clockAttack=p.GetWeaponAIData(u,u.WeaponName)
            p.clockAttack.TargetId=1
            p.shotsBefore=#p.shots
        end
        local released=false
        g.clockBoss.InTransition=true
        h.thread(function() h.MP_Combat.awaitStage(h.clockBoss) released=true end)
        advance(230,true)
        assert(not released,"first attack ignored a guest still in dialogue after 4.6 seconds")
        g.clockBoss.InTransition=false
        advance(10,true)
        assert(released,"ready players did not release the first attack")
        do
            local u=g.clockBoss
            local old=u.FrameReceived
            u.HostPose={guard=true}
            g.MP_Combat.receive(1,{rk=u.MPReg,key=u.CombatKey,n=u.Name,boss=true,e="pose",seq=999999,attack=0,y=1,a=0})
            assert(u.FrameReceived==old and u.CombatPose and u.HostPose.guard,"invalid pose or guard collision")
        end
        local guestReleased=false
        g.MP_Sync.remote[1].t=now
        g.thread(function() g.MP_Combat.awaitStage(g.clockBoss) guestReleased=true end)
        advance(8,true)
        assert(not guestReleased,"guest started before warning")
        h.MP_Combat.begin(h.clockBoss,h.clockAttack)
        advance(25,true)
        assert(guestReleased,"host warning did not release guest")
        for _,p in ipairs(peers) do p.thread(p.ProcessAttackSlots,p.clockBoss,p.clockAttack) end
        advance(60,true)
        for _,p in ipairs(peers) do
            assert(#p.shots==p.shotsBefore+9,"Chronos projectile count "..(#p.shots-p.shotsBefore).." slot "..p.slot.." last="..tostring(p.clockBoss.LastShot).." attack="..tostring(p.clockBoss.RemoteAttack))
            assert(next(p.MapState.Reticles)==nil,"orphan reticle")
            -- Independently fused shots can complete in reverse order when
            -- multiple packets are drained on one tick. Require a bijection.
            local used={}
            for j=2,9 do
                local a=h.shots[h.shotsBefore+j].mark
                local found
                for k=2,9 do
                    local b=p.shots[p.shotsBefore+k].mark
                    if not used[k] and math.abs(a.X-b.X)<0.01 and math.abs(a.Y-b.Y)<0.01 then
                        used[k],found=true,true
                        break
                    end
                end
                assert(found,"clock pattern mismatch")
            end
        end
        for _,p in ipairs(peers) do
            p.rush=p.GetWeaponAIData(p.clockBoss,"ChronosRush")
            p.rush.TargetId=1
            p.ripple=p.GetWeaponAIData(p.clockBoss,"ChronosRushRipple")
            p.ripple.TargetId=1
            p.clockBoss.WeaponName="ChronosRush"
            p.shotsBefore=#p.shots
        end
        h.MP_Combat.begin(h.clockBoss,h.rush)
        advance(22,true)
        for _,p in ipairs(peers) do p.thread(p.ProcessAttackSlots,p.clockBoss,p.ripple) end
        advance(40,true)
        for _,p in ipairs(peers) do
            assert(#p.shots==p.shotsBefore+5,"child volley count "..(#p.shots-p.shotsBefore))
            assert(p.shots[#p.shots].Name=="ChronosRushRipple")
            assert(next(p.MapState.Reticles)==nil)
        end
        h.clockBoss.AIStageActive=2
        for i=2,count do
            peers[i].clockBoss.InTransition=true
            peers[i].clockBoss.AIStageActive=1
        end
        h.MP_Combat.begin(h.clockBoss,h.rush)
        advance(8,true)
        for i=2,count do
            local u=peers[i].clockBoss
            assert(u.NextWind and u.RemoteAttack==2,"future stage fired early")
            u.InTransition=false
            u.AIStageActive=2
        end
        advance(2,true)
        for i=2,count do
            local u=peers[i].clockBoss
            assert(not u.NextWind and u.RemoteAttack==3,"stage wind lost")
        end
        h.clockBoss.AIStageActive=3
        released=false
        h.thread(function() h.MP_Combat.awaitStage(h.clockBoss) released=true end)
        h.MP_Combat.begin(h.clockBoss,h.rush)
        advance(50,true)
        assert(not released)
        advance(80,true)
        assert(released,"stage deadline did not release a missing peer")
        do -- a fallen teammate must not hold up the boss
            local saved={}
            for i=2,count do
                local r=h.MP_Sync.remote[i] or {}
                h.MP_Sync.remote[i]=r
                saved[i]=r.dead
                r.dead=true
            end
            local peersReady=h.clockBoss.StagePeers
            h.clockBoss.StagePeers,h.clockBoss.PacedStage=nil,nil
            released=false
            h.thread(function() h.MP_Combat.awaitStage(h.clockBoss) released=true end)
            assert(released,"boss waited for fallen players")
            for i=2,count do h.MP_Sync.remote[i].dead=saved[i] end
            h.clockBoss.StagePeers=peersReady
        end
        for i,p in ipairs(peers) do
            if i>1 then assert(not p.clockBoss.NextWind and p.clockBoss.RemoteAttack==3,"expired wind") end
            p.clockBoss.IsDead=true
            p.shots={p.shots[1]}
        end
        local bad={rk=g.unit.MPReg,sk=g.unit.MPSpawnKey,seq=999,attack=2,phase="strike",x=44,y=22,a=50}
        g.MP_Guard.receive(3,bad,true)
        assert(g.unit.LastPose<999)
        g.MP_Guard.receive(1,bad,true)
        assert(#g.shots==1,"late unwarned attack")
        for _,p in ipairs(peers) do
            p.EnemyData.Hecate={}
            p.boss={ObjectId=500,Name="Hecate",MaxHealth=1000,Health=1000,ActivationFinished=true,
                    AIEndHealthThreshold=0.66,IsBoss=true}
            p.SetupUnit(p.boss)
            p.ObstacleData={FieldsRewardCage={LegalEncounters={"Example"}}}
            p.EncounterData={Example={Name="Example"}}
            p.SetupEncounter=function(copy) return {Name=copy.Name,SpawnWaves={{Spawns={}}}} end
            p.nextRoom={Name="H_Combat02"}
            p.MP_Sync.leavingDoor={d=2,door={Room=p.nextRoom}}
            p.MP_Sync.hostRoute.runId="test"
            p.cageArgs={LegalEncounters=p.ObstacleData.FieldsRewardCage.LegalEncounters}
        end
        do
            local r,hr=g.CurrentRun.CurrentRoom,g.MP_Sync.hostRoute
            local name,doors,exits=r.Name,g.MapState.OfferedExitDoors,hr.exits
            local back={Name="Return",ReadyToUse=true,Room={Name="N_Hub"}}
            local side={Name="Side",ReadyToUse=true,Room={Name="N_Sub05"}}
            r.Name="N_Combat10"
            g.MapState.OfferedExitDoors={[9]=side,[10]=back}
            hr.exits={[1]={id=9,dn="Side"}}
            assert(g.MP_Sync.ephyraExit(back)==side,"consumed hub return door")
            side.InUse=true
            assert(g.MP_Sync.ephyraExit(back)==back)
            r.Name,g.MapState.OfferedExitDoors,hr.exits=name,doors,exits
        end
        g.boss.InTransition=true
        g.boss.InvulnerableFlags={intro=true}
        h.boss.Health=h.boss.MaxHealth*0.66
        h.AIHealthThresholdReached(h.boss)
        advance(8,true)
        assert(g.boss.PendingThreshold and not g.boss.ReachedAIStageEnd,"early phase lost")
        g.boss.InTransition=false
        advance(3,true)
        assert(not g.boss.ReachedAIStageEnd,"ignored invulnerability")
        g.boss.InvulnerableFlags=nil
        local function roll() return {Name="Example",SpawnWaves={{Spawns={{Name="Guard",TotalCount=3}}}}} end
        local first=h.MP_Sync.chooseEncounter(roll,h.CurrentRun,h.nextRoom,h.cageArgs)
        local second=h.MP_Sync.chooseEncounter(roll,h.CurrentRun,h.nextRoom,h.cageArgs)
        advance(20,true)
        for i=2,count do
            local p=peers[i]
            assert(p.boss.ReachedAIStageEnd and p.halts==1 and p.boss.Health==math.floor(p.boss.MaxHealth*0.66))
            local function unexpected() error("unexpected cage roll") end
            local a=p.MP_Sync.chooseEncounter(unexpected,p.CurrentRun,p.nextRoom,p.cageArgs)
            local b=p.MP_Sync.chooseEncounter(unexpected,p.CurrentRun,p.nextRoom,p.cageArgs)
            assert(a.MPHost.key==first.MPHost.key and b.MPHost.key==second.MPHost.key)
            assert(a.SpawnWaves[1].Spawns[1].TotalCount==3)
            local _,k1=p.MP_Sync.spawnSeed("spawn",a,{Name="Guard"})
            local _,k2=p.MP_Sync.spawnSeed("spawn",b,{Name="Guard"})
            assert(k1~=k2)
        end
        do
            local u=g.boss
            u.ReachedAIStageEnd=nil
            u.InvulnerableFlags=nil
            u.AIStageActive=2
            local phase={n=u.Name,rk=u.MPReg,th=0.66,ai=1}
            g.MP_Sync.applyPhase(phase)
            assert(not u.ReachedAIStageEnd,"stale stage advanced boss")
            phase.ai=2
            g.MP_Sync.applyPhase(phase)
            assert(u.ReachedAIStageEnd and g.halts==2,"second stage reused threshold")
            g.MP_Sync.applyPhase(phase)
            assert(g.halts==2)
            -- a wait begun after that is ended as well, until the next stage has begun
            local prods,old=0,g.SetThreadWait
            g.SetThreadWait=function() prods=prods+1 end u.AIThreadName="EnemyAI"
            advance(30,true) assert(prods>=5,"stood through the stage change "..prods)
            u.InTransition=true advance(10,true) prods=0 advance(30,true) assert(prods==0,"hurried the next stage too")
            u.InTransition=false g.SetThreadWait=old
        end
        do
            local results={}
            for i,p in ipairs(peers) do
                local u={Name="TyphonTail",MPReg=p.MP_Sync.room.key,CombatKey="TyphonTail:1",
                    WeaponOptions={"TyphonCannon_Right","TyphonCannon_Left"}}
                local seq={}
                for j=1,12 do seq[j]=p.SelectWeapon(u) end
                results[i]=table.concat(seq,"|")
                assert(#seq==12 and results[i]==results[1],"tail cannon side diverged")
            end
        end
        do -- Eris: whatever a friend's game would have picked, she does what the host's did
            local seqs={}
            for i,p in ipairs(peers) do
                local u={Name="Eris",IsBoss=true,ObjectId=7700+i,MPReg=p.MP_Sync.room.key,CombatKey="Eris:9",Health=100,MaxHealth=100,
                    ActivationFinished=true,WeaponHistory={},CurrentPhase=1,AIStageActive=1,CombatHostAt=1e12,
                    WeaponOptions=i==1 and {"ErisFlyUp","ErisDash"} or {"ErisSpray","ErisReloadJam"}}
                local seq={}
                seqs[i]=seq
                p.hadAttacks,p.config.HostAttacks=p.config.HostAttacks,true
                p.eligible=p.IsEnemyWeaponEligible p.IsEnemyWeaponEligible=function() return true end
                if i>1 then p.thread(function() while #seq<8 do seq[#seq+1]=p.SelectWeapon(u) end end) end
            end
            advance(60,true)
            assert(#seqs[2]==0,"she started before the host's")
            local u={Name="Eris",IsBoss=true,ObjectId=7701,MPReg=h.MP_Sync.room.key,CombatKey="Eris:9",WeaponHistory={},CurrentPhase=1,AIStageActive=1,
                WeaponOptions={"ErisFlyUp","ErisDash"}}
            for j=1,8 do
                seqs[1][j]=h.SelectWeapon(u)
                advance(12,true)
                for i=2,count do assert(seqs[i][j]==seqs[1][j],"her attack "..j.." differs: "..tostring(seqs[i][j])) end
            end
            -- a friend who fell behind does them all, in order, but hurries
            local g2=peers[2]
            local function go(n) for _=1,n do advance(1,true) g2.MP_Patterns.hurry() end end
            local w={Name="Eris",IsBoss=true,ObjectId=7750,MPReg=g2.MP_Sync.room.key,CombatKey="Eris:9",Health=100,MaxHealth=100,WeaponHistory={},
                CurrentPhase=1,AIStageActive=1,CombatHostAt=1e12,ActivationFinished=true,WeaponOptions={"ErisSpray"},AIThreadName="ErisAI",WeaponName="ErisSpray"}
            table.insert(g2.MP_Sync.room.units,w)
            local prods,old=0,g2.SetThreadWait g2.SetThreadWait=function(n) if n=="ErisAI" then prods=prods+1 end end
            for _,n in ipairs({"ErisDash","ErisFlyUp"}) do u.WeaponOptions={n} h.SelectWeapon(u) end
            go(5,true) assert(prods==0,"no time given") go(25,true) assert(prods>3,"didn't hurry "..prods)
            w.WeaponName="PrometheusMemory_P3_Outro" prods=0 go(10,true) assert(prods==0,"cut its own fire paths short")
            assert(g2.SelectWeapon(w)=="ErisDash" and g2.SelectWeapon(w)=="ErisFlyUp","order lost")
            prods=0 go(20,true) assert(prods==0,"hurried without need")
            -- orders of the stage before that were never taken don't hold up the next one (Prometheus' fire paths)
            for _,n in ipairs({"ErisDash","ErisReload"}) do u.WeaponOptions={n} h.SelectWeapon(u) end
            u.AIStageActive,w.AIStageActive=2,2 u.WeaponOptions={"ErisFlyUp"} h.SelectWeapon(u) go(12,true)
            assert(g2.SelectWeapon(w)=="ErisFlyUp","waited for the old stage's attacks")
            -- begun by itself before the order came: not done twice
            w.InTransition=true w.WeaponOptions={"ErisSpray"} assert(g2.SelectWeapon(w)=="ErisSpray") w.InTransition=nil
            for _,n in ipairs({"ErisSpray","ErisDash"}) do u.WeaponOptions={n} h.SelectWeapon(u) end go(12)
            assert(g2.SelectWeapon(w)=="ErisDash","did its first attack twice")
            -- through with a stage change a moment before the host's: waits for his first word, but not for long
            do
                local hir=g2.MP_Sync.hostInRoom g2.MP_Sync.hostInRoom=function() return true end
                local clk=g2.rom.socket.gettime
                w.CombatHostAt=clk()-3 w.WeaponOptions={"ErisSpray"} local got
                g2.thread(function() got=g2.SelectWeapon(w) end)
                advance(20,true) assert(not got,"went ahead of the host after a stage change")
                u.WeaponOptions={"ErisDash"} h.SelectWeapon(u) advance(12,true) assert(got=="ErisDash","first word missed "..tostring(got))
                got=nil g2.thread(function() got=g2.SelectWeapon(w) end) advance(120,true) assert(got=="ErisSpray","stood still without the host "..tostring(got))
                w.CombatHostAt=1e12 g2.MP_Sync.hostInRoom=hir w.MPOwn=nil
            end
            -- stuck in a stage the host's boss left long ago (Prometheus, untouchable for good): freed after three seconds
            do
                local got,oldPhase,oldV=nil,g2.MP_Sync.applyPhase,g2.SetUnitVulnerable
                g2.MP_Sync.applyPhase=function(m) got=m end g2.SetUnitVulnerable=function(x,f) x.InvulnerableFlags[f]=nil end
                w.AIStageActive,w.AIEndHealthThreshold,w.InvulnerableFlags,w.CombatPose=2,0.66,{PrometheusForesight=true},{ai=3}
                go(100,true) assert(not got and w.InvulnerableFlags.PrometheusForesight,"freed too early")
                go(80,true) assert(got and got.th==0.66 and got.ai==2 and not next(w.InvulnerableFlags),"still stuck")
                got=nil w.CombatPose.ai=2 go(200,true) assert(not got,"pushed on without need")
                w.CombatPose,w.InvulnerableFlags,w.AIEndHealthThreshold=nil,nil,nil
                g2.MP_Sync.applyPhase,g2.SetUnitVulnerable=oldPhase,oldV
            end
            -- what startles him is told to the host, whose boss decides
            do
                h.MP_Sync.room.combatUnits["Eris:9"]=u u.Health,u.MaxHealth=100,100 h.ActiveEnemies[u.ObjectId]=u u.AIThreadName="ErisAI"
                h.WeaponData.ErisDash=h.WeaponData.ErisDash or {} local hw=h.SetThreadWait h.SetThreadWait=function() end
                for _,p in ipairs(peers) do p.oldCD,p.oldMerge,p.oldCool=p.CheckDamageInWindow,p.MergeTables,p.CheckCooldown
                    p.MergeTables=function(a,b) local c={} for k2,v in pairs(a) do c[k2]=v end for k2,v in pairs(b) do c[k2]=v end return c end
                    p.CheckDamageInWindow=function(_,a) return a.NoTrigger and true or nil end p.CheckCooldown=function() return true end end
                g2.MP_Patterns.breaker(function() error("did it by itself") end,w,{ForcedWeaponInterrupt="ErisDash",ComboBreakerCooldown=15},{DamageAmount=900})
                advance(12,true)
                assert(w.ForcedWeaponInterrupt==nil and u.ForcedWeaponInterrupt=="ErisDash","the host's wasn't startled")
                u.ForcedWeaponInterrupt=nil h.SetThreadWait=hw h.MP_Sync.room.combatUnits["Eris:9"]=nil h.ActiveEnemies[u.ObjectId]=nil
                for _,p in ipairs(peers) do p.CheckDamageInWindow,p.MergeTables,p.CheckCooldown=p.oldCD,p.oldMerge,p.oldCool end
            end
            u.AIStageActive,w.AIStageActive=1,1 g2.SetThreadWait=old
            for k,x in ipairs(g2.MP_Sync.room.units) do if x==w then table.remove(g2.MP_Sync.room.units,k) break end end
            -- an attack out of a series brings that series' changes along
            for _,p in ipairs(peers) do
                p.WeaponData.TestSeries={WeaponComboOnly=true,WeaponCombo={{WeaponOptions={"ErisDash"},IgnoreRequirements=true,DataOverrides={Quick=1}},{WeaponOptions={"ErisSpray"},IgnoreRequirements=true,DataOverrides={Quick=2}}}}
            end
            u.WeaponOptions={"TestSeries"}
            local got={}
            for k=1,2 do local s=h.SelectWeapon(u) assert(s==({"ErisDash","ErisSpray"})[k],"series gave "..k..tostring(s))
                advance(12,true)
                assert(peers[2].SelectWeapon(w)==u.WeaponName and w.WeaponComboData.DataOverrides.Quick==k and w.ActiveWeaponCombo==u.ActiveWeaponCombo,"series step "..k)
            end
            for _,p in ipairs(peers) do p.config.HostAttacks=p.hadAttacks p.IsEnemyWeaponEligible=p.eligible p.MP_Sync.room.picks=nil end
        end
        for _,pair in ipairs({{"01","03"},{"02","05"},{"Boar","Dragon"}}) do
            local a,b="TyphonHeadCastSummon"..pair[1],"TyphonHeadCastSummon"..pair[2]
            for j=1,10 do
                local pick=h.GetRandomValue({a,b})
                for i=2,count do assert(peers[i].GetRandomValue({b,a})==pick,"summon choice diverged") end
            end
        end
        do -- the wave that fights for Cerberus while he hides
            for _,kind in ipairs({"CerberusSpawns0","CerberusEMSpawns0"}) do
                local seen={}
                for j=1,12 do
                    local pick
                    for i,p in ipairs(peers) do
                        local v=p.GetRandomArrayValue({kind.."1",kind.."2",kind.."3",kind.."4",kind.."5"})
                        pick=pick or v
                        assert(v==pick,"Cerberus wave choice diverged")
                    end
                    seen[pick]=true
                end
                local n=0 for _ in pairs(seen) do n=n+1 end
                assert(n>1,"Cerberus always picks one wave")
            end
            local keys,seeds={},{}
            for i,p in ipairs(peers) do
                local units=p.ActiveEnemies
                local room=p.CurrentRun.CurrentRoom
                local function start(enc)
                    p.ActiveEnemies={[771]={Name="InfestedCerberus",IsBoss=true,MPReg=p.MP_Sync.room.key,CombatKey="InfestedCerberus:1",SpawnedEncounter=enc}}
                    p.StartEncounter(p.CurrentRun,room,enc)
                end
                local a,b={Name="CerberusSpawns02",CurrentWaveNum=1},{Name="CerberusSpawns02",CurrentWaveNum=1}
                start(a) start(b)
                assert(a.started==1 and b.started==1)
                local s1,k1=p.MP_Sync.spawnSeed("spawn",a,{Name="Lycanthrope_Elite"})
                local s2,k2=p.MP_Sync.spawnSeed("spawn",b,{Name="Lycanthrope_Elite"})
                assert(s1 and k1 and k1~=k2,"boss wave has no shared key")
                keys[i],seeds[i]=k1..k2,s1.."/"..s2
                assert(keys[i]==keys[1] and seeds[i]==seeds[1],"boss wave key diverged")
                -- a room's own fight and an ordinary extra encounter stay as they were
                local other={Name="Other"}
                p.ActiveEnemies={}
                p.StartEncounter(p.CurrentRun,room,other)
                assert(not other.MPHost)
                p.ActiveEnemies=units
            end
        end
        do
            local r=g.CurrentRun.CurrentRoom
            local old,units=r.Encounter,g.ActiveEnemies
            local e={GroupHealth=3330,GroupMaxHealth=35001,HealthBarUnitIds={751,752}}
            r.Encounter=e
            g.ActiveEnemies={[751]={Name="Charybdis",Health=1},[752]={Name="CharybdisTentacle",IsDead=true,Health=3329}}
            g.MP_Sync.refreshTentacles({},e)
            assert(e.GroupHealth==3330)
            g.MP_Sync.refreshTentacles(g.MP_Sync.room,e)
            assert(e.GroupHealth==1,"stale tentacle health")
            g.ActiveEnemies[751]=nil
            g.MP_Sync.refreshTentacles(g.MP_Sync.room,e)
            assert(e.GroupHealth==0)
            r.Encounter,g.ActiveEnemies=old,units
        end
        for i,p in ipairs(peers) do
            local u={Name="TyphonHead",CombatKey="TyphonHead:1",MPReg=p.MP_Sync.room.key,AIStageActive=1}
            p.thread(p.DumbFireAttack,u,"TyphonHeadGust")
        end
        advance(3,true)
        for _,p in ipairs(peers) do
            assert(p.gust[1]==h.gust[1] and p.gust[2]==h.gust[2],"gust delay mismatch")
        end
        for i,p in ipairs(peers) do
            local u={Name="TyphonHead",ObjectId=980+i,IsBoss=true,AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
            p.pos[u.ObjectId]={X=10,Y=11,angle=10}
            p.SetupUnit(u)
            p.gustUnit=u
            p.gustDelay=true
            p.beforeGust=#p.shots
            p.gustData=p.GetWeaponAIData(u,"TyphonHeadGust")
            p.gustData.TargetId=p.gustData.UseTargetId
            p.pos[779907]={X=10,Y=100}
        end
        advance(10,true)
        for i,p in ipairs(peers) do p.AIFireProjectile(p.gustUnit,p.gustData,{Angle=180}) end
        advance(12,true)
        for i=2,count do assert(#peers[i].shots==peers[i].beforeGust,"gust hit before warning") end
        advance(55,true)
        for _,p in ipairs(peers) do
            assert(#p.shots==p.beforeGust+1 and p.shots[#p.shots].Name=="TyphonHeadGust","gust missing or duplicated")
        end
        -- The Scylla band advances on the band's combined health. A phase that
        -- arrives from a teammate must lower that total too, or the fight locks.
        do
            local p=g
            local r=p.CurrentRun.CurrentRoom
            local old,units,roomUnits=r.Encounter,p.ActiveEnemies,p.MP_Sync.room.units
            local e={GroupMaxHealth=49875,GroupHealth=39087,HealthBarUnitIds={761,762,763},UseGroupHealthBar=true}
            r.Encounter=e
            p.ActiveEnemies={}
            p.MP_Sync.room.units={}
            for j,d in ipairs({{"Scylla",19375,15187},{"SirenKeytarist",12750,9990},{"SirenDrummer",17750,13910}}) do
                local u={Name=d[1],ObjectId=760+j,MaxHealth=d[2],Health=d[3],IsBoss=true,ActivationFinished=true,
                    AIStageActive=1,AIEndHealthThreshold=0.5,MPReg=p.MP_Sync.room.key,UseGroupHealthBar=true}
                p.ActiveEnemies[u.ObjectId]=u
                table.insert(p.MP_Sync.room.units,u)
            end
            for _,u in ipairs(p.MP_Sync.room.units) do
                p.MP_Sync.applyPhase({n=u.Name,rk=p.MP_Sync.room.key,th=0.5,ai=1})
                assert(u.ReachedAIStageEnd,"band phase ignored")
            end
            assert(e.GroupHealth/e.GroupMaxHealth<=0.5,"band stuck: group health "..e.GroupHealth)
            r.Encounter,p.ActiveEnemies,p.MP_Sync.room.units=old,units,roomUnits
        end
        -- Chronos' arena chain must keep firing for guests, with one shared order.
        do
            local loop={}
            for name in pairs(h.WeaponDataEnemies) do if h.MP_Patterns.arena(name) then loop[#loop+1]=name end end
            table.sort(loop)
            if count==2 then print("arena",table.concat(loop," ")) end
            for _,n in ipairs({"ChronosRadialIn","ChronosCrossRifts","ChronosClockwise","ChronosClockwiseShort"}) do assert(h.MP_Patterns.arena(n) or n=="ChronosClockwiseShort",n) end
            assert(not h.MP_Patterns.arena("ChronosRush") and not h.MP_Patterns.arena("ChronosDefense") and not h.MP_Patterns.arena("ChronosScytheThrow"))
            for i,p in ipairs(peers) do
                local u={Name="Chronos",ObjectId=1300+i,IsBoss=true,AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                p.SetupUnit(u)
                p.arenaUnit=u
                p.arenaMain=p.GetWeaponAIData(u,"ChronosRush")
                p.arenaMain.TargetId=1
                p.pos[645921]={X=0,Y=0,angle=0}
                p.beforeArena=#p.shots
            end
            h.MP_Combat.begin(h.arenaUnit,h.arenaMain)
            advance(20,true)
            for i,p in ipairs(peers) do
                assert(i==1 or p.arenaUnit.WarnWeapon=="ChronosRush","no host attack in progress")
                local d=p.GetWeaponAIData(p.arenaUnit,"ChronosRadialIn")
                d.TargetId=645921
                p.AIFireProjectile(p.arenaUnit,d,{Angle=0})
            end
            advance(20,true)
            for _,p in ipairs(peers) do assert(#p.shots==p.beforeArena+1,"arena attack "..(#p.shots-p.beforeArena).." of 1") end
            for _,p in ipairs(peers) do p.arenaUnit.IsDead=true end
        end
        for _,p in ipairs(peers) do
            local room=p.CurrentRun.CurrentRoom
            local forced={"ApolloWeaponBoon","ApolloSprintBoon","ApolloManaBoon"}
            room.ForceLootTableFirstRun=forced
            local pom={Name="StackUpgrade",StackOnly=true,own={"mine"}}
            assert(p.SetTraitsOnLoot(pom)=="StackUpgrade" and pom.UpgradeOptions==pom.own,"pom offers unowned boons")
            local zeus={Name="ZeusUpgrade",WeaponUpgrades={"ZeusWeaponBoon"},own={"zeus"}}
            p.SetTraitsOnLoot(zeus)
            assert(zeus.UpgradeOptions==zeus.own)
            local apollo={Name="ApolloUpgrade",WeaponUpgrades={"ApolloWeaponBoon","ApolloSprintBoon"},own={"x"}}
            p.SetTraitsOnLoot(apollo)
            assert(apollo.UpgradeOptions==forced and room.ForceLootTableFirstRun==forced)
            room.ForceLootTableFirstRun=nil
        end
        -- Harder bosses: the host's extra attacks reach guests even if their own save is on normal.
        for _,mode in ipairs({"same","guestNormal"}) do
            for i,p in ipairs(peers) do
                p.savedEligible=p.IsGameStateEligible
                local hard=i==1 or mode=="same"
                p.IsGameStateEligible=function() return hard end
                local u={Name="Chronos",ObjectId=(mode=="same" and 1400 or 1450)+i,IsBoss=true,ExpireProjectileIdsOnHitStun={},ExpireProjectileIdsOnFreeze={},AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                p.SetupUnit(u)
                p.hardUnit=u
                p.hardMain=p.GetWeaponAIData(u,"ChronosGrind")
                p.hardMain.TargetId=1
                p.beforeHard=#p.shots
            end
            h.MP_Combat.begin(h.hardUnit,h.hardMain)
            advance(20,true)
            local fired=#h.hardMain.AttackSlots
            assert(fired==8)
            for slot=1,fired do
                local s=h.hardMain.AttackSlots[slot]
                local d=h.GetWeaponAIData(h.hardUnit,"ChronosGrind")
                d.TargetId=1
                d.ProjectileName=s.ProjectileName
                d.MPSlot=slot
                d.Angle=10+(s.OffsetAngle or 0)
                h.AIFireProjectile(h.hardUnit,d)
                advance(3,true)
            end
            advance(20,true)
            for _,p in ipairs(peers) do
                assert(#p.shots==p.beforeHard+fired,mode.." hard grind "..(#p.shots-p.beforeHard).." of "..fired)
                p.hardUnit.IsDead=true
                p.IsGameStateEligible=p.savedEligible
            end
        end
        -- Every player gets the host's boss version, whatever their own vows say.
        for _,case in ipairs({{2,0},{0,3},{1,4}}) do
            for i,p in ipairs(peers) do
                p.savedRoute,p.savedHostRoute=p.MP_Sync.route,p.MP_Sync.hostRoute
                p.savedBiomes=p.CurrentRun.EnteredBiomes
                p.GameState.ShrineUpgrades={BossDifficultyShrineUpgrade=i==1 and case[1] or case[2]}
                p.CurrentRun.ShrineUpgradesCache={BossDifficultyShrineUpgrade=0}
            end
            h.MP_Sync.startingRun=true
            h.MP_Sync.chooseStartingRoom(function() return {Name="F_Opening01"} end)
            h.MP_Sync.startingRun=nil
            advance(20,true)
            -- The next run's own setup must not use the last run's vow.
            h.MP_Sync.startingRun=true
            h.GameState.ShrineUpgrades.BossDifficultyShrineUpgrade=case[1]==0 and 4 or 0
            h.CurrentRun.EnteredBiomes=1
            assert(h.IsBossDifficultyShrineUpgradeActive()==(case[1]==0),"new run used the old vow")
            h.MP_Sync.startingRun=nil
            h.GameState.ShrineUpgrades.BossDifficultyShrineUpgrade=case[1]
            for i,p in ipairs(peers) do
                p.MP_Sync.route.runId=h.MP_Sync.route.runId
                for biome=1,4 do
                    p.CurrentRun.EnteredBiomes=biome
                    assert(p.IsBossDifficultyShrineUpgradeActive()==(case[1]>=biome),"vow differs from host: player "..i.." biome "..biome)
                end
                assert(not p.IsBossDifficultyShrineUpgradeActive(nil,{UseShrineUpgradesCache=true}))
                assert(p.GameState.ShrineUpgrades.BossDifficultyShrineUpgrade==(i==1 and case[1] or case[2]),"own vow changed")
                -- a vow that changes under way can't split the party
                p.GameState.ShrineUpgrades={}
                p.CurrentRun.EnteredBiomes=1
                assert(p.IsBossDifficultyShrineUpgradeActive()==(case[1]>=1),"vow drifted mid-run: player "..i)
                p.GameState.ShrineUpgrades={BossDifficultyShrineUpgrade=i==1 and case[1] or case[2]}
                if i>1 then
                    p.MP_Sync.route.runId=nil
                    p.CurrentRun.EnteredBiomes=1
                    assert(p.IsBossDifficultyShrineUpgradeActive()==(case[2]>=1),"solo run lost its own vow")
                end
            end
            for i,p in ipairs(peers) do
                p.MP_Sync.route,p.MP_Sync.hostRoute=p.savedRoute,p.savedHostRoute
                p.CurrentRun.EnteredBiomes=p.savedBiomes
                p.MP_Sync.route.runId="test"
            end
        end
        -- Hard Cerberus: background circles, a long breath, a delayed ring. Scylla: a finale past 15 s.
        do
            local function boss(name,id,weapon)
                for i,p in ipairs(peers) do
                    local u={Name=name,ObjectId=id+i,IsBoss=true,ExpireProjectileIdsOnHitStun={},ExpireProjectileIdsOnFreeze={},AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                    p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                    p.SetupUnit(u)
                    p.longUnit=u
                    p.longMain=p.GetWeaponAIData(u,weapon)
                    p.longMain.TargetId=1
                    p.beforeLong=#p.shots
                end
                h.MP_Combat.begin(h.longUnit,h.longMain)
                advance(30,true)
            end
            local function done(n,what)
                advance(20,true)
                for i,p in ipairs(peers) do
                    assert(#p.shots==p.beforeLong+n,what..": player "..i.." got "..(#p.shots-p.beforeLong).." of "..n)
                    p.longUnit.IsDead=true
                end
            end
            for _,p in ipairs(peers) do
                p.keepVow,p.keepBiomes=p.GameState.ShrineUpgrades,p.CurrentRun.EnteredBiomes
                p.CurrentRun.EnteredBiomes=3
                p.GameState.ShrineUpgrades={BossDifficultyShrineUpgrade=3}
                p.pos[645922]={X=30,Y=40,angle=0}
            end
            for _,p in ipairs(peers) do
                -- the game resolves InheritFrom while loading; the fixture doesn't
                p.WeaponDataEnemies.InfestedCerberusFireStream_Short.AIData.ProjectileName="InfestedCerberusBreath"
            end
            boss("InfestedCerberus",1600,"InfestedCerberusSwipe")
            for i,p in ipairs(peers) do
                local d=p.GetWeaponAIData(p.longUnit,"InfestedCerberusCirclesP2_Close")
                d.TargetId=645922 d.MPSlot=1 d.ProjectileName="CerberusSkyProjectile"
                p.AIFireProjectile(p.longUnit,d,{Angle=0})
            end
            done(1,"hard circles")
            for _,p in ipairs(peers) do p.GameState.ShrineUpgrades={} end
            boss("InfestedCerberus",1610,"InfestedCerberusCirclesP2_Close")
            do
                local d=h.GetWeaponAIData(h.longUnit,"InfestedCerberusCirclesP2_Close")
                d.TargetId=645922 d.MPSlot=1 d.ProjectileName="CerberusSkyProjectile" d.FireProjectileAtTarget=true
                h.AIFireProjectile(h.longUnit,d,{Angle=0})
            end
            done(1,"normal circles")
            for _,p in ipairs(peers) do p.ProjectileData.CerberusSkyProjectileRotating={Fuse=3,ReticleAnimation="x",OrbitOwner=true,OrbitOwnerDetonateBuffer=0.25,OrbitSpeed=1} end
            boss("InfestedCerberus",1615,"InfestedCerberusCirclesP1_Rotating")
            for i=2,count do
                -- a guest's own set must not add to the host's
                local d=peers[i].GetWeaponAIData(peers[i].longUnit,"InfestedCerberusCirclesP1_Rotating")
                d.TargetId=645922 d.MPSlot=1 d.ProjectileName="CerberusSkyProjectileRotating" d.FireProjectileAtTarget=true
                peers[i].thread(peers[i].AIFireProjectile,peers[i].longUnit,d,{Angle=0,OrbitOwner=true,Fuse=3})
            end
            for slot=1,7 do
                local d=h.GetWeaponAIData(h.longUnit,"InfestedCerberusCirclesP1_Rotating")
                d.TargetId=645922 d.MPSlot=slot d.ProjectileName="CerberusSkyProjectileRotating" d.FireProjectileAtTarget=true
                h.thread(h.AIFireProjectile,h.longUnit,d,{Angle=0,OrbitOwner=true,Fuse=3})
            end
            advance(200,true)
            done(7,"turning circles")
            boss("InfestedCerberus",1620,"InfestedCerberusFireStream_Short")
            for _=1,10 do
                local d=h.GetWeaponAIData(h.longUnit,"InfestedCerberusFireStream_Short")
                d.TargetId=999999 d.MPSlot=2 d.ProjectileName="InfestedCerberusBreath"
                h.AIFireProjectile(h.longUnit,d)
                advance(3,true)
            end
            done(10,"breath without its marker")
            boss("InfestedCerberus",1630,"InfestedCerberusUnburrowRadialInverted")
            h.MP_Combat.begin(h.longUnit,h.GetWeaponAIData(h.longUnit,"InfestedCerberusSwipe"))
            advance(150,true)
            do
                local d=h.GetWeaponAIData(h.longUnit,"InfestedCerberusUnburrowRadialInvertedCircle")
                d.TargetId=645922
                h.AIFireProjectile(h.longUnit,d)
            end
            done(1,"delayed ring")
            boss("Polyphemus",1650,"PolyphemusStomp")
            h.MP_Combat.begin(h.longUnit,h.GetWeaponAIData(h.longUnit,"PolyphemusKick"))
            advance(30,true)
            do
                local wave
                for _,l in ipairs({"PreAttackDumbFireWeapons","DumbFireWeapons"}) do
                    local v=h.WeaponDataEnemies.PolyphemusStomp.AIData[l]
                    if type(v)=="table" then wave=wave or v[1] end
                end
                local d=h.GetWeaponAIData(h.longUnit,wave)
                d.TargetId=645922
                h.AIFireProjectile(h.longUnit,d)
            end
            done(1,"stomp wave after the next attack began")
            boss("InfestedCerberus",1640,"InfestedCerberusFireStream_Short")
            local n=0
            for _=1,14 do
                local d=h.GetWeaponAIData(h.longUnit,"InfestedCerberusFireStream_Short")
                d.TargetId=999999 d.MPSlot=2 d.ProjectileName="InfestedCerberusBreath"
                h.AIFireProjectile(h.longUnit,d)
                n=n+1
                advance(100,true)
            end
            done(n,"attack longer than 15 s")
            for _,p in ipairs(peers) do p.ProjectileData.TyphonHeadSkyfall={Fuse=2.2,ReticleAnimation="x",AttachToTarget=true} end
            boss("TyphonHead",1660,"TyphonHeadVolleySky")
            for slot=1,7 do
                local d=h.GetWeaponAIData(h.longUnit,"TyphonHeadSkyfall")
                d.TargetId=645922 d.MPSlot=slot
                h.thread(h.AIFireProjectile,h.longUnit,d)
                advance(2,true)
            end
            advance(150,true)
            done(7,"skyfall")
            for _,p in ipairs(peers) do p.GameState.ShrineUpgrades,p.CurrentRun.EnteredBiomes=p.keepVow,p.keepBiomes end
        end
        -- Polyphemus' poison: the host's version counts, whichever way the worlds disagree.
        for _,hostPoison in ipairs({true,false}) do
            for i,p in ipairs(peers) do
                p.savedEligible=p.IsGameStateEligible
                local on=(i==1)==hostPoison
                p.IsGameStateEligible=function() return on end
                local u={Name="Polyphemus",ObjectId=(hostPoison and 1700 or 1710)+i,IsBoss=true,ExpireProjectileIdsOnHitStun={},ExpireProjectileIdsOnFreeze={},AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                p.SetupUnit(u)
                p.kickUnit=u
                p.kick=p.GetWeaponAIData(u,"PolyphemusKick")
                p.kick.TargetId=1
                p.beforeKick=#p.shots
            end
            h.MP_Combat.begin(h.kickUnit,h.kick)
            advance(60,true)
            h.AIFireProjectile(h.kickUnit,h.kick)
            advance(20,true)
            for i,p in ipairs(peers) do
                assert(#p.shots==p.beforeKick+1,"kick, host poison "..tostring(hostPoison)..": player "..i.." got "..(#p.shots-p.beforeKick))
                assert(p.shots[#p.shots].Name==(hostPoison and "PolyphemusKick_Poison" or "PolyphemusKick"),"player "..i.." got "..tostring(p.shots[#p.shots].Name))
                p.kickUnit.IsDead=true
                p.IsGameStateEligible=p.savedEligible
            end
        end
        -- The ring after Chronos' harder dash.
        for i,p in ipairs(peers) do
            p.savedEligible=p.IsGameStateEligible
            p.IsGameStateEligible=function() return true end
            local u={Name="Chronos",ObjectId=1550+i,IsBoss=true,ExpireProjectileIdsOnHitStun={},ExpireProjectileIdsOnFreeze={},AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
            p.pos[u.ObjectId]={X=10,Y=11,angle=10}
            p.SetupUnit(u)
            p.dashUnit=u
            p.dashMain=p.GetWeaponAIData(u,"ChronosDash")
            p.dashMain.TargetId=1
            p.beforeDash=#p.shots
        end
        h.MP_Combat.begin(h.dashUnit,h.dashMain)
        advance(60,true)
        for slot=1,8 do
            local d=h.GetWeaponAIData(h.dashUnit,"ChronosDashRadialSmall")
            assert(#d.AttackSlots==8)
            d.TargetId=1
            d.MPSlot=slot
            h.AIFireProjectile(h.dashUnit,d)
        end
        advance(20,true)
        for _,p in ipairs(peers) do
            assert(#p.shots==p.beforeDash+8,"dash ring "..(#p.shots-p.beforeDash).." of 8")
            p.dashUnit.IsDead=true
            p.IsGameStateEligible=p.savedEligible
        end
        -- No attack in the game's data may trip the sharing code, including the
        -- "nil" words the game uses to clear an inherited list.
        for _,p in ipairs(peers) do
            local n,cleared=0,0
            local names={"ChronosBoltOrbit1","NoSuchProjectile"}
            for name,w in pairs(p.WeaponDataEnemies) do
                if type(w)=="table" and type(w.AIData)=="table" then
                    n=n+1
                    local layers={w.AIData}
                    for _,o in pairs(type(w.AIData.ConditionalData)=="table" and w.AIData.ConditionalData or {}) do layers[#layers+1]=o.Data end
                    for _,l in ipairs(layers) do
                        if l.ProjectileOptions=="nil" or l.AttackSlots=="nil" then cleared=cleared+1 end
                    end
                    for _,projectile in ipairs(names) do
                        for _,slot in ipairs({0,1}) do
                            local ok,err=pcall(p.MP_Combat.direct,{WeaponName=name,ProjectileName=projectile,MPSlot=slot>0 and slot or nil})
                            assert(ok,name..": "..tostring(err))
                        end
                    end
                end
            end
            assert(n>100 and cleared>=2,"sweep covered "..n.." attacks, "..cleared.." cleared lists")
            assert(p.MP_Combat.direct({WeaponName="ChronosCastOrbit",ProjectileName="ChronosBoltOrbit2",MPSlot=2}),"hard orbit not shared")
            if p==h then print("sweep",n,"attacks",cleared,"cleared") end
        end
        -- Background weapons attached by a combo step.
        for i,p in ipairs(peers) do
            local u={Name="Chronos",ObjectId=1500+i,IsBoss=true,ExpireProjectileIdsOnHitStun={},ExpireProjectileIdsOnFreeze={},AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
            p.pos[u.ObjectId]={X=10,Y=11,angle=10}
            p.SetupUnit(u)
            p.comboUnit=u
            p.comboMain=p.GetWeaponAIData(u,"ChronosRadial3")
            p.comboMain.TargetId=1
            p.beforeCombo=#p.shots
        end
        h.MP_Combat.begin(h.comboUnit,h.comboMain)
        advance(20,true)
        do
            local d=h.GetWeaponAIData(h.comboUnit,"ChronosRadial3Bubbles")
            d.TargetId=645921
            h.AIFireProjectile(h.comboUnit,d)
        end
        advance(20,true)
        for _,p in ipairs(peers) do
            assert(#p.shots==p.beforeCombo+1,"combo helper "..(#p.shots-p.beforeCombo).." of 1")
            p.comboUnit.IsDead=true
        end
        -- Slotted attacks that choose a projectile when they fire.
        do
            for i,p in ipairs(peers) do
                p.MapState.Flags=p.MapState.Flags or {}
                p.EnemyData.SirenDrummer={}
                -- the game resolves InheritFrom while loading; the fixture doesn't
                local w=p.WeaponDataEnemies
                w.SirenDrummerBeatConeOut.AIData.ConditionalProjectiles=w.SirenDrummerBeatConeIn.AIData.ConditionalProjectiles
                local u={Name="SirenDrummer",ObjectId=1200+i,IsBoss=true,AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                p.SetupUnit(u)
                p.beatUnit=u
                p.beat=p.GetWeaponAIData(u,"SirenDrummerBeatConeOut")
                p.beat.TargetId=1
                p.beforeBeat=#p.shots
            end
            assert(h.beat.ProjectileName==nil,"fixture no longer covers late projectile choice")
            h.MP_Combat.begin(h.beatUnit,h.beat)
            advance(20,true)
            h.beat.ProjectileName="SirenDrummerBeat"
            h.thread(h.ProcessAttackSlots,h.beatUnit,h.beat)
            advance(260,true)
            local want=#h.shots-h.beforeBeat
            assert(want==#h.beat.AttackSlots,"host beats "..want)
            for i=2,count do assert(#peers[i].shots-peers[i].beforeBeat==want,"drummer beats "..(#peers[i].shots-peers[i].beforeBeat).." of "..want) end
            for _,p in ipairs(peers) do p.beatUnit.IsDead=true end
        end
        -- Weapons launched during a wind-up (vacuum pull, stomp wave, dash burst)
        -- must reach every player exactly once.
        for n,spec in ipairs({{"TyphonHead","TyphonHeadRoar","TyphonHeadVacuum"},{"Chronos","ChronosDash","ChronosDashRadial"},
            {"Polyphemus","PolyphemusStomp","PolyphemusStompWave"}}) do
            local parent
            for name,w in pairs(h.WeaponDataEnemies) do
                local list=w.AIData and w.AIData.PreAttackDumbFireWeapons
                if type(list)=="table" then for _,c in pairs(list) do if c==spec[3] and not parent then parent=name end end end
            end
            assert(parent,"no parent for "..spec[3])
            for i,p in ipairs(peers) do
                local u={Name=spec[1],ObjectId=1100+n*10+i,IsBoss=true,AIStageActive=1,ActivationFinished=true,Health=300,MaxHealth=300}
                p.pos[u.ObjectId]={X=10,Y=11,angle=10}
                p.SetupUnit(u)
                p.windUnit=u
                p.windParent=p.GetWeaponAIData(u,parent)
                p.windParent.TargetId=1
                p.windChild=p.GetWeaponAIData(u,spec[3])
                p.windChild.TargetId=1
                p.beforeWind=#p.shots
            end
            h.MP_Combat.begin(h.windUnit,h.windParent)
            advance(12,true)
            for _,p in ipairs(peers) do
                if p.windChild.AttackSlots then p.thread(p.ProcessAttackSlots,p.windUnit,p.windChild)
                else p.AIFireProjectile(p.windUnit,p.windChild,{Angle=10}) end
            end
            advance(80,true)
            local want=#h.shots-h.beforeWind
            assert(want>0,spec[3].." never fired on host")
            for i=2,count do
                assert(#peers[i].shots-peers[i].beforeWind==want,spec[3].." fired "..(#peers[i].shots-peers[i].beforeWind).." of "..want)
            end
            for _,p in ipairs(peers) do p.windUnit.IsDead=true end
        end
        for stage=2,3 do
            local chains={}
            for i,p in ipairs(peers) do
                local name="PrometheusMemory_P"..stage.."_Intro"
                local steps={}
                for j=1,8 do
                    local d=p.WeaponDataEnemies[name].AIData
                    if d.ProjectileName then
                        assert(not p.MP_Combat.direct(p.GetWeaponAIData({Name="Prometheus"},name)),"memory duplicated")
                    end
                    local choices={}
                    for _,option in ipairs(d.ChainedWeaponOptions) do
                        table.insert(choices,i==1 and #choices+1 or 1,option)
                    end
                    name=p.GetRandomValue(choices)
                    table.insert(steps,name)
                    if name:find("Outro") then break end
                end
                assert(#steps==stage*2 and name:find("Outro"),"memory chain incomplete")
                chains[i]=table.concat(steps,",")
                assert(chains[i]==chains[1],"memory lanes differ")
            end
        end
        -- A ship can skip a conditional row. Replay the host's source rows
        -- without permanently altering the guest's eligibility table.
        for i,p in ipairs(peers) do
            local data={{LegalEncounters={"Example"}},{GameStateRequirements={}}, {LegalEncounters={"Example"},GameStateRequirements={}}}
            local room={Name="O_Combat09",MultipleEncountersData=data}
            p.MP_Sync.leavingDoor={d=8,door={Room=room}}
            p.MP_Sync.multiple(function(r)
                local rows=r.MultipleEncountersData
                local function choose(row)
                    return p.MP_Sync.chooseEncounter(i==1 and roll or function() error("independent roll on ship") end,p.CurrentRun,r,row)
                end
                if i~=1 then assert(#rows==2 and rows[2].GameStateRequirements==nil) end
                local a,b=choose(rows[1]),choose(rows[#rows])
                assert(a.MPHost.key~=b.MPHost.key and b.SpawnWaves[1].Spawns[1].TotalCount==3)
            end,room)
            assert(room.MultipleEncountersData==data and data[3].GameStateRequirements)
            if i==1 then advance(20,true) end
        end
        for i,p in ipairs(peers) do
            local data={{LegalEncounters={"Example"}},{GameStateRequirements={}}, {LegalEncounters={"Example"},GameStateRequirements={}}}
            local room={Name="P_Combat14",MultipleEncountersData=data}
            p.MP_Sync.leavingDoor={d=9,door={Room=room}}
            p.MP_Sync.multiple(function(r)
                local rows=r.MultipleEncountersData
                local function choose(row)
                    return p.MP_Sync.chooseEncounter(i==1 and roll or function() error("independent roll on Olympus") end,p.CurrentRun,r,row)
                end
                if i~=1 then assert(#rows==2 and rows[2].GameStateRequirements==nil) end
                local a,b=choose(rows[1]),choose(rows[#rows])
                assert(a.MPHost.key~=b.MPHost.key and b.SpawnWaves[1].Spawns[1].TotalCount==3)
            end,room)
            assert(room.MultipleEncountersData==data and data[3].GameStateRequirements)
            if i==1 then advance(20,true) end
        end
        local actionCases={WeaponCast="cast",WeaponStaff="attack",WeaponStaffSpecial="special",Charged="omega"}
        h.WeaponSetLookups={HeroPrimaryWeapons={WeaponStaff=true,Charged=true},HeroSecondaryWeapons={WeaponStaffSpecial=true}}
        for name,kind in pairs(actionCases) do
            h.CheckPlayerOnFirePowers({OwnerTable=h.CurrentRun.Hero,name=name,IsEx=name=="Charged"})
            advance(5,true)
        end
        advance(60,true)
        h.MP_Sync.tick()
        advance(5,true)
        g.MP_Sync.tick()
        assert(g.MP_Sync.ghosts[1].anim=="idle")
        advance(60,true)
        h.rescueFixture()
        local hero=h.CurrentRun.Hero
        assert(h.CheckLastStand(hero,{})==false)
        h.config.PartyRescue=true
        assert(h.CheckLastStand(hero,{})==false,"stale teammate")
        h.MP_Sync.remote[2].t=now
        h.MP_Sync.remote[2].dead=true
        assert(h.CheckLastStand(hero,{})==false,"dead teammate")
        h.MP_Sync.remote[2].dead=false
        hero.LastStands={{Name="Default",HealFraction=0.50}}
        h.thread(h.CheckLastStand,hero,{})
        assert(hero.Health==50 and not h.MP_Sync.route.rescueUsed)
        h.resumeTasks()
        hero.Health=0
        h.thread(h.CheckLastStand,hero,{})
        assert(hero.Health==25 and h.MP_Sync.route.rescueUsed)
        h.resumeTasks()
        assert(h.CheckLastStand(hero,{})==false,"second rescue")
        cut=2
        advance(90,true)
        assert(g.aiStarts==1)
        advance(1600,true)
        assert(g.MP_Net.isReconnecting())
        h.unit.Health=62
        cut=nil
        advance(200,true)
        assert(g.MP_Net.mySlot==2 and h.MP_Net.count()==count)
        assert(math.abs(g.unit.Health/g.unit.MaxHealth - h.unit.Health/h.unit.MaxHealth)<0.001,"recovery health")
        assert(g.aiStarts==1,"fallback started twice")
    end
    h.Kill(h.unit,{AttackerTable=h.CurrentRun.Hero})
    advance(50,true)
    for i,p in ipairs(peers) do
        assert(p.unit.IsDead,"kill missing for "..i)
        if i>1 then assert(p.MP_Sync.room.stats.killsIn==1,"duplicate kill") end
    end
    loss=20
    if fork then for _,p in ipairs(peers) do p.MP_Net.MAX_BUFFERED=3 end end
    for i=1,8 do h.MP_Net.sendEvent({e="probe",v=i}) end
    advance(450,false)
    -- Let the link recover. Periodic roster updates may still be in flight.
    loss=0
    advance(150,false)
    for i=2,count do assert(peers[i].received==8,peers[i].received) end
    loss=0
    for _,p in ipairs(peers) do p.MP_Net.stop();assert(not p.MP_Net.viaSteam) end
    print(fork and "fork" or "baseline",count,"players passed")
end
