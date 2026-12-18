#include "Actions.hpp"
#include <cassert>
#include <iomanip>
using namespace tea;
static void check(const Pose& p){
 for(float a:p)assert(std::isfinite(a));
 for(int j:{RightOpen,LeftOpen,Breath,Cheek,Mouth,Sip,FrameRise})
   assert(p[j]>=-1.e-6&&p[j]<=1.00001);
 for(int j:{Lock,Tail,Cape,Pearl,SleeveR,SleeveL,LookX,LookY})assert(std::abs(p[j])<1.00001);
 assert(p[AngleZ]*p[BodyX]<=.00001);
 assert(p[FoldR]==std::max({p[Tea],p[Flower],p[Think],p[Adjust]}));
 assert(p[FoldL]==std::max(p[Tea],p[Wave]));
 int count=0;
 for(int j:{Adjust,Think,Tea,Flower,Wave})count+=p[j]>.00001f;
 assert(count<=1);
}
int main(){
 for(int hz:{30,60,120}){
   const double dt=1./hz;
   Animator a;
   int closes=0;double seam=0;
   Pose start{};
   for(int f=1;f<=84*hz;f++){
     const auto prev=a.pose;
     a.step(dt,0,0,true);check(a.pose);
     if(f==42*hz)start=a.pose;
     if(f>42*hz&&prev[RightOpen]>.5&&a.pose[RightOpen]<=.5)closes++;
   }
   for(unsigned j=0;j<nParam;j++)seam=std::max(seam,std::abs(double(start[j])-a.pose[j]));
   assert(seam<.00015&&closes==14);
   a.paused=true;const Pose frozen=a.pose;a.step(1.,.9,0);assert(a.pose==frozen);a.paused=false;
   for(int i=0;i<hz/10;i++)a.step(dt,.85,-.21,true);
   assert(a.pose[LookX]>.57&&a.pose[AngleX]<4);
   for(int i=0;i<hz*4;i++)a.step(dt,.85,-.21,true);
   assert(a.pose[AngleX]>6&&a.pose[LookX]>.4);
   a.wink();
   for(int i=0;i<hz*.72;i++){a.step(dt,.85,-.21,true);check(a.pose);if(i>hz*.18)assert(a.pose[LeftOpen]>.8&&a.pose[RightOpen]<.01);}
   a.sway();
   for(int i=0;i<4*hz;i++){a.step(dt,.85,-.21);check(a.pose);}
   std::cout<<hz<<" Hz. Idle seam "<<seam<<", blink count "<<closes<<", pause, gaze, lean and wink OK.\n";
 }
 // Interrupt at every moving frame, test new requests during release, and
 // compare the first change of hand speed against an immediate reversal.
 int n=0,ending=0;
 double oldImpulse=0,newImpulse=0,worst=0;
 constexpr double dt=1./120;
 Animator a;
 for(int f=0;f<180;f++)a.step(dt,-.83,.29,true);
 const Pose base=a.pose;
 for(int i=0;i<ActionPlayer::count;i++){
   ActionPlayer current;current.play(Action(i));
   auto prev=base;
   for(int f=1;f<clips[i].intervals*2;f++){
     Pose p=current.tick(dt,base);check(p);
     int j=ActionPlayer::currentHand(p);
     if(j>=0){
       GestureHandoff h;h.begin(p,base,&current);
       assert(h.holding()&&h.duration<.75&&h.tick(0,base)==p);
       ActionPlayer next;next.play(Action((i+1)%ActionPlayer::count));
       double v=p[j]-prev[j];
       auto old=ActionPlayer::returnToRest(p,base,dt/ActionPlayer::settleTime(p));
       oldImpulse+=std::abs(old[j]-p[j]-v);
       for(int k=0;h.holding();k++){
         double remaining=h.remaining();
         Pose target=next.tick(h.nextStep(dt),base);
         Pose now=h.tick(dt,target);check(now);
         if(!k)newImpulse+=std::abs(now[j]-p[j]-v);
         if(h.holding()){
           assert(next.t==0&&h.remaining()<remaining);
           assert(h.tick(0,target)==now);
           int active=ActionPlayer::currentHand(now);
           assert(active<0||active==j);
           if(k==2){h.begin(now,base,&next);assert(h.elapsed>0);}
         }else assert(now==target);
         assert(k<100);
       }
       worst=std::max(worst,h.duration);ending+=h.finish;n++;
     }
     prev=p;
   }
 }
 std::cout<<n<<" interruptions at 120 Hz, "<<ending<<" natural endings. Longest "<<worst<<" s. Mean change in hand travel per frame "<<oldImpulse/n<<" -> "<<newImpulse/n<<std::endl;
 assert(n>=1900&&newImpulse<oldImpulse*.27);
}
