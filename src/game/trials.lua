-- Chaos Trials (the Pitch-Black Stone). The host picks one there; the others
-- join that one, from the stone or by heading out. It has to be unlocked in the
-- save of everyone in the party: the game does that once a player has beaten the
-- region's boss, so a shared Trial shows nobody a part of the story they haven't
-- reached, and writes nothing into their save they couldn't have got alone. The game gives each player the Trial's weapon, boons and cards and
-- hands their own back afterwards. Rooms, fights, votes, falls and Revive Tokens
-- work as in any run. Winning counts for everyone, also for who had fallen.
local T = {}
MP_Trials = T

local net = MP_Net
local function S() return MP_Sync end
local function L() return MP_Sync.own end

local function data(name) return type(name) == "string" and type(BountyData) == "table" and BountyData[name] or nil end

-- Trials that throw their weapon, cards and vows anew each time would be another
-- one in every world.
local DICE = { "RandomWeaponKitNames", "UseRandomWeaponUpgrade", "RandomKeepsakeNames", "RandomFatedKeepsakeNames",
	"RandomFamiliarNames", "RandomShrineUpgradePointTotal", "RandomMetaUpgradeCostTotal", "RandomBountyStreakEligible" }
local randomTrials = {
	PackageBountyRandomUnderworld_Difficulty1=0, PackageBountyRandomUnderworld_Difficulty2=20,
	PackageBountyRandomSurface_Difficulty1=0, PackageBountyRandomSurface_Difficulty2=20,
}
function T.random(d)
	return d and randomTrials[d.Name]~=nil and d.RandomBountyStreakEligible
		and d.RandomShrineUpgradePointTotal==randomTrials[d.Name]
end
function T.fixed(d)
	for _, k in ipairs(DICE) do if d[k] then return false end end
	return true
end

-- Has this player's own save unlocked it (BountyLogic.lua:43-51), and the stone?
function T.unlocked(d)
	local works = GameState and GameState.WorldUpgradesAdded
	if type(works) ~= "table" or not works.WorldUpgradeBountyBoard then return false end
	return S().guard("trialUnlocked", IsGameStateEligible, d, d.UnlockGameStateRequirements) == true
end

-- In the last chapter of the story, until its true ending, the game shuts the
-- stone (DeathLoopData.lua:6488): Hecate is gone, and her Trials have no boss.
function T.storyLock()
	for _, name in ipairs({ "SurfaceRouteLockedByTyphonKill", "HecateMissing" }) do
		if NamedRequirementsData and NamedRequirementsData[name]
			and S().guard("trialStory", IsGameStateEligible, {}, { NamedRequirements = { name } }) == true then return true end
	end
	return false
end
local LOCKED = " can't take a Chaos Trial at this point of the story"

