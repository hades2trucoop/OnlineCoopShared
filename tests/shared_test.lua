local src=io.open("test.lua"):read("*a")
-- the fixture (peers over a fake network) without its cases
local cut_at=src:find("for _,count in ipairs%({2,3,4}%) do")
assert(load(src:sub(1,cut_at-1)..[==[
for _,count in ipairs({2,3,4}) do
    queue,peers,loss={}, {}, 0
    for i=1,count do
        local p=peer(i) peers[i]=p
        if i==1 then assert(p.MP_Net.host(27777,"P1")) else assert(p.MP_Net.join("10.0.0.1",27777,"P"..i)) end
        advance(25)
    end
    for i,p in ipairs(peers) do
        assert(load([[
            killed,unlocked,locks=0,0,{}
            function Kill(u,a) if u==CurrentRun.Hero then killed=killed+1 u.IsDead=true else u.IsDead=true end end
            for _,n in ipairs({"FreezePlayerUnit","UnfreezePlayerUnit","SetPlayerInvulnerable","SetPlayerVulnerable","AddPlayerImmuneToForce","RemovePlayerImmuneToForce","SetPlayerPhasing","SetPlayerUnphasing","SetUnitProperty","AddEffectBlock","UpdateManaMeterUI"}) do _G_set(n,function() end) end
            function LockCamera(a) locks[#locks+1]=a.Id end
            function PanCamera() end
            function CheckRoomExitsReady(r) return next(MapState.RoomRequiredObjects)==nil and not r.fighting end
            function HasRoomRequiredObject() return next(MapState.RoomRequiredObjects)~=nil end
            function UnlockRoomExits(_,r) unlocked=unlocked+1 r.ExitsUnlocked=true end
            function GetRunDepth() return 3 end
            RequiredKillEnemies={} ActiveScreens={} SessionMapState={} FrameState={}
        ]],"@p","t",setmetatable({_G_set=function(n,f) p[n]=f end},{__index=p,__newindex=p})))()
        p.prime()
        p.MapState.RoomRequiredObjects={}
        p.CurrentRun.CurrentRoom.ActiveEncounters={}
        p.CurrentRun.Hero.Mana,p.CurrentRun.Hero.MaxMana=40,50
        p.CurrentRun.Hero.Health=80
        p.MP_Sync.mapName="F_Combat08"
    end
    local function run(secs)
        for i=1,math.floor(secs/0.05) do
            for slot,p in ipairs(peers) do
                local h=p.CurrentRun.Hero
                p.MP_Net.sendState({x=slot*100,y=0,hp=h.Health,mh=100,mp=h.Mana,mm=50,m="F_Combat08",fr="test",ir=true,dp=3,
                    dead=h.IsDead or false,dn=p.MP_Party.down and true or nil,bz=p.MP_Sync.guard("c",p.MP_Party.choosing) or nil})
                for o in pairs(p.MP_Sync.remote) do p.MP_Sync.ghosts[o]=p.MP_Sync.ghosts[o] or {id=20+o,x=o*100,y=0} p.pos[20+o]={X=o*100,Y=0} end
            end
            advance(2)
            for _,p in ipairs(peers) do p.MP_Party.tick() assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | ")) end
        end
    end
    local h,g=peers[1],peers[2]
    run(0.5)

    local key=h.MP_Sync.room.key assert(key)
    -- a cage opened by anyone opens for everyone, once, and one at a time
    for _,p in ipairs(peers) do
        p.opened={}
        local a,b={},{}
        p.CurrentRun.CurrentRoom.CageRewards={{Encounter=a},{Encounter=b}}
        p.cages={{RewardId=1,Encounter=a,ObjectId=71,OnUsedFunctionName="StartFieldsEncounter"},{RewardId=2,Encounter=b,ObjectId=72,OnUsedFunctionName="StartFieldsEncounter"}}
        p.MapState.ActiveObstacles={[71]=p.cages[1],[72]=p.cages[2]}
        p.StartFieldsEncounter=function(c)
            for _,e in ipairs(p.CurrentRun.CurrentRoom.ActiveEncounters) do if not e.Completed then return end end
            c.OnUsedFunctionName="busy" p.opened[#p.opened+1]=c table.insert(p.CurrentRun.CurrentRoom.ActiveEncounters,c.Encounter)
        end
    end
    assert(peers[count].MP_Sync.openCage(peers[count].cages[2])==true)
    run(0.5)
    for i,p in ipairs(peers) do assert(#p.opened==1 and p.opened[1]==p.cages[2],"cage "..i.." "..#p.opened) end
    assert(h.MP_Sync.openCage(h.cages[1])==nil and #h.opened==1)
    for _,p in ipairs(peers) do p.cages[2].Encounter.Completed=true end
    assert(h.MP_Sync.openCage(h.cages[1])==nil) h.StartFieldsEncounter(h.cages[1])
    run(0.5)
    for i,p in ipairs(peers) do assert(#p.opened==2 and p.opened[2]==p.cages[1]) end
    -- pots, covers
    for _,p in ipairs(peers) do
        p.pot={Name="Breakable_I",GenusName="Breakable",ObjectId=81} p.cover={Name="ClockworkToggleCover",ObjectId=82,ToggledOn=true}
        p.MapState.ActiveObstacles[81],p.MapState.ActiveObstacles[82]=p.pot,p.cover
        p.DoReaction=p.DoReaction or function() end
        p.ToggleCover=function(o) o.ToggledOn=not o.ToggledOn end
    end
    g.MP_Effects.shattered(g.pot) g.pot.IsDead=true
    h.MP_Effects.lift(h.ToggleCover,h.cover)
    g.MP_Effects.lift(g.ToggleCover,g.cover)
    run(0.4)
    for _,p in ipairs(peers) do assert(p.pot.IsDead,"pot") assert(p.cover.ToggledOn==false,"cover") end
    -- a boss losing one of his lives goes down everywhere
    for _,p in ipairs(peers) do
        p.boss={Name="Chronos",IsBoss=true,ObjectId=91,Health=40,MaxHealth=100,Phases=2,CurrentPhase=1,AIEndHealthThreshold=0,ActivationFinished=true,CombatKey="Chronos:1",MPReg=key}
        p.ActiveEnemies[91]=p.boss table.insert(p.MP_Sync.room.units,p.boss)
        p.Damage=function(u,a) assert(a.CoopFinal) u.Health=0 u.InTransition=true end
    end
    g.boss.Health=0
    g.MP_Sync.afterLocalDamage(g.boss,true,5,0)
    run(0.6)
    for i,p in ipairs(peers) do assert(p.boss.Health==0,"boss "..i.." "..p.boss.Health) end
    -- the host's place for a new enemy
    h.unit={Name="Rat",ObjectId=95,MPSpawnKey="w#1.1",MPReg=key,OccupyingSpawnPointId=33} h.pos[95]={X=500,Y=600}
    h.MP_Sync.shareSpots({h.unit})
    run(0.2)
    for i=2,count do local p=peers[i]
        p.pos[33]={X=500,Y=600} assert(p.MP_Sync.hostSpot("w#1.1")==33)
        local moved p.Teleport=function(a) moved=a end
        p.pos[95]={X=0,Y=0} p.MP_Sync.shareSpots({{Name="Rat",ObjectId=95,MPSpawnKey="w#1.1",MPReg=key}})
        assert(moved and moved.OffsetX==500 and moved.OffsetY==600)
    end
    -- the host's wave is one ahead: the wait for the next one ends here too
    for i=2,count do local p=peers[i]
        local waits,enc=0,{Name="w",MPHost={key="k"},CurrentWaveNum=1,SpawnThreadName="wThread"}
        p.SetThreadWait=function(name,t) assert(name=="wThread") waits=waits+1 end
        p.MP_Sync.keepWavePace(enc) run(0.3) assert(waits>=1,"behind")
        waits=0 p.MP_Sync.spawnDone(enc,95) run(0.3) assert(waits==0,"level")
        enc.Completed=true run(0.3) assert(next(p.MP_Sync.waveSeen)==nil)
    end
    -- a boar's charge: it runs, and stops, when the host's does
    for i,p in ipairs(peers) do
        p.shown,p.fired,p.stopped={},{},0
        p.boar={Name="Boar",ObjectId=97,Health=50,MaxHealth=50,ActivationFinished=true,CombatKey="Boar:1",MPReg=key,MPSpawnKey="b",AIThreadName="ai97",AIActive=true}
        p.ActiveEnemies[97]=p.boar table.insert(p.MP_Sync.room.units,p.boar) p.MP_Sync.room.byKey.b=p.boar p.MP_Sync.room.combatUnits=p.MP_Sync.room.combatUnits or {} p.MP_Sync.room.combatUnits["Boar:1"]=p.boar p.pos[97]={X=1,Y=2}
        p.WeaponDataEnemies=p.WeaponDataEnemies or {}
        p.WeaponDataEnemies.BoarRush={AIData={}}
        p.GetWeaponAIData=function(u,w) return {WeaponName="BoarRush",MoveAnimation="Run",MoveDumbFireWeapons={"Ram"},IsRushWeapon=true} end
        p.SetAnimation=function(a) p.shown[#p.shown+1]=a.Name end
        p.MP_Combat.acts.DumbFireAttack=function(u,w) u.DumbFireThreadName="d" p.fired[#p.fired+1]=w end
        p.killTaggedThreads=function(n) if n=="d" then p.stopped=p.stopped+1 end end
        p.config.HostAttacks=true p.killWaitUntilThreads=function() end p.GetAngle=function() return 0 end p.MP_Combat.attackBase=p.MP_Combat.attackBase or function() end
    end
    h.boar.ActivationFinished=true
    local d=h.GetWeaponAIData() h.MP_Combat.lead(h.boar,d) assert(d.MoveAnimation and h.boar.Charge)
    h.MP_Combat.animate({DestinationId=97,Name="Run"}) run(0.3)
    for i=2,count do assert(#peers[i].fired==1 and peers[i].shown[#peers[i].shown]=="Run","charge "..i.." "..#peers[i].fired) end
    h.MP_Combat.arrived(h.boar) run(0.3) assert(not h.boar.Charge)
    for i=2,count do assert(peers[i].stopped==1,"charge end") end
    -- Charybdis spits at one player, the same on every screen
    for i,p in ipairs(peers) do
        p.spat={}
        p.ActiveEnemies[98]={Name="Charybdis",ObjectId=98,Health=1,MaxHealth=1} p.pos[98]={X=9,Y=9}
        p.WeaponDataEnemies.CharybdisSpitSmall={AIData={}}
        p.GetWeaponAIData=function(u,w) return {WeaponName=w,ProjectileName="CharybdisRangedTransport",Spread=45,TargetId=p.CurrentRun.Hero.ObjectId} end
        p.MP_Combat.fireBase=function(u,d,x) p.spat[#p.spat+1]=d.FireProjectileAngle end
        p.SpawnObstacle=p.SpawnObstacle or function() return 501 end p.DestroyOnDelay=p.DestroyOnDelay or function() end
        p.CreateAnimation=p.CreateAnimation or function() end
        p.GetAngleBetween=p.GetAngleBetween or function() return 30 end p.RandomFloat=p.RandomFloat or function(a) return a end
    end
    local spit=h.GetWeaponAIData(nil,"CharybdisSpitSmall")
    local shown=h.MP_Combat.shot(h.ActiveEnemies[98],spit) assert(type(shown)=="table" and not shown.Spread)
    run(0.3)
    for i=2,count do local p=peers[i]
        assert(#p.spat==1 and math.abs(p.spat[1]-shown.FireProjectileAngle)<0.1,"spit "..i.." "..#p.spat)
        assert(p.MP_Combat.shot(p.ActiveEnemies[98],p.GetWeaponAIData(nil,"CharybdisSpitSmall"))==true,"own spit")
    end
    -- a boss calls his partner: a copy that goes by the host's orders isn't called twice
    for i,p in ipairs(peers) do
        local S,C=p.MP_Sync,p.MP_Combat
        local old=C.follows
        p.ActiveEnemies[96]={Name="Eagle",ObjectId=96}
        local function call() return S.pressureAttack(function() return {PartnerForceWeaponInterrupt="EagleDive_P3"} end,{Name="Prometheus",IsBoss=true,ComboPartnerId=96}).PartnerForceWeaponInterrupt end
        C.follows=function(u) return u==p.ActiveEnemies[96] end
        assert((call()==nil)==(i>1),"partner called "..i)
        C.follows=function() return false end
        assert(call(),"partner not called "..i)
        C.follows=old p.ActiveEnemies[96]=nil
    end
    -- an enemy felled by another enemy falls everywhere
    for _,p in ipairs(peers) do
        p.rat={Name="Rat",ObjectId=99,Health=20,MaxHealth=50,ActivationFinished=true,MPReg=key,MPSpawnKey="r1",MPWave=true}
        p.ActiveEnemies[99]=p.rat table.insert(p.MP_Sync.room.units,p.rat) p.MP_Sync.room.byKey.r1=p.rat p.EnemyData.Rat=p.EnemyData.Rat or {}
    end
    g.MP_Sync.beforeLocalKill(g.rat,{AttackerTable={Name="Zombie",ObjectId=100,MPReg=key}}) g.rat.IsDead=true
    run(0.5)
    for i,p in ipairs(peers) do assert(p.rat.IsDead,"friendly fire "..i) end
    -- the cover's clock keeps to the host's
    for i,p in ipairs(peers) do
        p.MP_Sync.room.clocks={ScyllaCoverManager={every=7.5}}
        p._worldTime=100 p._threads={{tag="ScyllaCoverManager",resumeTime=100+(i==1 and 3 or 4.4)}}
        p.set=nil p.SetThreadWait=function(k,v) if k=="ScyllaCoverManager" then p.set=v end end
    end
    run(1.5) for i=2,count do assert(peers[i].set and math.abs(peers[i].set-3)<0.01,"clock "..i) end
    h._threads[1].resumeTime=107.3 for i=2,count do peers[i]._threads[1].resumeTime=100.6 end
    run(1.5) for i=2,count do assert(peers[i].set==0.01,"clock late") end
    h._threads[1].resumeTime=100.7 for i=2,count do peers[i]._threads[1].resumeTime=107.2 end
    run(1.5) for i=2,count do assert(math.abs(peers[i].set-8.2)<0.01,"clock early") end
    -- a friend's hit brings the group to its next step at once
    for i,p in ipairs(peers) do
        local woken=0
        local room=p.CurrentRun.CurrentRoom
        local old,units=room.Encounter,p.ActiveEnemies
        room.Encounter={GroupHealth=100,GroupMaxHealth=100,HealthBarUnitIds={61,62}}
        p.ActiveEnemies={[61]={Name="Charybdis",Health=1},[62]={Name="CharybdisTentacle",Health=78,AIEndGroupHealthThreshold=0.8}}
        p.MapState.GroupHealthWaiters={[62]=0.8}
        local base=p.AIHealthThresholdReached
        p.AIHealthThresholdReached=function(u) woken=woken+1 u.ReachedAIStageEnd=true end
        p.MP_Sync.refreshTentacles(p.MP_Sync.room,room.Encounter)
        p.MP_Sync.refreshTentacles(p.MP_Sync.room,room.Encounter)
        assert(woken==1,"group step "..i.." "..woken)
        p.AIHealthThresholdReached=base p.MapState.GroupHealthWaiters=nil
        room.Encounter,p.ActiveEnemies=old,units
    end
    -- shots by the clock keep to the host's
    for i,p in ipairs(peers) do
        p.WeaponDataEnemies.SimpleLocust={AIData={DumbFireInterval=10}}
        local u={Name="Simple",ObjectId=120+i,Health=5,MaxHealth=5,ActivationFinished=true,MPReg=key,MPSpawnKey="s1",DumbFireWeapons={"SimpleLocust"}}
        p.ActiveEnemies[120+i]=u table.insert(p.MP_Sync.room.units,u) p.MP_Sync.room.byKey.s1=u
        p._worldTime=200 p._threads={{tag="DumbFireThreadName"..(120+i),resumeTime=200+(i==1 and 7 or 8.2)}}
        p.set=nil p.SetThreadWait=function(k,v) if k=="DumbFireThreadName"..(120+i) then p.set=v end end
    end
    run(1.5) for i=2,count do assert(peers[i].set and math.abs(peers[i].set-7)<0.02,"beat "..i) end
    -- a miniboss waits for its copies before the first strike
    for _,p in ipairs(peers) do p.MP_Sync.room.begun=nil p.MP_Sync.room.gate=nil end
    for i=2,count do local u={Name="TyphonTail",ObjectId=140,CombatKey="T:1",MPReg=key} peers[i].MP_Sync.atGate(u) peers[i].MP_Sync.atGate(u) end
    run(0.3)
    for i=2,count do assert(h.MP_Sync.room.gate["T:1"][i],"gate "..i) end
    -- the tail in ambush strikes for everyone
    for _,p in ipairs(peers) do
        p.CurrentRun.CurrentRoom.DistanceTriggers={{FunctionName="TyphonTailIntro",Args={TailId=150}}}
        p.ActiveEnemies[150]={Name="TyphonTail",ObjectId=150} p.struck=0 p.MP_Sync.settingUp=nil
        p.TyphonTailIntro=function(_,a) assert(a.TailId==150) p.struck=p.struck+1 end
    end
    g.MP_Net.sendEvent({e="ambush",rk=key}) run(0.5)
    assert(h.struck==1,"ambush") h.MP_Sync.ambush() run(0.3) assert(h.struck==1)
    for _,p in ipairs(peers) do p.CurrentRun.CurrentRoom.DistanceTriggers=nil end
    -- a ghost wall puffs for everyone, a resting vent wakes with the host's
    for i,p in ipairs(peers) do
        p.puffs=0 p.Shake=function() p.puffs=p.puffs+1 end p.PlaySound=p.PlaySound or function() end
        p.MapState=p.MapState or {} p.MapState.ActiveObstacles=p.MapState.ActiveObstacles or {} p.MapState.ActiveObstacles[777]={ObjectId=777}
    end
    h.MP_Effects.wall(function() end,h.MapState.ActiveObstacles[777],{ObjectId=1,MPReg=key,MPSpawnKey="s1"}) run(0.5)
    for i=2,count do assert(peers[i].puffs==1,"wall "..i.." "..peers[i].puffs) end
    -- Blitz of one player's shows on the enemy everywhere, once, and goes with it
    do
        local seen={}
        for i,p in ipairs(peers) do
            local r=p.MP_Sync.room
            p.EffectData=p.EffectData or {} p.EffectData.DamageEchoEffect={Vfx="EchoFx",EffectData={}}
            p.glowU={Name="Glower",ObjectId=99100+i,MPReg=r.key,MPSpawnKey="glow1",Health=10,MaxHealth=10,ActivationFinished=true,ActiveEffects={}}
            r.byKey.glow1=p.glowU r.units[#r.units+1]=p.glowU seen[i]={on=0,off=0}
            local c,x=p.CreateAnimation,p.StopAnimation
            p.CreateAnimation=function(a,...) if a.Name=="EchoFx" then seen[i].on=seen[i].on+1 end return c(a,...) end
            p.StopAnimation=function(a,...) if a.Name=="EchoFx" then seen[i].off=seen[i].off+1 end return x and x(a,...) end
        end
        peers[2].glowU.ActiveEffects.DamageEchoEffect=1
        for _=1,30 do for _,p in ipairs(peers) do p.MP_Effects.tick() end run(0.1) end
        for i=1,#peers do assert(seen[i].on==(i==2 and 0 or 1) and seen[i].off==0,"glow "..i.." "..seen[i].on.." "..seen[i].off) end
        peers[2].glowU.ActiveEffects.DamageEchoEffect=nil
        for _=1,10 do for _,p in ipairs(peers) do p.MP_Effects.tick() end run(0.1) end
        for i=1,#peers do assert(seen[i].off==(i==2 and 0 or 1),"glow stays "..i) table.remove(peers[i].MP_Sync.room.units) peers[i].MP_Sync.room.byKey.glow1=nil end
    end
    -- a beam that mends the host's boss mends everyone's, and only by the host's ticks
    for i,p in ipairs(peers) do
        p.mended=0 p.MP_Effects.mendBase=function(a) p.mended=p.mended+a.Amount end
        p.mendUnit={Name="Chronos",ObjectId=99001+i,MPReg=p.MP_Sync.room.key,MPSpawnKey="mend1",Health=10,MaxHealth=99}
        p.MP_Sync.room.byKey.mend1=p.mendUnit
    end
    for _,p in ipairs(peers) do p.MP_Effects.mend(p.MP_Effects.mendBase,{Victim=p.mendUnit,Amount=50}) end run(0.5)
    for i,p in ipairs(peers) do assert(p.mended==50,"mend "..i.." "..p.mended) p.MP_Sync.room.byKey.mend1=nil end
    for i,p in ipairs(peers) do
        p.WeaponData=p.WeaponData or {} p.WeaponData.LabVent={AIData={PostAttackAnimation="LabRest"}}
        p.ActiveEnemies[778]={Name="LabVent",ObjectId=778,WeaponName="LabVent",AIThreadName="v",AINotifyName="x",MPSpringing=i>1 or nil,BodyName="LabRest"}
        p.woken=nil p.SetThreadWait=function(k) if k=="v" then p.woken=true end end
    end
    h.ActiveEnemies[778].AINotifyName="WithinDistanceAny_778" h.MP_Effects.spring(h.ActiveEnemies[778]) run(0.5)
    for i=2,count do assert(peers[i].woken,"vent "..i) end
    -- the same for spikes whose rest pose stands on the trap itself (Tartarus)
    run(1)
    for i,p in ipairs(peers) do
        p.WeaponData.LabVent={AIData={}} p.woken=nil
        p.ActiveEnemies[778]={Name="LabVent",ObjectId=778,WeaponName="LabVent",AIThreadName="v",AINotifyName="x",MPSpringing=i>1 or nil,BodyName="LabRest",DefaultAIData={PostAttackAnimation="LabRest"}}
    end
    h.ActiveEnemies[778].AINotifyName="WithinDistanceAny_778" h.MP_Effects.spring(h.ActiveEnemies[778]) run(0.5)
    for i=2,count do assert(peers[i].woken,"clockwork "..i) end
    -- Athena lands where the host's does
    do
        local spot={}
        for i,p in ipairs(peers) do
            p.IdExists=p.IdExists or function() return true end
            local function mine() return 700+i end
            if i>1 then p.thread(function() spot[i]=p.MP_Patterns.landing(mine,{}, {Name="NPC_Athena_01"}) end) end
            assert(p.MP_Patterns.landing(mine,{}, {Name="Someone"})==700+i)
        end
        run(0.2) assert(not spot[2],"she landed before the host's")
        spot[1]=h.MP_Patterns.landing(function() return 701 end,{}, {Name="NPC_Athena_01"})
        run(0.5) for i=1,#peers do assert(spot[i]==701,"Athena elsewhere "..tostring(spot[i])) end
    end
    -- two posts from the room's map: a friend's hit lands on the same one, wherever it stands here
    for i,p in ipairs(peers) do
        p.EnemyData=p.EnemyData or {} p.EnemyData.Post={Name="Post"} p.posts={}
        for k=1,2 do
            local u={Name="Post",ObjectId=500+k,MaxHealth=100,Health=100,ActivationFinished=true,MPReg=p.MP_Sync.room.key,CombatKey="Post:"..k,InvulnerableFlags={}}
            p.ActiveEnemies[500+k]=u p.posts[k]=u table.insert(p.MP_Sync.room.units,u)
        end
    end
    local function hit(n,o) peers[2].net.sendEvent({e="dmg",rk=h.MP_Sync.room.key,l="2."..n,n="Post",a=5,mh=100,x=90000,y=90000,o=o}) run(0.6) end
    if not peers[2].net then for _,p in ipairs(peers) do p.net=p.MP_Net end end
    hit(900,502) assert(h.posts[2].Health==95 and h.posts[1].Health==100,"hit on the wrong post "..h.posts[1].Health.."/"..h.posts[2].Health)
    h.MP_Sync.room.byLid["2.901"]=h.posts[1] hit(901,502) assert(h.posts[2].Health==90 and h.posts[1].Health==100,"a wrong pairing stayed")
    for _,p in ipairs(peers) do for k=1,2 do p.ActiveEnemies[500+k]=nil end for i=#p.MP_Sync.room.units,1,-1 do if p.MP_Sync.room.units[i].Name=="Post" then table.remove(p.MP_Sync.room.units,i) end end end
    -- the next enemy of a wave comes when the host's does, however long that takes
    run(1)
    for i=2,count do
        local p=peers[i] local S,rk=p.MP_Sync,p.MP_Sync.room.key
        local hir=S.hostInRoom S.hostInRoom=function() return true end
        local host=S.remote[1] or {} S.remote[1]=host
        S.spots[rk]={["E#3.1"]={x=1,y=1,n="Z"},["E#3.2"]={x=1,y=1,n="Z"}}
        p.gone,p.enc=nil,{InProgress=true}
        local function try(key) p.gone=nil p.thread(function() p.gone={S.awaitSpot(key,p.enc)} end) end
        host.ir,host.fr,host.dp,host.m=true,S.runTag and S.runTag() or host.fr,host.dp,host.m
        try("E#3.3") local waits=not p.gone
        if waits then
            run(12) assert(not p.gone,"came without the host after eight seconds "..i)
            S.spots[rk]["E#3.3"]={x=1,y=1,n="Z"} run(0.3) assert(p.gone and not p.gone[1],"still waiting "..i)
            try("E#3.4") run(1) assert(not p.gone) S.spots[rk]["E#3.5"]={x=1,y=1,n="Z"} run(0.3) assert(p.gone,"waits for one that was never told "..i)
            try("E#3.6") run(1) assert(not p.gone) p.enc.ForceEnd=true run(0.3) assert(p.gone and p.gone[1]==true,"waits after the fight "..i)
            p.waited=true
        end
        S.hostInRoom=hir
    end
    for i=2,count do assert(peers[i].waited,"the wait was not tried "..i) end
    print("shared world ok",count)
end
]==],"@shared_test","t"))()


