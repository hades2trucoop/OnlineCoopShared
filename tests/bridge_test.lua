-- Where CoopSteam.dll comes from: the mod's own folder first, then beside the game. As in Hell2Modding,
-- package.loadlib throws and require searches package.cpath.
local function api() end
local seen
local function run(o)
 seen={}
 local env=setmetatable({MP_Net={DEFAULT_PORT=27777}},{__index=_G})
 env._PLUGIN={plugins_mod_folder_path=o.dir}
 if not o.bare then env.package={loaded={},cpath="GAME\\?.dll",loadlib=function() error("package.loadlib() is not available") end} end
 env.require=function(n) assert(n=="CoopSteam") local p=env.package local path=rawget(env,"package") and p.cpath or "GAME\\?.dll" seen[#seen+1]=path
  if o.loaded then return api end
  if o.at and path:gsub("%?",n)==o.at then return api end error("module 'CoopSteam' not found") end
 pcall(assert(load(files["net/steam.lua"],"@steam","t",env)))
 if not o.bare then assert(env.package.cpath=="GAME\\?.dll","search path not put back") end
 return env.MP_Net
end
local own="C:\\Pro files\\plugins\\Team-Mod\\CoopSteam.dll"
local N=run{dir="C:/Pro files/plugins/Team-Mod",at=own} assert(N.steam and N.steamFrom=="mod folder" and #seen==1,seen[1])
N=run{dir="C:/Pro files/plugins/Team-Mod",at="GAME\\CoopSteam.dll"} assert(N.steam and N.steamFrom=="game folder" and #seen==2)
N=run{at="GAME\\CoopSteam.dll"} assert(N.steam and N.steamFrom=="game folder" and #seen==1)
N=run{dir="x",at="GAME\\CoopSteam.dll",bare=true} assert(N.steam)
N=run{dir="x",loaded=true} assert(N.steam)
N=run{dir="x"} assert(not N.steam and N.steamProblem)
print("bridge passed")
