-- Chronos' ring: the circle on the ground that has to be held (his rift into
-- Asphodel, and the hold in his own fight). The game picks its spot, moves it
-- and counts by itself in every world, so each player had a ring of their own.
-- Now the host's world does all three and the others draw what it says. Anyone
-- may start it, and it fills while any standing player is inside.
local R = {}
MP_Ring = R

local net = MP_Net
local clock = (rom.socket or require("socket")).gettime
local function S() return MP_Sync end
local function L() return MP_Sync.own end

R.FRESH = 2      -- the host's word on the ring counts this long
R.SAY = 0.15     -- how often the host says where it is
R.SPOT_WAIT = 12 -- how long a friend waits for the host's spot

local function shared()
	return net.isActive() and S().route.runId and L().inRun() and config.SharedCombat ~= false and config.FollowHostRoute ~= false or false
end

local function key() return L().roomKey(CurrentRun.CurrentRoom) end

-- What the host said last about the ring in this room.
local function said()
	local h = R.host
	return h and h.rk == key() and h or nil
end

-- This world draws the host's ring instead of its own.
function R.follows()
	if not shared() or net.isHost() then return false end
	local h = said()
	return h ~= nil and h.at ~= nil and clock() - h.at < R.FRESH
end

local function inside(px, py, x, y, radius)
	local dx, dy = px - x, (py - y) / 0.5 -- the ring lies flat (ScaleY = 0.5)
	return dx * dx + dy * dy <= radius * radius
end

function R.anyInside(x, y, radius)
	local hero = CurrentRun.Hero
	local p = hero.ObjectId and not hero.IsDead and not MP_Party.down and GetLocation({ Id = hero.ObjectId })
	if p and p.X and inside(p.X, p.Y, x, y, radius) then return true end
	if not shared() then return false end
	for _, slot in ipairs(MP_Party.standing()) do
		local r = S().remote[slot]
		if r.dp == L().depth() and r.m == L().currentMap() and clock() - (r.t or 0) < 3 and r.x and r.y
			and inside(r.x, r.y, x, y, radius) then return true end
	end
	return false
end

local function send(m)
	m.e, m.rk = "ring", key()
	net.sendEvent(m)
end

local function spawnSwitch(spot)
	R.switch = { rk = key(), id = SpawnObstacle({ Name = "CapturePointSwitch", DestinationId = spot, Group = "Standing" }) }
	return R.switch.id
end

-- Where the ring starts: one spot for all (HandleManualCapturePointStart, EncounterLogic.lua:2533).
function R.begin(base, encounter, ...)
	if not shared() then return base(encounter, ...) end
	R.switch = nil
	if net.isHost() then
		local spot = SelectSpawnPoint(CurrentRun.CurrentRoom, { PreferredSpawnPoint = "EnemyPoint" }, { SpawnNearId = CurrentRun.Hero.ObjectId,
			SpawnRadius = encounter.CapturePointSpawnRadius or 9999, SpawnRadiusMin = encounter.CapturePointSpawnRadiusMin or 1250 })
		R.spot = { rk = key(), p = spot }
		spawnSwitch(spot)
		send({ k = "spot", p = spot })
	else
		local rk, from = key(), clock()
		while shared() and key() == rk and not encounter.MPRiftSkipped and not (R.spot and R.spot.rk == rk) and not (said() and said().go)
			and clock() - from < R.SPOT_WAIT do
			if clock() - (R.askedAt or 0) > 2 then R.askedAt = clock() send({ k = "need" }) end
			wait(0.05)
		end
		if encounter.MPRiftSkipped or key() ~= rk then return end
		if R.spot and R.spot.rk == rk then spawnSwitch(R.spot.p)
		elseif not (said() and said().go) then return base(encounter, ...) end
		-- begun already while this world was loading
		if said() and said().go then thread(R.start) end
	end
	waitUntil("StartCapturePoint")
end

function R.start()
	local room = CurrentRun.CurrentRoom
	local enc = room and room.Encounter
	if not enc or enc.CapturePointId ~= nil or enc.MPRiftSkipped or enc.Completed then return end
	local sw = R.switch and R.switch.rk == key() and R.switch.id or (R.spot and R.spot.rk == key() and spawnSwitch(R.spot.p))
	if not sw then return end
	R.ordered = true
	thread(StartCapturePointEncounter, MapState.ActiveObstacles and MapState.ActiveObstacles[sw] or { ObjectId = sw })
	R.ordered = nil
end

-- Using the switch (StartCapturePointEncounter, :2543).
function R.use(base, source, ...)
	if R.ordered or not shared() then return base(source, ...) end
	if net.isHost() then
		send({ k = "go" })
		R.went = key()
		return base(source, ...)
	end
	if not (R.spot and R.spot.rk == key()) then return base(source, ...) end
	send({ k = "ask" })
end

function R.receive(from, m)
	if type(m.rk) ~= "string" then return end
	if net.isHost() then
		if not L().inRun() or m.rk ~= key() then return end
		if m.k == "ask" then
			if R.went ~= key() then send({ k = "go" }) R.went = key() R.start() end
		elseif m.k == "need" and R.spot and R.spot.rk == key() then
			send({ k = "spot", p = R.spot.p })
			if R.went == key() then send({ k = "go" }) end
		end
		return
	end
	if from ~= 1 then return end
	if m.k == "spot" and type(m.p) == "number" then R.spot = { rk = m.rk, p = m.p } return end
	local h = R.host
	if not h or h.rk ~= m.rk then h = { rk = m.rk } R.host = h end
	if m.k == "go" then
		h.go = true
		if L().inRun() and m.rk == key() and R.switch and R.switch.rk == m.rk then R.start() end
	elseif m.k == "at" and type(m.x) == "number" and type(m.y) == "number" and type(m.pr) == "number" then
		h.x, h.y, h.pr, h.on, h.over, h.at = m.x, m.y, m.pr, m.on == true, m.over == true, clock()
	end
