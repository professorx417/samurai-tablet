// SamuraiTabletWeb: puts live pictures of a web page on the tablet's screen (SamuraiOS's NET app, WEB).
//
// The tablet is drawn by the game's ink UI, which shows only resources: atlas textures and Bink videos.
// The game decodes a Bink video on the CPU into frame buffers it registers itself
// (BinkRegisterFrameBuffers), waits for each frame (BinkDoFrameAsyncWait) and then uploads its planes to
// a texture. So Web.reds plays a looping full-HD clip of the game's, the CANVAS, and after each of its
// frames is decoded this writes the browser's newest picture over the Y / Cr / Cb planes.
//
// The browser is a program of its own (web_process.hpp, browser\main.cpp): a crash there leaves the
// game alone. CET passes its commands and news between here and Web.reds (modules\os\web.lua).
#include <RED4ext/RED4ext.hpp>
#include <Windows.h>
#include <atomic>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <mutex>
#include <string>
#include <unordered_map>
#include "MinHook.h"
#include "web_process.hpp"

using NativeLast=const RED4ext::rtti::IType*;

namespace {
RED4ext::v1::PluginHandle plugin=nullptr;
const RED4ext::v1::Sdk* sdk=nullptr;

// base\movies\misc\q113\loop_nameplates.bk2. Bink isn't given names here, so it is known by its size and
// frame count.
constexpr uint32_t CANVAS_W=1920,CANVAS_H=1080,CANVAS_FRAMES=284;

// Bink's frame buffers, read from the registered bytes of several clips (2026-12-22) and checked for the
// canvas on every frame (check).
struct Plane{uint8_t* buffer;int32_t allocate;uint32_t pitch;};
struct PlaneSet{Plane y,cr,cb,a,extra;};
struct FrameBuffers{int32_t total;uint32_t yw,yh,cw,ch;uint32_t frameNum;PlaneSet frames[2];};
static_assert(sizeof(Plane)==16&&sizeof(FrameBuffers)==184,"layout");

std::mutex lock;                                  // canvases, painted
struct Canvas{uint64_t seq=0;FrameBuffers* fb=nullptr;uint64_t decoded=0,opened=0;};   // ms: last decoded a frame, opened
std::unordered_map<void*,Canvas> canvases;        // open canvas clips, by Bink handle
uint64_t openSeq=0;
std::atomic<void*> target{nullptr};               // the canvas painted, while the web is on: the newest open one (or see WaitHook)
std::atomic<bool> on{false};
std::atomic<uint64_t> paintedAt{0};                // when the target last got a picture (ms)
constexpr int64_t STALLED=1500;                   // no picture for this long: the canvas counts as having none
int64_t since(uint64_t ms){return int64_t(GetTickCount64()-ms);}   // signed: another thread may have set it just now
uint64_t shown=0;bool painted=false;              // SHOWN counts the canvases (and openings) that got a picture
std::atomic<uint64_t> paints{0},paintUs{0};
WebProcess web;

bool safeRead(const void* p,void* out,size_t n){__try{std::memcpy(out,p,n);return true;}__except(EXCEPTION_EXECUTE_HANDLER){return false;}}
const char* check(FrameBuffers* fb,FrameBuffers& f){
 if(!fb)return "no frame buffers";
 if(!safeRead(fb,&f,sizeof f))return "frame buffers unreadable";
 if(f.total<1||f.total>2)return "frame count";
 if(f.yw<CANVAS_W||f.yw>CANVAS_W+64||f.yh<CANVAS_H||f.yh>CANVAS_H+64)return "Y size";
 if(f.cw<CANVAS_W/2||f.cw>f.yw/2+32||f.ch<CANVAS_H/2||f.ch>f.yh/2+32)return "chroma size";
 for(int i=0;i<f.total;++i){const PlaneSet& s=f.frames[i];
  if(!s.y.buffer||!s.cr.buffer||!s.cb.buffer)return "a plane is missing";
  if(s.y.pitch<f.yw||s.cr.pitch<f.cw||s.cb.pitch<f.cw||s.y.pitch>16384||s.cr.pitch>16384||s.cb.pitch>16384)return "pitch";}
 return nullptr;
}
// The picture into every buffer of the clip; false if one can't be written. (Guarded, not asked first:
// VirtualQuery walks the game's whole heap, about 100 ms a frame, measured 2026-12-22.)
bool copySafe(const uint8_t* yuv,const FrameBuffers& f){
 __try{
  constexpr uint32_t w=CANVAS_W,h=CANVAS_H;const uint8_t* cb=yuv+size_t(w)*h;const uint8_t* cr=cb+size_t(w)*h/4;
  for(int i=0;i<f.total;++i){const PlaneSet& s=f.frames[i];
   for(uint32_t j=0;j<h;++j)std::memcpy(s.y.buffer+size_t(j)*s.y.pitch,yuv+size_t(j)*w,w);
   for(uint32_t j=0;j<h/2;++j){std::memcpy(s.cb.buffer+size_t(j)*s.cb.pitch,cb+size_t(j)*(w/2),w/2);std::memcpy(s.cr.buffer+size_t(j)*s.cr.pitch,cr+size_t(j)*(w/2),w/2);}
  }
  return true;
 }__except(EXCEPTION_EXECUTE_HANDLER){return false;}
}

void pick(){   // under lock
 void* best=nullptr;uint64_t seq=0;if(on)for(auto& [h,c]:canvases)if(c.seq>=seq){seq=c.seq;best=h;}
 if(best!=target){target=best;painted=false;}
}

// ---- the hooks (every Bink function here takes at most 4 register arguments)
using Fn4=uint64_t(*)(uint64_t,uint64_t,uint64_t,uint64_t);
Fn4 realOpen=nullptr,realRegister=nullptr,realWait=nullptr,realClose=nullptr;

uint64_t OpenHook(uint64_t a,uint64_t b,uint64_t c,uint64_t d){
 uint64_t h=realOpen(a,b,c,d);uint32_t head[3]{};   // width, height, frames
 if(h&&safeRead((void*)h,head,sizeof head)&&head[0]==CANVAS_W&&head[1]==CANVAS_H&&head[2]==CANVAS_FRAMES){std::lock_guard l(lock);canvases[(void*)h]={++openSeq,nullptr,0,GetTickCount64()};pick();if(on)sdk->logger->InfoF(plugin,"canvas %llu opened, %zu open",(unsigned long long)openSeq,canvases.size());}
 return h;
}
uint64_t RegisterHook(uint64_t h,uint64_t fb,uint64_t c,uint64_t d){
 uint64_t r=realRegister(h,fb,c,d);std::lock_guard l(lock);auto it=canvases.find((void*)h);if(it!=canvases.end())it->second.fb=(FrameBuffers*)fb;return r;
}
uint64_t CloseHook(uint64_t h,uint64_t b,uint64_t c,uint64_t d){
 {std::lock_guard l(lock);auto it=canvases.find((void*)h);if(it!=canvases.end()){uint64_t seq=it->second.seq;canvases.erase(it);pick();if(on)sdk->logger->InfoF(plugin,"canvas %llu closed, %zu open",(unsigned long long)seq,canvases.size());}}
 return realClose(h,b,c,d);
}
uint64_t WaitHook(uint64_t h,uint64_t us,uint64_t c,uint64_t d){
 uint64_t r=realWait(h,us,c,d);
 if((uint32_t)r==0||!on)return r;
 auto t0=std::chrono::steady_clock::now();uint64_t now=GetTickCount64();
 FrameBuffers* fb=nullptr;
 {std::lock_guard l(lock);auto it=canvases.find((void*)h);if(it==canvases.end())return r;
  it->second.decoded=now;fb=it->second.fb;
  if((void*)h!=target.load()){
   // Another canvas plays while the newest stands still: that is the one on the screen.
   auto t=canvases.find(target.load());if(t!=canvases.end()&&since(t->second.decoded)<STALLED)return r;
   if(t!=canvases.end()&&t->second.decoded==0&&it->second.seq<t->second.seq&&since(t->second.opened)<STALLED)return r;   // the newest is only starting
   target=(void*)h;painted=false;sdk->logger->InfoF(plugin,"canvas %llu is the one that plays",(unsigned long long)it->second.seq);
  }}
 FrameBuffers f{};
 if(const char* why=check(fb,f)){static int said=0;if(said++<5)sdk->logger->WarnF(plugin,"not painting: %s",why);return r;}
 bool fine=true;if(!web.newest([&](const uint8_t* p){fine=copySafe(p,f);}))return r;   // no picture yet
 if(!fine){on=false;sdk->logger->Warn(plugin,"stopped: a plane could not be written");return r;}
 paints.fetch_add(1);paintUs.fetch_add(std::chrono::duration_cast<std::chrono::microseconds>(std::chrono::steady_clock::now()-t0).count());
 {std::lock_guard l(lock);if((void*)h==target.load()){paintedAt=now;if(!painted){painted=true;++shown;sdk->logger->InfoF(plugin,"canvas %llu has a picture",(unsigned long long)canvases[(void*)h].seq);}}}
 return r;
}

// ---- natives, for CET
void Close(){
 bool was=on.exchange(false);uint64_t pictures=web.pictures,n=paints.exchange(0),us=paintUs.exchange(0);
 {std::lock_guard l(lock);pick();}
 web.close();
 if(was)sdk->logger->InfoF(plugin,"closed: %llu pictures came, %llu painted, %.0f us each",(unsigned long long)pictures,(unsigned long long)n,n?double(us)/double(n):0.0);
}
// The browser's program, the first address, the page's height in web pixels: "" when it started, else why not.
void Open(RED4ext::IScriptable*,RED4ext::CStackFrame* fr,RED4ext::CString* out,NativeLast){
 RED4ext::CString exe,address;int32_t height=0;RED4ext::GetParameter(fr,&exe);RED4ext::GetParameter(fr,&address);RED4ext::GetParameter(fr,&height);++fr->code;
 Close();auto t0=std::chrono::steady_clock::now();bool ok=web.open(exe.c_str(),address.c_str(),height);
 double ms=std::chrono::duration<double,std::milli>(std::chrono::steady_clock::now()-t0).count();
 if(ok){on=true;std::lock_guard l(lock);pick();}
 // (No addresses in the log: players send it to us.)
 sdk->logger->InfoF(plugin,ok?"browser started in %.0f ms%s":"browser not started (%.0f ms): %s",ms,ok?"":web.error.c_str());
 if(out)*out=RED4ext::CString(ok?"":web.error.c_str());
}
void Send(RED4ext::IScriptable*,RED4ext::CStackFrame* fr,bool* out,NativeLast){
 RED4ext::CString s;RED4ext::GetParameter(fr,&s);++fr->code;bool ok=web.send(s.c_str());if(out)*out=ok;
}
void CloseNative(RED4ext::IScriptable*,RED4ext::CStackFrame* fr,void*,NativeLast){++fr->code;Close();}
// "<shown, 0 while the canvas gets no pictures> <browser running 0/1> <can go back> <loading> <typing> <address>"
void Info(RED4ext::IScriptable*,RED4ext::CStackFrame* fr,RED4ext::CString* out,NativeLast){
 ++fr->code;uint64_t s=0;{std::lock_guard l(lock);s=painted&&since(paintedAt)<STALLED?shown:0;}
 std::string page=web.page();if(page.empty())page="0 1 0 ";
 std::string t=std::to_string(s)+(web.running?" 1 ":" 0 ")+page;if(out)*out=RED4ext::CString(t.c_str());
}
}

