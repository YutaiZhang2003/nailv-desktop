#include "Motion.hpp"
#include <iomanip>
using namespace tea;
using Track=std::array<double,7>;
static Track landmarks(Rig& rig,const Pose& p) {
 rig.evaluate(p);
 auto project=[&](bool head,double y) {
  const auto &surf=rig.shapes[head?5:2];
  int nx=head?28:22,ny=head?29:35;
  require(surf.n==(nx+1)*(ny+1));
  double u=(526.-(head?230:194))*nx/(head?610:652),v=(y-(head?8:480))*ny/(head?607:998);
  int x=int(u),j=int(v);double dx=u-x,dy=v-j;
  auto row=[&](int k){auto point=&rig.stream[surf.firstVertex+k*(nx+1)+x];return (point->x*(1-dx)+point[1].x*dx)*1540;};
  return row(j)*(1-dy)+row(j+1)*dy;
 };
 double feet=0;
 for(int k:{0,1}){
   const auto &boot=rig.shapes[k];
   feet+=rig.stream[boot.firstVertex+boot.n-4].x*770;
 }
 return {project(1,180),project(1,412),project(0,545),project(0,603),project(0,700),project(0,804),feet};
}
int main(int argc,char**argv){
 Rig rig("Nailv/Nailv.moc3");
 Animator a;auto neutral=landmarks(rig,a.pose);
 a.constant=true;for(int j=0;j<2*sampleCount-1;j++)a.step(1./60,0,0);
 int opposite[7]={},badLean=0,assessed=0;double worstFoot=0;
 double minZ=0,maxZ=0;Track left{},right{};
 for(int i=0;i<sampleCount;i++){
  a.step(1./60,0,0);
  Track pos=landmarks(rig,a.pose);
  for(int k=0;k<7;k++)pos[k]-=neutral[k];
  worstFoot=std::max(std::abs(pos[6]),worstFoot);
  double z=a.pose[AngleZ];
  if(z<minZ){minZ=z;right=pos;}
  if(z>maxZ){maxZ=z;left=pos;}
  if(std::abs(z)>.05){
   assessed++;for(int k=0;k<6;k++)if(z*pos[k]>0)opposite[k]++;
   if((pos[3]-pos[5])*z>0)badLean++;
  }
 }
 auto print=[](Track p){for(double v:p)std::cout<<std::fixed<<std::setprecision(2)<<v<<" ";std::cout<<"\n";};
 std::cout<<"screen x in portrait pixels: hat eyes collar shoulders chest waist feet\n";print(left);print(right);
 std::cout<<"Opposite per landmark: ";for(auto count:opposite)std::cout<<count<<" ";
 std::cout<<"\nReversed trunk angle "<<badLean<<" / "<<assessed<<" frames, worst foot drift "<<worstFoot<<std::endl;
 if(argc==1){for(int k=0;k<6;k++)require(opposite[k]==0);require(!badLean&&worstFoot<.02);}
}
