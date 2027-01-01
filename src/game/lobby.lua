-- The co-op menu in the game's own style: a tab in the boon screen (Crossroads
-- and runs), and the same rows on the black screen that waits for the party of
-- a saved run. Both are screens of the game, so mouse, keyboard and controller
-- work the way they do everywhere else. It only calls what the mod's window
-- calls: nothing about hosting or joining is done here.
local B = {}
MP_Lobby = B

local net = MP_Net
local clock = net.now
local function S() return MP_Sync end

B.WAIT = 30        -- an invited friend stays listed this long without joining
B.ROWS = 7         -- wide buttons on the screen at once
B.TAB = "Co-op"
B.page, B.first = "main", 0
B.invites = {}     -- host: steam id -> { name =, at = }
B.heard = {}       -- guest: the host's list: { { name =, till = } }

-- a Steam name may hold signs the game's text takes for commands
function B.clean(name)
	local s = tostring(name or ""):gsub("[{}@#\\|<>%c]", ""):gsub("^%s+", ""):gsub("%s+$", "")
	if s == "" then s = "Friend" end
	if #s > 24 then
		s = s:sub(1, 24)
		while #s > 1 and s:byte(-1) >= 128 do s = s:sub(1, -2) end -- no half letters
	end
	return s
end

-- ------------------------------------------------------------ who is here
function B.invite(id, name)
	if not net.steam or B.invites[id] then return end
	net.steam.sendInvite(id)
	B.invites[id] = { name = B.clean(name), at = clock() }
	B.tellAt = 0
end

function B.keepInvites()
	if not net.isHost() then
		if next(B.invites) then B.invites = {} end
		return
	end
	for id, v in pairs(B.invites) do
		local gone = clock() - v.at >= B.WAIT
		for slot in pairs(net.players) do if net.addressOf(slot) == id then gone = true end end
		if gone then B.invites[id], B.tellAt = nil, 0 end
	end
end

local function sorted(list)
	table.sort(list, function(a, b) return a.name:lower() < b.name:lower() end)
	return list
end

