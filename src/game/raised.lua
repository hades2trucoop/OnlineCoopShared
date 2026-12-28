-- Foes a player raised to fight for them: the Night Bloom hex, and the staff
-- that raises the slain. They live only in their owner's game, which also
-- shares what they strike. The others see a body that does the same: where it
-- is, how it looks, its animations, its shots. It does no damage.
local R = {}
MP_Raised = R
local net = MP_Net
local now = (rom.socket or require("socket")).gettime
R.MOST = 4       -- shown at once for each player
R.mine = {}      -- this player's, by unit id
R.bodies = {}    -- the others', by "player|number"
R.looks = {}     -- what the others told of theirs
R.count = 0

local function word(v) return type(v) == "string" and #v < 80 and v:match("^[%w_]+$") and v or nil end
local function finite(v) return type(v) == "number" and v == v and math.abs(v) < 100000 end
local function shared() return net.isActive() and net.count() > 1 end

-- ------------------------------------------------------------ this player's

local function data(fn, id, property)
	if type(fn) ~= "function" then return nil end
	local ok, v = pcall(fn, { Id = id, Property = property })
	return ok and v or nil
end

local function tell(m)
	m.e, m.m = "raised", MP_Sync.mapName
	net.sendEvent(m)
end

local function introduce(o)
	o.told = now()
	tell({ i = o.n, k = o.look.k, gm = o.look.gm, idle = o.look.idle, mv = o.look.mv, st = o.look.st, sp = o.look.sp, sc = o.look.sc })
end

function R.raised(unit, args)
	local id = type(unit) == "table" and unit.ObjectId
	if not id or not shared() then return end
	local model = word(data(GetThingDataValue, id, "GrannyModel"))
	if not model then return end
	R.count = R.count + 1
	local scale = EnemyData and EnemyData[unit.Name] and EnemyData[unit.Name].AlliedScaleMultiplier or type(args) == "table" and args.ScaleMultiplier or 1
	local own = data(GetThingDataValue, id, "Scale")
	local o = { u = unit, n = R.count, look = { k = word(unit.Name), gm = model,
		idle = word(data(GetThingDataValue, id, "Graphic")), mv = word(data(GetUnitDataValue, id, "MoveGraphic")),
		st = word(data(GetUnitDataValue, id, "StartGraphic")), sp = word(data(GetUnitDataValue, id, "StopGraphic")),
		sc = (finite(own) and own or 1) * (finite(scale) and scale or 1) } }
	R.mine[id] = o
	introduce(o)
end

