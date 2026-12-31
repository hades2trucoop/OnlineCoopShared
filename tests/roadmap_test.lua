local src=io.open("test.lua"):read("*a")
local cut_at=src:find("for _,count in ipairs%({2,3,4}%) do")
assert(load(src:sub(1,cut_at-1)..[==[
local function into(p,code) return assert(load(code,"@p","t",setmetatable({},{__index=p,__newindex=p})))() end
for _,drop in ipairs({0,0.2}) do for _,count in ipairs({2,3,4}) do
    queue,peers,loss={}, {}, 0
    for i=1,count do
        local p=peer(i) peers[i]=p
        if i==1 then assert(p.MP_Net.host(27777,"P1")) else assert(p.MP_Net.join("10.0.0.1",27777,"P"..i)) end
        advance(25)
    end
    for i,p in ipairs(peers) do
        into(p,[[
            ActiveScreens={} SessionMapState={} FrameState={} RequiredKillEnemies={} ScreenWidth=1920 ScreenHeight=1080
            rngState=slot*977 rngObj={Seed=function(_,n) rngState=n end,Random=function(_,lo,hi) rngState=(rngState*48271)%2147483647 if lo then return lo+rngState%(hi-lo+1) end return rngState/2147483647 end}
            function GetGlobalRng() return rngObj end
            function RandomInt(lo,hi,r) return (r or rngObj):Random(lo,hi) end
            down={} function IsControlDown(a) return down[a.Name]==true end
            texts={} made=0 gone=0
            function CreateScreenObstacle() made=made+1 return 50000+made end
            function Destroy(a) if a.Id>=50000 then gone=gone+1 texts[a.Id]=nil end pos[a.Id]=nil end
            function CreateTextBox(a) texts[a.Id]=a.Text end
            function SetScaleX() end function SetScaleY() end
            function GetResourceAmount(n) return GameState.Resources[n] or 0 end
            function SpendResource(n,a) if GetResourceAmount(n)<a then return false end GameState.Resources[n]=GetResourceAmount(n)-a return true end
            function AddResource(n,a) GameState.Resources[n]=GetResourceAmount(n)+a end
            GameState.Resources={Money=200} GameState.TextLinesRecord={ChaosFirstPickUp=true}
            effects={}
            EffectData={WeakPrimary={EffectGroup="Weak",DisplaySuffix="Weak",EffectData={Type="DAMAGE_OUTPUT",Duration=1,Modifier=0.7}},
                BurnEffect={EffectGroup="Burn",EffectData={Amount=5}},DamageShareEffect={EffectGroup="DamageShare",EffectData={Amount=1}}}
            function EffectApply(v,a) effects[#effects+1]=a.EffectName procs=(procs or 0)+#CurrentRun.Hero.HeroTraitValuesCache.OnEffectApplyFunction end
            function ApplyEffect(a) lastApplied=a EffectApply(ActiveEnemies[a.DestinationId],{EffectName=a.EffectName,Duration=a.DataProperties.Duration,AttackerTable=CurrentRun.Hero}) end
            CurrentRun.Hero.HeroTraitValuesCache={OnEffectApplyFunction={{}}}
            function SetupArachneCombatEncounter()
                CurrentRun.CurrentRoom.CoocoonIds={}
                for i=1,8 do local id=7000+i MapState.ActiveObstacles[id]={ObjectId=id,Name=GetRandomValue({"A","B","C"}),OccupyingSpawnPointId=RandomInt(100,900000)} table.insert(CurrentRun.CurrentRoom.CoocoonIds,id) end
            end
            MapState.ActiveObstacles={} MapState.RoomRequiredObjects={}
            function DestroyTextBox() end
            EncounterData={TimeChallengeF={Name="TimeChallengeF"},Other={Name="Other"}}
            started=0 function StartChallengeEncounter(s) started=started+1 CurrentRun.CurrentRoom.ChallengeEncounter.InProgress=true end
            NamedRequirementsData={ForceSecretDoorRequirements={}} function IsGameStateEligible() return true end
            points={1} function GetIdsByType() return points end
            gate=false function HasHeroTraitValue(n) return n=="ForceSecretDoor" and gate or false end
            doors={} 
            for _,n in ipairs({"IsWellShopEligible","IsSellTraitShopEligible","IsSurfaceShopEligible","IsMetaRewardStandEligible"}) do _ENV[n]=function() return has and has[n] or false end end
            ObstacleData={} for _,n in ipairs({"SwitchA","SwitchB","SwitchC"}) do ObstacleData[n]={EncounterOptionsName="X"} end
            function HandleSecretSpawns(r)
                if places then
                    local ids=GetIdsByType({Name="ChallengeSwitchBase"})
                    if IsWellShopEligible() then places.well=RemoveRandomValue(ids) end
                    if IsSellTraitShopEligible() then places.sell=RemoveRandomValue(ids) end
                    if IsSurfaceShopEligible() then places.surface=RemoveRandomValue(ids) end
                    places.kind=GetRandomValue({"SwitchC","SwitchA","SwitchB"}) places.trove=RemoveRandomValue(ids)
                    if IsMetaRewardStandEligible() then places.stand=RemoveRandomValue(ids) end
                    places.left=#ids
                    return
                end
                local c=r.CurrentRoom if c.ForceSecretDoor then doors[#doors+1]=c.SecretDoorHealthCost or 30 end end
            function DamageHero(v,a) end
            ScreenData=ScreenData or {} function SetInteractProperty() end function UseableOff() end
            ScreenData.TraitTrayScreen={PinOffsetX=970,PinOffsetY=45,DefaultPinSpacing=230,CategoryCenterX=240,CategorySpacingX=110,ItemCategories={{Name="A"},{Name="B"},{Name="C"},{Name="D"}}}
            function DeepCopyTable(t) if type(t)~="table" then return t end local r={} for k,v in pairs(t) do r[k]=DeepCopyTable(v) end return r end
            function OpenTraitTrayScreen(a) local s=DeepCopyTable(ScreenData.TraitTrayScreen) for k,v in pairs(a.OverwriteSelf or {}) do s[k]=v end
                s.ActiveCategoryIndex,s.Frames,s.Components=1,{},{} for i,c in ipairs(s.ItemCategories) do s.Components["Category"..c.Name]={Id=60000+i} end return s end
            TraitData={ZeusA={Icon="i1",Slot="Melee"},HeraB={Icon="i2"},PoseC={Icon="i3"},Hid={Icon="x"}}
            function GetTraitFrame(t) return "Frame_"..t.Rarity end
            CurrentRun.Hero.Traits={{Name="ZeusA",Rarity="Rare",StackNum=2},{Name="Hid",Hidden=true}}
        ]])
        p.prime()
        into(p,[[ CurrentRun.Hero.HeroTraitValuesCache={OnEffectApplyFunction={{}}} CurrentRun.CurrentRoom.ActiveEncounters={} CurrentRun.CurrentRoom.Kills={} ActiveEnemies[unit.ObjectId]=unit MP_Sync.mapName="F_Combat08" ]])
    end
    local shop=false
    local function run(secs)
        for i=1,math.floor(secs/0.05) do
            for slot,p in ipairs(peers) do
                local s={x=slot*100,y=0,hp=80,mh=100,mp=1,mm=50,m="F_Combat08",fr="test",ir=true,dp=p.MP_Sync.own.depth(),tk=p.MP_Party.tokens()}
                p.MP_Gifts.state(s) p.MP_Net.sendState(s)
            end
            advance(2)
            for _,p in ipairs(peers) do p.MP_Together.tick() p.MP_Builds.tick() p.MP_Gifts.tick() p.MP_Stats.tick() assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | ")) end
        end
    end
    local function find(p,x) for _,t in pairs(p.texts) do if t:find(x,1,true) then return true end end end
    local function press(p,c) p.down[c]=true run(0.1) p.down[c]=nil run(0.1) end
    local h,g=peers[1],peers[2]
    loss=drop
    run(1)
    -- cocoons: same everywhere, break together, once
    for _,p in ipairs(peers) do p.SetupArachneCombatEncounter({}, {}) end
    for i=1,8 do for _,p in ipairs(peers) do
        assert(p.MapState.ActiveObstacles[7000+i].OccupyingSpawnPointId==h.MapState.ActiveObstacles[7000+i].OccupyingSpawnPointId)
        assert(p.MapState.ActiveObstacles[7000+i].Name==h.MapState.ActiveObstacles[7000+i].Name)
    end end
    g.Kill(g.MapState.ActiveObstacles[7003],{AttackerTable=g.CurrentRun.Hero})
    run(2)
    for _,p in ipairs(peers) do for i=1,8 do assert((p.MapState.ActiveObstacles[7000+i].IsDead or false)==(i==3)) end end
    -- one broken before a friend's room is ready
    g.CurrentRun.CurrentRoom.Name="F_Late" h.CurrentRun.CurrentRoom.Name="F_Late" h.MP_Together.cocoons=nil
    g.SetupArachneCombatEncounter({}, {}) g.Kill(g.MapState.ActiveObstacles[7005]) run(2)
    assert(not h.MapState.ActiveObstacles[7005].IsDead)
    h.SetupArachneCombatEncounter({}, {}) assert(h.MapState.ActiveObstacles[7005].IsDead)
    g.CurrentRun.CurrentRoom.Name="F_Combat08" h.CurrentRun.CurrentRoom.Name="F_Combat08"
    -- trove: opened by one, starts once for each, those without one are only told
    for i,p in ipairs(peers) do if i<4 then
        p.CurrentRun.CurrentRoom.ChallengeSwitch={ObjectId=88,Name="TimeChallengeSwitch",StartingValue=i*10,KeyCost=1}
        p.CurrentRun.CurrentRoom.ChallengeEncounter={Name=i==3 and "Other" or "TimeChallengeF",SpawnWaves={{Spawns={{Name="Guard",Generated=true,TotalCount=i}}}}}
    end end
    local before=g.GameState.Resources.LockKeys
    g.StartChallengeEncounter(g.CurrentRun.CurrentRoom.ChallengeSwitch)
    run(2)
    for i,p in ipairs(peers) do
        assert(p.started==(i<4 and 1 or 0),i..":"..p.started)
        if i<4 then local e=p.CurrentRun.CurrentRoom.ChallengeEncounter
            assert(e.Name=="TimeChallengeF" and e.MPHost.key==g.CurrentRun.CurrentRoom.ChallengeEncounter.MPHost.key and e.MPHost.prefix=="trove/")
            assert(p.CurrentRun.CurrentRoom.ChallengeSwitch.StartingValue==20) end
        if i==1 then assert(p.CurrentRun.CurrentRoom.ChallengeEncounter.SpawnWaves[1].Spawns[1].TotalCount==2) end
    end
    -- bought gate: once per friend, free, waits for a room with a place for it
    g.gate=true run(2) run(1)
    assert(h.CurrentRun.MPGate==1 and g.CurrentRun.MPGate==nil)
    g.MP_Together.gateTo=nil run(1) assert(h.CurrentRun.MPGate==1,'order taken twice')
    if h.CurrentRun.MPGate==1 then local seen=h.CurrentRun.MPGateSeen h.CurrentRun.MPGate=nil h.CurrentRun.MPGateSeen=nil g.MP_Together.gateTo=nil run(1) assert(h.CurrentRun.MPGate==1,'missed order not sent again') end
    h.points={} h.HandleSecretSpawns(h.CurrentRun) assert(#h.doors==0 and h.CurrentRun.MPGate==1)
    h.points={1} h.GameState.TextLinesRecord={} h.HandleSecretSpawns(h.CurrentRun) assert(#h.doors==0)
    h.GameState.TextLinesRecord={ChaosFirstPickUp=true} h.HandleSecretSpawns(h.CurrentRun)
    assert(#h.doors==1 and h.doors[1]==0 and h.CurrentRun.MPGate==0)
    h.CurrentRun.CurrentRoom.ForceSecretDoor=nil h.HandleSecretSpawns(h.CurrentRun) assert(#h.doors==1)
    g.gate=false run(0.2)
    -- the god one player turned down: friends see his attacks, harmless
    for i,p in ipairs(peers) do
        p.gods={} p.oldShoot=p.MP_Avatar.shoot p.MP_Avatar.shoot=function(gh,m) p.gods[#p.gods+1]=m end
        p.oldEnc=p.CurrentRun.CurrentRoom.Encounter p.CurrentRun.CurrentRoom.Encounter={SpurnedGodName="ZeusUpgrade"}
        p.ActiveEnemies[880]={Name="ZeusUpgradeRoomWeapon",ObjectId=880} p.pos[880]={X=70*i,Y=5,angle=33} p.ProjectileData.DevotionZeus={}
        p.MP_Sync.ghosts[g.MP_Net.mySlot]=p.MP_Sync.ghosts[g.MP_Net.mySlot] or {id=77}
    end
    g.MP_Together.godShot({Name="DevotionZeus",Id=880}) g.MP_Together.godShot({Name="DevotionZeus",Id=1}) run(0.4)
    for i,p in ipairs(peers) do
        assert(#p.gods==(p==g and 0 or 1),"god's shots "..i.." "..#p.gods)
        if p~=g then assert(p.gods[1].x==g.pos[880].X and p.gods[1].a==33 and p.gods[1].at) end
        p.MP_Avatar.shoot=p.oldShoot p.CurrentRun.CurrentRoom.Encounter=p.oldEnc p.ActiveEnemies[880]=nil
    end
    -- a trove, a Well and a stand: the same places for everyone, also when somebody lacks one of them
    for _,p in ipairs(peers) do p.MP_Sync.extras=nil end -- (this fixture sets one room up several times)
    for i,p in ipairs(peers) do
        p.oldPoints=p.points p.places={} p.points={} for k=1,5 do p.points[k]=900+(k*i)%5+k*10*0 end
        p.points=({ {901,902,903,904,905},{905,903,901,902,904},{903,905,904,902,901},{902,901,905,904,903} })[i]
        p.has={IsWellShopEligible=i~=2,IsMetaRewardStandEligible=true,IsSellTraitShopEligible=i==3}
        p.HandleSecretSpawns(p.CurrentRun)
        local a,b=h.places,p.places
        assert(b.trove==a.trove and b.stand==a.stand and b.kind==a.kind and (i==2 or b.well==a.well),"places differ "..i.." "..tostring(a.trove).." "..tostring(b.trove))
        assert(b.trove~=b.well and b.trove~=b.stand and b.stand~=b.well and b.sell~=b.trove,"two things on one spot")
        assert(b.left==5-2-(i~=2 and 1 or 0)-(i==3 and 1 or 0),"left "..b.left)
    end
    -- once the host's word is there, everyone has what the host has, whatever their own save says
    run(0.5)
    local host for _,p in ipairs(peers) do if p.MP_Net.isHost() then host=p end end
    assert(host)
    for i,p in ipairs(peers) do if p~=host then
        p.places={} p.points={901,902,903,904,905}
        p.HandleSecretSpawns(p.CurrentRun)
        for _,k in ipairs({"trove","well","stand","sell"}) do assert(p.places[k]==host.places[k],"extras "..i.." "..k.." "..tostring(p.places[k]).." "..tostring(host.places[k])) end
    end end
    for i,p in ipairs(peers) do p.points=p.oldPoints p.places=nil end
    -- effects: weak is shared once, no echo, no boon of the receiver's; damage effects stay
    for _,p in ipairs(peers) do p.effects={} p.procs=0 p.unit.ActivationFinished=true end
    g.EffectApply(g.unit,{EffectName="WeakPrimary",AttackerTable=g.CurrentRun.Hero,Duration=8,Modifier=0.6})
    g.EffectApply(g.unit,{EffectName="BurnEffect",AttackerTable=g.CurrentRun.Hero})
    g.EffectApply(g.unit,{EffectName="DamageShareEffect",AttackerTable=g.CurrentRun.Hero})
    run(2)
    for i,p in ipairs(peers) do
        assert(#p.effects==(i==2 and 3 or 1),i..": "..table.concat(p.effects,","))
        assert(p.procs==(i==2 and 3 or 0))
        assert(#p.CurrentRun.Hero.HeroTraitValuesCache.OnEffectApplyFunction==1)
    end
    -- a boss who waits for somebody in a conversation: the curse comes off at once, nobody else gets it, nothing is undone twice
    do local waits=true local off,undone,was={},0,{} for i,p in ipairs(peers) do was[i]=p.MP_Sync.bossWaits p.MP_Sync.bossWaits=function() return waits end p.effects={} p.unit.MPFxOut,p.unit.MPFxIn=nil,nil end
        g.ClearEffect=function(a) off[#off+1]=a.Name end
        g.EffectApply(g.unit,{EffectName="WeakPrimary",AttackerTable=g.CurrentRun.Hero,Duration=8,Modifier=0.6}) run(1)
        for i,p in ipairs(peers) do assert(#p.effects==0,"a waiting boss was cursed "..i) end
        assert(off[1]=="WeakPrimary" and #off==1 and g.unit.MPFxHeld.WeakPrimary)
        g.EffectApply(g.unit,{EffectName="RavenFamiliarMark"}) assert(#g.effects==0 and off[2]=="RavenFamiliarMark","the raven's mark") off[2]=nil
        g.EffectApply(g.unit,{EffectName="Unknown"}) assert(#g.effects==1,"nobody's effect") g.effects={}
        -- the boss's own, and one that was on her before the wait
        g.EffectApply(g.unit,{EffectName="Shell",AttackerTable=g.unit}) assert(#g.effects==1,"the boss's own effect")
        g.unit.ActiveEffects={BurnEffect=1} g.EffectApply(g.unit,{EffectName="BurnEffect",AttackerTable=g.CurrentRun.Hero}) assert(#g.effects==2 and #off==1,"an older curse") g.unit.ActiveEffects=nil
        waits=false g.EffectApply(g.unit,{EffectName="WeakPrimary",AttackerTable=g.CurrentRun.Hero,Duration=8,Modifier=0.6}) run(1)
        assert(#g.effects==3 and not g.unit.MPFxHeld.WeakPrimary) for i,p in ipairs(peers) do if i~=2 then assert(#p.effects==1,"after the wait "..i) end end
        for i,p in ipairs(peers) do p.MP_Sync.bossWaits=was[i] end g.ClearEffect=nil end
    -- the stagger of a hit: once for everyone, not for bosses or through armor, no echo
    for _,p in ipairs(peers) do p.EffectData.OnHitStun={StunAnimationType="Default"} p.effects={} p.lastApplied=nil end
    g.EffectApply(g.unit,{EffectName="OnHitStun",AttackerTable=g.CurrentRun.Hero,Duration=0.4}) run(0.1)
    for i,p in ipairs(peers) do assert(#p.effects==1,"stagger "..i.." "..#p.effects)
        if i~=2 then local d=p.lastApplied.DataProperties assert(d.Duration==0.4 and d.DisableMove and d.DisableAttack) end end
    g.unit.IsBoss=true g.EffectApply(g.unit,{EffectName="OnHitStun",AttackerTable=g.CurrentRun.Hero,Duration=0.4}) g.unit.IsBoss=nil run(0.5)
    for i,p in ipairs(peers) do assert(#p.effects==(i==2 and 2 or 1)) end
    h.unit.HealthBuffer=20 g.EffectApply(g.unit,{EffectName="OnHitStun",AttackerTable=g.CurrentRun.Hero,Duration=0.4}) run(0.5) h.unit.HealthBuffer=nil
    assert(#h.effects==1 and (not peers[3] or #peers[3].effects==2))
    -- builds: known to all, hidden ones not, shown beside the boon screen
    run(3)
    for _,p in ipairs(peers) do p.MetaUpgradeCardData={Slow={Image="CardArt_02"},Cast={Image="CardArt_01"},Off={Image="CardArt_03"}} end
    g.GameState.MetaUpgradeState={Slow={Equipped=true},Cast={Equipped=true},Off={},ArcanaLimit=3} g.MP_Builds.sent=nil run(4)
    assert(table.concat(h.MP_Builds.mates[2].cards,",")=="CardArt_01,CardArt_02","arcana "..table.concat(h.MP_Builds.mates[2].cards or {},","))
    local m=h.MP_Builds.mates[2]
    assert(#m.list==1 and m.list[1].n=="ZeusA" and m.list[1].r=="Rare" and m.list[1].s==2)
    before=h.made-h.gone h.ActiveScreens.TraitTrayScreen={} run(0.2)
    assert(h.made-h.gone>before+5)
    h.ActiveScreens.TraitTrayScreen=nil run(0.2) assert(h.made-h.gone==before,h.made-h.gone-before)
    -- offers: off = one roll; on = leans away from friends' boons, same number of choices
    local rolls=0
    local function base(loot) rolls=rolls+1 loot.UpgradeOptions={{ItemName=h.GetRandomValue({"ZeusA","HeraB","PoseC"})}} end
    for s=1,20 do h.MP_Builds.roll(s,base,{GodLoot=true}) end assert(rolls==20)
    h.config.PreferDifferentBoons=true
    local same=0 for s=1,40 do local l={GodLoot=true} h.MP_Builds.roll(s*31,base,l) if l.UpgradeOptions[1].ItemName=="ZeusA" then same=same+1 end end
    assert(same<=1,same)
    rolls=0 h.MP_Builds.roll(5,function(l) rolls=rolls+1 l.UpgradeOptions={{ItemName="ZeusA"}} end,{GodLoot=true}) assert(rolls<=h.MP_Builds.TRIES+1)
    -- the room's own weapons: a thrown mine lands at the host's spot, a lit fuse and a hit on a steam pipe count for all
    do
        local E=h.MP_Effects
        for i,p in ipairs(peers) do
            p.EnemyData.BloodMine={Name="BloodMine"} p.EnemyData.Pipe={Name="Pipe",HealthTicks=2}
            p.ActivateFuse=function(u) u.FuseActivated=true end p.ProcessHealthBuffer=function(u) u.HealthTicks=u.HealthTicks-1 return true end
            p.Kill=function(u) u.IsDead=true end
            p.mine={Name="BloodMine",ObjectId=2000900+i} p.pipe={Name="Pipe",ObjectId=4242,HealthTicks=2,MaxHealth=0}
            p.ActiveEnemies=p.ActiveEnemies or {} p.ActiveEnemies[4242]=p.pipe p.ActiveEnemies[p.mine.ObjectId]=p.mine
            p.locations=p.locations or {}
        end
        local where={} for i,p in ipairs(peers) do local old,tele=p.GetLocation,p.Teleport where[i]={X=100*i,Y=50}
            p.GetLocation=function(a) if a.Id==p.mine.ObjectId then return where[i] end return old and old(a) end
            p.Teleport=function(a) if a.Id==p.mine.ObjectId then where[i]={X=a.OffsetX,Y=a.OffsetY} return end return tele and tele(a) end
            p.MP_Effects.trap(p.mine) end
        run(1)
        for i,p in ipairs(peers) do assert(p.mine.MPTrap=="1" and where[i].X==100,"mine "..i.." "..tostring(p.mine.MPTrap).." "..where[i].X) end
        do
            local r=g.MP_Sync.room
            local m={rk=r.key,n="BloodMine",k="1",x=100,y=50}
            g.MP_Effects.receiveTrap(1,m)
            assert(#(r.trapTheirs or {})==0,"duplicate mine queued")
            local lit=0
            local old=g.ActivateFuse
            g.ActivateFuse=function(u) lit=lit+1 old(u) end
            g.MP_Effects.receiveFuse(1,{rk=r.key,n=m.n,k="t1"})
            run(0.55)
            g.mine.AIThreadName="x"
            run(0.4)
            assert(lit==1,"delayed fuse lost")
            g.ActivateFuse=old
            g.mine.FuseActivated=nil
        end
        for _,p in ipairs(peers) do p.mine.AIThreadName="x" end g.MP_Effects.fuse(g.mine) run(1) assert(h.mine.FuseActivated,"fuse not shared")
        -- one that goes off the moment it lands, before it is paired with the host's
        for i,p in ipairs(peers) do p.mine={Name="BloodMine",ObjectId=2000950+i} p.ActiveEnemies[p.mine.ObjectId]=p.mine where[i]={X=100*i,Y=50} end
        -- the game can't light one that isn't set up yet
        local lit={} for i,p in ipairs(peers) do lit[i]=p.ActivateFuse p.mine.AIThreadName=p==g and "x" or nil
            p.ActivateFuse=function(u) assert(u.AIThreadName,"lit too early") u.FuseActivated=true end end
        g.MP_Effects.trap(g.mine) g.MP_Effects.fuse(g.mine) g.mine.FuseActivated=true run(0.3) assert(not h.mine.FuseActivated)
        for i,p in ipairs(peers) do if p~=g then p.MP_Effects.trap(p.mine) p.mine.AIThreadName="x" end end run(1)
        for i,p in ipairs(peers) do assert(p.mine.FuseActivated,"early fuse "..i) p.ActivateFuse=lit[i] end
        for n=1,2 do g.MP_Effects.hitFixture(g.pipe,{AttackerTable=g.CurrentRun.Hero}) run(0.5) end
        assert(h.pipe.HealthTicks==0 and h.pipe.IsDead,"pipe "..tostring(h.pipe.HealthTicks))
        -- a heavy weapon's blow counts for as many hits as it does over there
        do
            local got h.pipe.IsDead,h.pipe.OnDamagedFunctionName=nil,"TreeHit" local cf=h.CallFunctionName
            h.CallFunctionName=function(n,u,a,t) if n=="TreeHit" then got=t return end return cf and cf(n,u,a,t) end
            g.pipe.IsDead=nil
            g.MP_Effects.hitFixture(g.pipe,{AttackerTable=g.CurrentRun.Hero,AttackerWeaponData={ImpactReactionHitsOverride=10}}) run(0.5)
            assert(got and got.AttackerWeaponData and got.AttackerWeaponData.ImpactReactionHitsOverride==10,"hits not passed on")
            h.CallFunctionName,h.pipe.OnDamagedFunctionName=cf,nil
        end
        -- a throw flies equally fast everywhere
        h.GetBaseDataValue=function() return 1000 end g.GetBaseDataValue=h.GetBaseDataValue
        h.pipe.IsDead,g.pipe.IsDead=nil,nil
        local a,b={Id=4242,Name="BloodMineToss"},{Id=4242,Name="BloodMineToss"} h.MP_Effects.steady(a) g.MP_Effects.steady(b)
        assert(a.DataProperties and a.DataProperties.Speed==b.DataProperties.Speed and math.abs(a.DataProperties.Speed-1000)<=150 and a.DataProperties.SpeedVariance==0,"throw differs")
    end
    -- gifts: only in a shop, exactly once, confirmed
    assert(not g.MP_Gifts.give(1,"gold"))
    for _,p in ipairs(peers) do p.CurrentRun.CurrentRoom.Store={SpawnedStoreItems={{}}} end
    run(0.5)
    press(g,"SpecialInteract") assert(g.MP_Gifts.isOpen())
    press(g,"Gift") run(8)
    assert(g.GameState.Resources.Money==150 and h.GameState.Resources.Money==250,h.GameState.Resources.Money)
    assert(#g.CurrentRun.MPGifts==0)
    -- any amount: a tap is one coin, holding runs faster, never more than there is or less than one
    do local k=g.MP_Gifts
        assert(k.amount()==50) press(g,"Attack2") assert(k.amount()==51,k.amount()) press(g,"Attack1") press(g,"Attack1") assert(k.amount()==49,k.amount())
        g.down.Attack2=true run(9) g.down.Attack2=nil assert(k.amount()==150,"held "..k.amount()) run(0.2)
        g.down.Attack1=true run(9) g.down.Attack1=nil assert(k.amount()==1,"held down "..k.amount()) run(0.2)
        k.chosen=37 run(0.2) assert(find(g,"{G}  Give 37 gold")) press(g,"Gift") run(8)
        assert(g.GameState.Resources.Money==113 and h.GameState.Resources.Money==287,h.GameState.Resources.Money)
        g.GameState.Resources.Money,h.GameState.Resources.Money=150,250 k.chosen=nil end
    g.CurrentRun.MPTokens=1 run(0.2) press(g,"Use") run(8)
    assert(g.MP_Party.tokens()==0 and h.MP_Party.tokens()==1)
    if #peers>=3 then
        local third=peers[3]
        h.CurrentRun.MPTokens=0
        g.CurrentRun.MPTokens=1
        third.CurrentRun.MPTokens=1
        run(1)
        assert(g.MP_Gifts.give(1,"token") and third.MP_Gifts.give(1,"token"))
        run(4)
        assert(h.MP_Party.tokens()==1 and g.MP_Party.tokens()+third.MP_Party.tokens()==1,"two gifts for one slot")
        assert(#g.CurrentRun.MPGifts==0 and #third.CurrentRun.MPGifts==0)
        g.CurrentRun.MPTokens=0 third.CurrentRun.MPTokens=0
    end
    press(g,"Attack3") assert(not g.MP_Gifts.isOpen() and not find(g,'{A3}  Close'))
    -- everything bought: it stays a shop, for you and for the friends
    for _,p in ipairs(peers) do p.CurrentRun.CurrentRoom.Store.SpawnedStoreItems={} end
    for _,p in ipairs(peers) do assert(p.MP_Gifts.inShop(),"trading gone once all is sold") end
    -- trading never depends on who has fallen, or on carrying a token
    do local P,k=g.MP_Party,g.MP_Gifts
        local ps,pf,pt,pu,used=P.standing,P.fallen,P.tokens,P.useToken,0
        P.useToken=function() used=used+1 return true end
        for _,who in ipairs({"standing","fallen"}) do for n=0,1 do
            P.standing=function() return who=="standing" and {1} or {} end P.fallen=function() return who=="fallen" and {1} or {} end
            P.tokens=function() return n end
            k.close() run(0.3) k.tick() assert(k.offer,"no trading: "..who..", tokens "..n)
            press(g,"SpecialInteract") assert(k.isOpen(),"menu stays shut: "..who..", tokens "..n)
            g.GameState.Resources.Money=150 local had=150
            press(g,"Gift") assert(g.GameState.Resources.Money<had,"no gold given: "..who..n.." had "..tostring(had)) assert(used==0 and not P.reviving(),"giving gold revived somebody")
            press(g,"Attack3") assert(not k.isOpen())
        end end
        P.standing,P.fallen,P.tokens,P.useToken=ps,pf,pt,pu run(8) g.GameState.Resources.Money,h.GameState.Resources.Money=150,250
        -- who has fallen gives nothing away, but the others still see them in the shop
        P.down={at=0} k.tick() assert(k.inShop() and not k.offer and not k.give(1,"gold"),"a fallen player gave gold") P.down=nil
    end
    -- the seats' dice for boons lie far apart
    do local st=g.MP_Sync local a,b,c=st.hashText("k|P1"),st.hashText("k|P2"),st.hashText("k|P3")
        assert(b-a==1 and math.abs(st.stir(a)-st.stir(b))>1000000 and math.abs(st.stir(b)-st.stir(c))>1000000,"neighbouring dice") end
    -- the same god's boon: no two players get the same three while others are left
    do
        local five={"A","B","C","D","E"}
        for n=1,60 do
            local seen={}
            for i,p in ipairs(peers) do
                p.config.PreferDifferentBoons=false
                p.CurrentRun.CurrentRoom.MPOffers=100+n
                local x=1 local rng={Seed=function(_,v) x=v%2147483647 end,Random=function(_,a,b) x=x*48271%2147483647 return a and b and a+x%(b-a+1) or a and 1+x%a or x/2147483647 end}
                local old,oi=p.GetGlobalRng,p.RandomInt p.GetGlobalRng=function() return rng end p.RandomInt=function(a,b) return rng:Random(a,b) end
                local loot={Name="ZeusUpgrade",GodLoot=true}
                p.MP_Sync.offerRoll(function(l) local left={} for k,v in ipairs(five) do left[k]=v end l.UpgradeOptions={}
                    for k=1,3 do l.UpgradeOptions[k]={ItemName=table.remove(left,rng:Random(#left)),Rarity="Common"} end end,loot)
                p.GetGlobalRng,p.RandomInt=old,oi
                local set=p.MP_Sync.offerSet(loot) assert(not seen[set],"the same three boons: "..set) seen[set]=true
            end
        end
    end
    -- enemies held asleep wake, whatever became of the room's own threads
    do
        local st,woken=h.MP_Sync,0 local old,hold=st.asleep,true st.asleep=function() return hold end
        table.insert(st.sleepers,{room=h.CurrentRun.CurrentRoom,from=h.rom.socket and h.rom.socket.gettime() or h.MP_Net.now(),u={Name="Turtle"},base=function(u,a) assert(u.Name=="Turtle" and a==7) woken=woken+1 end,args={7,n=1}})
        st.wake() assert(woken==0 and #st.sleepers==1,"woke too early") hold=false st.wake() st.wake() assert(woken==1 and #st.sleepers==0,"never woke") st.asleep=old
    end
    -- one player's slow motion doesn't stop the fight for the others
    assert(g.MP_Sync.keepsTime("PlayerArmorBreak") and h.MP_Sync.keepsTime("LastStand") and not g.MP_Sync.keepsTime("WeaponHit"),"slow motion")
    -- a friend who never answers: it comes back
    local answer=h.MP_Net.sendEvent
    table.insert(g.CurrentRun.MPGifts,{id="2.77",to=1,name="Nobody",k="gold",a=50}) run(40)
    assert(g.GameState.Resources.Money==200 and #g.CurrentRun.MPGifts==0)
    for _,p in ipairs(peers) do p.CurrentRun.CurrentRoom.Store=nil end
    -- numbers: real losses only, everyone's shown at the end
    h.CurrentRun.MPStats=nil
    h.unit.Health=30 h.unit.IsBoss=true
    h.Damage=h.DamageEnemy
    h.DamageEnemy(h.unit,{DamageAmount=100,AttackerTable=h.CurrentRun.Hero})
    h.DamageHero(h.CurrentRun.Hero,{DamageAmount=15}) h.DamageHero(h.CurrentRun.Hero,{DamageAmount=40,HealthProtected=true}) h.DamageHero(h.CurrentRun.Hero,{DamageAmount=30,OverkillAmount=30})
    assert(h.CurrentRun.MPStats.damage==30 and h.CurrentRun.MPStats.boss==30 and h.CurrentRun.MPStats.taken==15)
    run(5)
    assert(g.CurrentRun.MPTally.P1.damage==30)
    -- the charge a script lights on her goes out for friends too, every part of it
    do local gone,frac={},1 local st,cf=g.StopAnimation,h.GetWeaponChargeFraction
        g.StopAnimation=function(x) for _,n in pairs(x.Names or {x.Name}) do gone[n]=(gone[n] or 0)+1 end end h.GetWeaponChargeFraction=function() return frac end
        h.MP_Avatar.effect({Name="StaffBoltCharge",DestinationId=h.CurrentRun.Hero.ObjectId}) run(6)
        assert(not gone.StaffBoltChargeLoop,"put out while still charging") frac=0 run(6)
        assert(gone.StaffBoltCharge and gone.StaffBoltChargeLoop and gone.StaffBoltChargeLight and gone.StaffBoltChargeAddLoop,"white ball stays")
        local w,all=h.MP_Avatar.windupOf("DaggerCharge_Zeus") assert(w=="WeaponDagger5" and all[5]=="DaggerChargeLoop_Zeus" and not h.MP_Avatar.windupOf("StaffOrbGlow"))
        g.StopAnimation,h.GetWeaponChargeFraction=st,cf end
    -- on the largest bosses a friend's hit sparks where it landed
    do local made={} g.CreateAnimation=function(a) made[#made+1]=a end
        h.unit.DamagedFxAtImpactLocation,g.unit.DamagedFxAtImpactLocation=true,true h.unit.Health=30 g.unit.Health=30
        h.MP_Sync.sawSpark(h.unit,"BigSpark",{ImpactLocationX=812.4,ImpactLocationY=-90,ImpactLocationZ=12})
        h.DamageEnemy(h.unit,{DamageAmount=5,AttackerTable=h.CurrentRun.Hero}) run(4)
        local seen for _,a in ipairs(made) do if a.Name=="BigSpark" then seen=a end end
        assert(seen and seen.LocationX==812 and seen.LocationY==-90 and seen.OverrideLocation and seen.OffsetZ>=12,"spark in the middle")
        h.unit.DamagedFxAtImpactLocation,g.unit.DamagedFxAtImpactLocation=nil,nil h.CurrentRun.MPStats.damage=30 h.CurrentRun.MPStats.boss=30
        g.CurrentRun.MPTally.P1.damage=30 end
    -- a tab of its own among the game's tabs on the victory screen
    do g.ActiveScreens=g.ActiveScreens or {}
        local function has(v) for _,t in pairs(g.texts) do if t==v then return true end end end
        local plain=g.OpenTraitTrayScreen({}) assert(#plain.ItemCategories==3+count and plain.ItemCategories[5].MPSlot==1 and #g.ScreenData.TraitTrayScreen.ItemCategories==4,"a tab for the friend's build, and only that")
        -- the friend's tab: their boons, as strong as they have them
        do local c=plain.ItemCategories[5] local screen=plain screen.ComponentData={DefaultGroup="X"} screen.Icons,screen.TraitComponentDictionary={},{}
            screen.TraitStartX,screen.TraitSpacingX,screen.TraitSpacingY,screen.TraitsPerColumn,screen.TraitStartBottomOffset=50,95,90,7,840
            local n=70000 g.CreateScreenComponent=function(a) n=n+1 return {Id=n,Name=a.Name} end g.AttachLua=function() end g.Attach=function() end g.ScreenHeight=1080
            g.GetProcessedTraitData=function(a) return {Name=a.TraitName,Rarity=a.Rarity,StackNum=a.StackNum} end g.GetTraitIcon=function(t) return "icon_"..t.Name end
            g.GetTraitTooltipTitle=function(t) return t.Name end g.GetTraitTooltip=function(t) if t.Name=="HeraB" then error("needs its owner") end return t.Name end
            g.TraitTrayGetUniqueName=function(b) return b.TraitData.Name end g.SetHighlightedTraitFrame=function() end g.ExtractValues=function() end
            local mate=g.MP_Builds.mates[1] local before=mate.list mate.list={{n="ZeusA",r="Rare",s=3},{n="HeraB",r="Epic",s=1}}
            local w=g.wait g.wait=function() end g[c.DisplayFunctionName](screen,c,{}) g.wait=w
            local z=screen.TraitComponentDictionary.ZeusA assert(z and z.TraitData.StackNum==3 and z.TraitData.Rarity=="Rare" and z.OnPressedFunctionName=="PinTraitDetails" and has("3"),"friend's boon not drawn")
            assert(not screen.TraitComponentDictionary.HeraB and next(screen.Icons,next(screen.Icons)),"a boon that can't be described is still shown")
            mate.list=before end
        g.ActiveScreens.RunClear={} local tray=g.OpenTraitTrayScreen({OverwriteSelf={IgnoreOtherScreenInput=false}})
        assert(#tray.ItemCategories==4+count and tray.ItemCategories[5].Name=="Party" and tray.ItemCategories[6].MPSlot==1 and tray.IgnoreOtherScreenInput==false and #g.ScreenData.TraitTrayScreen.ItemCategories==4)
        assert(has("Party") and not has("The Party"),"tab not named, or shown at once")
        tray.ActiveCategoryIndex=5 g[tray.ItemCategories[5].DisplayFunctionName](tray,tray.ItemCategories[5],{})
        assert(#tray.Frames>40 and has("The Party") and has("P1") and has("P2") and has("30"))
        local first=tray.Frames[1] h.MP_Stats.add("damage",70) run(6) assert(has("100") and tray.Frames[1]~=first,"open tab not kept up to date")
        for _,id in ipairs(tray.Frames) do g.Destroy({Id=id}) end tray.Frames={} tray.ActiveCategoryIndex=1
        h.MP_Stats.add("kills",3) run(6) assert(#tray.Frames==0,"drawn over the boons")
        h.CurrentRun.MPStats.damage=30 g.ActiveScreens.RunClear=nil run(1) assert(g.CurrentRun.MPStats)
        g.CurrentRun.MPTally.P1.damage=30 g.MP_Stats.tabFor=nil end
    g.MP_Stats.finish() g.CurrentHubRoom={Name="Hub_Main"} g.MP_Sync.mapName="Hub_Main" run(4)
    assert(not g.CurrentRun.MPStats and g.MP_Stats.result.rows.P1.damage==30 and g.MP_Stats.result.rows.P2)
    local seen=false for _,t in pairs(g.texts) do if t=="Damage" then seen=true end end assert(seen)
    press(g,"Attack3") run(1) assert(not find(g,'{A3}  Close'))
    print("roadmap",count,drop)
end end
]==],"@roadmap","t",_ENV))()
