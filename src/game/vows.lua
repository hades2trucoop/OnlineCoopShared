local V = {}
function V.encode(order, data, ranks)
    if #order ~= 17 then return nil end
    local digits = {}
    for i, name in ipairs(order) do
        local n = ranks[name] or 0
        if type(n) ~= "number" or n < 0 or n > #data[name].Ranks or n % 1 ~= 0 or n > 9 then return nil end
        digits[i] = string.char(48+n)
    end
    return table.concat(digits)
end
function V.decode(order, data, text)
    if #order ~= 17 or type(text) ~= "string" or #text ~= #order or text:find("[^0-9]") then return nil end
    local ranks, fear = {}, 0
    for i, name in ipairs(order) do
        local n = text:byte(i) - 48
        if n > #data[name].Ranks then return nil end
        ranks[name] = n
        for j=1,n do fear = fear + data[name].Ranks[j].Points end
    end
    return ranks, fear
end
function V.canEquip(ranks, data, cost, maxCost)
    local n = ranks.LimitGraspShrineUpgrade
    if n == 0 then return true end
    if not cost or not maxCost or maxCost <= 0 then return false end
    return cost * 100 <= maxCost * data.LimitGraspShrineUpgrade.Ranks[n].ChangeValue
end

MP_Vows = V
local net = MP_Net
local function known()
    return type(ShrineUpgradeOrder)=="table" and type(MetaUpgradeData)=="table" and GameState and GameState.ShrineUpgrades
end
function V.send(spec)
    if not known() then return end
    spec.vows = V.encode(ShrineUpgradeOrder, MetaUpgradeData, GameState.ShrineUpgrades)
end
function V.read(spec)
    if not known() or not spec then return end
    return V.decode(ShrineUpgradeOrder, MetaUpgradeData, spec.vows)
end
function V.block(spec)
    if not known() or not spec then return end
    local ranks = V.read(spec)
    if not ranks then return "Waiting for the host's vows" end
    if not spec.tb and not V.canEquip(ranks, MetaUpgradeData, GameState.MetaUpgradeCostCache, GameState.MaxMetaUpgradeCostCache) then
        local percent = MetaUpgradeData.LimitGraspShrineUpgrade.Ranks[ranks.LimitGraspShrineUpgrade].ChangeValue
        return "The host's vow limits Grasp to " .. percent .. "% - adjust your Arcana"
    end
end
-- The hub assigns its locked-door callback before the host selects a run.
-- Only a normal run door locked by the guest's *personal* Grasp vow can
-- delegate back to the game's regular start gate. Keep story gates intact.
function V.tryDoor(base,door,args,...)
    local spec=MP_Sync.followingVows and MP_Sync.followingVows()
    local id=door and door.ObjectId
    local hub=HubRoomData and HubRoomData.Hub_PreRun
    local def=hub and hub.ObstacleData and hub.ObstacleData[id]
    if spec and not spec.tb and CurrentHubRoom and CurrentHubRoom.Name=="Hub_PreRun"
        and def and def.OnUsedFunctionName=="UseEscapeDoor" and not door.BlockedByNarrative
        and door.OnUsedFunctionName=="LimitGraspShrineUpgradeEscapeDoorClosed"
        and known() and V.read(spec) and not V.block(spec) and UseEscapeDoor then
        return UseEscapeDoor(door,args,...)
    end
    return base(door,args,...)
end
local function allowed(fear)
    if fear == 0 then return true end
    if not NamedRequirementsData or not NamedRequirementsData.ShrineUnlocked then return false end
    return IsGameStateEligible(nil, { NamedRequirements = { "ShrineUnlocked" } }) and GetMaxShrinePoints() >= fear
end

-- Keep the guest's shrine untouched. Only the current run remembers the loan.
local loan, owner, starting, extracting
local function active()
    return loan and (starting or (owner == CurrentRun and not CurrentHubRoom)) and loan or nil
