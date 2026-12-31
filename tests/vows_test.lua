if not files["game/vows.lua"] then return end
game=_G
MP_Net={} MP_Sync={notify=function() end}
assert(load(files.vow_local))()
function ProcessSimpleExtractValues() end
function RunStateInit() CurrentRun.ShrineUpgradesDisabled={} end
function SetupHeroObject() end
NamedRequirementsData={ShrineUnlocked={}}
local unlocked=true
function IsGameStateEligible(_,req) if req.NamedRequirements then return unlocked end return true end
function RecordRunStats()
    CurrentRun.Cleared=true
    CurrentRun.ShrinePointsCache=GetTotalSpentShrinePoints()
    GameState.best=math.max(GameState.best,CurrentRun.ShrinePointsCache)
    if CurrentRun.fail then error("test") end
end
local reward=0
function CheckShrineBounties() reward=reward+1 end
function UseMetaRewardStand() reward=reward+1 end
local V=assert(load(files["game/vows.lua"]))()
V.install(function(k,fn) local base=game[k] game[k]=function(...) return fn(base,...) end end)
local mine={EnemyDamageShrineUpgrade=1}
GameState={ShrineUpgrades=mine,SpentShrinePointsCache=1,MetaUpgradeCostCache=19,MaxMetaUpgradeCostCache=30,best=1}
local src={EnemyDamageShrineUpgrade=2,ShopPricesShrineUpgrade=1,HealingReductionShrineUpgrade=2,BiomeSpeedShrineUpgrade=2,LimitGraspShrineUpgrade=1}
local spec={vows=V.encode(ShrineUpgradeOrder,MetaUpgradeData,src)}
assert(V.block(spec))
GameState.MetaUpgradeCostCache=18 assert(not V.block(spec))
assert(V.block({vows="broken"}))
do
    local zero={vows=V.encode(ShrineUpgradeOrder,MetaUpgradeData,{})}
    local door={ObjectId=420947,OnUsedFunctionName="LimitGraspShrineUpgradeEscapeDoorClosed"}
    local function locked() return "locked" end
    CurrentHubRoom={Name="Hub_PreRun"}
    HubRoomData={Hub_PreRun={ObstacleData={[420947]={OnUsedFunctionName="UseEscapeDoor"}}}}
    GameState.MetaUpgradeCostCache=29
    UseEscapeDoor=function() return "open" end
    MP_Sync.followingVows=function() return zero end
    assert(V.tryDoor(locked,door,{})=="open")
    door.BlockedByNarrative=true
    assert(V.tryDoor(locked,door,{})=="locked")
    door.BlockedByNarrative=nil
    MP_Sync.followingVows=function() return spec end
    assert(V.tryDoor(locked,door,{})=="locked")
    MP_Sync.followingVows=nil
    assert(V.tryDoor(locked,door,{})=="locked")
    GameState.MetaUpgradeCostCache=18
    CurrentHubRoom=nil
end
for _,allow in ipairs({false,true}) do
    unlocked=allow CurrentHubRoom=nil CurrentRun={ShrineUpgradesDisabled={}}
    V.begin(spec) CurrentRun={} RunStateInit()
    for name,n in pairs(src) do
        local meta=MetaUpgradeData[name]
        assert(GetNumShrineUpgrades(name)==n and GetShrineUpgradeChangeValue(name)==meta.Ranks[n].ChangeValue and meta.ChangeValue==meta.Ranks[n].ChangeValue,name)
    end
    assert(GameState.ShrineUpgrades==mine and GameState.SpentShrinePointsCache==1)
    CurrentRun.ShrineUpgradesDisabled.BiomeSpeedShrineUpgrade=true
    assert(GetNumShrineUpgrades("BiomeSpeedShrineUpgrade")==0)
    assert(GetShrineUpgradeChangeValue("BiomeSpeedShrineUpgrade")==MetaUpgradeData.BiomeSpeedShrineUpgrade.InactiveChangeValue)
    V.release() V.resume()
    CheckShrineBounties() UseMetaRewardStand()
    assert(reward==(allow and 2 or 0))
    RecordRunStats()
    assert(CurrentRun.Cleared and (allow and GameState.best>1 or not allow and GameState.best==1 and CurrentRun.ShrinePointsCache==0))
    CurrentRun.fail=true assert(not pcall(RecordRunStats))
    assert(GameState.ShrineUpgrades==mine and GameState.SpentShrinePointsCache==1)
    MP_Net.onPartyStop()
    assert(GetNumShrineUpgrades("EnemyDamageShrineUpgrade")==1 and not CurrentRun.MPSharedVows)
