-- The co-op menu: its rows, invites with their 30 seconds, an invite that comes in, settings, both screens.
local clock=1000
local calls={}
local function note(n) return function(...) calls[#calls+1]={n,...} end end
local function did(n) for _,c in ipairs(calls) do if c[1]==n then return c end end end
local game={} local env=setmetatable({},{__index=function(_,k) local v=game[k] if v~=nil then return v end return _G[k] end}) env._G=env env.game=game
local net={now=function() return clock end,MAX_PLAYERS=4,players={},status="Offline",viaSteam=true}
function net.isHost() return net.role=="host" end function net.isActive() return net.mySlot~=nil end
function net.count() local n=0 for _ in pairs(net.players) do n=n+1 end return n end
local addr={} function net.addressOf(s) return addr[s] end
function net.sendEvent(m) calls[#calls+1]={"event",m} end function net.stop() net.role,net.mySlot,net.players=nil,nil,{} end
local online={{id="1",name="Zoe"},{id="2",name="{bad}@name"},{id="3",name="ada"}}
net.steam={pending=false,start=function(a) net.steam.pending=true calls[#calls+1]={"start",a} end,enable=note"enable",listen=note"listen",cancel=function() net.steam.pending=false end,
 sendInvite=note"invite",accept=note"accept",friends=function() local l={} for i,f in ipairs(online) do l[i]={id=f.id,name=f.name} end return l end}
local sync={gen=1,route={},logLine=function() end} function sync.guard(n,f,...) local r=table.pack(pcall(f,...)) assert(r[1],n..": "..tostring(r[2])) return table.unpack(r,2,r.n) end
function sync.holdParty() return {},sync.ready or 0,sync.ahead end
env.MP_Net,env.MP_Sync=net,sync
local save,live={},{} local cfg=assert(load(files["config.lua"],"@config"))() for k,v in pairs(cfg) do save[k]=v live[k]=v end
env.config=setmetatable({},{__index=live,__newindex=function(_,k,v) assert(save[k]~=nil,"no such setting "..k) save[k]=v end})
env.MP_StoredConfig=function(k) return save[k] end env.MP_ConfigFixed=function() return true end
assert(load(files["game/lobby.lua"],"@lobby","t",env))() local B=env.MP_Lobby
local function press(text) for _,r in ipairs(B.rows()) do if r.text==text then assert(r.press,text.." can't be pressed") r.press() return end end error("no row "..text) end
local function has(text) for _,r in ipairs(B.rows()) do if r.text==text then return r end end end
-- hosting leads to the friends
press("Host and invite friends") assert(did"start"[2]=="host" and has("Opening the lobby..."))
net.steam.pending=false net.role,net.mySlot,net.players="host",1,{{name="Nyx"}}
local rows=B.rows() assert(rows[1].text=="ada" and rows[2].text=="badname" and rows[3].text=="Zoe",rows[1].text..rows[2].text)
press("Zoe") assert(did"invite"[2]=="1" and has("Zoe").right=="Invited 30" and not has("Zoe").press)
local p=B.party() assert(#p==2 and p[1].name=="Nyx" and p[1].me and p[2].state=="Invited" and p[2].left==30)
clock=clock+29 B.tick() assert(#B.party()==2) clock=clock+2 B.tick() assert(#B.party()==1 and has("Zoe").press,"still listed after 30 seconds")
press("Zoe") clock=clock+5 net.players[2]={name="Zoe the Great"} addr[2]="1" B.tick() p=B.party() assert(#p==2 and p[2].name=="Zoe the Great" and p[2].state=="In the party","listed twice")
press("ada") press("badname") assert(#B.party()==4) for _,r in ipairs(B.rows()) do assert(r.right~="Invite","more invited than fit") end
calls={} clock=clock+6 B.tick() local e=did"event" assert(e and e[2].e=="invites" and e[2].n1 and e[2].n2 and e[2].s1<=30)
-- the guest sees the same
local sent=e[2] net.role="client" net.mySlot=2 B.keepInvites() B.onInvites(3,sent) assert(#B.heard==0,"not from the host") B.onInvites(1,sent) assert(#B.party()==4) clock=clock+31 assert(#B.party()==2)
B.page="main" press("Leave the lobby") assert(net.role) press("Back") press("Leave the lobby") press("Yes, leave the lobby") assert(not net.role)
-- refresh shows that it looks again
net.role,net.mySlot,net.players="host",1,{{name="Nyx"}} B.page="friends" press("Refresh") assert(has("Looking for friends...") and not has("ada") and B.notes()==nil) clock=clock+0.7 assert(has("ada") and B.notes()=="3 friends online") net.stop() B.page="main"
-- an invite that comes in
B.holding={} net.steam.offer={id="9",name="Selene",at=clock} do local card for _,r in ipairs(B.rows()) do card=card or r.card end assert(card and card.name=="Selene" and not has("Host and invite friends"),"no card") end calls={} press("Accept") assert(did"accept")
press("Decline") assert(not net.steam.offer) net.steam.offer={id="9",name="Selene",at=clock} clock=clock+30 assert(not has("Accept"),"an old invite") net.steam.offer=nil B.holding=nil
-- the black screen
sync.hold={peers={[2]={run=7}},rec={run=7}} press("Play alone") assert(B.notes(sync.hold):find("forgotten")) press("Back") press("Play alone") press("Yes, play alone") assert(sync.hold.choice=="alone")
B.page="main" net.role,net.mySlot,net.players="host",1,{{name="Nyx"},{name="Circe"},{name="Selene"}} p=B.party() assert(p[1].state=="Ready" and p[2].state=="Ready" and p[3].state=="Loading the save")
sync.ready=1 press("Start without the others") assert(sync.hold.choice=="start") sync.ahead="Circe" assert(not has("Start without the others")) assert(has("Your name") and has("Settings")) sync.hold=nil net.stop()
-- settings: every one exists, all pages come round, a change waits
B.page="main" press("Your name") assert(not has("Save").press)
press("A  B  C  D  E  F") press("A") press("a  b  c  d  e  f") press("b") press("Upper") press("Lower") press("Erase") press("Save") assert(save.PlayerName=="A")
press("Your name") press("Cancel") assert(save.PlayerName=="A")
press("Settings") local seen,n={},0
for _,group in ipairs(B.groups) do
 press(group[1])
 for _,r in ipairs(B.rows()) do if r.press and not r.small then assert(not seen[r.text]) seen[r.text]=true n=n+1 end end
 press("Back")
end
assert(n==#B.SETTINGS,n)
for _,s in ipairs(B.SETTINGS) do assert(save[s[1]]~=nil,s[1]) local v=B.settingText(s) assert(v~=tostring(save[s[1]]),s[1].." has no words for "..tostring(save[s[1]])) end
press("Doors and voting") press("Vote on the next door") assert(save.RouteVote==false and live.RouteVote==true and has("Vote on the next door").right=="Off - later")
-- drawn, pressed and closed on the screen
local n,objects=0,{} local function make(a) n=n+1 objects[n]=a.Name return n end
for k,f in pairs{CreateScreenObstacle=make,CreateScreenComponent=function(a) a.Id=make(a) return a end,CreateTextBox=function(a) assert(objects[a.Id] and a.Text) end,ModifyTextBox=function(a) assert(objects[a.Id],"gone") end,
 SetScaleX=note"",Teleport=function(a) assert(objects[a.Id],"moved something gone") end,wait=note"wait",SetScale=note"",StopAnimation=note"",SetAnimation=note"",SetScaleY=note"",SetColor=note"",SetAlpha=note"",AttachLua=note"",UseableOn=note"",UseableOff=note"",TeleportCursor=note"",PlaySound=note"",Destroy=function(a) objects[a.Id]=nil end,
 OnScreenOpened=note"opened",OnScreenCloseStarted=note"",OnScreenCloseFinished=note"closed",HandleScreenInput=note"input",thread=function(f,...) f(...) end,notifyExistingWaiters=note"woken",
 ScreenWidth=1920,ScreenHeight=1080,NotifyResultsTable={},ScreenCenterNativeOffsetY=0} do game[k]=f end
sync.hold={peers={},rec={run=7}} calls={} assert(B.holdOpen() and did"opened" and did"input" and not did"listen" and net.savedOffline) assert(not B.holdOpen())
sync.gen=2 clock=clock+1 B.tick() game.MP_LobbyPress=nil B.install(function() end) local scr=B.holding
game.MP_LobbyOver(scr.Components.MPLobby1) assert(B.view.over==1) game.MP_LobbyPress(scr,scr.Components.MPLobby3) assert(B.page=="alone" and B.view.shown[1].text=="Yes, play alone")
calls={} game.MP_LobbyPress(scr,scr.Components["MPLobby"..(B.ROWS+1)]) assert(did"wait" and B.page=="main","the small Back does nothing") for i=1,B.ROWS do local r=B.view.rows[i] assert(not B.view.shown[i] or r.y==B.view.place.y+(i-1)*B.view.place.step) end
game.MP_LobbyPress(scr,scr.Components.MPLobby2) assert(did"enable" and not net.savedOffline and B.page=="wait") B.paint() assert(B.view.shown[B.ROWS+1].text=="Back" and not B.view.shown[1] and B.view.rows[B.ROWS+1].x==B.view.place.x+B.view.place.w/2,"Back is not in the middle") B.page="main"
B.holdClose() assert(did"closed" and did"woken" and not next(objects) and not B.view and not next(scr.Components),"something stayed on the screen") sync.hold=nil
local tray={Name="TraitTrayScreen",Components={},ItemCategories={{Name="x"},{Name=B.TAB}},ActiveCategoryIndex=2} game.MP_LobbyTab(tray) clock=clock+1 B.tick() assert(B.view) tray.ActiveCategoryIndex=1 B.tick() assert(not B.view and not next(objects))
game.DeepCopyTable=function(t) local c={} for k,v in pairs(t) do c[k]=type(v)=="table" and game.DeepCopyTable(v) or v end return c end game.ScreenData={TraitTrayScreen={ItemCategories={{Name="Boons"}}}}
local a={} assert(B.addTab(a) and #a.OverwriteSelf.ItemCategories==2 and not B.addTab(a) and #game.ScreenData.TraitTrayScreen.ItemCategories==1)
-- an invite in the Crossroads or in a run: a card that takes no controls, gone with the answer, the time or a screen
game.ActiveScreens={} game.CurrentRun={Hero={ObjectId=1}} game.CurrentHubRoom={Name="Hub_Main",BlockCombat=true} game.IsInputAllowed=function() return true end sync.talking=function() return false end sync.gen=5 net.role=nil objects={} B.hub=game.CurrentHubRoom B.hubAt=clock+1e6 -- (no hint here)
for _,where in ipairs{"hub","run"} do if where=="run" then game.CurrentHubRoom=nil end
 net.steam.offer={id="9",name="Nyx",at=clock} calls={} B.tick() assert(next(objects) and not did"opened" and not did"input" and not B.view,"it takes the controls")
 game.ActiveScreens={x=1} B.tick() assert(not next(objects),"over a screen") game.ActiveScreens={} B.tick() assert(next(objects))
 local a={} B.addTab(a) assert(a.DefaultCategoryIndex==#a.OverwriteSelf.ItemCategories)
 press("Decline") B.tick() assert(not next(objects),"the card stayed") a={} B.addTab(a) assert(not a.DefaultCategoryIndex)
 net.steam.offer={id="9",name="Nyx",at=clock} B.tick() assert(next(objects)) clock=clock+31 B.tick() assert(not next(objects),"still there after its time") end
-- the co-op screen: the key opens it in the Crossroads, everything on it goes with it, Back leaves a page first
do local pressed,hooked={},{} game.OnControlPressed=function(a) pressed[a[1]]=a[2] end local shown game.ShowTraitTrayScreen=function() shown=true end game.OpenTraitTrayScreen=function() end game.TraitTrayScreenSetupTabs=function() end
 B.install(function(n,f) hooked[n]=f end) game.CurrentHubRoom={Name="Hub_Main",BlockCombat=true} net.role=nil net.players={} objects={} calls={}
 pressed.AdvancedTooltip() local m=B.menu assert(m and did"opened" and did"listen" and has("Host and invite friends") and has("Settings") and has("Close"))
 hooked.ShowTraitTrayScreen(function() shown=true end) assert(not shown and B.menu==m,"the boon screen came up in the Crossroads")
 clock=clock+1 B.tick() press("Settings") assert(not has("Close") and has("Back")) game.NotifyResultsTable.ScreenInputOnlineCoopMenu="Cancel" game.MP_LobbyKey(m) assert(B.menu==m and B.page=="main","Back leaves the page first")
 net.steam.offer={id="9",name="Nyx",at=clock} clock=clock+1 B.tick() assert(B.view.shown[B.ROWS+1].text=="Accept" and not has("Host and invite friends")) net.steam.offer=nil
 press("Close") assert(not B.menu and not B.view and not next(objects) and did"closed","something stayed") pressed.AdvancedTooltip() assert(not B.menu,"open again at once")
 clock=clock+1 pressed.AdvancedTooltip() assert(B.menu) for _,c in pairs(B.menu.Components) do for _,k in ipairs(c.ControlHotkeys or {}) do assert(k~="AdvancedTooltip","the press that opens it closes it") end end pressed.AdvancedTooltip() assert(B.menu,"closed by the same press") clock=clock+1 pressed.AdvancedTooltip() assert(not B.menu) clock=clock+1
 game.CurrentHubRoom=nil pressed.AdvancedTooltip() assert(not B.menu) hooked.ShowTraitTrayScreen(function() shown=true end) assert(shown,"no boon screen in a run")
 -- in a run its tab leads there
 local tray={Name="TraitTrayScreen",Components={},ItemCategories={{Name=B.TAB}},ActiveCategoryIndex=1} game.MP_LobbyTab(tray) local r=B.rows() assert(#r==1 and r[1].text=="Open the co-op menu")
 net.steam.offer={id="9",name="Nyx",at=clock} assert(has("Nyx invites you") and has("Accept") and has("Decline")) net.steam.offer=nil
 game.TraitTrayScreenClose=function() B.close() end r[1].press() assert(B.menu and not B.view.place.tab) sync.gen=sync.gen+1 B.tick() assert(not B.menu and not B.view) end
-- the small buttons stay in place, however long the list is
net.role,net.mySlot,net.players="host",1,{{name="Nyx"}} B.page="friends" local at local all=online for n=0,3 do online={table.unpack(all,1,n)} B.list=nil local tall for _,r in ipairs(B.rows()) do tall=tall or r.tall end assert(tall==B.PAGE) end
print("lobby passed")
