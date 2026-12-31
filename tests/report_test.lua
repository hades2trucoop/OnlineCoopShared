-- the bug report: everything that names somebody is out, the rest stays
local lines={}
rom={paths={plugins_data=function() return "C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\plugins_data" end}}
config={PlayerName="Zed",JoinAddress="home.example.org",RouteVote=true}
_PLUGIN={plugins_mod_folder_path="C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\plugins\\Team-Mod"}
local clock=100
MP_Net={now=function() return clock end,names={["Al"]=true,["Ana Maria"]=true,["Ana"]=true},MOD_VERSION="1",PROTOCOL=2,isHost=function() return true end,count=function() return 3 end,role="host",mySlot=1}
MP_Sync={logLine=function(t) lines[#lines+1]=t end,route={},mapName="F_Combat01"}
local R=assert(load(files["game/report.lua"],"report","t",_G))()
local log=table.concat({
 "Loading C:\\Users\\Anna Smith\\Saved Games\\Hades II","Reading c:/users/anna smith/docs","The user ANNA SMITH again",
 "net: player name <Ünal>","Ünal's door, Ana Maria's and Ana, Al fell","Alecto and Analysis and Melinoe stay",
 "net: Zed joined from 192.0.2.7:27777","peer 76561190000000000","mail anna@example.com","join home.example.org failed","Version 1.0.112 loaded","PC-ANNA here","LootData_Zed.lua by Zed_"},"\r\n").."\r\n"
local files_,made={["C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\LogOutput.log"]="other copy\n"},{}
local realio,realos=io,os
io={open=function(p,m)
  if m=="rb" then local t=files_[p] if not t then return nil,"none" end local at=0 return {seek=function(_,w,n) if w=="end" then return #t end at=n return n end,read=function() return t:sub(at+1) end,close=function() end} end
  if made.block and not p:find("plugins_data",1,true) then return nil,"denied" end
  return {write=function(self,t) made[#made+1]={p,t} return self end,close=function() end} end}
os={time=realos.time,getenv=function(k) return ({USERNAME="Anna Smith",COMPUTERNAME="PC-ANNA"})[k] end,date=function() return "20270101-120000" end}
R.save() assert(R.job and lines[1]:find("^bug report %d+%-%d+%-1$"))
files_["C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\LogOutput.log1"]=log.."[OnlineCoop] "..lines[1].."\n"
R.step() assert(#made==0) clock=101
for _=1,50 do clock=clock+0.001 R.step() end
assert(#made==1 and not R.job,"not saved: "..tostring(R.note).." "..tostring(lines[#lines]))
local path,t=made[1][1],made[1][2]
assert(path=="C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\OnlineCoop-BugReport-20270101-120000.txt",path)
for _,w in ipairs({"nna","NNA","Ünal","Ana Maria","Ana,","Al fell","Zed joined","192.0","7656119","example","player name"}) do assert(not t:find(w,1,true),"still there: "..w.."\n"..t) end
for _,w in ipairs({"C:\\Users\\USER\\Saved Games\\Hades II","Alecto and Analysis and Melinoe stay","Version 1.0.112 loaded","[address]:27777","[id]","[email]","[removed] here","LootData_Zed.lua","RouteVote=true","Room: F_Combat01"}) do assert(t:find(w,1,true),"gone: "..w.."\n"..t) end
assert(not R.note:find("Anna") and R.note:find("ReturnOfModding folder"),R.note)
-- its first folder is closed: the second one takes it
local base="C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\LogOutput.log"
made.block=true R.save()
files_[base.."1"]=log.."[OnlineCoop] "..lines[#lines].."\r\n"
clock=clock+1 for _=1,50 do clock=clock+0.001 R.step() end
assert(#made==2 and made[2][1]:find("plugins_data",1,true) and R.note:find("plugins_data",1,true),tostring(R.note))
-- unrelated, prefix and stale markers must not cause an export
R.save()
files_[base]="[OnlineCoop] "..lines[#lines].."2\n"
for i=1,8 do clock=clock+1 R.step() end
assert(not R.job and not R.file and #made==2)
-- delayed write on a higher-numbered log
R.save() clock=clock+1 R.step() assert(R.job)
files_[base.."5"]="delayed\n[OnlineCoop] "..lines[#lines].."\n"
for i=1,8 do clock=clock+1 R.step() end
assert(#made==3 and made[3][2]:find("delayed"))
-- no log at all: says so and lets go
files_={} R.save() for i=1,8 do clock=clock+1 R.step() end assert(not R.job and R.note:find("Couldn't read"),tostring(R.note))
-- a fault in the middle is told as well
files_[base]="x" local look=R.look
R.save() files_[base]="[OnlineCoop] "..lines[#lines].."\n" R.look=function() error("broken") end clock=clock+1 R.step()
assert(not R.job and not R.file and R.note=="Couldn't save the report.",tostring(R.note)) R.look=look
-- the game before this one: the newest log this mod was in, with its players' names out
do
  local b="C:\\Users\\Anna Smith\\AppData\\r2\\ReturnOfModding\\backup\\" local n=#made
  local all={b.."12-31-2026-23-00-00_LogOutput.log",b.."01-02-2027-10-00-00_LogOutput.log",b.."01-02-2027-09-00-00_LogOutput.log",b.."notes.txt"}
  rom.path={get_files=function(d) assert(d.."\\"==b,d) return all end}
  files_={[all[1]]="old [OnlineCoop] x\n",[all[2]]="without the mod\n",[all[3]]="[OnlineCoop] net: player name <Bertha>\n[OnlineCoop] Bertha fell, crash\n"}
  R.save(true) for i=1,8 do clock=clock+1 R.step() end
  assert(#made==n+1 and not R.job,tostring(R.note)) local f,t=made[#made][1],made[#made][2]
  assert(f:find("BugReport%-Last%-2027") and t:find("PLAYER1 fell, crash",1,true) and not t:find("Bertha") and not t:find("without the mod") and not t:find("Room:"),t)
  files_={} R.save(true) R.step() assert(not R.job and R.note:find("No log"),tostring(R.note))
  rom.path=nil R.save(true) R.step() assert(not R.job and R.note:find("No log"))
end
io,os=realio,realos
print("bug report passed")
