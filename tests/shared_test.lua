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
    -- and for a fallen player as well: they can't strike him themselves
    do local q=peers[count]
        for i,p in ipairs(peers) do p.boss.Health=p==g and 0 or 40 p.boss.InTransition=nil p.boss.MPFell=nil p.boss.MPFinishing=nil p.boss.finishLogged=nil end
        if q~=g then
            q.MP_Party.down={}
            g.MP_Sync.afterLocalDamage(g.boss,true,5,0)
            run(0.8)
            assert(q.boss.Health==0,"the fallen player's boss stayed in his first life "..q.boss.Health)
            q.MP_Party.down=nil
        end
    end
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
        local p=peers[1]
        local E,u=p.MP_Effects,p.glowU
        local orig={Burn=true}
        u.VulnerabilityEffects=orig
        p.EffectData.DamageEchoEffect.DisplaySuffix="Amplify"
        p.EffectData.DamageEchoEffect.EffectData.IsVulnerabilityEffect=true
        p.EffectData.AmplifyKnockbackEffect={DisplaySuffix="Froth",EffectData={IsVulnerabilityEffect=true}}
        local function snap(seq,code)
            E.receiveGlow(2,{rk=p.MP_Sync.room.key,sk="glow1",n=u.Name,seq=seq,g=code})
        end
        snap(80,"ZF")
        local hero=p.CurrentRun.Hero
        local function check(a,v)
            assert(v.VulnerabilityEffects.Burn and v.VulnerabilityEffects.Amplify and v.VulnerabilityEffects.Froth)
            return 7,nil,9
        end
        local a,b,c=E.partyDamage(check,hero,u)
        assert(a==7 and b==nil and c==9 and u.VulnerabilityEffects==orig and not orig.Froth)
        assert(not pcall(E.partyDamage,error,hero,u) and u.VulnerabilityEffects==orig)
        snap(81,"")
        snap(80,"ZF")
        assert(E.partyDamage(function(a,v) return v.VulnerabilityEffects end,hero,u)==orig)
        snap(82,"F")
        u.CurrentPhase=2
        assert(E.partyDamage(function(a,v) return v.VulnerabilityEffects end,hero,u)==orig)
        u.CurrentPhase=nil
        local offs={} for i=1,#peers do offs[i]=seen[i].off end
        -- a boon that asks for a friend's curse by name finds it, only while the damage is worked out
        for _,n in ipairs({"AresStatus","ArtemisBoonHuntersMark","RavenFamiliarMark","HadesSweepEffect","ImpactSlow"}) do p.EffectData[n]=p.EffectData[n] or {EffectData={}} end
        snap(90,"RMC")
        local mine={BurnEffect=2} u.ActiveEffects=mine
        E.partyDamage(function(a,v) assert(v.ActiveEffects.AresStatus and v.ActiveEffects.ArtemisBoonHuntersMark and v.ActiveEffects.ImpactSlow and v.ActiveEffects.BurnEffect==2 and not v.ActiveEffects.RavenFamiliarMark) end,hero,u)
        assert(u.ActiveEffects==mine and not mine.AresStatus)
        snap(91,"RX") E.partyDamage(function(a,v) assert(v.ActiveEffects.ArtemisBoonHuntersMark) end,hero,u) -- an unknown letter is no news
        -- a friend's hit feeds this player's Hitch, Blitz and Froth: once, and never twice for one hit
        local fed={H=0,Z=0,F=0}
        p.ProcessDamageShare=function(x,m) assert(x==u and not m.PureDamage) fed.H=fed.H+m.DamageAmount end
        p.DamageEchoProcess=function(x,m) fed.Z=fed.Z+m.DamageAmount end p.CheckPoseidonFont=function(x,m) assert(m.SourceProjectile) fed.F=fed.F+1 end
        u.ActiveEffects={DamageShareEffect=1,DamageEchoEffect=1,AmplifyKnockbackEffect=1}
        snap(92,"") E.fedBy(u,2,40) run(0.1) assert(fed.H==40 and fed.Z==40 and fed.F==1)
        snap(93,"HZ") E.fedBy(u,2,40) run(0.1) assert(fed.H==40 and fed.Z==40 and fed.F==2,"the hitter feeds his own")
        E.fedBy(u,2,0) assert(fed.F==2)
        assert(E.isEcho({PureDamage=true}) and E.isEcho({SourceProjectile="PoseidonEffectFont"}) and not E.isEcho({SourceWeapon="WeaponStaffSwing"}))
        u.ActiveEffects={} u.MPGlowIn=nil
        -- one player's cast holds the enemy in every game, stops with it, and nobody passes it back
        do
            local held={}
            for i,q in ipairs(peers) do held[i]=0 q.glowU.MPGlowIn=nil q.glowU.ActiveEffects={}
                q.EffectData.ImpactSlow={DataProperties={Type="SPEED",Modifier=0.05,Duration=0.2}} q.EffectData.ImpactGrip={DataProperties={Type="GRIP"}}
                local old=q.ApplyEffect
                q.ApplyEffect=function(m,...) if m.EffectName=="ImpactSlow" and m.DestinationId==q.glowU.ObjectId then held[i]=held[i]+1 q.glowU.ActiveEffects.ImpactSlow=1 return end return old and old(m,...) end end
            peers[2].glowU.ActiveEffects.ImpactSlow=1
            for _=1,12 do for _,q in ipairs(peers) do q.MP_Effects.tick() end run(0.13) end
            for i=1,#peers do assert(i==2 and held[i]==0 or i~=2 and held[i]>=6,"hold "..i.." "..held[i]) end
            peers[2].glowU.ActiveEffects.ImpactSlow=nil
            for i,q in ipairs(peers) do if i~=2 then q.glowU.ActiveEffects.ImpactSlow=nil end end
            for _=1,6 do for _,q in ipairs(peers) do q.MP_Effects.tick() end run(0.13) end
            local before={table.unpack(held)}
            for i,q in ipairs(peers) do q.glowU.ActiveEffects.ImpactSlow=nil end
            for _=1,12 do for _,q in ipairs(peers) do q.MP_Effects.tick() end run(0.13) end
            for i=1,#peers do assert(held[i]==before[i],"still held "..i) q=peers[i] q.glowU.ActiveEffects={} q.glowU.MPGlowIn=nil end
        end
        for i=1,#peers do seen[i].off=offs[i] end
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
    -- a boss walks the host's way on a friend's screen, and stands when the host's does
    do local g=peers[2] local C=g.MP_Combat local going=false local moves,stops={},0
        local old={g.IsMoving,g.Stop,C.moveBase,g.SpawnObstacle,g.Teleport,g.IdExists} local spot
        g.IsMoving=function() return going end g.Stop=function() going=false stops=stops+1 end
        C.moveBase=function(a) going=true moves[#moves+1]=a end
        g.SpawnObstacle=function(a) spot={x=a.LocationX,y=a.LocationY} return 7777 end
        g.Teleport=function(a) if a.Id==7777 then spot={x=a.OffsetX,y=a.OffsetY} end end g.IdExists=function() return true end
        local u={Name="Zagreus",IsBoss=true,ObjectId=591,Health=50,MaxHealth=100,CombatKey="Z:1",MPReg=g.MP_Sync.room.key}
        g.ActiveEnemies[591]=u
        local function pose(m) m.e="pose" m.x,m.y=1000,1000 u.CombatPose,u.CombatHostAt=m,g.MP_Net.now() C.stride(u,m) end
        assert(not C.walks({Id=591,DestinationId=1}),"no word from the host yet: its own way")
        pose({still=true,vx=0,vy=0}) assert(#moves==0)
        assert(C.walks({Id=591,DestinationId=1}),"its own AI still sent the boss elsewhere")
        pose({vx=300,vy=0}) assert(#moves==1 and moves[1].DestinationId==7777 and spot.x==1400 and spot.y==1000)
        pose({vx=300,vy=20}) assert(#moves==1 and C.stops({Id=591}),"one walk while the way stays") u.MPGoing=u.MPGoing-1 pose({vx=0,vy=300}) assert(#moves==2 and spot.x==1000 and spot.y==1400,"another way, another walk")
        u.WarnTime=g.MP_Net.now() assert(not C.stops({Id=591}),"an attack may halt it") u.WarnTime=nil
        pose({still=true,vx=0,vy=0}) assert(stops==1 and not going,"ran on the spot")
        u.CombatHostAt=g.MP_Net.now()-2 assert(not C.walks({Id=591,DestinationId=1}),"the host fell silent")
        g.ActiveEnemies[591]=nil
        g.IsMoving,g.Stop,C.moveBase,g.SpawnObstacle,g.Teleport,g.IdExists=table.unpack(old,1,6)
    end
    -- a late arrival may come into a room of two fights once the last one is won
    do local S=h.MP_Sync local z={Name="Main",EncounterType="Default",LastEncounter=true}
        local r={Name="P_Combat05",MultipleEncountersData={{},{}},ExitsUnlocked=true,Encounter=z}
        assert(S.roomSettled(r),"a won room of two fights stays closed to late arrivals")
        r.ExitsUnlocked=nil assert(not S.roomSettled(r)) r.ExitsUnlocked=true z.LastEncounter=nil assert(not S.roomSettled(r))
    end
    -- back in a room of two fights the others have won: neither is fought again
    do local S=h.MP_Sync local cur=h.CurrentRun.CurrentRoom local room=S.room
        local keep={cur.Encounter,cur.Encounters,cur.MultipleEncountersData,room.ref,room.forced,room.wonSent,S.won[room.key]}
        local cages=cur.CageRewards cur.CageRewards=nil
        local a={Name="Pre",EncounterType="Default"} local z={Name="Main",EncounterType="Default",LastEncounter=true}
        cur.Encounters={a,z} cur.MultipleEncountersData={{},{}} cur.Encounter=a room.ref=cur
        S.won[room.key]={t=h.MP_Net.now()-9,from=2,en="Challenge"}
        assert(not S.skipWonFight(a),"a won challenge is not this room's win")
        S.won[room.key].en="Main"
        do local copy={Name="Pre",EncounterType="Default"} cur.Encounter=copy assert(S.skipWonFight(copy),"a loaded save holds a copy of the fight") cur.Encounter=a end
        assert(S.skipWonFight(a) and a.SpawnsSkipped,"the first fight had to be won alone")
        cur.Encounter=z assert(S.skipWonFight(z) and z.SpawnsSkipped,"the last fight had to be won alone")
        cur.CageRewards=cages
        cur.Encounter,cur.Encounters,cur.MultipleEncountersData,room.ref,room.forced,room.wonSent,S.won[room.key]=table.unpack(keep,1,7)
    end
    -- one player's keepsake skips a fight: everyone hears of it at once
    do local S=h.MP_Sync local cur=h.CurrentRun.CurrentRoom local room=S.room
        local keep={cur.Encounter,cur.Encounters,cur.MultipleEncountersData,room.ref,room.forced,room.wonSent,S.won[room.key]}
        local cages,sent,old=cur.CageRewards,{},h.MP_Net.sendEvent cur.CageRewards=nil
        h.MP_Net.sendEvent=function(m,...) if m.e=="won" then sent[#sent+1]=m end return old(m,...) end
        local a={Name="Pre",EncounterType="Default"} local z={Name="Main",EncounterType="Default"}
        cur.Encounters={a,z} cur.MultipleEncountersData={{},{}} cur.Encounter=a room.ref=cur room.wonSent=nil S.won[room.key]=nil
        S.checkSkipped() assert(#sent==0,"nothing was skipped yet")
        a.SpawnsSkipped=true S.checkSkipped() assert(#sent==0,"its second fight is still to come")
        z.SpawnsSkipped=true S.checkSkipped() S.checkSkipped()
        assert(#sent==1 and sent[1].en=="Main" and sent[1].sk and sent[1].rk==room.key,"the others weren't told of the skip")
        -- the other side: no grace, there are no kills on their way
        a.SpawnsSkipped,z.SpawnsSkipped,a.InProgress=nil,nil,true
        S.won[room.key]={t=h.MP_Net.now(),from=2,en="Main",sk=true} room.forced=nil
        S.processWon() assert(a.ForceEnd,"a skipped fight went on for seconds")
        cur.Encounter=z z.LastEncounter=true assert(S.skipWonFight(z) and z.SpawnsSkipped,"the second fight had to be fought")
        h.MP_Net.sendEvent=old cur.CageRewards=cages
        cur.Encounter,cur.Encounters,cur.MultipleEncountersData,room.ref,room.forced,room.wonSent,S.won[room.key]=table.unpack(keep,1,7)
    end
    do local R=h.MP_Sync.riftRoom local old=h.RoomSetData -- Zagreus' room is not Asphodel
        h.RoomSetData={Anomaly={BaseAnomaly={},B_Combat01={}},C={C_Boss01={}}}
        assert(R({Name="B_Combat01",ExitFunctionName="AnomalyExitPresentation"}),"the rift counts as a rift")
        assert(not R({Name="C_Boss01",ExitFunctionName="AnomalyExitPresentation"}),"Zagreus' room offers no Asphodel skip")
        h.RoomSetData=old
    end
    -- a friend's outfit from a mod that isn't here: the usual dress, not a black shape
    do local L=h.MP_Avatar.hasLook local old=h.rom.mods
        h.rom.mods={["Local-OnlineCoopShared"]={}}
        assert(L("") and L("Default") and L("Models/Melinoe/Melinoe_ArachneArmorB"))
        assert(not L("zerp-MelSkin/Chaos"),"an outfit that isn't installed")
        h.rom.mods["zerp-MelSkin"]={config={enabled=true}} assert(L("zerp-MelSkin/Chaos") and not L("zerp-MelSkinCustom/custom"))
        h.rom.mods["zerp-MelSkin"].config.enabled=false assert(not L("zerp-MelSkin/Chaos"))
        h.rom.mods=old
    end
    -- health set by a friend's word is drawn too, not only stored
    do local drawn=0 local old=h.UpdateHealthBar h.UpdateHealthBar=function(u,n,args) assert(args.Force) drawn=drawn+1 end
        local b={Name="Hecate",IsBoss=true,ObjectId=590,Health=60,MaxHealth=100,HasHealthBar=true,AIEndHealthThreshold=0.5,AIStageActive=1,CurrentPhase=1,ActivationFinished=true,CombatKey="Hecate:1",MPReg=h.MP_Sync.room.key}
        h.ActiveEnemies[590]=b table.insert(h.MP_Sync.room.units,b)
        local reached=h.AIHealthThresholdReached h.AIHealthThresholdReached=function(u) u.ReachedAIStageEnd=true end
        h.thread(function() h.MP_Sync.applyPhase({rk=h.MP_Sync.room.key,n="Hecate",th=0.5,ai=1,stage=1}) end) run(0.3)
        assert(b.Health==50 and drawn>0,"the bar was left where it stood "..b.Health.." "..drawn)
        h.UpdateHealthBar=old h.AIHealthThresholdReached=reached h.ActiveEnemies[590]=nil table.remove(h.MP_Sync.room.units)
    end
    -- Eris has 40000 health: a point above the border isn't past it, whoever is left behind follows, and a beaten boss goes down for all
    do local g=peers[2] local S=h.MP_Sync local rk=S.room.key local ended,fell={},{}
        local old={} for i,p in ipairs({h,g}) do
            old[i]={p.AIHealthThresholdReached,p.Damage,p.UpdateHealthBar}
            p.UpdateHealthBar=function() end
            p.AIHealthThresholdReached=function(u) ended[i]=(ended[i] or 0)+1 u.AIStageActive=u.AIStageActive+1 u.AIEndHealthThreshold=({0.68,0.36,0})[u.AIStageActive] end
            p.Damage=function(u) fell[i]=true u.Health=0 u.IsDead=true end
            p.eris={Name="Eris",IsBoss=true,ObjectId=592,Health=27288,MaxHealth=40000,AIEndHealthThreshold=0.68,AIStageActive=1,ActivationFinished=true,CombatKey="Eris:1",MPReg=rk,Checkpoint={seq=1,stage="nil/1/0.68",acks={},open=true}}
            p.ActiveEnemies[592]=p.eris table.insert(p.MP_Sync.room.units,p.eris) p.MP_Sync.room.combatUnits=p.MP_Sync.room.combatUnits or {} p.MP_Sync.room.combatUnits["Eris:1"]=p.eris end
        local function word(hp) g.thread(function() g.MP_Sync.compareHealth(1,{key="Eris:1",stage="nil/1/0.68",hp=hp,mh=40000,ai=1}) end) run(0.2) end
        word(27201) word(27201) word(27201) assert(not ended[2],"went on alone")
        word(27200) word(27200) assert(ended[2]==1,"did not follow the host's end of the stage")
        local function late() h.thread(function() h.MP_Combat.ready(2,{rk=rk,key="Eris:1",stage="nil/2/0.36",seq=1}) end) end
        late() run(1.5) late() run(0.2) assert(not ended[1],"no time for the usual word") run(2) late() run(0.3) assert(ended[1]==1,"the host stayed behind")
        h.eris.AIStageActive,h.eris.AIEndHealthThreshold,h.eris.SharedThreshold=1,0.68,nil ended[1]=0
        h.thread(function() S.catchUp(S.room,h.eris) end) run(4) assert(ended[1]==2 and fell[1],"the host had to finish her alone "..ended[1])
        for i,p in ipairs({h,g}) do p.AIHealthThresholdReached,p.Damage,p.UpdateHealthBar=table.unpack(old[i],1,3) p.ActiveEnemies[592]=nil p.MP_Sync.room.combatUnits["Eris:1"]=nil
            for k=#p.MP_Sync.room.units,1,-1 do if p.MP_Sync.room.units[k]==p.eris then table.remove(p.MP_Sync.room.units,k) end end end
    end
    -- hit shields: a friend's hit takes one off here too, and no health goes with it
    local function shot(m) m.e,m.rk,m.l,m.n,m.mh,m.x,m.y,m.o="dmg",h.MP_Sync.room.key,"2.899","Post",100,90000,90000,502 peers[2].net.sendEvent(m) run(0.6) end
    h.posts[2].HitShields=3
    shot({a=0,sh=1,hs=2}) assert(h.posts[2].HitShields==2 and h.posts[2].Health==100,"shield not shared")
    shot({a=0,sh=1,hs=1}) assert(h.posts[2].HitShields==1)
    shot({a=4,hs=1}) assert(h.posts[2].HitShields==1 and h.posts[2].Health==96,"a curse goes past the shield")
    shot({a=6}) assert(h.posts[2].HitShields==0 and h.posts[2].Health==90,"the shield outlived the friend's")
    h.posts[2].Health=100
    -- and one's own shielded hit is told
    do local p=peers[2] local u=p.posts[1] u.HitShields=1 local seen
        local old=p.MP_Net.sendEvent
        p.MP_Sync.afterLocalDamage(u,true,100,nil,2) run(0.6)
        assert(h.posts[1].Health==100)
        h.posts[1].HitShields=2 u.HitShields=0 p.MP_Sync.afterLocalDamage(u,true,100,nil,1) run(0.6)
        assert(h.posts[1].HitShields==1,"own broken shield not told "..tostring(h.posts[1].HitShields))
    end
    hit(900,502) assert(h.posts[2].Health==95 and h.posts[1].Health==100,"hit on the wrong post "..h.posts[1].Health.."/"..h.posts[2].Health)
    h.MP_Sync.room.byLid["2.901"]=h.posts[1] hit(901,502) assert(h.posts[2].Health==90 and h.posts[1].Health==100,"a wrong pairing stayed")
    -- the host's hub holds one god three times: so does a friend's; only a stand-in for another god isn't doubled
    do local g=peers[2] local old={g.GetEligibleLootNames,g.SetupRoomReward,g.LootData} local pick="ZeusUpgrade"
        g.LootData={DemeterUpgrade={},ZeusUpgrade={},HeraUpgrade={}} g.GetEligibleLootNames=function() return {"DemeterUpgrade","ZeusUpgrade"} end
        g.SetupRoomReward=function(_,r) if not r.ForceLootName then r.ForceLootName=pick end end
        local chosen={} local function door(god) local r={Name="N_Combat01"} assert(g.MP_Sync.giveReward(r,{room="N_Combat01",rew="Boon",store="RunProgress",god=god},{chosen=chosen})) return r.ForceLootName end
        assert(door("DemeterUpgrade")=="DemeterUpgrade") local again=door("DemeterUpgrade") assert(again=="DemeterUpgrade","the host's second door of that god became "..again)
        assert(door("HeraUpgrade")=="ZeusUpgrade") pick="ApolloUpgrade" assert(door("ZeusUpgrade")=="ApolloUpgrade","the stand-in's god came twice")
        g.GetEligibleLootNames,g.SetupRoomReward,g.LootData=table.unpack(old,1,3)
    end
    -- back in Ephyra's hub: everyone meets the shades the host's game rolled, also who was there first
    do local got={} local old={}
        for i,p in ipairs(peers) do old[i]={p.ChooseEncounter,p.SetupEncounter,p.StartEncounter,p.EncounterData}
            p.EncounterData={HubReturnSpawners01={Name="HubReturnSpawners01"},HubReturnZombieStatue01={Name="HubReturnZombieStatue01"}}
            p.ChooseEncounter=function() return {Name=i==1 and "HubReturnSpawners01" or "HubReturnZombieStatue01"} end
            p.SetupEncounter=function(d) return {Name=d.Name} end p.StartEncounter=function(_,_,e) got[i]=e end end
        local function back(p) p.MP_Patterns.reload(function() error("rolled alone") end,p.CurrentRun.CurrentRoom,{}) end
        back(peers[2]) run(0.5) assert(not got[2],"did not wait for the host's")
        back(peers[1]) for i=3,#peers do run(0.3) back(peers[i]) end run(0.5)
        for i=1,#peers do assert(got[i] and got[i].Name=="HubReturnSpawners01" and got[i].MPHost.key==got[1].MPHost.key and got[i].MPHost.prefix=="back/","other shades in world "..i) end
        for i,p in ipairs(peers) do p.ChooseEncounter,p.SetupEncounter,p.StartEncounter,p.EncounterData=table.unpack(old[i],1,4) end
    end
    -- a Fog Emitter: only one's own place in the fog decides, a friend inside it hurts him here too
    do local u=h.posts[2] u.InvulnerableFlags={Generic=true} hit(902,502) assert(u.Health==90,"an untouchable enemy was hurt")
        u.DefaultAIData={FogRadius=725} hit(903,502) assert(u.Health==85,"a friend's hit from inside the fog was lost")
        u.InvulnerableFlags={Generic=true,Other=true} hit(904,502) assert(u.Health==85)
        u.InvulnerableFlags,u.DefaultAIData={},nil u.Health=90
    end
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