-- What each player has unlocked, by slot: ",ChaosIntro,Zeus," and so on.
T.have = {}
local function short(name) return (name:gsub("^PackageBounty", "")) end
function T.mine()
	local list = {}
	for name, d in pairs(BountyData) do
		if type(d) == "table" and d.IsPackagedBounty and not d.DebugOnly and (T.fixed(d) or T.random(d)) and T.unlocked(d) then list[#list + 1] = short(name) end
	end
	table.sort(list)
	return "," .. table.concat(list, ",") .. ","
end
-- A friend tells what they have while in the Crossroads, where it matters.
T.EVERY = 5
local toldAt
function T.tick(t)
	if net.isHost() then
		for slot in pairs(T.have) do if not net.players[slot] then T.have[slot] = nil end end
		return
	end
	if not net.isActive() or not CurrentHubRoom or t - (toldAt or 0) < T.EVERY then return end
	toldAt = t
	net.sendEvent({ e = "trials", l = T.mine(), s = T.storyLock() or nil })
end
function T.listed(from, m)
	if type(m.l) == "string" and #m.l < 2000 then T.have[from] = { l = m.l, s = m.s == true } end
end

-- Host: who in the party hasn't got it, or hasn't said yet.
function T.lacking(d)
	local without, silent, story = {}, {}, T.storyLock() and { L().playerName(1) } or {}
	for slot in pairs(net.players or {}) do
		if slot ~= 1 and S().remote[slot] then
			local h = T.have[slot]
			if h and h.s then story[#story + 1] = L().playerName(slot)
			elseif not h then silent[#silent + 1] = L().playerName(slot)
			elseif not h.l:find("," .. short(d.Name) .. ",", 1, true) then without[#without + 1] = L().playerName(slot) end
		end
	end
	if #story > 0 then
		table.sort(story)
		return table.concat(story, " and ") .. LOCKED, true
	elseif #without > 0 then
		table.sort(without)
		return table.concat(without, " and ") .. (#without > 1 and " haven't" or " hasn't") .. " unlocked " .. T.title(d.Name) .. " yet", true
	elseif #silent > 0 then
		table.sort(silent)
		return "Asking " .. table.concat(silent, " and ") .. " which Trials they have. Try again in a moment"
	end
end

function T.title(name)
	local ok, text = pcall(GetDisplayName, { Text = name })
	return ok and type(text) == "string" and #text > 0 and #text < 60 and text or "a Chaos Trial"
end

-- The Trial this world is in, for the word that starts the run (Sync.route.start).
function T.current() return CurrentRun and CurrentRun.ActiveBounty or nil end

-- The Trial the host is on, for a friend who isn't on it yet.
function T.hosts()
	if not net.isActive() or net.isHost() or config.FollowHostRoute == false then return nil end
	local start = S().hostRoute.start
	return start and start.tb or nil
end

-- Is what the host started what this world is about to start?
function T.same(start) return (start and start.tb or nil) == T.current() end

local function say(text) S().notify(text, "trial") end
-- who hasn't unlocked a Trial is something the whole party reads
local function tellAll(text)
	say(text)
	net.sendEvent({ e = "trialNo", why = text })
end
function T.told(_, m)
	if type(m.why) == "string" and #m.why < 200 then say(m.why) end
end
local function notMine(name)
	local ok = L().playerName(L().me())
	tellAll((ok or "A player") .. (T.storyLock() and LOCKED or " hasn't unlocked " .. T.title(name) .. " yet"))
end

-- The game shuts the stone's screen as a Trial starts; who joins by the way out
-- has none open.
function T.shut(base, screen, ...)
	if type(screen) == "table" and screen.MPNone then return end
	return base(screen, ...)
end

-- True when this player went along with the host's Trial (or was told why not).
function T.join()
	local name = T.hosts()
	if not name then return false end
	if T.joining then return true end
	if not data(name) then
		say(L().playerName(1) .. " is in a Trial that your game doesn't have")
		return true
	end
	-- (someone who came to the lobby later)
	if T.storyLock() or not T.unlocked(data(name)) then
		notMine(name)
		return true
	end
	T.joining = true
	S().logLine("Joining the Trial " .. name)
	thread(function()
		StartPackagedBounty({ MPNone = true }, { Data = data(name) })
		T.joining = nil
	end)
	return true
end

-- Keep the local equipment rolls. Only apply the host's vows to the
-- temporary Trial shrine, after the game has saved the original setup.
local selected
function T.startOver(base,args,...)
	local pick=selected
	selected=nil
	if pick and args and args.ActiveBounty==pick.name and pick.ranks and StoredGameState then
		GameState.ShrineUpgrades=pick.ranks
		GameState.SpentShrinePointsCache=pick.fear
	end
	return base(args,...)
end
local function startHere(base, screen, button, ...)
	selected=nil
	local d=button.Data
	if T.random(d) then
		local pick={name=d.Name}
		if not net.isHost() then
			local spec=S().hostRoute.start
			if spec and spec.tb==d.Name and MP_Vows then pick.ranks,pick.fear=MP_Vows.read(spec) end
			if not pick.ranks or pick.fear~=randomTrials[d.Name] then
				say("Waiting for the host's Trial vows")
				return
			end
		end
		selected=pick
	end
	return base(screen,button,...)
end
function T.rolling() return selected~=nil end
function T.start(base, screen, button, ...)
	local d = type(button) == "table" and button.Data
	if not net.isActive() or type(d) ~= "table" then return base(screen, button, ...) end
	if net.isHost() then
		if not T.fixed(d) and not T.random(d) then
			say("This Trial changes for every player, so it can't be shared. Choose another")
			return
		end
		local why, sure = T.lacking(d)
		if why then
			if sure then tellAll(why) else say(why) end
			return
		end
		S().logLine("Trial " .. tostring(d.Name))
		return startHere(base, screen, button, ...)
	end
	if config.FollowHostRoute == false then return base(screen, button, ...) end
	local why = S().guard("trialBlock", S().escapeBlockReason)
	if why then say(why) return end
	if S().remote[1] then
		local name = T.hosts()
		if not name then
			say(L().playerName(1) .. " is on a normal run. Head out to join")
			return
		end
		if d.Name ~= name then
			if not data(name) then say(L().playerName(1) .. " is in a Trial that your game doesn't have") return end
			if T.storyLock() or not T.unlocked(data(name)) then notMine(name) return end
			say(L().playerName(1) .. " chose " .. T.title(name) .. ", so you go there")
			button.Data = data(name)
		end
	end
	if not T.fixed(button.Data) and not T.random(button.Data) then return end
	return startHere(base, screen, button, ...)
end

-- The stone while the host is on a Trial already: straight into it.
function T.stone(base, usee, ...)
	if T.hosts() and not S().guard("trialBlock", S().escapeBlockReason) and T.join() then
		if type(usee) == "table" and usee.ObjectId then pcall(UseableOn, { Id = usee.ObjectId }) end
		return
	end
	return base(usee, ...)
end

-- The boss gives its big reward the first time a player wins a Trial, and a small
-- one after that, so it depends on each player (RewardLogic.lua:75-83).
function T.reward(room)
	local d = data(T.current())
	if not d or d.LootOptions or type(room) ~= "table" or type(d.Encounters) ~= "table" then return nil end
	local legal = room.LegalEncounters or RoomData and RoomData[room.Name] and RoomData[room.Name].LegalEncounters
	if type(legal) ~= "table" then return nil end
	for _, a in pairs(legal) do
		for _, b in pairs(d.Encounters) do
			if a == b then return GameState.PackagedBountyClears[d.Name] ~= nil and d.ForcedRewardRepeat or d.ForcedReward end
		end
	end
end

-- Won. A player who had fallen can't pick up the last reward, which is what ends
-- a Trial, so the others' word ends it there.
local completing
function T.done(base, ...)
	local name = T.current()
	local run=CurrentRun
	if not name or not net.isActive() or not S().route.runId then return base(...) end
	-- RecordRunCleared marks final bosses before the Trial is credited.
    -- Only a completed native bounty payout can suppress a repeat call.
    if completing==run or run.MPTrialCredited==name then return true end
	local fallen=MP_Party.down
	completing=run
	local won=base(...)
	completing=nil
	if won then run.MPTrialCredited=name end
    if won and fallen then T.rewardFallen(run,data(name)) end
	if won and name and net.isActive() and S().route.runId then
		net.sendEvent({ e = "trialWon", run = L().runTag(), n = name })
	end
	return won
end

-- Spectators cannot pick up a random Trial drop. Suppress that local
-- drop and grant its actual reward only once after a confirmed victory.
function T.randomDrop(base,...)
	local d=data(T.current())
	local room=CurrentRun and CurrentRun.CurrentRoom
	if not T.random(d) or not net.isActive() or not S().route.runId or not room or not room.Encounter
		or not Contains(d.Encounters,room.Encounter.Name) then return base(...) end
	if MP_Party.down or CurrentRun.MPTrialDrop then return end
	CurrentRun.MPTrialDrop=true
	return base(...)
end
function T.rewardFallen(run,d)
	if not T.random(d) or run.MPTrialDrop or not d.LootOptions then return end
	local item=d.LootOptions[1]
	if not item or item.Name~="GemPointsBigDrop" then return end
	local reward=item.Overrides and item.Overrides.AddResources or ConsumableData[item.Name].AddResources
	if reward and reward.GemPoints then
		run.MPTrialDrop=true
		AddResource("GemPoints",reward.GemPoints,"GemPointsBigDrop")
	end
end
function T.won(from, m)
	if not L().inRun() or m.run ~= L().runTag() or m.n ~= T.current() or CurrentRun.MPTrialCredited==m.n then return end
	local spectator = MP_Party.down
	if not spectator or spectator.trialWon then return end
	local room = CurrentRun.CurrentRoom
	local d = data(m.n)
	if not d or type(room.Encounter) ~= "table" or not Contains(d.Encounters, room.Encounter.Name) then return end
	-- The victory presentation yields before BountyCleared is set.
	local run=CurrentRun
	spectator.trialWon = m.n
	thread(function()
		if CheckPackagedBountyCompletion() then
			T.rewardFallen(run,d)
			S().logLine("The party won the Trial")
		else
			spectator.trialWon = nil
		end
	end)
end

-- The game ends a won Trial by taking the player out of the world. That is no
-- fall, and nobody is held back by one.
function T.leaves()
	if not CurrentRun or not CurrentRun.BountyCleared then return false end
	if MP_Party.down then
		MP_Party.hold(false)
		MP_Party.down, CurrentRun.MPDown = nil, nil
	end
	return true
end

-- A story flashback can bypass HubPostBountyLoad. Remember only the snapshot
-- created here in co-op, even if the connection closes during the return.
local pending
function T.capture(base, state, ...)
	local result = table.pack(base(state, ...))
	pending = nil
	if net.isActive() and type(StoredGameState) == "table" then
		pending = StoredGameState
		if not pending.PrimaryWeaponName and HeroData then pending.PrimaryWeaponName = HeroData.DefaultWeapon end
	end
	return table.unpack(result, 1, result.n)
end

function T.checkpoint()
	if pending and pending==StoredGameState and T.current() and not CurrentHubRoom and not CurrentRun.MPTrialKit then
		CurrentRun.MPTrialKit={name=T.current(),kit=DeepCopyTable(pending)}
	end
end
function T.recover()
	local saved=CurrentRun and CurrentRun.MPTrialKit
	if type(saved)~="table" or not saved.name or saved.name~=T.current() or type(saved.kit)~="table" then return end
	if not StoredGameState then game.StoredGameState=DeepCopyTable(saved.kit) end
	pending=StoredGameState
end
function T.restore(base,...)
	-- the game's own way home (HubPostBountyLoad) comes here before anything
	-- else, and with nothing stored it would have thrown the copy away as well
	if not StoredGameState then T.recover() end
	local result=table.pack(base(...))
	if not StoredGameState then
		pending=nil
		if CurrentRun then CurrentRun.MPTrialKit=nil end
	end
	return table.unpack(result,1,result.n)
end
function T.returnRoom(base, room, ...)
	-- A reload can discard the temporary game state while the module still
    -- holds the old pointer. Recover before the first hub setup equips a kit.
    if pending and pending ~= StoredGameState then pending = nil end
    if not pending then T.recover() end
	if pending and T.current() and room and (room.Name == "Hub_Main" or room.Name == "Hub_PreRun")
		and not (SessionState and SessionState.InFlashback) and type(RestorePackagedBountyGameState) == "function" then
		pending = nil
		RestorePackagedBountyGameState()
		S().logLine("Restored the Trial loadout on return to " .. room.Name)
	end
	return base(room, ...)
end

function T.install(hook)
	for name, fn in pairs({ StartPackagedBounty = T.start, CloseBountyBoardScreen = T.shut, UseBountyBoard = T.stone,
		CheckPackagedBountyCompletion = T.done, StoredGameStateInit = T.capture,
		StartOver = T.startOver, CheckRandomBounties=T.randomDrop, RestorePackagedBountyGameState=T.restore,
		DeathAreaRoomTransition = T.returnRoom, SetupHeroObject = T.returnRoom }) do
		if type(game[name]) == "function" then hook(name, fn) end
	end
end

T.events = { trialWon = T.won, trials = T.listed, trialNo = T.told }

return T
