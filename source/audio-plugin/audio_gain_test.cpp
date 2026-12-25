#include "audio_gain.hpp"
#include <cassert>
#include <cmath>
#include <limits>
struct FakeGain {
 int calls=0;bool ready=false;float value=-1;
 bool gain(uint64_t id,float v){assert(id==0x53414D5552414901ull);++calls;value=v;return ready;}
};
int main(){
 AudioGain g;FakeGain e;
 assert(g.percent==100&&g.pending);
 assert(!g.set(std::numeric_limits<float>::quiet_NaN()));
 assert(!g.set(std::numeric_limits<float>::infinity()));
 assert(g.percent==100);
 assert(g.set(-10)&&g.percent==0);assert(g.apply(e,false)&&e.calls==0);
 assert(!g.apply(e,true)&&g.pending&&e.value==0);
 e.ready=true;assert(g.apply(e,true)&&!g.pending&&e.value==0);
 assert(g.set(50));assert(g.apply(e,true)&&std::abs(e.value-.25f)<.0001f);
 auto n=e.calls;assert(g.apply(e,true)&&e.calls==n);
 g.pending=true;assert(g.apply(e,true)&&g.percent==50&&e.calls==n+1);
 assert(g.set(100)&&g.apply(e,true)&&e.value==1);
 assert(g.set(150)&&g.apply(e,true)&&e.value==1.5f);
 assert(g.set(200)&&g.percent==200&&g.apply(e,true)&&e.value==2);
 assert(g.set(300)&&g.percent==300&&g.apply(e,true)&&e.value==3);
 assert(g.set(999)&&g.percent==300&&g.apply(e,true)&&e.value==3);
}
