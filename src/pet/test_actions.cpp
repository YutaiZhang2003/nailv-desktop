#include "Actions.hpp"
#include <cassert>
#include <set>
using namespace tea;
int main(){
 const Pose base=Animator().pose;
 int poses=0;
 for(int hz:{30,60,120})for(int i=0;i<ActionPlayer::count;i++){
   ActionPlayer actions;
   actions.play(Action(i));
   double dt=1./hz,elapsed=0,top=0;
   Pose p=base;
   while(actions.active()){
     p=actions.tick(dt,base);
     elapsed+=dt;
     assert(p==actions.tick(0,base));
     assert(p[Lift]==0&&p[FootSpread]==0&&p[KneeL]==0&&p[KneeR]==0);
     assert(p[AngleZ]*p[BodyX]<=1.e-6);
     assert(p[RightOpen]>=0&&p[LeftOpen]>=0&&p[RightOpen]<=1&&p[LeftOpen]<=1);
     assert(p[ArmPathR]==(p[Think]?1:p[Tea]?2:p[Flower]?3:0));
     assert(p[ArmPathL]==(p[Wave]?1:0));
     if(p[FoldR]||p[FoldL]){
       Pose releasing=HopPlayer::mix(base,p,.29);
       ActionPlayer::syncHands(releasing);
       assert(releasing[ArmPathR]==p[ArmPathR]&&releasing[ArmPathL]==p[ArmPathL]);
     }
     for(auto v:p)assert(std::isfinite(v));
     for(int k=FoldR;k<nParam;k++)top=std::max(top,double(std::abs(p[k])));
     assert(elapsed<6);poses++;
   }
   assert(p==base&&top>.75&&std::abs(elapsed-clips[i].duration)<dt+1.e-5);
 }
 // Interrupt a gesture at each rendered frame. The hand has to finish
 // its own motion before another action can use its arm.
 int releases=0;
 for(auto& clip:clips)for(int f=0;f<=clip.intervals;f++){
   const Pose& start=clip.samples[f];
   int hand=ActionPlayer::currentHand(start);
   if(hand<0)continue;
   auto n=int(std::ceil(ActionPlayer::settleTime(start)*120));
   assert(ActionPlayer::returnToRest(start,base,0)==start);
   float prev=start[hand];
   for(int j=1;j<=n;j++){
      Pose p=ActionPlayer::returnToRest(start,base,double(j)/n);
      assert(p[hand]<=prev+.0003&&p[hand]>=0);
      prev=p[hand];
      for(int h:{Adjust,Tea,Flower,Think,Wave})if(h!=hand)assert(p[h]==0);
      if(p[hand])assert(p[ArmPathR]==start[ArmPathR]&&p[ArmPathL]==start[ArmPathL]);
      if(j==n)assert(p==base);
   }
   releases++;
 }
 std::cout<<releases<<" handoffs passed. ";
 Animator a;ActionPlayer actions;actions.wait=0;
 a.paused=true;actions.idle(90,a,true);assert(!actions.active());
 a.paused=false;a.constant=true;actions.idle(90,a,true);assert(!actions.active());
 a.constant=false;a.calm=true;actions.idle(90,a,true);assert(!actions.active());
 a.calm=false;actions.occasional=false;actions.idle(90,a,true);assert(!actions.active());
 actions.occasional=true;actions.idle(90,a,false);assert(!actions.active());
 a.time=5;
 std::set<int> seen;int last=-1,occurrences=0;
 for(int i=0;i<60*3600;i++){
   const double dt=1./60;
   a.step(dt,0,0,actions.active());actions.idle(dt,a,true);
   if(actions.active()&&actions.t==0){
     assert(actions.current!=last&&actions.current!=int(Action::Pout)&&!a.activity);
     seen.insert(actions.current);last=actions.current;occurrences++;
   }
   actions.tick(dt,a.pose);
 }
 assert(seen.size()==6&&occurrences>=40&&occurrences<=96);
 std::cout<<poses<<" sampled poses across 7 clips at 30, 60, 120 Hz. Pause and priority checks passed. Simulated one hour with "<<occurrences<<" idle events, "<<seen.size()<<" distinct actions.\n";
}