-- Goes along with this player's own place: number, x, y, angle, height of each.
function R.state(m)
	local list = {}
	for id, o in pairs(R.mine) do
		if o.u.IsDead or not ActiveEnemies or ActiveEnemies[id] ~= o.u and now() - o.told > 1 then R.mine[id] = nil
		else
			if now() - o.told > 3 then introduce(o) end -- for whoever came later
			local p = GetLocation({ Id = id })
			if p and p.X and #list < R.MOST then
				local ok, a = pcall(GetAngle, { Id = id })
				local up, z = pcall(GetZLocation, { Id = id })
				list[#list + 1] = ("%d,%d,%d,%d,%d"):format(o.n, p.X, p.Y, ok and a or 0, up and finite(z) and z > 1 and z or 0)
			end
		end
	end
	m.rz = #list > 0 and table.concat(list, "|") or nil
end

local function own(id) return shared() and id and R.mine[id] or nil end

function R.animated(args)
	local o = type(args) == "table" and own(args.DestinationId)
	if not o or not word(args.Name) then return end
	tell({ i = o.n, g = args.Name, s = finite(args.PlaySpeed) and args.PlaySpeed or nil })
end

function R.struck(args)
	local o = type(args) == "table" and own(args.Id)
	if not o or not word(args.Name) then return end
	local angle = args.Angle
	if not finite(angle) and args.DestinationId then
		local ok, a = pcall(GetAngleBetween, { Id = args.Id, DestinationId = args.DestinationId })
		angle = ok and a or nil
	end
	-- a shot that lands on a spot of the floor goes there on every screen
	local p = args.DestinationId and GetLocation({ Id = args.DestinationId })
	tell({ i = o.n, n = args.Name, a = finite(angle) and angle or nil, tx = p and finite(p.X) and p.X or nil, ty = p and finite(p.Y) and p.Y or nil,
		ff = args.FireFromTarget and true or nil, sm = finite(args.SpeedMultiplier) and args.SpeedMultiplier or nil })
end

function R.effect(args, stop)
	local o = type(args) == "table" and own(args.DestinationId)
	if not o or not word(args.Name) then return end
	tell({ i = o.n, fx = args.Name, off = stop or nil, sc = finite(args.Scale) and args.Scale or nil, z = finite(args.OffsetZ) and args.OffsetZ or nil })
end

-- ------------------------------------------------------------- the others'

function R.receiveState(r, m)
	r.raised = {}
	if type(m.rz) ~= "string" or #m.rz > 200 then return end
	for n, x, y, a, z in m.rz:gmatch("(%d+),(%-?%d+),(%-?%d+),(%-?%d+),(%d+)") do
		r.raised[tonumber(n)] = { x = tonumber(x), y = tonumber(y), a = tonumber(a), z = tonumber(z) }
	end
end

local function play(b, name, speed)
	b.anim = name
	MP_Avatar.replay(SetAnimation, { Name = name, DestinationId = b.id, PlaySpeed = speed })
end

local function drop(key, destroyed)
	local b = R.bodies[key]
	R.bodies[key] = nil
	if not b or destroyed then return end
	-- its end was played by an animation; what is left fades
	pcall(SetAlpha, { Id = b.id, Fraction = 0, Duration = 0.4 })
	thread(function() wait(0.45) Destroy({ Id = b.id }) end)
end

function R.newMap() R.mine, R.bodies, R.looks = {}, {}, {} end

local function make(key, look, at)
	local id = SpawnObstacle({ Name = "BlankObstacle3D", Group = "Standing", LocationX = at.x, LocationY = at.y })
	if not id then return end
	local b = { id = id, look = look, x = at.x, y = at.y, z = 0, map = MP_Sync.mapName, still = now(), seen = now() }
	R.bodies[key] = b
	IgnoreGravity({ Id = id })
	SetThingProperty({ Property = "GrannyModel", Value = look.gm, DestinationId = id })
	if look.sc ~= 1 then SetScale({ Id = id, Fraction = look.sc, Duration = 0 }) end
	if look.idle then play(b, look.idle) end
	-- the green rim that tells a helper from a foe
	local rim = SpellDisplayData and SpellDisplayData.SummonOutline
	if type(rim) == "table" and AddOutline then
		local o = {}
		for k, v in pairs(rim) do o[k] = v end
		o.Id = id
		pcall(AddOutline, o)
	end
	return b
end

function R.tick(dt)
	local t = now()
	for slot in pairs(MP_Sync.ghosts) do
		local r = MP_Sync.remote[slot]
		if r and r.raised and r.m == MP_Sync.mapName then
			for n, at in pairs(r.raised) do
				local key = slot .. "|" .. n
				local b = R.bodies[key] or R.looks[key] and make(key, R.looks[key], at)
				if b then
					b.seen = t
					local dx, dy = at.x - b.x, at.y - b.y
					local d2 = dx * dx + dy * dy
					if d2 > 1 then
						local f = d2 > 500 * 500 and 1 or math.min(1, (dt or 0.02) * 12)
						b.x, b.y = b.x + dx * f, b.y + dy * f
						Teleport({ Id = b.id, OffsetX = b.x, OffsetY = b.y })
					end
					-- set, never leapt: a landing would look for a living unit (see pet.lua)
					if at.z ~= b.z then
						local z = math.abs(at.z - b.z) < 4 and at.z or b.z + (at.z - b.z) * math.min(1, (dt or 0.02) * 16)
						AdjustZLocation({ Id = b.id, Distance = z - b.z })
						b.z = z
					end
					if at.a ~= b.a then b.a = at.a SetAngle({ Id = b.id, Angle = b.a }) end
					local k = b.look
					if k.mv and t > (b.told or 0) then
						if d2 > 36 and d2 <= 500 * 500 then
							b.still = t
							if not b.walking then b.walking = true play(b, k.mv) end
						elseif b.walking and t - b.still > 0.15 then
							b.walking = nil
							if k.sp or k.idle then play(b, k.sp or k.idle) end
						end
					end
				end
			end
		end
	end
	for key, b in pairs(R.bodies) do
		if b.map ~= MP_Sync.mapName then drop(key, true)
		elseif t - b.seen > 0.4 then drop(key) R.looks[key] = nil end
	end
end

function R.receive(from, m)
	if m.m ~= MP_Sync.mapName or type(m.i) ~= "number" then return end
	local key = from .. "|" .. math.floor(m.i)
	if word(m.gm) then
		if not R.looks[key] then
			R.looks[key] = { gm = m.gm, idle = word(m.idle), mv = word(m.mv), st = word(m.st), sp = word(m.sp),
				sc = finite(m.sc) and m.sc > 0.1 and m.sc < 5 and m.sc or 1 }
		end
		return
	end
	local b = R.bodies[key]
	if not b or b.map ~= m.m then return end
	if word(m.g) then
		b.walking, b.still = m.g == b.look.mv or m.g == b.look.st or nil, now()
		b.told = now() + 0.5
		play(b, m.g, finite(m.s) and m.s or nil)
	elseif word(m.n) and MP_Avatar.mended ~= false and ProjectileData and ProjectileData[m.n] then
		local spot
		if finite(m.tx) and finite(m.ty) then spot = SpawnObstacle({ Name = "InvisibleTarget", Group = "Scripting", LocationX = m.tx, LocationY = m.ty }) end
		MP_Avatar.replay(CreateProjectileFromUnit, { Name = m.n, Id = b.id, Angle = finite(m.a) and m.a or nil, DestinationId = spot,
			FireFromTarget = m.ff == true and spot and true or nil, SpeedMultiplier = finite(m.sm) and m.sm or nil,
			DamageMultiplier = 0, DataProperties = { Damage = 0, ImpactVelocity = 0 } })
		if spot then thread(function() wait(3) Destroy({ Id = spot }) end) end
	elseif word(m.fx) then
		MP_Avatar.replay(m.off and StopAnimation or CreateAnimation, { Name = m.fx, DestinationId = b.id,
			Scale = finite(m.sc) and m.sc or nil, OffsetZ = finite(m.z) and m.z or nil })
	end
end

function R.install(hook)
	local function also(name, fn)
		if type(game[name]) ~= "function" then return end
		hook(name, function(base, args, ...)
			if not MP_Avatar.replaying then MP_Sync.guard("raised", fn, args) end
			return base(args, ...)
		end)
	end
	also("SetAnimation", R.animated)
	also("CreateProjectileFromUnit", R.struck)
	also("CreateAnimation", R.effect)
	also("StopAnimation", function(args) R.effect(args, true) end)
	if type(game.CreateAlliedEnemy) == "function" then
		hook("CreateAlliedEnemy", function(base, name, args, ...)
			local unit = base(name, args, ...)
			MP_Sync.guard("raised", R.raised, unit, args)
			return unit
		end)
	end
end
return R
