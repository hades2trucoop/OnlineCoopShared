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
    print("Checkpoints",count,"passed")
end
]==],"@checkpoint_test","t"))()

