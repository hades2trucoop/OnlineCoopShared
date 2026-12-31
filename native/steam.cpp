// Hades II Co-op 0.9.81. Windows x64 Steamworks flat API adapter.
// Reuse the game's Steam session. Manual launches can opt into a separate init.
#include <windows.h>
#include <initializer_list>
#include <shellapi.h>
#include <atomic>
#include <cstdint>
#include <cstring>
#include <cstdio>
#include <charconv>
using ID=uint64_t;
using P=void*;
struct Identity {int type,len; unsigned char data[128];};
struct Message {P data; int size; unsigned conn; Identity peer;};
struct Created {int result; ID lobby;};
struct Entered {ID lobby; unsigned permissions; bool locked; unsigned response;};
static_assert(sizeof(Created)==16 && sizeof(Entered)==24 && offsetof(Message,peer)==16);
static constexpr int channel=27614;
static P mm,net,user,fr,utils;
static ID me,lobby,owner,pending,target;
static ULONGLONG started,refreshAt;
static bool creating,cancelled;
static ID peers[4];
static std::atomic<ID> invited;
static std::atomic<bool> active;
static const char *tag="ocs-060-614";
static const char* (*arg)(P,int,size_t*);
static const char* (*push)(P,const char*,size_t);
static void (*closure)(P,int(*)(P),int);
#define FUN(R,N,...) static R (*N)(__VA_ARGS__)
FUN(int,GetFriendCount,P,int);
FUN(ID,GetFriendByIndex,P,int,int);
FUN(int,GetFriendPersonaState,P,ID);
FUN(const char*,GetFriendPersonaName,P,ID);
FUN(bool,InviteUserToLobby,P,ID,ID);
FUN(bool,BLoggedOn,P);
FUN(ID,GetSteamID,P);
FUN(ID,CreateLobby,P,int,int);
FUN(ID,JoinLobby,P,ID);
FUN(void,LeaveLobby,P,ID);
FUN(ID,GetLobbyOwner,P,ID);
FUN(int,GetNumLobbyMembers,P,ID);
FUN(ID,GetLobbyMemberByIndex,P,ID,int);
FUN(bool,SetLobbyData,P,ID,const char*,const char*);
FUN(const char*,GetLobbyData,P,ID,const char*);
FUN(bool,IsAPICallCompleted,P,ID,bool*);
FUN(bool,GetAPICallResult,P,ID,P,int,int,bool*);
FUN(bool,IsOverlayEnabled,P);
FUN(void,ActivateGameOverlayInviteDialog,P,ID);
FUN(void,SetSteamID64,Identity*,ID);
FUN(ID,GetSteamID64,const Identity*);
FUN(int,SendMessageToUser,P,const Identity*,const void*,unsigned,int,int);
FUN(int,ReceiveMessagesOnChannel,P,int,Message**,int);
FUN(bool,AcceptSessionWithUser,P,const Identity*);
FUN(bool,CloseChannelWithUser,P,const Identity*,int);
FUN(void,Release,Message*);
FUN(void,RegisterCallback,P,int);
// CCallbackBase on Win64. No Lua calls or game state changes from callbacks.
struct Callback {
 virtual void Run(P event)=0;
 virtual void Run(P event,bool,ID){Run(event);}
 virtual int GetCallbackSizeBytes()=0;
 unsigned char flags=0;
 int number=0;
};
struct Invite:Callback {
 void Run(P e) override { if(!active.load()) invited.store(*static_cast<ID*>(e)); }
 int GetCallbackSizeBytes() override {return 16;}
};
static Invite invitation;
// An invite that has only arrived (LobbyInvite_t): who sent it, to which lobby, of which
// game. It is offered to the Lua side and joined only after the player accepts it there.
struct Offer { std::atomic<ID> user,lobby; std::atomic<ULONGLONG> at; std::atomic<bool> fresh; };
static Offer offers[4];
static std::atomic<unsigned> nextOffer;
struct Arrived:Callback {
 void Run(P e) override {
  auto v=static_cast<ID*>(e);
  if(!v[0]||((v[1]>>52)&15)!=8)return;
  Offer *o=nullptr;
  for(auto& x:offers)if(x.user.load()==v[0])o=&x;
  if(!o)o=&offers[nextOffer++%4];
  o->fresh.store(false);
  o->user.store(v[0]);o->lobby.store(v[1]);o->at.store(GetTickCount64());
  o->fresh.store(true);
 }
 int GetCallbackSizeBytes() override {return 24;}
};
static Arrived arrived;
static std::atomic<ID> requests[8];
struct Request:Callback {
 void Run(P e) override {
  if(!active.load())return;
  ID id=GetSteamID64(static_cast<Identity*>(e));
  for(auto& entry:requests){ID zero=0;if(entry.compare_exchange_strong(zero,id)||zero==id)break;}
 }
 int GetCallbackSizeBytes() override {return sizeof(Identity);}
};
static Request request;
static void (*pump)();
static bool manual(){
 if(GetModuleHandleW(L"steam_api64.dll"))return true;
 wchar_t path[32768];auto n=GetModuleFileNameW(nullptr,path,32768);
 if(!n||n>=32740)return false;
 auto slash=wcsrchr(path,L'\\');if(!slash)return false;
 wcscpy_s(slash+1,20,L"steam_api64.dll");
 auto h=LoadLibraryW(path);if(!h)return false;
 auto init=reinterpret_cast<int(*)(char*)>(GetProcAddress(h,"SteamAPI_InitFlat"));
 auto run=reinterpret_cast<void(*)()>(GetProcAddress(h,"SteamAPI_RunCallbacks"));
 char err[1024]{};
 if(!init||!run||init(err)!=0){FreeLibrary(h);return false;}
 pump=run;return true;
}
static const char* missing="Steam API unavailable"; static bool initialize(){
 static bool ready=false;
 if(ready)return true;
 auto h=GetModuleHandleW(L"steam_api64.dll");
 if(!h)return false;
 #define GET(N,S) N=reinterpret_cast<decltype(N)>(GetProcAddress(h,S));if(!N){missing=S;return false;}
 #define API(I,N) GET(N,"SteamAPI_ISteam" #I "_" #N)
 #define IFACE(D,N) {P(*f)();GET(f,"SteamAPI_Steam" #N);D=f();if(!D){missing="Steam not initialized: " #N;return false;}}
 IFACE(user,User_v023)
 IFACE(mm,Matchmaking_v009)
 IFACE(fr,Friends_v018)
 IFACE(utils,Utils_v011)
 IFACE(net,NetworkingMessages_SteamAPI_v002)
 API(Friends,GetFriendCount); API(Friends,GetFriendByIndex); API(Friends,GetFriendPersonaState);
 API(Friends,GetFriendPersonaName); API(Matchmaking,InviteUserToLobby);
 API(User,BLoggedOn); API(User,GetSteamID);
 API(Matchmaking,CreateLobby); API(Matchmaking,JoinLobby); API(Matchmaking,LeaveLobby);
 API(Matchmaking,GetLobbyOwner); API(Matchmaking,GetNumLobbyMembers);
 API(Matchmaking,GetLobbyMemberByIndex); API(Matchmaking,SetLobbyData); API(Matchmaking,GetLobbyData);
 API(Utils,IsAPICallCompleted); API(Utils,GetAPICallResult); API(Utils,IsOverlayEnabled);
 API(Friends,ActivateGameOverlayInviteDialog);
 API(NetworkingMessages,SendMessageToUser); API(NetworkingMessages,ReceiveMessagesOnChannel);
 API(NetworkingMessages,AcceptSessionWithUser); API(NetworkingMessages,CloseChannelWithUser);
 GET(SetSteamID64,"SteamAPI_SteamNetworkingIdentity_SetSteamID64");
 GET(GetSteamID64,"SteamAPI_SteamNetworkingIdentity_GetSteamID64");
 GET(Release,"SteamAPI_SteamNetworkingMessage_t_Release");
 GET(RegisterCallback,"SteamAPI_RegisterCallback");
 // Keep callback storage valid until the game's Steam shutdown.
 HMODULE self;
 if(!GetModuleHandleExW(GET_MODULE_HANDLE_EX_FLAG_FROM_ADDRESS|GET_MODULE_HANDLE_EX_FLAG_PIN,
    reinterpret_cast<LPCWSTR>(&invitation),&self))return false;
 RegisterCallback(&invitation,333);
 RegisterCallback(&arrived,503);
 RegisterCallback(&request,1251);
 int count=0;auto args=CommandLineToArgvW(GetCommandLineW(),&count);
 if(args){
  for(int i=1;i+1<count;i++)if(!wcscmp(args[i],L"+connect_lobby")){
   wchar_t *end=nullptr;auto id=wcstoull(args[i+1],&end,10);
   if(id && end && !*end && ((id>>52)&15)==8)invited.store(id);
  }
  LocalFree(args);
 }
 ready=true;return true;
}
static bool allowed(ID id){if(id) for(ID p:peers)if(p==id)return true;return false;}
static void drop(ID p){Identity i{};SetSteamID64(&i,p);CloseChannelWithUser(net,&i,channel);}
static void leave(){
 for(auto& p:peers){if(p)drop(p);p=0;}
 if(lobby)LeaveLobby(mm,lobby);
 lobby=owner=0;cancelled=pending!=0;active.store(false);
 for(auto& r:requests)r.store(0);
}
static bool refresh(){
 if(GetLobbyOwner(mm,lobby)!=owner)return false;
 int n=GetNumLobbyMembers(mm,lobby);
 if(n<1||n>4)return false;
 ID list[4]={};bool self=false,host=false;
 for(int j=0;j<n;j++){
  ID id=GetLobbyMemberByIndex(mm,lobby,j);
  if(id==me)self=true;
  if(id==owner)host=true;
  if(id!=me&&(owner==me||id==owner))list[j]=id;
 }
 if(!self||!host)return false;
 for(ID old:peers)if(old&&old!=list[0]&&old!=list[1]&&old!=list[2]&&old!=list[3])drop(old);
 memcpy(peers,list,sizeof(list));refreshAt=GetTickCount64()+200;
 return true;
}
static int str(P L,const char* s){push(L,s,strlen(s));return 1;}
static int num(P L,ID n){char buf[32];auto result=std::to_chars(buf,buf+32,n);push(L,buf,result.ptr-buf);return 1;}
static int fail(P L,const char* reason){leave();str(L,"error");str(L,reason);return 2;}
static bool isFriend(ID id){
 for(int j=0,n=GetFriendCount(fr,4);j<n;j++)if(id==GetFriendByIndex(fr,j,4))return true;
 return false;
}
static int poll(P L){
 if(pending){
  bool bad=false;
  if(!IsAPICallCompleted(utils,pending,&bad)){
   if(!cancelled && GetTickCount64()-started>25000)return fail(L,"Steam lobby request timed out");
   return 0;
  }
  ID call=pending;pending=0;
  Created c{};Entered e{};
  bool ok=creating ? GetAPICallResult(utils,call,&c,sizeof(c),513,&bad) && c.result==1 :
   GetAPICallResult(utils,call,&e,sizeof(e),504,&bad) && e.response==1;
  if(ok&&!bad)lobby=creating?c.lobby:e.lobby;
  if(cancelled){leave();return 0;}
  if(!lobby)return fail(L,"Steam could not create or enter the lobby");
  owner=GetLobbyOwner(mm,lobby);
  if(creating){
   if(owner!=me || !SetLobbyData(mm,lobby,"h2coop",tag))return fail(L,"Steam lobby setup failed");
  }else{
   const char* v=GetLobbyData(mm,lobby,"h2coop");
   if(lobby!=target||!owner||owner==me||!v||strcmp(tag,v))return fail(L,"Incompatible Steam lobby");
  }
  if(!refresh())return fail(L,"Steam lobby membership unavailable");
  str(L,creating?"host":"guest");num(L,owner);return 2;
 }
 if(lobby){
  if(GetTickCount64()>=refreshAt && (!BLoggedOn(user)||!refresh()))return fail(L,"Steam lobby closed or host changed");
  for(auto& r:requests){
   ID p=r.exchange(0);
   if(!p)continue;
   if(!allowed(p)&&!refresh())return fail(L,"Lost Steam lobby");
   if(allowed(p)){Identity i{};SetSteamID64(&i,p);AcceptSessionWithUser(net,&i);}
  }
 }else if(invited.load() && BLoggedOn(user)){
  target=invited.exchange(0);if(target)return str(L,"invite");
 }else if(!lobby && !pending && BLoggedOn(user)){
  for(auto& o:offers)if(o.fresh.exchange(false)){
   ID id=o.user.load();
   if(GetTickCount64()-o.at.load()>30000||!isFriend(id))continue;
   const char *name=GetFriendPersonaName(fr,id);
   str(L,"offered");num(L,id);str(L,name?name:"Steam friend");return 3;
  }
 }
 return 0;
}

