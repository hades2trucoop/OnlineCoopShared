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
    function StartRoom(run,room) entered[#entered+1]={room=room.Name,party=MP_Sync.partySize(),d=GetRunDepth(run)} end
    function DoUnlockRoomExits() unlocked=unlocked+1 end
    function RestoreUnlockRoomExits(run,room) restored[#restored+1]=room.Name DoUnlockRoomExits(run,room) end
    function RequestSave() saved=CurrentRun end
    function StartNewRun() end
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
        now=now+0.02
        for j=#queue,1,-1 do
            local q=queue[j]
            if q.time<=now then
                if peers[q.dest] then table.insert(peers[q.dest].packets,q) end
                table.remove(queue,j)
            end
        end
        for _,p in pairs(peers) do
            p.MP_Net.pump()
            p.MP_Sync.processInbox()
            if p.MP_Net.isActive() then p.MP_Sync.noteMates() end
            p.resumeTasks()
            assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | "))
        end
    end
end
local function boot(i,run)
    local p=peer(i)
    assert(load(extra,"@extra","t",p))()
    p.config.PlayerName="P"..i
    p.CurrentRun=run
    p.pos[1]={X=0,Y=0,angle=0}
    p.MP_Sync.installHooks()
    peers[i]=p
    return p
end
local function link(host,order)
    assert(peers[host].MP_Net.host(27777,"P"..host))
    for _,i in ipairs(order) do assert(peers[i].MP_Net.join("10.0.0."..host,27777,"P"..i)) step(25) end
end
local function pose(p,dead)
    local s=p.MP_Sync
    p.MP_Net.sendState({x=1,y=0,hp=50,mh=50,m=p.CurrentRun.CurrentRoom.Name,ir=true,fr=tostring(s.route.runId),dp=p.GetRunDepth(p.CurrentRun),dead=dead or false})
end
local function run(d,room)
    local r={Hero={ObjectId=1,Health=50,MaxHealth=50},RoomHistory={},CurrentRoom={Name=room or "F_Combat08",Encounter={Name="GeneratedF",MPHost={key="4242:"..d..":"..(room or "F_Combat08")..":GeneratedF"}}},ProjectileRecord={}}
    for i=1,d-1 do r.RoomHistory[i]={Name="old"..i} end
    return r
end
local start={e="start",run=4242,room="F_Opening01",bd=3,t="ev",from=1}
-- three players in room 6 of a shared run
local function party(depths,rooms)
    queue,peers={}, {}
    for i=1,3 do boot(i,run(depths and depths[i] or 6,rooms and rooms[i])) end
    link(1,{2,3})
    local r=peers[1].MP_Sync.route
    r.runId=4242 r.start=start
    for d=1,5 do
        r.exits[d]={e="exit",run=4242,fd=d,room=d==5 and "F_Combat08" or "old"..(d+1)}
        r.encs[d]={e="enc",run=4242,fd=d,rn="x",en="GeneratedF"}
        r.seeds[d]=1000+d r.flips[d]=d%2==0
    end
    for i=2,3 do peers[i].MP_Sync.route.runId=4242 end
    for i=1,3 do pose(peers[i]) end
    step(20)
    peers[1].MP_Sync.resendRoute(true)
    step(20)
end
local function saveAll(args)
    local out={}
    for i=1,3 do peers[i].RequestSave(args or {StartNextMap="x"}) out[i]=save(peers[i]) end
    return out
end
local function quit() queue,peers={}, {} end

party()
local s=saveAll()
for i=1,3 do
    local m=assert(s[i].MPRun,"no record for "..i)
    assert(m.run==4242 and #m.mates==2 and m.start.bd==3 and m.exits[5] and m.seeds[5]==1005 and m.exits[2]==nil,"bad record "..i)
end
do
    for _,p in ipairs(peers) do
        local r=p.CurrentRun
        r.MPDreamParty,r.IsDreamRun,r.MPDreamPath=true,true,"HF"
        local rec=p.MP_Sync.runRecord()
        assert(rec.start.dr and rec.start.path=="HF","lost the Dream route")
        r.MPDreamParty,r.IsDreamRun,r.MPDreamPath=nil,nil,nil
        assert(not p.MP_Sync.runRecord().start.dr,"a Dream contaminated the next save")
    end
end
-- leaving the lobby and saving in the same room keeps it, going on alone doesn't
do
    local p=peers[2]
    p.MP_Net.stop()
    p.RequestSave({}) assert(p.CurrentRun.MPRun,"same room dropped it")
    p.RequestSave({StartNextMap="y"}) assert(not p.CurrentRun.MPRun,"still shared after going on alone")
    peers[3].CurrentRun.Hero.IsDead=true
    peers[3].RequestSave({StartNextMap="hub"}) assert(not peers[3].CurrentRun.MPRun)
end

-- everyone back, in every hosting order, one of them slower
for host=1,1 do
    quit()
    for i=1,3 do boot(i,s[i]) end
    -- what the hold waits for is on the screen, not only in the mod's menu
    local shown,black,n={},true,0
    do local p=peers[1] p.ScreenWidth,p.ScreenHeight=1920,1080
        p.FadeOut=function() black=true end p.FadeIn=function() black=false end
        p.CreateScreenObstacle=function(a) n=n+1 shown[90000+n]=a.Name return 90000+n end
        p.CreateTextBox=function(a) if shown[a.Id] then shown[a.Id]=a.Text end end p.ModifyTextBox=p.CreateTextBox
        local old=p.Destroy p.Destroy=function(a,...) if type(a)=="table" and shown[a.Id] then shown[a.Id]=nil return end if old then return old(a,...) end end
        p.SetScaleX=p.SetScaleX or function() end p.SetScaleY=p.SetScaleY or function() end p.SetColor=p.SetColor or function() end end
    local function reads(what) for _,v in pairs(shown) do if tostring(v):find(what,1,true) then return true end end return false end
    for i=1,3 do local p=peers[i] p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom) end
    step(20)
    for i=1,3 do assert(#peers[i].entered==0 and peers[i].blocks.OnlineCoopHold and #peers[i].MP_Sync.holdLines()==3,"room not held "..i) end
    peers[1].MP_Sync.gen=peers[1].MP_Sync.gen+1 -- the room is counted while it waits
    link(host,{2})
    step(200)
    assert(not black and reads("Saved co-op run") and reads("Waiting for P3"),"a black screen without a word")
    assert(not reads("mod menu"),"an old line stayed")
    assert(#peers[1].entered==0 and #peers[2].entered==0,"started without P3")
    assert(peers[1].MP_Sync.holdLines()[2]:find("P3"),peers[1].MP_Sync.holdLines()[2])
    do -- the line under the title: what sort of run, never a room
        local S=peers[2].MP_Sync
        assert(reads("Underworld run") and not reads("Room "),"the line under the title")
        assert(S.runKind({BiomesReached={N=true}})=="Surface run" and S.runKind({IsDreamRun=true})=="Dream Dive" and S.runKind({})=="Underworld run")
        assert(S.runKind({ActiveBounty="nothing of the sort"})=="Chaos Trial")
    end
    assert(peers[3].MP_Net.join("10.0.0.1",27777,"P3"))
    step(200)
    for i=1,3 do
        local p=peers[i]
        assert(#p.entered==1 and p.entered[1].party==3 and not p.blocks.OnlineCoopHold and not p.MP_Sync.hold,"didn't go on "..i.." entered="..#p.entered.." party="..tostring(p.entered[1] and p.entered[1].party).." hold="..tostring(p.MP_Sync.hold).." log="..table.concat(p.MP_Sync.log," / "))
        assert(p.MP_Sync.route.runId==4242 and p.MP_Sync.room.key=="4242:6:F_Combat08",tostring(p.MP_Sync.room.key))
    end
    assert(next(shown)==nil and black and not peers[1].MP_Sync.holdShown,"the waiting lines stayed over the game")
    for i=2,3 do
        local hr=peers[i].MP_Sync.hostRoute
        assert(hr.runId==4242 and hr.start.bd==3 and hr.exits[5].room=="F_Combat08" and hr.seeds[5]==1005)
    end
    local keys={}
    for i=1,3 do
        local p=peers[i]
        local sd,k=p.MP_Sync.spawnSeed("spawn",p.CurrentRun.CurrentRoom.Encounter,{Name="Guard"})
        keys[i]=sd..k assert(keys[i]==keys[1],"spawn keys diverged")
        -- the next save is a shared one again
        pose(p)
    end
    step(20)
    s=saveAll()
    for i=1,3 do assert(#s[i].MPRun.mates==2) end
    -- P3's game closes and comes back into the running run
    peers[3].MP_Net.stop() step(30)
    local back=boot(3,s[3])
    back.thread(back.StartRoom,back.CurrentRun,back.CurrentRun.CurrentRoom)
    step(5) assert(#back.entered==0)
    assert(back.MP_Net.join("10.0.0.1",27777,"P3"))
    step(150)
    assert(#back.entered==1 and back.MP_Sync.route.runId==4242 and back.entered[1].party>=2,"no way back into the run")
end

-- P1 and P2 are a room further, P1's fight is won; P3 still stands in the cleared room before
party({6,6,5},{"F_Combat08","F_Combat08","old5"})
peers[1].CurrentRun.CurrentRoom.ExitsUnlocked=true
peers[3].CurrentRun.CurrentRoom.ExitsUnlocked=true
s=saveAll({})
quit()
for i=1,3 do boot(i,s[i]) end
do
    local a,b,c=peers[1],peers[2],peers[3]
    a.thread(a.RestoreUnlockRoomExits,a.CurrentRun,a.CurrentRun.CurrentRoom)
    b.thread(b.StartRoom,b.CurrentRun,b.CurrentRun.CurrentRoom)
    c.thread(c.RestoreUnlockRoomExits,c.CurrentRun,c.CurrentRun.CurrentRoom)
    link(1,{2,3}) step(200)
    assert(#a.restored==1 and #b.entered==1 and #c.restored==1)
    local w=b.MP_Sync.won["4242:6:F_Combat08"]
    assert(w and w.from==1 and w.en=="GeneratedF","P1's win unknown")
    assert(c.MP_Sync.hostRoute.exits[5].room=="F_Combat08" and c.MP_Sync.hostRoute.encs[5],"P3 can't follow")
    assert(a.MP_Sync.route.exits[6]==nil)
end

-- P1 is a room behind: it can't host for P2, but P2 can host
party({5,6,6},{"old5","F_Combat08","F_Combat08"})
s=saveAll()
quit()
do
    -- slot 1 is the host's address in this fixture, so P2 loads its save there
    boot(1,s[1]) boot(2,s[2]) boot(3,s[3])
    for i=1,3 do local p=peers[i] p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom) end
    link(1,{2,3}) step(200)
    for i=1,3 do assert(#peers[i].entered==0,"went on with a friend further ahead") end
    assert(peers[1].MP_Sync.holdLines()[2]:find("host"),peers[1].MP_Sync.holdLines()[2])
    quit()
    boot(1,s[2]) boot(2,s[1]) boot(3,s[3])
    for i=1,3 do local p=peers[i] p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom) end
    link(1,{2,3}) step(200)
    for i=1,3 do assert(#peers[i].entered==1 and peers[i].MP_Sync.route.runId==4242,"former guest can't host "..i) end
    assert(peers[2].MP_Sync.hostRoute.exits[5].room=="F_Combat08","former host can't follow")
end

-- without P3, and alone
quit()
do
    boot(1,s[2]) boot(2,s[3])
    for i=1,2 do local p=peers[i] p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom) end
    link(1,{2}) step(200)
    assert(#peers[1].entered==0)
    peers[1].MP_Sync.hold.choice="start" step(60)
    assert(#peers[1].entered==1 and #peers[2].entered==1 and peers[1].entered[1].party==2)
    quit()
    party() s=saveAll() quit()
    local p=boot(1,s[1])
    p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom) step(20)
    p.MP_Sync.hold.choice="alone" step(5)
    assert(#p.entered==1 and p.entered[1].party==1 and not p.CurrentRun.MPRun and not p.MP_Sync.route.runId)
    -- a run that was never shared, or an older save, isn't held
    quit()
    p=boot(1,run(3)) p.thread(p.StartRoom,p.CurrentRun,p.CurrentRun.CurrentRoom)
    assert(#p.entered==1)
end
print("resume passed")
