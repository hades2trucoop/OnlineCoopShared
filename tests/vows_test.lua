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
