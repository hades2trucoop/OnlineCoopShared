---@meta _
-- Hades II Online Co-op - entry point (Hell2Modding + ENVY + ModUtil template layout)

---@diagnostic disable-next-line: undefined-global
local mods = rom.mods

---@module 'LuaENVY-ENVY-auto'
mods['LuaENVY-ENVY'].auto()
---@diagnostic disable: lowercase-global

---@diagnostic disable-next-line: undefined-global
rom = rom
---@diagnostic disable-next-line: undefined-global
_PLUGIN = _PLUGIN

---@module 'game'
game = rom.game
---@module 'game-import'
import_as_fallback(game)

---@module 'SGG_Modding-ModUtil'
modutil = mods['SGG_Modding-ModUtil']
---@module 'SGG_Modding-Chalk'
chalk = mods['SGG_Modding-Chalk']
---@module 'SGG_Modding-ReLoad'
reload = mods['SGG_Modding-ReLoad']

-- The game draws the countdown of the Vow of Time, and the run's clock, right
-- where the party panel is. Both go up into the free corner above it. The layout
-- is read once, as the game starts; the file itself stays as it is.
pcall(function()
	local sjson = mods['SGG_Modding-SJSON']
	sjson.hook(rom.path.combine(rom.paths.Content(), 'Game/GUI/InGameUI.sjson'), function(data)
		local ui = type(data) == "table" and data.InGameUI
		if type(ui) ~= "table" then return end
		if type(ui.ElapsedBiomeTimeText) == "table" then ui.ElapsedBiomeTimeText.Y = 26 end
		if type(ui.ElapsedRunTimeText) == "table" then ui.ElapsedRunTimeText.X, ui.ElapsedRunTimeText.Y = 1640, 26 end
	end)
end)

-- The mod's version in the corner of the title screen, in the game's own lettering.
pcall(function()
	local sjson = mods['SGG_Modding-SJSON']
	sjson.hook(rom.path.combine(rom.paths.Content(), 'Game/GUI/MainMenuScreen.sjson'), function(data)
		local ui = type(data) == "table" and data.MainMenuScreen
		if type(ui) ~= "table" then return end
		MP_TitleText(ui)
	end)
end)
function MP_TitleText(ui)
	ui.UpdateTitleText = {
		X = 1890, Y = 1052, Scale = 1, HelpTextId = "Online Co-op " .. MP_Net.MOD_VERSION,
		Justification = "Right", VerticalJustification = "Center", TextJustification = "Right",
		Font = "P22UndergroundSCMedium", FontSize = 21,
		TextRed = 0.812, TextGreen = 0.792, TextBlue = 0.29, TextAlpha = 1,
		OutlineThickness = 0, ShadowRed = 0, ShadowGreen = 0, ShadowBlue = 0, ShadowOffsetY = 3, ShadowAlpha = 1, ShadowBlur = 0,
		FadeOpacity = 0, FadeTarget = 1, FadeDelayMin = 1.7, FadeDelayMax = 1.71, FadeSpeed = 4,
	}
end

---@module 'config'
local stored = chalk.auto 'config.lua'
public.config = stored
-- Chalk goes through the whole list, and makes new objects for it, each time a
-- setting is read: dozens of megabytes a second in a fight, and a stutter every
-- time the game cleared them away. So each is read once and kept; Sync.tick asks
-- again now and then, in case something else has changed one.
local kept, NONE = {}, {}
-- The rules of a game must not change while it is being played. When a save is
-- loaded every rule is kept as it was at the main menu; a change made later is
-- stored and counts after the next visit there.
MP_FREE = { version = true, enabled = true, PlayerName = true, HostPort = true, JoinAddress = true, AutoConnect = true,
	EnableOverlayUI = true, MenuAutoCloseSeconds = true }
local fixed
local function playing() return rom.game.CurrentRun ~= nil end
local function fix()
	fixed = {}
	for k in pairs(stored) do if not MP_FREE[k] then fixed[k] = stored[k] end end
end
-- what is stored, also when it doesn't count yet
function MP_StoredConfig(k) return stored[k] end
function MP_ConfigFixed() return fixed ~= nil end
config = setmetatable({}, {
	__index = function(_, k)
		if fixed == nil and playing() then fix() end
		if fixed and not MP_FREE[k] then return fixed[k] end
		local v = kept[k]
		if v == nil then
			v = stored[k]
			if v == nil then v = NONE end
			kept[k] = v
		end
		if v == NONE then return nil end
		return v
	end,
	__newindex = function(_, k, v)
		stored[k] = v
		kept[k] = nil
	end,
})
function MP_FreshConfig()
	kept = {}
	if fixed and not playing() then fixed = nil end
end

-- networking does not depend on the game being loaded
import 'net/codec.lua'
import 'net/net.lua'
-- rom.socket is documented but missing in Hell2Modding 1.0.112; require works
MP_Net.init(rom.socket or require('socket'), MP_Codec)

local function on_ready()
	if config.enabled == false then return end
	mod = modutil.mod.Mod.Register(_PLUGIN.guid)
	import 'ready.lua'
end

local function on_reload()
	if config.enabled == false then return end
	import 'reload.lua'
end

local loader = reload.auto_multiple()

modutil.once_loaded.game(function()
	loader.load("early", on_ready, on_reload)
end)