end
local function refresh()
    if not known() or not ShrineUpgradeExtractValues then return end
    extracting = true
    for _,name in ipairs(ShrineUpgradeOrder) do ShrineUpgradeExtractValues(name) end
    extracting = nil
    if not starting and CurrentRun and not CurrentHubRoom and CurrentRun.Hero then
        for _,mod in pairs(CurrentRun.Hero.IncomingDamageModifiers or {}) do
            if mod.Name=="EnemyDamageShrineUpgrade" then
                mod.NonTrapDamageTakenMultiplier=MetaUpgradeData.EnemyDamageShrineUpgrade.ChangeValue
            end
        end
    end
end
function V.release()
    if not loan then return end
    loan, owner, starting = nil, nil, nil
    refresh()
    -- the game writes the points down anew in every room (PatchLogic), the
    -- host's while this run lasted: from here on they are the own ones again
    if GameState and GetTotalSpentShrinePoints then GameState.SpentShrinePointsCache=GetTotalSpentShrinePoints() end
end
function V.begin(spec)
    V.release()
    local ranks,fear=V.read(spec)
    if not ranks then return end
    loan={ranks=ranks, fear=fear, credit=allowed(fear), text=spec.vows}
    starting=true
    if not loan.credit then MP_Sync.notify("The host's Fear exceeds your unlocks - no Fear credit this run","fear") end
    refresh()
end
function V.bind()
    if not starting or not loan or not CurrentRun then return end
    owner=CurrentRun
    owner.MPSharedVows=loan.text
    if owner.MPNoFear then loan.credit=false end
    owner.MPNoFear=not loan.credit or nil
    starting=nil
    refresh()
end
function V.resume()
    if not CurrentRun or CurrentHubRoom or not CurrentRun.MPSharedVows or owner==CurrentRun then return end
    local ranks,fear=V.read({vows=CurrentRun.MPSharedVows})
    if not ranks then return end
    loan={ranks=ranks,fear=fear,credit=not CurrentRun.MPNoFear,text=CurrentRun.MPSharedVows}
    owner=CurrentRun
    refresh()
end
function V.enter(spec)
    if starting then return end
    if owner==CurrentRun and loan and spec and loan.text==spec.vows then return end
    V.begin(spec)
    V.bind()
    if loan then CurrentRun.ActiveBiomeTimer=GetNumShrineUpgrades("BiomeSpeedShrineUpgrade")>0 end
end
function V.rank(base,name,...)
    local l=active()
    if not l or l.ranks[name]==nil then return base(name,...) end
    if not extracting and CurrentRun and CurrentRun.ShrineUpgradesDisabled and CurrentRun.ShrineUpgradesDisabled[name] then return 0 end
    return l.ranks[name]
end
function V.value(base,name,...)
    local l=active()
    if not l or l.ranks[name]==nil then return base(name,...) end
    local rank=l.ranks[name]
    local data=MetaUpgradeData[name]
    if rank==0 or (CurrentRun and CurrentRun.ShrineUpgradesDisabled and CurrentRun.ShrineUpgradesDisabled[name]) then return data.InactiveChangeValue end
    return data.Ranks[rank].ChangeValue
end

-- Only synchronous accounting calls see this projection. Restore even if another
-- mod throws. Never hold a foreign shrine table across a save or a presentation.
local function account(base,...)
    local l=active()
    if not l and CurrentRun and CurrentRun.MPNoFear and not CurrentHubRoom then l={credit=false} end
    if not l then return base(...) end
    local old,points=GameState.ShrineUpgrades,GameState.SpentShrinePointsCache
    GameState.ShrineUpgrades=l.credit and l.ranks or {}
    GameState.SpentShrinePointsCache=l.credit and l.fear or 0
    local result=table.pack(pcall(base,...))
    GameState.ShrineUpgrades,GameState.SpentShrinePointsCache=old,points
    if not result[1] then error(result[2],0) end
    return table.unpack(result,2,result.n)
