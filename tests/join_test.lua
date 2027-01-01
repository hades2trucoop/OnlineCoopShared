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
    if files["game/vows.lua"] then run(env,"game/vows.lua") run(env,"game/contract.lua") end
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

local extra=[[
    Color.Black={}
    entered,restored,unlocked,blocks={},{},0,{}
    function FadeOut() end
    function AddInputBlock(a) blocks[a.Name]=true end
    function RemoveInputBlock(a) blocks[a.Name]=nil end
    function AddTimerBlock() end
    function RemoveTimerBlock() end
    function GetRunDepth(r) return 1+#r.RoomHistory end
    function HandleEncounterPreSpawns(enc,fn) return fn(enc) end
    function StartRoom(run,room) entered[#entered+1]={room=room.Name,party=MP_Sync.partySize(),d=GetRunDepth(run)} end
    function DoUnlockRoomExits() unlocked=unlocked+1 end
    function RestoreUnlockRoomExits(run,room) restored[#restored+1]=room.Name DoUnlockRoomExits(run,room) end
    function RequestSave() saved=CurrentRun end
    function StartNewRun() CurrentRun={Hero={ObjectId=1,Health=50,MaxHealth=50,Weapons={WeaponAxe=true}},RoomHistory={},ProjectileRecord={}} CurrentRun.CurrentRoom=ChooseStartingRoom() return CurrentRun end
    function ChooseStartingRoom() return {Name="F_Opening01"} end
    CurrentHubRoom=nil
    function GetNumShrineUpgrades(n) return GameState.ShrineUpgrades[n] or 0 end
    function GetShrineUpgradeChangeValue(n) return 0 end
    function UseableOn(a) enabledDoor=a.Id end
    function UseDreamRunDoor(door,args) dreams=(dreams or 0)+1 return args end
    function UseEscapeDoor() outside=(outside or 0)+1 StartNewRun() end
    RoomData={F_Opening01={Name="F_Opening01"},F_Combat08={Name="F_Combat08"},F_Combat01={Name="F_Combat01"},F_Boss01={Name="F_Boss01"}}
    EncounterData={GeneratedF={Name="GeneratedF",EncounterType="Default"},BossHecate01={Name="BossHecate01",EncounterType="Boss"}}
    function CreateRoom(d,a) local r=DeepCopyTable(d) return r end
    function SetupEncounter(d) return DeepCopyTable(d) end
    function SetupRoomReward() end
    function UpdateRunHistoryCache() end
    function CleanupEnemies() ActiveEnemies={} RequiredKillEnemies={} end
    function RunShopGeneration() end
    function RandomSetNextInitSeed() end
    function ValidateCheckpoint() end
    function CreateDevSaveName() return "x" end
    function IsInputAllowed() return not next(blocks) end
    function FadeIn() end
    function HandleEnemySpawns(e) spawnedFor=e.Name fights=(fights or 0)+1 end
    ActiveScreens={}
    loaded={}
    function LoadMap(a) loaded[#loaded+1]=a.Name arrive=a.Name end
    function LoadPackages(a) packages=packages or {} packages[#packages+1]=a.Name end
    WeaponSets={HeroPrimaryWeapons={"WeaponStaffSwing","WeaponAxe"}}
    WeaponData={WeaponStaffSwing={SwapAnimations={MelinoeIdle="Melinoe_Staff_Idle",MelinoeRun="Melinoe_Staff_Run_FireLoop",MelinoeStop="Melinoe_Staff_Run_End"}},WeaponAxe={SwapAnimations={MelinoeIdle="Melinoe_Axe_Idle",MelinoeRun="Melinoe_Axe_Run_FireLoop"}}}
    function GetWeaponDataValue(a) if a.WeaponName=="WeaponAxe" then return ({FireGraphic="Melinoe_Axe_Attack1_Fire",ChargeStartAnimation="Melinoe_Axe_Attack1_Start",Projectile="ProjectileAxeSwing1",FireFx="AxeSwipe1_Demeter"})[a.Property] end return {} end
    exitsOk=true used={}
    function AssignRoomToExitDoor(d,r) d.Room=r end
    function CreateDoorRewardPreview() end
    function DestroyDoorRewardPresenation() end
    function RefreshUseButton() end
    function CheckRoomExitsReady() return exitsOk end
    function CheckSpecialDoorRequirement(door) if door and door.HealthCost and CurrentRun.Hero.Health<=door.HealthCost then return "ExitBlockedByHealthReq" end end
    function AttemptUseDoor(door) if door.InUse then return end if door.HealthCost and CurrentRun.Hero.Health<=door.HealthCost then refused=(refused or 0)+1 return end door.InUse=true used[#used+1]=door.ObjectId LeaveRoom(CurrentRun,door) end
    function LeaveRoom(run,door) run.CurrentRoom.Leaving=true end
    function OnWeaponCharging(a) charging=a[1] end
    fx={} anyFx="AxeSwipe1"
    SessionState=SessionState or {} SessionState.PropertyChangeList={}
    function CreateAnimation(a) a.kind="make" a.at=pos[a.DestinationId] fx[#fx+1]=a end
    local make=CreateProjectileFromUnit
    function CreateProjectileFromUnit(a)
        a.at=pos[a.DestinationId]
        local id=make(a)
        local list=a.Id==1 and CurrentRun.Hero.HeroTraitValuesCache.OnProjectileCreationFunction or {}
        for _,x in ipairs(list) do game[x.Name]({name=a.Name,ProjectileId=700+id,triggeredById=1,LocationX=a.at and a.at.X,LocationY=a.at and a.at.Y}) end
        return id
    end
    function StopAnimation(a) a.kind="stop" fx[#fx+1]=a end
    function SetThingProperty(a) a.kind="thing" fx[#fx+1]=a end
    function GetBaseDataValue() return 0 end
    function GetDerivedPropertyChangeValues(a) if a.WeaponName=="WeaponAxe" then return {PropertyChanges={DetonateFx="IceBoom",DamageLow=5,Damage=90},ThingPropertyChanges={Graphic="AxeIce"}} end return {} end
    pos[5]={X=777,Y=3,angle=0}
    function OnWeaponChargeCanceled() end
    function KillHero() CurrentRun.Hero.IsDead=true end
]]
-- what the game's own save keeps: plain values only, and no table twice
local function save(p)
    local seen={}
    local function copy(v,path)
        local ty=type(v)
        if ty=="table" then
            assert(not seen[v],"saved twice: "..path) seen[v]=true
            local c={} for k,x in pairs(v) do assert(type(k)=="string" or type(k)=="number") c[k]=copy(x,path.."."..tostring(k)) end
            return c
        end
        assert(ty=="number" or ty=="string" or ty=="boolean","bad save "..path)
        return v
    end
    return copy(p.CurrentRun,"run")
end

local function step(n)
    for i=1,n do
        now=now+0.03
        for j=#queue,1,-1 do
            local q=queue[j]
            if q.time<=now then
                if peers[q.dest] then table.insert(peers[q.dest].packets,q) end
                table.remove(queue,j)
            end
        end
        for _,p in pairs(peers) do
            p.MP_Sync.tick()
            p.resumeTasks()
            if p.arrive then
                local name=p.arrive p.arrive=nil
                assert(p.CurrentRun.CurrentRoom.Name==name,tostring(p.CurrentRun.CurrentRoom.Name).." vs "..tostring(name))
                p.blocks={} p.CurrentHubRoom=nil
                p.pos[1]={X=0,Y=0,angle=0}
                p.MP_Sync.onMapLoad(name)
                p.StartRoom(p.CurrentRun,p.CurrentRun.CurrentRoom)
                p.thread(p.HandleEnemySpawns,p.CurrentRun.CurrentRoom.Encounter)
            end
            assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | "))
        end
    end
end
local function run(d,room,enc,weapon)
    local r={Hero={ObjectId=1,Health=50,MaxHealth=50,Weapons={[weapon or "WeaponStaffSwing"]=true}},RoomHistory={},CurrentRoom={Name=room,Encounter={Name=enc or "GeneratedF",InProgress=true}},ProjectileRecord={}}
    for i=1,d-1 do r.RoomHistory[i]={Name="old"..i} end
    return r
end
local function boot(i,r)
    local p=peer(i)
    assert(load(extra,"@extra","t",p))()
    p.config.PlayerName="P"..i
    p.CurrentRun=r
    p.pos[1]={X=0,Y=0,angle=0}
    p.MP_Sync.installHooks() p.MP_Sync.mapName=r and r.CurrentRoom and r.CurrentRoom.Name
    peers[i]=p
    return p
end
local function meet(a,b)
    queue,peers={}, {}
    boot(1,a) boot(2,b)
    assert(peers[1].MP_Net.host(27777,"P1"))
    assert(peers[2].MP_Net.join("10.0.0.1",27777,"P2"))
    step(60)
    return peers[1],peers[2]
end
-- Dream paths are rolled independently. No local door or late hello may split the group.
do
    queue,peers={},{}
    local h,g,b=boot(1,run(1,"Hub_Main")),boot(2,run(1,"Hub_Main")),boot(3,run(1,"Hub_Main"))
    for _,p in ipairs(peers) do p.CurrentHubRoom=p.CurrentRun.CurrentRoom end
    assert(h.MP_Net.host(27777,"P1"))
    for _,p in ipairs({g,b}) do assert(p.MP_Net.join("10.0.0.1",27777,"Guest")) end
    step(70)
    for _,p in ipairs(peers) do assert(p.MP_Net.count()==3) end
    g.UseDreamRunDoor({ObjectId=83},{})
    assert(not g.dreams and g.enabledDoor==83,"guest raced host")
    assert(h.UseDreamRunDoor({},42)==42 and h.dreams==1)
    local S=h.MP_Sync
    local r={CurrentRoom={Name="Dream_Intro"}}
    assert(not S.applyDream(r,"N") and not S.applyDream(r,"Z"))
    local prev={dr=true,path="HN"}
    assert(not S.acceptDreamStart(prev,{dr=true,path="H"}))
    assert(not S.acceptDreamStart(prev,{dr=true,path="HFP"}))
    assert(not S.acceptDreamStart(prev,{}))
    assert(S.acceptDreamStart(prev,{dr=true,path="HNF"}))
    assert(S.acceptDreamStart(prev,prev))
    assert(not S.applyDream(r,"HNN") and not S.applyDream(r,"GHGO") and not S.applyDream(r,{}))
    assert(S.applyDream(r,"H") and #r.DreamBiomePool==7)
    r.CurrentRoom={Name="Dream_PostBoss01"}
    assert(not S.applyDream(r,"HH") and not S.applyDream(r,"GI"))
    assert(S.applyDream(r,"HN") and #r.DreamBiomePool==6 and r.CurrentRoom.NextRoomSet[1]=="N")
    r.CurrentRoom={Name="Dream_PostBoss02"}
    assert(S.applyDream(r,"HNF") and #r.DreamBiomePool==5)
    r.CurrentRoom={Name="Dream_PostBoss03"}
    assert(S.applyDream(r,"HNFQ") and #r.DreamBiomePool==4)
    for _,p in ipairs(peers) do
        p.CurrentHubRoom=nil
        p.CurrentRun.IsDreamRun=true
        p.CurrentRun.MPDreamParty=true
        p.MP_Sync.route.runId="d84"
    end
    S.route.start={e="start",run="d84",dr=true,room="Dream_Intro"}
    for i,z in ipairs({"H","N","F","Q"}) do
        local name=i==1 and "Dream_Intro" or "Dream_PostBoss0"..(i-1)
        for _,p in ipairs(peers) do p.CurrentRun.CurrentRoom={Name=name} end
        S.selectDream(function() h.CurrentRun.CurrentRoom.NextRoomSet={z} end)
        step(12)
        h.MP_Net.sendEvent({e="start",run="d84",dr=true,path="",again=true})
        step(12)
        for _,p in ipairs({g,b}) do
            local sync=p.MP_Sync
            assert(sync.hostRoute.start.path==("HNFQ"):sub(1,i),"stale update displaced route")
            sync.refreshDream()
            assert(p.CurrentRun.MPDreamPath==h.CurrentRun.MPDreamPath and p.CurrentRun.CurrentRoom.NextRoomSet[1]==z,"guest mismatch")
        end
    end
    local voice={GameStateRequirements={ChanceToPlay=0.5,Other=true}}
    local args={VoiceLines={GlobalVoiceLines="HypnosPostBossVoiceLines"},OverlayAnim="HypnosOverlay"}
    local function speech(_,a)
        assert(a~=args and a.VoiceLines.GameStateRequirements.Other and a.VoiceLines.GameStateRequirements.ChanceToPlay==nil)
        return true
    end
    local played=0
    for n=1,40 do
        local results={}
        for j,p in ipairs(peers) do
            p.GlobalVoiceLines={HypnosPostBossVoiceLines=voice}
            p.MP_Sync.route.runId=tostring(n)
            results[j]=p.MP_Sync.dreamSpeech(speech,{},args) or false
            p.MP_Sync.route.runId="d84"
        end
        assert(results[1]==results[2] and results[2]==results[3])
        if results[1] then played=played+1 end
    end
    assert(played>0 and played<40 and voice.GameStateRequirements.ChanceToPlay==0.5)
    local boss={Name="O_Boss01",ExitsUnlocked=true,Encounter={Completed=true},UseRecord={}}
    local run=h.CurrentRun
    run.CurrentRoom=boss run.EnteredBiomes=2 run.BiomeVisitOrder={"G","O"}
    h.GameData={FullRunBiomeCount=4} h.RoomSets={Dream={[3]="Dream_PostBoss02"}}
    h.RoomData.Dream_PostBoss02={Name="Dream_PostBoss02"}
    local count=0
    h.thread=function(fn,...) fn(...) end
    h.CreateRoom=function(room) return room end
    h.LeaveRoom=function(r,door) assert(door.Room.Name=="Dream_PostBoss02") count=count+1 end
    assert(not S.dreamBossClear(run,boss))
    h.MP_Party.down=true
    boss.Encounter.Completed=false assert(not S.dreamBossClear(run,boss)) boss.Encounter.Completed=true
    assert(S.dreamFinish(function() error("unexpected pickup") end))
    local mate={ir=true,fr="old",dp=h.GetRunDepth(run)+1,m="Dream_PostBoss02",t=h.MP_Net.now()}
    S.remote={[2]=mate}
    S.dreamFollow() assert(count==0)
    mate.fr="d84" mate.dn=true S.dreamFollow() assert(count==0)
    mate.dn=nil S.dreamFollow() S.dreamFollow()
    assert(count==1 and not boss.UseRecord.DreamPointsDrop and h.MP_Party.down)
    for _,p in ipairs(peers) do p.MP_Net.stop() end
end
do
    queue,peers={},{}
    local h,g=boot(1,run(1,"Hub_Main")),boot(2,run(1,"Hub_Main"))
    h.CurrentHubRoom=h.CurrentRun.CurrentRoom
    assert(h.UseDreamRunDoor({},123)==123 and h.dreams==1)
    assert(h.MP_Net.host(27777,"P1"))
    assert(h.UseDreamRunDoor({},456)==456 and h.dreams==2)
    h.CurrentHubRoom=nil h.CurrentRun.IsDreamRun=true
    assert(g.MP_Net.join("10.0.0.1",27777,"P2")) step(60)
    assert(not g.MP_Net.role and g.MP_Net.status:find("Dream") and h.MP_Net.count()==1,"joined a dreaming host")
    g.CurrentRun.IsDreamRun=true
    assert(not g.MP_Net.join("10.0.0.1",27777,"P2") and not g.MP_Net.host(27777,"P2"))
    h.CurrentHubRoom=h.CurrentRun.CurrentRoom g.CurrentHubRoom=g.CurrentRun.CurrentRoom
    assert(g.MP_Net.join("10.0.0.1",27777,"P2")) step(60)
    assert(h.MP_Net.count()==2,"stale Dream flag blocked lobby in hub "..tostring(g.MP_Net.status).." "..tostring(h.MP_Net.status))
    g.CurrentHubRoom=nil g.MP_Sync.onMapLoad("F_Combat01")
    assert(not g.MP_Net.role,"loaded Dream remained connected")
    g.CurrentHubRoom=g.CurrentRun.CurrentRoom g.CurrentRun.IsDreamRun=nil
    assert(g.MP_Net.join("10.0.0.1",27777,"P2"))
    assert(g.UseDreamRunDoor({},789)==789 and not g.MP_Net.role,"pending join crossed Dream door")
    h.MP_Net.stop() g.MP_Net.stop()
end
local function together(h,g,d)
    local s,t=h.MP_Sync,g.MP_Sync
    assert(s.route.runId and s.route.runId==t.route.runId,"not in one run")
    assert(h.GetRunDepth(h.CurrentRun)==d and g.GetRunDepth(g.CurrentRun)==d,"rooms count differently "..g.GetRunDepth(g.CurrentRun))
    assert(g.CurrentRun.CurrentRoom.Name==h.CurrentRun.CurrentRoom.Name)
    assert(s.room.key==t.room.key,"keys "..tostring(s.room.key).." "..tostring(t.room.key))
    assert(s.partySize()==2 and t.partySize()==2,"party")
    assert(next(s.ghosts) and next(t.ghosts),"unseen")
end
-- 1. what happened on Christmas Eve: both in runs of their own, the same first room
for _,case in ipairs({{1,"F_Opening01",1,"F_Opening01"},{5,"F_Combat08",2,"F_Combat01"},{2,"F_Combat01",7,"F_Combat08"}}) do
    local h,g=meet(run(case[1],case[2]),run(case[3],case[4],nil,"WeaponAxe"))
    step(200)
    assert(not h.MP_Sync.route.runId and #g.loaded==0,"joined in the middle of a fight")
    assert(g.MP_Sync.ghosts[1]==nil or g.MP_Sync.ghosts[1].label:find("own run"))
    for _,x in pairs(g.MP_Sync.ghosts) do assert(not x.label:find("%d/%d"),"Life above a player") end
    h.CurrentRun.CurrentRoom.Encounter.Completed=true
    g.ActiveScreens.Boon={} step(200) assert(#g.loaded==0,"moved while choosing a boon")
    g.ActiveScreens={} step(200)
    assert(#g.loaded==1,"not moved "..#g.loaded)
    together(h,g,case[1])
    step(60)
    assert(g.CurrentRun.CurrentRoom.Encounter.SpawnsSkipped,"the won fight started again")
    assert(g.CurrentRun.Hero.Weapons.WeaponAxe,"lost its own weapon")
    step(300) assert(#g.loaded==1 and #h.loaded==0,"moved twice")
    -- the save remembers the shared run
    g.RequestSave({StartNextMap="x"}) assert(g.CurrentRun.MPRun and g.CurrentRun.MPRun.run==h.MP_Sync.route.runId)
    -- the friend's own attack, weapon and shot
    local gh=g.CurrentRun.Hero
    local function made(args)
        local list=assert(gh.HeroTraitValuesCache.OnProjectileCreationFunction,"not listening")
        assert(#list==1,"listed "..#list)
        g[list[1].Name](args)
    end
    g.fx,h.fx={},{}
    gh.HeroTraitValuesCache={} step(3)
    g.CheckPlayerOnFirePowers({OwnerTable=gh,name="WeaponAxe",ProjectileName="ProjectileAxeSwing1"})
    g.pos[900]={X=g.pos[1].X,Y=g.pos[1].Y,angle=0}
    made({name="ProjectileAxeSwing1",ProjectileId=900,triggeredById=1,WeaponName="WeaponAxe",LocationX=g.pos[1].X,LocationY=g.pos[1].Y})
    step(8)
    local a=h.animations
    assert(a[#a]=="Melinoe_Axe_Attack1_Fire",tostring(a[#a]))
    local shot=h.shots[#h.shots]
    local ghost=h.MP_Sync.ghosts[2].id
    local function has(p,kind,name,id)
        for _,x in ipairs(p.fx) do if x.kind==kind and x.Name==name and (not id or x.DestinationId==id) then return x end end
    end
    assert(shot and shot.Name=="ProjectileAxeSwing1" and shot.DamageMultiplier==0 and shot.Id==ghost)
    -- the weapon's own effect, and the shot as the boon made it
    assert(has(h,"make","AxeSwipe1_Demeter",ghost),"no swipe")
    assert(shot.ThingProperties.Graphic=="AxeIce" and shot.DataProperties.DetonateFx=="IceBoom" and shot.DataProperties.Damage==0)
    assert(shot.DataProperties.DamageLow==nil and not shot.DestinationId)
    -- a script's shot somewhere else starts there
    -- a shot that starts at a bone of its owner closed the game when it was a friend's
    do local before=#h.shots g.CreateProjectileFromUnit({Name="ProjectileSuitGrenade",Id=1,Angle=45,DataProperties={StartFx="Puff"}}) step(10)
        local x=h.shots[#h.shots] assert(#h.shots>before and x.Name=="ProjectileSuitGrenade" and x.Id~=1,"no grenade")
        assert(x.DataProperties.StartAtMarker=="null" and x.DataProperties.StartFx=="null","starts at a bone")
        assert(has(h,"make","Puff")) end
    g.CreateProjectileFromUnit({Name="ZeusBolt",Id=1,DestinationId=5,FireFromTarget=true,Angle=45,DamageMultiplier=3})
    step(8)
    local bolt=h.shots[#h.shots]
    assert(bolt.Name=="ZeusBolt" and bolt.FireFromTarget and bolt.Angle==45 and bolt.at.X==777 and bolt.DamageMultiplier==0)
    -- effects on the player, on a shared enemy, on a spot; not on the screen, and nothing comes back
    g.CreateAnimation({Name="MelDodgeFx",DestinationId=1,OffsetZ=5})
    g.CreateAnimation({Name="PerfectShotShroud",UseScreenLocation=true})
    g.CreateAnimation({Name="SomeEnemyFx",DestinationId=5})
    g.CreateAnimation({Name=g.anyFx,DestinationId=5,Scale=2})
    local hu={ObjectId=61,Name="Guard",Health=9} h.pos[61]={X=1,Y=1,angle=0} h.MP_Sync.room.byKey.k1=hu hu.MPSpawnKey="k1" hu.MPReg=h.MP_Sync.room.key
    local gu={ObjectId=62,Name="Guard",Health=9} g.pos[62]={X=1,Y=1,angle=0} g.MP_Sync.room.byKey.k1=gu gu.MPSpawnKey="k1" gu.MPReg=g.MP_Sync.room.key g.ActiveEnemies[62]=gu h.ActiveEnemies[61]=hu
    g.CreateAnimation({Name=g.anyFx,DestinationId=62})
    local before=#g.fx
    step(8)
    assert(has(h,"make","MelDodgeFx",ghost).OffsetZ==5)
    assert(not has(h,"make","PerfectShotShroud") and not has(h,"make","SomeEnemyFx"))
    assert(has(h,"make",g.anyFx,61),"not on the shared enemy")
    local spot for _,x in ipairs(h.fx) do if x.Name==g.anyFx and x.at and x.at.X==777 and x.Scale==2 then spot=x end end assert(spot,"not on the spot")
    assert(#g.fx==before,"it came back")
    -- a mark on an enemy ends for friends too: when it is over, and when the enemy falls
    for _,p in ipairs({h,g}) do p.EffectData=p.EffectData or {} p.EffectData.LabMark={Vfx=g.anyFx,StopVfxesPreventChain={g.anyFx}} p.MP_Avatar.statuses=nil end
    assert(not has(h,"stop",g.anyFx,61),"ended too soon")
    g.StopAnimation({Names={g.anyFx},DestinationId=62}) step(5) assert(has(h,"stop",g.anyFx,61),"the mark stays with friends")
    h.fx={} step(10) g.CreateAnimation({Name=g.anyFx,DestinationId=62}) step(5) assert(has(h,"make",g.anyFx,61) and not has(h,"stop",g.anyFx,61))
    hu.IsDead=true step(5) assert(has(h,"stop",g.anyFx,61),"the mark outlives the enemy") hu.IsDead=nil
    -- the same mark from this player stays
    g.StopAnimation({Name=g.anyFx,DestinationId=62}) step(20) h.fx={} g.CreateAnimation({Name=g.anyFx,DestinationId=62}) step(5) assert(has(h,"make",g.anyFx,61))
    hu.ActiveEffects={LabMark=1} g.StopAnimation({Name=g.anyFx,DestinationId=62}) step(5) assert(not has(h,"stop",g.anyFx,61),"took this player's own mark") hu.ActiveEffects=nil
    g.StopAnimation({Name="MelDodgeFx",DestinationId=1}) step(5) assert(has(h,"stop","MelDodgeFx",ghost))
    -- aspect and outfit, also on a body made later
    g.SetThingProperty({Property="GrannyTexture",Value="Models/Melinoe/Dress",DestinationId=1}) step(5)
    local function dressed() for _,x in ipairs(h.fx) do if x.kind=="thing" and x.Value=="Models/Melinoe/Dress" and x.DestinationId==h.MP_Sync.ghosts[2].id then return true end end end
    assert(dressed(),"no outfit")
    h.MP_Sync.destroyAllGhosts() h.fx={} step(5) assert(dressed(),"outfit lost")
    ghost=h.MP_Sync.ghosts[2].id
    -- enemies: whoever is near, but nobody who can't be targeted
    h.pos[61]={X=h.pos[1].X+10,Y=0,angle=0} h.pos[ghost].X=h.pos[1].X+5000
    local hh=h.CurrentRun.Hero
    hu.ActivationFinished=true hu.CombatKey="Guard:9"
    hh.UntargetableFlags={} assert(h.MP_Guard.aimable(2)==ghost)
    hh.UntargetableFlags={UseLoot=true} assert(h.GetTargetId(hu,{})==ghost,"nobody left to go after")
    hh.UntargetableFlags={}
    -- attacks on a spot near the player: near the friend, when the friend is who they go for
    local spotAt={CreateOwnTargetFromOriginalTarget=true}
    h.pos[61].X=h.pos[1].X+4900
    assert(h.pos[h.GetTargetId(hu,spotAt)].X==h.pos[ghost].X,"aimed beside the wrong player")
    assert(hu.AimSlot==2 and hh.ObjectId==1 and next(hh.UntargetableFlags)==nil)
    h.pos[61].X=h.pos[1].X+10
    assert(h.pos[h.GetTargetId(hu,spotAt)].X==h.pos[1].X and hu.AimSlot==1,"aimed beside the far one")
    gh.UntargetableFlags={UseLoot=true} step(5) assert(h.MP_Guard.aimable(2)==nil,"went after someone choosing a boon")
    gh.UntargetableFlags={} step(5) assert(h.MP_Guard.aimable(2)==h.MP_Sync.ghosts[2].id)
    h.MP_Sync.room.byKey.k1,g.MP_Sync.room.byKey.k1,g.ActiveEnemies[62],h.ActiveEnemies[61]=nil
    -- the save holds none of it
    g.RequestSave({}) assert(#(gh.HeroTraitValuesCache.OnProjectileCreationFunction or {})==0)
    shot={Id=h.MP_Sync.ghosts[2].id}
    local u={Health=10,Name="Guard",ObjectId=77}
    h.DamageEnemy(u,{DamageAmount=5,AttackerId=shot.Id}) assert(u.Health==10,"a drawn shot hurt")
    h.DamageEnemy(u,{DamageAmount=5,AttackerId=1}) assert(u.Health==5)
    g.charging({OwnerTable=g.CurrentRun.Hero,name="WeaponAxe"}) step(5)
    assert(a[#a]=="Melinoe_Axe_Attack1_Start")
    step(80) assert(h.MP_Sync.ghosts[2].anim=="idle")
    for i=1,30 do g.pos[1].X=g.pos[1].X+16 step(1) end
    assert(a[#a]=="Melinoe_Axe_Run_FireLoop",tostring(a[#a]))
    step(80) assert(h.MP_Sync.ghosts[2].anim=="idle")
    local got for _,n in ipairs(h.packages) do got=got or n=="WeaponAxe" end assert(got,"no art")
    -- the line of a held attack, also when it only comes on the way
    local get,show=g.GetWeaponDataValue,false
    g.GetWeaponDataValue=function(x) if x.WeaponName~="WeaponStaffBall" then return get(x) end
        return ({ShowFreeAimLine=show,AimLineAnimation="AuraAimLine",ChargeTime=0.6,AimLineDistanceOverride=800,AimLineCountOverride=-1})[x.Property] end
    g.charging({OwnerTable=g.CurrentRun.Hero,name="WeaponStaffBall"}) step(8)
    assert(not h.MP_Sync.ghosts[2].aim) show=true step(12)
    local aim=h.MP_Sync.ghosts[2].aim assert(aim and #aim.ids==1,"no line") 
    g.MP_Avatar.release("WeaponStaffBall") step(6) assert(not h.MP_Sync.ghosts[2].aim,"the line stayed")
    g.GetWeaponDataValue=get
    -- what the charge changed on the shot goes along
    local data=g.GetWeaponData
    g.GetWeaponData=function() return {ChargeWeaponStages={{WeaponProperties={Projectile="OrbitEx"},ProjectileProperties={ArcEnd=-1080}}}} end
    assert(g.MP_Avatar.stageChanges("WeaponTorchSpecial","OrbitEx").ArcEnd==-1080)
    assert(g.MP_Avatar.stageChanges("WeaponTorchSpecial","Orbit")==nil)
    g.GetWeaponData=data
end
-- voting on the route: every door use is a vote, the most votes win
do
    local function start()
        local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
        h.config.RouteVote=true
        h.CurrentRun.CurrentRoom.Encounter.Completed=true
        step(200) together(h,g,3)
        for _,p in ipairs({h,g}) do
            p.exitsOk=true p.used={}
            p.MapState.OfferedExitDoors={}
            for id,rew in pairs({[11]="Gold",[12]="Boon"}) do
                p.MapState.OfferedExitDoors[id]={ObjectId=id,Name="D",ReadyToUse=true,Room={Name=id==11 and "F_Combat01" or "F_Boss01",ChosenRewardType=rew,ForceLootName=rew=="Boon" and "ZeusUpgrade" or nil}}
                p.pos[id]={X=id*50,Y=0,angle=0}
            end
        end
        h.MP_Sync.sendDoors() h.MP_Sync.onRoomCleared() g.MP_Sync.onRoomCleared() step(20)
        return h,g,h.MapState.OfferedExitDoors,g.MapState.OfferedExitDoors
    end
    do
        local h,g=start()
        local sync=g.MP_Sync
        local room=g.CurrentRun.CurrentRoom
        local spots={["wave#1.1"]=true}
        sync.spots[sync.room.key]=spots
        local function pending(inline)
            return coroutine.create(function()
                if inline then
                    sync.entry={thread=coroutine.running(),room=room,stage="StartRoom",start=now,report=now+4}
                end
                sync.awaitSpot("wave#1.2",room.Encounter)
                sync.awaitSpot("wave#1.3",room.Encounter)
            end)
        end
        local loading,parallel=pending(true),pending(false)
        for i=1,20 do
            local host=sync.remote[1]
            host.t=now
            for _,co in ipairs({loading,parallel}) do
                if coroutine.status(co)~="dead" then assert(coroutine.resume(co)) end
            end
            if i==1 then assert(coroutine.status(loading)=="suspended","expected missing host spawn") end
            now=now+0.03
        end
        assert(coroutine.status(loading)=="dead","inline spawn budget exceeded")
        assert(coroutine.status(parallel)=="suspended","parallel wave released early")
        spots["wave#1.2"],spots["wave#1.3"]=true,true
        assert(coroutine.resume(parallel))
        assert(coroutine.status(parallel)=="dead")
        sync.entry=nil
        -- The room tracker was already gone when the guest was still placing enemies.
        spots["wave#1.2"],spots["wave#1.3"]=nil,nil
        local pre=coroutine.create(function()
            g.HandleEncounterPreSpawns(room.Encounter,function(enc)
                sync.awaitSpot("wave#1.2",enc)
                sync.awaitSpot("wave#1.3",enc)
            end)
            -- Next regular wave on the same thread still needs the host.
            spots.done=true
            sync.awaitSpot("wave#1.2",room.Encounter)
        end)
        for i=1,20 do
            sync.remote[1].t=now
            assert(coroutine.resume(pre))
            now=now+0.03
        end
        assert(spots.done,"F_Combat05 pre-spawns blocked on missing host position")
        assert(coroutine.status(pre)=="suspended","pre-spawn deadline leaked into combat")
        spots["wave#1.2"]=true
        assert(coroutine.resume(pre) and coroutine.status(pre)=="dead")

    end
    local secs=function(s) step(math.ceil(s/0.05)) end
    do
        local h,g,hd,gd=start()
        local s=h.MP_Sync
        local rev=s.route.doorsDone[3].rev
        s.afterReroll(hd[12])
        step(20)
        assert(g.MP_Sync.hostRoute.doorsDone[3].rev>rev)
        s.onPick(2,{run=s.route.runId,fd=3,id=11,rev=rev,rn="F_Combat01",rew="Gold"})
        assert(not s.vote)
        local hr={doors={},doorsDone={}}
        local function send(e,rev,id,n)
            s.stageDoors(hr,{e=e,rev=rev,id=id,n=n,fd=20,rn="O_Test",room="O_Test2"})
        end
        send("doors",2,nil,2) send("door",2,9) send("door",2,9) send("door",1,10)
        assert(not hr.doors[20])
        send("door",2,10) assert(hr.doors[20][10])
        send("doors",3,nil,0) send("door",2,9) assert(not next(hr.doors[20]))
        local l={}
        for i=1,3 do l[i]={ci=i,total=3,row=i,rn="P_Test",en="Combat"} end
        assert(s.planComplete(l,"P_Test",3,true))
        l[2].row=1 assert(not s.planComplete(l,"P_Test",3,true))
        l[2]=nil assert(not s.planComplete(l,"P_Test",3,true))
        local enc={Name="ArachneCombatF"}
        local room={Encounter=enc,SpawnRewardOnId=12,CoocoonIds={11,12}}
        local r={ref=room}
        local o={ObjectId=12,OnDeathFunctionName="SpawnRoomReward",OnDeathFunctionArgs={NofifyWaitersName="ArachneRewardFound"}}
        h.MapState.ActiveObstacles={[12]=o}
        local count=0
        h.Kill=function(t) assert(t==o) count=count+1 end
        s.tryCocoon(r) assert(count==0)
        r.waitCocoon=enc
        s.tryCocoon(r) s.tryCocoon(r) assert(count==1)
    end

    -- one vote moves nobody; agreement does, after a moment
    local h,g,hd,gd=start()
    assert(g.MP_Sync.voteRules,"the host's rule isn't known")
    h.AttemptUseDoor(hd[11]) secs(20)
    assert(#h.used==0 and #g.used==0,"left on one vote")
    assert(g.MP_Sync.voteOf(1)=="Gold" and g.MP_Sync.voteText():match("1 of 2"),tostring(g.MP_Sync.voteText()))
    g.AttemptUseDoor(gd[11]) step(8) assert(#h.used==0,"no time to change")
    do -- everyone reads which room it is, right after "Everyone has voted", before the party goes
        local said={}
        for i=1,600 do step(1) for k,p in ipairs({h,g}) do
            local t=p.MP_Sync.voteText()
            if t=="Room selected - Gold" and not said[k] then said[k]=i assert(#p.used==0,"no time to read it") end end end
        assert(said[1] and said[2] and math.abs(said[1]-said[2])<=4,"room selected "..tostring(said[1]).." "..tostring(said[2]))
    end
    secs(30) assert(h.used[1]==11 and #h.used==1 and g.used[1]==11 and #g.used==1,"agreed door")
    -- a changed mind before the party goes; the label names the god
    h,g,hd,gd=start()
    g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[12]) step(10)
    assert(h.MP_Sync.voteOf(2)=="Zeus")
    g.AttemptUseDoor(gd[11]) step(30) h.AttemptUseDoor(hd[11])
    secs(30) assert(h.used[1]==11 and #h.used==1,"changed vote")
    -- a tie is drawn by lot, and everyone reads so
    for lot,id in ipairs({11,12}) do
        h,g,hd,gd=start() h.MP_Sync.lot=function(n) assert(n==2) return lot end
        g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[11]) step(12)
        assert(#h.used==0 and g.MP_Sync.voteText()=="A tie - Door selected at random" and h.MP_Sync.voteText()==g.MP_Sync.voteText(),"tie text "..tostring(g.MP_Sync.voteText()))
        secs(40) assert(h.used[1]==id and g.used[1]==id and #h.used==1,"tie")
    end
    -- a changed mind ends the tie
    h,g,hd,gd=start()
    g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[11]) step(10) h.AttemptUseDoor(hd[12]) secs(30) assert(h.used[1]==12 and g.used[1]==12,"tie undone")
    -- whoever has voted is ready, without the button
    h,g,hd,gd=start()
    g.AttemptUseDoor(gd[12]) step(10) assert(h.MP_Sync.isReady(2) and g.MP_Sync.isReady(2) and not h.MP_Sync.isReady(1),"voted but not ready")
    -- a Chaos gate can be voted for by anyone, one that costs health while everyone can pay
    h,g,hd,gd=start()
    hd[12].HealthCost,gd[12].HealthCost=0,0
    g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[12])
    secs(30) assert(h.used[1]==12 and g.used[1]==12,"free gate")
    h,g,hd,gd=start()
    hd[12].HealthCost,gd[12].HealthCost=25,25
    g.CurrentRun.Hero.Health=20 step(20)
    -- a friend can't pay: the vote fails for everyone, nobody pays, and all vote again
    h.CurrentRun.Hero.Health=80
    h.AttemptUseDoor(hd[12]) step(12)
    for _,p in ipairs({h,g}) do assert(p.MP_Sync.voteText()=="P2 can't pay for the gate - vote again","gate text "..tostring(p.MP_Sync.voteText())) end
    assert(h.MP_Sync.vote.count==0 and not h.MP_Sync.isReady(1) and #h.used==0 and h.CurrentRun.Hero.Health==80 and hd[12].HealthCost==25,"votes not cleared")
    h.AttemptUseDoor(hd[12]) step(12) assert(h.MP_Sync.vote.count==0,"the gate still takes votes")
    g.AttemptUseDoor(gd[12]) step(12) assert(g.refused==1 and h.MP_Sync.vote.count==0,"too poor for the gate: the game's own word")
    g.AttemptUseDoor(gd[11]) step(12) assert(g.MP_Sync.voteText()=="Route vote - 1 of 2",tostring(g.MP_Sync.voteText())) secs(20) assert(#h.used==0,"one vote took both")
    h.AttemptUseDoor(hd[11]) secs(30) assert(h.used[1]==11 and g.used[1]==11 and #h.used==1,"the other door, unpaid")
    -- healed in the meantime: now both can go, and both pay
    h,g,hd,gd=start()
    hd[12].HealthCost,gd[12].HealthCost=25,25 h.CurrentRun.Hero.Health,g.CurrentRun.Hero.Health=80,20 step(20)
    h.AttemptUseDoor(hd[12]) step(20) assert(h.MP_Sync.vote.count==0) g.CurrentRun.Hero.Health=60 step(20) h.AttemptUseDoor(hd[12]) step(20) assert(h.MP_Sync.vote.count==1,"all can pay now")
    g.AttemptUseDoor(gd[12]) secs(30) assert(h.used[1]==12 and g.used[1]==12 and gd[12].HealthCost==25,"healed, but no way in")
    -- each world has its own price
    h,g,hd,gd=start()
    hd[12].HealthCost,gd[12].HealthCost=25,40 h.CurrentRun.Hero.Health,g.CurrentRun.Hero.Health=80,30 step(20)
    h.AttemptUseDoor(hd[12]) step(20) assert(h.MP_Sync.vote.count==0 and h.MP_Sync.voteText():find("vote again"),"the friend's own price")
    -- no vote: the host doesn't take a friend along who can't pay
    h.config.RouteVote=false h.MP_Sync.vote=nil h.AttemptUseDoor(hd[12]) secs(5) assert(#h.used==0,"without a vote")
    h,g,hd,gd=start()
    hd[12].HealthCost,gd[12].HealthCost=25,25 h.CurrentRun.Hero.Health,g.CurrentRun.Hero.Health=80,80 step(20)
    g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[12])
    secs(30) assert(h.used[1]==12 and g.used[1]==12 and gd[12].HealthCost==25,"paid gate")
    -- a reroll clears the votes for that door
    h,g,hd,gd=start()
    g.AttemptUseDoor(gd[12]) step(30) assert(h.MP_Sync.vote.count==1)
    hd[12].Room={Name="F_Boss01",ChosenRewardType="Pom"} step(20)
    assert(h.MP_Sync.vote.count==0 and not g.MP_Sync.voteOf(2),"reroll kept the vote")
    -- one vote never takes the others along, however long it stands
    h,g,hd,gd=start()
    h.AttemptUseDoor(hd[12]) secs(60) assert(not h.MP_Sync.isReady(2) and #h.used==0,"one vote took both along")
    g.AttemptUseDoor(gd[12]) step(60) assert(h.used[1]==12 and #h.used==1,"slow after the last vote")
    -- the wheel of a ship waits for everyone
    h,g,hd,gd=start()
    do
        local A,B=h.MP_Signal,g.MP_Signal
        for _,p in ipairs({h,g}) do p.sailed=0 p.HasRoomRequiredObject=nil end
        local function use(p,G) G.useWheel(function() p.sailed=p.sailed+1 end,{ObjectId=5,ReadyToUse=true}) end
        use(h,A) step(20) assert(h.sailed==0,"sailed alone")
        use(g,B) step(20) assert(h.sailed==1 and g.sailed==1,"not together "..h.sailed..g.sailed)
        A.helm,B.helm=nil,nil
        use(g,B) use(g,B) use(g,B) step(10) assert(g.sailed==2 and h.sailed==1,"insisting at the wheel")
        -- a wheel of the last fight, or while the next is on its way, does nothing
        local n=g.sailed
        g.MapState.ShipWheels={[5]={ObjectId=5}} use(g,B) use(g,B) use(g,B) secs(B.WHEEL_WAIT+3) assert(g.sailed==n,"an old wheel")
        g.MapState.ShipWheels=nil g.MP_Sync.wheelsWait=g.CurrentRun.CurrentRoom use(g,B) use(g,B) use(g,B) secs(5) assert(g.sailed==n,"no wheel yet") g.MP_Sync.wheelsWait=nil
        A.helm,B.helm=nil,nil
        use(h,A) secs(A.WHEEL_WAIT-3) assert(h.sailed==1) secs(80) assert(h.sailed==2,"waited forever")
    end
    -- the host may go on without the others by insisting
    for _=1,5 do h.AttemptUseDoor(hd[11]) step(10) end secs(20) assert(#h.used==0,"went ahead at once")
    h.MP_Sync.VOTE_INSIST=0
    h.AttemptUseDoor(hd[11]) step(10) h.AttemptUseDoor(hd[11]) step(10) assert(#h.used==0) h.AttemptUseDoor(hd[11]) step(60)
    assert(h.used[1]==11,"insisting")
    -- a friend who leaves the lobby no longer counts; the vote cast stands
    h,g,hd,gd=start()
    h.AttemptUseDoor(hd[12]) step(20) g.MP_Net.stop() secs(100)
    assert(h.used[1]==12,"stuck on a player who left")
    -- two of three agree and the third never votes: the party goes after a while
    h,g,hd,gd=start()
    h.MP_Net.players[3]={name="Third"}
    local third=setmetatable({slot=3},{__index=h.MP_Sync.remote[2]})
    h.MP_Sync.remote[3]=third h.MP_Sync.cleared[3]=h.MP_Sync.cleared[2]
    h.AttemptUseDoor(hd[12]) step(10) g.AttemptUseDoor(gd[12]) secs(20)
    assert(#h.used==0,"too early") secs(250) assert(h.used[1]==12,"two of three never went")
    -- a single door waits for everyone too: by using it, or with the button
    h,g,hd,gd=start() hd[12]=nil gd[12]=nil
    g.AttemptUseDoor(gd[11]) secs(40) assert(#h.used==0 and #g.used==0,"took everyone along")
    assert(g.MP_Sync.voteText()=="Ready - 1 of 2" and h.MP_Sync.isReady(2),tostring(g.MP_Sync.voteText()))
    h.AttemptUseDoor(hd[11]) step(40) assert(h.used[1]==11,"slow to leave") secs(30) assert(h.used[1]==11 and g.used[1]==11 and #h.used==1,"single door "..tostring(h.used[1])..tostring(g.used[1])..tostring(h.MP_Sync.voteText()))
    -- with the setting off the first pick decides
    h,g,hd,gd=start() h.config.RouteVote=false
    g.AttemptUseDoor(gd[12]) step(60) assert(h.used[1]==12,"first pick")
    -- everyone has to agree
    h,g,hd,gd=start() h.config.RouteVoteRule="all"
    g.AttemptUseDoor(gd[12]) step(30) h.AttemptUseDoor(hd[11]) secs(200)
    assert(#h.used==0 and g.MP_Sync.voteText()=="No agreement yet",tostring(g.MP_Sync.voteText()))
    g.AttemptUseDoor(gd[11]) secs(30) assert(h.used[1]==11 and g.used[1]==11,"agreed at last")
    h,g,hd,gd=start() h.config.RouteVoteRule="all"
    h.MP_Sync.VOTE_INSIST=0 g.AttemptUseDoor(gd[12]) step(30) for _=1,3 do h.AttemptUseDoor(hd[11]) step(10) end secs(30) assert(#h.used==1,"the host can still insist")
    -- the host has the last word, but waits for everyone
    h,g,hd,gd=start() h.config.RouteVoteRule="host"
    h.AttemptUseDoor(hd[12]) secs(20) assert(#h.used==0,"didn't wait") g.AttemptUseDoor(gd[11]) secs(30) assert(h.used[1]==12 and g.used[1]==12,"host's word")
    -- counting
    local S=h.MP_Sync
    local A,B,C={},{},{}
    local function by(...) local t={} for i,x in pairs({...}) do t[i]={door=x} end return {by=t,d=1} end
    assert(S.voteWinner(by(A,B,B))==B)
    do -- three voters, one too poor: it fails as soon as the others have chosen the gate, not before, and not when another door leads
        local cp,ct=S.canPay,S.cantPayText S.canPay=function(slot,d) return d~=C or slot~=3 end S.cantPayText=function(d) return d==C and "P3 can't pay for the gate" end
        local cd=S.cantPay S.cantPay=function(d) return d==C and {3} or {} end
        local function v(a,b,c) return {here={},by={a and {door=a},b and {door=b},c and {door=c}}} end
        assert(not S.gateFails({here={},by={[1]={door=C}}},{1,2,3}),"too early") assert(S.gateFails({here={},by={[1]={door=C},[2]={door=C}}},{1,2,3})=="P3 can't pay for the gate - vote again")
        assert(not S.gateFails({here={},by={[1]={door=C},[2]={door=A}}},{1,2,3}),"one vote is still to come") assert(not S.gateFails({here={},by={[1]={door=C},[2]={door=A},[3]={door=A}}},{1,2,3}),"the other door has more")
        S.canPay,S.cantPayText,S.cantPay=cp,ct,cd S.gateShut=nil end
    local w,t for lot,door in ipairs({A,B}) do S.lot=function() return lot end w,t=S.voteWinner(by(A,B,B,A)) assert(w==door and t) end
    w,t=S.voteWinner(by(C,B,B,A)) assert(w==B and not t)
    A.HealthCost=1e9 w,t=S.voteWinner(by(A,A,B)) assert(w==B and not t,"two votes for a gate that not everyone can pay") assert(S.voteWinner(by(A,A))==nil) A.HealthCost=nil
    S.lot=nil S.lot=function(n) assert(n==3) return 3 end assert(S.voteWinner(by(A,B,C))==C)
end
-- any player picks the door, everyone goes through it
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.config.RouteVote=false
    h.CurrentRun.CurrentRoom.Encounter.Completed=true
    step(200) together(h,g,3)
    local function doors(p)
        p.exitsOk=true p.used={}
        p.MapState.OfferedExitDoors={
            [11]={ObjectId=11,Name="D",ReadyToUse=true,Room={Name="F_Combat01",ChosenRewardType="Gold"}},
            [12]={ObjectId=12,Name="D",ReadyToUse=true,Room={Name="F_Boss01",ChosenRewardType="Pom"}}}
        p.pos[11]={X=500,Y=0,angle=0} p.pos[12]={X=900,Y=0,angle=0}
    end
    doors(h) doors(g)
    h.MP_Sync.sendDoors() step(20)
    -- the friend's door while the host is still busy: it waits, then goes
    h.exitsOk=false
    h.MP_Sync.onRoomCleared() g.MP_Sync.onRoomCleared() step(10)
    g.AttemptUseDoor(g.MapState.OfferedExitDoors[12])
    step(60) assert(#g.used==0 and #h.used==0,"went while the host was busy")
    h.exitsOk=true step(20)
    assert(h.used[1]==12,"host took "..tostring(h.used[1]))
    -- another door pressed meanwhile changes nothing
    h.AttemptUseDoor(h.MapState.OfferedExitDoors[11]) assert(#h.used==1,"two doors at once")
    step(320) -- this stand-in LeaveRoom sends no encounter, so that wait runs out
    assert(g.used[1]==12 and #g.used==1,"friend took "..tostring(g.used[1]))
    assert(h.MP_Sync.route.exits[3].room=="F_Boss01")
end
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.config.RouteVote=false
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200)
    for _,p in ipairs({h,g}) do p.exitsOk=true p.used={} p.pos[11]={X=500,Y=0,angle=0} p.MapState.OfferedExitDoors={[11]={ObjectId=11,Name="D",ReadyToUse=true,Room={Name="F_Combat01"}}} end
    h.MP_Sync.sendDoors() h.MP_Sync.onRoomCleared() g.MP_Sync.onRoomCleared()
    h.config.AnyonePicksDoor=false step(10)
    g.AttemptUseDoor(g.MapState.OfferedExitDoors[11]) step(100)
    assert(#h.used==0 and #g.used==0)
    -- the host's own pick takes the friend along, once their screens are closed
    g.ActiveScreens.Boon={}
    h.AttemptUseDoor(h.MapState.OfferedExitDoors[11]) step(100)
    assert(#h.used==1 and #g.used==0,"dragged out of a boon choice")
    step(320) assert(#g.used==0) g.ActiveScreens={} step(60) assert(#g.used==1,"left behind")
end
-- someone of the same run who ended up in another room is brought back
do
    local h,g=meet(run(5,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,5)
    g.CurrentRun.CurrentRoom={Name="F_Boss01",Encounter={Name="BossHecate01"}} g.MP_Sync.mapName="F_Boss01"
    local n=#g.loaded
    step(400) assert(#g.loaded==n,"too eager")
    step(1200) assert(#g.loaded==n+1,"left behind "..#g.loaded)
    together(h,g,5)
end
-- 2. a friend in the Crossroads heads out straight into the host's room
do
    local hub={Name="Hub_Main"}
    local h,g=meet(run(4,"F_Combat08"),{Hero={ObjectId=1,Health=50,MaxHealth=50,Weapons={WeaponAxe=true}},RoomHistory={},CurrentRoom=hub,ProjectileRecord={}})
    g.CurrentHubRoom=hub g.MP_Sync.mapName="Hub_Main"
    step(100)
    g.UseEscapeDoor({}) assert(not g.outside,"left during the host's fight")
    h.CurrentRun.CurrentRoom.Encounter.Completed=true
    step(120)
    assert(#g.loaded==0)
    g.UseEscapeDoor({}) assert(g.outside==1,"door stayed shut")
    g.arrive=g.CurrentRun.CurrentRoom.Name
    step(80)
    together(h,g,4)
    assert(g.CurrentRun.CurrentRoom.Encounter.SpawnsSkipped)
end
-- 3. never into a boss room, whose fight can't be skipped
do
    local h,g=meet(run(4,"F_Boss01","BossHecate01"),run(2,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true
    h.CurrentRun.CurrentRoom.ExitsUnlocked=true
    step(200)
    assert(#g.loaded==0 and not h.MP_Sync.route.runId)
end
-- 4. a friend who doesn't follow the host is left alone
do
    local h,g=meet(run(4,"F_Combat08"),run(2,"F_Combat01"))
    g.config.FollowHostRoute=false
    h.CurrentRun.CurrentRoom.Encounter.Completed=true
    step(200)
    assert(#g.loaded==0)
end
-- a skull lying on the ground is seen by the friend, follows its flight back and goes
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    if not g.IdExists then g.IdExists=function(a) return g.pos[a.Id]~=nil end end
    local id=g.SpawnObstacle({Name="LobAmmoPack",LocationX=300,LocationY=100})
    local function lying() local n,o=0,nil for _,v in pairs(h.MP_Avatar.lying) do n=n+1 o=v end return n,o end
    step(30) local n,o=lying() assert(n==1 and h.pos[o.id].X==300,"skull not shown "..n)
    g.pos[id].X=100 step(60) assert(h.pos[o.id].X==100,"skull did not follow")
    g.pos[id]=nil step(30) assert(lying()==0 and not h.pos[o.id],"skull stayed")
    assert(next(h.MP_Avatar.drops)==nil,"copy sent back")
end
-- a friend's animal companion is seen where theirs is, in its outfit, and does what theirs does
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    for _,p in ipairs({h,g}) do p.zs={}
        p.IgnoreGravity=function(a) p.zs[a.Id]=0 end
        p.GetZLocation=function(a) return p.zs[a.Id] or 0 end
        p.AdjustZLocation=function(a) p.zs[a.Id]=(p.zs[a.Id] or 0)+a.Distance end
    end
    g.MapState.FamiliarUnit={Name="CatFamiliar",ObjectId=8801} g.pos[8801]={X=300,Y=100,angle=0}
    g.GameState.FamiliarCostumes={CatFamiliar="CatMoon"} g.WorldUpgradeData={CatMoon={GrannyModel="CatFamiliar_Moon_Mesh"}}
    step(40)
    local b=h.MP_Pet.bodies[2]
    assert(b and b.model=="CatFamiliar_Moon_Mesh" and h.pos[b.id].X==300,"companion not shown")
    assert(not next(g.MP_Pet.bodies),"one for a player without")
    g.pos[8801].X=400 step(4) assert(b.walking) step(60) assert(h.pos[b.id].X>398 and not b.walking,"did not follow")
    g.SetAnimation({Name="Familiar_Cat_Pounce",DestinationId=8801}) step(10)
    assert(b.anim=="Familiar_Cat_Pounce","animation "..tostring(b.anim))
    -- a leap is drawn, never made: a real one ends the game when it lands (OnTouchdown finds no unit)
    h.ApplyUpwardForce=function() error("a real leap") end
    g.zs[8801]=150 step(20) assert(h.zs[b.id]>140,"no leap") g.zs[8801]=0 step(40) assert(math.abs(h.zs[b.id])<0.01,"left in the air")
    g.MapState.FamiliarUnit=nil step(30) assert(not h.MP_Pet.bodies[2] and not h.pos[b.id],"companion stayed")
end
-- a cast whose end got lost goes with the next word from its owner; one that lasts stays
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    local gone={} h.ProjectileExists=function(a) return not gone[a.Id] end
    h.ExpireProjectiles=function(a) for _,id in ipairs(a.ProjectileIds) do gone[id]=true end end
    local body=h.MP_Sync.ghosts[2] assert(body)
    body.shots,body.shotCount,body.shotAt={[71]=9071,[72]=9072},2,{[71]=0,[72]=0}
    h.MP_Avatar.receiveLasting(2,{m=h.MP_Sync.mapName,ids="72"})
    assert(gone[9071] and not gone[9072] and not body.shots[71] and body.shots[72],"left on the ground")
    h.MP_Avatar.spots={[9500]="CastDecal"} local stopped h.StopAnimation=function(a) if a.DestinationId==9500 then stopped=a.Name end end
    h.MP_Avatar.clearSpot(9500) assert(stopped=="CastDecal" and not h.MP_Avatar.spots[9500],"the effect outlived its spot")
end
-- what a friend wears (the scythe's glow at full Mortality) shows on every new body, once, until it ends
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    local fx="ThanatosMaxMortalityFx" local body=h.MP_Sync.ghosts[2] assert(body)
    local on,off=0,0
    local ca,sa=h.CreateAnimation,h.StopAnimation
    h.CreateAnimation=function(a) if a.Name==fx and a.DestinationId==body.id then on=on+1 end return ca and ca(a) end
    h.StopAnimation=function(a) if a.Name==fx and a.DestinationId==body.id then off=off+1 end return sa and sa(a) end
    local map=h.MP_Sync.mapName
    h.MP_Avatar.receiveLasting(2,{m=map,ids="",w=fx}) h.MP_Avatar.receiveLasting(2,{m=map,ids="",w=fx})
    h.MP_Avatar.receiveEffect(2,{m=map,n=fx})
    assert(on==1,"glow lit "..on.." times")
    h.MP_Avatar.receiveLasting(2,{m=map,ids="",w=""}) assert(off==1,"glow stayed "..off.." "..tostring(body.worn and body.worn[fx]))
    h.MP_Avatar.receiveLasting(2,{m=map,ids="",w="SomethingElse"}) assert(on==1)
    h.MP_Avatar.receiveLasting(2,{m=map,ids="",w=fx}) assert(on==2)
    h.MP_Avatar.receiveEffect(2,{m=map,n=fx,s=true}) h.MP_Avatar.receiveLasting(2,{m=map,ids="",w=""}) assert(off==2,"stopped "..off)
    -- its owner keeps count of what the game puts on and takes off
    local me=g.CurrentRun.Hero.ObjectId
    g.MP_Avatar.effect({Name=fx,DestinationId=me}) assert(g.MP_Avatar.worn[fx])
    g.MP_Avatar.effect({Name=fx,DestinationId=me},true) assert(not g.MP_Avatar.worn[fx],"still worn")
    g.MP_Avatar.effect({Name=fx,DestinationId=me}) g.MP_Avatar.newMap() assert(not g.MP_Avatar.worn[fx],"carried to the next map")
end
-- laurel sparks, arm glow and outline: told by their owner, put on every new body, a stranger's colours only where they exist
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    local body=h.MP_Sync.ghosts[2] assert(body)
    local on,rims={},{}
    h.CreateAnimation=function(a) if a.DestinationId==body.id then on[a.Name]=(on[a.Name] or 0)+1 end end
    h.StopAnimation=function(a) if a.DestinationId==body.id then if a.Name then on[a.Name]=nil end for _,n in pairs(a.Names or {}) do on[n]=nil end end end
    h.AddOutline=function(a) rims[a.Id]=a end h.RemoveOutline=function(a) rims[a.Id]=nil end
    local base=h.GetBaseDataValue
    h.GetBaseDataValue=function(a) if a.Type=="Animation" and a.Property=="FilePath" then return a.Name:find("^Chaos") and "x" or {} end return base and base(a) end
    local map=h.MP_Sync.mapName
    local function say(m) m.m,m.ids,m.w=map,"","" h.MP_Avatar.receiveLasting(2,m) end
    say{la="LaurelCindersSpawner"} say{la="LaurelCindersSpawner"} assert(on.LaurelCindersSpawner==1,"sparks "..tostring(on.LaurelCindersSpawner))
    say{la="ChaosLaurelCindersSpawner",ar="ChaosMelArmGlow",o="0,200,160,1,10,0.6"}
    assert(on.ChaosLaurelCindersSpawner==1 and on.ChaosMelArmGlow==1 and not on.LaurelCindersSpawner and not on.MelArmGlow and rims[body.id].G==200)
    say{la="OtherLaurelCindersSpawner",ar="-"} assert(on.LaurelCindersSpawner==1 and not on.ChaosMelArmGlow and not on.MelArmGlow and not rims[body.id],"unknown outfit")
    say{la="Laurel'; x",ar="a/b"} assert(not on["Laurel'; x"] and not on["a/b"])
    -- the owner's side
    local me=g.CurrentRun.Hero.ObjectId local A=g.MP_Avatar g.MapState=g.MapState or {}
    A.effect({Name="LaurelCindersSpawner",DestinationId=me}) local s=A.mySpark() assert(s.laurel=="LaurelCindersSpawner" and not s.arm)
    A.effect({Name="MelArmGlow",DestinationId=me},true) assert(s.arm=="-") A.effect({Name="ChaosMelArmGlow",DestinationId=me}) assert(s.arm=="ChaosMelArmGlow")
    A.outline({Id=me,R=1,G=2,B=3}) assert(s.rim=="1,2,3,1,3,0.6",s.rim) A.outline({Id=me+1},true) assert(s.rim) A.outline({Id=me},true) assert(not s.rim)
    local before=g.MapState g.MapState={} assert(not A.mySpark().laurel,"kept for the next map") g.MapState=before
    A.look({Property="GrannyModel",Value="Odd_Mesh",DestinationId=me,["zerp-MelSkinSkipGrannyModelSwap"]=true}) assert(A.looks["GrannyModel|"].x==1)
end
-- names in full, without dots
do
    local h=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    assert(h.MP_Party.shortName("Willow  Dee")=="Willow Dee" and h.MP_Party.shortName(" A{b} ")=="A b" and #h.MP_Party.shortName(("x"):rep(40))==16,h.MP_Party.shortName("Willow  Dee"))
    -- the token: one row with the wares, evenly, not on the shopkeeper
    local wares={{X=1000,Y=1000},{X=1170,Y=1090},{X=1340,Y=1180}}
    local out,t=h.MP_Party.shopRow(wares,{},{{X=1560,Y=1300}},function() return false end)
    local all={out[1],out[2],out[3],t} table.sort(all,function(a,b) return a.X<b.X end)
    for i=2,4 do local d=math.sqrt((all[i].X-all[i-1].X)^2+(all[i].Y-all[i-1].Y)^2) assert(d>170 and d<200,"spacing "..d) end
    assert(t==all[1] and math.abs((t.Y-1000)*170-(t.X-1000)*90)<60*193,"not at the far end, or out of line")
    for _,p in ipairs(all) do assert((p.X-1560)^2+(p.Y-1300)^2>200^2,"on the shopkeeper") end
    local _,own=h.MP_Party.shopRow(wares,{{X=830,Y=910}},{},function() return false end) assert(own.X==830 and own.Y==910,"his own free place")
end
-- a foe a friend raised (Night Bloom) is seen where theirs is, does the same, does no damage, and goes when it goes
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    for _,p in ipairs({h,g}) do p.shot={}
        p.IgnoreGravity=function() end p.GetZLocation=function() return 0 end p.AdjustZLocation=function() end
        p.GetThingDataValue=function(a) return ({GrannyModel="Mage_Mesh",Graphic="Enemy_Mage_Idle",Scale=0.8})[a.Property] end
        p.GetUnitDataValue=function(a) return ({MoveGraphic="Enemy_Mage_Move",StopGraphic="Enemy_Mage_MoveStop"})[a.Property] end
        p.ProjectileData={MageShot={}}
    end
    local u={Name="Mage",ObjectId=8802,Charmed=true,AlwaysTraitor=true} g.ActiveEnemies[8802]=u g.pos[8802]={X=300,Y=100,angle=0}
    g.MP_Raised.raised(u,{ScaleMultiplier=1.5}) step(40)
    local key,b=next(h.MP_Raised.bodies)
    assert(b and b.look.gm=="Mage_Mesh" and math.abs(b.look.sc-1.2)<1e-6 and h.pos[b.id].X==300,"raised foe not shown")
    assert(not next(g.MP_Raised.bodies),"shown twice to its owner")
    g.pos[8802].X=400 step(4) assert(b.walking) step(60) assert(h.pos[b.id].X>398 and not b.walking,"did not follow")
    g.SetAnimation({Name="Enemy_Mage_Attack",DestinationId=8802}) step(10)
    assert(b.anim=="Enemy_Mage_Attack","animation "..tostring(b.anim))
    assert(h.MP_Avatar.isGhostHit({AttackerId=b.id}),"its hits would count twice")
    g.ActiveEnemies[8802]=nil u.IsDead=true step(60)
    assert(not next(h.MP_Raised.bodies) and not next(g.MP_Raised.mine),"raised foe stayed")
end
-- a sheep's skeleton only ever gets a sheep's animations: Mel's running spoils every model on the screen
do
    local h,g=meet(run(3,"F_Combat08"),run(1,"F_Combat01"))
    h.CurrentRun.CurrentRoom.Encounter.Completed=true step(200) together(h,g,3)
    for _,p in ipairs({h,g}) do p.PolymorphPresentationData={
        Sheep={ThingProperties={{GrannyModel="PolyphemusSheep_Mesh"},{Graphic="Enemy_Sheep_Idle"}},UnitProperties={MoveGraphic="Enemy_Sheep_Move",StartGraphic="nil",StopGraphic="Enemy_Sheep_MoveStop"}},
        Rat={ThingProperties={{GrannyModel="RatThugGiant_Mesh"},{Graphic="Melinoe_Crawler_Idle"}},UnitProperties={MoveGraphic="Melinoe_Crawler_Move",StopGraphic="nil"}}} p.MP_Avatar.shapeOf=nil end
    local ghost=h.MP_Sync.ghosts[2] local seen,model={},"Mel" local bad=0
    local set,prop=h.SetAnimation,h.SetThingProperty
    h.SetAnimation=function(a) if a.DestinationId==ghost.id then seen[#seen+1]=a.Name local sheep=a.Name:find("^Enemy_Sheep")~=nil if sheep~=(model=="PolyphemusSheep_Mesh") then bad=bad+1 end end return set(a) end
    h.SetThingProperty=function(a) if a.DestinationId==ghost.id and a.Property=="GrannyModel" then model=a.Value end return prop(a) end
    local me=g.CurrentRun.Hero.ObjectId
    g.SetThingProperty({Property="GrannyModel",Value="PolyphemusSheep_Mesh",DestinationId=me}) step(10)
    assert(model=="PolyphemusSheep_Mesh" and seen[#seen]=="Enemy_Sheep_Idle","not a sheep "..tostring(seen[#seen]))
    for i=1,30 do g.pos[me].X=g.pos[me].X+12 step(3) end
    assert(seen[#seen]=="Enemy_Sheep_Move","walks as "..tostring(seen[#seen])) step(60)
    assert(seen[#seen]:find("^Enemy_Sheep"),seen[#seen])
    g.SetThingProperty({Property="GrannyModel",Value="Melinoe_Mesh",DestinationId=me}) step(10)
    assert(model=="Melinoe_Mesh" and not seen[#seen]:find("Sheep"),"still a sheep "..seen[#seen])
    for i=1,30 do g.pos[me].X=g.pos[me].X-12 step(3) end
    assert(bad==0,"wrong skeleton "..bad)
end
do
    queue,peers={},{}
    for i=1,3 do
        local p=boot(i,run(1,"Hub_Main"))
        p.CurrentHubRoom=p.CurrentRun.CurrentRoom
        p.GameState={ShrineUpgrades={EnemyDamageShrineUpgrade=i==1 and 2 or 0},MaxMetaUpgradeCostCache=30,MetaUpgradeCostCache=0}
        p.NamedRequirementsData={ShrineUnlocked={}}
        p.IsGameStateEligible=function() return i~=3 end
        p.ProcessSimpleExtractValues=function() end
        assert(load(files.vow_local,"vowdata","t",p))()
        -- Use native data and the hooks installed during boot.
        p.GetNumShrineUpgrades=function(n) return p.MP_Vows.rank(function(k) return p.GameState.ShrineUpgrades[k] or 0 end,n) end
    end
    local h=peers[1]
    assert(h.MP_Net.host(27777,"Nyx"))
    for i=2,3 do assert(peers[i].MP_Net.join("10.0.0.1",27777,"G"..i)) end
    step(75)
    h.CurrentHubRoom=nil h.StartNewRun()
    h.MP_Sync.mapName=h.CurrentRun.CurrentRoom.Name
    step(60)
    for i=2,3 do
        local p=peers[i]
        assert(p.MP_Sync.hostRoute.start and p.MP_Sync.hostRoute.start.vows:sub(1,1)=="2","missing party vow message")
        p.CurrentHubRoom=nil p.StartNewRun()
        assert(p.GetNumShrineUpgrades("EnemyDamageShrineUpgrade")==2 and p.GameState.ShrineUpgrades.EnemyDamageShrineUpgrade==0)
        assert((p.CurrentRun.MPNoFear==true)==(i==3),"credit was not local")
    end
end
print("join passed")