end

-- The host's ring moves as the game has it; a friend's glides after it.
function R.move(base, encounter, ...)
	if not shared() then return base(encounter, ...) end
	if net.isHost() then
		-- (for a while friends may not have it yet: nothing here depends on them)
		return base(encounter, ...)
	end
	local alone = 0
	while encounter.InProgress and encounter.CapturePointId ~= nil do
		if R.follows() then
			alone = 0
			local h = said()
			local p = GetLocation({ Id = encounter.CapturePointId })
			if p and p.X then
				local dx, dy = h.x - p.X, h.y - p.Y
				local far = math.sqrt(dx * dx + dy * dy)
				if far > 400 then Teleport({ Id = encounter.CapturePointId, OffsetX = h.x, OffsetY = h.y })
				elseif far > 3 then Teleport({ Id = encounter.CapturePointId, OffsetX = p.X + dx * 0.2, OffsetY = p.Y + dy * 0.2 }) end
			end
			wait(0.03)
		else
			alone = alone + 0.1
			-- the host is gone: the ring goes on by itself
			if alone > 4 then return base(encounter, ...) end
			wait(0.1)
		end
	end
end

local function light(encounter, on)
	if on then
		SetAnimation({ Name = "ChronosAnomalyCircle", DestinationId = encounter.CapturePointId })
	else
		StopAnimation({ Name = "ChronosAnomalyCircleSand", DestinationId = encounter.CapturePointId })
		StopAnimation({ Name = "ChronosAnomalyCircleSandIn", DestinationId = encounter.CapturePointId, PreventChain = true })
		SetAnimation({ Name = "ChronosAnomalyCircleInactive", DestinationId = encounter.CapturePointId })
	end
end

-- One count for all (TrackCapturePointChallengeProgressReal, :2578, and the one
-- in Chronos' fight, :2659). loses: it empties while nobody is inside.
function R.count(encounter, start, loses)
	local rk, tick, step = key(), encounter.CapturePointTickDuration or 1, encounter.CapturePointTickAmountMultiplier or 1
	local radius = encounter.CapturePointRadius or 450
	encounter.CapturePointProgress = start
	CheckObjectiveSet("CapturePoint")
	UpdateObjectiveDescription("CapturePointProgress", "Objective_CapturePointProgress", "CaptureProgress", start)
	local on, next_, saidAt, shown = nil, clock() + tick, 0, start
	while encounter.CapturePointId and key() == rk and L().inRun() do
		local follow = R.follows()
		local h = said()
		local p = GetLocation({ Id = encounter.CapturePointId })
		if not p or not p.X then break end
		local now_ = on
		if follow then
			now_ = h.on
			encounter.CapturePointProgress = h.pr
		else
			now_ = R.anyInside(p.X, p.Y, radius)
			if clock() >= next_ then
				next_ = clock() + tick
				encounter.CapturePointProgress = encounter.CapturePointProgress + (now_ and step or loses and -step or 0)
			end
		end
		local n = encounter.CapturePointProgress
		local over = n >= 100 or loses and n <= 0 or follow and h.over
		if now_ ~= on then on = now_ light(encounter, on) end
		if n ~= shown then
			if n < shown then
				UpdateObjective("CapturePointProgress", "CaptureProgress", n, { PulseNegative = CheckCooldown("CapturePointProgressPulse", 1.0) or false,
					PulseSound = "/SFX/Enemy Sounds/Polyphemus/PolyphemusGrab" })
			else
				UpdateObjectiveDescription("CapturePointProgress", "Objective_CapturePointProgress", "CaptureProgress", n)
			end
			shown = n
		end
		if not on then thread(DirectionHintPresentation, { ObjectId = encounter.CapturePointId }, { Cooldown = 5.0, Delay = 0 }) end
		if net.isHost() and (over or clock() - saidAt >= R.SAY) then
			saidAt = clock()
			send({ k = "at", x = math.floor(p.X), y = math.floor(p.Y), pr = n, on = on == true, over = over or nil })
		end
		if over then break end
		wait(0.05)
	end
end

function R.track(base, encounter, ...)
	if not shared() then return base(encounter, ...) end
	if encounter.CapturePointId == nil then return base(encounter, ...) end
	R.count(encounter, encounter.StartingCaptureProgress or 20, true)
	encounter.ForceEnd = true
	encounter.InProgress = false
	SetThreadWait(encounter.SpawnThreadName, 0.01)
	notifyExistingWaiters("RequiredEnemyKilled")
	CapturePointEncounterEndPresentation(encounter)
	Destroy({ Id = encounter.CapturePointId })
end

function R.trackHold(base, encounter, ...)
	if not shared() or encounter.CapturePointId == nil then return base(encounter, ...) end
	R.count(encounter, 0, false)
	ExpireProjectiles({ ExcludeNames = WeaponSets.ExpireProjectileExcludeProjectileNames, BlockSpawns = true })
	RemoveValue(MapState.Flags.ChronosPolymorph, 768121)
	ChronosPolymorphChallengeEndPresentation(encounter)
end

function R.install(hook)
	for name, fn in pairs({ HandleManualCapturePointStart = R.begin, StartCapturePointEncounter = R.use, HandleCapturePointMovement = R.move,
		TrackCapturePointChallengeProgressReal = R.track, TrackChronosPolymorphChallengeProgressReal = R.trackHold }) do
		if type(game[name]) == "function" then hook(name, fn) end
	end
end

R.events = { ring = R.receive }

return R
