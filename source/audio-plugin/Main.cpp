#include <RED4ext/RED4ext.hpp>
#include <RED4ext/Scripting/Natives/Generated/Vector4.hpp>
#include <Windows.h>
#include <mutex>
#include <cmath>
#include "audio_core.hpp"
#include "audio_gain.hpp"
#include "voice_follow.hpp"
#include <chrono>
#include <array>
#include <algorithm>
#include <vector>
#include <atomic>
#include <cstring>
#include <cstdio>
#include <unordered_map>
#include <string>
#include <utility>
#include <deque>
#include "MinHook.h"
// The game build this DLL is for comes from the SDK it is built with; see Query at the end.
#ifdef RED4EXT_V1_RUNTIME_VERSION_2_51
#define SAMURAI_RUNTIME RED4EXT_V1_RUNTIME_VERSION_2_51
#define SAMURAI_GAME_BUILD "2.51"
// The 2.51 SDK types a native's last argument (the return type); the 2.50 one passed an
// int64_t. Same size, and no native here reads it.
using SamuraiNativeLast=const RED4ext::rtti::IType*;
#else
#define SAMURAI_RUNTIME RED4EXT_V1_RUNTIME_VERSION_2_50
#define SAMURAI_GAME_BUILD "2.50"
using SamuraiNativeLast=int64_t;
#endif
namespace {
using PostFn=uint32_t(__fastcall*)(const char*,uint64_t,uint32_t,void*,void*,uint32_t,void*,uint32_t);
using PostIdFn=uint32_t(__fastcall*)(uint32_t,uint64_t,uint32_t,void*,void*,uint32_t,void*,uint32_t);
using PostWFn=uint32_t(__fastcall*)(const wchar_t*,uint64_t,uint32_t,void*,void*,uint32_t,void*,uint32_t);
using ActionFn=uint32_t(__fastcall*)(const char*,int32_t,uint64_t,uint32_t,int32_t,uint32_t);
using ActionIdFn=uint32_t(__fastcall*)(uint32_t,int32_t,uint64_t,uint32_t,int32_t,uint32_t);
using SetSwitchIdFn=uint32_t(__fastcall*)(uint32_t,uint32_t,uint64_t);
using SetSwitchStrFn=uint32_t(__fastcall*)(const char*,const char*,uint64_t);
using SeekFn=uint32_t(__fastcall*)(const char*,uint64_t,int32_t,bool,uint32_t);
using SetFn=uint32_t(__fastcall*)(uint64_t,const AudioWorldTransform*,uint32_t);
using RegFn=uint32_t(__fastcall*)(uint64_t);
using StopFn=void(__fastcall*)(uint32_t,int32_t,int32_t);
using QueryFn=uint32_t(__fastcall*)(uint64_t,AudioWorldTransform*);
using InitFn=bool(__fastcall*)();
using ListenersFn=uint32_t(__fastcall*)(uint64_t,uint64_t*,uint32_t&);
using GainFn=uint32_t(__fastcall*)(uint64_t,uint64_t,float);
PostFn post=nullptr;PostIdFn postId=nullptr;PostWFn postW=nullptr;ActionFn actionC=nullptr;ActionIdFn actionId=nullptr;
SetSwitchIdFn setSwitchIdF=nullptr,realSetSwitchId=nullptr;SetSwitchStrFn setSwitchStrF=nullptr,realSetSwitchStr=nullptr;
SeekFn seekEvent=nullptr;
SetFn set=nullptr;RegFn reg=nullptr,unreg=nullptr;StopFn stop=nullptr;QueryFn query=nullptr;InitFn initialized=nullptr;
RED4ext::v1::PluginHandle plugin;const RED4ext::v1::Sdk* sdk=nullptr;
AudioVoice state;std::mutex lock;
AudioGain gainState;ListenersFn listeners=nullptr;GainFn outputGain=nullptr;
// AkArray<uint64_t,...AkArrayAllocatorNoAlign<0>>: engine allocator and matching exported Free.
struct ActiveArray {uint64_t* data=nullptr;uint32_t size=0,capacity=0;};
static_assert(sizeof(ActiveArray)==16);
using ActiveFn=uint32_t(__fastcall*)(ActiveArray&);
using FreeFn=void(__fastcall*)(int,void*);
ActiveFn activeObjects=nullptr;FreeFn freeObjects=nullptr;
VoiceFollow voiceFollow;std::chrono::steady_clock::time_point captureAt{};
// Diagnostic/adoption pass for on-demand dialogue. The engine can create more than one
// new Wwise object per clip (and not at the exact signature), so track all plausible
// new objects near the tablet and log them with real engine positions.
std::vector<uint64_t> extraObjects;std::chrono::steady_clock::time_point adoptAt{},extraLogAt{};bool listedNew=false;
// Real dialogue emitters: every object that receives Wwise event vo_global_tv (702709343)
// with a localized external source.
std::vector<uint64_t> voiceObjects;
// Playing IDs of our replayed dialogue lines, so a new line or a stop/switch can
// silence them. Without this they outlive the game's line and overlap the next one.
std::vector<uint32_t> replayIds;
std::mutex replayLock;
// Seek and duration (milliseconds) passed by the show player for each line, in order.
// SamuraiOS 2026-12-06: each entry is also an ANNOUNCEMENT. Only a vo_matrix line posted
// while an announcement is waiting is replayed; every other voice line in the game (NPCs,
// story dialogue) is left alone. An announcement no line took within 1 s expires, so a line
// the game dropped cannot hand its slot to the next NPC line.
struct Announced{int32_t seekMs;int32_t durMs;std::chrono::steady_clock::time_point at;};
std::deque<Announced> pendingTiming;
std::mutex seekLock;
std::atomic<int> passLogBudget{0};
struct ReplayEnd{uint32_t id;std::chrono::steady_clock::time_point at;};
std::vector<ReplayEnd> replayEnds;
std::mutex endLock;
// Per-object Wwise switches. The dialogue event resolves to silence without the
// switches the game set on its own speaker object, so capture and re-apply them.
std::mutex switchLock;
std::unordered_map<uint64_t,std::vector<std::pair<uint32_t,uint32_t>>> switchesById;
std::unordered_map<uint64_t,std::vector<std::pair<std::string,std::string>>> switchesByName;
std::atomic<int> switchLogBudget{0};
// Current tablet screen position, written by VoiceMove and Move (the TV sound's moves) and
// read by the audio hook.
std::atomic<float> voiceTargetX{0},voiceTargetY{0},voiceTargetZ{0};
PostFn realPost=nullptr;bool hookReady=false;std::atomic<bool> postProbe{false};std::atomic<int> postLogBudget{0};
// Read-only diagnostic: record the actual Wwise events/objects used for VO while a
// tablet episode is active. Our own engine.play calls bypass this hook.
PostIdFn realPostId=nullptr;PostWFn realPostW=nullptr;ActionFn realActionC=nullptr;ActionIdFn realActionId=nullptr;
bool interestingEvent(const char* e){return e&&(std::strstr(e,"vo")||std::strstr(e,"dialog")||std::strstr(e,"ziggy")||std::strstr(e,"shows")||std::strstr(e,"speech"));}
uint32_t __fastcall PostEventHook(const char* event,uint64_t obj,uint32_t flags,void* callback,void* cookie,uint32_t sources,void* ext,uint32_t out){
 uint32_t result=realPost?realPost(event,obj,flags,callback,cookie,sources,ext,out):0u;
 if(postProbe.load(std::memory_order_relaxed)&&postLogBudget.load()<100&&(sources>0||interestingEvent(event))){
  postLogBudget.fetch_add(1);char extra[128]="";
  if(ext&&sources){auto q=reinterpret_cast<const unsigned long long*>(ext);std::snprintf(extra,sizeof extra," ext0=%llx ext1=%llx ext2=%llx",q[0],q[1],q[2]);}
  sdk->logger->InfoF(plugin,"VoicePostChar event=%s obj=%llu sources=%u ret=%u%s",event?event:"?",obj,sources,result,extra);
 }
 return result;
}
uint32_t __fastcall SetSwitchIdHook(uint32_t group,uint32_t state,uint64_t obj){
 uint32_t r=realSetSwitchId?realSetSwitchId(group,state,obj):0u;
 if(postProbe.load(std::memory_order_relaxed)){
  std::lock_guard l(switchLock);auto& v=switchesById[obj];bool found=false;
  for(auto& p:v)if(p.first==group){p.second=state;found=true;break;}
  if(!found)v.emplace_back(group,state);
  if(switchLogBudget.load()<20){switchLogBudget.fetch_add(1);sdk->logger->InfoF(plugin,"VoiceSwitchId obj=%llu group=%u state=%u",obj,group,state);}
 }
 return r;
}
uint32_t __fastcall SetSwitchStrHook(const char* group,const char* state,uint64_t obj){
 uint32_t r=realSetSwitchStr?realSetSwitchStr(group,state,obj):0u;
 if(postProbe.load(std::memory_order_relaxed)&&group&&state){
  std::lock_guard l(switchLock);auto& v=switchesByName[obj];std::string g(group),s(state);bool found=false;
  for(auto& p:v)if(p.first==g){p.second=s;found=true;break;}
  if(!found)v.emplace_back(g,s);
  if(switchLogBudget.load()<20){switchLogBudget.fetch_add(1);sdk->logger->InfoF(plugin,"VoiceSwitchStr obj=%llu group=%s state=%s",obj,group,state);}
 }
 return r;
}
uint32_t __fastcall PostWHook(const wchar_t* event,uint64_t obj,uint32_t flags,void* callback,void* cookie,uint32_t sources,void* ext,uint32_t out){
 uint32_t result=realPostW?realPostW(event,obj,flags,callback,cookie,sources,ext,out):0u;
 if(postProbe.load(std::memory_order_relaxed)&&postLogBudget.load()<100){
  char name[256]="";if(event)WideCharToMultiByte(CP_UTF8,0,event,-1,name,sizeof name,nullptr,nullptr);
  if(sources>0||interestingEvent(name)){
   postLogBudget.fetch_add(1);char extra[128]="";
   if(ext&&sources){auto q=reinterpret_cast<const unsigned long long*>(ext);std::snprintf(extra,sizeof extra," ext0=%llx ext1=%llx ext2=%llx",q[0],q[1],q[2]);}
   sdk->logger->InfoF(plugin,"VoicePostW event=%s obj=%llu sources=%u ret=%u%s",name,obj,sources,result,extra);
  }
 }
 return result;
}
uint32_t __fastcall ActionHook(const char* event,int32_t type,uint64_t obj,uint32_t transition,int32_t curve,uint32_t playingId){
 uint32_t result=realActionC?realActionC(event,type,obj,transition,curve,playingId):0u;
 if(postProbe.load(std::memory_order_relaxed)&&postLogBudget.load()<100&&interestingEvent(event)){
  postLogBudget.fetch_add(1);
  sdk->logger->InfoF(plugin,"VoiceAction event=%s type=%d obj=%llu playingId=%u ret=%u",event?event:"?",type,obj,playingId,result);
 }
 return result;
}
uint32_t __fastcall ActionIdHook(uint32_t eventId,int32_t type,uint64_t obj,uint32_t transition,int32_t curve,uint32_t playingId){
 uint32_t result=realActionId?realActionId(eventId,type,obj,transition,curve,playingId):0u;
 if(postProbe.load(std::memory_order_relaxed)&&postLogBudget.load()<100){
  postLogBudget.fetch_add(1);
  sdk->logger->InfoF(plugin,"VoiceActionId eventId=%u type=%d obj=%llu playingId=%u ret=%u",eventId,type,obj,playingId,result);
 }
 return result;
}
struct Engine {
 bool activeOK=false;
 std::vector<uint64_t> active(){
  ActiveArray a;std::vector<uint64_t> result;activeOK=false;
  if(initialized()&&activeObjects&&freeObjects&&activeObjects(a)==1&&a.size<=a.capacity&&a.size<100000&&(!a.size||a.data)){
   activeOK=true;if(a.size)result.assign(a.data,a.data+a.size);
  }
  if(a.data)freeObjects(0,a.data);
  return result;
 }
 bool position(uint64_t o,AudioWorldTransform& p){return initialized()&&query(o,&p)==1;}
 bool add(uint64_t o){return initialized()&&reg(o)==1;}
 void remove(uint64_t o){if(initialized())unreg(o);}
 bool move(uint64_t o,const AudioWorldTransform& p){return initialized()&&set(o,&p,3)==1;}
 uint32_t play(const char* e,uint64_t o){return post(e,o,0,nullptr,nullptr,0,nullptr,0);}
 uint32_t playExt(const char* e,uint64_t o,uint32_t sources,void* ext){return initialized()&&post?post(e,o,0,nullptr,nullptr,sources,ext,0):0;}
 void stop(uint32_t id){if(initialized())::stop(id,0,4);}
 bool gain(uint64_t object,float value){
  if(!initialized()||!listeners||!outputGain)return false;
  std::array<uint64_t,32> ids{};uint32_t count=uint32_t(ids.size());
  if(listeners(object,ids.data(),count)!=1||!count||count>ids.size())return false;
  bool ok=true;for(uint32_t i=0;i<count;++i)ok=(outputGain(object,ids[i],value)==1)&&ok;
  return ok;
 }
}engine;
size_t stopReplays(){
 std::vector<uint32_t> ids;
 {std::lock_guard l(replayLock);ids.swap(replayIds);}
 {std::lock_guard l(endLock);replayEnds.clear();}
 for(uint32_t id:ids)engine.stop(id);
 return ids.size();
}
// Metres between an engine object and the tablet (voiceTarget); -1 if it has no position.
double distanceToTarget(uint64_t o){
 AudioWorldTransform p;if(!engine.position(o,p))return -1.0;
 const AudioWorldTransform t=audioPosition(voiceTargetX.load(),voiceTargetY.load(),voiceTargetZ.load());
 double d=0;for(int i=0;i<3;++i){double a=double(p.pos[i])-double(t.pos[i]);d+=a*a;}
 return std::sqrt(d);
}
void tickReplayEnds(){
 std::vector<uint32_t> done;
 auto now=std::chrono::steady_clock::now();
 {std::lock_guard l(endLock);
  for(size_t i=replayEnds.size();i-->0;)if(now>=replayEnds[i].at){done.push_back(replayEnds[i].id);replayEnds.erase(replayEnds.begin()+i);}
 }
 for(uint32_t id:done)engine.stop(id);
}
std::pair<size_t,size_t> applySwitches(uint64_t from,uint64_t to){
 // Copy first. Calling the hooked SetSwitch while holding switchLock would re-enter
 // the same mutex and deadlock (the crash in the previous build).
 std::vector<std::pair<uint32_t,uint32_t>> ids;std::vector<std::pair<std::string,std::string>> names;
 {
  std::lock_guard l(switchLock);
  auto it=switchesById.find(from);if(it!=switchesById.end())ids=it->second;
  auto it2=switchesByName.find(from);if(it2!=switchesByName.end())names=it2->second;
 }
 for(auto& p:ids)if(setSwitchIdF)setSwitchIdF(p.first,p.second,to);
 for(auto& p:names)if(setSwitchStrF)setSwitchStrF(p.first.c_str(),p.second.c_str(),to);
 return {ids.size(),names.size()};
}
uint32_t __fastcall PostIdHook(uint32_t eventId,uint64_t obj,uint32_t flags,void* callback,void* cookie,uint32_t sources,void* ext,uint32_t out){
 uint32_t result=realPostId?realPostId(eventId,obj,flags,callback,cookie,sources,ext,out):0u;
 // Replay the speaker-bound dialogue event onto the tablet emitter (with the speaker
 // object's switches) and stop the original, so STOP (stopReplays) can cut it.
 // SamuraiOS 2026-12-06: only a line announced just before (SamuraiTVVoiceSeek) is taken.
 bool announced=false;int32_t seekMs=0,durMs=0;int expired=0;
 if(postProbe.load(std::memory_order_relaxed)&&eventId==3113269136u&&sources>0&&ext){
  std::lock_guard l(seekLock);auto now=std::chrono::steady_clock::now();
  while(!pendingTiming.empty()&&now-pendingTiming.front().at>std::chrono::milliseconds(1000)){pendingTiming.pop_front();++expired;}
  if(!pendingTiming.empty()){auto p=pendingTiming.front();pendingTiming.pop_front();seekMs=p.seekMs;durMs=p.durMs;announced=true;}
 }
 if(expired)sdk->logger->InfoF(plugin,"VoiceExpired %d announced line(s) not posted within 1 s",expired);
 if(!announced&&postProbe.load(std::memory_order_relaxed)&&eventId==3113269136u&&sources>0&&ext&&passLogBudget.load()<40){
  passLogBudget.fetch_add(1);
  sdk->logger->InfoF(plugin,"VoicePass vo_matrix originalObj=%llu %.2f m from the tablet (not announced, left alone)",obj,distanceToTarget(obj));
 }
 if(announced){
  unsigned char copy[64]{};std::memcpy(copy,ext,48);
  char src[260]="";const void* sp=reinterpret_cast<const void* const*>(ext)[1];
  if(sp&&!IsBadReadPtr(sp,260)){
   const unsigned char* b=reinterpret_cast<const unsigned char*>(sp);
   if(b[0]&&b[1]==0)WideCharToMultiByte(CP_UTF8,0,reinterpret_cast<const wchar_t*>(sp),-1,src,sizeof src,nullptr,nullptr);
   else std::strncpy(src,reinterpret_cast<const char*>(sp),sizeof src-1);
  }
  const double dist=distanceToTarget(obj);
  AudioWorldTransform t=audioPosition(voiceTargetX.load(),voiceTargetY.load(),voiceTargetZ.load());
  engine.move(AudioVoice::object,t);
  auto sw=applySwitches(obj,AudioVoice::object);
  if(durMs>0&&seekMs>=durMs-30){
   // The video clock is already past this line; playing it would overlap the next one.
   if(result)engine.stop(result);
   sdk->logger->InfoF(plugin,"VoiceSkip vo_matrix originalObj=%llu seekMs=%d durMs=%d",obj,seekMs,durMs);
  }else{
   uint32_t replay=engine.playExt("vo_matrix",AudioVoice::object,sources,copy);
   if(replay){
    if(seekMs>0&&seekEvent)seekEvent("vo_matrix",AudioVoice::object,seekMs,false,replay);
    {std::lock_guard l(replayLock);replayIds.push_back(replay);}
    if(durMs>0){
     auto end=std::chrono::steady_clock::now()+std::chrono::milliseconds(std::max(0,durMs-seekMs));
     std::lock_guard l(endLock);replayEnds.push_back({replay,end});
    }
    if(result)engine.stop(result);
    sdk->logger->InfoF(plugin,"VoiceReplay vo_matrix originalObj=%llu (%.2f m from the tablet) pid=%u src=%s switchId=%zu switchStr=%zu stopped=%u seekMs=%d durMs=%d",obj,dist,replay,src,sw.first,sw.second,result,seekMs,durMs);
   }else sdk->logger->InfoF(plugin,"VoiceReplay failed: vo_matrix originalObj=%llu left playing",obj);
  }
 }
 // SamuraiOS 2026-12-06: vo_global_tv (the TV voice route) is no longer stopped here. It
 // silenced the city's TVs while the tablet's TV played; ON DEMAND's lines use vo_matrix.
 if(postProbe.load(std::memory_order_relaxed)){
  if(postLogBudget.load()<40&&eventId!=3113269136u&&sources>1){
   postLogBudget.fetch_add(1);char extra[128]="";
   if(ext&&sources){auto q=reinterpret_cast<const unsigned long long*>(ext);std::snprintf(extra,sizeof extra," ext0=%llx ext1=%llx ext2=%llx",q[0],q[1],q[2]);}
   sdk->logger->InfoF(plugin,"VoicePostId eventId=%u obj=%llu sources=%u ret=%u%s",eventId,obj,sources,result,extra);
  }
 }
 return result;
}
bool valid(const RED4ext::Vector4& p){return std::isfinite(p.X)&&std::isfinite(p.Y)&&std::isfinite(p.Z);}
void Start(RED4ext::IScriptable*,RED4ext::CStackFrame* f,bool* out,SamuraiNativeLast){
 RED4ext::CString name;RED4ext::Vector4 p{};RED4ext::GetParameter(f,&name);RED4ext::GetParameter(f,&p);++f->code;
 stopReplays();
 std::lock_guard l(lock);bool ok=valid(p)&&state.start(engine,name.c_str(),audioPosition(p.X,p.Y,p.Z));
 // SamuraiOS 2026-12-06: starting the TV's sound no longer arms the voice replay (it took
 // over every voice line in the game while live TV or a clip played); the first announced
 // line does (VoiceSeek).
 if(ok){voiceTargetX=p.X;voiceTargetY=p.Y;voiceTargetZ=p.Z;}
 gainState.pending=true;if(ok)gainState.apply(engine,state.registered);
 sdk->logger->InfoF(plugin,"Tablet TV start: %s voice=%u result=%d",name.c_str(),state.voice,ok);if(out)*out=ok;
}
void Clear(RED4ext::IScriptable*,RED4ext::CStackFrame* f,void*,SamuraiNativeLast){++f->code;stopReplays();{std::lock_guard l(seekLock);pendingTiming.clear();}postProbe=false;std::lock_guard l(lock);state.clear(engine);}
void Move(RED4ext::IScriptable*,RED4ext::CStackFrame* f,int32_t* out,SamuraiNativeLast){
 RED4ext::Vector4 p{};RED4ext::GetParameter(f,&p);++f->code;std::lock_guard l(lock);
 if(out)*out=valid(p)?state.move(engine,audioPosition(p.X,p.Y,p.Z)):-4;
 // SamuraiOS 2026-12-06: replayed lines play on this same object, so the next line starts
 // where the tablet is now, not where the clip started.
 if(valid(p)){voiceTargetX=p.X;voiceTargetY=p.Y;voiceTargetZ=p.Z;}
 gainState.apply(engine,state.registered);
}
void SetVolume(RED4ext::IScriptable*,RED4ext::CStackFrame* f,bool* out,SamuraiNativeLast){
 int32_t percent{};RED4ext::GetParameter(f,&percent);++f->code;std::lock_guard l(lock);
 voiceFollow.gainPending=true;
 bool ok=gainState.set(float(percent));if(ok)gainState.apply(engine,state.registered);if(out)*out=ok;
}
void VolumeStatus(RED4ext::IScriptable*,RED4ext::CStackFrame* f,int32_t* out,SamuraiNativeLast){
 ++f->code;std::lock_guard l(lock);if(out)*out=state.registered?(gainState.pending?0:1):-1;
}
void VolumePump(RED4ext::IScriptable*,RED4ext::CStackFrame* f,void*,SamuraiNativeLast){
 ++f->code;std::lock_guard l(lock);gainState.apply(engine,state.registered);
}
void VoiceSeek(RED4ext::IScriptable*,RED4ext::CStackFrame* f,void*,SamuraiNativeLast){
 float seek=0,duration=0;RED4ext::GetParameter(f,&seek);RED4ext::GetParameter(f,&duration);++f->code;
 // SamuraiOS 2026-12-06: the announcement of the next line, called just before the line is
 // played. It also arms the replay (and the capture of the line's switches) if it was off.
 {std::lock_guard l(seekLock);pendingTiming.push_back({static_cast<int32_t>(seek*1000.0f),static_cast<int32_t>(duration*1000.0f),std::chrono::steady_clock::now()});}
 if(!postProbe.exchange(true)){postLogBudget=0;switchLogBudget=0;passLogBudget=0;sdk->logger->Info(plugin,"Voice replay armed (announced lines only)");}
}
// Deterministic playback: post the localized .wem directly on the tablet emitter,
// bypassing the game's dialogue queue entirely.
void PlayWem(RED4ext::IScriptable*,RED4ext::CStackFrame* f,bool* out,SamuraiNativeLast){
 RED4ext::CString path;int32_t seekMs=0,durMs=0;
 RED4ext::GetParameter(f,&path);RED4ext::GetParameter(f,&seekMs);RED4ext::GetParameter(f,&durMs);++f->code;
 bool ok=false;
 if(path.c_str()&&*path.c_str()){
  AudioWorldTransform t=audioPosition(voiceTargetX.load(),voiceTargetY.load(),voiceTargetZ.load());
  engine.move(AudioVoice::object,t);
  if(setSwitchIdF){
   uint32_t speaker=std::strstr(path.c_str(),"ziggy")?383049720u:1801258597u;
   setSwitchIdF(4253213040u,speaker,AudioVoice::object);
   setSwitchIdF(3757380549u,1197931255u,AudioVoice::object);
  }
  struct ExtSrc{uint32_t cookie;int32_t codec;const char* file;uint32_t idFile;uint32_t pad;void* mem;uint32_t memSize;uint32_t type;};
  ExtSrc ext{0x0990B790u,4,path.c_str(),0,0,nullptr,0,0};
  uint32_t pid=engine.playExt("vo_matrix",AudioVoice::object,1,&ext);
  if(pid){
   if(seekMs>0&&seekEvent)seekEvent("vo_matrix",AudioVoice::object,seekMs,false,pid);
   {std::lock_guard l(replayLock);replayIds.push_back(pid);}
   if(durMs>seekMs){
    auto end=std::chrono::steady_clock::now()+std::chrono::milliseconds(durMs-seekMs);
    std::lock_guard l(endLock);replayEnds.push_back({pid,end});
   }
   ok=true;
   sdk->logger->InfoF(plugin,"VoiceWem pid=%u seekMs=%d durMs=%d path=%s",pid,seekMs,durMs,path.c_str());
  }else sdk->logger->InfoF(plugin,"VoiceWem failed path=%s",path.c_str());
 }
 if(out)*out=ok;
}
void VoiceBegin(RED4ext::IScriptable*,RED4ext::CStackFrame* f,void*,SamuraiNativeLast){
 RED4ext::Vector4 p{};RED4ext::GetParameter(f,&p);++f->code;stopReplays();{std::lock_guard l(seekLock);pendingTiming.clear();}std::lock_guard l(lock);
 voiceFollow.clear();extraObjects.clear();voiceObjects.clear();listedNew=false;adoptAt={};extraLogAt={};postProbe=false;
 if(!valid(p)||!activeObjects||!freeObjects)return;
 postProbe=true;postLogBudget=0;switchLogBudget=0;voiceTargetX=p.X;voiceTargetY=p.Y;voiceTargetZ=p.Z;
 auto before=engine.active();voiceFollow.begin(before,audioPosition(p.X,p.Y,p.Z),engine.activeOK);captureAt={};
}
void VoiceClear(RED4ext::IScriptable*,RED4ext::CStackFrame* f,void*,SamuraiNativeLast){
 ++f->code;const size_t stopped=stopReplays();{std::lock_guard l(seekLock);pendingTiming.clear();}
 const bool was=postProbe.exchange(false);
 sdk->logger->InfoF(plugin,"Voice replay cleared: %zu replayed line(s) stopped%s",stopped,was?", replay off":"");
 std::lock_guard l(lock);voiceFollow.clear();extraObjects.clear();voiceObjects.clear();listedNew=false;
}
void VoiceMove(RED4ext::IScriptable*,RED4ext::CStackFrame* f,int32_t* out,SamuraiNativeLast){
 RED4ext::Vector4 target{},signature{};RED4ext::GetParameter(f,&target);RED4ext::GetParameter(f,&signature);++f->code;std::lock_guard l(lock);
 if(valid(target)){voiceTargetX=target.X;voiceTargetY=target.Y;voiceTargetZ=target.Z;}
 if(valid(target)&&valid(signature)&&voiceFollow.enabled){
  voiceFollow.remember(audioPosition(signature.X,signature.Y,signature.Z));
  auto now=std::chrono::steady_clock::now();
  if(!voiceFollow.object&&now>=captureAt){
   captureAt=now+std::chrono::milliseconds(100);
   if(voiceFollow.capture(engine))sdk->logger->InfoF(plugin,"Episode voice emitter identified: %llu",voiceFollow.object);
  }
  const float ratio=gainState.percent/100.f;
  const AudioWorldTransform targetPos=audioPosition(target.X,target.Y,target.Z);
  if(now>=adoptAt){
   adoptAt=now+std::chrono::milliseconds(200);
   auto act=engine.active();
   if(!listedNew){
    listedNew=true;int n=0;
    for(uint64_t id:act){
     if(std::find(voiceFollow.baseline.begin(),voiceFollow.baseline.end(),id)!=voiceFollow.baseline.end())continue;
     AudioWorldTransform p;if(!engine.position(id,p))continue;
     sdk->logger->InfoF(plugin,"VoiceNew id=%llu pos=%.2f %.2f %.2f",id,p.pos[0],p.pos[1],p.pos[2]);
     if(++n>=24)break;
    }
   }
   for(uint64_t id:act){
    if(std::find(voiceFollow.baseline.begin(),voiceFollow.baseline.end(),id)!=voiceFollow.baseline.end())continue;
    if(std::find(extraObjects.begin(),extraObjects.end(),id)!=extraObjects.end())continue;
    AudioWorldTransform p;if(!engine.position(id,p))continue;
    double dt=0,ds=0;
    for(int i=0;i<3;++i){double a=p.pos[i]-targetPos.pos[i];dt+=a*a;double b=p.pos[i]-voiceFollow.signatures[0].pos[i];ds+=b*b;}
    if(dt<9.0||ds<9.0){
     extraObjects.push_back(id);
     sdk->logger->InfoF(plugin,"VoiceAdopt id=%llu pos=%.2f %.2f %.2f dTarget=%.2f dAnchor=%.2f",id,p.pos[0],p.pos[1],p.pos[2],std::sqrt(dt),std::sqrt(ds));
    }
   }
   for(size_t i=extraObjects.size();i-->0;){AudioWorldTransform p;if(!engine.position(extraObjects[i],p))extraObjects.erase(extraObjects.begin()+i);}
  }
  for(uint64_t id:extraObjects)engine.move(id,targetPos);
  for(uint64_t id:voiceObjects)engine.move(id,targetPos);
  tickReplayEnds();
  if(now>=extraLogAt){
   extraLogAt=now+std::chrono::seconds(2);
   sdk->logger->InfoF(plugin,"VoiceTrack count=%zu captured=%llu status=%d voice=%zu",extraObjects.size(),voiceFollow.object,voiceFollow.status,voiceObjects.size());
   for(size_t i=0;i<extraObjects.size()&&i<12;++i){AudioWorldTransform p;if(engine.position(extraObjects[i],p))sdk->logger->InfoF(plugin,"VoiceAt id=%llu pos=%.2f %.2f %.2f",extraObjects[i],p.pos[0],p.pos[1],p.pos[2]);}
   for(size_t i=0;i<voiceObjects.size()&&i<12;++i){AudioWorldTransform p;if(engine.position(voiceObjects[i],p))sdk->logger->InfoF(plugin,"VoiceAtV id=%llu pos=%.2f %.2f %.2f",voiceObjects[i],p.pos[0],p.pos[1],p.pos[2]);}
  }
  voiceFollow.move(engine,targetPos,ratio<=1.f?ratio*ratio:ratio);
 }
 if(out)*out=voiceFollow.status;
}
void VoiceRead(RED4ext::IScriptable*,RED4ext::CStackFrame* f,RED4ext::Vector4* out,SamuraiNativeLast){
 ++f->code;std::lock_guard l(lock);if(!out)return;*out={};AudioWorldTransform p;
 if(voiceFollow.object&&engine.position(voiceFollow.object,p)){out->X=float(p.pos[0]);out->Y=float(p.pos[2]);out->Z=float(p.pos[1]);out->W=1;}
}
void Status(RED4ext::IScriptable*,RED4ext::CStackFrame* f,int32_t* out,SamuraiNativeLast){++f->code;std::lock_guard l(lock);if(out)*out=state.status;}
void Read(RED4ext::IScriptable*,RED4ext::CStackFrame* f,RED4ext::Vector4* out,SamuraiNativeLast){
 ++f->code;std::lock_guard l(lock);if(!out)return;*out={};AudioWorldTransform p;
 if(state.voice&&initialized()&&query(state.object,&p)==1){out->X=float(p.pos[0]);out->Y=float(p.pos[2]);out->Z=float(p.pos[1]);out->W=1;}
}
}
RED4EXT_C_EXPORT void RED4EXT_CALL RegisterTypes(){}
RED4EXT_C_EXPORT void RED4EXT_CALL PostRegisterTypes(){
 auto r=RED4ext::CRTTISystem::Get();RED4ext::CBaseFunction::Flags flags{};flags.isNative=true;flags.isStatic=true;
 auto a=RED4ext::CGlobalFunction::Create("SamuraiTVAudioStart","SamuraiTVAudioStart",&Start);a->flags=flags;a->AddParam("String","eventName");a->AddParam("Vector4","position");a->SetReturnType("Bool");r->RegisterFunction(a);
 auto c=RED4ext::CGlobalFunction::Create("SamuraiTVAudioClear","SamuraiTVAudioClear",&Clear);c->flags=flags;r->RegisterFunction(c);
 auto m=RED4ext::CGlobalFunction::Create("SamuraiTVAudioMove","SamuraiTVAudioMove",&Move);m->flags=flags;m->AddParam("Vector4","position");m->SetReturnType("Int32");r->RegisterFunction(m);
 auto s=RED4ext::CGlobalFunction::Create("SamuraiTVAudioStatus","SamuraiTVAudioStatus",&Status);s->flags=flags;s->SetReturnType("Int32");r->RegisterFunction(s);
 auto p=RED4ext::CGlobalFunction::Create("SamuraiTVAudioRead","SamuraiTVAudioRead",&Read);p->flags=flags;p->SetReturnType("Vector4");r->RegisterFunction(p);
 auto v=RED4ext::CGlobalFunction::Create("SamuraiTVAudioSetVolume","SamuraiTVAudioSetVolume",&SetVolume);v->flags=flags;v->AddParam("Int32","percent");v->SetReturnType("Bool");r->RegisterFunction(v);
 auto g=RED4ext::CGlobalFunction::Create("SamuraiTVAudioVolumeStatus","SamuraiTVAudioVolumeStatus",&VolumeStatus);g->flags=flags;g->SetReturnType("Int32");r->RegisterFunction(g);
 auto vb=RED4ext::CGlobalFunction::Create("SamuraiTVVoiceBegin","SamuraiTVVoiceBegin",&VoiceBegin);vb->flags=flags;vb->AddParam("Vector4","signature");r->RegisterFunction(vb);
 auto vc=RED4ext::CGlobalFunction::Create("SamuraiTVVoiceClear","SamuraiTVVoiceClear",&VoiceClear);vc->flags=flags;r->RegisterFunction(vc);
 auto vs=RED4ext::CGlobalFunction::Create("SamuraiTVVoiceSeek","SamuraiTVVoiceSeek",&VoiceSeek);vs->flags=flags;vs->AddParam("Float","seek");vs->AddParam("Float","duration");r->RegisterFunction(vs);
 auto pw=RED4ext::CGlobalFunction::Create("SamuraiTVVoicePlayWem","SamuraiTVVoicePlayWem",&PlayWem);pw->flags=flags;pw->AddParam("String","path");pw->AddParam("Int32","seekMs");pw->AddParam("Int32","durationMs");pw->SetReturnType("Bool");r->RegisterFunction(pw);
 auto vm=RED4ext::CGlobalFunction::Create("SamuraiTVVoiceMove","SamuraiTVVoiceMove",&VoiceMove);vm->flags=flags;vm->AddParam("Vector4","position");vm->AddParam("Vector4","signature");vm->SetReturnType("Int32");r->RegisterFunction(vm);
 auto vr=RED4ext::CGlobalFunction::Create("SamuraiTVVoiceRead","SamuraiTVVoiceRead",&VoiceRead);vr->flags=flags;vr->SetReturnType("Vector4");r->RegisterFunction(vr);
 auto pump=RED4ext::CGlobalFunction::Create("SamuraiTVAudioPump","SamuraiTVAudioPump",&VolumePump);pump->flags=flags;r->RegisterFunction(pump);
}
RED4EXT_C_EXPORT bool RED4EXT_CALL Main(RED4ext::v1::PluginHandle h,RED4ext::v1::EMainReason reason,const RED4ext::v1::Sdk* api){
 if(reason==RED4ext::v1::EMainReason::Load){
  plugin=h;sdk=api;auto exe=GetModuleHandleW(nullptr);
  post=(PostFn)GetProcAddress(exe,"?PostEvent@SoundEngine@AK@@YAIPEBD_KIP6AXW4AkCallbackType@@PEAUAkCallbackInfo@@@ZPEAXIPEAUAkExternalSourceInfo@@I@Z");
  postId=(PostIdFn)GetProcAddress(exe,"?PostEvent@SoundEngine@AK@@YAII_KIP6AXW4AkCallbackType@@PEAUAkCallbackInfo@@@ZPEAXIPEAUAkExternalSourceInfo@@I@Z");
  postW=(PostWFn)GetProcAddress(exe,"?PostEvent@SoundEngine@AK@@YAIPEB_W_KIP6AXW4AkCallbackType@@PEAUAkCallbackInfo@@@ZPEAXIPEAUAkExternalSourceInfo@@I@Z");
  actionC=(ActionFn)GetProcAddress(exe,"?ExecuteActionOnEvent@SoundEngine@AK@@YA?AW4AKRESULT@@PEBDW4AkActionOnEventType@12@_KHW4AkCurveInterpolation@@I@Z");
  actionId=(ActionIdFn)GetProcAddress(exe,"?ExecuteActionOnEvent@SoundEngine@AK@@YA?AW4AKRESULT@@IW4AkActionOnEventType@12@_KHW4AkCurveInterpolation@@I@Z");
  setSwitchIdF=(SetSwitchIdFn)GetProcAddress(exe,"?SetSwitch@SoundEngine@AK@@YA?AW4AKRESULT@@II_K@Z");
  setSwitchStrF=(SetSwitchStrFn)GetProcAddress(exe,"?SetSwitch@SoundEngine@AK@@YA?AW4AKRESULT@@PEBD0_K@Z");
  seekEvent=(SeekFn)GetProcAddress(exe,"?SeekOnEvent@SoundEngine@AK@@YA?AW4AKRESULT@@PEBD_KH_NI@Z");
  set=(SetFn)GetProcAddress(exe,"?SetPosition@SoundEngine@AK@@YA?AW4AKRESULT@@_KAEBVAkWorldTransform@@W4AkSetPositionFlags@@@Z");
  reg=(RegFn)GetProcAddress(exe,"?RegisterGameObj@SoundEngine@AK@@YA?AW4AKRESULT@@_K@Z");
  unreg=(RegFn)GetProcAddress(exe,"?UnregisterGameObj@SoundEngine@AK@@YA?AW4AKRESULT@@_K@Z");
  stop=(StopFn)GetProcAddress(exe,"?StopPlayingID@SoundEngine@AK@@YAXIHW4AkCurveInterpolation@@@Z");
  query=(QueryFn)GetProcAddress(exe,"?GetPosition@Query@SoundEngine@AK@@YA?AW4AKRESULT@@_KAEAVAkWorldTransform@@@Z");
  initialized=(InitFn)GetProcAddress(exe,"?IsInitialized@SoundEngine@AK@@YA_NXZ");
  listeners=(ListenersFn)GetProcAddress(exe,"?GetListeners@Query@SoundEngine@AK@@YA?AW4AKRESULT@@_KPEA_KAEAI@Z");
  outputGain=(GainFn)GetProcAddress(exe,"?SetGameObjectOutputBusVolume@SoundEngine@AK@@YA?AW4AKRESULT@@_K0M@Z");
  if(!post||!set||!reg||!unreg||!stop||!query||!initialized||!listeners||!outputGain)return false;
  activeObjects=(ActiveFn)GetProcAddress(exe,"?GetActiveGameObjects@Query@SoundEngine@AK@@YA?AW4AKRESULT@@AEAV?$AkArray@_K_KU?$AkArrayAllocatorNoAlign@$0A@@@UAkGrowByPolicy_Proportional@@U?$AkAssignmentMovePolicy@_K@@@@@Z");
  freeObjects=(FreeFn)GetProcAddress(exe,"?Free@MemoryMgr@AK@@YAXHPEAX@Z");
  auto r=RED4ext::CRTTISystem::Get();r->AddRegisterCallback(RegisterTypes);r->AddPostRegisterCallback(PostRegisterTypes);
  MH_Initialize();
  auto hookOne=[&](LPVOID target,LPVOID detour,LPVOID* original,const char* label){
   if(!target)return;
   if(MH_CreateHook(target,detour,original)==MH_OK&&MH_EnableHook(target)==MH_OK){hookReady=true;sdk->logger->InfoF(plugin,"Audio probe hook %s active",label);}
   else sdk->logger->InfoF(plugin,"Audio probe hook %s failed",label);
  };
  hookOne(reinterpret_cast<LPVOID>(post),reinterpret_cast<LPVOID>(&PostEventHook),reinterpret_cast<LPVOID*>(&realPost),"postChar");
  hookOne(reinterpret_cast<LPVOID>(postId),reinterpret_cast<LPVOID>(&PostIdHook),reinterpret_cast<LPVOID*>(&realPostId),"postId");
  hookOne(reinterpret_cast<LPVOID>(postW),reinterpret_cast<LPVOID>(&PostWHook),reinterpret_cast<LPVOID*>(&realPostW),"postWide");
  hookOne(reinterpret_cast<LPVOID>(actionC),reinterpret_cast<LPVOID>(&ActionHook),reinterpret_cast<LPVOID*>(&realActionC),"actionChar");
  hookOne(reinterpret_cast<LPVOID>(actionId),reinterpret_cast<LPVOID>(&ActionIdHook),reinterpret_cast<LPVOID*>(&realActionId),"actionId");
  hookOne(reinterpret_cast<LPVOID>(setSwitchIdF),reinterpret_cast<LPVOID>(&SetSwitchIdHook),reinterpret_cast<LPVOID*>(&realSetSwitchId),"switchId");
  hookOne(reinterpret_cast<LPVOID>(setSwitchStrF),reinterpret_cast<LPVOID>(&SetSwitchStrHook),reinterpret_cast<LPVOID*>(&realSetSwitchStr),"switchStr");
  api->logger->Info(h,"Tablet TV direct audio emitter loaded (1.2.0, game " SAMURAI_GAME_BUILD "); voice replay limited to announced lines (SamuraiOS 2026-12-06)");
 }else if(reason==RED4ext::v1::EMainReason::Unload){
  if(hookReady){
   if(post)MH_DisableHook(reinterpret_cast<LPVOID>(post));if(postId)MH_DisableHook(reinterpret_cast<LPVOID>(postId));
   if(postW)MH_DisableHook(reinterpret_cast<LPVOID>(postW));if(actionC)MH_DisableHook(reinterpret_cast<LPVOID>(actionC));
   if(actionId)MH_DisableHook(reinterpret_cast<LPVOID>(actionId));
   if(setSwitchIdF)MH_DisableHook(reinterpret_cast<LPVOID>(setSwitchIdF));if(setSwitchStrF)MH_DisableHook(reinterpret_cast<LPVOID>(setSwitchStrF));MH_Uninitialize();
  }
  std::lock_guard l(lock);state.clear(engine);
 }
 return true;
}
// The game build is the SDK's (2026-12-14). The SDK resolves game functions by address hashes
// that change between game builds: 1.1.1, built "any game build" with the 2.50 SDK, loaded on
// 2.51 and then stopped the game at the address resolver (CGlobalFunction_ctor, which 2.51
// inlined; Memory_Vault_Free and Memory_PoolStorage_OOM are gone too). So a DLL declares the
// one build its SDK is for, and RED4ext skips it cleanly on any other:
//   SDK a34f0ad (third_party\RED4ext.SDK)       -> 2.50, the DLL up to 1.1.0
//   SDK PR #241 b7dcc74 (RED4ext.SDK-2.51)      -> 2.51, 1.2.0 (unmerged PR; swap for the
//                                                  official SDK once it has 2.51)
RED4EXT_C_EXPORT void RED4EXT_CALL Query(RED4ext::v1::PluginInfo* p){p->name=L"SamuraiTabletAudio";p->author=L"Samurai";p->version=RED4EXT_V1_SEMVER(1,2,0);p->runtime=SAMURAI_RUNTIME;p->sdk=RED4EXT_V1_SDK_VERSION_CURRENT;}
RED4EXT_C_EXPORT uint32_t RED4EXT_CALL Supports(){return RED4EXT_API_VERSION_1;}
