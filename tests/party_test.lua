local src=io.open("test.lua"):read("*a")
-- the fixture (peers over a fake network) without its cases
local cut_at=src:find("for _,count in ipairs%({2,3,4}%) do")
assert(load(src:sub(1,cut_at-1)..[==[
for _,count in ipairs({2,3,4}) do
    queue,peers,loss={}, {}, 0
    for i=1,count do
        local p=peer(i) peers[i]=p
        if i==1 then assert(p.MP_Net.host(27777,"P1")) else assert(p.MP_Net.join("10.0.0.1",27777,"P"..i)) end
        advance(25)
    end
    for i,p in ipairs(peers) do
        assert(load([[
            killed,unlocked,locks=0,0,{}
            function Kill(u,a) if u==CurrentRun.Hero then killed=killed+1 u.IsDead=true else u.IsDead=true end end
            for _,n in ipairs({"FreezePlayerUnit","UnfreezePlayerUnit","SetPlayerInvulnerable","SetPlayerVulnerable","AddPlayerImmuneToForce","RemovePlayerImmuneToForce","SetPlayerPhasing","SetPlayerUnphasing","SetUnitProperty","AddEffectBlock","UpdateManaMeterUI"}) do _G_set(n,function() end) end
            function LockCamera(a) locks[#locks+1]=a.Id end
            function PanCamera() end
            function CheckRoomExitsReady(r) return next(MapState.RoomRequiredObjects)==nil and not r.fighting end
            function HasRoomRequiredObject() return next(MapState.RoomRequiredObjects)~=nil end
            function UnlockRoomExits(_,r) unlocked=unlocked+1 r.ExitsUnlocked=true end
            function GetRunDepth() return 3 end
            RequiredKillEnemies={} ActiveScreens={} SessionMapState={} FrameState={}
        ]],"@p","t",setmetatable({_G_set=function(n,f) p[n]=f end},{__index=p,__newindex=p})))()
        p.prime()
        p.MapState.RoomRequiredObjects={}
        p.CurrentRun.CurrentRoom.ActiveEncounters={}
        p.CurrentRun.Hero.Mana,p.CurrentRun.Hero.MaxMana=40,50
        p.CurrentRun.Hero.Health=80
        p.MP_Sync.mapName="F_Combat08"
    end
    local function run(secs)
        for i=1,math.floor(secs/0.05) do
            for slot,p in ipairs(peers) do
                local h=p.CurrentRun.Hero
                p.MP_Net.sendState({x=slot*100,y=0,hp=h.Health,mh=100,mp=h.Mana,mm=50,m="F_Combat08",fr="test",ir=true,dp=3,bt=slot*10.5,tp=slot==2 or nil,
                    dead=h.IsDead or false,dn=p.MP_Party.down and true or nil,bz=p.MP_Sync.guard("c",p.MP_Party.choosing) or nil})
                for o in pairs(p.MP_Sync.remote) do p.MP_Sync.ghosts[o]=p.MP_Sync.ghosts[o] or {id=20+o,x=o*100,y=0} p.pos[20+o]={X=o*100,Y=0} end
            end
            advance(2)
            for _,p in ipairs(peers) do p.MP_Party.tick() assert(not next(p.MP_Sync.errors),table.concat(p.MP_Sync.log," | ")) end
        end
    end
    local h,g=peers[1],peers[2]
    run(0.5)
    -- doors wait for a reward not yet taken, and can't be forced
    h.MP_Sync.route.start={} 
    for _,p in ipairs(peers) do p.MP_Sync.onRoomCleared() end
    run(0.3)
    assert(h.MP_Sync.doorBlockReason(true)==nil,tostring(h.MP_Sync.doorBlockReason(true)))
    g.MapState.RoomRequiredObjects={[5]={}}
    run(0.3)
    for i=1,5 do assert((h.MP_Sync.doorBlockReason() or ""):match("choose their reward")) end
    g.MapState.RoomRequiredObjects={}
    run(0.3)
    assert(h.MP_Sync.doorBlockReason()==nil)
    g.IsInputAllowed=function() return true end
    g.CurrentRun.CurrentRoom.ExitsUnlocked=true
    g.CurrentRun.Hero.UntargetableFlags={UseLoot=true}
    g.ActiveScreens.UpgradeChoice={}
    run(3) assert(g.MP_Party.choosing())
    g.ActiveScreens.UpgradeChoice=nil
    run(0.4) assert(g.MP_Party.choosing())
    run(2.5) assert(not g.MP_Party.choosing())
    g.CurrentRun.Hero.UntargetableFlags={}
    g.CurrentRun.CurrentRoom.ExitsUnlocked=nil
    local calls=0
    g.AddEffectBlock=function(a) assert(a.Name~="HeroOnHitStun") calls=calls+1 end
    g.MP_Party.spareStuns(true) assert(calls==4)
    g.MP_Party.spareStuns() assert(calls==4)
    g.MP_Sync.gen=(g.MP_Sync.gen or 0)+1
    g.MP_Party.spareStuns() assert(calls==8)
    g.MP_Party.spareStuns("shot") assert(calls==8)
    run(0.5) g.MP_Party.spareStuns("shot") assert(calls==12)
    -- a death with friends standing
    g.CurrentRun.CurrentRoom.fighting=true
    g.Kill(g.CurrentRun.Hero,{AttackerName="Guard",DamageAmount=5})
    assert(g.killed==0 and g.MP_Party.down)
    run(5)
    assert(h.MP_Sync.remote[2].dn)
    assert(h.MP_Sync.remote[2].bt==21 and h.MP_Sync.remote[2].tp==true and g.MP_Sync.remote[1].bt==10.5 and g.MP_Sync.remote[1].tp==false,"the countdown got lost on the way")
    local list=g.MP_Party.standing()
    assert(#list==count-1)
    local first=g.MP_Party.down.watch
    assert(first==1 and g.locks[#g.locks]==g.MP_Sync.ghosts[1].id)
    g.MP_Party.turn(1)
    run(0.2)
    assert(g.MP_Party.down.watch==(count>2 and 3 or 1))
    assert(g.locks[#g.locks]==g.MP_Sync.ghosts[g.MP_Party.down.watch].id)
    g.MP_Party.turn(-1) run(0.2) assert(g.MP_Party.down.watch==1)
    g.LockCamera({Id=1}) assert(g.locks[#g.locks]==g.MP_Sync.ghosts[1].id)
    -- the room's end: no reward holds a fallen player back
    g.CurrentRun.CurrentRoom.fighting=nil
    g.MapState.RoomRequiredObjects={[6]={}}
    run(2) assert(g.unlocked==1) 
    assert(h.MP_Sync.doorBlockReason(true)==nil)
    -- late reward after the exit presentation
    g.MapState.RoomRequiredObjects={[7]={}}
    run(2) assert(g.unlocked==1 and not next(g.MapState.RoomRequiredObjects))
    local created,dead,bars,updates=0,0,0,0
    g.ScreenWidth=1920
    g.CreateScreenObstacle=function() created=created+1 return created end
    g.Destroy=function() dead=dead+1 end
    g.SetAnimationFrameTarget=function(a) assert(a.Fraction>=0 and a.Fraction<=1) bars=bars+1 end
    g.ModifyTextBox=function(a) updates=updates+1 end
    for _,k in ipairs({"CreateTextBox","SetScale","SetScaleX","SetScaleY","SetColor","SetAlpha","SetAnimation"}) do g[k]=function() end end
    g.MP_Party.hudTick()
    assert(g.MP_Party.hudVisible and bars==2*(count-1))
    local total=created
    g.MP_Party.hudTick() assert(created==total and updates==bars)
    g.MP_Sync.remote[1].hp=19
    g.MP_Party.hudTick() assert(created==total and updates==2*(count-1)+1)
    -- a new map took it along: it is drawn again
    g.MP_Sync.gen=(g.MP_Sync.gen or 0)+1 run(3) g.MP_Party.hudTick() assert(created>=2*total and g.MP_Party.hudVisible,"the panel is gone")
    dead=dead+total created,dead=created-dead,0
    g.MP_Party.clearHUD() assert(dead==created and not g.MP_Party.hudVisible)
    -- no token, no revival; then one
    assert(not h.MP_Party.useToken()) run(0.5) assert(g.MP_Party.down)
    h.MP_Party.bought() assert(h.MP_Party.tokens()==1)
    assert(not h.MP_Party.useToken(1))
    h.ScreenWidth,h.ScreenHeight=1920,1080
    for _,k in ipairs({"CreateScreenObstacle","Destroy","CreateTextBox","SetScale","SetScaleX","SetScaleY","SetColor","SetAlpha","SetAnimation"}) do h[k]=g[k] end
    local active={}
    h.CreateScreenObstacle=function() created=created+1 active[created+100000]=true return created+100000 end
    h.Destroy=function(a) if a.Id then active[a.Id]=nil end end
    -- the picker reads the game's own controls
    local pad=""
    local control={Gift="G",Up="U",SpecialInteract="D",Attack3="B",Use="E"}
    local oldDown=h.IsControlDown
    h.IsControlDown=function(a) local k=control[a.Name] return k~=nil and pad:find(k,1,true)~=nil end
    -- prompts show the bound button's picture, never its name in words
    local drawn,make={},h.CreateTextBox
    h.CreateTextBox=function(t) drawn[#drawn+1]=t.Text return make(t) end
    pad="G" run(1)
    local all=table.concat(drawn,"|")
    assert(all:find("{G}  Revive",1,true) and all:find("{A3}  Cancel",1,true),all)
    for _,w in ipairs({"Gift","Special","Attack","Use"}) do assert(not all:find(w,1,true),"button named in words: "..w) end
    h.CreateTextBox=make
    assert(next(active) and not h.MP_Party.asked and g.MP_Party.down,"holding LT must not spend")
    pad="B" run(0.4) pad="" run(0.4)
    assert(not next(active) and h.MP_Party.tokens()==1,"cancel")
    -- the Hex button rests while choosing, and works again afterwards
    local held={}
    h.SessionMapState.PlayerControlBlocks={}
    h.AddControlBlock=function(n,f) held[n]=f end h.RemoveControlBlock=function(n,f) assert(held[n]==f) held[n]=nil end
    pad="G" run(0.4) assert(next(active) and held.Shout and not held.Codex,"not blocked")
    -- another input device: the texts with pictures are laid out again, once
    local mouse,read=true,{}
    h.GetConfigOptionValue=function(a) if a.Name=="UseMouse" then return mouse end return "ControlsStyle_Auto" end
    local modify=h.ModifyTextBox
    h.ModifyTextBox=function(a) if a.ReReadTextImmediately then assert(active[a.Id],"a text that is gone") read[#read+1]=a.Id elseif modify then modify(a) end end
    h.MP_Party.deviceTick() read={} h.MP_Party.deviceTick() assert(#read==0)
    mouse=false h.MP_Party.deviceTick() assert(#read>=2,"prompts "..#read) read={} h.MP_Party.deviceTick() assert(#read==0)
    pad="B" run(0.4) pad="" run(0.4) assert(not next(active) and not next(held),"still blocked")
    mouse=true h.MP_Party.deviceTick() assert(#read==0,"closed prompts kept")
    h.ModifyTextBox=modify
    if count>2 then
        local third=peers[3]
        third.Kill(third.CurrentRun.Hero,{AttackerName="Guard",DamageAmount=5}) run(2.5)
        assert(third.MP_Party.down)
        pad="G" run(0.6) pad="D" run(0.5) pad="" run(0.5) pad="G" run(0.6)
        assert(not third.MP_Party.down and g.MP_Party.down and h.MP_Party.tokens()==0,"wrong ally revived")
        h.MP_Party.bought() pad="" run(0.6)
    end
    -- holding Use + Up opens it and, after letting go, confirms
    pad="E" run(1) assert(not next(active),"Use alone")
    pad="EU" run(0.3) assert(not next(active),"too soon") run(1.5)
    assert(next(active) and h.MP_Party.tokens()==1 and not h.MP_Party.asked,"holding must not spend")
    pad="B" run(0.4) pad="" run(0.4) assert(not next(active))
    h.IsControlDown=oldDown
    h.MP_Party.pressToken=true run(0.6)
    assert(next(active) and g.MP_Party.down)
    local deliver=h.MP_Party.receive
    local lost=0
    h.MP_Party.receive=function(from,m)
        if m.e=="risen" and from==2 then lost=lost+1 return end
        return deliver(from,m)
    end
    h.MP_Party.pressToken=true run(0.6)
    assert(not next(active) and not h.MP_Party.useToken(2))
    run(0.5)
    h.MP_Party.receive=deliver
    assert(lost==1 and h.MP_Party.tokens()==1 and h.MP_Party.asked)
    run(4)
    assert(not h.MP_Party.asked and h.MP_Party.tokens()==0,"lost revive receipt")
    assert(not g.MP_Party.down and g.CurrentRun.Hero.Health==50 and g.CurrentRun.Hero.Mana==25 and h.MP_Party.tokens()==0)
    assert(not h.MP_Sync.remote[2].dn and g.locks[#g.locks]==1)
    do
        local r=g.CurrentRun.CurrentRoom
        local old=r.Name
        r.Name="G_Intro"
        local spawns=0
        local checked=0
        g.CheckAvailableTextLines=function(u) u.NextInteractLines={Name="ErisGrantsCurse01"} end
        g.SetAvailableUseText=function(u)assert(u.NextInteractLines) checked=checked+1 end
        local args={UnitName="NPC_Eris_01",SpawnOnId=410264}
        g.RoomData={} g.RoomData.G_Intro={StartUnthreadedEvents={{FunctionName="SpawnErisForCurse",Args=args}}}
        g.DeepCopyTable=function(v) return v end
        g.SpawnErisForCurse=function(room,a)
            g.MP_Sync.entranceEris(function(_,data) assert(data.SpawnOnId==410264) spawns=spawns+1 g.MapState.RoomRequiredObjects[10]={Name="NPC_Eris_01"} end,room,a)
        end
        local host=g.MP_Sync.remote[1]
        host.m,host.dp,host.er="G_Intro",3,nil
        g.MP_Sync.followEris() assert(spawns==0)
        host.er=true host.dp=2 g.MP_Sync.followEris() assert(spawns==0)
        host.dp=3 g.MP_Sync.followEris() g.MP_Sync.followEris()
        assert(spawns==1 and checked==1,"Eris "..spawns)
        g.CurrentRun.MPDreamParty=true
        g.MapState.RoomRequiredObjects[10].NextInteractLines=nil
        g.MP_Sync.dreamEris()
        assert(checked==2,"Dream Eris lost her dialogue")
        g.CurrentRun.MPDreamParty=nil checked=checked-1
        g.MapState.RoomRequiredObjects[10]=nil
        for _,region in ipairs({"H_Intro","I_Intro"}) do
            r.Name=region
            g.RoomData[region]=g.RoomData.G_Intro
            r.MPErisSeen,r.MPErisRequested=nil,nil
            host.m=region
            local prev=spawns
            g.MP_Party.down={}
            g.MP_Sync.followEris()
            assert(spawns==prev)
            g.MP_Party.down=nil
            g.MP_Sync.followEris()
            g.MP_Sync.followEris()
            assert(spawns==prev+1 and checked==spawns,region)
            g.MapState.RoomRequiredObjects[10]=nil
        end
        r.Name=old
    end
    do
        local s=g.MP_Sync
        local orig=g.unit
        local function sent(sk,kind,n)
            h.MP_Net.sendEvent({e="kill",rk=s.room.key,l="1:"..n,n=kind,x=0,y=1,sk=sk,w=true})
            advance(12)
        end
        sent("wave.1","OtherEnemy",301)
        assert(not orig.IsDead and s.room.keyConflicts==1,"wrong kind")
        sent("wave.99","Guard",302)
        assert(not orig.IsDead and #s.room.credits==1,"wrong spawn")
        sent("wave.1","Guard",303)
        assert(orig.IsDead,"matching kill must still work")
    end
    -- the host may fall as well, and two tokens at once cost only one
    h.Kill(h.CurrentRun.Hero,{AttackerName="Guard",DamageAmount=5}) run(2.5)
    assert(h.killed==0 and h.MP_Party.down)
    if count>2 then
        g.MP_Party.bought() peers[3].MP_Party.bought()
        g.MP_Party.useToken(1) peers[3].MP_Party.useToken(1)
        run(0.6)
        assert(not h.MP_Party.down and g.MP_Party.tokens()+peers[3].MP_Party.tokens()==1)
        h.Kill(h.CurrentRun.Hero,{AttackerName="Guard",DamageAmount=5}) run(2.5)
    end
    do
        local P=g.MP_Party
        g.CurrentRun.MPTokens=1
        local tag=g.MP_Sync.own.runTag()
        P.asked={owner=g.CurrentRun,slot=1,t=g.rom.socket.gettime()-7,seq=121}
        P.tick()
        assert(P.asked,"slow revive lost its reservation")
        local reply={e="risen",by=2,run=tag,request=120}
        P.receive(1,reply)
        assert(P.tokens()==1 and P.asked,"old acknowledgement spent token")
        reply.request=121 P.receive(1,reply)
        assert(P.tokens()==0 and not P.asked,"late revival must spend a token")
        g.CurrentRun.MPTokens=1
        P.receive(1,reply)
        assert(P.tokens()==1,"duplicate charged a second token")
        g.CurrentRun.MPTokens=0
    end
    -- A fallen spectator receives the Trial win while allies return home.
    local party=h.MP_Party
    local standing=party.standing
    party.standing=function() return {} end
    h.CurrentRun.ActiveBounty="A"
    party.down.trialWon="A"
    run(3)
    assert(h.killed==0 and party.down,"wipe during Trial victory presentation")
    party.down.trialWon=nil
    h.CurrentRun.ActiveBounty=nil
    party.standing=standing
    run(0.2)
    -- the last one standing dies: everybody's run ends
    for i=2,count do peers[i].Kill(peers[i].CurrentRun.Hero,{AttackerName="Guard",DamageAmount=5}) run(0.2) end
    run(5)
    for i,p in ipairs(peers) do assert(p.killed==1 and p.CurrentRun.Hero.IsDead,i.." "..p.killed) end
    print("party",count,"passed")
end
]==],"@party_test","t"))()


