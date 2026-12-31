-- Another version is turned away with what to do, and settings stay as they were while a save is loaded.
local clock=100
local function side(ip)
 local env=setmetatable({},{__index=_G}) env.queue={}
 local socket={gettime=function() return clock end}
 function socket.udp4() local s={} function s:settimeout() end function s:setsockname() return true end function s:close() end function s:getsockname() return "0.0.0.0",1 end
  function s:receivefrom() local p=table.remove(env.queue,1) if p then return p[1],p[2],p[3] end return nil,"timeout" end
  function s:sendto(d,to,port) env.wire[to].queue[#env.wire[to].queue+1]={d,ip,27777} return #d end return s end
 socket.udp=socket.udp4
 for _,f in ipairs{"net/codec.lua","net/net.lua"} do assert(load(files[f],"@"..f,"t",env))() end
 env.MP_Net.init(socket,env.MP_Codec) return env
end
local function meet(hostV,guestV,oldHost)
 local h,g=side("10.0.0.1"),side("10.0.0.2") local wire={["10.0.0.1"]=h,["10.0.0.2"]=g} h.wire,g.wire=wire,wire
 h.MP_Net.MOD_VERSION,g.MP_Net.MOD_VERSION=hostV,guestV
 assert(h.MP_Net.host(27777,"Host")) assert(g.MP_Net.join("10.0.0.1",27777,"Guest"))
 for _=1,60 do clock=clock+0.1 h.MP_Net.pump() g.MP_Net.pump() end
 return h.MP_Net,g.MP_Net
end
local h,g=meet("0.9.81","0.9.81") assert(g.mySlot==2 and h.count()==2 and not g.refused,"the same version has to get in")
h,g=meet("0.9.81","0.9.80") assert(h.count()==1 and not g.role) assert(g.status=="Update Online Co-op to 0.9.81 to join this host. You have 0.9.80",g.status) assert(g.refused.version and h.turnedAway.version=="0.9.80")
h,g=meet("0.9.81","0.10.0") assert(h.count()==1 and g.status:find("The host has to update Online Co-op to 0.10.0",1,true),g.status)
assert(h.compareVersions("0.9.9","0.9.10")==-1 and h.compareVersions("1.0","0.9.99")==1 and h.compareVersions("0.9.81","0.9.81")==0)
-- a host of before 0.9.81 lets everyone in without naming its version
do local real=files["net/net.lua"] files["net/net.lua"]=real:gsub("msg%.v ~= Net%.PROTOCOL or msg%.mv ~= Net%.MOD_VERSION","msg.v ~= Net.PROTOCOL"):gsub("mv = Net%.MOD_VERSION, c = cn","c = cn")
 local old=side("10.0.0.1") files["net/net.lua"]=real local new=side("10.0.0.2") local wire={["10.0.0.1"]=old,["10.0.0.2"]=new} old.wire,new.wire=wire,wire
 old.MP_Net.host(27777,"Host") new.MP_Net.join("10.0.0.1",27777,"Guest") for _=1,60 do clock=clock+0.1 old.MP_Net.pump() new.MP_Net.pump() end
 assert(not new.MP_Net.role and new.MP_Net.refused.version and new.MP_Net.status:find("The host has to update",1,true),new.MP_Net.status) assert(old.MP_Net.count()==1,"left behind in the old lobby") end
print("versions passed")
