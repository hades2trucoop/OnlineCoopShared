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

---@module 'config'
local stored = chalk.auto 'config.lua'
public.config = stored
-- Chalk goes through the whole list, and makes new objects for it, each time a
-- setting is read: dozens of megabytes a second in a fight, and a stutter every
-- time the game cleared them away. So each is read once and kept; Sync.tick asks
-- again now and then, in case something else has changed one.
local kept, NONE = {}, {}
config = setmetatable({}, {
	__index = function(_, k)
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
function MP_FreshConfig() kept = {} end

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