-- { { name =, state =, me = }, ... }: at most four, players first
function B.party()
	local list, h = {}, S().hold
	for slot = 1, net.MAX_PLAYERS do
		local p = net.players[slot]
		if p and net.isActive() then
			local state = "In the party"
			if h then
				local r = h.peers[slot]
				state = (slot == net.mySlot or r and r.run == h.rec.run) and "Ready" or "Loading the save"
			end
			list[#list + 1] = { name = B.clean(p.name), state = state, me = slot == net.mySlot }
		end
	end
	local asked = {}
	if net.isHost() then
		for _, v in pairs(B.invites) do asked[#asked + 1] = { name = v.name, till = v.at + B.WAIT } end
	else
		for _, v in ipairs(B.heard) do asked[#asked + 1] = v end
	end
	for _, v in ipairs(sorted(asked)) do
		local left = math.ceil(v.till - clock())
		if left > 0 and #list < net.MAX_PLAYERS then list[#list + 1] = { name = v.name, state = "Invited", left = left } end
	end
	return list
end

-- the guests see the invites, too
function B.tell()
	if not net.isHost() or net.count() < 2 or clock() < (B.tellAt or 0) then return end
	B.tellAt = clock() + 5
	local m, n = { e = "invites" }, 0
	for _, v in pairs(B.invites) do
		n = n + 1
		if n <= 3 then m["n" .. n], m["s" .. n] = v.name, math.max(0, v.at + B.WAIT - clock()) end
	end
	if n == 0 and not B.told then return end
	B.told = n > 0
	net.sendEvent(m)
end

function B.onInvites(from, m)
	if from ~= 1 or net.isHost() then return end
	B.heard = {}
	for i = 1, 3 do
		if type(m["n" .. i]) == "string" and type(m["s" .. i]) == "number" then
			B.heard[#B.heard + 1] = { name = B.clean(m["n" .. i]), till = clock() + math.min(B.WAIT, m["s" .. i]) }
		end
	end
end

function B.friends(again)
	if again or not B.list or clock() - (B.listAt or 0) > 10 then
		if again then B.lookTill = clock() + 0.6 end -- long enough to see that it looks again
		B.list, B.listAt = net.steam and net.steam.friends() or {}, clock()
		for i = #B.list, 1, -1 do
			local f = B.list[i]
			f.name = B.clean(f.name)
			for slot in pairs(net.players) do if net.addressOf(slot) == f.id then table.remove(B.list, i) break end end
		end
		sorted(B.list)
	end
	return B.list
end

-- ------------------------------------------------------------- the settings
-- Its name, then what can be chosen. host: the host's choice counts (its name is gold).
B.SETTINGS = {
	{ "RouteVote", "Vote on the next door", host = true },
	{ "RouteVoteRule", "How a vote is won", host = true, { "most", "Most votes" }, { "all", "Everyone agrees" }, { "host", "The host decides" } },
	{ "FollowHostRoute", "Follow the host's route" },
	{ "WaitForParty", "Doors wait for the party", host = true },
	{ "AnyonePicksDoor", "Anyone picks the door", host = true },
	{ "MoveTogether", "Go through doors together" },
	{ "ReviveTokens", "Fallen players can be revived" },
	{ "ShareEnemyDamage", "Share damage to enemies" },
	{ "ShareEffects", "Share Weak, Daze and Freeze" },
	{ "ScaleEnemyHealth", "More enemy health per player", host = true },
	{ "EnemyHealthPerExtraPlayer", "Health per extra player", host = true, { 0.25, "+25%" }, { 0.5, "+50%" }, { 0.75, "+75%" }, { 1, "+100%" }, { 1.5, "+150%" }, { 2, "+200%" } },
	{ "PartyPressure", "More and faster enemies", host = true },
	{ "IndependentLoot", "Roll my own boons" },
	{ "PreferDifferentBoons", "Boons my friends don't have" },
	{ "ShowOtherPlayers", "Show the other players" },
	{ "ShowOtherShots", "Show their shots" },
	{ "ShowHud", "Show the party's health" },
	{ "ShowResults", "Show the party's results" },
	{ "EnableOverlayUI", "The mod's window", restart = true },
	{ "AutoConnect", "When the game starts", restart = true, { "off", "Nothing" }, { "host", "Host by address" }, { "join", "Join by address" } },
}
local YESNO = { { true, "On" }, { false, "Off" } }

local function stored(key)
	if MP_StoredConfig then return MP_StoredConfig(key) end
	return config[key]
end

local function chosen(s, value)
	local list = s[3] and { table.unpack(s, 3) } or YESNO
	for i, c in ipairs(list) do if c[1] == value then return i, list end end
	return 0, list
end

function B.settingText(s)
	local i, list = chosen(s, stored(s[1]))
	return list[i] and list[i][2] or tostring(stored(s[1])), not s.restart and stored(s[1]) ~= config[s[1]]
end

function B.change(s)
	local i, list = chosen(s, stored(s[1]))
	config[s[1]] = list[i % #list + 1][1]
	S().logLine(("setting %s: %s"):format(s[1], tostring(stored(s[1]))))
end

-- ----------------------------------------------------------------- the rows
-- Each: { text =, right =, press =, soft = }. Without press it is only a line.
local function go(page)
	return function() B.page, B.first = page, 0 end
end

local function leave()
	if net.steam and net.steam.pending then net.steam.cancel() else net.stop() end
	B.invites, B.page = {}, "main"
end

local function hostNow()
	net.savedOffline=nil
	net.steam.start("host")
	B.list = nil
	go("friends")()
end

function B.offer()
	local o = net.steam and net.steam.offer
	if not o or net.role or net.steam.pending or clock() - o.at >= B.WAIT then return nil end
	return o
end

local pages = {}

function pages.main(rows, h)
	local steam = net.steam
	local function add(text, press, right) rows[#rows + 1] = { text = text, press = press, right = right } end
	if steam and steam.pending then
		add("Cancel", leave)
	elseif not net.role then
		if steam then
			add("Host and invite friends", hostNow)
			add("Wait for a friend's invite", function() net.savedOffline=nil steam.enable() go("wait")() end)
		else
			rows[#rows + 1] = { text = "Steam isn't available", info = true }
		end
	else
		if net.isHost() and net.viaSteam then add("Invite friends", go("friends")) end
		if h and net.isHost() then
			local _, ready, ahead = S().holdParty()
			if not ahead then add(ready > 0 and "Start without the others" or "Start now, others can join later", function() h.choice = "start" end) end
		end
		if not h and not CurrentHubRoom and S().route.runId then add("Recover sync", function() S().requestRecovery = true end) end
		add(net.isHost() and "Close the lobby" or "Leave the lobby", go("leave"))
	end
	if h then add("Play alone", go("alone")) end
    if not (steam and steam.pending) then
        add("Your name",function()
            B.draft="" B.upper=true B.letters=nil go("name")()
        end,B.clean(stored("PlayerName") or "Melinoe"))
        add("Settings",go("settings"))
    end
end

function pages.friends(rows)
	if not net.role then
		if not (net.steam and net.steam.pending) then B.page = "main" return pages.main(rows, S().hold) end
		rows[1] = { text = "Opening the lobby...", info = true }
		rows[2] = { text = "Cancel", press = leave, small = true }
		return
	end
	if not net.isHost() or not net.viaSteam then B.page = "main" return pages.main(rows, S().hold) end
	local full, asked = net.count(), 0
	for _ in pairs(B.invites) do asked = asked + 1 end
	full = full + asked >= net.MAX_PLAYERS
	local list = B.friends()
	if clock() < (B.lookTill or 0) then
		rows[1] = { text = "Looking for friends...", info = true }
		rows[2] = { text = "Refresh", small = 2 }
		rows[3] = { text = "Back", press = go("main"), small = 2 }
		rows[4] = { tall = B.PAGE }
		return
	end
	if #list == 0 then rows[1] = { text = "No friends online", info = true } end
	B.paged(rows, #list, function(i)
		local f = list[i]
		local v = B.invites[f.id]
		if v then return { text = v.name, right = ("Invited %d"):format(math.max(0, math.ceil(v.at + B.WAIT - clock()))), soft = true } end
		return { text = f.name, right = full and "Full" or "Invite", soft = full, press = not full and function() B.invite(f.id, f.name) end or nil }
	end, { { text = "Refresh", press = function() B.friends(true) end, small = true } })
end

function pages.wait(rows)
	if net.role or net.steam and net.steam.pending then B.page = "main" return pages.main(rows, S().hold) end
	rows[1] = { text = "Waiting for an invite", info = true }
	rows[2] = { text = "Back", press = go("main"), small = true }
end

function pages.alone(rows, h)
	if not h then B.page = "main" return pages.main(rows, h) end
	rows[1] = { text = "Yes, play alone", press = function() h.choice = "alone" end }
	rows[2] = { text = "Back", press = go("main"), small = true }
end

function pages.leave(rows, h)
	if not net.role then B.page = "main" return pages.main(rows, h) end
	rows[1] = { text = net.isHost() and "Yes, close the lobby" or "Yes, leave the lobby", press = leave }
	rows[2] = { text = "Back", press = go("main"), small = true }
end

B.groups = {
    {"Doors and voting",1,6}, {"Combat and revival",7,9},
    {"Enemy difficulty",10,12}, {"Boons",13,14},
    {"Party display",15,18}, {"Startup and overlay",19,20}
}
function pages.settings(rows)
    for _,group in ipairs(B.groups) do
        rows[#rows+1]={text=group[1],press=function() B.group=group go("category")() end}
    end
    rows[#rows+1]={text="Back",small=2,press=go("main")}
end
function pages.category(rows)
    for i=B.group[2],B.group[3] do
        local s=B.SETTINGS[i]
        local value,later=B.settingText(s)
        rows[#rows+1]={text=s[2],right=value..(later and " - later" or ""),tag=nil,plain=true,gold=s.host,press=function() B.change(s) end}
    end
    rows[#rows+1]={text="Back",small=2,press=go("settings")}
end

-- Reuse the game's focusable menu rows for mouse and controller.
function pages.name(rows)
    local function append(c)
        if #B.draft+#c<=24 then B.draft=B.draft..c B.upper=false end
        B.letters=nil
    end
    if B.letters then
        for i=1,#B.letters do
            local ch=B.letters:sub(i,i)
            if not B.upper then ch=ch:lower() end
            rows[#rows+1]={text=ch==" " and "Space" or ch,press=function() append(ch) end}
        end
        rows[#rows+1]={text="Back",small=2,press=function() B.letters=nil end}
        return
    end
    for _,chars in ipairs({"ABCDEF","GHIJKL","MNOPQR","STUVWX","YZ -_","012345","6789"}) do
        rows[#rows+1]={text=(B.upper and chars or chars:lower()):gsub(".", "%0  "):sub(1,-3),press=function() B.letters=chars end}
    end
    local clean=B.draft:match("^%s*(.-)%s*$")
    rows[#rows+1]={text=B.upper and "Lower" or "Upper",small=1,press=function() B.upper=not B.upper end}
    rows[#rows+1]={text="Erase",small=1,press=function() B.draft=B.draft:gsub("[\1-\127\194-\244][\128-\191]*$","") end}
    rows[#rows+1]={text="Save",small=2,press=clean~="" and function() config.PlayerName=clean B.page="main" end or nil}
    rows[#rows+1]={text="Cancel",small=2,press=go("main")}
end
-- A list longer than the screen has pages: Previous and Next with the number
-- between them. The rest of the small buttons stands below.
B.PAGE = 6
function B.paged(rows, n, make, extra)
	if B.first >= n then B.first = 0 end
	for i = B.first + 1, math.min(n, B.first + B.PAGE) do rows[#rows + 1] = make(i) end
	if n > B.PAGE then
		rows[#rows + 1] = { text = "Previous", small = 1, press = B.first > 0 and function() B.first = math.max(0, B.first - B.PAGE) end or nil }
		rows[#rows + 1] = { page = ("%d/%d"):format(math.floor(B.first / B.PAGE) + 1, math.ceil(n / B.PAGE)) }
		rows[#rows + 1] = { text = "Next", small = 1, press = B.first + B.PAGE < n and function() B.first = B.first + B.PAGE end or nil }
	end
	for _, row in ipairs(extra) do rows[#rows + 1] = row end
	rows[#rows + 1] = { text = "Back", press = go("main"), small = 2 }
	rows[#rows + 1] = { tall = B.PAGE } -- they stay where they are, however long the list is
end

-- what stands above the rows
function B.notes(h)
	local offer = B.offer()
	if offer then return nil end
	if B.page == "friends" and net.role and clock() >= (B.lookTill or 0) then
		local n = #(B.list or {})
		return n > 0 and ("%d %s online"):format(n, n == 1 and "friend" or "friends") or nil
	end
	if B.page == "alone" then return "You can still host and invite friends later, but the saved party is forgotten." end
	if B.page=="name" then return (net.role and "Next connection" or "Party name").." - "..(B.draft~="" and B.draft or "Choose letters") end
    if B.page=="category" then return B.group[1]..(B.group[2]==19 and " - Restart required" or "") end
    if B.page == "settings" then
		return "Reload your save to apply changes"
	end
	if B.page == "leave" and h == nil and not CurrentHubRoom and S().route.runId then return "The run goes on without them." end
	if net.refused and clock() - net.refused.at < 60 and not net.role then return net.refused.why end
	if net.steam and net.steam.pending then return net.status end
	return nil
end

function B.rows()
	local rows, h = {}, S().hold
	local offer = B.offer()
	if B.view and B.view.place.tab then -- the boon screen's tab in a run
		if not offer then return { { text = "Open the co-op menu", press = B.menuFromTab } } end
		rows[1] = { info = true, text = B.clean(offer.name) .. " invites you" }
		rows[2] = { text = "Accept", press = function() net.steam.accept() B.page = "main" end }
		rows[3] = { text = "Decline", press = function() net.steam.offer = nil end }
		return rows
	end
	if offer then
		-- (nothing else: the game draws words above every picture, so they would show through the card)
		rows[#rows + 1] = { card = offer }
		rows[#rows + 1] = { text = "Accept", press = function() net.steam.accept() B.page = "main" end, small = 2 }
		rows[#rows + 1] = { text = "Decline", press = function() net.steam.offer = nil end, small = 2 }
		return rows
	end
	
	pages[B.page](rows, h)
	if B.menu and B.page == "main" then rows[#rows + 1] = { text = "Close", press = B.menuClose, small = true } end
	return rows
end

-- ------------------------------------------------------------- on the screen
local GREEN = { 0.06, 0.98, 0.63, 1 } -- what the main menu lights up in
local WHITE, GOLD, SOFT, MINT = { 1, 1, 1, 1 }, { 1, 0.84, 0.52, 1 }, { 0.72, 0.76, 0.8, 1 }, { 0.54, 1, 0.84, 1 }

local function text(id, value, size, color, align, x, width, font)
	CreateTextBox({ Id = id, Text = value, Font = font or "P22UndergroundSCMedium", FontSize = size, Color = color, Justification = align or "Left", OffsetX = x or 0,
		Width = width, OutlineThickness = 2, OutlineColor = { 0.02, 0.04, 0.06, 1 }, ShadowColor = { 0, 0, 0, 1 }, ShadowOffset = { 0, 2 } })
end

-- The game's own art. A piece this map hasn't loaded is simply left out by the
-- game; the text on it stays.
B.ME, B.ME_SCALE = "Mel_Icon", 0.3 -- stands beside the player's own name
B.SHIFT = 40 -- the middle of the black screen's text, a little beside Melinoe
B.SLAB = { animation = "ContractorSlot", w = 886, h = 88, off = 85 } -- (its picture lies this far to the right)

local picture
local function plate(group, x, y, w)
	local scale = w / B.SLAB.w
	return picture(group, x - B.SLAB.off * scale, y, B.SLAB.animation, scale, 0)
end
function picture(group, x, y, animation, scale, alpha)
	local id = CreateScreenObstacle({ Name = "BlankObstacle", Group = group, X = x, Y = y })
	pcall(SetAnimation, { DestinationId = id, Name = animation })
	if scale then SetScale({ Id = id, Fraction = scale }) end
	if alpha then SetAlpha({ Id = id, Fraction = alpha }) end
	return id
end

-- The same dark blue plate and the moon ornament for other panels of the mod,
-- x and y in the middle of it.
function B.plate(group, x, y, w, h)
	local id = picture(group, x - B.SLAB.off, y, B.SLAB.animation)
	SetScaleX({ Id = id, Fraction = w / B.SLAB.w })
	SetScaleY({ Id = id, Fraction = h / B.SLAB.h })
	return id
end
function B.trim(group, x, y, scale) return picture(group, x, y, "BoonSelectHeader", scale) end

-- behind the menu of the black screen
function B.scene()
	local group, x, y = "Combat_Menu_TraitTray_Overlay", ScreenWidth / 2, ScreenHeight / 2
	return {
		picture(group, x, y, "VictoryScreenIllustration_Underworld", 1.12, 0.3),
		picture(group, x, y, "FamiliarShopBackdrop", 1.12, 0.8),
		picture(group, x + B.SHIFT, y + 60, "BoonSelectBackgroundRing", 1, 0.1),
		picture(group, x, y, "BoonSelectMelIn", 1),
		picture(group, x + B.SHIFT, 124, "BoonSelectHeader", 1),
		picture(group, x, ScreenHeight - 60, "GUI\\ActionBar", 1),
	}
end

-- One button: the plate itself, so all of it answers to the mouse; over it the
-- main menu's green glow with a thin frame in the same green, and its words.
local function button(v, i, wide, high, size, centered)
	local group = v.place.group
	local r = { wide = wide, high = high, sx = wide / B.SLAB.w, sy = high / B.SLAB.h, parts = {} }
	local b = CreateScreenComponent({ Name = "TraitTrayIconButton", Group = group, X = -2000, Y = -2000 })
	pcall(SetAnimation, { DestinationId = b.Id, Name = B.SLAB.animation })
	SetScaleX({ Id = b.Id, Fraction = r.sx })
	SetScaleY({ Id = b.Id, Fraction = r.sy })
	SetAlpha({ Id = b.Id, Fraction = 0 })
	b.Screen, b.MPRow = v.screen, i
	b.OnPressedFunctionName, b.OnMouseOverFunctionName, b.OnMouseOffFunctionName = "MP_LobbyPress", "MP_LobbyOver", "MP_LobbyOff"
	AttachLua({ Id = b.Id, Table = b })
	UseableOff({ Id = b.Id })
	r.button, r.can = b, false
	v.screen.Components["MPLobby" .. i] = b
	local function part(id, dx, dy)
		r.parts[#r.parts + 1] = { id = id, x = dx or 0, y = dy or 0 }
		return id
	end
	part(b.Id, -B.SLAB.off) -- (stretched like this the picture keeps its full distance)
	-- (the glow's picture lies to the right, the more the wider it is drawn)
	local glow = part(picture(group, -2000, -2000, "MainMenuSelector", 1, 0), -28 - wide / 5)
	SetScaleX({ Id = glow, Fraction = wide / 290 })
	SetScaleY({ Id = glow, Fraction = high / 130 })
	r.light = { glow }
	for _, l in ipairs({ { 0, -high / 2, wide, 3 }, { 0, high / 2, wide, 3 }, { -wide / 2, 0, 3, high }, { wide / 2, 0, 3, high } }) do
		local id = part(CreateScreenObstacle({ Name = "rectangle01", Group = group, X = -2000, Y = -2000 }), l[1], l[2])
		SetScaleX({ Id = id, Fraction = l[3] / 480 })
		SetScaleY({ Id = id, Fraction = l[4] / 270 })
		SetColor({ Id = id, Color = GREEN })
		SetAlpha({ Id = id, Fraction = 0 })
		r.light[#r.light + 1] = id
	end
	r.text = part(CreateScreenObstacle({ Name = "BlankObstacle", Group = group, X = -2000, Y = -2000 }), centered and 0 or 30 - wide / 2)
	text(r.text, " ", size, WHITE, centered and "Center" or "Left")
	if not centered then
		r.right = part(CreateScreenObstacle({ Name = "BlankObstacle", Group = group, X = -2000, Y = -2000 }), wide / 2 - 30)
		text(r.right, " ", size - 3, GOLD, "Right")
	end
	return r
end

local function move(r, x, y)
	if r.x == x and r.y == y then return end
	r.x, r.y = x, y
	for _, p in ipairs(r.parts) do Teleport({ Id = p.id, OffsetX = x + p.x, OffsetY = y + p.y }) end
end

-- place: { x =, y =, w =, step =, size =, group =, px =, py = } (rows; the party's list)
B.LINE = 500 -- the line on the card of an invite
B.SMALL = 4 -- small buttons, side by side below the rows
function B.open(screen, place)
	B.close()
	local v = { screen = screen, place = place, ids = {}, rows = {}, party = {}, gen = S().gen }
	local function node(name, x, y)
		local id = CreateScreenObstacle({ Name = name, Group = place.group, X = x, Y = y })
		v.ids[#v.ids + 1] = id
		return id
	end
	local mid, wide = place.x + place.w / 2, place.w + 60
	v.note = node("BlankObstacle", mid, place.y - place.step)
	text(v.note, " ", place.size - 4, GOLD, "Center", 0, wide, "LatoItalic")
	v.info = node("BlankObstacle", mid, place.y - (place.lift or 0))
	text(v.info, " ", place.size + 4, WHITE, "Center", 0, wide)
	v.trim = picture(place.group, mid, place.y + place.step * 0.5 - (place.lift or 0), "BoonSelectHeader", place.lift and 0.4 or 0.55, 0)
	v.ids[#v.ids + 1] = v.trim
	if place.tip then
		v.tip = node("BlankObstacle", mid, place.tip)
		text(v.tip, " ", place.size - 5, SOFT, "Center", 0, place.w + 60, "LatoItalic")
	end
	v.page = node("BlankObstacle", mid, place.y)
	text(v.page, " ", place.size - 4, GOLD, "Center")
	for i = 1, B.ROWS do
		v.rows[i] = button(v, i, wide, place.step * 0.89, place.size)
		move(v.rows[i], mid, place.y + (i - 1) * place.step)
	end
	v.head = node("BlankObstacle", place.px + place.pw / 2, place.py)
	text(v.head, "Party", place.size, WHITE, "Center", 0, nil, "P22UndergroundSCLightTitling")
	v.line = picture(place.group, place.px + place.pw / 2, place.py + 28, "BoonSelectHeader", place.pw / 560, 0)
	v.ids[#v.ids + 1] = v.line
	for i = 1, net.MAX_PLAYERS do
		local y = place.py + 26 + i * place.pstep
		local slab = plate(place.group, place.px + place.pw / 2, y, place.pw + 40)
		v.ids[#v.ids + 1] = slab
		local p = { slab = slab, name = node("BlankObstacle", place.px + 28, y), icon = picture(place.group, place.px + 6, y, B.ME, B.ME_SCALE, 0), state = node("BlankObstacle", place.px + place.pw, y) }
		v.ids[#v.ids + 1] = p.icon
		text(p.name, " ", place.size - 3, WHITE, "Left")
		text(p.state, " ", place.size - 5, SOFT, "Right")
		v.party[i] = p
	end
	-- an invite lies over all of it: the rest goes dark, a card, a line that runs down
	local c = { x = mid, y = place.y + place.step * 1.5, ids = {} }
	v.card = c
	local function on(id) c.ids[#c.ids + 1] = id v.ids[#v.ids + 1] = id return id end
	c.dim = on(CreateScreenObstacle({ Name = "rectangle01", Group = place.group, X = ScreenWidth / 2, Y = ScreenHeight / 2 }))
	SetScaleX({ Id = c.dim, Fraction = ScreenWidth / 480 * 1.1 })
	SetScaleY({ Id = c.dim, Fraction = ScreenHeight / 270 * 1.1 })
	SetColor({ Id = c.dim, Color = { 0, 0, 0, 1 } })
	SetAlpha({ Id = c.dim, Fraction = 0 })
	c.back = on(picture(place.group, c.x, c.y, "SpellSlot", 1, 0))
	c.title = on(CreateScreenObstacle({ Name = "BlankObstacle", Group = place.group, X = c.x, Y = c.y - 78 }))
	text(c.title, " ", 30, WHITE, "Center", 0, 800, "P22UndergroundSCLightTitling")
	c.trim = on(picture(place.group, c.x, c.y - 38, "BoonSelectHeader", 0.7, 0))
	c.sub = on(CreateScreenObstacle({ Name = "BlankObstacle", Group = place.group, X = c.x, Y = c.y - 4 }))
	text(c.sub, " ", 20, SOFT, "Center", 0, 700, "LatoItalic")
	c.time = on(CreateScreenObstacle({ Name = "rectangle01", Group = place.group, X = c.x, Y = c.y + 100 }))
	SetScaleY({ Id = c.time, Fraction = 3 / 270 })
	SetColor({ Id = c.time, Color = GREEN })
	SetAlpha({ Id = c.time, Fraction = 0 })
	for i = 1, B.SMALL do v.rows[B.ROWS + i] = button(v, B.ROWS + i, wide * 0.3, place.step * 0.62, place.size - 5, true) end
	B.view = v
	B.paint()
	-- a screen that already waits for a press has to learn of these buttons
	if screen.Name and NotifyResultsTable and notifyExistingWaiters then
		NotifyResultsTable["ScreenInput" .. screen.Name] = nil
		notifyExistingWaiters("ScreenInput" .. screen.Name)
	end
	if TeleportCursor then pcall(TeleportCursor, { DestinationId = v.rows[1].button.Id, ForceUseCheck = true }) end
	return v
end

function B.close()
	local v = B.view
	B.view = nil
	if not v or v.gen ~= S().gen then return end
	for i, r in ipairs(v.rows) do
		v.screen.Components["MPLobby" .. i] = nil
		for _, p in ipairs(r.parts) do pcall(Destroy, { Id = p.id }) end
	end
	for _, id in ipairs(v.ids) do pcall(Destroy, { Id = id }) end
end

local function set(v, id, value, color)
	v.set = v.set or {}
	local key = value .. "|" .. color[1] .. color[2] .. color[3]
	if v.set[id] == key then return end
	v.set[id] = key
	ModifyTextBox({ Id = id, Text = value == "" and " " or value, Color = color })
end

-- Which button shows which row: a line of words stands alone in the middle, the
-- small ones side by side below the last of the others, in one line or two.
local function arrange(v, rows)
	local shown, info, page, tall, card, n, lines = {}, nil, nil, nil, nil, 0, { {}, {} }
	for _, row in ipairs(rows) do
		if row.info then info = row
		elseif row.page then page = row.page
		elseif row.tall then tall = row.tall
		elseif row.card then card = row
		elseif row.small then table.insert(lines[row.small == 1 and 1 or 2], row)
		else
			n = n + 1
			shown[n] = row
		end
	end
	local place = v.place
	local from = info and 1 or 0
	local mid, wide = place.x + place.w / 2, place.w + 60
	for i = 1, B.ROWS do if shown[i] then move(v.rows[i], mid, place.y + (from + i - 1) * place.step) end end
	local y = place.y + (tall or from + n) * place.step + place.step * ((tall or n > 0) and 0.02 or 0.2)
	local apart = wide * 0.35 -- as wide as the rows together: three times 0.3 and two gaps
	if card then y, apart = v.card.y + 56, B.LINE - wide * 0.3 end -- (their outer edges end where the line does)
	local at = B.ROWS
	for l, line in ipairs(lines) do
		for i, row in ipairs(line) do
			at = at + 1
			shown[at] = row
			-- Previous and Next leave the middle to the number of the page
			local dx = l == 1 and page and (i == 1 and -1 or 1) or i - (#line + 1) / 2
			move(v.rows[at], mid + dx * apart, y)
		end
		if l == 1 and page then
			if v.pageY ~= y then v.pageY = y Teleport({ Id = v.page, OffsetX = mid, OffsetY = y }) end
		end
		if #line > 0 or tall then y = y + place.step * 0.78 end
	end
	return shown, info, page, card
end

local function paintCard(v, row)
	local c = v.card
	local offer = row and row.card
	if not offer then
		if c.up then c.up = false SetAlpha({ Ids = c.ids, Fraction = 0, Duration = 0.12 }) set(v, c.title, "", WHITE) set(v, c.sub, "", SOFT) end
		return
	end
	local left = math.max(0, 1 - (clock() - offer.at) / B.WAIT)
	if not c.up then
		c.up = true
		SetAlpha({ Ids = c.ids, Fraction = 1, Duration = 0.15 })
		SetAlpha({ Id = c.dim, Fraction = 0.62, Duration = 0.15 })
		SetScaleX({ Id = c.back, Fraction = 0.6 })
		SetScaleY({ Id = c.back, Fraction = 0.92 })
		SetScaleX({ Id = c.back, Fraction = 0.66, Duration = 0.12 })
		SetScaleY({ Id = c.back, Fraction = 1, Duration = 0.12 })
		SetScaleX({ Id = c.time, Fraction = B.LINE / 480 * left })
	end
	local name = B.clean(offer.name)
	set(v, c.title, name, WHITE)
	if c.long ~= #name then c.long = #name ModifyTextBox({ Id = c.title, ScaleTarget = math.min(1, 11 / #name), ScaleDuration = 0 }) end -- (wide letters)
	set(v, c.sub, S().hold and "invites you to go on with a saved run" or "invites you to a co-op run", SOFT)
	SetScaleX({ Id = c.time, Fraction = B.LINE / 480 * left, Duration = 0.2 })
end

function B.paint()
	local v = B.view
	if not v then return end
	local h = S().hold
	local info, page, card
	v.shown, info, page, card = arrange(v, B.rows())
	paintCard(v, card)
	set(v, v.page, page or "", GOLD)
	set(v, v.note, B.notes(h) or "", GOLD)
	set(v, v.info, info and info.text or "", WHITE)
	if v.told ~= (info ~= nil) then v.told = info ~= nil SetAlpha({ Id = v.trim, Fraction = v.told and 1 or 0, Duration = 0.2 }) end
	-- what is being waited for breathes
	local wave = info and math.floor(clock() / 1.1) % 2 == 0
	if v.wave ~= wave then v.wave = wave SetAlpha({ Id = v.info, Fraction = wave and 0.55 or 1, Duration = 1.1 }) end
	for i, r in ipairs(v.rows) do
		local row = v.shown[i] or {}
		local can = row.press ~= nil
		if r.can ~= can then
			r.can = can
			if can then UseableOn({ Id = r.button.Id }) else UseableOff({ Id = r.button.Id }) end
		end
		local lit = v.over == i and can
		if r.lit ~= lit then r.lit = lit SetAlpha({ Ids = r.light, Fraction = lit and 1 or 0, Duration = 0.08 }) end
		local plain = can and 1 or row.text and 0.5 or 0
		if r.plain ~= plain then r.plain = plain SetAlpha({ Id = r.button.Id, Fraction = plain, Duration = 0.1 }) end
		set(v, r.text, row.text or "", row.soft and SOFT or lit and GREEN or row.gold and GOLD or WHITE)
		if r.right then set(v, r.right, (row.tag and row.tag .. "   " or "") .. (row.right or ""), row.soft and SOFT or row.plain and WHITE or GOLD) end
	end
	if v.tip then set(v, v.tip, B.page == "category" and "Gold names - the host's setting counts for everyone" or "", SOFT) end
	local party = B.party()
	set(v, v.head, #party > 0 and "Party" or "", WHITE)
	if v.lined ~= (#party > 0) then v.lined = #party > 0 SetAlpha({ Id = v.line, Fraction = v.lined and 1 or 0, Duration = 0.1 }) end
	for i, p in ipairs(v.party) do
		local who = party[i]
		if p.there ~= (who ~= nil) then p.there = who ~= nil SetAlpha({ Id = p.slab, Fraction = p.there and 1 or 0, Duration = 0.1 }) end
		local mine = who ~= nil and who.me == true
		if p.mine ~= mine then p.mine = mine SetAlpha({ Id = p.icon, Fraction = mine and 1 or 0, Duration = 0.1 }) end
		set(v, p.name, who and who.name or "", WHITE) -- (only "Ready" is green, or the two are hard to tell apart)
		set(v, p.state, who and (who.state .. (who.left and " " .. who.left or "")) or "", who and (who.state == "Ready" and MINT or who.left and GOLD) or SOFT)
	end
end

-- Pressed in: a little smaller for a moment, then back.
local function dent(r, k, t)
	SetScaleX({ Id = r.button.Id, Fraction = r.sx * k, Duration = t })
	SetScaleY({ Id = r.button.Id, Fraction = r.sy * k, Duration = t })
	ModifyTextBox({ Id = r.text, ScaleTarget = k, ScaleDuration = t })
end

-- (runs in the screen's own thread, so it can wait)
function B.press(screen, b)
	local v = B.view
	local row = v and v.screen == screen and v.shown and v.shown[b.MPRow]
	if not row or not row.press or v.pressing then return end
	v.pressing = true
	pcall(PlaySound, { Name = "/SFX/Menu Sounds/GeneralWhooshMENU" })
	local r = v.rows[b.MPRow]
	S().guard("lobbyDent", dent, r, 0.93, 0.05)
	wait(0.07)
	if B.view == v then S().guard("lobbyDent", dent, r, 1, 0.09) end
	wait(0.05)
	v.pressing = nil
	if B.view ~= v then return end
	S().guard("lobbyPress", row.press)
	S().guard("lobbyPaint", B.paint)
end

function B.over(button, on)
	local v = B.view
	if not v or button.Screen ~= v.screen then return end
	if on then v.over = button.MPRow elseif v.over == button.MPRow then v.over = nil end
	S().guard("lobbyPaint", B.paint)
end

-- ----------------------------------------------- the black screen of a saved run
function B.holdPlace()
	return { x = ScreenWidth / 2 + B.SHIFT - 300, y = 400, w = 600, step = 72, size = 24, group = "Combat_Menu_TraitTray_Overlay_Text",
		px = ScreenWidth - 440, py = 76, pw = 380, pstep = 48 }
end

function B.holdOpen()
	if B.holding or type(OnScreenOpened) ~= "function" or type(HandleScreenInput) ~= "function" then return false end
	local screen = { Name = "OnlineCoopLobby", Components = {}, FreezePlayerArgs = { DisableTray = true, DisableCodex = true, DisableInventory = true },
		SkipQuestStatusCheck = true, IgnoreOtherScreenInput = true }
	B.page, B.first = "main", 0
	OnScreenOpened(screen)
	B.holding = screen
	B.open(screen, B.holdPlace())
	thread(function() HandleScreenInput(screen) end)
	-- Stay offline while restoring a save until the player picks a transport.
    -- A passive Steam startup here can stall the game before a LAN join.
    net.savedOffline = not net.role and not (net.steam and net.steam.pending) or nil
    return true
end

function B.holdClose()
    net.savedOffline=nil
	local screen = B.holding
	if not screen then return end
	B.holding = nil
	if B.view then B.view.gen = S().gen end
	B.close()
	screen.KeepOpen = false
	OnScreenCloseStarted(screen)
	NotifyResultsTable["ScreenInput" .. screen.Name] = nil
	if notifyExistingWaiters then notifyExistingWaiters("ScreenInput" .. screen.Name) end
	OnScreenCloseFinished(screen)
end

-- ------------------------------------------------------- the co-op screen
-- The menu as a screen of its own, looking like the black one: in the Crossroads
-- the boon key opens it (it does nothing else there), in a run the Co-op tab.
local function free()
	return not S().hold and not S().loading and not S().talking() and not next(ActiveScreens or {}) and config.enabled ~= false
		and CurrentRun and CurrentRun.Hero and CurrentRun.Hero.ObjectId and not (SessionState and SessionState.InFlashback)
end

function B.atCamp()
	return CurrentHubRoom and CurrentHubRoom.BlockCombat and true or false
end

local function headline()
	if not net.role then return net.steam and net.steam.pending and "Opening..." or "Not connected" end
	local n = net.count()
	return (net.isHost() and "You host - %d of %d players" or "In a lobby - %d of %d players"):format(n, net.MAX_PLAYERS)
end

function B.menuOpen()
	if B.menu or not free() or clock() - (B.menuAt or -9) < 0.4 then return false end
	local screen = { Name = "OnlineCoopMenu", Components = {}, FreezePlayerArgs = { DisableTray = true, DisableCodex = true, DisableInventory = true }, SkipQuestStatusCheck = true, IgnoreOtherScreenInput = true }
	B.page, B.first = "main", 0
	OnScreenOpened(screen)
	B.menu, B.menuAt = screen, clock()
	local art = { gen = S().gen, ids = {} }
	screen.MPArt = art
	local group, x = "Combat_Menu_TraitTray_Overlay", ScreenWidth / 2
	local function add(id) art.ids[#art.ids + 1] = id return id end
	local dark = add(CreateScreenObstacle({ Name = "rectangle01", Group = group, X = x, Y = ScreenHeight / 2 }))
	SetScaleX({ Id = dark, Fraction = ScreenWidth / 480 * 1.1 })
	SetScaleY({ Id = dark, Fraction = ScreenHeight / 270 * 1.1 })
	SetColor({ Id = dark, Color = { 0, 0, 0, 1 } })
	SetAlpha({ Id = dark, Fraction = 0 })
	SetAlpha({ Id = dark, Fraction = B.atCamp() and 1 or 0.8, Duration = 0.15 }) -- (a run stays in sight)
	for _, id in ipairs(B.scene()) do add(id) end
	local words = group .. "_Text"
	local title = add(CreateScreenObstacle({ Name = "BlankObstacle", Group = words, X = x + B.SHIFT, Y = 84 }))
	text(title, "Co-op", 32, WHITE, "Center", 0, nil, "P22UndergroundSCLightTitling")
	art.line = add(CreateScreenObstacle({ Name = "BlankObstacle", Group = words, X = x + B.SHIFT, Y = 172 }))
	text(art.line, " ", 20, SOFT, "Center", 0, 700, "LatoItalic")
	-- Back closes it, too. (Not the key that opened it: still held down, it would
	-- count as pressed here at once. B.menuToggle hears that one.)
	local key = CreateScreenComponent({ Name = "BlankInteractableObstacle", Group = words, X = -3000, Y = -3000 })
	key.Screen, key.OnPressedFunctionName, key.ControlHotkeys = screen, "MP_LobbyKey", { "Cancel" }
	screen.Components.MPKey = key
	UseableOn({ Id = key.Id })
	add(key.Id)
	B.open(screen, B.menuPlace())
	pcall(PlaySound, { Name = "/SFX/Menu Sounds/GeneralWhooshMENULoud" })
	if net.steam and net.steam.listen and not net.role then S().guard("listen", net.steam.listen) end
	thread(function() HandleScreenInput(screen) end)
	return true
end

function B.menuPlace()
	local p = B.holdPlace()
	p.y, p.step = 330, 70
	p.tip = p.y + 8.1 * p.step
	return p
end

function B.menuClose()
	local screen = B.menu
	if not screen then return end
	B.menu, B.menuAt = nil, clock()
	B.close()
	if screen.MPArt.gen == S().gen then for _, id in ipairs(screen.MPArt.ids) do pcall(Destroy, { Id = id }) end end
	screen.Components = {}
	screen.KeepOpen = false
	OnScreenCloseStarted(screen)
	NotifyResultsTable["ScreenInput" .. screen.Name] = nil
	if notifyExistingWaiters then notifyExistingWaiters("ScreenInput" .. screen.Name) end
	OnScreenCloseFinished(screen)
end

-- Back: first out of a page, then out of the menu.
function B.menuKey(control)
	if B.menu and B.page ~= "main" and control == "Cancel" and not B.offer() then
        if B.page=="name" and B.letters then B.letters=nil
        else B.page, B.first = B.page=="category" and "settings" or "main", 0 end
		B.paint()
	else
		B.menuClose()
	end
end

function B.menuToggle()
	if not B.menu then
		if B.atCamp() then B.menuOpen() end
	elseif clock() - B.menuAt > 0.3 then
		B.menuClose()
	end
end

function B.menuFromTab()
	local v = B.view
	local screen = v and v.screen
	thread(function()
		if screen and TraitTrayScreenClose then TraitTrayScreenClose(screen) end
		for _ = 1, 20 do
			if not next(ActiveScreens or {}) then break end
			wait(0.05)
		end
		B.menuOpen()
	end)
end

function B.menuTick()
	local screen = B.menu
	if screen.MPArt.gen ~= S().gen or S().loading or S().hold then B.menuClose() return end
	local line = headline()
	if screen.MPLine ~= line then screen.MPLine = line ModifyTextBox({ Id = screen.MPArt.line, Text = line }) end
end

-- ------------------------------------------------------ an invite elsewhere
-- In the Crossroads and in a run a small card at the right edge tells of it. It
-- takes no controls away: the key it names opens the tab, right at the answer.
B.CARD = { w = 340, y = 330 }
local note
local function dropNote()
	local n = note
	note = nil
	if not n or n.gen ~= S().gen then return end
	if MP_Party and MP_Party.dropPrompts then MP_Party.dropPrompts({ n.key }) end
	for _, id in ipairs(n.ids) do pcall(Destroy, { Id = id }) end
end

local function showNote(offer)
	local c, group = B.CARD, "HUD_Main"
	local x = ScreenWidth - c.w / 2 - 24
	local n = { offer = offer, gen = S().gen, ids = {} }
	note = n
	local function add(id) n.ids[#n.ids + 1] = id return id end
	local function line(y, value, size, color, font)
		local id = add(CreateScreenObstacle({ Name = "BlankObstacle", Group = group, X = x, Y = c.y + y }))
		text(id, value, size, color, "Center", 0, c.w - 30, font)
		return id
	end
	local back = add(picture(group, x, c.y, "SpellSlot", 1, 0))
	SetScaleX({ Id = back, Fraction = c.w / 1000 })
	SetScaleY({ Id = back, Fraction = 0.56 })
	SetAlpha({ Id = back, Fraction = 0.92, Duration = 0.2 })
	line(-40, B.clean(offer.name), 20, WHITE)
	line(-14, "invites you to a co-op run", 16, SOFT, "LatoItalic")
	n.key = line(20, "{AT}  Answer", 18, WHITE)
	if MP_Party and MP_Party.addPrompt then pcall(MP_Party.addPrompt, n.key, "{AT}  Answer") end
	n.time = add(CreateScreenObstacle({ Name = "rectangle01", Group = group, X = x, Y = c.y + 50 }))
	SetScaleY({ Id = n.time, Fraction = 2 / 270 })
	SetColor({ Id = n.time, Color = GREEN })
	if B.seen ~= offer then
		B.seen = offer
		pcall(PlaySound, { Name = "/SFX/Menu Sounds/GeneralWhooshMENU" })
	end
end

function B.offerTick(t)
	local offer = not B.holding and not B.menu and B.offer()
	local show = offer and config.ShowHud ~= false and not S().hold and not S().loading and not S().talking() and not next(ActiveScreens or {})
		and CurrentRun and CurrentRun.Hero and CurrentRun.Hero.ObjectId
	if note and (not show or note.offer ~= offer or note.gen ~= S().gen) then dropNote() end
	if not show then return end
	if not note then showNote(offer) end
	if t < (note.next or 0) then return end
	SetScaleX({ Id = note.time, Fraction = (B.CARD.w - 60) / 480 * math.max(0, 1 - (t - offer.at) / B.WAIT), Duration = note.next and 0.2 or 0 })
	note.next = t + 0.2
end

-- ------------------------------------------------------- the boon screen's tab
function B.addTab(args)
	if type(args) ~= "table" or args.HideCloseButton or config.enabled == false then return end
	local over = args.OverwriteSelf or {}
	local own = over.ItemCategories or DeepCopyTable(ScreenData.TraitTrayScreen.ItemCategories)
	for _, c in ipairs(own) do if c.Name == B.TAB then return end end
	own[#own + 1] = { Name = B.TAB, BackgroundAnimation = "GUI\\HUD\\TraitTrayBacking_NoHeader", GameStateRequirements = {}, DisplayFunctionName = "MP_LobbyTab", OpenedOnce = true }
	over.ItemCategories = own
	if B.offer() then args.DefaultCategoryIndex = #own end -- (an invite waits for its answer)
	args.OverwriteSelf = over
	return true
end

function B.nameTab(screen)
	local button = screen and not screen.Closing and screen.Components["Category" .. B.TAB]
	if button then
		CreateTextBox({ Id = button.Id, Text = "Co-op", Font = "P22UndergroundSCMedium", FontSize = 20, Color = { 1, 1, 1, 1 }, Justification = "Center",
			Width = 100, OutlineColor = { 0.113, 0.113, 0.113, 1 }, OutlineThickness = 2, ShadowColor = { 0, 0, 0, 1 }, ShadowOffset = { 0, 2 } })
	end
end

function B.drawTab(screen)
	B.page, B.first = "main", 0
	-- beside the game's own column of icons, the party below
	local top = 205 + (ScreenCenterNativeOffsetY or 0) * 2
	B.open(screen, { tab = true, x = 134, y = top, w = 310, step = 48, size = 19, lift = 10, group = "HUD_Main", px = 124, py = top + 190, pw = 330, pstep = 40 })
end

-- ------------------------------------------------------------------ each frame
local hint
local function dropHint()
	if hint and hint.gen == S().gen then pcall(Destroy, { Id = hint.id }) end
	hint = nil
end

function B.hintTick(t)
	local hub = CurrentHubRoom
	if hub ~= B.hub then B.hub, B.hubAt = hub, t end
	local show = hub and B.atCamp() and config.ShowHud ~= false and not S().loading and not S().talking() and not next(ActiveScreens or {}) and t - B.hubAt > 2
	if show and not hint then
		local id = CreateScreenObstacle({ Name = "BlankObstacle", Group = "HUD_Main", X = 60, Y = ScreenHeight - 60 })
		text(id, "{AT}  Co-op", 20, WHITE)
		if MP_Party and MP_Party.addPrompt then pcall(MP_Party.addPrompt, id, "{AT}  Co-op") end
		hint = { id = id, gen = S().gen }
	elseif hint and not show then
		dropHint()
	end
end

function B.tick()
	local t = clock()
	B.keepInvites()
	B.tell()
	if not B.holding then
		S().guard("lobbyHint", B.hintTick, t)
		S().guard("lobbyOffer", B.offerTick, t)
	end
	if B.menu then S().guard("lobbyMenu", B.menuTick) end
	local v = B.view
	if not v then return end
	if B.holding then v.gen = S().gen end -- the room is counted while it waits
	if v.gen ~= S().gen then
		B.view = nil
		return
	end
	if v.place.tab then
		local screen = v.screen
		local category = not screen.Closing and screen.ItemCategories and screen.ItemCategories[screen.ActiveCategoryIndex]
		if screen.Closing or not category or category.Name ~= B.TAB then B.close() return end
	end
	if t >= (v.next or 0) then v.next = t + 0.2 S().guard("lobbyPaint", B.paint) end
end

function B.install(hook)
	game.MP_LobbyPress = function(screen, button) B.press(screen, button) end
	game.MP_LobbyOver = function(button) B.over(button, true) end
	game.MP_LobbyOff = function(button) B.over(button, false) end
	game.MP_LobbyTab = function(screen) S().guard("lobbyTab", B.drawTab, screen) end
	game.MP_LobbyKey = function(screen)
		local name = type(NotifyResultsTable) == "table" and NotifyResultsTable["ScreenInput" .. screen.Name]
		S().guard("lobbyKey", B.menuKey, name)
	end
	if type(game.OnControlPressed) == "function" then
		game.OnControlPressed({ "AdvancedTooltip", function()
			if (B.menu or B.atCamp()) and IsInputAllowed({}) then S().guard("lobbyMenuKey", B.menuToggle) end
		end })
	end
	if type(game.ShowTraitTrayScreen) == "function" then
		hook("ShowTraitTrayScreen", function(base, ...)
			if B.atCamp() and config.enabled ~= false then S().guard("lobbyMenuOpen", B.menuOpen) return end
			return base(...)
		end)
	end
	if type(game.OpenTraitTrayScreen) ~= "function" or type(game.TraitTrayScreenSetupTabs) ~= "function" then return end
	hook("OpenTraitTrayScreen", function(base, args, ...)
		if type(args) ~= "table" then args = {} end
		S().guard("lobbyAddTab", B.addTab, args)
		return base(args, ...)
	end)
	hook("TraitTrayScreenSetupTabs", function(base, screen, ...)
		local res = table.pack(base(screen, ...))
		S().guard("lobbyNameTab", B.nameTab, screen)
		return table.unpack(res, 1, res.n)
	end)
	-- the game clears a tab's icons itself; these buttons are the mod's
	for _, name in ipairs({ "TraitTrayScreenRemoveItems", "TraitTrayScreenClose" }) do
		if type(game[name]) == "function" then
			hook(name, function(base, screen, ...)
				if B.view and B.view.screen == screen then S().guard("lobbyClose", B.close) end
				return base(screen, ...)
			end)
		end
	end
end

return B
