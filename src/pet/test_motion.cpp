#include "Motion.hpp"
#include <iomanip>
using namespace tea;
int main(){
 Animator a;a.constant=true;
 const int n=sampleCount;
 for(int i=0;i<2*n-1;i++)a.step(1./60,0,0);
 Pose last=a.pose,first;double peak=0,step=0,worst=0;int peaks=0;
 for(int i=0;i<=n;i++){
  a.step(1./60,0,0);auto p=a.pose;
  if(i==0)first=p;
  double z=p[AngleZ];peak=std::max(peak,std::abs(z));
  step=std::max(step,std::abs(z-last[AngleZ]));
  if(i<n&&last[AngleZ]<0&&z>=0)peaks++;
  if(i==n)for(int k=0;k<nParam;k++)worst=std::max(worst,std::abs(double(first[k])-p[k]));
  if(i%19==0)std::cout<<i<<"  "<<std::fixed<<std::setprecision(2)<<z<<"  "<<p[AngleY]<<"  "<<p[BodyX]<<"  "<<p[Lock]<<"\n";
  last=p;
 }
 std::cout<<"turns "<<peaks<<"  peak "<<peak<<"  maxStep "<<step<<"  seam "<<std::setprecision(8)<<worst<<std::endl;
 require(peaks==3&&peak<6.8&&step<.70&&worst<.001,"motion continuity error");
}
