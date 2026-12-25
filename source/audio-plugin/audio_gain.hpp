#pragma once
#include <cstdint>
#include <cmath>
#include <algorithm>
struct AudioGain {
 float percent=100.f;bool pending=true;
 bool set(float p){
  if(!std::isfinite(p))return false;
  p=std::clamp(p,0.f,300.f);
  if(percent!=p){percent=p;pending=true;}
  return true;
 }
 template<class E>bool apply(E& e,bool registered){
  if(!registered||!pending)return true;
  const float ratio=percent/100.f;
  // Preserve the original quiet-volume curve. Above normal, percentages are
  // direct output-gain multiples: 200%=2x and 300%=3x, not squared gain.
  if(!e.gain(0x53414D5552414901ull,ratio<=1.f?ratio*ratio:ratio))return false;
  pending=false;return true;
 }
};