end
function V.disconnected()
    if not owner or owner~=CurrentRun or not loan then return end
    -- A Trial must keep its authored difficulty until the game returns the kit.
    if owner.ActiveBounty then return end
    owner.MPSharedVows=nil
    V.release()
    CurrentRun.ActiveBiomeTimer=GetNumShrineUpgrades("BiomeSpeedShrineUpgrade")>0
end
-- The countdown of the Vow of Time started when each player's game had loaded,
-- and stood still only for whoever was choosing something. One clock for the
-- party: the host's. And it stands still for all while it does for anybody.
local BLOCK="OnlineCoopClock"
local function held(flags)
    for name,on in pairs(type(flags)=="table" and flags or {}) do if on and name~=BLOCK then return true end end
    return false
end
local function running() return CurrentRun and CurrentRun.ActiveBiomeTimer and type(CurrentRun.BiomeTime)=="number" and not CurrentHubRoom end
function V.clockState(state)
    if not running() then return end
    state.bt=math.floor(CurrentRun.BiomeTime*100)/100
    if not MP_Party.down and (held(CurrentRun.BlockTimerFlags) or MapState and held(MapState.BlockTimerFlags)) then state.tp=true end
end
function V.clock(t)
    local run=CurrentRun
    if not run or type(run.BlockTimerFlags)~="table" then return end
    local s=MP_Sync
    local stop=false
    if running() and net.isActive() and s.route.runId and config.FollowHostRoute~=false then
        local tag=s.own.runTag()
        for slot,r in pairs(s.remote) do
            if net.players[slot] and r.ir and not r.dead and r.fr==tag and t-(r.t or 0)<3 then
                if r.tp and not r.dn then stop=true end
                -- (between two rooms the time for a new region may be added in one game before the other)
                if slot==1 and not net.isHost() and type(r.bt)=="number" and r.m==s.mapName and not r.nr then
                    local theirs=r.bt-((r.tp or stop) and 0 or math.min(1,math.max(0,t-(r.t or t))))
                    if math.abs(run.BiomeTime-theirs)>0.35 then run.BiomeTime=theirs end
                end
            end
        end
    end
    if stop and not run.BlockTimerFlags[BLOCK] then AddTimerBlock(run,BLOCK)
    elseif not stop and run.BlockTimerFlags[BLOCK] then RemoveTimerBlock(run,BLOCK) end
end
function V.install(hook)
    net.onPartyStop=V.disconnected
    local function wrap(name,f) if type(game[name])=="function" then hook(name,f) end end
    wrap("GetNumShrineUpgrades",V.rank)
    wrap("GetShrineUpgradeChangeValue",V.value)
    wrap("RunStateInit",function(base,...)
        local result=table.pack(base(...))
        if starting then V.bind() else V.resume() end
        return table.unpack(result,1,result.n)
    end)
    wrap("RecordRunStats",account)
    wrap("GetTotalSpentShrinePoints",function(base,...)
        local l=active()
        if l then return l.credit and l.fear or 0 end
        return base(...)
    end)
    wrap("IsGameStateEligible",function(base,source,req,...)
        local l=active()
        if l and req and type(source)=="table" and (source.CompleteGameStateRequirements==req or source.UnlockGameStateRequirements==req and source.Encounters) then
            return account(base,source,req,...)
        end
        return base(source,req,...)
    end)
    for _,name in ipairs({"CheckShrineBounties","MarkShrineBountyComplete","UseMetaRewardStand","IsMetaRewardStandEligible"}) do
        wrap(name,function(base,...)
            local l=active()
            if (l and not l.credit) or (CurrentRun and CurrentRun.MPNoFear and not CurrentHubRoom) then return false end
            return base(...)
        end)
    end
    wrap("LimitGraspShrineUpgradeEscapeDoorClosed",V.tryDoor)
    wrap("SetupHeroObject",function(base,room,...)
        if CurrentHubRoom and room==CurrentHubRoom then V.release() end
        return base(room,...)
    end)
end
return V
