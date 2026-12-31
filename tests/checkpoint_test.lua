local src=io.open("test.lua"):read("*a")
local cut=src:find("for _,count in ipairs%({2,3,4}%) do")
assert(load(src:sub(1,cut-1)..[==[
for _,count in ipairs({2,3,4}) do
    queue,peers,loss={}, {}, 0
    for i=1,count do
        local p=peer(i) peers[i]=p
        if i==1 then assert(p.MP_Net.host(27777,"P1")) else assert(p.MP_Net.join("10.0.0.1",27777,"P"..i)) end
        advance(25)
    end
    for i,p in ipairs(peers) do
        p.CurrentRun.CurrentRoom.Encounter={Name="Boss",EncounterType="Boss",MPHost={roster=count,scale=2.25}}
        p.prime()
        p.EnemyData.Chronos={}
        local u={Name="Chronos",ObjectId=470+i,AIStageActive=1,IsBoss=true,MaxHealth=500,Health=500,ActivationFinished=true,WeaponName="ChronosSwingRight"}
        p.pos[u.ObjectId]={X=i*20,Y=55,angle=30}
        p.SetupUnit(u)
        p.boss=u
        assert(u.MaxHealth==1125,"host multiplier")
    end
    local h,g=peers[1],peers[2]
    local s=h.MP_Sync
    local z=g.MP_Sync
    local scope=assert(s.checkScope())
    local u=h.boss
    local key=h.MP_Combat.stageKey(u)
    s.remote[2]={ir=true,fr=s.own.runTag(),dp=s.own.depth(),m="F_Combat08",t=now,talk=true}
    s.checkBoss(u,key,now)
    local c=u.Checkpoint
    assert(c and not c.open)
    local ack={key=u.CombatKey,stage=key,scope=scope,seq=0,rk=s.room.key}
    h.MP_Combat.ready(2,ack)
    assert(not c.acks[2])
    ack.seq=c.seq
    h.MP_Combat.ready(2,ack)
    assert(c.acks[2])
    local ev={key=u.CombatKey,stage=key,scope=scope,seq=5,open=true,e="bossGate"}
    z.checkEvent(1,ev)
    local a=assert(g.boss.Checkpoint)
    ev.seq=4 ev.open=nil z.checkEvent(1,ev)
    ev.seq=5 z.checkEvent(1,ev)
    ev.seq=6 ev.scope="other" z.checkEvent(1,ev)
    assert(g.boss.Checkpoint==a and a.open)
    ev.scope=scope ev.seq=5 ev.e="bossSnapshot" ev.hp=60 ev.mh=100
    z.checkEvent(1,ev) assert(g.boss.Health==675)
    ev.hp=80 z.checkEvent(1,ev) assert(g.boss.Health==675)
    ev.hp=0 z.checkEvent(1,ev) assert(g.boss.Health==675)
    ev.e="bossHp" ev.hp=65 ev.mh=100 z.checkEvent(1,ev) assert(g.boss.Health==675)
    ev.hp=50 z.checkEvent(1,ev) assert(g.boss.Health==675,"corrected too soon")
    ev.hp=65 z.checkEvent(1,ev) ev.hp=50 z.checkEvent(1,ev) assert(g.boss.Health==675,"not twice in a row")
    z.checkEvent(1,ev) assert(g.boss.Health<675,"health not corrected "..g.boss.Health)
    local low=g.boss.Health ev.hp=90 z.checkEvent(1,ev) z.checkEvent(1,ev) assert(g.boss.Health==low,"went up")
    ev.stage="x" ev.hp=1 z.checkEvent(1,ev) z.checkEvent(1,ev) assert(g.boss.Health==low,"other stage")
    ev.stage=key
    -- the host's boss is a stage further: this one is freed after three seconds
    g.boss.CurrentPhase,ev.ph=nil,nil ev.ai=(g.boss.AIStageActive or 1)+1
    z.checkEvent(1,ev) assert(g.boss.MPHostAt.ai==ev.ai,"stage not noted") ev.ai=nil
    local p=s.remote[2]
    p.talk=false p.dn=true c.acks={}
    s.checkBoss(u,key,now)
    assert(c.open,"fallen held barrier")
    u.AIStageActive=2 p.dn=false
    s.checkBoss(u,h.MP_Combat.stageKey(u),now)
    assert(u.Checkpoint.seq>c.seq)
    h.MP_Net.players[2]=nil
    s.checkBoss(u,h.MP_Combat.stageKey(u),now)
    assert(u.Checkpoint.open)
    -- somebody who has beaten him already isn't waited for at his next stages
    h.MP_Net.players[2]={name="P2"} u.AIStageActive=3
    s.remote[2]={ir=true,fr=s.own.runTag(),dp=s.own.depth(),m="F_Combat08",t=now}
    s.checkBoss(u,h.MP_Combat.stageKey(u),now) assert(not u.Checkpoint.open,"didn't wait for a friend who still fights")
    s.beatenBy(u,2) s.checkBoss(u,h.MP_Combat.stageKey(u),now) assert(u.Checkpoint.open or count>2,"waited for one who is through")
    -- his stage ends while he waits: the wait is over, and no attack begins any more
    u.AIStageActive,u.MPBeatenBy,u.ActivationFinished=4,nil,true
    s.remote[2].t=now s.checkBoss(u,h.MP_Combat.stageKey(u),now) s.room.pendingUntil=now+60
    local out local co=coroutine.create(function() out=s.barrier(u) end)
    assert(coroutine.resume(co)) assert(out==nil,"didn't wait at all")
    u.ReachedAIStageEnd=true assert(coroutine.resume(co)) assert(out==true and coroutine.status(co)=="dead","still waiting after his stage was over")
    local struck local base=h.MP_Combat.attackBase
    local data={WeaponName="ChronosRadial3"} local r
    co=coroutine.create(function() r=h.DoAttack(u,data) end) assert(coroutine.resume(co))
    assert(r==true and data.ForcedEarlyExit,"began an attack in a stage that was over")
    u.ReachedAIStageEnd=nil
    -- a guest's boss opens the fight with the host's, however long the host still waits for a slow loader
    local at,old=1000,{z.hostInRoom,g.MP_Net.now,z.room.begun}
    local gu=g.boss gu.ReachedAIStageEnd,gu.InTransition,gu.IsDead,gu.ActivationFinished,gu.MPBeatenBy=nil,nil,nil,nil,nil
    local here,asked=true,0 z.hostInRoom=function() return here end z.room.begun=nil z.room.pendingUntil=nil
    local send=g.MP_Net.sendEvent g.MP_Net.sendEvent=function(m,...) if m.e=="onFeet" then asked=asked+1 return end return send(m,...) end
    local wait0=g.wait g.wait=function(n) now=now+(n or 0) return coroutine.yield() end
    local function wake(x,n) for i=1,n do if coroutine.status(x)=="dead" then return end assert(coroutine.resume(x)) end end
    local first=coroutine.create(function() z.barrier(gu) end) wake(first,500)
    assert(coroutine.status(first)~="dead","the guest's boss attacked before the host's") assert(asked>1,"never asked the host "..asked)
    z.room.begun={[gu.CombatKey]=true} wake(first,300) assert(coroutine.status(first)=="dead","waited on although the host's has begun")
    z.room.begun=nil here=false first=coroutine.create(function() z.barrier(gu) end) wake(first,300) assert(coroutine.status(first)=="dead","waited for a host who isn't there")
    -- he waits for a slow loader once, not again at every attack
    local mf=z.missingFromRoom z.missingFromRoom=function() return {"Circe"} end z.room.gaveUp=nil
    local function rounds() local n=0 local x=coroutine.create(function() z.barrier(gu) end) while coroutine.status(x)~="dead" and n<2000 do n=n+1 assert(coroutine.resume(x)) end return n end
    local long,short=rounds(),rounds() assert(long>300 and short<200,"waited for the same loader again "..long.." "..short)
    -- and one who is beaten elsewhere waits for nobody
    z.room.gaveUp=nil gu.MPBeatenBy,gu.MPFinishing={[1]=true},true assert(rounds()<3,"a beaten boss still waited") gu.MPBeatenBy,gu.MPFinishing=nil,nil
    z.missingFromRoom,z.room.gaveUp=mf,nil
    g.MP_Net.sendEvent,g.wait,z.hostInRoom,z.room.begun=send,wait0,old[1],old[3]
    print("Checkpoints",count,"passed")
end
]==],"@checkpoint_test","t"))()

