local src=io.open("test.lua"):read("*a")
local cut_at=src:find("for _,count in ipairs%({2,3,4}%) do")
assert(load(src:sub(1,cut_at-1)..[==[
queue,peers,loss={}, {}, 0
for i=1,2 do
    local p=peer(i) peers[i]=p
    if i==1 then assert(p.MP_Net.host(27777,"P1")) else assert(p.MP_Net.join("10.0.0.1",27777,"P2")) end
    advance(25)
end
for _,p in ipairs(peers) do p.prime() end
local g=peers[2]
local u=g.unit
local p=g.pos[u.ObjectId]
local function rx(n,x,attack,phase,reliable)
    g.MP_Guard.receive(1,{e=reliable and "guard" or "guardPose",rk=u.MPReg,sk=u.MPSpawnKey,x=x,y=1,a=0,seq=n,attack=attack,phase=phase,target=2},reliable)
end
assert(u.FollowGuard)
local initial=p.X
rx(1,initial+900,0,"idle",false)
g.MP_Guard.tick()
local jump=p.X-initial
for i=1,18 do g.MP_Guard.tick() end
local rest=p.X
rx(5,rest,1,"idle",false)
rx(2,initial,1,"windup",true)
local rewind=math.abs(rest-p.X)
print("GUARD correction",jump,"stale rewind",rewind,"converged",rest-initial)
if verifyGuard then
    assert(jump<=100 and jump>0)
    assert(math.abs(rest-initial-900)<2)
    assert(rewind<1 and not u.WarnAt)
    rx(6,rest,2,"windup",true)
    assert(u.WarnAt)
    rx(7,rest+5,2,"windup",false)
    assert(u.WarnAt)
end
]==],"@guard_probe","t"))()