RED4EXT_C_EXPORT void RED4EXT_CALL RegisterTypes(){}
RED4EXT_C_EXPORT void RED4EXT_CALL PostRegisterTypes(){
 auto r=RED4ext::CRTTISystem::Get();RED4ext::CBaseFunction::Flags flags{};flags.isNative=true;flags.isStatic=true;
 auto o=RED4ext::CGlobalFunction::Create("SamuraiWebOpen","SamuraiWebOpen",&Open);o->flags=flags;o->AddParam("String","browser");o->AddParam("String","address");o->AddParam("Int32","height");o->SetReturnType("String");r->RegisterFunction(o);
 auto s=RED4ext::CGlobalFunction::Create("SamuraiWebSend","SamuraiWebSend",&Send);s->flags=flags;s->AddParam("String","line");s->SetReturnType("Bool");r->RegisterFunction(s);
 auto c=RED4ext::CGlobalFunction::Create("SamuraiWebClose","SamuraiWebClose",&CloseNative);c->flags=flags;r->RegisterFunction(c);
 auto i=RED4ext::CGlobalFunction::Create("SamuraiWebInfo","SamuraiWebInfo",&Info);i->flags=flags;i->SetReturnType("String");r->RegisterFunction(i);
}
RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle h,RED4ext::v1::EMainReason reason,const RED4ext::v1::Sdk* api){
 if(reason==RED4ext::v1::EMainReason::Load){
  plugin=h;sdk=api;
  HMODULE bink=GetModuleHandleW(L"bink2w64.dll");if(!bink)bink=LoadLibraryW(L"bink2w64.dll");
  if(!bink){api->logger->Error(h,"bink2w64.dll not found");return false;}
  MH_Initialize();bool all=true;
  auto hook=[&](const char* name,LPVOID detour,Fn4* real){LPVOID t=(LPVOID)GetProcAddress(bink,name);
   bool ok=t&&MH_CreateHook(t,detour,(LPVOID*)real)==MH_OK&&MH_EnableHook(t)==MH_OK;if(!ok){all=false;api->logger->ErrorF(h,"could not hook %s",name);}};
  hook("BinkOpenWithOptions",(LPVOID)&OpenHook,&realOpen);
  hook("BinkRegisterFrameBuffers",(LPVOID)&RegisterHook,&realRegister);
  hook("BinkDoFrameAsyncWait",(LPVOID)&WaitHook,&realWait);
  hook("BinkClose",(LPVOID)&CloseHook,&realClose);
  if(!all){MH_DisableHook(MH_ALL_HOOKS);MH_Uninitialize();return false;}   // no natives, so no WEB in NET
  auto r=RED4ext::CRTTISystem::Get();r->AddRegisterCallback(RegisterTypes);r->AddPostRegisterCallback(PostRegisterTypes);
  api->logger->Info(h,"SamuraiTabletWeb 0.1.1 loaded");
 }else if(reason==RED4ext::v1::EMainReason::Unload){on=false;MH_DisableHook(MH_ALL_HOOKS);MH_Uninitialize();web.close();}
 return true;
}
RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* p){p->name=L"SamuraiTabletWeb";p->author=L"SamuraiOS";p->version=RED4EXT_V1_SEMVER(0,1,1);p->runtime=RED4EXT_V1_RUNTIME_VERSION_2_51;p->sdk=RED4EXT_V1_SDK_VERSION_CURRENT;}
RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports(){return RED4EXT_API_VERSION_1;}
