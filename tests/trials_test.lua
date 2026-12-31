-- Chaos Trials, module alone: who may start which, joining, the boss' reward, a fallen player's win
if not files["game/trials.lua"] then return end
local function world(slot)
    local e={} for _,k in ipairs({"assert","type","tonumber","pairs","ipairs","pcall","tostring","table","string"}) do e[k]=_G[k] end
    e.game=e e.config={} e.said={} e.sent={} e.started={}
    e.BountyData={A={Name="A",IsPackagedBounty=true,UnlockGameStateRequirements={true},Encounters={"BossHecate01"},ForcedReward="Big",ForcedRewardRepeat="Small"},B={Name="B",IsPackagedBounty=true,UnlockGameStateRequirements={false}},R={Name="R",RandomMetaUpgradeCostTotal=20}}
    e.GameState={PackagedBountyClears={},WorldUpgradesAdded={WorldUpgradeBountyBoard=true}} e.CurrentHubRoom={} e.NamedRequirementsData={HecateMissing={},SurfaceRouteLockedByTyphonKill={}} function e.IsGameStateEligible(_,q) if q.NamedRequirements then return e.lastChapter and q.NamedRequirements[1]=="HecateMissing" or false end return q[1] end e.CurrentRun={Hero={}}
    function e.GetDisplayName(a) return "Trial of "..a.Text end
    function e.thread(f) f() end
    function e.Contains(t,v) for _,x in pairs(t) do if x==v then return true end end return false end
    e.MP_Net={players={[1]={},[2]={}},isActive=function() return true end,isHost=function() return slot==1 end,sendEvent=function(m) e.sent[#e.sent+1]=m end}
    e.MP_Party={hold=function(on) e.held=on end}
    e.MP_Sync={hostRoute={},route={runId=7},remote={[1]={},[2]={}},notify=function(t) e.said[#e.said+1]=t end,logLine=function() end,
        guard=function(_,f,...) return f(...) end,escapeBlockReason=function() return e.block end,
        own={me=function() return slot end,playerName=function(i) return i==1 and "Nyx" or "Circe" end,inRun=function() return true end,runTag=function() return "7" end}}
    e.StartPackagedBounty=function(s,b) e.CloseBountyBoardScreen(s,b) e.started[#e.started+1]=b.Data.Name end
    e.CloseBountyBoardScreen=function() e.shut=(e.shut or 0)+1 end
    e.UseBountyBoard=function() e.board=(e.board or 0)+1 end
    e.CheckPackagedBountyCompletion=function() e.won=(e.won or 0)+1 return true end
    e.HeroData={DefaultWeapon="WeaponStaffSwing"}
    function e.StoredGameStateInit(state) e.StoredGameState={PrimaryWeaponName=state.PrimaryWeaponName,LastAwardTrait=state.LastAwardTrait} end
    function e.RestorePackagedBountyGameState()
        e.restores=(e.restores or 0)+1
        e.GameState.PrimaryWeaponName=e.StoredGameState.PrimaryWeaponName
        e.GameState.LastAwardTrait=e.StoredGameState.LastAwardTrait
        e.StoredGameState=nil
    end
    function e.SetupHeroObject(room) e.equipped=e.GameState.PrimaryWeaponName end
    function e.DeathAreaRoomTransition(room) e.CurrentHubRoom=room e.SetupHeroObject(room) return 42 end
    function e.StartOver(args) e.launched=args.ActiveBounty end
    function e.DeepCopyTable(t) local out={} for k,v in pairs(t) do out[k]=type(v)=="table" and e.DeepCopyTable(v) or v end return out end
    function e.AddResource(_,n) e.reward=(e.reward or 0)+n end
    function e.CheckRandomBounties() e.drops=(e.drops or 0)+1 end
    assert(load(files["game/trials.lua"],"@trials","t",e))()
    e.MP_Trials.install(function(n,f) local b=e[n] e[n]=function(...) return f(b,...) end end)
    return e
end
local h,g=world(1),world(2)
-- the host waits until everyone has said which Trials they have, and needs one that all of them have
h.StartPackagedBounty({},{Data=h.BountyData.A}) assert(#h.started==0 and h.said[1]:find("Asking Circe"))
g.MP_Trials.tick(100) g.MP_Trials.tick(101) assert(#g.sent==1 and g.sent[1].l==",A,",g.sent[1].l) h.MP_Trials.listed(2,g.sent[1]) h.MP_Trials.tick(1)
h.StartPackagedBounty({},{Data=h.BountyData.B}) assert(#h.started==0 and h.said[2]=="Circe hasn't unlocked Trial of B yet",h.said[2])
assert(h.sent[1].e=="trialNo" and #h.sent==1) g.MP_Trials.told(1,h.sent[1]) assert(g.said[1]==h.said[2],"only the host was told") g.said={} h.sent={}
h.said={} g.sent={}
-- in the last chapter of the story the game shuts the stone: nobody is led past that
g.lastChapter=true g.MP_Trials.tick(200) h.MP_Trials.listed(2,g.sent[1]) h.StartPackagedBounty({},{Data=h.BountyData.A}) assert(#h.started==0 and h.said[1]=="Circe can't take a Chaos Trial at this point of the story",h.said[1])
g.MP_Sync.hostRoute.start={tb="A"} assert(g.MP_Trials.join() and #g.started==0) g.MP_Sync.hostRoute.start=nil
g.lastChapter=nil g.sent={} g.MP_Trials.tick(300) h.MP_Trials.listed(2,g.sent[1]) h.said={} h.sent={} g.sent={} g.said={}
-- the host takes any fixed Trial; one thrown anew for each player is refused
h.StartPackagedBounty({},{Data=h.BountyData.A}) assert(h.started[1]=="A" and h.shut==1)
h.StartPackagedBounty({},{Data=h.BountyData.R}) assert(#h.started==1 and h.said[1]:find("can't be shared"))
-- a friend waits for the host, goes into the host's Trial whatever they pick, and needs no unlocked stone
g.block="Wait for Nyx to start the run first" g.StartPackagedBounty({},{Data=g.BountyData.B}) assert(#g.started==0 and g.said[1]==g.block)
g.block=nil g.MP_Sync.hostRoute.start={} g.StartPackagedBounty({},{Data=g.BountyData.B}) assert(#g.started==0 and g.said[2]:find("normal run"))
assert(not g.MP_Trials.join()) g.UseBountyBoard({}) assert(g.board==1)
g.MP_Sync.hostRoute.start={tb="A"} g.StartPackagedBounty({},{Data=g.BountyData.B}) assert(g.started[1]=="A" and g.said[3]=="Nyx chose Trial of A, so you go there" and g.shut==1)
assert(g.MP_Trials.join() and g.started[2]=="A" and g.shut==1,"by the way out, with no screen to shut")
g.UseBountyBoard({}) assert(#g.started==3 and g.board==1)
-- not unlocked in the friend's own save: they stay out of it, and are told
g.MP_Sync.hostRoute.start={tb="B"} g.said={} assert(g.MP_Trials.join() and #g.started==3 and g.said[1]=="Circe hasn't unlocked Trial of B yet" and g.sent[#g.sent].e=="trialNo") g.StartPackagedBounty({},{Data=g.BountyData.A}) assert(#g.started==3 and g.said[2]:find("hasn't unlocked"))
g.GameState.WorldUpgradesAdded={} assert(g.MP_Trials.mine()==",,") g.GameState.WorldUpgradesAdded={WorldUpgradeBountyBoard=true}
g.MP_Sync.hostRoute.start={tb="Unknown"} assert(g.MP_Trials.join() and #g.started==3)
-- alone, or on one's own route, nothing changes
g.config.FollowHostRoute=false g.StartPackagedBounty({},{Data=g.BountyData.R}) assert(g.started[4]=="R") g.config.FollowHostRoute=nil
-- same Trial or not
g.CurrentRun.ActiveBounty="A" assert(g.MP_Trials.same({tb="A"}) and not g.MP_Trials.same({}) and not g.MP_Trials.same({tb="B"})) 
-- the boss' reward goes by each player's own record
local boss={Name="F_Boss01",LegalEncounters={"BossHecate01"}}
assert(g.MP_Trials.reward(boss)=="Big" and g.MP_Trials.reward({Name="F_Combat01",LegalEncounters={"GeneratedF"}})==nil)
g.GameState.PackagedBountyClears.A=1 assert(g.MP_Trials.reward(boss)=="Small")
-- won: said once, a fallen friend wins too and leaves the way the game ends it
h.CurrentRun.ActiveBounty="A" h.CheckPackagedBountyCompletion() assert(h.sent[1].e=="trialWon" and h.sent[1].n=="A")
g.CurrentRun.CurrentRoom={Name="F_Boss01",Encounter={Name="BossHecate01"}}
g.MP_Trials.won(1,h.sent[1]) assert(not g.won,"who stands wins by themselves")
g.MP_Party.down={} g.CurrentRun.MPDown=true g.MP_Trials.won(1,{run="8",n="A"}) assert(not g.won)
local complete=g.CheckPackagedBountyCompletion
g.CheckPackagedBountyCompletion=function() return false end
g.MP_Trials.won(1,h.sent[1])
assert(not g.MP_Party.down.trialWon,"rejected completion must not block a real wipe")
g.CheckPackagedBountyCompletion=complete
g.MP_Trials.won(1,h.sent[1]) assert(g.won==1 and g.MP_Party.down.trialWon=="A") g.MP_Trials.won(1,h.sent[1]) assert(g.won==1)
assert(not g.MP_Trials.leaves() and g.MP_Party.down) g.CurrentRun.BountyCleared=true assert(g.MP_Trials.leaves() and not g.MP_Party.down and not g.CurrentRun.MPDown and g.held==false)
print("trials")

-- A story flashback bypasses HubPostBountyLoad. Keep the borrowed gear until the real hub.
for _,slot in ipairs({1,2}) do
    local p=world(slot)
    p.StoredGameStateInit({PrimaryWeaponName="WeaponAxe",LastAwardTrait="Keepsake"})
    p.CurrentRun.ActiveBounty="A" p.CurrentRun.BountyCleared=slot==2
    p.GameState.PrimaryWeaponName="WeaponStaffSwing"
    p.DeathAreaRoomTransition({Name="Flashback_Hub_Main"})
    assert(not p.restores and p.StoredGameState)
    p.MP_Net.isActive=function() return false end
    assert(p.DeathAreaRoomTransition({Name="Hub_Main"})==42)
    assert(p.equipped=="WeaponAxe" and p.GameState.LastAwardTrait=="Keepsake" and not p.StoredGameState,"flashback stranded the Trial loadout")
    p.DeathAreaRoomTransition({Name="Hub_PreRun"})
    assert(p.restores==1)
end
do
    local p=world(2)
    p.StoredGameStateInit({}) p.CurrentRun.ActiveBounty="A"
    p.CurrentHubRoom={Name="Hub_PreRun"} p.SetupHeroObject(p.CurrentHubRoom)
    assert(p.equipped=="WeaponStaffSwing" and p.restores==1)
    p.StoredGameStateInit({PrimaryWeaponName="WeaponAxe"}) p.RestorePackagedBountyGameState()
    p.DeathAreaRoomTransition({Name="Hub_Main"}) assert(p.restores==2)
    p.MP_Net.isActive=function() return false end
    p.StoredGameStateInit({PrimaryWeaponName="WeaponTorch"})
    p.DeathAreaRoomTransition({Name="Hub_Main"}) assert(p.restores==2 and p.StoredGameState)
end

for _,route in ipairs({"Surface","Underworld"}) do
 for level=1,2 do
    local name="PackageBountyRandom"..route.."_Difficulty"..level
    local fear=level==1 and 0 or 20
    local function setup(slot)
        local p=world(slot)
        p.ConsumableData={GemPointsBigDrop={AddResources={GemPoints=50}}}
        p.BountyData[name]={Name=name,RandomBountyStreakEligible=true,IsPackagedBounty=true,
            RandomShrineUpgradePointTotal=fear,UnlockGameStateRequirements={true},Encounters={"Final"},
            LootOptions={{Name="GemPointsBigDrop",Overrides=level==1 and {AddResources={GemPoints=40}} or {}}}}
        assert(p.MP_Trials.mine():find("Random"..route.."_Difficulty"..level))
        p.MP_Vows={read=function(s) return {vow=2},s.cost end}
        p.MP_Sync.hostRoute.start={tb=name,cost=fear}
        p.CurrentRun.CurrentRoom={Encounter={Name="Final"}}
        return p
    end
    local p=setup(2)
    p.MP_Sync.hostRoute.start.cost=fear+1
    p.StartPackagedBounty({},{Data=p.BountyData[name]}) assert(#p.started==0)
    p.MP_Sync.hostRoute.start.cost=fear
    p.StartPackagedBounty({},{Data=p.BountyData[name]}) assert(#p.started==1)
    p.StoredGameStateInit({PrimaryWeaponName="Original"})
    p.GameState.LastAwardTrait="Personal"
    p.StartOver({ActiveBounty=name})
    assert(p.launched==name and p.GameState.ShrineUpgrades.vow==2 and p.GameState.LastAwardTrait=="Personal")
    p.CurrentHubRoom=nil p.CurrentRun.ActiveBounty=name
    p.MP_Trials.checkpoint()
    local saved=p.DeepCopyTable(p.CurrentRun)
    local again=setup(2)
    again.StoredGameStateInit({PrimaryWeaponName="BeforeReload"})
    again.StoredGameState=nil
    again.CurrentRun=again.DeepCopyTable(saved)
    again.DeathAreaRoomTransition({Name="Hub_Main"})
    assert(again.equipped=="Original" and again.restores==1,"first hub setup missed saved Trial kit")
    -- the game's own way home asks for the stored loadout before the hub is set up
    local home=setup(2)
    home.StoredGameStateInit({PrimaryWeaponName="BeforeReload"}) home.StoredGameState=nil
    home.CurrentRun=home.DeepCopyTable(saved)
    home.RestorePackagedBountyGameState() home.SetupHeroObject({Name="Hub_PreRun"})
    assert(home.equipped=="Original" and home.restores==1 and not home.StoredGameState and not home.CurrentRun.MPTrialKit,"the way home lost the Trial kit "..tostring(home.equipped).." "..tostring(home.StoredGameState).." "..tostring(home.CurrentRun.MPTrialKit))
    local q=setup(2)
    q.CurrentRun=saved q.MP_Trials.recover()
    q.DeathAreaRoomTransition({Name="Hub_Main"})
    assert(q.equipped=="Original" and q.restores==1 and not q.CurrentRun.MPTrialKit)
    p.MP_Party.down={} p.CheckRandomBounties() assert(not p.drops)
    p.CurrentRun.BountyCleared=true -- RecordRunCleared precedes UnlockRoomExits
    assert(p.CheckPackagedBountyCompletion())
    assert(p.CheckPackagedBountyCompletion() and p.won==1 and p.CurrentRun.MPTrialCredited==name)
    assert(p.reward==(level==1 and 40 or 50))
    p.MP_Trials.rewardFallen(p.CurrentRun,p.BountyData[name])
    assert(p.reward==(level==1 and 40 or 50))
    local s=setup(1) s.CurrentRun.ActiveBounty=name
    s.CheckRandomBounties() s.CheckRandomBounties() assert(s.drops==1 and not s.reward)
 end
end
