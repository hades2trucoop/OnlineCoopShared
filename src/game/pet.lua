-- The other players' animal companions. Each game has only its own companion
-- as a living one; a friend's is a body that follows what theirs does: where
-- it is, its animations, leaps, outfit and strikes. It does no damage here.
local P = {}
MP_Pet = P
local net = MP_Net
local now = (rom.socket or require("socket")).gettime

-- Unit data (Enemies.sjson). The engine plays the walking ones by itself.
P.KINDS = {
	FrogFamiliar = { model = "Frog_Mesh", idle = "Familiar_Frog_Idle" },
	CatFamiliar = { model = "CatFamiliar_Mesh", idle = "Familiar_Cat_Idle", start = "Familiar_Cat_Move_Start", move = "Familiar_Cat_Move", stop = "Familiar_Cat_Move_Stop" },
	RavenFamiliar = { model = "RavenFamiliar_Mesh", idle = "Familiar_Raven_Perched_Idle", start = "Familiar_Raven_Move_Start", move = "Familiar_Raven_Move", stop = "Familiar_Raven_Move_Stop" },
	HoundFamiliar = { model = "HoundFamiliar_Mesh", idle = "Familiar_Hound_Sit_Idle", start = "Familiar_Hound_Move_Start", move = "Familiar_Hound_Move", stop = "Familiar_Hound_Move_Stop" },
	PolecatFamiliar = { model = "PolecatFamiliar_Mesh", idle = "Familiar_Polecat_Idle", start = "Familiar_Polecat_Move_Start", move = "Familiar_Polecat_Move", stop = "Familiar_Polecat_Move_Stop" },
}
P.bodies = {} -- by player
P.loaded = {}

local function word(v) return type(v) == "string" and #v < 80 and v:match("^[%w_]+$") and v or nil end
local function finite(v) return type(v) == "number" and v == v and math.abs(v) < 100000 end

-- ------------------------------------------------------------ this player's

function P.mine()
	local u = net.isActive() and net.count() > 1 and MapState and MapState.FamiliarUnit
	if type(u) == "table" and u.ObjectId and P.KINDS[u.Name] then return u end
end

local function model(u)
	local costume = GameState and GameState.FamiliarCostumes and GameState.FamiliarCostumes[u.Name]
	local data = costume and WorldUpgradeData and WorldUpgradeData[costume]
	return type(data) == "table" and word(data.GrannyModel) or nil
end

-- Goes along with this player's own place.
function P.state(m)
	local u = P.mine()
	local p = u and GetLocation({ Id = u.ObjectId })
	if not p or not p.X or (p.X == 0 and p.Y == 0) then return end
	m.pk, m.px, m.py, m.pm = u.Name, math.floor(p.X * 10) / 10, math.floor(p.Y * 10) / 10, model(u)
	local ok, a = pcall(GetAngle, { Id = u.ObjectId })
	m.pa = ok and a or 0
	local up, z = pcall(GetZLocation, { Id = u.ObjectId })
	m.pz = up and type(z) == "number" and z > 1 and math.floor(z) or nil
end

function P.receiveState(r, m)
	r.pk = P.KINDS[m.pk] and finite(m.px) and finite(m.py) and m.pk or nil
	r.px, r.py, r.pa, r.pm = m.px, m.py, finite(m.pa) and m.pa or 0, word(m.pm)
	r.pz = finite(m.pz) and m.pz or 0
end

local function tell(m)
	m.e, m.m = "pet", MP_Sync.mapName
	net.sendEvent(m)
end

function P.animated(args)
	local u = P.mine()
	if not u or type(args) ~= "table" or args.DestinationId ~= u.ObjectId or not word(args.Name) then return end
	tell({ g = args.Name, s = type(args.PlaySpeed) == "number" and args.PlaySpeed or nil })
end

function P.struck(args)
	local u = P.mine()
	if not u or type(args) ~= "table" or args.Id ~= u.ObjectId or not word(args.Name) then return end
	tell({ n = args.Name, a = type(args.Angle) == "number" and args.Angle or nil })
end

function P.effect(args, stop)
	local u = P.mine()
	if not u or type(args) ~= "table" or args.DestinationId ~= u.ObjectId or not word(args.Name) then return end
	tell({ fx = args.Name, off = stop or nil, sc = type(args.Scale) == "number" and args.Scale or nil,
		z = type(args.OffsetZ) == "number" and args.OffsetZ or nil })
end

-- ------------------------------------------------------------- the others'