end
CurrentRun={ShrineUpgradesDisabled={}}
V.enter({vows=string.rep("0",17)})
assert(GetNumShrineUpgrades("EnemyDamageShrineUpgrade")==0 and not CurrentRun.ActiveBiomeTimer)
CurrentHubRoom={Name="Hub_Main"} SetupHeroObject(CurrentHubRoom)
assert(GetNumShrineUpgrades("EnemyDamageShrineUpgrade")==1)
-- home again: the points spent are the own ones, whatever the run wrote down
unlocked=true CurrentHubRoom=nil CurrentRun={ShrineUpgradesDisabled={}}
local own=GetTotalSpentShrinePoints()
V.begin(spec) CurrentRun={} RunStateInit()
GameState.SpentShrinePointsCache=GetTotalSpentShrinePoints() -- as the game does in every room
assert(GameState.SpentShrinePointsCache>own,"the run doesn't count the host's Fear")
CurrentHubRoom={Name="Hub_Main"} SetupHeroObject(CurrentHubRoom)
assert(GameState.SpentShrinePointsCache==own,"the host's Fear stayed in a friend's save")

-- one countdown for the party
do
    config=config or {} CurrentHubRoom=nil MapState={BlockTimerFlags={}} MP_Party={}
    function AddTimerBlock(r,f) r.BlockTimerFlags[f]=true end function RemoveTimerBlock(r,f) r.BlockTimerFlags[f]=nil end
    local host=false
    MP_Net={players={{},{},{}},isActive=function() return true end,isHost=function() return host end}
    MP_Sync={notify=function() end,route={runId=1},mapName="P1",remote={},own={runTag=function() return "r" end}}
    local V=assert(load(files["game/vows.lua"]))()
    CurrentRun={ActiveBiomeTimer=true,BiomeTime=300,BlockTimerFlags={}}
    local function r(bt,tp,x) local s={t=100,ir=true,fr="r",m="P1",bt=bt,tp=tp} for k,v in pairs(x or {}) do s[k]=v end return s end
    MP_Sync.remote={[1]=r(280)} V.clock(100) assert(CurrentRun.BiomeTime==280)
    MP_Sync.remote={[1]=r(280.2)} V.clock(100) assert(CurrentRun.BiomeTime==280,"no jitter")
    MP_Sync.remote={[1]=r(500,nil,{m="P2"})} V.clock(100) assert(CurrentRun.BiomeTime==280,"another room")
    MP_Sync.remote={[1]=r(500,nil,{fr="other"})} V.clock(100) assert(CurrentRun.BiomeTime==280,"another run")
    -- somebody chooses: it stands still for all, and nobody passes the pause back and forth
    MP_Sync.remote={[1]=r(280),[3]=r(280,true)} V.clock(100) assert(CurrentRun.BlockTimerFlags.OnlineCoopClock)
    local st={} V.clockState(st) assert(st.bt==280 and st.tp==nil)
    CurrentRun.BlockTimerFlags.Screen=true st={} V.clockState(st) assert(st.tp) CurrentRun.BlockTimerFlags.Screen=nil
    MP_Sync.remote[3]=r(280,true,{dn=true}) V.clock(100) assert(not CurrentRun.BlockTimerFlags.OnlineCoopClock,"a fallen player holds nobody up")
    MP_Sync.remote[3]=r(280,true) V.clock(100) V.clock(104) assert(not CurrentRun.BlockTimerFlags.OnlineCoopClock,"an old word doesn't count")
    -- the host keeps his own
    host=true MP_Sync.remote={[2]=r(100)} V.clock(100) assert(CurrentRun.BiomeTime==280)
    -- without the vow there is no clock
    CurrentRun.ActiveBiomeTimer=false st={} V.clockState(st) assert(st.bt==nil) MP_Sync.remote={[2]=r(1,true)} V.clock(100) assert(not CurrentRun.BlockTimerFlags.OnlineCoopClock)
end
