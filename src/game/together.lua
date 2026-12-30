-- Encounters and purchases the party shares beyond the room's own fight:
-- Arachne's cocoons, Infernal Troves and the other challenge switches, and the
-- Chaos gate that a Well of Charon item brings.
local T = {}
MP_Together = T

local net = MP_Net
local clock = (rom.socket or require("socket")).gettime
local function S() return MP_Sync end
local function L() return MP_Sync.own end
local function shared() return S().route.runId ~= nil and L().online() and L().inRun() end
local function here() return CurrentRun and CurrentRun.CurrentRoom end

-- ------------------------------------------------------------------ cocoons
-- Placed and filled from one seed, so every world has the same ones in the
-- same order, and one that a player breaks breaks for everyone.

function T.placeCocoons(base, source, args, ...)
	if not shared() then return base(source, args, ...) end
	local room = here()
	local res = table.pack(S().withSeed(S().hashText(L().roomKey(room) .. "|cocoons"), base, source, args, ...))
	T.cocoons = { room = room, list = {} }
	for _, id in ipairs(room.CoocoonIds or {}) do
		local o = MapState.ActiveObstacles[id]
		local spot = o and o.OccupyingSpawnPointId -- a point of the map, the same in every world
		if spot then o.MPCocoon = spot T.cocoons.list[spot] = o end
	end
	-- broken by friends who got here first
	local early = T.early
	if early and early.rk == L().roomKey(room) then for i in pairs(early.list) do T.breakCocoon(i) end end
	return table.unpack(res, 1, res.n)
end

function T.breakCocoon(i)
	local c = T.cocoons
	local o = c and c.room == here() and c.list[i]
	if not o or o.IsDead or o.MPBroken then return end
	o.MPBroken = true
	thread(Kill, o, { Killed = true })
end

function T.beforeKill(victim)
	if type(victim) ~= "table" or not victim.MPCocoon or victim.MPBroken or victim.IsDead or not shared() then return end
	victim.MPBroken = true
	L().send({ e = "cocoon", rk = L().roomKey(here()), i = victim.MPCocoon })
end

function T.onCocoon(_, m)
	if type(m.rk) ~= "string" or type(m.i) ~= "number" then return end
	if shared() and T.cocoons and T.cocoons.room == here() and m.rk == L().roomKey(here()) then T.breakCocoon(m.i) return end
	if not T.early or T.early.rk ~= m.rk then T.early = { rk = m.rk, list = {} } end
	T.early.list[m.i] = true
end

-- ------------------------------------------------------------------- troves
-- Whoever opens one pays for it. The fight starts for everyone, with the same
-- waves, and each player gets the reward from their own trove.

local function prepare(room, switch, spec)
	local enc = room.ChallengeEncounter
	enc.MPHost = { key = L().roomKey(room) .. ":trove:" .. tostring(enc.Name), prefix = "trove/", cr = spec.cr, sm = spec.sm }
	switch.MPShared = true
end

function T.startTrove(base, switch, ...)
	local room = here()
	local enc = room and room.ChallengeEncounter
	if type(switch) == "table" and enc and not switch.MPShared and shared() and net.isActive() then
		S().guard("shareTrove", function()
			local spec = S().encounterSpec(enc)
			prepare(room, switch, spec)
			local m = { e = "trove", rk = L().roomKey(room), id = switch.ObjectId, sw = switch.Name, v = switch.StartingValue }
			for k, v in pairs(spec) do m[k] = v end
			L().send(m)
		end)
	end
	return base(switch, ...)
end

function T.onTrove(from, m)
	if not shared() or m.rk ~= L().roomKey(here()) or MP_Party.down then return end
	local room = here()
	local switch, enc = room.ChallengeSwitch, room.ChallengeEncounter
	if not switch or not enc or not EncounterData[m.en] then
		S().notify(L().playerName(from) .. " opened a trove that you don't have here")
		return
	end
	if switch.MPShared or enc.InProgress or enc.Completed then return end -- opened here at the same moment
	if enc.Name ~= m.en then
		local other = DeepCopyTable(EncounterData[m.en])
		if other.Generated then GenerateEncounter(CurrentRun, room, other) end
		other.Switch, other.SpawnNearId = switch, switch.ObjectId
		room.ChallengeEncounter, enc = other, other
	end
	S().applyComposition(enc, m)
	prepare(room, switch, m)
	if type(m.v) == "number" and switch.Name == m.sw then switch.StartingValue = m.v end
	switch.StartingValue = switch.StartingValue or 0
	switch.Purchased, switch.ReadyToUse = true, false
	if switch.TextAnchorId then pcall(DestroyTextBox, { Id = switch.TextAnchorId }) end
	S().notify(L().playerName(from) .. " opened a trove - fight together")
	thread(StartChallengeEncounter, switch)
