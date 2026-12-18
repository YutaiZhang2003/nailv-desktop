#pragma once
#include "Motion.hpp"
#include "HopCurve.hpp"

namespace tea {
// Single in-place hop. The window moves vertically and always lands at its start height.
struct HopPlayer {
 bool active=false;
 double y=0,floor=0,t=0,apex=0;
 void start(double bottom,double headroom,double height) {
   floor=y=bottom;t=0;active=true;
   apex=std::clamp(headroom,0.,height*.122);
 }
 void stop() {active=false;y=floor;}
 static Pose mix(Pose a,const Pose& b,double v) {
   for(unsigned i=0;i<nParam;i++)a[i]+=float((b[i]-a[i])*v);
   return a;
 }
 static Pose sample(double time) {
   constexpr unsigned last=sizeof(littleHop)/sizeof(littleHop[0])-1;
   const double f=std::clamp(time*60.,0.,double(last));
   const unsigned i=std::min(unsigned(f),last-1);
   return mix(littleHop[i],littleHop[i+1],f-i);
 }
 Pose tick(double dt,const Pose& idle) {
   if(!active)return idle;
   t+=dt;
   if(t>=hopTime){stop();return idle;}
   auto p=sample(t);
   y=floor+apex*p[Lift];
   auto result=mix(idle,p,ease(0,.145,t)*ease(hopTime,hopTime-.21,t));
   // Transfer the lateral gaze over the entire crouch and takeoff. The
   // spatial path of the feet, the flight and the landing are unchanged.
   const double turn=1-ease(0,.394,t)*ease(hopTime,hopTime-.374,t);
   for(int j:{AngleX,AngleZ,BodyX})result[j]=p[j]+turn*idle[j];
   if(result[AngleZ]*result[BodyX]>0)result[BodyX]=-.8f*result[AngleZ];
   const double focus=ease(0,.238,t)*ease(hopTime,hopTime-.378,t);
   for(int j:{LookX,LookY})result[j]=idle[j]+focus*(p[j]-idle[j]);
   return result;
 }
};
}
