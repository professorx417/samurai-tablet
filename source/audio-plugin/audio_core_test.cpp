#include "audio_core.hpp"
#include <cassert>
struct Fake {
 int adds=0,removes=0,plays=0,stops=0,moves=0;bool fail=false;AudioWorldTransform pos;
 bool add(uint64_t id){assert(id==AudioVoice::object);++adds;return true;}
 void remove(uint64_t id){assert(id==AudioVoice::object);++removes;}
 bool move(uint64_t id,const AudioWorldTransform& t){assert(id==AudioVoice::object);pos=t;++moves;return true;}
 uint32_t play(const char*,uint64_t id){assert(id==AudioVoice::object);++plays;return fail?0:100+plays;}
 void stop(uint32_t id){assert(id>=101);++stops;}
};
int main(){Fake e;AudioVoice v;auto p=audioPosition(-976,1630,4);assert(p.pos[0]==-976&&p.pos[1]==4&&p.pos[2]==1630);
 assert(v.start(e,"tv_channel",p));auto id=v.voice;
 for(int i=0;i<100;++i){v.move(e,audioPosition(float(i),2,3));assert(e.pos.pos[0]==i&&v.voice==id);}
 assert(e.plays==1&&e.stops==0);
 assert(v.start(e,"other_channel",p));assert(e.stops==1&&e.removes==1&&e.plays==2);
 v.clear(e);assert(e.stops==2&&e.removes==2&&!v.voice);v.clear(e);assert(e.stops==2);
 e.fail=true;assert(!v.start(e,"missing",p));assert(!v.registered&&!v.voice&&e.removes==3);
}
