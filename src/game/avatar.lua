-- How the other players look in this world: their real attack, cast, dash and
-- hit animations, with the weapon they hold, and their shots.
--
-- The game's own animations of Melinoe carry the weapon with them
-- (Hero_Melinoe_*_Animation.sjson, Attachments), so playing the animation by
-- its weapon's own name on a friend's body shows the weapon too. The general
-- names (MelinoeIdle, MelinoeRun...) are swapped for this world's weapon by
-- SwapAnimation, so they are always resolved for the friend's weapon first.
local A = {}
MP_Avatar = A
local net = MP_Net
local now = (rom.socket or require("socket")).gettime

local LOCOMOTION = { idle = "MelinoeIdle", run = "MelinoeRun", dash = "MelinoeDash", sprint = "MelinoeSprint", stop = "MelinoeStop" }
A.HOLD = 0.22      -- an action keeps the body at least this long before running shows again
A.ACT = 1.6        -- and an action that never moves again counts as over after this long
A.act = nil        -- this player's own last action: { t }
A.loaded = {}      -- weapon packages asked for on this map

local function named(v)
	return type(v) == "string" and v ~= "" and v ~= "null" and v ~= "nil"
end

local function hero()
	return CurrentRun and CurrentRun.Hero
end

-- What this world's own swaps make of a name now (weapon, aspect, boon, hex).
A.swaps = {}
function A.swapped(name)
	for _ = 1, 4 do
		local to = A.swaps[name]
		if not named(to) or to == name then break end
		name = to
	end
	return name
end

-- The animation this name stands for with weapon wp in hand.
function A.resolve(name, wp)
	local data = type(wp) == "string" and WeaponData and WeaponData[wp]
	local swaps = type(data) == "table" and data.SwapAnimations
	return type(swaps) == "table" and swaps[name] or name
end

function A.weapon()
	-- the Dark Side hex puts the weapon away (SpellTransform, SpellLogic.lua:1428)
	if type(MapState) == "table" and MapState.TransformArgs then return "none" end
	-- where nobody can fight the game puts it away, too (SetupHeroObject, RoomLogic.lua:1666)
	local room = CurrentHubRoom or CurrentRun and CurrentRun.CurrentRoom
	local data = type(room) == "table" and (RoomData and RoomData[room.Name] or room)
	if type(data) == "table" and data.BlockCombat then return "none" end
	local hero = CurrentRun and CurrentRun.Hero
	local list = WeaponSets and WeaponSets.HeroPrimaryWeapons
	if hero and type(hero.Weapons) == "table" and type(list) == "table" then
		for _, name in ipairs(list) do
			if hero.Weapons[name] then return name end
		end
	end
	return nil
end

function A.locomotion(an, wp)
	return A.resolve(LOCOMOTION[an] or LOCOMOTION.idle, wp)
end

-- The friend's weapon has its own art, which this game hasn't loaded unless
-- this player holds the same one.
function A.load(wp)
	if type(wp) ~= "string" or A.loaded[wp] or not (WeaponData and WeaponData[wp]) or not LoadPackages then return end
	A.loaded[wp] = true
	pcall(LoadPackages, { Name = wp, IgnoreAssert = true })
end

function A.newMap()
	A.spots, A.lying, A.drops = {}, {}, {}
	A.scale = nil -- set again as she is placed on the new map
	A.lit, A.shown = {}, {}
	A.worn = {} -- the game puts them on again in every room
	A.loaded, A.act = {}, nil
	for name in pairs(A.GLOWS) do A.glowOn[name] = "?" end -- set anew on each map
	A.shots, A.alive, A.recent, A.trash = {}, {}, {}, {}
	A.mapAt, A.lookSent = now(), nil
end

-- ------------------------------------------------------------ this player

local function online()
	local h = hero()
	if not h or not h.ObjectId or not net.isActive() or net.count() < 2 then return nil end
	return h
end

-- Effects can come in bursts; past this many a second the rest is left out.
A.MAX_RATE = 90
local rateAt, rate = 0, 0
local function room4() -- is there room for one more
	local t = now()
	if t - rateAt > 1 then rateAt, rate = t, 0 end
	rate = rate + 1
	return rate <= A.MAX_RATE
end

local function sendAnim(anim, extra)
	local h = online()
	if not h then return end
	local p = GetLocation({ Id = h.ObjectId })
	if not p or not p.X then return end
	local m = extra or {}
	m.e, m.g, m.a, m.x, m.y = "anim", A.resolve(A.swapped(anim), A.weapon()), GetAngle({ Id = h.ObjectId }), p.X, p.Y
	m.m = MP_Sync.mapName
	A.act = { t = now() }
	net.sendEvent(m)
end

local function graphic(weapon, property)
	local h = hero()
	local ok, v = pcall(GetWeaponDataValue, { Id = h.ObjectId, WeaponName = weapon, Property = property })
	return ok and named(v) and v or nil
end

