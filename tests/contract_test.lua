if not files["game/contract.lua"] then return end
local function world(i)
 local e=setmetatable({},{__index=_G})
 e.config={} e.NamedRequirementsData={InfernalContractUnlocked={}} e.open=true
 e.IsGameStateEligible=function() return e.open end
 e.RoomData={Shop={ZagContractDestinationId=8}}
 e.CurrentRun={CurrentRoom={Name="Shop"}}
 e.MP_Net={players={[1]={},[2]={},[3]={}},isHost=function() return i==1 end,isActive=function() return true end,
    sendEvent=function(m) e.sent=m end,now=function() return 0 end}
 e.MP_Sync={remote={[2]={zag=true},[3]={zag=true}},route={runId=3},own={playerName=function(slot) return "P"..slot end,roomKey=function() return "3:5:Shop" end},notify=function(text) e.text=text end}
 e.c=assert(load(files["game/contract.lua"],"contract","t",e))()
 function e.spawn(room) e.created=room.ZagreusContractSuccess end
 return e
end
for _,rolled in ipairs({true,false}) do
 for _,allowed in ipairs({true,false}) do
    local h=world(1)
    h.MP_Sync.remote[3].zag=allowed
    h.CurrentRun.CurrentRoom.ZagreusContractSuccess=rolled
    h.c.spawn(h.spawn,h.CurrentRun.CurrentRoom)
    assert((h.created==true)==(rolled and allowed))
    for i=2,3 do
        local g=world(i)
        g.open=i==2 or allowed
        local state={} g.c.state(state,0) assert(state.zag==g.open)
        g.CurrentRun.CurrentRoom.ZagreusContractSuccess=not rolled
        g.c.receive(1,h.sent)
        g.c.receive(3,{run=3,rk=h.sent.rk,ok=not h.sent.ok})
        g.c.receive(1,{run=1,rk=h.sent.rk,ok=not h.sent.ok})
        g.c.spawn(g.spawn,g.CurrentRun.CurrentRoom)
        assert(g.created==h.created and g.text==h.text)
        if rolled and not allowed then assert(g.text:find("P3")) end
    end
    if rolled and allowed then
        h.MP_Sync.remote[3]=nil
        assert(h.c.block({Name="ZagContract"}):find("P3"))
        assert(not h.c.block({Name="ExitDoor"}))
    end
 end
end

local w=world(3)
local r={ref={Name="C_Boss01"},key="contract"}
local u={Name="Zagreus",MPReg=r.key,IsBoss=true,Phases=2,CurrentPhase=1,AIEndHealthThreshold=0,Health=1}
local hits=0
w.MP_Sync.finishSoon=function(room,boss) assert(room==r and boss==u) hits=hits+1 end
w.thread=function(fn,...) fn(...) end
w.c.follow(r,u,1,false) assert(hits==0)
w.c.follow(r,u,2,false) w.c.follow(r,u,2,false) assert(hits==1)
u.MPFinishing=nil u.CurrentPhase=2 u.Health=14850
w.c.follow(r,u,2,false) assert(hits==1)
r.ref.Leaving=true w.c.follow(r,u,nil,true) assert(hits==1)
r.ref.Leaving=false u.MPReg="old" w.c.follow(r,u,nil,true) assert(hits==1)
u.MPReg=r.key w.c.follow(r,u,nil,true) assert(hits==2)
