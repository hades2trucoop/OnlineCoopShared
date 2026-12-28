-- Steam IDs always travel as strings to preserve all 64 bits.
local Net=MP_Net
local gc=collectgarbage
local function protect(fn,...)
 local running=type(gc)=="function" and gc("isrunning")
 if running then gc("stop") end
 local function finish(...)
  if running then gc("restart") end
  return ...
 end
 return finish(pcall(fn,...))
end
local ok,api=protect(require,"CoopSteam")
if not ok or type(api)~="function" then
 Net.steamProblem="Steam bridge missing. Install CoopSteam.dll beside Hades2.exe."
 return
end
-- CoopSteam.dll hands its answers over through lua52.dll, a second copy of the
-- Lua code beside the game's own. When the game's garbage collector was due
-- right then, that copy ran a step of it and freed memory that belongs to the
-- game's Lua: EXCEPTION_ACCESS_VIOLATION in luaH_free, at any moment of an
-- online session. The collector rests during each call instead.
local raw=api
local function back(ok,...)
 if not ok then error((...),0) end
 return ...
end
function api(...)
 return back(protect(raw,...))
end
local steam={api=api}
Net.steam=steam
local bridge={}
function bridge:sendto(data,id)
 if api("send",id,data) then return #data end
 return nil,"Steam peer unavailable"
end
function bridge:receivefrom()
 local data,id=api("receive")
 if data then return data,id,Net.DEFAULT_PORT end
 return nil,"timeout"
end
function bridge:close()
 api("close")
end
local function status(s)
 Net.status=s
 if Net.onLog then Net.onLog(s) end
end
function steam.start(action)
 if Net.role or steam.pending then return end
 local r=api(action)
 if r~="ok" then status(r or "Steam unavailable"); return end
 steam.pending=true
 status(action=="host" and "Creating private Steam lobby..." or "Joining Steam lobby...")
end
function steam.friends()
 local list={}
 for i=0,1999 do
  local id,name=api("friend",tostring(i))
  if not id then break end
  if name then list[#list+1]={id=id,name=name:gsub("[%c#]"," ")} end
 end
 return list
end
function steam.sendInvite(id)
 status(api("sendinvite",id) or "Steam invite unavailable")
end
function steam.enable()
 local r=api("enable")
 status(r=="ok" and "Waiting for Steam invite" or r)
end
function steam.invite()
 local r=api("invite")
 if r~="ok" then status(r) else status("Hosting on Steam") end
end
function steam.cancel()
 api("close");steam.pending=false;status("Offline")
end
local nextPoll=0
function steam.tick()
 if Net.role and not Net.viaSteam then return end
 local t=Net.now()
 if t<nextPoll then return end
 nextPoll=t+(Net.viaSteam and 0.03 or steam.pending and 0.1 or 0.4)
 local event,id=api("poll")
 if event=="invite" then
  if not steam.pending then steam.start("join") end
 elseif event=="error" then
  steam.pending=false
  if Net.viaSteam then Net.stop(true) end
  status(id)
 elseif event=="host" or event=="guest" then
  if not steam.pending then api("close");return end
  steam.pending=false
  if event=="host" then
   Net.host(Net.DEFAULT_PORT,config.PlayerName,bridge)
  else
   Net.join(id,Net.DEFAULT_PORT,config.PlayerName,bridge)
  end
 end
end
