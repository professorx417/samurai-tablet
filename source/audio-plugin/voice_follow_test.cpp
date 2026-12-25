#include "voice_follow.hpp"
#include <cassert>
#include <map>
struct Fake {
 std::vector<uint64_t> ids;std::map<uint64_t,AudioWorldTransform> points;
 uint64_t moved=0,gained=0;
 auto active(){return ids;}
 bool position(uint64_t id,AudioWorldTransform& p){if(!points.count(id))return false;p=points[id];return true;}
 bool move(uint64_t id,const AudioWorldTransform& p){moved=id;points[id]=p;return true;}
 bool gain(uint64_t id,float){gained=id;return true;}
};
int main(){
 Fake e;VoiceFollow f;auto mark=audioPosition(10.137f,20.241f,30.359f),dest=audioPosition(100,200,300);
 e.ids={1,2,3};e.points={{1,mark},{2,audioPosition(0,0,0)},{3,mark}};
 f.begin({1,2},mark);assert(f.capture(e)&&f.object==3);assert(f.move(e,dest,3));assert(e.moved==3&&e.gained==3);
 f.clear();e.moved=0;assert(!f.move(e,dest,1)&&!e.moved);
 e.points[3]=mark;e.ids.push_back(4);e.points[4]=mark;f.begin({1,2},mark);
 assert(!f.capture(e)&&f.status==-2&&!f.object); // Ambiguity never moves arbitrary world audio.
 e.points[4]=audioPosition(40,40,40);assert(f.capture(e)&&f.object==3);
 f.begin({},mark,false);assert(!f.enabled&&!f.capture(e));
 f.begin({1,2,3,4},mark);assert(!f.capture(e)); // Existing NPC / TV sources cannot be adopted.
}