local function drop(slot, destroyed)
	local b = P.bodies[slot]
	P.bodies[slot] = nil
	if b and not destroyed then pcall(Destroy, { Id = b.id }) end
end

function P.newMap() P.bodies, P.loaded = {}, {} end

local function play(b, name, speed)
	b.anim = name
	MP_Avatar.replay(SetAnimation, { Name = name, DestinationId = b.id, PlaySpeed = speed })
end

local function make(slot, r)
	local k = P.KINDS[r.pk]
	if not P.loaded[r.pk] and LoadPackages then
		P.loaded[r.pk] = true
		pcall(LoadPackages, { Name = r.pk, IgnoreAssert = true })
	end
	local id = SpawnObstacle({ Name = "BlankObstacle3D", Group = "Standing", LocationX = r.px, LocationY = r.py })
	if not id then return end
	local b = { id = id, kind = r.pk, model = r.pm, x = r.px, y = r.py, z = 0, map = MP_Sync.mapName, still = now() }
	P.bodies[slot] = b
	IgnoreGravity({ Id = id })
	SetThingProperty({ Property = "GrannyModel", Value = r.pm or k.model, DestinationId = id })
	play(b, k.idle)
	return b
end

function P.tick(dt)
	for slot, b in pairs(P.bodies) do
		local r = MP_Sync.remote[slot]
		if b.map ~= MP_Sync.mapName then drop(slot, true)
		elseif not MP_Sync.ghosts[slot] or not r or r.pk ~= b.kind or r.pm ~= b.model then drop(slot) end
	end
	for slot in pairs(MP_Sync.ghosts) do
		local r = MP_Sync.remote[slot]
		if r and r.pk and r.m == MP_Sync.mapName then
			local b = P.bodies[slot] or make(slot, r)
			if b then
				local k = P.KINDS[b.kind]
				local t = now()
				local dx, dy = r.px - b.x, r.py - b.y
				local d2 = dx * dx + dy * dy
				if d2 > 1 then
					local f = (d2 > 500 * 500) and 1 or math.min(1, (dt or 0.02) * 12)
					b.x, b.y = b.x + dx * f, b.y + dy * f
					Teleport({ Id = b.id, OffsetX = b.x, OffsetY = b.y })
				end
				-- Its height is set, never leapt: the engine reports a landing to the
				-- game's scripts, which look for a living unit there and stop the game.
				if r.pz ~= b.z then
					local z = math.abs(r.pz - b.z) < 4 and r.pz or b.z + (r.pz - b.z) * math.min(1, (dt or 0.02) * 16)
					AdjustZLocation({ Id = b.id, Distance = z - b.z })
					b.z = z
				end
				if r.pa ~= b.a then
					b.a = r.pa
					SetAngle({ Id = b.id, Angle = b.a })
				end
				-- walking: seen from where it goes, unless an animation was just told
				if k.move and t > (b.told or 0) then
					if d2 > 36 and d2 <= 500 * 500 then
						b.still = t
						if not b.walking then b.walking = true play(b, k.move) end
					elseif b.walking and t - b.still > 0.15 then
						b.walking = nil
						play(b, k.stop)
					end
				end
			end
		end
	end
end

function P.receive(from, m)
	local b = P.bodies[from]
	if not b or m.m ~= MP_Sync.mapName or b.map ~= m.m then return end
	if word(m.g) then
		local k = P.KINDS[b.kind]
		b.walking, b.still = m.g == k.move or m.g == k.start or nil, now()
		b.told = now() + 0.35
		play(b, m.g, m.s)
	elseif word(m.n) and MP_Avatar.mended ~= false and ProjectileData and ProjectileData[m.n] then
		MP_Avatar.replay(CreateProjectileFromUnit, { Name = m.n, Id = b.id, Angle = m.a, DamageMultiplier = 0,
			DataProperties = { Damage = 0, ImpactVelocity = 0 } })
	elseif word(m.fx) then
		MP_Avatar.replay(m.off and StopAnimation or CreateAnimation, { Name = m.fx, DestinationId = b.id,
			Scale = m.sc, OffsetZ = m.z })
	end
end

function P.install(hook)
	local function also(name, fn)
		if type(game[name]) ~= "function" then return end
		hook(name, function(base, args, ...)
			if not MP_Avatar.replaying then MP_Sync.guard("companion", fn, args) end
			return base(args, ...)
		end)
	end
	also("SetAnimation", P.animated)
	also("CreateProjectileFromUnit", P.struck)
	also("CreateAnimation", P.effect)
	also("StopAnimation", function(args) P.effect(args, true) end)
end
return P