-- The weapon fires (OnWeaponFired, CombatLogic.lua:3142). Its shots go out on
-- their own (A.made).
function A.fired(args)
	local h = hero()
	if type(args) ~= "table" or not h or args.OwnerTable ~= h or type(args.name) ~= "string" then return end
	if args.name == "WeaponSprint" then return end -- drawn as running fast
	A.release(args.name)
	A.firedAt[args.name], A.windingUp[args.name] = now(), nil
	A.lastFired = { name = args.name, t = now() }
	local anim = graphic(args.name, "FireGraphic")
	-- as this player's boons and aspect have made it
	local fx = graphic(args.name, "FireFx")
	-- a leap leaves its streak instead (the dash has none: its name isn't an effect)
	local fx2 = graphic(args.name, "FireFx2") or graphic(args.name, "UnblockedBlinkFx")
	if fx2 == "DashCrack" then fx2 = nil end
	local sh = A.SHIELDS[args.name] -- a bubble the engine keeps around her meanwhile
	if not anim and not fx and not fx2 and not sh then return end
	sendAnim(anim or "MelinoeIdle", { w = args.name, np = not anim or nil, fx = fx and A.swapped(fx), fx2 = fx2 and A.swapped(fx2), sh = sh })
end

A.firedAt = {} -- when each weapon last fired
A.windingUp = {} -- the weapons being drawn back that haven't fired yet
A.SHIELDS = { WeaponSkullImpulse = "Invincibubble_PersephoneSkull" }

-- How she stops: the engine plays these itself (PlayerWeapons.sjson), as the
-- button is let go or, for the ride on the skull, as it ends.
function A.ended(name, property)
	if A.firedAt[name] == nil or now() - A.firedAt[name] > (A.SHIELDS[name] and 12 or 1) then return end
	A.firedAt[name] = nil
	local anim = graphic(name, property)
	if anim then sendAnim(anim, { w = name, se = A.SHIELDS[name] }) end
end

function A.released(args)
	local h = hero()
	if type(args) ~= "table" or not h or args.OwnerTable ~= h then return end
	if args.name == "WeaponTorch" then A.ended(args.name, "TriggerReleaseGraphic")
	elseif args.name == "WeaponAxeSpin" then A.ended(args.name, "FireEndGraphic") end
end

-- The line on the ground while an attack is held (AimLineAnimation in
-- PlayerWeapons.sjson, changed by some aspects). The engine draws it for this
-- player only.
function A.aiming(weapon)
	local h, held = hero(), A.held
	local function get(k)
		local ok, v = pcall(GetWeaponDataValue, { Id = h.ObjectId, WeaponName = weapon, Property = k })
		return ok and v or nil
	end
	local function number(k, least)
		local v = tonumber(get(k))
		return v and v == v and math.abs(v) < 5000 and (not least or v > least) and v or nil
	end
	local show = get("ShowFreeAimLine")
	if show ~= true and show ~= 1 and show ~= "true" then return end
	local hold = number("ChargeTime") or 0
	if hold < 0.1 and now() - held.at < 0.1 then return end -- may be gone before anyone could see it
	local line = get("AimLineAnimation")
	if not named(line) then return end -- the coat brings its own
	local range, grow = number("AimLineDistanceOverride", 0), nil
	if not range then
		range = number("WeaponRange", 1)
		if range then
			-- a leap reaches farther the longer it is held
			grow = number("ChargeRangeMultiplier", 1)
		else
			local ok, v = pcall(GetProjectileDataValue, { Id = h.ObjectId, WeaponName = weapon, Property = "Range" })
			v = ok and tonumber(v)
			range = v and v > 0 and v <= 3000 and v or number("AutoLockRange", 0) or 700
		end
	end
	local least = get("MinChargeForAimLine")
	if type(least) == "table" then least = least.X or least.Min or least.BaseMin or least[1] end
	least = tonumber(least) or 0
	-- one line for each shot, spread as the shots will be (these come in radians)
	local count = math.max(1, math.min(8, math.floor(number("AimLineCountOverride", 0) or number("NumProjectiles", 0) or 1)))
	local spread = math.deg(number("AimLineAngleOffsetOverride", 0) or number("ProjectileAngleOffset") or 0)
	local m = { e = "aim", n = A.swapped(line), w = weapon, len = math.floor(math.min(2000, range)), grow = grow, hold = grow and hold,
		wd = number("AimLineWidthOverride", 0) or (MP_ShotWidth or {})[get("Projectile") or ""],
		c = count, o = math.floor(spread + 0.5), wait = math.max(0, math.min(1, least)) * hold, m = MP_Sync.mapName }
	local key = table.concat({ m.n, m.len, m.wd or 0, m.c, m.o }, " ")
	if key == held.key then return end
	if held.key then m.wait = nil end
	if m.grow then m.held = now() - held.at end
	held.key, held.sent = key, true
	net.sendEvent(m)
end

-- The circle on the ground where a cast or hex will land while it is held
-- (TargetReticleAnimation in PlayerWeapons.sjson). It follows the mouse, a leap
-- no farther than it reaches; without a mouse the engine keeps the spot
-- to itself, so it is drawn where it starts: some way ahead of her.
local function aimSpot(h)
	local p = GetLocation({ Id = hero().ObjectId })
	if not p or not p.X then return end
	if GetConfigOptionValue and GetConfigOptionValue({ Name = "UseMouse" }) and GetCursorWorldLocation then
		local c = GetCursorWorldLocation({})
		if type(c) == "table" and c.X and c.Y then
			local dx, dy = c.X - p.X, c.Y - p.Y
			local d = math.sqrt(dx * dx + dy * dy)
			if h.reach and d > h.reach then dx, dy = dx * h.reach / d, dy * h.reach / d end
			return p.X + dx, p.Y + dy
		end
	end
	local a = math.rad(GetAngle({ Id = hero().ObjectId }) or 0)
	return p.X + math.cos(a) * h.ahead, p.Y - math.sin(a) * h.ahead
end

function A.marking()
	local h = A.held
	local x, y = aimSpot(h)
	if not x then return end
	if h.markX and math.abs(x - h.markX) + math.abs(y - h.markY) < 4 then return end
	h.markX, h.markY = x, y
	net.sendEvent({ e = "mark", n = h.mark, x = math.floor(x), y = math.floor(y), m = MP_Sync.mapName })
end

-- An attack that is held longer changes on the way, and can get its line then.
function A.tickHeld(t)
	local h = A.held
	if not h then return end
	if t - h.at > 9 then A.dropHold(h) return end
	if t - h.seen < 0.05 then return end
	h.seen = t
	-- let go without firing and without a word from the engine (a hit, a hex that isn't ready)
	local ok, f = pcall(GetWeaponChargeFraction, { Name = h.w })
	f = ok and tonumber(f)
	if f and f > 0 then h.charged, h.idle = true, nil
	elseif f and (h.charged or t - h.at > 0.6) then
		h.idle = h.idle or t
		if t - h.idle > 0.2 then A.dropHold(h) return end
	end
	A.aiming(h.w)
	if h.mark then A.marking() end
end

-- The wind-up is over although nothing was fired: friends stop drawing it.
function A.dropHold(h)
	A.release(h.w)
	if h.fx then sendAnim("MelinoeIdle", { w = h.w, np = true, cs = true }) end
end

function A.release(weapon)
	local h = A.held
	if not h or h.w ~= weapon then return end
	A.held = nil
	if h.sent then net.sendEvent({ e = "aim", off = true, m = MP_Sync.mapName }) end
	if h.markX then
		net.sendEvent({ e = "mark", off = true, m = MP_Sync.mapName })
		A.aimed = { x = h.markX, y = h.markY, t = now() }
	end
end

-- Shots that go off where they were aimed (DetonateAtTarget, PlayerProjectiles.sjson):
-- Hestia's and Dionysus' thrown casts and the like. A friend's copy has to be
-- told the spot, or it goes off at their feet.
local toTarget = {}
local function goesOffAtTarget(name)
	if toTarget[name] == nil then
		local ok, v = pcall(GetBaseDataValue, { Type = "Projectile", Name = name, Property = "DetonateAtTarget" })
		toTarget[name] = ok and v == true
	end
	return toTarget[name]
end

-- Wind-up effects the engine ends at once unless that very weapon is being
-- charged (DieWithoutWeaponCharge, Melinoe_*_VFX.sjson). Some weapons name one
-- that isn't theirs, so their player never sees it: the meteor hex has the
-- daggers' glow.
A.CHARGE_OF = { StaffBoltCharge = "WeaponStaffBall", StaffBoltChargeLight = "WeaponStaffBall", DaggerCharge = "WeaponDagger5",
	DaggerChargeLight = "WeaponDagger5", LobCharge = "WeaponLobSpecial", LobChargeFx = "WeaponLobSpecial",
	LobChargeFxGroundGlow = "WeaponLobSpecial", ShieldCharge = "WeaponDagger5", ShieldChargedLoop = "WeaponDagger5",
	CastFireBallCharge = "WeaponCastProjectile", CastFireBallChargeLoop = "WeaponCastProjectile" }
-- They go on into loops of their own under other names, and light more beside
-- them. The engine takes all of those off its own player; for a friend's body
-- every one has to be named, or it stays: a white ball at the hand with the staff.
local LOOPS = { StaffBoltCharge = { "StaffBoltChargeLight", "StaffBoltChargeAdd", "StaffBoltChargeAddLoop", "StaffBoltChargeLoop" },
	DaggerCharge = { "DaggerChargeLight", "DaggerChargeAdd", "DaggerChargeAddLoop", "DaggerChargeLoop" },
	CastFireBallCharge = { "CastFireBallChargeLoop" }, ShieldCharge = { "ShieldChargedLoop" } }
function A.windupOf(name) -- the weapon it lasts with, and all it consists of
	local base, god = name, ""
	if not A.CHARGE_OF[base] then base, god = name:match("^(.-)(_%a+)$") end
	if not base or not A.CHARGE_OF[base] then return nil end
	local all = { name }
	for _, n in ipairs(LOOPS[base] or {}) do all[#all + 1] = n .. god end
	return A.CHARGE_OF[base], all
end
function A.endWindup(g, name)
	local _, all = A.windupOf(name)
	StopAnimation({ Name = not all and name or nil, Names = all, DestinationId = g.id, PreventChain = true })
end
-- The game's scripts light them too (a charged special). Nobody says when the
-- engine puts that out, so it is watched here.
A.lasting = {}
function A.tickWindups(t)
	for name, x in pairs(A.lasting) do
		local ok, f = pcall(GetWeaponChargeFraction, { Name = x.w })
		f = ok and tonumber(f) or 0
		if f > 0 and t - x.at < 9 then x.off = nil
		else
			x.off = x.off or t
			if t - x.off > 0.1 then
				A.lasting[name] = nil
				if x.m == MP_Sync.mapName then net.sendEvent({ e = "fx", n = name, m = x.m, s = true, pc = true }) end
			end
		end
	end
end
local function windup(weapon, property)
	local fx = graphic(weapon, property)
	fx = fx and A.swapped(fx)
	if fx and A.CHARGE_OF[fx] and A.CHARGE_OF[fx] ~= weapon then return nil end
	return fx
end

-- The wind-up before it (OnWeaponCharging, :3032).
function A.charging(args)
	local h = hero()
	if type(args) ~= "table" or not h or args.OwnerTable ~= h or type(args.name) ~= "string" or args.name == "WeaponSprint" then return end
	A.windingUp[args.name] = true
	if online() then
		if A.held then A.release(A.held.w) end
		A.held = { w = args.name, at = now(), seen = now() }
		MP_Sync.guard("aiming", A.aiming, args.name)
		local mark = graphic(args.name, "TargetReticleAnimation")
		if mark then
			local function number(k)
				local ok, v = pcall(GetWeaponDataValue, { Id = h.ObjectId, WeaponName = args.name, Property = k })
				v = ok and tonumber(v)
				return v and v > 1 and v < 5000 and v or nil
			end
			-- A thrown cast goes to the mouse wherever that is; its WeaponRange is only
			-- for playing without one. How far it flies then is up to the shot itself.
			local thrown = args.name:match("Cast") ~= nil
			A.held.mark, A.held.reach, A.held.ahead = A.swapped(mark), not thrown and number("WeaponRange") or nil, number("ManualAimingInitialOffset") or 300
			MP_Sync.guard("marking", A.marking)
		end
	end
	local anim = graphic(args.name, "ChargeStartAnimation")
	local fx = windup(args.name, "ChargeStartFx")
	local fx2 = windup(args.name, "ChargeFx")
	if anim or fx or fx2 then
		if A.held then A.held.fx = (fx or fx2) and true or nil end
		sendAnim(anim or "MelinoeIdle", { w = args.name, np = not anim or nil, cf = fx, cf2 = fx2 })
	end
end

function A.cancelled(args)
	local h = hero()
	if type(args) ~= "table" or not h or args.OwnerTable ~= h or type(args.name) ~= "string" then return end
	A.release(args.name)
	-- The engine reports this after a shot as well, but she only stops short
	-- (ChargeCancelGraphic) when there was none.
	if not A.windingUp[args.name] then return end
	A.windingUp[args.name] = nil
	local anim = graphic(args.name, "ChargeCancelGraphic")
	if anim or windup(args.name, "ChargeStartFx") or windup(args.name, "ChargeFx") then
		sendAnim(anim or "MelinoeIdle", { w = args.name, np = not anim or nil, cs = true })
	end
end

-- Animations the game's scripts give her: getting hit, spells, picking up.
function A.scripted(args)
	local h = hero()
	if type(args) ~= "table" or not h or not h.ObjectId or args.DestinationId ~= h.ObjectId or not named(args.Name) then return end
	if args.Name == "MelinoeIdle" or args.Name == "MelinoeRun" then return end
	sendAnim(args.Name)
end

-- ------------------------------------------------------- effects by script

local NUMBERS = { "OffsetX", "OffsetY", "OffsetZ", "Scale", "ScaleX", "ScaleY", "ScaleRadius", "Angle", "Duration",
	"PlaySpeed", "Speed", "MinFraction", "MaxFraction", "Fraction", "Distance" }
local FLAGS = { "ExpireAfterCycle" }
local WORDS = { "Group", "GroupName", "SortMode", "AttachedAnim" }

local function pack(m, args)
	for _, k in ipairs(NUMBERS) do
		if type(args[k]) == "number" then m["_" .. k] = args[k] end
	end
	for _, k in ipairs(FLAGS) do
		if type(args[k]) == "boolean" then m["_" .. k] = args[k] end
	end
	for _, k in ipairs(WORDS) do
		if named(args[k]) then m["_" .. k] = args[k] end
	end
	local c = args.Color
	if type(c) == "table" and type(c[1]) == "number" then
		m.c = ("%g,%g,%g,%g"):format(c[1], c[2] or 0, c[3] or 0, c[4] or 255)
	end
	return m
end

local function unpackArgs(m)
	local args = {}
	for k, v in pairs(m) do
		if type(k) == "string" and k:sub(1, 1) == "_" then args[k:sub(2)] = v end
	end
	if type(m.c) == "string" then
		local c = {}
		for n in m.c:gmatch("[^,]+") do c[#c + 1] = tonumber(n) or 0 end
		if #c == 4 then args.Color = c end
	end
	return args
end

-- Shadows and tints over the whole screen are for the eyes of the player they
-- are on. The squid's ink and the fog of Erebus are darkness with a hole of
-- light around that player: a friend's drawn here as well put out one's own.
local SCREEN = { OctofishInkInside = true, OctofishInkInsideEnd = true, OctofishInkCloudInside = true,
	FogEmitterInside = true, FogEmitterInsideEnd = true, FogEmitterOutside = true, FogEmitterOutsideEnd = true,
	TimeStopFx = true, ChronosTimeStopFx = true, PickupFlare = true, CerbDeathTransitionFx = true, TyphonEggStormEnd = true,
	HadesReverseDarknessGroundFog = true }
function A.onScreen(name)
	return SCREEN[name] or name:find("Vignette", 1, true) or name:find("Fullscreen", 1, true) or name:find("FullScreen", 1, true) and true or false
end

-- What this player's boons lit on an enemy (Artemis' mark, Weak, Freeze) and
-- what friends lit here. Friends were told when it began but never when it was
-- over: the ring of the mark lay on the floor long after the enemy was gone.
A.lit, A.shown = {}, {}
local function litOver(id, name, chain)
	local on = A.lit[id]
	if not on or not on[name] then return end
	local m = on[name]
	on[name] = nil
	if next(on) == nil then A.lit[id] = nil end
	if m.m == MP_Sync.mapName then net.sendEvent({ e = "fx", n = m.n, m = m.m, k = m.k, ck = m.ck, s = true, pc = chain and true or nil }) end
end
-- The status an effect on an enemy stands for, if any.
local function statusOf(name)
	if not A.statuses then
		A.statuses = {}
		for status, d in pairs(EffectData or {}) do
			if type(d) == "table" then
				for _, k in ipairs({ "Vfx", "BackVfx" }) do
					if type(d[k]) == "string" then
						A.statuses[d[k]] = A.statuses[d[k]] or {}
						table.insert(A.statuses[d[k]], status)
					end
				end
			end
		end
	end
	return A.statuses[name]
end
local function unshow(id, name, chain)
	local x = A.shown[id]
	if not x or not x.on[name] then return end
	x.on[name] = nil
	if next(x.on) == nil then A.shown[id] = nil end
	for _, status in ipairs(statusOf(name) or {}) do
		local own = x.u.ActiveEffects
		if not x.u.IsDead and type(own) == "table" and own[status] and own[status] ~= 0 then return end -- it has it from this player as well
		local d = EffectData[status]
		if type(d.StopVfxes) == "table" then A.replay(StopAnimation, { Names = d.StopVfxes, DestinationId = id, PreventChain = d.VfxPreventChainOnStop }) end
		if type(d.StopVfxesPreventChain) == "table" then chain = true end
	end
	A.replay(StopAnimation, { Name = name, DestinationId = id, PreventChain = chain or nil })
end
function A.tickShown()
	for id, x in pairs(A.shown) do
		if x.map ~= MP_Sync.mapName then
			A.shown[id] = nil
		else
			local gone = x.u.IsDead or not ActiveEnemies or ActiveEnemies[id] ~= x.u
			local names = {}
			for name, from in pairs(x.on) do
				for slot in pairs(from) do if not MP_Sync.ghosts[slot] then from[slot] = nil end end
				if gone and statusOf(name) or next(from) == nil then names[#names + 1] = name end
			end
			for _, name in ipairs(names) do unshow(id, name) end
			if gone then A.shown[id] = nil end
		end
	end
end

-- An effect the game's scripts put on this player, or one of the player's own
-- effects on an enemy or a spot.
function A.effect(args, stop)
	if A.replaying or type(args) ~= "table" or args.UseScreenLocation then return end
	local me = hero()
	if me and args.DestinationId == me.ObjectId and A.wears(args, stop) and args.Name then return end -- goes with A.tellLasting
	local h = online()
	-- several can be stopped in one go: the moon over her head while a hex is
	-- ready (SpellPresentation.lua:266) stayed with friends for good
	if h and stop and type(args.Names) == "table" and args.DestinationId == h.ObjectId then
		for _, name in pairs(args.Names) do
			if named(name) then net.sendEvent({ e = "fx", n = A.swapped(name), m = MP_Sync.mapName, s = true, pc = args.PreventChain and true or nil }) end
		end
		return
	end
	if stop and h and type(args.DestinationId) == "number" and args.DestinationId ~= h.ObjectId then
		if A.lit[args.DestinationId] then
			if named(args.Name) then litOver(args.DestinationId, args.Name, args.PreventChain) end
			for _, name in pairs(type(args.Names) == "table" and args.Names or {}) do litOver(args.DestinationId, name, args.PreventChain) end
		end
		return
	end
	if not h or not named(args.Name) or type(args.DestinationId) ~= "number" then return end
	if A.onScreen(args.Name) then return end
	local m = { e = "fx", n = A.swapped(args.Name), m = MP_Sync.mapName, s = stop or nil, pc = stop and args.PreventChain and true or nil }
	if args.DestinationId ~= h.ObjectId then
		if not (MP_PlayerFx and MP_PlayerFx[args.Name]) then return end
		local pet = MP_Pet and MP_Pet.mine()
		if pet and pet.ObjectId == args.DestinationId or MP_Raised and MP_Raised.mine[args.DestinationId] then return end
		for _, g in pairs(MP_Sync.ghosts) do
			if g.id == args.DestinationId or g.labelId == args.DestinationId then return end
		end
		local u = ActiveEnemies and ActiveEnemies[args.DestinationId]
		if type(u) == "table" and u.MPSpawnKey and u.MPReg == MP_Sync.room.key then
			m.k = u.MPSpawnKey
			local id = m.k .. "|" .. m.n
			-- it came from a friend a moment ago
			if A.recent[id] and now() - A.recent[id] < 0.35 then return end
			A.recent[id] = now()
		else
			local p = GetLocation({ Id = args.DestinationId })
			if not p or not p.X then return end
			m.x, m.y = p.X, p.Y
			-- a boss has no place in a wave, only a name everyone knows it by
			if type(u) == "table" and u.CombatKey and u.MPReg == MP_Sync.room.key then m.ck = u.CombatKey end
		end
		if m.k or m.ck then
			A.lit[args.DestinationId] = A.lit[args.DestinationId] or {}
			A.lit[args.DestinationId][args.Name] = { n = m.n, m = m.m, k = m.k, ck = m.ck }
		end
	end
	if args.DestinationId == h.ObjectId and not stop then
		local w = A.windupOf(m.n)
		if w then A.lasting[m.n] = { w = w, at = now(), m = m.m } end
	end
	if room4() or stop then net.sendEvent(pack(m, args)) end -- an end is never left out
end

-- Flashes, fades and lifts of this player's own body.
function A.body(kind, args)
	if A.replaying or type(args) ~= "table" then return end
	local h = online()
	if not h or (args.Id or args.DestinationId) ~= h.ObjectId then return end
	local r = CurrentRun.CurrentRoom
	-- the fades between rooms are each player's own
	-- Models are obstacles with no gravity. Replaying the Oceanus drop lifts them permanently.
	if kind == "AdjustZLocation" then return end
	if kind == "SetAlpha" and ((r and r.Leaving) or now() - (A.mapAt or 0) < 3) then return end
	if room4() then net.sendEvent(pack({ e = "body", b = kind, m = MP_Sync.mapName }, args)) end
end

-- ------------------------------------------------------------------ looks

-- Aspect, outfit and transformation: what her model is made of now.
A.looks = {}
function A.look(args)
	if A.replaying or type(args) ~= "table" or type(args.Property) ~= "string" or not args.Property:match("^Granny") then return end
	local h = hero()
	if not h or args.DestinationId ~= h.ObjectId then return end
	local m = { p = args.Property, v = tostring(args.Value or "null"), o = args.OriginalAttachmentModel, am = args.AttachmentMeshName }
	-- MelSkin says when a shape is one of its outfits', which only its own files hold
	if args["zerp-MelSkinSkipGrannyModelSwap"] and m.v ~= "Melinoe_Mesh" then m.x = 1 end
	A.looks[m.p .. "|" .. tostring(m.o or m.am or "")] = m
	if online() and A.lookSent then A.sendLook(m) end
end

function A.sendLook(m)
	net.sendEvent({ e = "look", p = m.p, v = m.v, o = m.o, am = m.am, x = m.x })
end

-- The art her boons and weapon need, which another game may not have loaded.
function A.packages()
	local list, seen = {}, {}
	local function add(name)
		if named(name) and not seen[name] then
			seen[name] = true
			list[#list + 1] = name
		end
	end
	local h = hero()
	for _, trait in pairs(type(h.Traits) == "table" and h.Traits or {}) do
		local names = type(trait) == "table" and trait.PackageNames
		if type(names) == "table" then for _, n in pairs(names) do add(n) end else add(names) end
	end
	-- each hex keeps its art in a package named after its weapon
	for name in pairs(type(h.Weapons) == "table" and h.Weapons or {}) do
		if type(name) == "string" and name:match("^WeaponSpell") then add(name) end
	end
	for name in pairs(type(CurrentRun.LootTypeHistory) == "table" and CurrentRun.LootTypeHistory or {}) do add(name) end
	table.sort(list)
	return table.concat(list, ",")
end

function A.sendLooks()
	for _, m in pairs(A.looks) do A.sendLook(m) end
	local list = A.packages()
	A.packed = list
	A.glowSent = A.glowing()
	net.sendEvent({ e = "art", l = list:sub(1, 900), gl = A.glowSent })
end

-- The glow of the skulls and of the staff is made by her animations themselves,
-- and two aspects color it (SetupMedeaAnimationSwaps, SetupAnubisAnimationSwaps,
-- PowersLogic.lua). That is one setting for a whole game, so a friend's color is
-- used here as long as this player doesn't hold the same weapon.
-- Only these exist: a color the weapon doesn't have closes the game as the
-- next animation starts (AnimationManager::GetNameSwap).
local MEDEA, ANUBIS = { "WeaponLob", "Medea" }, { "WeaponStaffSwing", "Anubis" }
A.GLOWS = { LobSkullGlow = MEDEA, LobSkullGlowMovement = MEDEA, LobProjectileGhostTrail = MEDEA,
	StaffOrbGlow = ANUBIS, StaffOrbGlowWithTrail = ANUBIS }
A.glowOn = {}
function A.glowing()
	local wp = A.weapon()
	if wp == "WeaponLob" and A.swaps.LobSkullGlow == "LobSkullGlow_Medea" then return "Medea" end
	if wp == "WeaponStaffSwing" and A.swaps.StaffOrbGlow == "StaffOrbGlow_Anubis" then return "Anubis" end
	return nil
end

function A.tickGlow()
	local mine = A.weapon()
	for name, one in pairs(A.GLOWS) do
		local weapon, tail, want = one[1], one[2], nil
		if type(SwapAnimation) == "function" and mine and mine ~= weapon and config.ShowOtherShots ~= false then
			for slot = 1, 4 do
				local g = MP_Sync.ghosts[slot]
				if g and g.wp == weapon and A.glowOf[slot] == tail then want = name .. "_" .. tail break end
			end
		end
		if want ~= A.glowOn[name] and type(SwapAnimation) == "function" then
			A.glowOn[name] = want
			A.replay(SwapAnimation, want and { Name = name, DestinationName = want } or { Name = name, Reverse = true })
			-- this player's own color comes back
			if not want and named(A.swaps[name]) then A.replay(SwapAnimation, { Name = name, DestinationName = A.swaps[name] }) end
		end
	end
end
A.glowOf = {}

-- ------------------------------------------------------------------ shots

-- A shot the game's scripts make for this player says more than its creation does.
function A.making(base, args, ...)
	local h = hero()
	if A.replaying or type(args) ~= "table" or not h or args.Id ~= h.ObjectId then return base(args, ...) end
	local before = A.maker
	A.maker = args
	local res = table.pack(base(args, ...))
	A.maker = before
	return table.unpack(res, 1, res.n)
end

local function speedOf(name)
	local ok, v = pcall(GetBaseDataValue, { Type = "Projectile", Name = name, Property = "Speed" })
	return ok and type(v) == "number" and v or 0
end

-- Not needed to draw it, or it would hurt. A shot's Type must stay its own: the
-- engine takes a shot's memory from the store of the type it starts with and
-- gives it back to the store of the type it ends with, so changing it here
-- closes the game as the shot ends (Pool<Projectile>::Release).
local function skipped(k)
	return k == "Type" or k:match("Damage$") or k:match("Crit") or k:match("^Damage[LH]") or k:match("Sound") or k:match("Effect")
		or k:match("Multiplier$") or k:match("^Impact") and not k:match("Fx$")
end

local function addProperties(m, prefix, list)
	if type(list) ~= "table" then return end
	for k, v in pairs(list) do
		local ty = type(v)
		if type(k) == "string" and (ty == "number" or ty == "boolean" or named(v)) and not skipped(k) and ((m.pn or 0) < 24 or k == "AttachToMarker" or k == "Fuse") then
			if ty == "string" then v = A.swapped(v) end
			if m[prefix .. k] == nil then m.pn = (m.pn or 0) + 1 end
			m[prefix .. k] = v
		end
	end
end

-- Every shot of this player as the game makes it (OnProjectileCreation,
-- CombatLogic.lua:3692), whether a weapon, a boon or a hex made it.
-- What holding an attack has changed on its shots (ApplyWeaponChanges,
-- WeaponLogic.lua:1390): the charged torches turn the other way, for one.
function A.stageChanges(weapon, shot)
	local ok, data = pcall(GetWeaponData, hero(), weapon)
	local stages = ok and type(data) == "table" and data.ChargeWeaponStages
	if type(stages) ~= "table" then return end
	local on = MapState and MapState.ProjectileDataValues and MapState.ProjectileDataValues[weapon]
	local out
	for _, stage in ipairs(stages) do
		local swaps = stage.WeaponProperties and stage.WeaponProperties.Projectile
		if type(stage.ProjectileProperties) == "table" and (swaps == shot or not swaps and on) then
			out = out or {}
			for k, v in pairs(stage.ProjectileProperties) do out[k] = v end
		end
	end
	return out
end

-- These have nothing to see. The trail of the skulls' leap and the blast of the
-- Dark Side's dash are "Blink" shots too, but do.
A.UNSEEN = { ProjectileBlink = true, ProjectileCastBlink = true, ProjectileDaggerBlink = true }
function A.made(args)
	if A.replaying or type(args) ~= "table" or not named(args.name) then return end
	local h = online()
	if not h or args.triggeredById ~= h.ObjectId or A.UNSEEN[args.name] then return end
	local maker = A.maker
	if maker and maker.Name ~= args.name then maker = nil end
	local m = { e = "shot2", n = args.name, id = args.ProjectileId, x = args.LocationX, y = args.LocationY,
		a = maker and type(maker.Angle) == "number" and maker.Angle or GetAngle({ Id = h.ObjectId }), m = MP_Sync.mapName }
	local p = GetLocation({ Id = h.ObjectId })
	local far = p and p.X and m.x and (m.x - p.X) ^ 2 + (m.y - p.Y) ^ 2 > 250 * 250
	-- the meteor starts where it lands, however near: without the spot it would
	-- come down in the corner of the map (UseStartLocation = false)
	if far or args.name == "ProjectileSpellMeteor" or (maker and (maker.FireFromTarget or maker.ProjectileDestinationId)) then m.at = true end
	local aimed = A.aimed
	if not maker and goesOffAtTarget(args.name) then
		-- (let go this very moment, or still held as the engine lets it fly)
		if A.held and A.held.markX then m.tx, m.ty = A.held.markX, A.held.markY
		elseif aimed and now() - aimed.t < 0.6 then m.tx, m.ty = aimed.x, aimed.y end
		if m.tx then m.tx, m.ty = math.floor(m.tx), math.floor(m.ty) end
	end
	if type(GetDerivedPropertyChangeValues) == "function" and SessionState and SessionState.PropertyChangeList then
		local ok, d = pcall(GetDerivedPropertyChangeValues, { ProjectileName = args.name,
			WeaponName = args.WeaponName or (maker and maker.WeaponName), Type = "Projectile" })
		if ok and type(d) == "table" then
			addProperties(m, "d.", d.PropertyChanges)
			addProperties(m, "g.", d.ThingPropertyChanges)
		end
	end
	if args.WeaponName and not maker then addProperties(m, "d.", A.stageChanges(args.WeaponName, args.name)) end
	if maker then
		addProperties(m, "d.", maker.DataProperties)
		addProperties(m, "g.", maker.ThingProperties)
		m.br = type(maker.BlastRadiusModifier) == "number" and maker.BlastRadiusModifier or nil
		m.sm = type(maker.ScaleMultiplier) == "number" and maker.ScaleMultiplier or nil
	end
	local shot = { m = m, t = now(), set = maker and type(maker.Angle) == "number" }
	if not shot.set and speedOf(args.name) > 0 then
		A.shots[#A.shots + 1] = shot -- its own direction shows once it has moved
	else
		A.sendShot(shot)
	end
end

function A.sendShot(shot)
	if not room4() then return end
	shot.m.pn = nil
	net.sendEvent(shot.m)
	if type(shot.m.id) == "number" and #A.alive < 200 then A.alive[#A.alive + 1] = { id = shot.m.id, t = now(), spot = shot.m.tx ~= nil } end
end

local function friend(from, m)
	local g = MP_Sync.ghosts[from]
	return g and m.m == MP_Sync.mapName and config.ShowOtherPlayers ~= false and config.ShowOtherShots ~= false and g or nil
end

-- What of this player's lasts, told now and then: a friend's copy of a shot whose
-- end never got through (a fall, a burst of effects) goes with the next word.
A.LASTING = 1.5
-- Effects she wears until something ends them. The game lights them again a
-- moment after every room has loaded, before the others have a body for her, so
-- they never saw the scythe's glow again (Thanatos at full Mortality).
A.WORN = { ThanatosMaxMortalityFx = "FX_Standing_Add", HyperArmorLoop = "", AresMelBuff = "" }
A.worn = {}
-- The sparks of her laurel, the glow on her arm and an outline around her (the
-- Dark Side hex, some outfits of MelSkin). They hang on her from the moment a
-- room is set up, when nobody has a body for her yet. MapState is new for every
-- map, and she is set up before this mod hears of the map: so it tells the maps apart.
local LAUREL, ARM = "LaurelCindersSpawner", "MelArmGlow"
A.spark = {}
function A.mySpark()
	if A.spark.map ~= MapState then A.spark = { map = MapState } end
	return A.spark
end
function A.sparks(name, stop) -- true if it is one of these
	if type(name) ~= "string" then return false end
	local s = nil
	if name:find(LAUREL, 1, true) then
		s = A.mySpark()
		if not stop then s.laurel, s.arm = name, nil elseif s.laurel == name then s.laurel = nil end
	elseif name:sub(-#ARM) == ARM then
		s = A.mySpark()
		-- the plain one comes and goes with the laurel by itself; "-" is none at all
		if not stop then s.arm = name elseif s.arm == name or not s.arm and name == ARM then s.arm = "-" end
	end
	if s then A.lastingAt = 0 end
	return s ~= nil
end
function A.outline(args, off)
	local h = hero()
	if A.replaying or type(args) ~= "table" or not h then return end
	local id = args.Id or args.DestinationId
	if id ~= h.ObjectId and not (off and type(args.Ids) == "table" and Contains and Contains(args.Ids, h.ObjectId)) then return end
	local function n(v, other) return ("%.3g"):format(tonumber(v) or other) end
	local rim = not off and table.concat({ n(args.R, 255), n(args.G, 255), n(args.B, 255), n(args.Opacity, 1), n(args.Thickness, 3), n(args.Threshold, 0.6) }, ",") or nil
	local s = A.mySpark()
	if s.rim ~= rim then s.rim, A.lastingAt = rim, 0 end
end
-- An outfit's own colours exist only in a game that has that outfit.
A.known = { [LAUREL] = true, [ARM] = true }
local function here(name, other)
	if type(name) ~= "string" or #name > 80 or not name:match("^[%w_ ]+$") then return nil end
	if A.known[name] == nil then
		local ok, v = pcall(GetBaseDataValue, { Type = "Animation", Name = name, Property = "FilePath" })
		-- (for a name it doesn't know the game answers with an empty table)
		A.known[name] = ok and type(v) == "string" and v ~= ""
	end
	return A.known[name] and name or other
end
function A.sparkNow(g, m)
	local laurel, arm = here(m.la, LAUREL), m.ar ~= "-" and here(m.ar, ARM) or m.ar == "-" and "-" or nil
	if g.shape then laurel, arm = nil, nil end -- turned into a sheep she wears neither
	if laurel ~= g.laurel or arm ~= g.arm then
		if g.laurel then A.replay(StopAnimation, { Name = g.laurel, DestinationId = g.id, IncludeCreatedAnimations = true }) end
		A.replay(StopAnimation, { Names = { ARM, g.arm ~= "-" and g.arm or nil }, DestinationId = g.id })
		if laurel then A.replay(CreateAnimation, { Name = laurel, DestinationId = g.id }) end
		if laurel and arm then
			A.replay(StopAnimation, { Name = ARM, DestinationId = g.id })
			if arm ~= "-" then A.replay(CreateAnimation, { Name = arm, DestinationId = g.id }) end
		end
		g.laurel, g.arm = laurel, arm
	end
	local rim = type(m.o) == "string" and #m.o < 60 and m.o or nil
	if rim ~= g.rim and type(AddOutline) == "function" and type(RemoveOutline) == "function" then
		g.rim = rim
		local v = {}
		for x in (rim or ""):gmatch("[^,]+") do v[#v + 1] = tonumber(x) end
		if #v == 6 then
			A.replay(AddOutline, { Id = g.id, R = v[1], G = v[2], B = v[3], Opacity = v[4], Thickness = v[5], Threshold = v[6], FadeInDuration = 0.3 })
		else A.replay(RemoveOutline, { Id = g.id }) end
	end
end

function A.wears(args, stop)
	local names = stop and type(args.Names) == "table" and args.Names or { args.Name }
	local mine = false
	for _, name in pairs(names) do
		if A.WORN[name] then A.worn[name] = not stop or nil end
		mine = A.sparks(name, stop) or mine
	end
	return mine
end
function A.wearNow(g, list)
	g.worn = g.worn or {}
	local on = {}
	for name in list:gmatch("[%w_]+") do
		if A.WORN[name] then
			on[name] = true
			if not g.worn[name] then
				g.worn[name] = true
				A.replay(CreateAnimation, { Name = name, DestinationId = g.id, Group = A.WORN[name] ~= "" and A.WORN[name] or nil })
			end
		end
	end
	for name in pairs(g.worn) do
		if not on[name] then
			g.worn[name] = nil
			A.replay(StopAnimation, { Name = name, DestinationId = g.id, PreventChain = true })
		end
	end
end

function A.tellLasting(t)
	if t < (A.lastingAt or 0) then return end
	A.lastingAt = t + A.LASTING
	local list = {}
	for _, s in ipairs(A.alive) do if t - s.t > 1 and #list < 60 then list[#list + 1] = ("%d"):format(s.id) end end
	local worn = {}
	for name in pairs(A.worn) do worn[#worn + 1] = name end
	table.sort(worn)
	local s = A.mySpark()
	net.sendEvent({ e = "lasting", m = MP_Sync.mapName, ids = table.concat(list, ","), w = table.concat(worn, ","), la = s.laurel, ar = s.arm, o = s.rim })
end

function A.receiveLasting(from, m)
	local g = friend(from, m)
	if not g or type(m.ids) ~= "string" then return end
	if type(m.w) == "string" and #m.w < 200 then A.wearNow(g, m.w) A.sparkNow(g, m) end
	local on = {}
	for id in m.ids:gmatch("%d+") do on[tonumber(id)] = true end
	local ids, t = {}, now()
	for _, list in ipairs({ g.shots or {}, g.shotsOld or {} }) do
		for theirs, id in pairs(list) do
			local at = g.shotAt and g.shotAt[theirs] or 0
			if on[theirs] or t - at < 4 then -- it may just have begun
			else
				list[theirs] = nil
				if g.shotAt then g.shotAt[theirs] = nil end
				local ok, there = pcall(ProjectileExists, { Id = id })
				if ok and there then ids[#ids + 1] = id end
			end
		end
	end
	if #ids > 0 then A.replay(ExpireProjectiles, { ProjectileIds = ids }) end
end

function A.tick()
	local t = now()
	for i = #A.trash, 1, -1 do
		if t >= A.trash[i].t then
			local x = table.remove(A.trash, i)
			pcall(x.run)
		end
	end
	MP_Sync.guard("lying", A.tickLying)
	MP_Sync.guard("shown", A.tickShown)
	MP_Sync.guard("aims", A.tickAims)
	MP_Sync.guard("glow", A.tickGlow)
	if not online() then return end
	MP_Sync.guard("drops", A.tickDrops, t)
	MP_Sync.guard("held", A.tickHeld, t)
	MP_Sync.guard("windups", A.tickWindups, t)
	A.listen(true)
	if not A.lookSent or t - A.lookSent > 20 or (t - (A.artAt or 0) > 2 and (A.packages() ~= A.packed or A.glowing() ~= A.glowSent)) then
		A.lookSent = t
		A.sendLooks()
	end
	if t - (A.artAt or 0) > 2 then A.artAt = t end
	for i = #A.shots, 1, -1 do
		local s = A.shots[i]
		local ok, p = pcall(GetLocation, { Id = s.m.id, IsProjectile = true })
		local dx, dy = 0, 0
		if ok and type(p) == "table" and p.X and s.m.x then dx, dy = p.X - s.m.x, p.Y - s.m.y end
		local moved = dx * dx + dy * dy > 16
		if moved then s.m.a = math.deg(math.atan2(-dy, dx)) % 360 end
		if moved or t - s.t > 0.05 then
			table.remove(A.shots, i)
			A.sendShot(s)
		end
	end
	if type(ProjectileExists) == "function" then
		MP_Sync.guard("lasting", A.tellLasting, t)
		for i = #A.alive, 1, -1 do
			local s = A.alive[i]
			local ok, there = pcall(ProjectileExists, { Id = s.id })
			if s.spot and ok and there then
				local at, p = pcall(GetLocation, { Id = s.id, IsProjectile = true })
				if at and type(p) == "table" and p.X then s.x, s.y = p.X, p.Y end
			end
			if not ok or not there then
				table.remove(A.alive, i)
				-- one that lasted ends for everyone when it ends here
				if ok and (t - s.t > 0.3 or s.x) then net.sendEvent({ e = "shotEnd", id = s.id, m = MP_Sync.mapName,
					x = s.x and math.floor(s.x), y = s.y and math.floor(s.y) }) end
			end
		end
	end
end
A.shots, A.alive, A.recent, A.trash = {}, {}, {}, {}

-- What this player's body is doing between actions, for the position updates.
function A.state(speed, smooth)
	local fast = speed > 1100 and "dash" or smooth > 700 and "sprint" or smooth > 60 and "run" or "idle"
	local a = A.act
	if a then
		local age = now() - a.t
		-- carried along by the attack itself (a lunge, a throw's leap): she isn't
		-- running, so the attack goes on being drawn
		-- (a dash is an action of its own, WeaponBlink)
		if fast ~= "idle" and age < A.ACT and type(IsMoving) == "function" then
			local h = hero()
			local ok, walks = pcall(IsMoving, { Id = h and h.ObjectId })
			if ok and walks == false then return "act" end
		end
		if age < A.HOLD or (fast == "idle" and age < A.ACT) then return "act" end
		if fast ~= "idle" or age >= A.ACT then A.act = nil end
	end
	return fast
end

-- The animation that is, in this world.
function A.moving(an)
	return LOCOMOTION[an] and A.resolve(A.swapped(LOCOMOTION[an]), A.weapon()) or nil
end

-- The trail that comes with sprinting.
function A.sprintFx(an)
	return an == "sprint" and A.swapped("MelSprintFxSpawner") or nil
end

-- -------------------------------------------------------------- friends

-- Effects that don't turn with their owner (AngleFromOwner = "Ignore"): given an
-- angle they would, like the potion hex's rays of moonlight.
local upright = {}
local function turns(name)
	if upright[name] == nil then
		local ok, v = pcall(GetBaseDataValue, { Type = "Animation", Name = name, Property = "AngleFromOwner" })
		upright[name] = ok and (v == 2 or v == "Ignore") -- the engine answers with a number
	end
	return not upright[name]
end

-- Hecate turns her into a sheep, a pig or a rat and Chronos into a child, each
-- with a skeleton of its own. An animation made for another skeleton spoils
-- every model on the screen (all of them become flashing boxes), so a friend's
-- body only ever plays what was made for the shape it is in.
function A.shapes()
	if A.shapeOf then return A.shapeOf end
	local list = {}
	if type(PolymorphPresentationData) ~= "table" then return list end
	for _, data in pairs(PolymorphPresentationData) do
		local s = {}
		for _, change in ipairs(type(data) == "table" and data.ThingProperties or {}) do
			s.model = change.GrannyModel or s.model
			s.idle = change.Graphic or s.idle
		end
		local unit = type(data) == "table" and data.UnitProperties or {}
		s.run = named(unit.MoveGraphic) and unit.MoveGraphic or s.idle
		s.stop = named(unit.StopGraphic) and unit.StopGraphic or s.idle
		s.family = named(s.idle) and s.idle:match("^(.*_)") or nil
		if named(s.model) and s.family then list[s.model] = s end
	end
	A.shapeOf = list
	return list
end

-- Whether this animation belongs to the shape the friend is in now.
function A.fits(g, name)
	if g.shape then return name:sub(1, #g.shape.family) == g.shape.family end
	for _, s in pairs(A.shapes()) do
		if name:sub(1, #s.family) == s.family then return false end
	end
	return true
end

function A.steps(g, an)
	local s = g.shape
	if s then return an == "idle" and s.idle or an == "stop" and s.stop or s.run end
	return A.locomotion(an, g.wp)
end

-- Her animations with the staff and the skulls each bring the glow of the weapon
-- along. On her own body the game takes the last one off for the next; on a
-- friend's they stayed and added up, to a white star on the staff.
function A.unglow(g)
	if g.wp ~= "WeaponStaffSwing" and g.wp ~= "WeaponLob" then return end
	for name, one in pairs(A.GLOWS) do
		if one[1] == g.wp and name ~= "LobProjectileGhostTrail" then
			A.replay(StopAnimation, { Names = { name, name .. "_" .. one[2] }, DestinationId = g.id, PreventChain = true })
		end
	end
end

local function play(g, name)
	if not A.fits(g, name) then return end
	MP_Sync.guard("ghostGlow", A.unglow, g)
	MP_Sync.guard("ghost animation", SetAnimation, { Name = name, DestinationId = g.id })
end

-- A friend's action. Their body turns and stands where they were.
function A.receive(from, m)
	local g = MP_Sync.ghosts[from]
	if not g or type(m.g) ~= "string" or m.m ~= MP_Sync.mapName then return end
	if type(m.a) == "number" then
		g.a = m.a
		pcall(SetAngle, { Id = g.id, Angle = m.a })
	end
	if not m.np and A.fits(g, m.g) then
		g.anim, g.animAt = "act", now()
		play(g, m.g)
	end
	A.replay(function()
		if g.charge and (m.fx or m.cs or m.cf or m.cf2 or not m.np) then
			for _, name in ipairs(g.charge) do A.endWindup(g, name) end
			g.charge = nil
		end
		if g.windups and (m.fx or m.fx2 or m.cs) then
			for name in pairs(g.windups) do A.endWindup(g, name) end
			g.windups = nil
		end
		if g.shield and (m.se or m.sh) then
			StopAnimation({ Name = g.shield, DestinationId = g.id, IncludeCreatedAnimations = true })
			g.shield = nil
		end
		if config.ShowOtherShots == false then return end
		if m.sh == "Invincibubble_PersephoneSkull" then
			g.shield, g.shieldTill = m.sh, now() + 12
			CreateAnimation({ Name = m.sh, DestinationId = g.id })
		end
		local function draw(name, list)
			if type(name) ~= "string" then return end
			if list then list[#list + 1] = name end
			CreateAnimation({ Name = name, DestinationId = g.id, Angle = turns(name) and m.a or nil })
		end
		if m.cf or m.cf2 then
			g.charge = {}
			draw(m.cf, g.charge)
			if m.cf2 ~= m.cf then draw(m.cf2, g.charge) end
		end
		draw(m.fx)
		if m.fx2 ~= m.fx then draw(m.fx2) end
	end)
end

function A.unmark(g)
	local k = g.mark
	g.mark = nil
	if not k or not k.id then return end
	A.replay(StopAnimation, { Name = k.n, DestinationId = k.id, IncludeCreatedAnimations = true })
	pcall(Destroy, { Id = k.id })
end

-- Where a friend's cast or hex is about to land.
function A.receiveMark(from, m)
	local g = MP_Sync.ghosts[from]
	if not g or m.m ~= MP_Sync.mapName or config.ShowOtherPlayers == false or config.ShowOtherShots == false then return end
	if m.off then A.unmark(g) return end
	if not named(m.n) or not (MP_PlayerFx and MP_PlayerFx[m.n]) or type(m.x) ~= "number" or type(m.y) ~= "number"
		or not (math.abs(m.x) < 100000 and math.abs(m.y) < 100000) then return end
	local k = g.mark
	if k and k.n ~= m.n then A.unmark(g) k = nil end
	if not k then
		k = { n = m.n, x = m.x, y = m.y }
		k.id = SpawnObstacle({ Name = "InvisibleTarget", LocationX = m.x, LocationY = m.y, Group = "FX_Terrain" })
		if not k.id then return end
		g.mark = k
		A.replay(CreateAnimation, { Name = m.n, DestinationId = k.id })
	end
	k.tx, k.ty, k.till = m.x, m.y, now() + 10
end

local function tickMark(g, t)
	if g.shield and t > (g.shieldTill or 0) then
		A.replay(StopAnimation, { Name = g.shield, DestinationId = g.id, IncludeCreatedAnimations = true })
		g.shield = nil
	end
	if g.beam then
		if t > g.beam.till then A.unbeam(g) else A.aimBeam(g) end
	end
	for id, c in pairs(g.carried or {}) do if t > c.till then A.putDown(g, id) end end
	local k = g.mark
	if not k then return end
	if t > k.till then A.unmark(g) return end
	if k.x == k.tx and k.y == k.ty then return end
	-- glide between the spots that come in
	k.x, k.y = k.x + (k.tx - k.x) * 0.45, k.y + (k.ty - k.y) * 0.45
	if math.abs(k.tx - k.x) + math.abs(k.ty - k.y) < 2 then k.x, k.y = k.tx, k.ty end
	Teleport({ Id = k.id, OffsetX = k.x, OffsetY = k.y })
end

function A.unaim(g)
	-- the line outlives the spot it is on unless it is stopped first
	for _, id in ipairs(g.aim and g.aim.ids or {}) do
		A.replay(StopAnimation, { Name = g.aim.m.n, DestinationId = id })
		pcall(Destroy, { Id = id })
	end
	g.aim = nil
end

local function base(name, property, other)
	local ok, v = pcall(GetBaseDataValue, { Type = "Animation", Name = name, Property = property })
	v = ok and tonumber(v)
	return v and v > 0 and v or other
end

function A.receiveAim(from, m)
	local g = MP_Sync.ghosts[from]
	if not g or m.m ~= MP_Sync.mapName or config.ShowOtherPlayers == false or config.ShowOtherShots == false then return end
	if m.off then A.unaim(g) return end
	if not named(m.n) or #m.n > 80 or type(m.len) ~= "number" or not (m.len > 0 and m.len <= 2000) then return end
	local a = g.aim
	if a and a.m.n == m.n and a.m.len == m.len and a.m.wd == m.wd then
		a.m, a.till = m, now() + 10
		return
	end
	A.unaim(g)
	local t = now()
	g.aim = { ids = {}, m = m, since = t - (tonumber(m.held) or 0), from = t + (tonumber(m.wait) or 0), till = t + 10 }
end

-- It stays with them and turns as they turn, until they let go.
function A.tickAims()
	local t = now()
	for _, g in pairs(MP_Sync.ghosts) do
		tickMark(g, t)
		local a = g.aim
		if a then
			if t > a.till then A.unaim(g)
			elseif t >= a.from then
				local m = a.m
				local count = math.max(1, math.min(8, math.floor(tonumber(m.c) or 1)))
				local spread = tonumber(m.o) or 0
				local len = m.len
				if tonumber(m.grow) and tonumber(m.hold) and m.hold > 0 then
					len = len * (1 + (math.min(5, m.grow) - 1) * math.min(1, (t - a.since) / m.hold))
				end
				local again = a.len and math.abs(a.len - len) > 12
				if again or not a.len then a.len = len end
				for i = 1, count do
					local id = a.ids[i]
					if not id or again then
						if not id then
							id = SpawnObstacle({ Name = "InvisibleTarget", LocationX = g.x, LocationY = g.y, Group = "FX_Terrain" })
							if not id then break end
							a.ids[i] = id
						else
							A.replay(StopAnimation, { Name = m.n, DestinationId = id })
						end
						A.replay(CreateAnimation, { Name = m.n, DestinationId = id, ScaleX = a.len / base(m.n, "ScaleLength", 967),
							ScaleY = tonumber(m.wd) and m.wd > 0 and m.wd / base(m.n, "ScaleWidth", 120) or 1 })
					end
					Teleport({ Id = id, OffsetX = g.x, OffsetY = g.y })
					SetAngle({ Id = id, Angle = (g.a or 0) + (i - 1 - math.floor(count / 2)) * spread })
				end
			end
		end
	end
end

-- Runs fn without sending what it does back out.
function A.replay(fn, ...)
	local before = A.replaying
	A.replaying = true
	MP_Sync.guard("ghost effect", fn, ...)
	A.replaying = before
end

-- The engine looks up who made a shot. A friend's body here is no unit, so it
-- goes on to the shot's "owner spawned by" number, which it never clears when it
-- reuses the memory of an older shot. If that one came from a boss's helper, the
-- number still names the boss, and the game crashes (Projectile::Init reads
-- through a null pointer). One jump in that lookup is changed so that a shot
-- without a unit for an owner skips the leftover number.
A.LOOKUP = "48 8B F0 48 85 C0 75 17 8B 8F 78 06 00 00 85 C9 ? 5C E8 ? ? ? ? 48 8B F0 48 85 C0 74 52 44 8B 96 70 06 00 00"
function A.mend()
	local mem = rom and rom.memory
	if type(mem) ~= "table" or not mem.scan_pattern then return false end
	local at = mem.scan_pattern(A.LOOKUP)
	if not at or at:is_null() then return false end
	local jump = at:add(16)
	if jump:get_byte() == 0x74 then jump:patch_byte(0xEB):apply() end
	return at:add(16):get_byte() == 0xEB
end

-- The laser hex. The engine keeps a beam going only for a real unit, so a
-- friend's is drawn with the beam's own effect, from their hands to its full
-- reach, and turns as they turn (ProjectileSpellLaser, PlayerProjectiles.sjson).
A.BEAMS = { ProjectileSpellLaser = { fx = "MoonLaserLoop", last = "MoonLaserEnd", range = 1210, length = 500, up = 70, ahead = 75 } }
function A.unbeam(g, quick)
	local b = g.beam
	g.beam = nil
	if not b or not b.id then return end
	A.replay(function()
		StopAnimation({ Name = b.d.fx, DestinationId = b.id, IncludeCreatedAnimations = true, PreventChain = true })
		if not quick then CreateAnimation({ Name = b.d.last, DestinationId = b.id, ScaleX = b.sx, OffsetZ = b.d.up }) end
	end)
	A.trash[#A.trash + 1] = { t = now() + (quick and 0 or 0.4), run = function() Destroy({ Id = b.id }) end }
end

function A.aimBeam(g)
	local b = g.beam
	local a = math.rad(g.a or 0)
	Teleport({ Id = b.id, OffsetX = g.x + math.cos(a) * b.d.ahead, OffsetY = g.y - math.sin(a) * b.d.ahead })
	SetAngle({ Id = b.id, Angle = g.a or 0 })
end

function A.shootBeam(g, m)
	local d = A.BEAMS[m.n]
	A.unbeam(g, true)
	local id = SpawnObstacle({ Name = "InvisibleTarget", LocationX = g.x, LocationY = g.y, Group = "Standing" })
	if not id then return end
	local range = tonumber(m["d.Range"]) or d.range
	g.beam = { id = id, d = d, shot = m.id, till = now() + 9, sx = math.max(100, math.min(4000, range)) / d.length }
	A.aimBeam(g)
	CreateAnimation({ Name = d.fx, DestinationId = id, ScaleX = g.beam.sx, OffsetZ = d.up })
end

-- A shot that hangs on a bone of its owner (Medea's burning skull, which also
-- is of another Type than the skull it is made from). The skull is drawn as its
-- effects, which sit on the same bone, and only its blast is a shot, on the
-- ground beneath it.
function A.carry(g, m, data)
	local c = { fx = {}, till = now() + math.min(20, tonumber(data.Fuse) or 3) + 0.15 }
	for _, name in ipairs({ m["g.Graphic"] or data.Graphic or false, m["g.AttachedAnim"] or data.AttachedAnim or false }) do
		if named(name) then
			c.fx[#c.fx + 1] = name
			CreateAnimation({ Name = name, DestinationId = g.id })
		end
	end
	c.blast = { e = "shot2", n = m.n, a = m.a, m = m.m, br = m.br, sm = m.sm }
	for k, v in pairs(m) do
		if type(k) == "string" and (k:sub(1, 2) == "d." or k:sub(1, 2) == "g.") then c.blast[k] = v end
	end
	for _, k in ipairs({ "AttachToMarker", "AttachToOwner", "IgnoreCancelAttachedProjectiles", "RotateWithOwner", "StartFx", "Graphic", "AttachedAnim" }) do
		c.blast["d." .. k], c.blast["g." .. k] = nil, nil
	end
	c.blast["d.Speed"], c.blast["d.MaxSpeed"], c.blast["d.Acceleration"], c.blast["d.DetonateWhenArmed"] = 0, 0, 0, true
	c.blast["d.Fuse"], c.blast["d.StartFx"], c.blast["g.Graphic"], c.blast["g.AttachedAnim"] = 0.01, "null", "null", "null"
	g.carried = g.carried or {}
	g.carried[m.id or 0] = c
end

function A.putDown(g, id, quiet)
	local c = g.carried and g.carried[id]
	if not c then return end
	g.carried[id] = nil
	A.replay(function()
		for _, name in ipairs(c.fx) do StopAnimation({ Name = name, DestinationId = g.id }) end
		if not quiet and c.blast.m == MP_Sync.mapName then A.shoot(g, c.blast) end
	end)
end

-- A friend's body goes. Whatever still hangs on it ends first, and the unseen
-- body follows a moment later.
-- Only remove replicated cosmetics. Leave pickups and the local hero alone.
-- A lasting effect outlives the spot it lies on, so it is stopped first: a cast's
-- sigil stayed on the ground for the rest of the room.
function A.clearSpot(id)
    local name=A.spots[id]
    A.spots[id]=nil
    if named(name) then A.replay(StopAnimation,{Name=name,DestinationId=id,IncludeCreatedAnimations=true}) end
    pcall(Destroy,{Id=id})
end

function A.clearRoomFx()
    for _,g in pairs(MP_Sync.ghosts or {}) do
        A.unbeam(g,true)
        A.unmark(g)
        A.unaim(g)
        for name in pairs(g.roomFx or {}) do
            A.replay(A.endWindup,g,name)
        end
        g.roomFx,g.windups=nil,nil
        for id in pairs(g.carried or {}) do A.putDown(g,id,true) end
        local ids={}
        for _,list in ipairs({g.shots or {},g.shotsOld or {}}) do
            for _,id in pairs(list) do
                local ok,exists=pcall(ProjectileExists,{Id=id})
                if ok and exists then ids[#ids+1]=id end
            end
        end
        g.shots,g.shotsOld,g.shotCount=nil,nil,0
        if #ids>0 then A.replay(ExpireProjectiles,{ProjectileIds=ids,BlockSpawns=true}) end
    end
    for id in pairs(A.spots or {}) do A.clearSpot(id) end
    A.spots={}
    for k,v in pairs(A.lying or {}) do
        if v.id then pcall(Destroy,{Id=v.id}) end
        A.lying[k]=nil
    end
end

function A.farewell(g)
	for id in pairs(g.carried or {}) do A.putDown(g, id, true) end
	local ids = {}
	for _, list in ipairs({ g.shots or {}, g.shotsOld or {} }) do
		for _, id in pairs(list) do
			local ok, there = pcall(ProjectileExists, { Id = id })
			if ok and there then ids[#ids + 1] = id end
		end
	end
	if #ids == 0 then pcall(Destroy, { Id = g.id }) return end
	g.shots, g.shotsOld = nil, nil
	A.replay(ExpireProjectiles, { ProjectileIds = ids, BlockSpawns = true })
	pcall(SetAlpha, { Id = g.id, Fraction = 0, Duration = 0 })
	A.trash[#A.trash + 1] = { t = now() + 0.4, run = function() Destroy({ Id = g.id }) end }
end

function A.projectileValue(name, property)
	local ok, v = pcall(GetBaseDataValue, { Type = "Projectile", Name = name, Property = property })
	return ok and named(v) and v or nil
end
local fromBody = {}
function A.fromBody(name)
	if fromBody[name] == nil then
		fromBody[name] = name:find("^ProjectileSuitGrenade") ~= nil or name:find("^ProjectileSuitBomb") ~= nil
			or A.projectileValue(name, "StartAtMarker") ~= nil
	end
	return fromBody[name]
end

-- Their shot, only for the eye: it does no damage here. The real hits arrive
-- as damage from their world.
function A.shoot(g, m)
    if MP_Party then MP_Sync.guard("stunBeforeShot", MP_Party.spareStuns, "shot") end
	if A.BEAMS[m.n] then return A.shootBeam(g, m) end
	-- without that change a friend's shot could close the game: better unseen
	if not CreateProjectileFromUnit or A.mended == false then return end
	local data, thing = {}, {}
	for k, v in pairs(m) do
		if type(k) == "string" then
			local kind, name = k:sub(1, 2), k:sub(3)
			if kind == "d." and not skipped(name) then data[name] = v elseif kind == "g." then thing[name] = v end
		end
	end
	if named(data.AttachToMarker) then return A.carry(g, m, data) end
	data.Damage, data.ImpactVelocity = 0, 0
	-- Shiva's grenades leave from the pack on her back. The engine asks the unit that
	-- threw them for that spot, and with a friend's body, which is no unit, it
	-- closed the game. They start at the body itself, and the puff is drawn here.
	if A.fromBody(m.n) or named(data.StartAtMarker) then
		local puff = data.StartFx
		if puff == nil then puff = A.projectileValue(m.n, "StartFx") end
		data.StartAtMarker, data.StartFx = "null", "null"
		if named(puff) then CreateAnimation({ Name = puff, DestinationId = g.id, OffsetZ = 100, Angle = m.a }) end
	end
	local args = { Name = m.n, Id = g.id, Angle = m.a, DamageMultiplier = 0, DataProperties = data,
		BlastRadiusModifier = m.br, ScaleMultiplier = m.sm }
	if next(thing) then args.ThingProperties = thing end
	if m.at and type(m.x) == "number" and type(m.y) == "number" then
		local spot = SpawnObstacle({ Name = "InvisibleTarget", LocationX = m.x, LocationY = m.y, Group = "Scripting" })
		if spot then
			args.DestinationId, args.FireFromTarget = spot, true
			A.trash[#A.trash + 1] = { t = now() + 1, run = function() Destroy({ Id = spot }) end }
		end
	end
	if type(m.tx) == "number" and type(m.ty) == "number" and not args.DestinationId
		and math.abs(m.tx) < 100000 and math.abs(m.ty) < 100000 then
		local spot = SpawnObstacle({ Name = "InvisibleTarget", LocationX = m.tx, LocationY = m.ty, Group = "Scripting" })
		if spot then
			args.DestinationId = spot
			A.trash[#A.trash + 1] = { t = now() + 3, run = function() Destroy({ Id = spot }) end }
		end
	end
	local id = CreateProjectileFromUnit(args)
	if type(id) == "number" and id > 0 and m.id then
		-- only the last ones can still be ended from their side
		if not g.shots or g.shotCount > 80 then g.shotsOld, g.shots, g.shotCount = g.shots, {}, 0 end
		g.shots[m.id], g.shotCount = id, g.shotCount + 1
		g.shotAt = g.shotAt or {}
		g.shotAt[m.id] = now()
	end
end

function A.receiveShot(from, m)
	local g = friend(from, m)
	if g and type(m.n) == "string" then A.replay(A.shoot, g, m) end
end

function A.receiveEnd(from, m)
	local g = friend(from, m)
	if g and g.beam and g.beam.shot == m.id then return A.unbeam(g) end
	if g and g.carried and g.carried[m.id] then return A.putDown(g, m.id) end
	local id = g and ((g.shots and g.shots[m.id]) or (g.shotsOld and g.shotsOld[m.id]))
	if not id then return end
	if g.shots then g.shots[m.id] = nil end
	if g.shotsOld then g.shotsOld[m.id] = nil end
	-- its own ending, if it is about to come, looks better than being taken away
	A.trash[#A.trash + 1] = { t = now() + 0.25, run = function()
		if ProjectileExists({ Id = id }) then ExpireProjectiles({ ProjectileIds = { id } }) end
	end }
end

-- Things a player drops for themselves alone (thrown skulls waiting to be
-- picked up, blood drops, a boon's mana drops): the others see them lie there
-- and fly back to their owner, but cannot take them.
local DROPS = { "^LobAmmoPack$", "^BloodDrop", "^ManaDrop" }
A.drops, A.lying = {}, {}

function A.dropped(args, id)
	if A.replaying or type(args) ~= "table" or type(args.Name) ~= "string" or not id or not online() then return end
	for _, p in ipairs(DROPS) do
		if args.Name:match(p) then
			A.drops[id] = { n = args.Name, map = MP_Sync.mapName, at = 0 }
			return
		end
	end
end

function A.tickDrops(t)
	for id, d in pairs(A.drops) do
		if d.map ~= MP_Sync.mapName then
			A.drops[id] = nil
		elseif t - d.at >= 0.08 then
			d.at = t
			local there = IdExists({ Id = id })
			local p = there and GetLocation({ Id = id })
			if not there then
				A.drops[id] = nil
				if d.x then net.sendEvent({ e = "drop", id = id, gone = true, m = d.map }) end
			elseif p and p.X and (not d.x or (p.X - d.x) ^ 2 + (p.Y - d.y) ^ 2 > 16) then
				if not d.g then
					local ok, g = pcall(GetThingDataValue, { Id = id, Property = "Graphic" })
					d.g = ok and named(g) and g or d.n == "LobAmmoPack" and "WitchGrenadePickup" or nil
				end
				if d.g then
					d.x, d.y = p.X, p.Y
					net.sendEvent({ e = "drop", id = id, g = d.g, x = p.X, y = p.Y, m = d.map })
				end
			end
		end
	end
end

function A.receiveDrop(from, m)
	local key = tostring(from) .. "|" .. tostring(m.id)
	local o = A.lying[key]
	if m.gone or not friend(from, m) then
		if o then A.lying[key] = nil Destroy({ Id = o.id }) end
		return
	end
	if type(m.x) ~= "number" or type(m.y) ~= "number" or not named(m.g) then return end
	if not o or o.map ~= m.m then
		local id = SpawnObstacle({ Name = "InvisibleTarget", LocationX = m.x, LocationY = m.y, Group = "Standing" })
		if not id then return end
		o = { id = id, from = from, map = m.m, x = m.x, y = m.y }
		A.lying[key] = o
		A.replay(SetAnimation, { Name = m.g, DestinationId = id })
	end
	o.tx, o.ty = m.x, m.y
end

function A.tickLying()
	for key, o in pairs(A.lying) do
		if o.map ~= MP_Sync.mapName then
			A.lying[key] = nil
		elseif not MP_Sync.ghosts[o.from] then
			A.lying[key] = nil
			Destroy({ Id = o.id })
		elseif o.tx and (o.tx ~= o.x or o.ty ~= o.y) then
			o.x, o.y = o.x + (o.tx - o.x) * 0.35, o.y + (o.ty - o.y) * 0.35
			if (o.tx - o.x) ^ 2 + (o.ty - o.y) ^ 2 < 4 then o.x, o.y = o.tx, o.ty end
			Teleport({ Id = o.id, OffsetX = o.x, OffsetY = o.y })
		end
	end
end

local function show(u, key, name, from)
	local x = A.shown[u.ObjectId]
	if not x or x.u ~= u then x = { u = u, key = key, map = MP_Sync.mapName, on = {} } A.shown[u.ObjectId] = x end
	x.on[name] = x.on[name] or {}
	x.on[name][from] = true
end
function A.receiveEffect(from, m)
	local g = friend(from, m)
	if not g or type(m.n) ~= "string" then return end
	local args = unpackArgs(m)
	args.Name, args.DestinationId = m.n, g.id
	local r = MP_Sync.room
	local boss = m.ck and not m.k and r.combatUnits and r.combatUnits[m.ck] or nil
	if m.s and (m.k or m.ck) then
		local u = boss or m.k and r.byKey and r.byKey[m.k]
		for id, x in pairs(A.shown) do
			if (x.u == u or x.key == (m.k or m.ck)) and x.on[m.n] then
				x.on[m.n][from] = nil
				if next(x.on[m.n]) == nil then unshow(id, m.n, m.pc) end
			end
		end
		return
	end
	if A.WORN[m.n] and not m.k and not m.ck and not m.x then
		g.worn = g.worn or {}
		if not m.s and g.worn[m.n] then return end -- has it already
		g.worn[m.n] = not m.s or nil
	end
	if m.s then
		if g.roomFx then g.roomFx[m.n]=nil end
		args.PreventChain = m.pc or nil
		if A.windupOf(m.n) then
			g.windups = nil
			A.replay(A.endWindup, g, m.n)
			return
		end
		A.replay(StopAnimation, args)
		return
	end
	if m.k then
		local u = MP_Sync.room.byKey and MP_Sync.room.byKey[m.k]
		if type(u) ~= "table" or u.IsDead then return end
		local id = tostring(m.k) .. "|" .. m.n
		if A.recent[id] and now() - A.recent[id] < 0.35 then return end
		A.recent[id] = now()
		args.DestinationId = u.ObjectId
		show(u, m.k, m.n, from)
	elseif type(boss) == "table" and not boss.IsDead then
		args.DestinationId = boss.ObjectId
		show(boss, m.ck, m.n, from)
	elseif type(m.x) == "number" and type(m.y) == "number" then
		local spot = SpawnObstacle({ Name = "InvisibleTarget", LocationX = m.x, LocationY = m.y, Group = "Scripting" })
		if not spot then return end
		args.DestinationId = spot
		A.spots = A.spots or {}
        A.spots[spot] = m.n
        A.trash[#A.trash + 1] = { t = now() + 6, run = function()
            if A.spots[spot] then A.clearSpot(spot) end
        end }
    else
        g.roomFx=g.roomFx or {}
        g.roomFx[m.n]=true
        if A.windupOf(m.n) then g.windups = g.windups or {} g.windups[m.n] = true end
	end
	A.replay(CreateAnimation, args)
end

local BODY = { Flash = "Id", SetAlpha = "Id", SetColor = "Id", Shake = "Id" }
function A.receiveBody(from, m)
	local g = friend(from, m)
	local fn = g and BODY[m.b] and game[m.b]
	if type(fn) ~= "function" then return end
	local args = unpackArgs(m)
	args.Id = g.id
	if m.b == "SetAlpha" then g.fadedAt = (args.Fraction or 1) < 1 and now() or nil end
	A.replay(fn, args)
end

-- Each friend's model as they last described it, for every body made for them.
A.wardrobe = {}
-- An outfit from another mod (its textures are named "author-Mod/...") needs that
-- mod's files. Without them the friend stood there as a black shape, so the usual
-- dress is shown instead. The same goes for colours mixed by hand: they are only
-- on that friend's own disk, under a name that means something else here.
function A.hasLook(v)
	local pack = v:match("^([%w_]+%-[%w_]+)/")
	if not pack then return true end
	if v:match("Custom/custom$") then return false end
	for guid, m in pairs(rom and rom.mods or {}) do
		if type(guid) == "string" and pack:sub(1, #guid) == guid and guid:find("-", 1, true) then
			local set = type(m) == "table" and rawget(m, "config")
			return not (type(set) == "table" and set.enabled == false)
		end
	end
	return false
end
local function wear(g, m)
	local v = m.v
	if m.p == "GrannyTexture" and not A.hasLook(v) then
		if not A.toldLook then A.toldLook = true MP_Sync.logLine("A friend wears " .. v:sub(1, 60) .. ", which isn't installed here: shown in the usual dress") end
		v = ""
	end
	if m.p == "GrannyModel" and (v == "Default" or m.x and not A.hasLook("zerp-MelSkin/")) then v = "Melinoe_Mesh" end
	A.replay(SetThingProperty, { Property = m.p, Value = v, OriginalAttachmentModel = m.o, AttachmentMeshName = m.am, DestinationId = g.id })
	if m.p ~= "GrannyModel" or g.model == v then return end
	-- the new shape stands in its own way before anything is drawn
	g.model, g.shape = v, A.shapes()[v]
	g.anim, g.animAt = "idle", now()
	play(g, A.steps(g, "idle"))
end

function A.receiveLook(from, m)
	if type(m.p) ~= "string" or not m.p:match("^Granny") or type(m.v) ~= "string" then return end
	local w = A.wardrobe[from] or {}
	A.wardrobe[from] = w
	local key = m.p .. "|" .. tostring(m.o or m.am or "")
	local same = w[key] and w[key].v == m.v
	w[key] = m
	local g = MP_Sync.ghosts[from]
	if g and not same then wear(g, m) end
end

function A.dress(slot, g)
	for _, m in pairs(A.wardrobe[slot] or {}) do wear(g, m) end
end

function A.forget(slot)
	A.wardrobe[slot] = nil
	A.glowOf[slot] = nil
end

function A.receiveArt(from, m)
	A.glowOf[from] = type(m.gl) == "string" and (m.gl == "Medea" or m.gl == "Anubis") and m.gl or nil
	if type(m.l) ~= "string" or not LoadPackages then return end
	for name in m.l:gmatch("[^,]+") do
		if name:match("^[%w_]+$") and not A.loaded[name] then
			A.loaded[name] = true
			pcall(LoadPackages, { Name = name, IgnoreAssert = true })
		end
	end
end

-- Is this hit one of those shots?
function A.isGhostHit(args)
	if type(args) ~= "table" or args.AttackerId == nil then return false end
	for _, g in pairs(MP_Sync.ghosts) do
		if g.id == args.AttackerId then return true end
	end
	for _, b in pairs(MP_Pet and MP_Pet.bodies or {}) do
		if b.id == args.AttackerId then return true end
	end
	for _, b in pairs(MP_Raised and MP_Raised.bodies or {}) do
		if b.id == args.AttackerId then return true end
	end
	return false
end

-- Each step for a friend's body: r is what they last sent.
function A.pose(g, r, moving, t)
	local an = LOCOMOTION[r.an] and r.an or r.an == "act" and "act" or "idle"
	if r.sc ~= g.sc then
		g.sc = r.sc
		pcall(SetScale, { Id = g.id, Fraction = (tonumber(r.sc) or 1) * (MP_Sync.GHOST_SCALE or 1), Duration = 0.2 })
	end
	if r.wp and r.wp ~= g.wp then
		g.wp = r.wp
		if r.wp ~= "none" then g.hand = r.wp end
		A.load(r.wp)
		if g.anim ~= "act" then g.anim = nil end
	end
	if r.sf ~= g.sprint then
		A.replay(function()
			if g.sprint then StopAnimation({ Name = g.sprint, DestinationId = g.id }) end
			g.sprint = r.sf
			if r.sf and config.ShowOtherShots ~= false then CreateAnimation({ Name = r.sf, DestinationId = g.id }) end
		end)
	end
	-- a fade whose end got lost must not leave them invisible
	if g.fadedAt and t - g.fadedAt > 6 then
		g.fadedAt = nil
		pcall(SetAlpha, { Id = g.id, Fraction = 1, Duration = 0.2 })
	end
	if an == "act" then return end -- its animation came on its own
	if an == "idle" then
		if moving then return end -- finish the glide before standing
		if g.anim == "idle" then return end
		if g.anim == "act" then
			-- the action's own ending leads back to standing
			g.anim = "idle"
			return
		end
		local was = g.anim
		g.anim, g.animAt = "idle", t
		play(g, (was == "run" or was == "sprint") and A.steps(g, "stop") or not g.shape and r.lg or A.steps(g, "idle"))
	elseif an ~= g.anim or (an == "dash" and t - (g.animAt or 0) > 0.35) then
		if g.anim == "act" and t - (g.animAt or 0) < 0.12 then return end
		g.anim, g.animAt = an, t
		play(g, not g.shape and r.lg or A.steps(g, an))
	end
end

function A.install(hook)
	-- The engine keeps the Lua thread that registers a handler without holding
	-- on to it, so this one must never be collected.
	A.keep = coroutine.running()
	local ok, done = pcall(A.mend)
	A.mended = ok and done
	MP_Sync.logLine("engine: shots of friends " .. (A.mended and "made safe" or "not drawn (" .. tostring(ok and "no match" or done) .. ")"))
	local function after(name, fn)
		if type(game[name]) ~= "function" then return end
		hook(name, function(base, args, ...)
			local res = table.pack(base(args, ...))
			MP_Sync.guard("mirror " .. name, fn, args)
			return table.unpack(res, 1, res.n)
		end)
	end
	if type(game.SetAnimation) == "function" then
		hook("SetAnimation", function(base, args, ...)
			if not A.replaying then MP_Sync.guard("scriptedAnim", A.scripted, args) end
			return base(args, ...)
		end)
	end
	if type(game.SpawnObstacle) == "function" then
		hook("SpawnObstacle", function(base, args, ...)
			local id = base(args, ...)
			MP_Sync.guard("dropped", A.dropped, args, id)
			return id
		end)
	end
	after("CreateAnimation", A.effect)
	after("StopAnimation", function(args) A.effect(args, true) end)
	after("SetThingProperty", A.look)
	after("AddOutline", function(args) A.outline(args) end)
	after("RemoveOutline", function(args) A.outline(args, true) end)
	after("SwapAnimation", function(args)
		if A.replaying or type(args) ~= "table" or not named(args.Name) then return end
		if args.Reverse then A.swaps[args.Name] = nil else A.swaps[args.Name] = args.DestinationName end
	end)
	-- Circe's gifts and some hexes change her size; it goes along with her place
	after("SetScale", function(args)
		local h = hero()
		if A.replaying or type(args) ~= "table" or not h or (args.Id or args.DestinationId) ~= h.ObjectId then return end
		local f = tonumber(args.Fraction)
		A.scale = f and f > 0.1 and f < 6 and math.abs(f - 1) > 0.01 and math.floor(f * 100 + 0.5) / 100 or nil
	end)
	for name in pairs(BODY) do after(name, function(args) A.body(name, args) end) end
	if type(game.CreateProjectileFromUnit) == "function" then hook("CreateProjectileFromUnit", A.making) end
	-- The game's own handler calls the functions listed here for each shot, so
	-- this needs no handler of its own in the engine.
	game.MP_ShotMade = function(args) MP_Sync.guard("shotMade", A.made, args) end
	if type(OnWeaponCharging) == "function" then
		OnWeaponCharging({ function(args) MP_Sync.guard("charging", A.charging, args) end })
	end
	if type(OnWeaponTriggerRelease) == "function" then
		OnWeaponTriggerRelease({ function(args) MP_Sync.guard("released", A.released, args) end })
	end
	if type(OnRamWeaponComplete) == "function" then
		OnRamWeaponComplete({ "WeaponSkullImpulse", function() MP_Sync.guard("rideEnds", A.ended, "WeaponSkullImpulse", "FireEndGraphic") end })
	end
	if type(OnWeaponChargeCanceled) == "function" then
		OnWeaponChargeCanceled({ function(args) MP_Sync.guard("chargeCancel", A.cancelled, args) end })
	end
end

-- Keeps MP_ShotMade on that list (the game rebuilds it when a boon changes).
local entry = { Name = "MP_ShotMade" }
function A.listen(on)
	local h = hero()
	local cache = h and h.HeroTraitValuesCache
	if type(cache) ~= "table" then return end
	local list = cache.OnProjectileCreationFunction
	if type(list) ~= "table" then
		if not on then return end
		list = {}
		cache.OnProjectileCreationFunction = list
	end
	for i = #list, 1, -1 do
		if type(list[i]) == "table" and list[i].Name == "MP_ShotMade" then
			if on then return end
			table.remove(list, i)
		end
	end
	if on then list[#list + 1] = entry end
end
return A
