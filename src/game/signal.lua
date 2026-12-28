-- The wheel of a ship waits until everyone is at theirs.
local G = {}
MP_Signal = G

local net = MP_Net
local clock = net.now or os.clock
local function S() return MP_Sync end
local function L() return MP_Sync.own end
local function here() return CurrentRun and CurrentRun.CurrentRoom end
local function shared()
	return S().route.runId ~= nil and net.isActive() and L().inRun() and next(S().remote) ~= nil
end

G.WHEEL_WAIT = 30

-- --------------------------------------------------------- the ship's wheel
-- Each player has a wheel of their own and picks their own reward. The ship
-- sails on for all of them at once.

local function crew()
	local list, d, map, t = {}, L().depth(), L().currentMap(), clock()
	for slot, r in pairs(S().remote) do
		if net.players[slot] and r.ir and not r.dead and not r.dn and r.fr == L().runTag() and r.dp == d and r.m == map
			and t - (r.t or 0) < 10 then list[#list + 1] = slot end
	end
	table.sort(list)
	return list
end

local function helm()
	local room = here()
	local enc = room and room.Encounter
	local i = enc and L().fightIndex(enc) or 0
	local h = G.helm
	if not h or h.room ~= room or h.i ~= i then
		h = { room = room, i = i, key = tostring(L().roomKey(room)) .. "|" .. i, from = {} }
		local early = G.early
		if early and early.key == h.key then h.from, h.go = early.from, early.go end
		G.early, G.helm = nil, h
	end
	return h
end

local function missing(h)
	local list = {}
	for _, slot in ipairs(crew()) do if not h.from[slot] then list[#list + 1] = MP_Party.shortName(net.players[slot].name) end end
	return list
end

-- a wheel of the fight that comes next, not of one that is over
local function current(wheel)
	local all = MapState and MapState.ShipWheels
	return type(all) ~= "table" or next(all) == nil or all[wheel.ObjectId] == wheel
end

function G.useWheel(base, wheel, ...)
	if type(wheel) == "table" and shared() and (S().wheelsWait == here() or not current(wheel)) then return end
	if not shared() or MP_Party.down or type(wheel) ~= "table" or config.WheelTogether == false or #crew() == 0
		or type(HasRoomRequiredObject) == "function" and HasRoomRequiredObject() then return base(wheel, ...) end
	local h, t = helm(), clock()
	if h.done then return base(wheel, ...) end
	h.times = h.last and t - h.last < 8 and h.times + 1 or 1
	h.last, h.base, h.wheel = t, base, wheel
	if not h.at then
		h.at = t
		L().send({ e = "helm", k = h.key })
	end
	if h.go or #missing(h) == 0 or h.times >= 3 then
		h.done = true
		L().send({ e = "helm", k = h.key, go = true })
		return base(wheel, ...)
	end
end

function G.onHelm(from, m)
	if type(m.k) ~= "string" or #m.k > 200 or not net.players[from] or not shared() then return end
	local h = helm()
	if h.key ~= m.k then
		-- their fight ended first
		if not G.early or G.early.key ~= m.k then G.early = { key = m.k, from = {} } end
		h = G.early
	end
	h.from[from] = true
	if m.go then h.go = true end
end

function G.wheelTick()
	local h = G.helm
	if not h then return end
	if h.room ~= here() or not shared() then G.helm = nil return end
	if not h.at or h.done or h.room.Leaving then return end
	if S().wheelsWait == here() or not current(h.wheel) then h.at, h.wheel = nil, nil return end
	local left = missing(h)
	if h.go or #left == 0 or clock() - h.at > G.WHEEL_WAIT then
		if not S().safeToMove() or not h.wheel.ReadyToUse then return end
		h.done = true
		L().send({ e = "helm", k = h.key, go = true })
		thread(h.base, h.wheel)
	else
		S().banner("Waiting at the wheel for " .. table.concat(left, ", "), 0.4)
	end
end

-- ------------------------------------------------------------------------

function G.tick()
	S().guard("wheelTogether", G.wheelTick)
end

G.events = { helm = G.onHelm }

function G.install(hook)
	for _, name in ipairs({ "UseShipWheelForward", "UseShipWheelLeft", "UseShipWheelRight" }) do
		if type(game[name]) == "function" then hook(name, function(base, ...) return G.useWheel(base, ...) end) end
	end
end

return G
