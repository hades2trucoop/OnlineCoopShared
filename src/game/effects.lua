-- Weak, Daze, Freeze and the stagger of a hit on an enemy hold for the whole party.
--
-- They are applied again in each friend's game, by the game's own effect code,
-- so boss resistance and the like stay as they are. Effects that deal damage
-- (Scorch, Blitz, Hitch, Froth) belong to the player who caused them: their damage is
-- shared as damage, and a second copy would count it twice.
local E = {}
MP_Effects = E

local net = MP_Net
local clock = (rom.socket or require("socket")).gettime
local function S() return MP_Sync end
local function L() return MP_Sync.own end
local GROUPS = { Weak = true, Blind = true, Root = true, Chill = true }
-- Curses that only make an enemy take more damage, and the hex that turns it
-- into a sheep. None of them hurts by itself.
local PLAIN = { PolymorphTag = true, PolymorphDamageTaken = true, DelayedKnockbackEffect = true, MoonBeamVulnerability = true }

-- The short stagger of a hit. Without it an enemy reeled only on the screen of
-- the player who hit it and went on with its attack in everyone else's game.
-- The hit already passed armor and resistance where it landed.
local STAGGER = { OnHitStun = true, OnHitStunHeavy = true, OnSprintHitStun = true, OnHitStunAxeBlock = true }
local function staggers(name, victim)
	return STAGGER[name] and EffectData[name] ~= nil and not victim.IsBoss and (tonumber(victim.HealthBuffer) or 0) <= 0
end

function E.canShare(name)
	local d = type(name) == "string" and EffectData[name]
	if d and PLAIN[name] then return type(d.EffectData or d.DataProperties) == "table" end
	return d and GROUPS[d.EffectGroup or d.DisplaySuffix] and type(d.EffectData) == "table" and not d.EffectData.Amount
		and (d.EffectData.Type == nil or d.EffectData.Type == "DAMAGE_OUTPUT") and true or false
end

-- Local EffectApply on an enemy: tell the others.
function E.applied(victim, args)
	if config.ShareEffects == false or type(victim) ~= "table" or type(args) ~= "table" or not victim.MPReg
		or not S().route.runId or not net.isActive() or not (E.canShare(args.EffectName) or staggers(args.EffectName, victim)) then return end
	local room = L().roomOf(victim)
	if not room or not L().alive(victim) then return end
	local t = clock()
	local from = victim.MPFxIn and victim.MPFxIn[args.EffectName]
	if from and t - from < (STAGGER[args.EffectName] and 0.15 or 1.5) then return end -- a friend's, just applied here
	local a = args.AttackerTable
	if a ~= nil and a ~= CurrentRun.Hero then return end
	if MP_Avatar.isGhostHit(args) then return end
	victim.MPFxOut = victim.MPFxOut or {}
	if t - (victim.MPFxOut[args.EffectName] or 0) < (STAGGER[args.EffectName] and 0.2 or 1) then return end
	victim.MPFxOut[args.EffectName] = t
	L().send({ e = "effect", rk = room.key, l = L().lidOf(room, victim), sk = victim.MPSpawnKey, n = victim.Name, fx = args.EffectName,
		du = tonumber(args.Duration), mo = tonumber(args.Modifier) })
end

function E.receive(_, m)
	if config.ShareEffects == false or not (E.canShare(m.fx) or STAGGER[m.fx]) then return end
	local room = S().room
	if m.rk ~= room.key or not L().inRun() then return end
	local u = room.byLid[m.l] or (m.sk and room.byKey[m.sk])
	if not u or u.Name ~= m.n or not L().alive(u) or not u.ActivationFinished then return end
	if ActiveEnemies and ActiveEnemies[u.ObjectId] ~= u then return end
	if S().bossWaits(u) then return end
	local data = {}
	if STAGGER[m.fx] then
		if not staggers(m.fx, u) then return end
		local plain = type(EffectData.StunEffect) == "table" and EffectData.StunEffect.EffectData
		for k, v in pairs(type(plain) == "table" and plain or {}) do data[k] = v end
		data.DeepInheritance = nil
		data.Active, data.DisableMove, data.DisableRotate = true, true, true
		data.DisableAttack = m.fx ~= "OnSprintHitStun"
		data.Duration = m.du and m.du > 0 and math.min(m.du, 1.5) or 0.3
	else
		if m.fx == "PolymorphTag" then
			if u.IsBoss or u.ImmuneToPolymorph or u.IsPolymorphed or u.SkipModifiers then return end
			-- (that friend's hex: this player's own goes on charging)
			local map = SessionMapState
			if type(map) == "table" and type(map.PolymorphIgnores) == "table" then map.PolymorphIgnores[u.ObjectId] = true end
		end
		for k, v in pairs(EffectData[m.fx].EffectData or EffectData[m.fx].DataProperties) do data[k] = v end
		if m.du and m.du > 0 and m.du <= 30 then data.Duration = m.du end
	end
	if m.mo and data.Modifier and m.mo > 0 and m.mo < 10 then data.Modifier = m.mo end
	u.MPFxIn = u.MPFxIn or {}
	u.MPFxIn[m.fx] = clock()
	ApplyEffect({ DestinationId = u.ObjectId, Id = CurrentRun.Hero.ObjectId, EffectName = m.fx, DataProperties = data })
end

-- Share curse categories only during the native damage calculation. Never
-- install another hero's damaging effect, its timers or its on-hit callbacks.
local GLOWS = { { "B", "BurnEffect" }, { "Z", "DamageEchoEffect" },
    { "H", "DamageShareEffect" }, { "F", "AmplifyKnockbackEffect" },
    { "R", "AresStatus" }, { "M", "ArtemisBoonHuntersMark" }, { "K", "RavenFamiliarMark" }, { "S", "HadesSweepEffect" },
    -- standing in somebody's cast; its hands are drawn with the cast
    { "C", "ImpactSlow", quiet = true, keep = 0.25 } }
