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
    env.config=run(env,"config.lua") env.config.HostAttacks=true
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
    if files["game/party.lua"] then run(env,"game/party.lua") end for _,n in ipairs({"panel","together","effects","builds","gifts","stats","lobby","signal"}) do if files["game/"..n..".lua"] then run(env,"game/"..n..".lua") end end run(env,"game/sync.lua")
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
        if i==1 then assert(p.MP_Net.host(27777,"P1"))
        else assert(p.MP_Net.join("10.0.0.1",27777,"P"..i)) end
        advance(25)
    end
    local h,g=peers[1],peers[2]
    for i,p in ipairs(peers) do
        assert(p.MP_Net.count()==count)
        p.MP_Net.sendState({x=10*i,y=0,hp=100,m="F_Combat08",fr="test",ir=true,dp=1,aw=i==1 or nil})
    end
    advance(12)
    for _,p in ipairs(peers) do
        p.prime()
        assert(p.unit.Health==100+75*(count-1),p.unit.Health)
    end
    advance(15,true)

    advance(15,true)
    local h=peers[1]
    for i,p in ipairs(peers) do
        p.log={} p.wait=function(d) local e=now+(d or 0) repeat coroutine.yield() until now>=e end
        for _,n in ipairs({"CreateAnimation","Flash","Shake","PlaySound","StopAnimation","SetAnimation"}) do
            local old=p[n]
            p[n]=function(a) p.log[#p.log+1]={n=n,name=a.Name,id=a.Id or a.DestinationId,t=now} return old and old(a) or 1 end
        end
        p.WeaponDataEnemies.TestShot={AIData={ProjectileName="TestBolt",PreAttackDuration=0.9,PreAttackEndShake=true,PreAttackFx="Glow",EndPreAttackFx=true,PreAttackSound="Snd",PreAttackAnimation="Wind",FireAnimation="Fire",FireFx="Muzzle"}}
        p.WeaponData=p.WeaponData or p.WeaponDataEnemies p.WeaponData.TestShot=p.WeaponDataEnemies.TestShot
        p.ProjectileData.TestBolt={} p.EnemyData.Mage={}
        function p.EndPreAttackFx(u,d) p.StopAnimation({Name=d.PreAttackFx,DestinationId=u.ObjectId}) end
        local u={Name="Mage",ObjectId=900,MaxHealth=100,Health=100,ActivationFinished=true,StopAnimationsOnHitStun={},DefaultAIData={},WeaponName="TestShot"}
        p.pos[900]={X=50,Y=50,angle=0} p.SetupUnit(u) p.mage=u
    end
    local function has(p,n,name) local c=0 for _,e in ipairs(p.log) do if e.n==n and (not name or e.name==name) then c=c+1 end end return c end
    advance(12,true)
    for i=2,#peers do assert(peers[i].MP_Combat.steered(peers[i].mage),"not steered "..i) end
    for _,p in ipairs(peers) do p.done={} p.MP_Combat.attackBase=function(u,d) p.done[#p.done+1]={w=d.WeaponName,pd=d.PreAttackDuration,pe=d.PreAttackEndDuration,at=d.TargetId,name=u.WeaponName} p.CreateAnimation({Name=d.PreAttackFx,DestinationId=u.ObjectId}) p.wait(d.PreAttackDuration) p.SetAnimation({Name=d.FireAnimation,DestinationId=u.ObjectId}) return true end end
    -- the friend's own copy wants to attack: nothing to see, and it goes on after a moment
    for i=2,#peers do
        local p=peers[i]
        assert(p.MP_Combat.follows(p.mage),"not following "..i)
        local d=p.GetWeaponAIData(p.mage,"TestShot") d.TargetId=p.CurrentRun.Hero.ObjectId
        local over p.thread(function() assert(p.DoAttack(p.mage,d)==true) over=true end)
        advance(20,true) assert(not over and #p.done==0 and has(p,"CreateAnimation","Glow")==0,"own attack shown")
        p.ownOver=function() return over end
    end
    -- the host's attack is carried out there, as long as his and after his target
    local d=h.GetWeaponAIData(h.mage,"TestShot") d.TargetId=h.CurrentRun.Hero.ObjectId
    d.PreAttackDuration,d.PreAttackDurationMin,d.PreAttackDurationMax=nil,0.6,0.6
    h.MP_Combat.begin(h.mage,d)
    advance(10,true)
    for i=2,#peers do local p=peers[i] assert(#p.done==1 and p.done[1].w=="TestShot" and math.abs(p.done[1].pd-0.6)<0.01 and p.done[1].name=="TestShot","attack not carried out "..i)
        assert(p.done[1].at~=p.CurrentRun.Hero.ObjectId,"went for the wrong player") assert(has(p,"CreateAnimation","Glow")==1) assert(p.mage.Ordered) end
    advance(40,true)
    for i=2,#peers do local p=peers[i] assert(has(p,"SetAnimation","Fire")==1 and not p.mage.Ordered and p.ownOver(),"swing missing "..i) end
    -- a mud man's eye: the host's goes off before the throw has even landed here
    do
        for _,p in ipairs(peers) do p.WeaponDataEnemies.TestShot.AIData.PreAttackEndDuration=0.6 end
        local function eye(p,i)
            local u={Name="Eye",ObjectId=1000960,MPReg=p.MP_Sync.room.key,ActivationFinished=true,AIOptions={"AttackAndDie"},StopAnimationsOnHitStun={},DefaultAIData={},WeaponName="TestShot"}
            p.EnemyData.Eye={} p.ActiveEnemies[1000960]=u p.pos[1000960]={X=10*i,Y=0,angle=0} p.MP_Combat.register(p.MP_Sync.room,u) p.eyeU=u return u
        end
        local u=eye(h,1) for i=2,#peers do peers[i].done={} end
        local d=h.GetWeaponAIData(u,"TestShot") d.TargetId=h.CurrentRun.Hero.ObjectId d.PreAttackDuration=0.6
        h.MP_Combat.begin(u,d) advance(5,true)
        for i=2,#peers do assert(#peers[i].done==0) eye(peers[i],i) end
        for _=1,12 do h.MP_Combat.tick() for i=2,#peers do peers[i].MP_Combat.tick() end advance(1,true) end
        for i=2,#peers do assert(#peers[i].done==1 and peers[i].done[1].pd<0.6,"the eye never went off "..i) assert(peers[i].done[1].pe<=peers[i].done[1].pd,"its last warning was too long") end
        for _,p in ipairs(peers) do p.WeaponDataEnemies.TestShot.AIData.PreAttackEndDuration=nil end
        for _,p in ipairs(peers) do p.ActiveEnemies[1000960]=nil p.MP_Sync.room.combatUnits["Eye:1"]=nil end
    end
    -- a helper (Artemis) does what the host's does, and goes for the same enemy
    do
        for i,p in ipairs(peers) do
            p.mage.MPSpawnKey="mageKey" p.ActiveEnemies[p.mage.ObjectId]=p.mage p.MP_Sync.room.byKey.mageKey=p.mage
            local u={Name="NPC_Artemis_Field_01",ObjectId=950,AIOptions={"AttackerAI"},StopAnimationsOnHitStun={},DefaultAIData={},WeaponName="TestShot"}
            p.EnemyData.NPC_Artemis_Field_01={} p.ActiveEnemies[950]=u p.pos[950]={X=10*i,Y=0,angle=0} p.helperU=u
            p.MP_Combat.helper(u) assert(u.MPHelper==p.MP_Sync.room.key and u.CombatKey=="NPC_Artemis_Field_01:1" and not u.MPReg,"helper not registered")
            p.MP_Combat.helper(u) assert(p.MP_Sync.room.combatCounts.NPC_Artemis_Field_01==1,"registered twice")
        end
        for i=2,#peers do assert(peers[i].MP_Combat.helperChance()==h.MP_Combat.helperChance(),"another chance") end
        advance(12,true)
        for i=2,#peers do local p=peers[i] assert(p.MP_Combat.follows(p.helperU),"helper on its own "..i) assert(math.abs(p.pos[950].X-10)<3,"helper elsewhere "..p.pos[950].X) p.done={} end
        -- her weapon stands in the allies' list, not in the enemies'
        for _,p in ipairs(peers) do p.WeaponDataAllies={HelperShot=p.WeaponData.TestShot} p.WeaponData.HelperShot=p.WeaponData.TestShot p.helperU.WeaponName="HelperShot" end
        local d=h.GetWeaponAIData(h.helperU,"HelperShot") d.TargetId=h.mage.ObjectId d.PreAttackDuration=0.4
        assert(h.MP_Combat.pick(h.helperU,d,h.mage.ObjectId)==h.mage.ObjectId,"helper sent after a player")
        h.MP_Combat.begin(h.helperU,d) advance(10,true)
        for i=2,#peers do local p=peers[i] assert(#p.done==1 and p.done[1].at==p.mage.ObjectId,"helper's attack "..i) end
        advance(30,true)
        for i=2,#peers do
            local p,went=peers[i] local u,base=p.helperU,p.MP_Combat.moveBase
            p.MP_Combat.moveBase=function(w) went=w end
            u.MPStill=true u.MPWalk={Id=950,Angle=210,Speed=4500} u.MPWalkAt=p.clock()-1 p.MP_Combat.release(u) assert(not went and not u.MPWalk,"old flyover repeated")
            u.PostCombatTravel=true u.MPStill=true u.MPWalk={Id=950,Angle=210,Speed=4500} u.MPWalkAt=p.clock() p.MP_Combat.release(u) assert(not went,"flew away after the fight")
            u.PostCombatTravel,u.HelperOver=nil,nil u.MPStill=true u.MPWalk={Id=950,DestinationId=u.ObjectId} u.MPWalkAt=p.clock()-1 p.MP_Combat.release(u) assert(went,"walk lost")
            p.MP_Combat.moveBase=base u.MPStill=nil
        end
        for _,p in ipairs(peers) do -- its fight is over and the next has begun: it goes to its place all the same
            local u,went=p.helperU local fight,old,over=u.MPFight,p.SetAI,u.HelperOver
            u.PostCombatAI="Landed" u.MPFight={InProgress=true} p.SetAI=function(n) went=n end
            assert(not p.MP_Combat.helperDone(u) and not went) u.MPFight.InProgress=false
            assert(p.MP_Combat.helperDone(u) and went=="Landed","fights on in the next fight")
            u.MPFight,p.SetAI,u.HelperOver,u.PostCombatAI=fight,old,over,nil
        end
        for i=2,#peers do local p=peers[i] p.helperU.PostCombatTravel=true assert(not p.MP_Combat.follows(p.helperU),"still following") p.helperU.PostCombatTravel=nil assert(not p.MP_Combat.follows(p.helperU)) end
        for _,p in ipairs(peers) do p.ActiveEnemies[950]=nil p.MP_Sync.room.combatUnits["NPC_Artemis_Field_01:1"]=nil p.MP_Sync.room.byKey.mageKey=nil p.mage.MPSpawnKey=nil end
    end
    -- an ordered attack's shot waits for the host's own
    for i=2,#peers do local p=peers[i] local e=p.GetWeaponAIData(p.mage,"TestShot") e.MPOrdered=true e.TargetId=p.CurrentRun.Hero.ObjectId assert(p.MP_Combat.shot(p.mage,e)==true,"second shot") end
    -- one that blows itself up fires its own last shot, and the host's isn't added
    for i=2,#peers do local p=peers[i] local e=p.GetWeaponAIData(p.mage,"TestShot") e.MPOrdered=77 e.PostAttackKillSelf=true e.TargetId=p.CurrentRun.Hero.ObjectId
        assert(not p.MP_Combat.shot(p.mage,e) and p.mage.LastWord==77,"last shot missing") p.mage.LastWord=nil p.mage.HostWord=77 assert(p.MP_Combat.shot(p.mage,e)==true,"blown up twice") p.mage.HostWord=nil end
    -- a walking, turning enemy glides on a friend's screen between the host's messages
    do local h,p=peers[1],peers[2]
        local mm={x=0,y=0,a=350} h.MP_Combat.pace({},mm,1) assert(mm.vx==nil,"pace from one spot")
        local u={} h.MP_Combat.pace(u,{x=0,y=0,a=350},1) mm={x=60,y=0,a=14} h.MP_Combat.pace(u,mm,1.1)
        assert(mm.vx==600 and mm.vy==0 and math.abs(mm.va-240)<=1,"pace "..tostring(mm.vx).." "..tostring(mm.va))
        local far={x=5000,y=0,a=14} h.MP_Combat.pace(u,far,1.2) assert(far.vx==0,"a leap isn't a pace")
        local w={} h.MP_Combat.pace(w,{x=0,y=0,a=0},1) local dash={x=160,y=0,a=0} h.MP_Combat.pace(w,dash,1.1) assert(dash.vx==1600,"a wolf's dash passes for a leap")
        local own={TrackTargetDuringFire=true,FireSelfVelocity=1600,FireTickSelfVelocity=5} p.MP_Combat.carried({},own) assert(not own.FireSelfVelocity and not own.FireTickSelfVelocity,"pushed twice")
        own={FireSelfVelocity=1600} p.MP_Combat.carried({IsStationary=true},own) assert(own.FireSelfVelocity==1600,"one that isn't placed lost its push")
        local x,_,a=p.MP_Combat.between(mm,now-0.05,0.1) assert(math.abs(x-30)<0.5 and math.abs(a-2)<0.5,"between "..x.." "..a)
        x=p.MP_Combat.between(mm,now-5,0.1) assert(x==60,"runs on without word")
        -- the game's own wish to turn elsewhere is changed, not fought
        local look,goal,sets=0,90,0 local ga,sa,sg=p.GetAngle,p.SetAngle,p.SetGoalAngle
        p.GetAngle=function() return look end p.SetAngle=function(q) look=q.Angle sets=sets+1 end p.SetGoalAngle=function(q) goal=q.Angle end
        local e={ObjectId=1} p.MP_Combat.turn(e,20) assert(goal==20 and sets==0,"turn fights the game") look=20
        goal=nil p.MP_Combat.turn(e,20) assert(goal==nil,"turns for nothing")
        p.MP_Combat.turn(e,200,true) assert(look==200 and goal==200,"exact turn")
        p.GetAngle,p.SetAngle,p.SetGoalAngle=ga,sa,sg end
    -- an enemy that travels underground is out of sight on every screen
    do local p=peers[2] local old,seen=p.SetAnimation,{} p.SetAnimation=function(q) seen[#seen+1]=q.Name end
        local e={ObjectId=p.mage.ObjectId,BodyName="Enemy_TreantTail_Hidden",BodyAt=now} assert(p.MP_Combat.hidden(e),"hidden one not told")
        e.BodyName="Enemy_TreantTail_Idle" assert(not p.MP_Combat.hidden(e),"idle one told as hidden")
        e.BodyAt=now-1 p.MP_Combat.bury(e,{hid="Enemy_TreantTail_Hidden"}) assert(seen[1]=="Enemy_TreantTail_Hidden","still above the ground")
        e.BodyName="Enemy_TreantTail_Hidden" p.MP_Combat.bury(e,{hid="Enemy_TreantTail_Hidden"}) assert(#seen==1,"hides twice")
        p.SetAnimation=old end
    -- darkness over a whole screen (the squid's ink) stays with the player it is on
    if h.MP_Avatar and h.MP_Avatar.onScreen then assert(h.MP_Avatar.onScreen("OctofishInkInside") and h.MP_Avatar.onScreen("SpellChargeVignette") and not h.MP_Avatar.onScreen("ZeusSpark"),"screen shadow shared") end
    -- leaps go with the host's too
    for _,p in ipairs(peers) do p.leaps=0 p.MP_Combat.acts.Leap=function() p.leaps=p.leaps+1 end end
    h.MP_Combat.act("Leap",h.mage,h.GetWeaponAIData(h.mage,"TestShot"))
    advance(5,true)
    for i=2,#peers do assert(peers[i].leaps==1,"leap missing "..i) end
    -- a boss's body moves as the host's does: its own copy's animations stay out, each of his is shown once
    for _,p in ipairs(peers) do
        p.EnemyData.Ogre={} local u={Name="Ogre",ObjectId=901,MaxHealth=900,Health=900,IsBoss=true,ActivationFinished=true,StopAnimationsOnHitStun={},DefaultAIData={},WeaponName="TestShot",DeathAnimation="OgreDies"}
        p.pos[901]={X=80,Y=50,angle=0} p.SetupUnit(u) p.ogre=u u.ActivationFinished=true p.ActiveEnemies[901]=u p.animations={}
    end
    advance(12,true)
    local function drawn(p,name) local c=0 for _,n in ipairs(p.animations) do if n==name then c=c+1 end end return c end
    h.SetAnimation({Name="OgreDive",DestinationId=901}) advance(3,true)
    for i,p in ipairs(peers) do assert(drawn(p,"OgreDive")==1,"dive "..i.." "..drawn(p,"OgreDive")) end
    for i=2,#peers do peers[i].SetAnimation({Name="OgreOwnIdea",DestinationId=901}) assert(drawn(peers[i],"OgreOwnIdea")==0,"own idea shown")
        peers[i].SetAnimation({Name="OgreDies",DestinationId=901}) assert(drawn(peers[i],"OgreDies")==1,"death hidden") end
    -- while a stage changes every game plays the scene itself
    for _,p in ipairs(peers) do p.ogre.InTransition=true p.SetAnimation({Name="OgreRoar",DestinationId=901}) end advance(3,true)
    for i,p in ipairs(peers) do assert(drawn(p,"OgreRoar")==1,"roar "..i.." "..drawn(p,"OgreRoar")) p.ogre.InTransition=nil end
    -- a friend's hit shows on everyone's screen
    for _,p in ipairs(peers) do p.DoUnitHitFlash=function(u) p.hits=(p.hits or 0)+1 end p.mage.DamagedFxStyles={Default="Spark"} end
    for i=2,#peers do peers[i].MP_Combat.struck(peers[i].mage,false) assert(peers[i].hits==1 and has(peers[i],"CreateAnimation","Spark")==1) end
    -- a hit brings its own spark, or none
    for i=2,#peers do peers[i].MP_Combat.struck(peers[i].mage,false,"AphroditeOnHit") assert(has(peers[i],"CreateAnimation","AphroditeOnHit")==1)
        local n=has(peers[i],"CreateAnimation","Spark") peers[i].MP_Combat.struck(peers[i].mage,false,"-") peers[i].MP_Combat.struck(peers[i].mage,false,"no such; thing") assert(has(peers[i],"CreateAnimation","Spark")==n) end
    -- the host is gone: the copy fights by itself again
    for i=2,#peers do local p=peers[i] p.mage.CombatHostAt=-100 assert(not p.MP_Combat.follows(p.mage)) end
    print("warnings",count,"passed")
end
