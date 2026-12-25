#pragma once
#include <cstdint>
struct AudioWorldTransform {float front[3]={0,0,1};float top[3]={0,1,0};double pos[3]{};};
static_assert(sizeof(AudioWorldTransform)==48);
inline AudioWorldTransform audioPosition(float x,float y,float z){AudioWorldTransform t;t.pos[0]=x;t.pos[1]=z;t.pos[2]=y;return t;}
struct AudioVoice {
 static constexpr uint64_t object=0x53414D5552414901ull;
 bool registered=false;uint32_t voice=0;int status=0;
 template<class E>void clear(E& e){if(voice)e.stop(voice);if(registered)e.remove(object);voice=0;registered=false;status=0;}
 template<class E>bool start(E& e,const char* event,const AudioWorldTransform& p){
  clear(e);if(!e.add(object)){status=-1;return false;}registered=true;
  if(!e.move(object,p)){clear(e);status=-2;return false;}
  voice=e.play(event,object);if(!voice){clear(e);status=-3;return false;}status=2;return true;
 }
 template<class E>int move(E& e,const AudioWorldTransform& p){if(voice)status=e.move(object,p)?2:-2;return status;}
};
