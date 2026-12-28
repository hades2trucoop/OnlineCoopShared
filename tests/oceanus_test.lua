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
    local seeds={}
    for i,p in ipairs(peers) do
        p.prime()
        local s=p.MP_Sync
        local r=p.CurrentRun.CurrentRoom
        local h=p.CurrentRun.Hero
        local rng={Seed=function(self,v)self.seed=v end}
        p.GetGlobalRng=function() return rng end
        local function offer(l) assert(l.Name=="ZeusUpgrade") return rng.seed end
        local l={Name="ZeusUpgrade"}
        for pass=1,3 do
            local seed=s.offerRoll(offer,l)
            assert(seed and not seeds[seed])
            seeds[seed]=true
        end
        r.Encounter={MPHost={extra=count-1}}
        assert(s.pressureCount(10,r.Encounter,r,{})==10+math.min(4,math.floor(1.5*(count-1)+0.5)))
        assert(s.pressureCount(10,r.Encounter,r,{InfiniteSpawns=true})==10)
        assert(s.pressureAttack(function()return {PostAttackDuration=1} end,p.unit).PostAttackDuration==1-0.06*(count-1))
        r.IsBossRoom=true
        assert(s.pressureCount(10,r.Encounter,r,{})==10)
        r.IsBossRoom=nil
        h.MaxHealth,h.MaxMana=175,90
        local a,b={Name="RoomRewardMaxHealthTrait"},{Name="RoomRewardMaxManaTrait"}
        h.Traits={a,a,b}
        p.DeepCopyTable=function(t)return t end
        p.AddTraitToHero=function(t)table.insert(h.Traits,t.TraitData) end
        p.MP_Party.rememberRewards(h)
        h.Traits={b,a}
        h.MaxHealth,h.MaxMana=50,50
        p.MP_Party.restoreRewards(h)
        p.MP_Party.restoreRewards(h)
        assert(#h.Traits==3 and h.MaxHealth==175 and h.MaxMana==90)
        s.mapName=r.Name
        p.GetRunDepth=function()return 3 end
        s.ghosts[2]={id=89,shots={111},roomFx={Lingering=true}}
        local expired,stopped,z=0,0,0
        p.ProjectileExists=function()return true end
        p.ExpireProjectiles=function(t)expired=expired+#t.ProjectileIds end
        p.StopAnimation=function(t)if t.Name=="Lingering" then stopped=stopped+1 end end
        p.AdjustZLocation=function()z=z+1 end
        p.MP_Avatar.receiveBody(2,{m=r.Name,b="AdjustZLocation",Distance=1800})
        assert(z==0)
        p.MP_Avatar.clearRoomFx()
        p.MP_Avatar.clearRoomFx()
        assert(expired==1 and stopped==1)
    end
    local h,g=peers[1],peers[2]
    local s=h.MP_Sync
    local room=h.CurrentRun.CurrentRoom
    local w=s.partyWaitBegin(room.Encounter)
    for i=1,65 do
        g.MP_Net.sendState({m=room.Name,x=2,y=3,dp=3,fr="test",ir=true,talk=true,fightReady=true})
        advance(25)
        assert(s.partyWaitStep(w)=="wait")
    end
    g.MP_Net.sendState({m=room.Name,x=2,y=3,dp=3,fr="test",ir=true,fightReady=true})
    advance(20)
    assert(s.partyWaitStep(w)=="go")
    room.Name="G_PostBoss01"
    s.mapName=room.Name
    s.room.at=now-4
    local other=s.remote[2]
    other.dp,other.m,other.dn,other.nr=2,"G_Boss01",true,false
    assert(#s.outsiders()==1 and s.outsiders()[1]==2)
    other.dn=false assert(#s.outsiders()==0)
    other.dn=true other.nr=true assert(#s.outsiders()==0)
    other.nr=false other.m="F_Boss01" assert(#s.outsiders()==0)
    other.m="G_Boss01" other.dp=1 assert(#s.outsiders()==0)
    other.dp=2 s.room.at=now-2 assert(#s.outsiders()==0)
    assert(s.strayDelay(other,"G_PostBoss01",3)==3)
    assert(s.strayDelay(other,"G_Combat01",3)==35)
    print("Oceanus",count,"passed")
end
]==],"@oceanus_test","t"))()