local CODES = {}
for _, g in ipairs(GLOWS) do CODES[g[1]] = true end
local function glowCode(u)
    local code = ""
    local on = type(u.ActiveEffects) == "table" and u.ActiveEffects or {}
    for _, g in ipairs(GLOWS) do
        local there = on[g[2]] and on[g[2]] ~= 0
        if g.keep then
            -- (put on again five times a second)
            u.MPKeep = u.MPKeep or {}
            if clock() - (u.MPHeld or 0) < 0.5 then there = false end -- a friend's cast, not this player's
            if there then u.MPKeep[g[1]] = clock() elseif clock() - (u.MPKeep[g[1]] or 0) < g.keep then there = true end
        end
        if there then code = code .. g[1] end
    end
    return code
end
local function active(x, t, u)
    return t - x.t < 3 and x.phase == u.CurrentPhase
end
function E.partyCurses(u, t)
    if config.ShareEffects == false or not u or not u.MPGlowIn or not net.isActive()
        or not S().route.runId or u.MPReg ~= S().room.key or u.IsDead then return end
    local union
    for _, x in pairs(u.MPGlowIn) do
        if active(x, t, u) then
            for _, g in ipairs(GLOWS) do
                local d = EffectData[g[2]]
                if d and d.EffectData and d.EffectData.IsVulnerabilityEffect and x.code:find(g[1], 1, true) then
                    local category = d.SharedVulnerabilityCategory or d.DisplaySuffix or g[2]
                    if not union then
                        union = {}
                        for k,v in pairs(u.VulnerabilityEffects or {}) do union[k] = v end
                    end
                    union[category] = true
                end
            end
        end
    end
    return union
