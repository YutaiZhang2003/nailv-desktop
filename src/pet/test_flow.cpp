#include "Actions.hpp"
#include <iomanip>
#include <cassert>
using namespace tea;
// Compare real screen-space landmarks, excluding invisible padding and
// intentional eyelid or foreground visibility changes. The hop includes
// the translation applied by the window manager.
struct Path {
 double x=0,y=0,u=0,v=0,top=0,peak=0,sum=0;
 int count=0,at=0;
 void add(int f,const Vertex& w,double off){
   const double a=w.x*1540,b=w.y*1540-off,dx=a-x,dy=b-y;
   if(f)top=std::max(top,std::hypot(dx,dy));
   if(f>1){
    double change=std::hypot(dx-u,dy-v);
    sum+=change*change;count++;
    if(change>peak)peak=change,at=f;
   }
   u=dx;v=dy;x=a;y=b;
 }
};
int main(){
 Rig rig("Nailv/Nailv.moc3");
 assert(rig.shapes.size()==58);
 const int probes[][2]={{5,2*29+14},{22,3*21+10},{37,126},{38,126},{56,17},{57,17},{2,22*23+11},{8,12},{0,62}};
 std::cout<<std::fixed<<std::setprecision(2);
 vector<int> winding(rig.shapes.size());
 for(int i=0;i<8;i++){
   std::array<Path,9> tracks{};
   const int n=i<7?clips[i].intervals:int(hopTime*60+.5);
   for(int f=0;f<=n;f++){
     const Pose p=i<7?clips[i].samples[f]:littleHop[f];
     rig.evaluate(p,true);
     for(int q=0;q<9;q++){
       auto [j,k]=probes[q];auto &s=rig.shapes[j];assert(k<s.n);
       tracks[q].add(f,rig.stream[s.firstVertex+k],1540*.122*p[Lift]);
     }
   }
   // Inspect in-between frames of the live renderer as well as the
   // standard Cubism interpolation tested by test_hands.mjs.
   for(int f=0;f<=2*n;f++){
      const Pose p=i<7?ActionPlayer::sample(clips[i],f/120.):HopPlayer::sample(f/120.);
      rig.evaluate(p,true);
      for(unsigned j=0;j<rig.stream.size();j++){
         auto& v=rig.stream[j];
         assert(std::isfinite(v.x+v.y+v.alpha)&&v.alpha>=-.0001&&v.alpha<1.0001);
      }
      size_t m=0;
      for(size_t k=0;k<rig.triangles.size();k+=3){
         auto a=rig.triangles[k],b=rig.triangles[k+1],c=rig.triangles[k+2];
         auto &v=rig.stream[a],&w=rig.stream[b],&u=rig.stream[c];
         while(m+1<rig.shapes.size()&&int(a)>=rig.shapes[m+1].firstVertex)m++;
         if((m<37&&m!=3&&m!=4)||v.alpha<.001)continue;
         float det=(w.x-v.x)*(u.y-v.y)-(w.y-v.y)*(u.x-v.x);
         if(!winding[m])winding[m]=det>0?1:-1;
         if(!(det*winding[m]>1.e-10)){std::cerr<<i<<" "<<f<<" "<<a<<" "<<det<<"\n";std::abort();}
      }
   }
   if(i==1)assert(tracks[0].peak<1);
   if(i==5)assert(tracks[4].peak<.5);
   if(i==7)assert(tracks[0].peak<9&&tracks[8].peak<10);
   for(int j:{4,5})assert(tracks[j].peak<(i==7?11:3.6));
   std::cout<<i;
   const char* parts[]={"hat","eyes","elbowR","elbowL","wristR","wristL","body","pearl","boot"};
   for(size_t j=0;j<tracks.size();j++){
     auto &v=tracks[j];assert(v.count>0&&std::isfinite(v.sum));
     if(v.top<.01)continue;
     std::cout<<" "<<parts[j]<<" "<<std::sqrt(v.sum/v.count)<<"/"<<v.peak<<"@"<<v.at;
   }
   std::cout<<"\n";
 }
}
