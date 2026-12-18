#include "Motion.hpp"
#include <iomanip>
using namespace tea;
int main(){
 for(int hz:{30,60,120}){
  Animator a;
  Pose old=a.pose;int turns=0;double change=0,pupil=0,maxRoll=0;
  for(int i=0;i<=hz*8;i++){
   if(i==hz*2)a.sway();
   a.step(1./hz,-.9,.43);
   auto p=a.pose;
   if(i>=hz*2&&i<hz*6){
     change=std::max(change,double(std::abs(p[AngleZ]-old[AngleZ])));
     maxRoll=std::max(maxRoll,double(std::abs(p[AngleZ])));
     pupil=std::max(pupil,double(std::abs(p[LookX]-old[LookX])));
     if(old[AngleZ]<0&&p[AngleZ]>=0)turns++;
   }
   old=p;
  }
  std::cout<<hz<<" Hz, actual cycles "<<turns<<", peak "<<maxRoll<<", roll step "<<change<<", gaze step "<<pupil<<std::endl;
  require(turns==2&&maxRoll<6.8&&change*hz<50&&pupil*hz<4&&a.activity==0);
 }
}