end

-- ------------------------------------------------------- locked trapdoors
-- Oceanus locks some exits until a small fight beside them is won (AttemptUseDoor,
-- RoomLogic.lua:762-803). Every world fought its own, whenever its player got to
-- it. Now whoever tries the lock starts that fight for everyone, and the door
-- opens for all.

T.LOCK_WAIT = 20

local function lockedDoor(id)
	for _, door in pairs(MapState and MapState.OfferedExitDoors or {}) do
		if type(door) == "table" and door.ObjectId == id then return door end
	end
end

function T.lockReady(door)
	return type(door) == "table" and door.EncounterCost ~= nil and door.ReadyToUse and not door.EncounterCostStarted and not door.InUse
		and not here().Leaving and not MP_Party.down
		and (type(CheckRoomExitsReady) ~= "function" or CheckRoomExitsReady(here()) == true)
		and next(here().ActiveEncounters or {}) == nil
end

-- This player's try on a door: true when it is a lock to be fought open here.
function T.tryLock(door)
	if type(door) ~= "table" or door.EncounterCost == nil or not shared() then return false end
	if S().exitFor(L().depth()) and not door.EncounterCostStarted then
		door.EncounterCost = nil -- the party goes through it already
		return false
	end
	if not T.lockReady(door) then return door.EncounterCostStarted == true end
	if not T.lock or T.lock.door ~= door or T.lock.room ~= here() then T.lock = { door = door, room = here() } end
	return true
end

-- The fight as it starts: mine is told to the others, a friend's replaces what was rolled here.
function T.lockFight(enc)
	local lock = T.lock
	if not lock or type(enc) ~= "table" or lock.room ~= here() or enc.Name ~= lock.door.EncounterCost or enc.MPHost then return end
	T.lock = nil
	local spec = lock.spec
	if spec then
		S().applyComposition(enc, spec)
	else
		spec = S().encounterSpec(enc)
		if net.isActive() then
			local m = { e = "lock", rk = L().roomKey(here()), id = lock.door.ObjectId }
			for k, v in pairs(spec) do m[k] = v end
			L().send(m)
		end
	end
	enc.MPHost = { key = L().roomKey(here()) .. ":lock:" .. tostring(lock.door.ObjectId), prefix = "lock" .. tostring(lock.door.ObjectId) .. "/",
		cr = spec.cr, sm = spec.sm }
	-- kept for a friend who arrives later
	if type(T.fought) ~= "table" or T.fought.room ~= here() then T.fought = { room = here() } end
	T.fought[lock.door.ObjectId] = spec
end

-- Who arrives later sees the locks as they were at first. They ask once, and
-- hear which are open by now and which fight is going on.
function T.lockTick()
	local room = here()
	if not shared() or not room or T.lockAsked == room or room.Leaving or MP_Party.down or not net.isActive() then return end
	for _, door in pairs(MapState and MapState.OfferedExitDoors or {}) do
		if type(door) == "table" and T.lockReady(door) then
			T.lockAsked = room
			L().send({ e = "lock", ask = true, rk = L().roomKey(room) })
			return
		end
	end
end

local function answerLocks()
	local list = T.fought
	if type(list) ~= "table" or list.room ~= here() then return end
	for id, spec in pairs(list) do
		local door = id ~= "room" and lockedDoor(id)
		if door then
			local m = { e = "lock", rk = L().roomKey(here()), id = id }
			if door.EncounterCost == nil then
				m.open = true
			else
				for k, v in pairs(spec) do if m[k] == nil then m[k] = v end end
			end
			L().send(m)
		end
	end
end