static int command(P L){
 auto op=arg(L,1,nullptr);if(!op)return 0;
 
 if((!strcmp(op,"enable")||!strcmp(op,"host"))&&!manual())return str(L,"Launch Hades II from Steam first");
 if(!initialize())return str(L,missing);
 if(!strcmp(op,"enable"))return str(L,"ok");
 if(!strcmp(op,"poll")&&pump)pump();
 if(!strcmp(op,"poll"))return poll(L);
 if(!strcmp(op,"close")){leave();return 0;}
 if(!strcmp(op,"receive")){
  if(!lobby)return 0;
  for(int k=0;k<16;k++){
   Message *m=nullptr;if(ReceiveMessagesOnChannel(net,channel,&m,1)!=1||!m)return 0;
   ID id=GetSteamID64(&m->peer);
   if(allowed(id)&&m->size>0&&m->size<=65535){
    push(L,static_cast<const char*>(m->data),m->size);Release(m);num(L,id);return 2;
   }
   Release(m);
  }
  return 0;
 }
 if(!strcmp(op,"send")){
  size_t size=0,n=0;auto p=arg(L,2,&n);auto data=arg(L,3,&size);ID id=0;
  if(!p||!data||!size||size>65535||std::from_chars(p,p+n,id).ptr!=p+n||!allowed(id))return 0;
  Identity i{};SetSteamID64(&i,id);
  // Unreliable, no Nagle, auto-restart broken sessions. Large frames use reliable delivery.
  if(SendMessageToUser(net,&i,data,(unsigned)size,(size>1100?8:0)|1|32,channel)==1)return str(L,"ok");
  return 0;
 }
 if(!BLoggedOn(user))return str(L,"Steam offline");
 if(!strcmp(op,"check"))return str(L,IsOverlayEnabled(utils)?"ready":"no overlay");
 if(!strcmp(op,"friend")||!strcmp(op,"sendinvite")){
  if(!lobby||owner!=me)return 0;
  size_t n=0;auto s=arg(L,2,&n);ID key=0;
  if(!s||std::from_chars(s,s+n,key).ptr!=s+n)return 0;
  int total=GetFriendCount(fr,4);
  if(!strcmp(op,"friend")){
   if(total<=0||key>=static_cast<ID>(total))return 0;
   ID id=GetFriendByIndex(fr,static_cast<int>(key),4);
   if(!id||allowed(id)||!GetFriendPersonaState(fr,id))return str(L,"skip");
   const char *name=GetFriendPersonaName(fr,id);
   num(L,id);str(L,name?name:"Steam friend");return 2;
  }
  for(int j=0;j<total;j++)if(key && key==GetFriendByIndex(fr,j,4) && !allowed(key))
   return str(L,InviteUserToLobby(mm,lobby,key)?"Steam invite requested":"Steam invite failed");
  return str(L,"Friend no longer available");
 }
 if(!strcmp(op,"invite")){
  if(!lobby||owner!=me)return str(L,"Create a lobby first");
  if(!IsOverlayEnabled(utils))return str(L,"Enable the Steam overlay and launch from Steam");
  ActivateGameOverlayInviteDialog(fr,lobby);return str(L,"ok");
 }
 if(pending||lobby)return str(L,"Wait for the previous Steam lobby to close");
 if(!strcmp(op,"accept")){
  size_t n=0;auto s=arg(L,2,&n);ID id=0;
  if(!s||std::from_chars(s,s+n,id).ptr!=s+n||!id)return 0;
  for(auto& o:offers)if(o.user.load()==id&&GetTickCount64()-o.at.load()<90000){
   target=o.lobby.load();o.user.store(0);
   return str(L,"ok");
  }
  return str(L,"No Steam invite available");
 }
 if(!strcmp(op,"host")||!strcmp(op,"join")){
  me=GetSteamID(user);creating=!strcmp(op,"host");
  if(!me||(!creating&&!target))return str(L,"No Steam invite available");
  cancelled=false;started=GetTickCount64();active.store(true);
  pending=creating?CreateLobby(mm,0,4):JoinLobby(mm,target);
  if(!pending){leave();return str(L,"Steam lobby request failed");}
  return str(L,"ok");
 }
 return 0;
}
extern "C" __declspec(dllexport) int luaopen_CoopSteam(P L){
 wchar_t path[32768];auto n=GetModuleFileNameW(nullptr,path,32768);
 if(!n||n>=32750)return 0;
 auto slash=wcsrchr(path,L'\\');if(!slash)return 0;
 wcscpy_s(slash+1,10,L"lua52.dll");
 auto h=LoadLibraryW(path);if(!h)return 0;
 arg=reinterpret_cast<decltype(arg)>(GetProcAddress(h,"lua_tolstring"));
 push=reinterpret_cast<decltype(push)>(GetProcAddress(h,"lua_pushlstring"));
 closure=reinterpret_cast<decltype(closure)>(GetProcAddress(h,"lua_pushcclosure"));
 if(!arg||!push||!closure)return 0;
 closure(L,command,0);return 1;
}