end
-- What the friends' curses are called here: some boons ask for one by name
-- (Zeus against Froth, Ares against wounds, a crit against a hunter's mark).
function E.partyNames(u, t)
    if config.ShareEffects == false or not u.MPGlowIn or not net.isActive() or not S().route.runId or u.MPReg ~= S().room.key or u.IsDead then return end
    local names
    for _, x in pairs(u.MPGlowIn) do
        if active(x, t, u) then
            for _, g in ipairs(GLOWS) do
                if EffectData[g[2]] and x.code:find(g[1], 1, true) and not (u.ActiveEffects or {})[g[2]] then
                    if not names then
                        names = {}
                        for k, v in pairs(u.ActiveEffects or {}) do names[k] = v end
                    end
                    names[g[2]] = 1
                end
            end
        end
    end
    return names
end
function E.partyDamage(base, attacker, victim, ...)
    if type(victim) ~= "table" or not victim.MPGlowIn or not CurrentRun or attacker ~= CurrentRun.Hero
        or S().applyingRemote then return base(attacker, victim, ...) end
    local t = clock()
    local union, names = E.partyCurses(victim, t), E.partyNames(victim, t)
    if not union and not names then return base(attacker, victim, ...) end
    local previous, before = victim.VulnerabilityEffects, victim.ActiveEffects
    if union then victim.VulnerabilityEffects = union end
    if names then victim.ActiveEffects = names end
    local results = table.pack(pcall(base, attacker, victim, ...))
    victim.VulnerabilityEffects, victim.ActiveEffects = previous, before
    if not results[1] then error(results[2], 0) end
    return table.unpack(results, 2, results.n)
end
-- Hitch, Blitz and Froth wait for hits on the enemy they are on. A friend's hit
-- counts as well, unless that friend has the same curse there and feeds it
-- himself. With several owners the first in the lobby does it, so one hit never
-- pays twice; and damage that such a curse deals feeds none (m.ps).
local function mineToFeed(u, from, letter, t)
    for slot, x in pairs(u.MPGlowIn or {}) do
        if (slot == from or slot < net.mySlot) and active(x, t, u) and x.code:find(letter, 1, true) then return false end
    end
    return true
end
function E.fedBy(u, from, amount)
    if config.ShareEffects == false or type(amount) ~= "number" or amount <= 0 or not L().alive(u) or type(u.ActiveEffects) ~= "table" then return end
    local t, on = clock(), u.ActiveEffects
    local hit = { DamageAmount = amount, SourceProjectile = "OnlineCoopFriend", ImpactAngle = 0 }
    if on.DamageShareEffect and ProcessDamageShare and mineToFeed(u, from, "H", t) then thread(ProcessDamageShare, u, hit) end
    if on.DamageEchoEffect and DamageEchoProcess and mineToFeed(u, from, "Z", t) then DamageEchoProcess(u, hit) end
    if on.AmplifyKnockbackEffect and CheckPoseidonFont and mineToFeed(u, from, "F", t) then CheckPoseidonFont(u, hit) end
end
-- Does this damage come from such a curse itself?
function E.isEcho(args)
    if type(args) ~= "table" then return false end
    return args.PureDamage and true or args.EffectName == "DamageShareEffect" or args.SourceProjectile == "PoseidonEffectFont" or args.SourceProjectile == "ZeusEchoStrike" or false
end
local function glowShow(u, t)
	local own = glowCode(u)
	u.MPGlowOn = u.MPGlowOn or {}
	for _, g in ipairs(GLOWS) do
		local want = false
		for _, x in pairs(u.MPGlowIn or {}) do
			if active(x, t, u) and x.code:find(g[1], 1, true) then want = true end
		end
		local d = EffectData[g[2]] or {}
		if own:find(g[1], 1, true) then u.MPGlowOn[g[1]] = nil
        elseif want and not u.MPGlowOn[g[1]] then
			u.MPGlowOn[g[1]] = true
			local name = d.Vfx or d.InflictedVfx
			if name and not g.quiet and not own:find(g[1], 1, true) then
				-- (where the game itself puts it on this enemy: on Typhon out of sight)
				CreateAnimation({ Name = name, DestinationId = u.ObjectId, OffsetZ = d.Vfx and u.EffectVfxOffsetZ or nil, Scale = d.Vfx and u.EffectVfxScale or nil })
			end
		elseif not want and u.MPGlowOn[g[1]] then
			u.MPGlowOn[g[1]] = nil
			if d.Vfx and not g.quiet and not own:find(g[1], 1, true) then
				StopAnimation({ Name = d.Vfx, DestinationId = u.ObjectId, PreventChain = d.StopVfxesPreventChain and true or nil })
			end
		end
	end
end
-- The hands of a cast hold an enemy only in the game of the player who cast it.
-- The host's went on, and with it everyone's copy walked out of the ring. So it
-- is held here too, by the game's own effect, for as long as it is there.
local HANDS = { "ImpactSlow", "ImpactGrip" }
local function hold(u, t)
	local held = false
	for _, x in pairs(u.MPGlowIn) do
		if t - x.t < 1.4 and active(x, t, u) and x.code:find("C", 1, true) then held = true end
	end
	if not held then return end
	-- (this player's own ring holds it already)
	if t - (u.MPHeld or 0) >= 0.5 and (u.ActiveEffects or {}).ImpactSlow then return end
	u.MPHeld = t
	for _, name in ipairs(HANDS) do
		local d = EffectData[name] and (EffectData[name].DataProperties or EffectData[name].EffectData)
		if d then
			local data = {}
			for k, v in pairs(d) do data[k] = v end
			data.Duration = 0.3
			ApplyEffect({ DestinationId = u.ObjectId, Id = CurrentRun.Hero.ObjectId, EffectName = name, DataProperties = data })
		end
	end
end
function E.glowTick(t)
	local room = S().room
	if config.ShareEffects == false or not net.isActive() or not S().route.runId or not room.key or t < (E.nextGlow or 0) then return end
	E.nextGlow = t + 0.12
	for _, u in ipairs(room.units or {}) do
		if u.MPReg == room.key and L().alive(u) and u.ActivationFinished then
			local code = glowCode(u)
			if code ~= (u.MPGlow or "") or code ~= "" and t - (u.MPGlowAt or 0) > 1 then
				u.MPGlow, u.MPGlowAt = code, t
				u.MPGlowSeq = (u.MPGlowSeq or 0) + 1
                L().send({ e = "glow", seq = u.MPGlowSeq, ph = u.CurrentPhase, rk = room.key, l = L().lidOf(room, u), sk = u.MPSpawnKey, n = u.Name, g = code })
			end
			if u.MPGlowIn then glowShow(u, t) hold(u, t) end
		elseif u.MPGlowOn and next(u.MPGlowOn) and u.IsDead then
			-- the game takes off its own effects as an enemy dies, but doesn't know of these
			for _, g in ipairs(GLOWS) do
				local d = EffectData[g[2]] or {}
				if u.MPGlowOn[g[1]] and d.Vfx and not g.quiet then StopAnimation({ Name = d.Vfx, DestinationId = u.ObjectId, IncludeCreatedAnimations = true, PreventChain = true }) end
			end
			u.MPGlowOn, u.MPGlowIn = nil, nil
		end
	end
end
function E.receiveGlow(from, m)
	local room = S().room
	if config.ShareEffects == false or m.rk ~= room.key or type(m.g) ~= "string" or #m.g > #GLOWS then return end
	for c in m.g:gmatch(".") do if not CODES[c] then return end end
	local u = room.byLid[m.l] or (m.sk and room.byKey[m.sk])
	if not u or u.Name ~= m.n or not L().alive(u) then return end
	u.MPGlowIn = u.MPGlowIn or {}
	if u.MPReg ~= room.key or (m.ph and m.ph ~= u.CurrentPhase) or (m.sk and u.MPSpawnKey and m.sk ~= u.MPSpawnKey) then return end
    local old = u.MPGlowIn[from]
    if m.seq ~= nil and (type(m.seq) ~= "number" or m.seq < 1 or m.seq % 1 ~= 0) then return end
    if old and old.seq and m.seq and old.seq >= m.seq and clock() - old.t < 3 then return end
    u.MPGlowIn[from] = { code = m.g, t = clock(), seq = m.seq, phase = u.CurrentPhase }
end

-- ------------------------------------------------- the room's own weapons
--
-- Steam pipes, barrels, falling trees and thorn trees stand in every game's
-- room and used to be hit in one of them only: they burst for the player who
-- hit them. A hit on one is passed on, and so is a lit fuse. Things from the
-- room's map have the same id in every game.
local FIRST_NEW = 1000000
local function shared()
	return net.isActive() and S().route.runId and L().inRun() and MP_Sync.room.key and config.ShareEnemyDamage ~= false
end
local function nameOf(u)
	if u.MPTrap then return "t" .. u.MPTrap end
	if u.MPSpawnKey then return "k" .. u.MPSpawnKey end
	if type(u.ObjectId) == "number" and u.ObjectId > 0 and u.ObjectId < FIRST_NEW then return "i" .. string.format("%d", u.ObjectId) end
end
local function byName(k, n)
	if type(k) ~= "string" or type(n) ~= "string" then return end
	local room, u = MP_Sync.room, nil
	local kind, rest = k:sub(1, 1), k:sub(2)
	if kind == "t" then u = room.traps and room.traps[rest]
	elseif kind == "k" then u = room.byKey and room.byKey[rest]
	elseif kind == "i" then u = ActiveEnemies and ActiveEnemies[tonumber(rest) or -1] end
	if type(u) == "table" and u.Name == n and not u.IsDead then return u end
end

function E.isFixture(u)
	return type(u) == "table" and not u.MPReg and type(u.ObjectId) == "number" and u.ObjectId < FIRST_NEW and EnemyData and EnemyData[u.Name]
		and (u.HealthTicks ~= nil or u.OnDamagedFunctionName ~= nil or u.OnDamagedFunctionNames ~= nil) or false
end

-- This player hit one. What enemies hit, their copies hit in every game.
function E.hitFixture(u, args)
	if args.MPFix or not shared() or not E.isFixture(u) or u.IsDead or args.AttackerTable ~= CurrentRun.Hero or args.EffectName then return end
	args.MPFix = true
	-- a heavy weapon counts for several hits (a thorn tree falls after thirty)
	local hits = type(args.AttackerWeaponData) == "table" and tonumber(args.AttackerWeaponData.ImpactReactionHitsOverride) or nil
	net.sendEvent({ e = "fix", rk = MP_Sync.room.key, k = nameOf(u), n = u.Name, p = args.SourceProjectile, h = hits,
		a = tonumber(args.ImpactAngle) and math.floor(args.ImpactAngle) or nil })
end

function E.receiveFix(_, m)
	if not shared() or m.rk ~= MP_Sync.room.key then return end
	local u = byName(m.k, m.n)
	if not u or not E.isFixture(u) then return end
	local args = { SourceProjectile = type(m.p) == "string" and m.p or nil, ImpactAngle = tonumber(m.a) or 0, AttackerTable = CurrentRun.Hero, DamageAmount = 1, MPFix = true }
	if type(m.h) == "number" and m.h >= 0 and m.h <= 30 then args.AttackerWeaponData = { ImpactReactionHitsOverride = m.h } end
	if u.OnHitShake and Shake then Shake({ Id = u.ObjectId, Distance = u.OnHitShake.Distance, Speed = u.OnHitShake.Speed, Duration = u.OnHitShake.Duration }) end
	if (u.HealthTicks or 0) > 0 then
		-- the way Damage does it (CombatLogic.lua:1652, 1432-1460)
		ProcessHealthBuffer(u, args)
		if u.HealthTicks <= 0 then
			if u.ActivateFuseOnDeath then thread(ActivateFuse, u) else thread(Kill, u, args) end
			return
		end
	end
	if u.OnDamagedFunctionName then thread(CallFunctionName, u.OnDamagedFunctionName, u, CurrentRun.Hero, args) end
	for _, name in pairs(u.OnDamagedFunctionNames or {}) do
		if type(name) == "string" then thread(CallFunctionName, name, u, CurrentRun.Hero, args) end
	end
end

local TRAPS = { BloodMine = true, LovesickHeart = true, LovesickHeart_Elite = true, GunBombUnit = true }
function E.fuse(u)
	if type(u) ~= "table" or u.FuseActivated or u.IsDead or u.MPFuse or not shared() then return end
	-- one that landed right at someone's feet isn't paired with the host's yet
	if TRAPS[u.Name] and not u.MPTrap and not net.isHost() then u.MPFuseDue = true return end
	local k = nameOf(u)
	if k then net.sendEvent({ e = "fuse", rk = MP_Sync.room.key, k = k, n = u.Name }) end
end

function E.receiveFuse(_, m)
	if not shared() or m.rk ~= MP_Sync.room.key or not ActivateFuse then return end
	local u = byName(m.k, m.n)
	if not u and TRAPS[m.n] and not net.isHost() and type(m.k) == "string" and #m.k < 20 then
		local room = MP_Sync.room
		room.fuseDue = room.fuseDue or {}
		room.fuseDue[m.k] = clock()
	end
	if not u or u.FuseActivated or u.MPFuse then return end
	if TRAPS[u.Name] and not u.AIThreadName then
		local room = MP_Sync.room
		room.fuseDue = room.fuseDue or {}
		room.fuseDue[m.k] = clock()
		E.lightDue(room, u)
		return
	end
	u.MPFuse = true
	thread(function() ActivateFuse(u) u.MPFuse = nil end)
end

-- Mines and hearts that land from a throw. The game picks how fast each one
-- flies, so they came down somewhere else in every game. The host's places count.
local TRAP_WAIT = 1.2
local function keepTrap(room, u, k, x, y)
	u.MPTrap = k
	room.traps = room.traps or {}
	room.traps[k] = u
	local p = x and GetLocation({ Id = u.ObjectId })
	if p and p.X and (math.abs(p.X - x) > 8 or math.abs(p.Y - y) > 8) then Teleport({ Id = u.ObjectId, OffsetX = x, OffsetY = y }) end
end
function E.trap(u)
	if type(u) ~= "table" or not TRAPS[u.Name] or u.MPTrap or not shared() then return end
	local p = GetLocation({ Id = u.ObjectId })
	if not p or not p.X then return end
	local room = MP_Sync.room
	if net.isHost() then
		room.trapN = (room.trapN or 0) + 1
		local k = tostring(room.trapN)
		keepTrap(room, u, k)
		net.sendEvent({ e = "trap", rk = room.key, k = k, n = u.Name, x = math.floor(p.X + 0.5), y = math.floor(p.Y + 0.5) })
		return
	end
	room.trapMine = room.trapMine or {}
	table.insert(room.trapMine, { u = u, x = p.X, y = p.Y, t = clock() })
	E.matchTraps(room)
end
function E.receiveTrap(from, m)
	local room = MP_Sync.room
	if from ~= 1 or net.isHost() or not shared() or m.rk ~= room.key or not TRAPS[m.n] or type(m.k) ~= "string" or #m.k > 8
		or type(m.x) ~= "number" or type(m.y) ~= "number" or not (math.abs(m.x) < 100000 and math.abs(m.y) < 100000) then return end
	room.trapTheirs = room.trapTheirs or {}
	if #room.trapTheirs >= 60 or room.traps and room.traps[m.k] then return end
	for _, pending in ipairs(room.trapTheirs) do if pending.k == m.k then return end end
	table.insert(room.trapTheirs, { k = m.k, n = m.n, x = m.x, y = m.y, t = clock() })
	E.matchTraps(room)
end
-- The fuse was lit before the trap was paired. It is still being set up at this
-- moment, and the game can't light it before that is done.
function E.lightDue(room, u)
	local k = nameOf(u)
	local at = k and room.fuseDue and room.fuseDue[k]
	if not at or clock() - at > 3 then return end
	room.fuseDue[k] = nil
	thread(function()
		for _ = 1, 150 do
			if MP_Sync.room ~= room or u.IsDead or u.FuseActivated or clock()-at>3 or byName(k,u.Name)~=u then return end
			if u.AIThreadName then break end
			wait(0.02)
		end
		if u.AIThreadName and MP_Sync.room == room then E.receiveFuse(1, { rk = room.key, k = k, n = u.Name }) end
	end)
end
function E.matchTraps(room)
	local mine, theirs = room.trapMine or {}, room.trapTheirs or {}
	for i = #theirs, 1, -1 do
		local h, best, bestD = theirs[i], nil, 450 * 450
		for j, x in ipairs(mine) do
			local d = x.u.Name == h.n and (x.x - h.x) ^ 2 + (x.y - h.y) ^ 2
			if d and d < bestD then best, bestD = j, d end
		end
		if best then
			local x = table.remove(mine, best)
			table.remove(theirs, i)
			local lit = x.u.MPFuseDue
			if not x.u.IsDead then keepTrap(room, x.u, h.k, h.x, h.y) end
			if lit then
				x.u.MPTrap, x.u.MPFuseDue = h.k, nil
				net.sendEvent({ e = "fuse", rk = room.key, k = nameOf(x.u), n = x.u.Name })
			else
				if not x.u.IsDead then E.lightDue(room, x.u) end
			end
		end
	end
end
function E.tick()
	local room, t = MP_Sync.room, clock()
	if room then S().guard("glowTick", E.glowTick, t) end
	if net.isHost() or not room or not (room.trapMine or room.trapTheirs) then return end
	for i = #(room.trapTheirs or {}), 1, -1 do
		local h = room.trapTheirs[i]
		local lit = room.fuseDue and room.fuseDue["t" .. h.k]
		if t - h.t > TRAP_WAIT or lit and t - lit > 0.15 then
			-- it never landed here
			table.remove(room.trapTheirs, i)
			if shared() and EnemyData[h.n] then
				local spot = SpawnObstacle({ Name = "InvisibleTarget", LocationX = h.x, LocationY = h.y, Group = "Scripting" })
				local u = DeepCopyTable(EnemyData[h.n])
				u.MPTrap = h.k
				u.ObjectId = SpawnUnit({ Name = h.n, Group = "FX_Terrain", DestinationId = spot })
				Destroy({ Id = spot })
				if u.ObjectId and u.ObjectId > 0 then
					keepTrap(room, u, h.k)
					thread(SetupUnit, u, CurrentRun)
					E.lightDue(room, u)
				end
			end
		end
	end
	for i = #(room.trapMine or {}), 1, -1 do
		local x = room.trapMine[i]
		if t - x.t > TRAP_WAIT * 2 then
			-- the host has none there
			table.remove(room.trapMine, i)
			if shared() and not x.u.IsDead and not x.u.FuseActivated and MP_Sync.ghosts[1] then
				x.u.OnDeathFireWeapons = nil
				thread(Kill, x.u, { SkipDeathWeapons = true, BlockRespawns = true })
			end
		end
	end
end

-- Throws whose speed the game rolls for each one (SpeedVariance in the
-- projectile data). The roll is made here, the same in every game.
local VARY = { HecatePolymorph_EMSplit = 500, ScyllaBeltBolt = 25, LamiaSkyCast = 27, LamiaSkyCast_Miniboss = 75, MiasmaLobEdge = 50,
	MiasmaLobClose = 300, CerberusMagmaSplashWithPuddle = 300, SatyrCultistCast = 27, GoldElementalGround = 100, TalosFireLob = 150,
	TyphonEyeCannon = 200, TyphonHeadCannonLobScatter = 250, EliteMiasmaLob = 200, EnemyBombs = 150, LightningAura = 100,
	FireBarrelFireLob = 150, ThornTreeThorn = 200, LavaSplash = 150, BloodMineToss = 150 }
function E.steady(args)
	local by = VARY[args.Name]
	if not by or not shared() then return end
	local u = ActiveEnemies and ActiveEnemies[args.Id]
	if type(u) ~= "table" or u.IsAlly then return end
	local ok, base = pcall(GetBaseDataValue, { Type = "Projectile", Name = args.Name, Property = "Speed" })
	local own = type(args.DataProperties) == "table" and tonumber(args.DataProperties.Speed)
	base = own or ok and tonumber(base)
	if not base or base <= 0 then return end
	local at = (net.isHost() and u.AttackNumber or not net.isHost() and u.RemoteAttack) or 0
	local c = u.MPVary
	if not c or c.at ~= at then c = { at = at } u.MPVary = c end
	c[args.Name] = (c[args.Name] or 0) + 1
	local who = nameOf(u) or u.CombatKey and "c" .. tostring(u.CombatKey) or u.Name
	local h = MP_Sync.hashText(MP_Sync.room.key .. "|" .. who .. "|" .. args.Name .. "|" .. at .. "|" .. c[args.Name])
	local props = {}
	for k, v in pairs(type(args.DataProperties) == "table" and args.DataProperties or {}) do props[k] = v end
	props.Speed, props.SpeedVariance = base + ((h % 2001) / 1000 - 1) * by, 0
	args.DataProperties = props
end

-- Vases, mushrooms, cover: what one player breaks is broken for all, and each
-- finds the gold it held in their own game.
local function plain(r)
	return type(r) == "table" and not r.Weapon and not r.ApplyEffects and not r.FireProjectileData and not r.RequireCollidee and (r.SwapData or r.DestroySelf or r.KillSelf or r.Animation)
end
local function stepOf(r)
	return type(r.SwapData) == "string" and r.SwapData or type(r.Animation) == "string" and r.Animation or "gone"
end
function E.broken(o, reaction)
	if type(o) ~= "table" or not shared() or type(o.ObjectId) ~= "number" or o.ObjectId >= FIRST_NEW or o.ObjectId <= 0 or not ObstacleData or not ObstacleData[o.Name]
		or o.Reacting or not plain(o.ImpactReaction) or (reaction ~= o.ImpactReaction and not (type(reaction) == "table" and reaction.SwapData and reaction.SwapData == o.ImpactReaction.SwapData)) then return end
	local room = MP_Sync.room
	room.broke = room.broke or {}
	-- a pillar crumbles in steps
	local step = stepOf(o.ImpactReaction)
	if room.broke[o.ObjectId] == step then return end
	room.broke[o.ObjectId] = step
	net.sendEvent({ e = "broke", rk = room.key, i = o.ObjectId, n = o.Name, s = step })
end
-- Pots and vases have health and are killed instead.
function E.shattered(o)
	if type(o) ~= "table" or o.GenusName ~= "Breakable" or o.IsDead or not shared() or type(o.ObjectId) ~= "number" or o.ObjectId >= FIRST_NEW or o.ObjectId <= 0 then return end
	local room = MP_Sync.room
	room.broke = room.broke or {}
	if room.broke[o.ObjectId] then return end
	room.broke[o.ObjectId] = true
	net.sendEvent({ e = "broke", rk = room.key, i = o.ObjectId, n = o.Name, pot = true })
end
function E.receiveBroke(_, m)
	local room = MP_Sync.room
	if not shared() or m.rk ~= room.key or type(m.i) ~= "number" or not MapState or not MapState.ActiveObstacles or not DoReaction then return end
	room.broke = room.broke or {}
	-- each step puts another table in its place, which only the engine knows
	local o = E.swapped and E.swapped.map == MapState and E.swapped[m.i] or MapState.ActiveObstacles[m.i]
	if m.pot == true then
		if room.broke[m.i] or type(o) ~= "table" or o.Name ~= m.n or o.GenusName ~= "Breakable" or o.IsDead then return end
		room.broke[m.i] = true
		thread(Kill, o, {})
		return
	end
	if type(m.s) ~= "string" or room.broke[m.i] == m.s or type(o) ~= "table" or o.Name ~= m.n or not plain(o.ImpactReaction) or stepOf(o.ImpactReaction) ~= m.s then return end
	room.broke[m.i] = m.s
	thread(DoReaction, o, o.ImpactReaction, {})
end

-- Cover that grows back does so where and when it does at the host's.
local function hostHere()
	return not net.isHost() and MP_Sync.ghosts[1] ~= nil and shared()
end
function E.regrow(id, room)
	local r = MP_Sync.room
	if r.broke then r.broke[id] = nil end
	if net.isHost() and shared() then net.sendEvent({ e = "cover", rk = r.key, i = id }) end
end
function E.receiveCover(from, m)
	local r, cur = MP_Sync.room, CurrentRun and CurrentRun.CurrentRoom
	if from ~= 1 or net.isHost() or not shared() or m.rk ~= r.key or type(m.i) ~= "number" or not cur or type(cur.RespawningCoverInactiveIds) ~= "table" or not E.coverBase then return end
	for k, id in pairs(cur.RespawningCoverInactiveIds) do
		if id == m.i then
			cur.RespawningCoverInactiveIds[k] = nil
			if CollapseTable then cur.RespawningCoverInactiveIds = CollapseTable(cur.RespawningCoverInactiveIds) end
			if r.broke then r.broke[id] = nil end
			E.coverBase(id, cur)
			return
		end
	end
end

-- Spikes, steam and miasma vents go off when someone comes near (GuardAI,
-- EnemyAILogic.lua:102): only the player who did saw them. Now one that goes
-- off anywhere goes off everywhere, by the game's own wait for it.
function E.spring(u)
	if type(u) ~= "table" or not shared() or u.MPReg or u.IsAlly or type(u.ObjectId) ~= "number" or u.ObjectId >= FIRST_NEW
		or u.AINotifyName ~= "WithinDistanceAny_" .. u.ObjectId then return end
	u.MPSpringing = true
	if clock() - (u.MPSprung or 0) < 0.5 then return true end
	net.sendEvent({ e = "spring", rk = MP_Sync.room.key, k = nameOf(u), n = u.Name })
	return true
end
function E.receiveSpring(_, m)
	if not shared() or m.rk ~= MP_Sync.room.key or not notifyExistingWaiters then return end
	local u = byName(m.k, m.n)
	if not u or u.MPReg then return end
	if u.MPSpringing then
		-- It rests here still: how long is rolled in every game by itself. Ready
		-- again over there means ready again here, or this one was missed.
		local w = WeaponData and WeaponData[u.WeaponName]
		local rest = w and w.AIData and w.AIData.PostAttackAnimation or u.DefaultAIData and u.DefaultAIData.PostAttackAnimation
		if m.again or not rest or u.BodyName ~= rest or not SetThreadWait then return end
		pcall(SetThreadWait, u.AIThreadName, 0.01)
		thread(function()
			for _ = 1, 12 do
				wait(0.02)
				if not u.MPSpringing and u.AINotifyName == "WithinDistanceAny_" .. u.ObjectId then
					m.again = true
					return E.receiveSpring(nil, m)
				end
			end
		end)
		return
	end
	if u.AINotifyName ~= "WithinDistanceAny_" .. u.ObjectId then return end
	u.MPSprung = clock()
	NotifyResultsTable[u.AINotifyName] = u.ObjectId
	if _eventTimeoutRecord then _eventTimeoutRecord[u.AINotifyName] = nil end
	notifyExistingWaiters(u.AINotifyName)
end

-- The Fields' ghost walls puff and shake when something runs into them. An
-- enemy is led here by the host's, so its copy rarely touches one itself.
function E.wall(base, wall, who)
	if not shared() or type(wall) ~= "table" or type(who) ~= "table" or type(wall.ObjectId) ~= "number" then return base(wall, who) end
	local own = who.ObjectId == CurrentRun.Hero.ObjectId
	if not own and who.MPReg and hostHere() then return end
	if (own or who.MPReg and who.MPSpawnKey) and not wall.GhostWallPresentationCooldown and wall.ObjectId < FIRST_NEW then
		net.sendEvent({ e = "bump", rk = MP_Sync.room.key, i = wall.ObjectId, k = not own and who.MPSpawnKey or nil })
	end
	return base(wall, who)
end
function E.receiveBump(from, m)
	local r = MP_Sync.room
	if not shared() or m.rk ~= r.key or type(m.i) ~= "number" or m.i >= FIRST_NEW or not MapState then return end
	local who
	if m.k then who = from == 1 and not net.isHost() and r.byKey and r.byKey[m.k] and r.byKey[m.k].ObjectId
	else who = MP_Sync.ghosts[from] and MP_Sync.ghosts[from].id end
	local wall = MapState.ActiveObstacles and MapState.ActiveObstacles[m.i]
	if not who or not wall or wall.GhostWallPresentationCooldown then return end
	wall.GhostWallPresentationCooldown = true
	Shake({ Id = m.i, Duration = 0.3, Speed = 140, Distance = 3 })
	CreateAnimation({ Name = "GhostWallImpactPuff", DestinationId = m.i, Group = "Standing", Scale = 0.5 })
	CreateAnimation({ Name = "GhostWallImpactFx", DestinationId = who, Group = "FX_Displacement", Scale = 0.5, OffsetY = 60 })
	PlaySound({ Name = "/SFX/GhostEvaporate", ManagerCap = 2 })
	thread(function() wait(0.25) wall.GhostWallPresentationCooldown = false end)
end

-- Brambles lash out at whoever walks into them. A friend's body bumps into
-- nothing here, so nobody else saw it.
local function thorny(u) return type(u) == "table" and type(u.Name) == "string" and u.Name:find("^BrambleTrap") and not u.MPReg and shared() and nameOf(u) end
local function lash(u)
	local r = type(u.CollisionReactions) == "table" and u.CollisionReactions[1]
	return type(r) == "table" and type(r.FireProjectileData) == "table" and r.FireProjectileData
end
function E.lashed(u, d)
	if not thorny(u) or d ~= lash(u) then return end
	local t = clock()
	if t - (u.MPLashed or 0) < 0.35 then return end
	u.MPLashed = t
	net.sendEvent({ e = "lash", rk = MP_Sync.room.key, k = nameOf(u), n = u.Name })
end
function E.receiveLash(_, m)
	if not shared() or m.rk ~= MP_Sync.room.key or not ProcessFireProjecile then return end
	local u = byName(m.k, m.n)
	if not thorny(u) or not lash(u) or clock() - (u.MPLashed or 0) < 0.35 then return end
	u.MPLashed = clock()
	thread(ProcessFireProjecile, u, lash(u))
end

-- Eris' oil: a puddle one player's fire sets alight burns on every screen, and
-- one that is put out goes out on every screen.
local function oil(u) return type(u) == "table" and type(u.Name) == "string" and u.Name:find("^OilPuddle") and shared() and nameOf(u) end
function E.lit(u)
	if not oil(u) or not u.Lit or u.MPLit then return end
	u.MPLit = true
	net.sendEvent({ e = "oil", rk = MP_Sync.room.key, k = nameOf(u), n = u.Name, on = true })
end
function E.doused(u)
	if not oil(u) or u.Lit or not u.MPLit then return end
	u.MPLit = nil
	net.sendEvent({ e = "oil", rk = MP_Sync.room.key, k = nameOf(u), n = u.Name, on = false })
end
function E.receiveOil(_, m)
	if not shared() or m.rk ~= MP_Sync.room.key or type(m.on) ~= "boolean" or not DoAttackerAILoop then return end
	local u = byName(m.k, m.n)
	if not oil(u) or (u.Lit or false) == m.on then return end
	u.MPLit = m.on or nil
	if m.on then
		u.Lit = true
		SetLifeProperty({ Property = "TriggerOnHit", Value = false, DestinationId = u.ObjectId, DataValue = true })
		thread(DoAttackerAILoop, u)
	else
		u.Lit = false
		if DouseFire then DouseFire(u.ObjectId) end
		if u.ProjectileIds and ExpireProjectiles then ExpireProjectiles({ ProjectileIds = u.ProjectileIds }) end
	end
end

-- The covers in Tartarus rise and sink by a clock that started when each game
-- entered the room, and one that somebody stands on stays down. The host's count.
function E.lift(base, o, ...)
	if E.lifting or type(o) ~= "table" or type(o.ObjectId) ~= "number" or not shared() then return base(o, ...) end
	if not net.isHost() then
		if MP_Sync.ghosts[1] then return end
		return base(o, ...)
	end
	local before = o.ToggledOn
	base(o, ...)
	if o.ToggledOn ~= before then net.sendEvent({ e = "lift", rk = MP_Sync.room.key, i = o.ObjectId, on = o.ToggledOn == true }) end
end
function E.receiveLift(from, m)
	local room = MP_Sync.room
	if from ~= 1 or net.isHost() or not shared() or m.rk ~= room.key or type(m.i) ~= "number" or type(m.on) ~= "boolean" or not ToggleCover then return end
	local o = MapState and MapState.ActiveObstacles and MapState.ActiveObstacles[m.i]
	if type(o) ~= "table" then return end
	o.MPLift = m.on
	thread(function()
		-- somebody may still stand there on this screen
		for _ = 1, 12 do
			if room ~= MP_Sync.room or o.MPLift ~= m.on or (o.ToggledOn == true) == m.on then return end
			E.lifting = true
			ToggleCover(o)
			E.lifting = nil
			if (o.ToggledOn == true) == m.on then return end
			wait(0.25)
		end
	end)
end


-- Chronos' elementals mend him with a beam. A copy of the beam mends nobody,
-- so his health ran apart by hundreds: the host's ticks count for all.
function E.mend(base, args)
	local u = type(args) == "table" and args.Victim
	if type(u) ~= "table" or not u.MPReg or not shared() or not (u.CombatKey or u.MPSpawnKey) then return base(args) end
	if hostHere() then return end
	if net.isHost() and tonumber(args.Amount) then
		net.sendEvent({ e = "mend", rk = MP_Sync.room.key, k = u.MPSpawnKey, c = u.CombatKey, n = u.Name, a = args.Amount })
	end
	return base(args)
end
function E.receiveMend(from, m)
	local r = MP_Sync.room
	if from ~= 1 or net.isHost() or not shared() or m.rk ~= r.key or type(m.a) ~= "number" or not (m.a > 0 and m.a <= 5000) then return end
	local u = m.k and r.byKey[m.k] or m.c and r.combatUnits and r.combatUnits[m.c]
	if not u or u.Name ~= m.n or u.IsDead or (u.Health or 0) <= 0 or not E.mendBase then return end
	E.mendBase({ Victim = u, Amount = m.a })
end

E.events = { glow = E.receiveGlow, mend = E.receiveMend, bump = E.receiveBump, oil = E.receiveOil, lash = E.receiveLash, lift = E.receiveLift, spring = E.receiveSpring, broke = E.receiveBroke, cover = E.receiveCover, effect = E.receive, fix = E.receiveFix, fuse = E.receiveFuse, trap = E.receiveTrap }

-- A boss that waits for somebody still in a conversation takes no damage
-- (sync's bossWaits). The curse on such a hit stuck all the same, was drawn on
-- the boss and told to the others. It comes off again before anything of it shows.
function E.held(u, args)
	if type(u) ~= "table" or type(args) ~= "table" or type(args.EffectName) ~= "string" or not u.MPReg then return end
	local name, a = args.EffectName, args.AttackerTable
	if u.MPFxHeld then u.MPFxHeld[name] = nil end
	if a == u or type(a) == "table" and a ~= CurrentRun.Hero and a ~= (MapState and MapState.FamiliarUnit) and not a.IsAlly and not a.Charmed then return end
	if a == nil and not E.canShare(name) then
		-- (the raven's mark names nobody)
		local ours, id, pet = false, args.AttackerId, MapState and MapState.FamiliarUnit
		for _, g in ipairs(GLOWS) do if g[2] == name then ours = true end end
		if id and (id == CurrentRun.Hero.ObjectId or pet and id == pet.ObjectId) then ours = true end
		if not ours then return end
	end
	if u.ActiveEffects and u.ActiveEffects[name] then return end -- on her since before the wait
	if not S().bossWaits(u) then return end
	u.MPFxHeld = u.MPFxHeld or {}
	u.MPFxHeld[name] = true
	if type(ClearEffect) == "function" then ClearEffect({ Id = u.ObjectId, Name = name }) end
	return true
end

function E.install(hook)
	if type(game.EffectClear) == "function" then hook("EffectClear", function(base, u, args, ...)
		-- it was never put on for the game's scripts, so there is nothing to undo
		local name = type(args) == "table" and args.EffectName
		if name and type(u) == "table" and u.MPFxHeld and u.MPFxHeld[name] then u.MPFxHeld[name] = nil return end
		return base(u, args, ...)
	end) end
    for _, name in ipairs({ "CalculateDamageMultipliers", "CalculateCritChance", "CalculateDoubleDamageChance" }) do
        if type(game[name]) == "function" then hook(name, E.partyDamage) end
    end
    if type(game.PolymorphStunClear) == "function" then
        -- a friend's sheep: what this player's own hex would do as it ends, it did not earn
        hook("PolymorphStunClear", function(base, args, ...)
            local u = type(args) == "table" and args.Victim
            local sheep = type(u) == "table" and u.MPSheep
            if type(u) == "table" then u.MPSheep = nil end
            local trait = sheep and HasHeroTraitValue("PolymorphHealthMultiplier")
            if not trait then return base(args, ...) end
            local mine = trait.PolymorphHealthMultiplier
            trait.PolymorphHealthMultiplier = nil
            local res = table.pack(pcall(base, args, ...))
            trait.PolymorphHealthMultiplier = mine
            if not res[1] then error(res[2], 0) end
            return table.unpack(res, 2, res.n)
        end)
    end
	if type(game.TimeElementalHealApply) == "function" then
		E.mendBase = game.TimeElementalHealApply
		hook("TimeElementalHealApply", function(base, args) return E.mend(base, args) end)
	end
	hook("ProcessFireProjecile", function(base, u, d, ...)
		S().guard("lashed", E.lashed, u, d)
		return base(u, d, ...)
	end)
	hook("OilPuddleOnHit", function(base, u, ...)
		base(u, ...)
		S().guard("oil", E.doused, u)
	end)
	if type(game.AttachLua) == "function" then hook("AttachLua", function(base, args, ...)
		if type(args) == "table" and type(args.Table) == "table" and type(args.Id) == "number" and args.Id < FIRST_NEW and args.Table.ImpactReaction then
			if not E.swapped or E.swapped.map ~= MapState then E.swapped = { map = MapState } end
			E.swapped[args.Id] = args.Table
		end
		return base(args, ...)
	end) end
	if type(game.ToggleCover) == "function" then hook("ToggleCover", function(base, ...) return E.lift(base, ...) end) end
	if type(game.DoAttackerAILoop) == "function" then hook("DoAttackerAILoop", function(base, u, ...)
		if (...) == nil and MP_Combat.helperDone and MP_Combat.helperDone(u) then return false end
		S().guard("oil", E.lit, u)
		if not S().guard("spring", E.spring, u) then return base(u, ...) end
		local res = table.pack(base(u, ...))
		u.MPSpringing = nil
		return table.unpack(res, 1, res.n)
	end) end
	if type(game.GhostWallCollidePresentation) == "function" then hook("GhostWallCollidePresentation", function(base, wall, who) return E.wall(base, wall, who) end) end
	if type(game.ActivateFuse) == "function" then hook("ActivateFuse", function(base, u, ...)
		S().guard("fuse", E.fuse, u)
		return base(u, ...)
	end) end
	if type(game.DoReaction) == "function" then hook("DoReaction", function(base, o, reaction, ...)
		S().guard("broke", E.broken, o, reaction)
		return base(o, reaction, ...)
	end) end
	if type(game.RespawnCover) == "function" then
		E.coverBase = game.RespawnCover
		hook("RespawnCover", function(base, id, room, ...)
			if id ~= nil and hostHere() then
				if room and type(room.RespawningCoverInactiveIds) == "table" then table.insert(room.RespawningCoverInactiveIds, id) end
				return
			end
			if id ~= nil then S().guard("regrow", E.regrow, id, room) end
			return base(id, room, ...)
		end)
	end
	if type(game.CreateProjectileFromUnit) == "function" then hook("CreateProjectileFromUnit", function(base, args, ...)
		if type(args) == "table" and VARY[args.Name] then S().guard("steadyThrow", E.steady, args) end
		return base(args, ...)
	end) end
	hook("EffectApply", function(base, victim, args, ...)
		local name = type(args) == "table" and args.EffectName
		local theirs = type(victim) == "table" and name and victim.MPFxIn and victim.MPFxIn[name]
			and clock() - victim.MPFxIn[name] < (STAGGER[name] and 0.15 or 1.5)
		if S().guard("heldCurse", E.held, victim, args) then return end
		if not theirs then
			S().guard("shareEffect", E.applied, victim, args)
			return base(victim, args, ...)
		end
		-- a friend's effect sets off none of this player's own boons
		local cache = CurrentRun.Hero.HeroTraitValuesCache
		local mine = cache and cache.OnEffectApplyFunction
		local tag = name == "PolymorphTag" and EffectData.PolymorphTag
		if not mine and not tag then return base(victim, args, ...) end
		if mine then cache.OnEffectApplyFunction = {} end
		local shot = tag and tag.FireProjectileOnApply -- its hit comes from that friend's game
		if tag then tag.FireProjectileOnApply, victim.MPSheep = nil, true end
		local res = table.pack(pcall(base, victim, args, ...))
		if mine then cache.OnEffectApplyFunction = mine end
		if tag then tag.FireProjectileOnApply = shot end
		if not res[1] then error(res[2], 0) end
		return table.unpack(res, 2, res.n)
	end)
end

return E