-- A friend has won this one already.
local function openLock(door)
	door.EncounterCost = nil
	local function unlock() StopAnimation({ DestinationId = door.ObjectId, Names = { "OceanusManholeLockIdleGlow", "OceanusManholeLockIdle", "OceanusManholeLockIdleIn" } }) end
	unlock()
	-- its boards may only just be appearing, and go on to the next picture by themselves
	thread(function()
		local room = here()
		for _ = 1, 4 do
			wait(0.75)
			if here() ~= room then return end
			unlock()
		end
	end)
	CreateAnimation({ DestinationId = door.ObjectId, Name = "OceanusManholeUnlock", Group = "FX_Terrain_Top" })
	if door.Room and door.Room.ChosenRewardType ~= "Shop" and HasHeroTraitValue("AllowDoorReroll") then door.CanBeRerolled = true end
	CreateDoorRewardPreview(door)
	thread(ExitDoorUnlockedPresentation, door)
	RefreshUseButton(door.ObjectId, door)
end

function T.onLock(from, m)
	if not shared() or m.rk ~= L().roomKey(here()) then return end
	if m.ask then answerLocks() return end
	if MP_Party.down then return end
	local room, door = here(), lockedDoor(m.id)
	if not door or door.EncounterCost == nil or door.EncounterCostStarted then return end
	if m.open then openLock(door) return end
	S().notify(L().playerName(from) .. " tried a locked door - fight together")
	thread(function()
		local t = clock()
		while here() == room and door.EncounterCost ~= nil and not T.lockReady(door) and clock() - t < T.LOCK_WAIT do wait(0.1) end
		if here() ~= room or not T.lockReady(door) then return end
		T.lock = { door = door, room = room, spec = m }
		AttemptUseDoor(door, { MPLock = true })
	end)
end

-- -------------------------------------------------------------- Chaos gate
-- The Well item that brings a Chaos gate to the next room that can have one
-- brings it to everyone, free of the health it usually costs. Only the buyer
-- pays. Nobody is made to go in, and a save that hasn't met Chaos gets none.

local GATE = "ForceSecretDoor"

local function ownGate()
	local ok, v = pcall(HasHeroTraitValue, GATE)
	return ok and v and true or false
end

