-- "Save bug report" in the Online Co-op menu: a copy of the game's log that can
-- be shared. The Windows user name, every player's name, addresses and IDs are
-- taken out; which mod did what, and when, stays in.
--
-- It is drawn from ImGui's thread, so only files and text are touched here,
-- a few milliseconds of it per picture.
local R = {}
MP_Report = R

local net = MP_Net
R.BUDGET = 0.004 -- seconds per picture
R.MOST = 24 * 1024 * 1024

-- Whole words only: a friend called "Al" mustn't take the letters out of "Alecto".
-- (and one called "Selene" doesn't rename the game's own LootData_Selene.lua: tight)
local function swap(text, hay, needle, new, tight)
	local function solid(c) return c ~= "" and (c:find("^%w") ~= nil or c:byte() >= 128 or tight and c == "_" or false) end
	local from, out, at = 1, nil, 1
	while true do
		local a, b = hay:find(needle, from, true)
		if not a then break end
		local before, after = hay:sub(a - 1, a - 1), hay:sub(b + 1, b + 1)
		if a == 1 then before = "" end
		if not (solid(before) and solid(needle:sub(1, 1))) and not (solid(after) and solid(needle:sub(-1))) then
			out = out or {}
			out[#out + 1] = text:sub(at, a - 1)
			out[#out + 1] = new
			at, from = b + 1, b + 1
		else
			from = a + 1
		end
	end
	if not out then return text end
	out[#out + 1] = text:sub(at)
	return table.concat(out)
end

-- Who is in there: from the folders' names and the lines this mod writes for it.
function R.look(text, extra)
	local users, names, seenU, seenN = {}, {}, {}, {}
	local function user(u)
		u = u and u:gsub("^%s+", ""):gsub("%s+$", "")
		if u and #u > 0 and #u <= 64 and not seenU[u:lower()] and u:lower() ~= "public" and u:lower() ~= "steamuser" then
			seenU[u:lower()] = true users[#users + 1] = u
		end
	end
	local function name(n)
		if type(n) == "string" and n:find("%S") and n ~= "Melinoe" and not seenN[n] then
			seenN[n] = true names[#names + 1] = n
		end
	end
	for u in text:gmatch("[Uu][Ss][Ee][Rr][Ss][\\/]+([^\\/:*?\"<>|\r\n]+)[\\/]") do user(u) end
	for u in text:gmatch("[\\/]home[\\/]+([^\\/:*?\"<>|\r\n]+)[\\/]") do user(u) end
	for n in text:gmatch("player name <([^\r\n]*)>") do name(n) end
	extra = extra or {}
	for _, u in ipairs(extra.users or {}) do user(u) end
	for _, n in ipairs(extra.names or {}) do name(n) end
	local list = {}
	for i, n in ipairs(names) do list[i] = { n, "PLAYER" .. i } end
	-- the longest first: "Ana Maria" before "Ana"
	table.sort(list, function(a, b) if #a[1] ~= #b[1] then return #a[1] > #b[1] end return a[1] < b[1] end)
	table.sort(users, function(a, b) return #a > #b end)
	return { users = users, names = list, words = extra.words or {} }
end

function R.clean(line, who)
	if line:find("player name <", 1, true) then return nil end
	local low
	for _, u in ipairs(who.users) do
		low = line:lower()
		if low:find(u:lower(), 1, true) then line = swap(line, low, u:lower(), "USER") end
	end
	for _, w in ipairs(who.words) do
		low = line:lower()
		if low:find(w:lower(), 1, true) then line = swap(line, low, w:lower(), "[removed]") end
	end
	for _, n in ipairs(who.names) do
		if line:find(n[1], 1, true) then line = swap(line, line, n[1], n[2], true) end
	end
	line = line:gsub("%d+%.%d+%.%d+%.%d+", "[address]")
	line = line:gsub("%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d+", "[id]")
	line = line:gsub("[%w%.%%%+%-_]+@[%w%-]+%.[%w%.%-]+", "[email]")
	return line
end

local function env(k)
	local ok, v = pcall(function() return os.getenv(k) end)
	return ok and type(v) == "string" and #v > 0 and v or nil
end

local function folder()
	local own = type(_PLUGIN) == "table" and _PLUGIN.plugins_mod_folder_path
	if type(own) ~= "string" then return end
	own = own:gsub("[\\/]+$", "")
	return (own:gsub("[\\/][^\\/]+[\\/][^\\/]+$", "")) -- .../ReturnOfModding/plugins/<this mod>
end
R.folder = folder

local function read(path, limit)
	local ok, text = pcall(function()
		local f = io.open(path, "rb")
		if not f then return end
		local size = f:seek("end") or 0
		f:seek("set", math.max(0, size - (limit or R.MOST)))
		local all = f:read("*a")
		f:close()
		return all
	end)
	return ok and type(text) == "string" and #text > 0 and text or nil
end

-- Settings that say something about a fault; never a name or an address.
local function settings()
	local out = {}
	for _, k in ipairs({ "RouteVote", "RouteVoteRule", "ScaleEnemyHealth", "EnemyHealthPerExtraPlayer", "PartyPressure", "IndependentLoot",
		"ShareEnemyDamage", "ShareEffects", "HostAttacks", "SharedCombat", "SharedGuards", "ShareBossPhases", "ReviveTokens", "WaitForParty",
		"MoveTogether", "FollowHostRoute", "ShowOtherShots", "SendRate" }) do
		out[#out + 1] = k .. "=" .. tostring(config[k])
	end
	return table.concat(out, " ")
end

function R.header(last)
	local S = MP_Sync
	local role = net.role and (net.isHost() and "host" or "guest") or "not connected"
	return { last and "Online Co-op Shared bug report: the game before this one" or "Online Co-op Shared bug report",
		("Version %s (protocol %s), %s, %s, %d player(s), slot %s"):format(tostring(net.MOD_VERSION), tostring(net.PROTOCOL), role,
			net.viaSteam and "Steam" or "Direct IP", net.role and net.count() or 0, tostring(net.mySlot)),
		last and "(The line above is about now, the log below about the game before.)" or "Room: " .. tostring(S and S.mapName) .. ", shared run: " .. tostring(S and S.route and S.route.runId ~= nil),
		"Settings: " .. settings(),
		"Names, addresses and the Windows user name were taken out. Other mods may write things of their own: have a look before you share it.",
		"What happened, and when? Write it here:", "", "", "----------------------------------------------------------------", "" }
end

-- After a crash the log of that game is no longer the running one: the loader
-- puts it into "backup" as month-day-year-hour-minute-second_LogOutput.log.
local function before(root)
	local list = {}
	local ok, files = pcall(function() return rom.path.get_files(root .. "\\backup") end)
	if not ok or not files then return end
	for _, path in pairs(files) do
		local mo, d, y, h, mi, s = tostring(path):match("(%d%d)%-(%d%d)%-(%d%d%d%d)%-(%d%d)%-(%d%d)%-(%d%d)_LogOutput%.log%d*$")
		if mo then list[#list + 1] = { path = tostring(path), at = y .. mo .. d .. h .. mi .. s } end
	end
	table.sort(list, function(a, b) return a.at > b.at end)
	for i = 1, math.min(#list, 5) do -- the newest one this mod was in
		local text = read(list[i].path)
		if text and text:find("[OnlineCoop]", 1, true) then return text end
	end
end

-- Started by the buttons; the work itself is done in R.step.
function R.save(last)
	if R.job then return end
	R.note, R.file = nil, nil
	local root = folder()
	if not root then R.note = "Couldn't find the mod manager's folder." return end
	if last then R.job = { root = root, last = true, at = net.now() } return end
	local mark = ("bug report %d-%d-%d"):format(os and os.time and os.time() or 0, math.floor(net.now() * 1000) % 100000000, net.mySlot or 0)
	if MP_Sync and MP_Sync.logLine then MP_Sync.logLine(mark) end
	R.job = { root = root, mark = mark, at = net.now() + 0.3 }
end

local function finish(j)
	local stamp = os and os.date and os.date("%Y%m%d-%H%M%S") or tostring(math.floor(net.now()))
	local file = "OnlineCoop-BugReport-" .. (j.last and "Last-" or "") .. stamp .. ".txt"
	local text = table.concat(j.out, "\n") .. "\n"
	local why
	for _, dir in ipairs({ j.root, rom.paths and rom.paths.plugins_data and (tostring(rom.paths.plugins_data()):gsub("[\\/]+$", "")) }) do
		local ok, done = pcall(function()
			local f, e = io.open(dir .. "\\" .. file, "wb")
			if not f then why = e return false end
			local fine = f:write(text)
			f:close()
			return fine and true or false
		end)
		if ok and done then
			R.file = file
			R.note = "Saved " .. file .. " in your profile's " .. (dir == j.root and "ReturnOfModding" or "ReturnOfModding\\plugins_data") .. " folder."
			if MP_Sync and MP_Sync.logLine then MP_Sync.logLine("bug report saved") end
			return
		end
		if not ok then why = done end
	end
	R.note = "Couldn't save the report."
	if MP_Sync and MP_Sync.logLine then MP_Sync.logLine("bug report not saved: " .. tostring(why)) end
end

local function advance(j)
	if not j.text then
		if j.last then
			j.text = before(j.root)
			if not j.text then R.note, R.job = "No log of an earlier game was found.", nil return end
		end
		-- Never export a different instance's log. Probe small tails first.
		local function marked(t)
			return t and t:find("%[OnlineCoop%] " .. j.mark:gsub("%-", "%%-") .. "[\r\n]")
		end
		for i = 0, j.text and -1 or 7 do
			local path = j.root .. "\\LogOutput.log" .. (i == 0 and "" or tostring(i))
			if marked(read(path, 131072)) then
				local t = read(path)
				if marked(t) then j.text = t break end
			end
		end
		if not j.text then
			j.tries = (j.tries or 0) + 1
			if j.tries < 6 then j.at = net.now() + 0.3 return end
			R.note, R.job = "Couldn't read this game's log. Please try again.", nil
			return
		end
		local names, words = {}, {}
		for n in pairs(net.names or {}) do names[#names + 1] = n end
		table.sort(names)
		names[#names + 1] = config.PlayerName
		local host = config.JoinAddress
		if type(host) == "string" and #host > 2 then words[#words + 1] = host end
		words[#words + 1] = env("COMPUTERNAME")
		j.who = R.look(j.text, { users = { env("USERNAME") }, names = names, words = words })
		j.out, j.pos = R.header(j.last), 1
		return
	end
	local stop = net.now() + R.BUDGET
	local n = 0
	while j.pos <= #j.text do
		local e = j.text:find("\n", j.pos, true) or #j.text + 1
		local line = R.clean((j.text:sub(j.pos, e - 1):gsub("\r$", "")), j.who)
		if line then j.out[#j.out + 1] = line end
		j.pos, n = e + 1, n + 1
		if n % 20 == 0 and net.now() > stop then return end
	end
	R.job = nil
	finish(j)
end

function R.step()
	local j = R.job
	if not j or net.now() < j.at then return end
	local ok, err = pcall(advance, j)
	if not ok then
		R.job, R.note, R.file = nil, "Couldn't save the report.", nil
		if MP_Sync and MP_Sync.logLine then MP_Sync.logLine("bug report failed: " .. tostring(err)) end
	end
end

return R
