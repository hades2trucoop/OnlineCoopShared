WHEELSRC=[=====[
        RNG=slot
        function DebugPrint() end
        function RandomSynchronize() end
        function RandomChance(c) RNG=(RNG*7+3)%10 return RNG/10<=c end
        function GetRandomValue(t) RNG=(RNG*7+3)%10 return t[RNG%#t+1] end
        function IsEmpty(t) return next(t)==nil end
        function Contains(t,v) for _,x in pairs(t) do if x==v then return true end end return false end
        function RemoveIndexAndCollapse(t,i) table.remove(t,i) end
        function RemoveValueAndCollapse(t,v) for i,x in ipairs(t) do if x==v then table.remove(t,i) return end end end
        function ConcatTableValues(a,b) for _,x in ipairs(b) do a[#a+1]=x end end
        function DeepCopyTable(t) local o={} for k,v in pairs(t) do o[k]=v end return o end
        function IsGameStateEligible(r,q) return not q.never end
        function GetRewardStoreData() return DeepCopyTable(STORE) end
        function ChooseNextRewardStore(run) run.NextRewardStoreName=slot==1 and "RunProgress" or "MetaProgress" return run.NextRewardStoreName end
        function SetupRoomReward(run,room,chosen,args) if args.ChosenRewardType=="Boon" then room.ForceLootName=slot==1 and "HeraUpgrade" or "ZeusUpgrade" end end
        function CreateDoorRewardPreview(w) drawn=drawn or {} drawn[#drawn+1]=w end
        for _,n in ipairs({"ShipsSteeringWheelChoicePresentation","ShipsSteeringWheelSelectionPresentation","StartEncounterEffects","DestroyDoorRewardPresenation","ExitDoorUnlockedPresentation","DirectionHintPresentation","UseableOn","UseableOff","RecordObjectState","SetupObstacle","Destroy","LoadVoiceBanks","LoadPackages"}) do game[n]=function() end end
        function HasHeroTraitValue() return false end
        nid=700
        function SpawnObstacle() nid=nid+1 return nid end
        function GetIdsByType() return {600} end
        function waitUntil() coroutine.yield() end
        function notifyExistingWaiters() end
        function GetEligibleLootNames() return slot==3 and {"ZeusUpgrade"} or {"ZeusUpgrade","HeraUpgrade"} end
        LootData=LootData or {} LootData.HeraUpgrade={GodLoot=true} LootData.ZeusUpgrade={GodLoot=true}
        ObstacleData=ObstacleData or {} ObstacleData.ShipsSteeringWheelLeft={Name="L"} ObstacleData.ShipsSteeringWheelRight={Name="R"}
        STORE={{Name="Boon",AllowDuplicates=true},{Name="MaxHealthDrop"},{Name="RoomMoneyDrop"},{Name="StackUpgrade",GameStateRequirements={never=(slot==2)}},{Name="MaxManaDrop"}}
        RoomData=RoomData or {} EncounterData=EncounterData or {}
]=====] .. assert(files["wheel_local"],"Run tools/runtests.py with local game scripts")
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
    env.config=run(env,"config.lua")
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
    assert(load(WHEELSRC,'@wheels','t',env))() local more={} for name in pairs(files) do if name:sub(1,2)=="x_" then more[#more+1]=name end end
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
    local tally={}
    for round,plan in ipairs({{"Boon","MaxHealthDrop"},{"RoomMoneyDrop"},{"StackUpgrade","Boon"},{"MaxManaDrop","RoomMoneyDrop"}}) do
        for _,late in ipairs({false,true}) do
            local encs={}
            for i,p in ipairs(peers) do
                local r=p.CurrentRun.CurrentRoom
                p.EncounterData.WheelFight={Name="WheelFight",TwoRewardChoiceChance=0.5}
                local e1,e2={Name="WheelFight"},{Name="WheelFight"}
                r.Encounters={e1,e2} encs[i]=late and e2 or e1 r.Encounter=encs[i]
                p.MapState.ActiveObstacles={[600]={ObjectId=600,Name="C"}}
                p.CurrentRun.RewardStores={RunProgress=p.DeepCopyTable(p.STORE),MetaProgress=p.DeepCopyTable(p.STORE)}
                p.CurrentRun.RewardPriorities={} p.CurrentRun.NumRerolls=0 p.drawn={}
                p.MP_Sync.route.runId="test" p.MP_Sync.hostRoute.runId="test"
                if i==1 then p.CurrentRun.RewardPriorities=nil end
                if i==1 then p.CurrentRun.RewardPriorities={} p.RandomChance=nil end
            end
            -- the host's plan
            local k=0
            h.RandomChance=function() return #plan==2 end
            local real=h.ChooseRoomReward0 or h.ChooseRoomReward h.ChooseRoomReward0=real
            h.ChooseRoomReward=function() k=k+1 return plan[k] end
            for i=2,count do local p=peers[i] p.thread(p.ShipsEncounterSetup,encs[i]) end
            advance(30,true)
            for i=2,count do assert(#peers[i].drawn==0,"wheels before the host's") end
            h.thread(h.ShipsEncounterSetup,encs[1])
            advance(30,true)
            assert(#h.drawn==#plan)
            for i=2,count do
                local p=peers[i]
                assert(#p.drawn==#plan,"player "..i.." has "..#p.drawn.." wheels, host "..#plan.." round "..round)
                for j,kind in ipairs(plan) do
                    local w=p.drawn[j]
                    if kind=="StackUpgrade" and i==2 then assert(w.ChosenRewardType~="StackUpgrade" and w.ChosenRewardType,"ineligible reward given")
                    else assert(w.ChosenRewardType==kind,"player "..i.." wheel "..j.." "..tostring(w.ChosenRewardType).." not "..kind) end
                    if kind=="Boon" then assert(w.ForceLootName==(i==3 and "ZeusUpgrade" or "HeraUpgrade"),"god "..i.." "..tostring(w.ForceLootName)) end
                    assert(w.RewardStoreName=="RunProgress")
                end
                assert(p.MP_Sync.wheels==nil)
                assert(#p.CurrentRun.RewardStores.RunProgress==#p.STORE-#plan,"deck "..#p.CurrentRun.RewardStores.RunProgress)
                -- the host left: no wait, own wheels
            end
            for i=2,count do peers[i].MP_Sync.hostRoute.wheels=nil end
        end
    end
    print("wheels",count,"passed")
end