function T.gateTick()
	if not shared() or not CurrentRun.Hero or CurrentRun.Hero.IsDead then return end
	local own = ownGate()
	if not own then CurrentRun.MPGateMine, T.gateTo = nil, nil return end
	-- The order has one number and is kept with the run. It goes out again when
	-- the party changes, so a friend who comes back gets it too, and only once.
	if type(CurrentRun.MPGateMine) ~= "string" then CurrentRun.MPGateMine = L().me() .. "." .. L().depth() end
	if not net.isActive() then T.gateTo = nil return end
	local who = {}
	for slot, p in pairs(net.players) do who[#who + 1] = slot .. tostring(p.name) end
	table.sort(who)
	local to = CurrentRun.MPGateMine .. "|" .. table.concat(who, "/")
	if to == T.gateTo then return end
	T.gateTo = to
	L().send({ e = "gate", run = L().runTag(), id = CurrentRun.MPGateMine })
end

function T.onGate(from, m)
	if not L().inRun() or m.run ~= L().runTag() or type(m.id) ~= "string" then return end
	CurrentRun.MPGateSeen = CurrentRun.MPGateSeen or {}
	if CurrentRun.MPGateSeen[m.id] then return end
	CurrentRun.MPGateSeen[m.id] = true
	CurrentRun.MPGate = (CurrentRun.MPGate or 0) + 1
	S().notify(L().playerName(from) .. " bought a Chaos gate for the party")
end

function T.secrets(base, run, ...)
	local owed = shared() and (tonumber(CurrentRun.MPGate) or 0) > 0 and not ownGate()
	local room = here()
	if owed and room then
		S().guard("sharedGate", function()
			local met = GameState.TextLinesRecord and GameState.TextLinesRecord.ChaosFirstPickUp
			if not met or room.ForceSecretDoor or CurrentRun.IsDreamRun then return end
			if IsEmpty(GetIdsByType({ Name = "SecretPoint" })) then return end
			if not IsGameStateEligible(room, NamedRequirementsData.ForceSecretDoorRequirements) then return end
			room.ForceSecretDoor, room.SecretDoorHealthCost = true, 0
			CurrentRun.MPGate = CurrentRun.MPGate - 1
			S().logLine("The party's Chaos gate is here")
		end)
	end
	return T.place(base, run, ...)
end

-- ------------------------------------------------------------ spurned gods
-- In a Trial everyone picks a boon of their own, so the god who strikes back is
-- after the player who turned him down. Friends see his attacks too, only for the eye.

local function spurned(id)
	local room = here()
	if not id or not room or not room.Encounter or not room.Encounter.SpurnedGodName or MP_Avatar.replaying or not shared() or not net.isActive() then return end
	local u = ActiveEnemies and ActiveEnemies[id]
	return type(u) == "table" and type(u.Name) == "string" and u.Name:find("UpgradeRoomWeapon$") and u or nil
end

function T.godShot(args)
	if type(args) ~= "table" or type(args.Name) ~= "string" or not spurned(args.Id) then return end
	local at = GetLocation({ Id = args.FireFromTarget and args.DestinationId or args.Id })
	if not at or not at.X then return end
	local a = args.Angle
	if not a and args.DestinationId and not args.FireFromTarget and args.DestinationId ~= args.Id then a = GetAngleBetween({ Id = args.Id, DestinationId = args.DestinationId }) end
	L().send({ e = "god", m = MP_Sync.mapName, n = args.Name, x = at.X, y = at.Y, a = a or GetAngle({ Id = args.Id }), at = true })
end

function T.godSign(args)
	if type(args) ~= "table" or type(args.Name) ~= "string" or not args.Name:find("^Devotion") or not spurned(args.DestinationId) then return end
	local at = GetLocation({ Id = args.DestinationId })
	local key, t = args.Name .. args.DestinationId, (rom.socket or require("socket")).gettime()
	if T.signed == key and t - (T.signedAt or 0) < 0.1 then return end
	T.signed, T.signedAt = key, t
	if at and at.X then L().send({ e = "god", m = MP_Sync.mapName, fx = args.Name, x = at.X, y = at.Y, a = GetAngle({ Id = args.DestinationId }) }) end
end

function T.onGod(from, m)
	local g = MP_Sync.ghosts[from]
	if not g or m.m ~= MP_Sync.mapName or type(m.x) ~= "number" or type(m.y) ~= "number" or config and config.ShowOtherShots == false then return end
	if type(m.n) == "string" and #m.n < 60 and ProjectileData[m.n] then
		MP_Avatar.replay(MP_Avatar.shoot, g, { n = m.n, x = m.x, y = m.y, a = tonumber(m.a), at = true })
	elseif type(m.fx) == "string" and #m.fx < 60 and m.fx:find("^Devotion[%w_]+$") then
		MP_Avatar.replay(function()
			local spot = SpawnObstacle({ Name = "BlankObstacle", LocationX = m.x, LocationY = m.y, Group = "Standing" })
			if tonumber(m.a) then SetAngle({ Id = spot, Angle = m.a }) end
			CreateAnimation({ Name = m.fx, DestinationId = spot })
			thread(DestroyOnDelay, { spot }, 3)
		end)
	end
end

-- ------------------------------------------------------------------ places
-- A map has several spots for a Well, a trove, a shop or a stand, and each game
-- drew its own: one player's trove stood across the room from everyone else's.
-- Each kind gets a spot of its own per room, the same for everybody, whichever
-- of the other kinds a player has there.

local KINDS = { IsWellShopEligible = 1, IsSurfaceShopEligible = 1, IsSellTraitShopEligible = 3, IsMetaRewardStandEligible = 4 }
local TROVE = 2

-- The next spot drawn is for this kind, if it is to stand here.
function T.chose(name, ok)
	if T.placing and KINDS[name] then T.placing.kind = ok and KINDS[name] or TROVE end
	return ok
end

function T.spots(ids, kind)
	local p = T.placing
	local list = p.lists[ids]
	if #ids == 0 then return nil end
	local order = p.orders[list]
	for i = 0, #order - 1 do
		local id = order[(kind - 1 + i) % #order + 1]
		for k, v in pairs(ids) do
			if v == id then table.remove(ids, k) return id end
		end
	end
	return nil
end

function T.idsByType(base, args, ...)
	local ids = base(args, ...)
	local p, name = T.placing, type(args) == "table" and args.Name
	if not p or type(ids) ~= "table" or name ~= "SecretPoint" and name ~= "ChallengeSwitchBase" then return ids end
	local list = {}
	for _, id in pairs(ids) do list[#list + 1] = id end
	table.sort(list)
	local order, left = {}, { table.unpack(list) }
	while #left > 0 do
		order[#order + 1] = table.remove(left, 1 + S().hashText(p.key .. "|" .. name .. "|" .. #left) % #left)
	end
	p.lists[list], p.orders[name] = name, order
	return list
end

function T.drawSpot(base, t, ...)
	local p = T.placing
	if not p or not t or not p.lists[t] then return base(t, ...) end
	local kind = p.lists[t] == "SecretPoint" and 1 or p.kind
	p.kind = TROVE
	return T.spots(t, kind) or base(t, ...)
end

-- what kind of trove it is, too
function T.drawKind(base, t, ...)
	local p = T.placing
	local first = p and type(t) == "table" and t[1]
	if type(first) ~= "string" or not ObstacleData[first] or not ObstacleData[first].EncounterOptionsName then return base(t, ...) end
	local names = { table.unpack(t) }
	table.sort(names)
	return names[1 + S().hashText(p.key .. "|trove") % #names]
end

function T.place(base, run, ...)
	if not shared() then return base(run, ...) end
	T.placing = { key = tostring(L().roomKey(here())), lists = {}, orders = {}, kind = TROVE }
	local res = table.pack(pcall(base, run, ...))
	T.placing = nil
	if not res[1] then error(res[2], 0) end
	return table.unpack(res, 2, res.n)
end

-- ------------------------------------------------------------------------

-- ------------------------------------------------- fights further into a room
-- At Olympus' gate the fight waits until someone comes near a spot, in each game
-- for its own player: one fought alone while the others stood there with nobody
-- to fight. Whoever is there first starts it for everyone.
T.nearBy, T.nearWaits = {}, {}
function T.near(base, encounter, args, ...)
	if not shared() or config.SharedCombat == false or type(encounter) ~= "table" or type(args) ~= "table" or not here() then return base(encounter, args, ...) end
	local k = L().roomKey(here()) .. "|" .. tostring(encounter.Name) .. "|" .. tostring(args.DestinationId)
	if T.nearBy[k] then return end
	T.nearWaits[k] = tostring(encounter.Name) .. "WithinDistanceOf" .. tostring(args.DestinationId)
	base(encounter, args, ...)
	T.nearWaits[k] = nil
	if not T.nearBy[k] then
		T.nearBy[k] = true
		L().send({ e = "near", k = k })
	end
end
function T.onNear(_, m)
	if type(m.k) ~= "string" or #m.k > 200 or T.nearBy[m.k] then return end
	T.nearCount = (T.nearCount or 0) + 1
	if T.nearCount > 60 then T.nearBy, T.nearCount = {}, 0 end
	T.nearBy[m.k] = true
	if T.nearWaits[m.k] then notifyExistingWaiters(T.nearWaits[m.k]) end
end

function T.tick()
	S().guard("sharedGateTick", T.gateTick)
	S().guard("lockTick", T.lockTick)
end

T.events = { cocoon = T.onCocoon, trove = T.onTrove, gate = T.onGate, god = T.onGod, lock = T.onLock, near = T.onNear }

function T.install(hook)
	hook("SetupArachneCombatEncounter", T.placeCocoons)
	hook("StartChallengeEncounter", T.startTrove)
	hook("WaitForWithinDistance", T.near)
	hook("StartEncounter", function(base, run, room, enc, ...)
		S().guard("lockFight", T.lockFight, enc)
		return base(run, room, enc, ...)
	end)
	-- which exits are locked is the same for all: no dice of one's own here
	hook("CheckExitPreUnlock", function(base, ...)
		S().encGen = S().encGen + 1
		local res = table.pack(pcall(base, ...))
		S().encGen = S().encGen - 1
		if not res[1] then error(res[2], 0) end
		return table.unpack(res, 2, res.n)
	end)
	hook("HandleSecretSpawns", T.secrets)
	hook("CreateProjectileFromUnit", function(base, args, ...) S().guard("godShot", T.godShot, args) return base(args, ...) end)
	hook("CreateAnimation", function(base, args, ...) S().guard("godSign", T.godSign, args) return base(args, ...) end)
	hook("GetIdsByType", T.idsByType)
	hook("RemoveRandomValue", T.drawSpot)
	hook("GetRandomValue", T.drawKind)
	for name, kind in pairs(KINDS) do
		hook(name, function(base, ...)
			return T.chose(name, base(...))
		end)
	end
end

return T
