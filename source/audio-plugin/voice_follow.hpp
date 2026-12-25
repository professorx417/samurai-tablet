#pragma once
#include "audio_core.hpp"
#include <array>
#include <vector>
#include <cstdint>
#include <cmath>
#include <algorithm>
struct VoiceFollow {
 std::vector<uint64_t> baseline;
 std::array<AudioWorldTransform,16> signatures{};
 unsigned samples=0;uint64_t object=0;int status=0;bool enabled=false,gainPending=true;
 void clear(){baseline.clear();samples=0;object=0;enabled=false;status=0;gainPending=true;}
 void begin(const std::vector<uint64_t>& before,const AudioWorldTransform& signature,bool snapshotOK=true){clear();if(!snapshotOK){status=-4;return;}baseline=before;enabled=true;remember(signature);}
 void remember(const AudioWorldTransform& p){signatures[samples++%signatures.size()]=p;}
 bool matches(const AudioWorldTransform& p)const{
  for(unsigned i=0;i<std::min<unsigned>(samples,signatures.size());++i){
   double d=0;for(int j=0;j<3;++j){auto v=p.pos[j]-signatures[i].pos[j];d+=v*v;}
   if(d<.0001)return true; // Require a new emitter at our private speaker's exact 1-cm signature.
  }return false;
 }
 template<class E>bool capture(E& e){
  if(!enabled||object)return object!=0;
  uint64_t candidate=0;unsigned count=0;
  for(auto id:e.active()){
   if(std::find(baseline.begin(),baseline.end(),id)!=baseline.end())continue;
   AudioWorldTransform p;
   if(e.position(id,p)&&matches(p)){candidate=id;++count;}
  }
  if(count!=1){status=count>1?-2:0;return false;}
  object=candidate;status=1;gainPending=true;return true;
 }
 template<class E>bool move(E& e,const AudioWorldTransform& target,float gain){
  if(!object)return false;
  // Never register, stop or unregister this engine-owned speaker.
  if(!e.move(object,target)){status=-3;return false;}
  if(gainPending&&e.gain(object,gain))gainPending=false;
  status=1;return true;
 }
};
