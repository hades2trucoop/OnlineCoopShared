-- Charon's contract is an ExitDoor. Leave its boss, payment, and return
-- presentation to the game. Only the offer belongs to the shared route.
local C = {}
MP_Contract = C
local net = MP_Net
local function sync() return MP_Sync end
local function unlocked()
    return NamedRequirementsData and NamedRequirementsData.InfernalContractUnlocked
        and IsGameStateEligible(nil,{NamedRequirements={"InfernalContractUnlocked"}})==true or false
end
local nextCheck, lastRun, mine = 0
function C.state(state,t)
    if t>=nextCheck or lastRun~=CurrentRun then
        nextCheck,lastRun=t+1,CurrentRun
        mine=unlocked()
    end
    state.zag=mine
end
local function missing()
    local slots={}
    for slot in pairs(net.players) do
        if slot~=1 then
            local r=sync().remote[slot]
            if not r or r.zag~=true then slots[#slots+1]=sync().own.playerName(slot) end
        end
    end
    if #slots>0 then return table.concat(slots,", ") end
end
function C.receive(from,m)
    if from~=1 or net.isHost() or type(m.rk)~="string" or m.run~=sync().route.runId then return end
    C.decision={rk=m.rk,ok=m.ok==true,why=m.why}
end
function C.resend()
    if net.isHost() and C.last and C.last.run==sync().route.runId and CurrentRun
        and C.last.rk==sync().own.roomKey(CurrentRun.CurrentRoom) then net.sendEvent(C.last) end
end
function C.spawn(base,room,...)
    local s=sync()
    if not net.isActive() or not s.route.runId or config.FollowHostRoute==false or not room then return base(room,...) end
    local data=RoomData[room.Name] or room
    if not data.ZagContractDestinationId then return base(room,...) end
    local key=s.own.roomKey(room)
    local allow,why
    if net.isHost() then
        allow=room.ZagreusContractSuccess==true and unlocked()
        if allow then
            why=missing()
            if why then allow=false end
        end
        C.last={e="zagOffer",run=s.route.runId,rk=key,ok=allow,why=why}
        net.sendEvent(C.last)
    else
        local co,main=coroutine.running()
        local deadline=net.now()+4
        while co and not main and (not C.decision or C.decision.rk~=key)
            and net.isActive() and net.now()<deadline and CurrentRun.CurrentRoom==room do
            (waitUnmodified or wait)(0.05,"OnlineCoopContract")
        end
        if not CurrentRun or CurrentRun.CurrentRoom~=room then return end
        local msg=C.decision
        if msg and msg.rk==key then allow,why=msg.ok and unlocked(),msg.why end
    end
    room.ZagreusContractSuccess=allow==true
    if type(why)=="string" then s.notify("Contract unavailable for "..why:sub(1,90),"zag"..key) end
    if allow then return base(room,...) end
end
function C.block(door)
    if not door or door.Name~="ZagContract" or not net.isActive() or not sync().route.runId then return end
    if not unlocked() or not CurrentRun.CurrentRoom.ZagreusContractSuccess then return "Contract unavailable" end
    if net.isHost() then
        local names=missing()
        if names then return "Contract unavailable for "..names end
    end
end
-- Zagreus revives at zero HP. A spectator cannot supply the missing hit.
function C.zag(r,u)
    return r.ref and r.ref.Name=="C_Boss01" and not r.ref.Leaving and u.Name=="Zagreus"
        and u.IsBoss and u.MPReg==r.key and u.Phases==2 and u.AIEndHealthThreshold==0
        and (u.CurrentPhase==1 or u.CurrentPhase==2)
end
function C.follow(r,u,hostPhase,cleared)
    if not C.zag(r,u) or u.MPFinishing or not u.Health or u.Health<=0 then return end
    -- A heartbeat can confirm only the first transition. The last hit
    -- needs a matching kill or completed-encounter message.
    if not cleared and (hostPhase~=2 or u.CurrentPhase~=1) then return end
    u.MPFinishing=true
    thread(sync().finishSoon,r,u)
end
C.events={zagOffer=C.receive}
return C
