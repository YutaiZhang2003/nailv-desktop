#pragma once
#include "Hop.hpp"
#include "SceneData.hpp"

namespace tea {
struct ActionPlayer {
 static constexpr int count=int(Action::Count);
 static_assert(count==sizeof(clips)/sizeof(Clip));
 int current=-1,previous=-1;
 bool occasional=true;
 double t=0,wait=13.5;
 unsigned state=0xace11157u;
 bool active() const { return current>=0; }
 unsigned next(){
   state^=state<<13;state^=state>>17;state^=state<<5;
   return state;
 }
 void resetDelay(){ wait=38+next()%31; }
 void stop(){ current=-1;t=0;resetDelay(); }
 void play(Action which){
   int i=int(which);
   if(i>=0&&i<count){current=i;previous=i;t=0;}
 }
 // The only automatic choices are non-reactive gestures. Avoid starting one
 // just before the idle sway, immediately after a tap, or while dragging.
 void idle(double dt,const Animator& base,bool free){
   if(!occasional||!free||active()||base.constant||base.calm||base.paused||dt<=0)return;
   wait-=dt;
   double phase=std::fmod(base.time+2.2,27.3);
   if(wait>0||phase>=18.1||base.activity>.001||base.time-base.lastTap<5||base.time-base.smileAt<3)return;
   constexpr Action list[]={Action::AdjustGlasses,Action::Ponder,Action::Doze,Action::CandyFlower,Action::MilkTea,Action::Wave};
   unsigned i=next()%6;
   if(int(list[i])==previous)i=(i+1+next()%5)%6;
   play(list[i]);
 }
 static Pose sample(const Clip &clip,double seconds){
   const double frame=std::clamp(seconds*60.,0.,double(clip.intervals));
   const int i=std::min(int(frame),clip.intervals-1);
   return HopPlayer::mix(clip.samples[i],clip.samples[i+1],frame-i);
 }
 // Keep both wrist paths locked to the active hand when cancelling a gesture mid-reach.
 static void syncHands(Pose &p) {
   p[FoldR]=std::max({p[Adjust],p[Tea],p[Think],p[Flower]});
   p[FoldL]=std::max(p[Tea],p[Wave]);
   // Select the shoulder-to-wrist trajectory before applying travel. Every
   // trajectory shares the same sleeve vertices and the same neutral pose.
   p[ArmPathR]=!p[FoldR]||p[Adjust]==p[FoldR]?0:p[Think]==p[FoldR]?1:p[Tea]==p[FoldR]?2:3;
   p[ArmPathL]=p[Wave]>p[Tea]?1:0;
 }
 // An interrupted gesture returns along the descending portion of its
 // own clip. Do not mix two categorical arm paths while a palm is open.
 static int currentHand(const Pose& p){
   for(int j:{Tea,Flower,Adjust,Think,Wave})if(p[j]>0.f)return j;
   return -1;
 }
 static double settleTime(const Pose& p){
   int hand=currentHand(p);
   if(hand<0)return .245;
   const auto full=(hand==Tea||hand==Flower)?.657:.535;
   return .196+(full-.196)*std::sqrt(std::min(1.f,p[hand]*.01f));
 }
 static Pose returnToRest(const Pose& from,const Pose& to,double amount){
   if(amount<=0)return from;
   if(amount>=1)return to;
   Pose p=HopPlayer::mix(from,to,ease(0,1,amount));
   int hand=currentHand(from);
   if(hand<0){syncHands(p);return p;}
   const auto action=hand==Tea?Action::MilkTea:hand==Flower?Action::CandyFlower:
        hand==Think?Action::Ponder:hand==Wave?Action::Wave:Action::AdjustGlasses;
   const Clip& clip=clips[int(action)];
   int end=clip.intervals;
   while(end>1&&clip.samples[end-1][hand]==0)end--;
   int start=end;
   while(start>0&&clip.samples[start-1][hand]<from[hand])start--;
   double f=start;
   if(start>0){
     double a=clip.samples[start-1][hand],b=clip.samples[start][hand];
     f=start-1+std::clamp((a-from[hand])/std::max(1.e-9,a-b),0.,1.);
   }
   // Short acceleration ramp followed by the normal braking of the clip.
   double ramp=.19,u=amount<ramp?
      .5*(amount-ramp/M_PI*std::sin(M_PI*amount/ramp)):amount-.5*ramp;
   auto falling=sample(clip,(f+(end-f)*u/(1-.5*ramp))/60.);
   for(int j:{Tea,Adjust,Think,Flower,Wave})p[j]=0;
   p[hand]=std::min(from[hand],falling[hand]);
   for(int j:{SleeveR,SleeveL}){
      if((hand==Wave&&j==SleeveR)||(hand!=Wave&&hand!=Tea&&j==SleeveL))continue;
      p[j]=float(from[j]+(falling[j]-from[j])*ease(0,.376,amount));
   }
   syncHands(p);
   return p;
 }
 Pose tick(double dt,const Pose& base){
   if(!active())return base;
   t+=dt;const Clip &clip=clips[current];
   if(t>=clip.duration){stop();return base;}
   const auto weight=[&](double in,double out){
      return ease(0,in,t)*ease(0,out,clip.duration-t);
   };
   const Pose key=sample(clip,t);
   Pose p=key;
   const auto cross=[&](std::initializer_list<int> group,double w){
     for(int j:group)p[j]=float(base[j]*(1.-w)+key[j]*w);
   };
   // Look first, then transfer weight. When the hand is coming down
   // reacquire the pointer before the head settles over the shoulders.
   cross({LookX,LookY},weight(.276,.67));
   cross({RightOpen,LeftOpen},weight(.198,.33));
   cross({Mouth,Cheek},weight(.29,.48));
   // The authored movement already begins and ends with zero velocity.
   // Add just the remaining live offset instead of braking that movement
   // again when taking over from a turned or tilted idle pose.
   for(int j:{AngleX,AngleY})p[j]+=base[j]*(1-weight(.52,.58));
   for(int j:{AngleZ,BodyX,HeadDrop})p[j]+=base[j]*(1-weight(.57,.5));
   if(p[AngleZ]*p[BodyX]>0)p[BodyX]=-.8f*p[AngleZ];
   cross({Breath},weight(.68,.69));
   cross({Lock,Tail,Pearl,Cape},weight(.50,.39));
   // Maintain the absolute hand travel and the keyed drape. Let just the
   // rest displacement of the hanging sleeve fade as the forearm rises.
   for(int j:{SleeveR,SleeveL})p[j]+=base[j]*(1-weight(.242,.262));
   syncHands(p);
   return p;
 }
};

// A gesture can be interrupted between any two rendering ticks. If it is
// already landing, finish at normal speed. Otherwise brake on its existing
// trajectory before releasing the hand along the return path.
struct GestureHandoff {
 Pose start{},base{},stopped{};
 ActionPlayer outgoing;
 double duration=0,elapsed=0,brake=0;
 bool finish=false,hand=false;
 double remaining()const{return std::max(0.,duration-elapsed);}
 bool holding()const{return hand&&remaining()>0;}
 double nextStep(double dt)const{return holding()?std::max(0.,dt-remaining()):dt;}
 Pose ahead(double delta,const Pose &under)const{
   auto copy=outgoing;
   return copy.tick(delta,under);
 }
 void begin(const Pose &p,const Pose &under,const ActionPlayer *action=nullptr){
   if(holding())return; // A second request replaces only the pending action.
   start=stopped=p;base=under;
   elapsed=brake=0;finish=false;
   int j=ActionPlayer::currentHand(p);
   hand=j>=0;
   duration=action?ActionPlayer::settleTime(p):.155;
   if(!hand||!action||!action->active())return;
   outgoing=*action;
   double left=clips[outgoing.current].duration-outgoing.t;
   if(left<=.66){finish=true;duration=left;return;}
   // The integrated velocity 1 - 3u² + 2u³ reaches zero smoothly and
   // advances by half the braking interval. Never change hand tracks.
   brake=.086;
   stopped=ahead(brake*.5,base);
   if(ActionPlayer::currentHand(stopped)!=j){stopped=start;brake=0;}
   duration=brake+ActionPlayer::settleTime(stopped);
 }
 Pose tick(double dt,const Pose &target){
   elapsed=std::min(duration,elapsed+dt);
   if(remaining()<=0)return target;
   if(elapsed<=0)return start;
   if(finish)return ahead(elapsed,HopPlayer::mix(base,target,ease(0,duration,elapsed)));
   if(elapsed<brake){
     const double u=elapsed/brake;
     return ahead(elapsed*(1-u*u+.5*u*u*u),base);
   }
   return ActionPlayer::returnToRest(stopped,target,(elapsed-brake)/(duration-brake));
 }
};
}
