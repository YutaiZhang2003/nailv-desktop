#include "Shoulder.hpp"
#include <cassert>
using namespace tea;

// Exercise the last deformation applied by Renderer, after all prop and hand constraints.
static double area(const Vertex& a,const Vertex& b,const Vertex& c){
 return (b.x-a.x)*double(c.y-a.y)-(c.x-a.x)*double(b.y-a.y);
}
int main(){
 Rig rig("Nailv/Nailv.moc3");
 shoulder::bind(rig);
 Stage stage;
 Pose idle{};
 idle[Breath]=.5; idle[RightOpen]=idle[LeftOpen]=1;
 int frames=0;
 double step=0,limit=0,ratio=1;
 for(int hz:{30,60,120}){
   const double dt=1./hz;
   // Seven keyed clips, the full set of vignettes, then the two short chat cues.
   constexpr int end=int(Scene::None);
   for(int i=0;i<ActionPlayer::count+end+2;i++)for(double cut:{.65,1.82,100.}){
     const int scene=i-ActionPlayer::count;
     Pt prev[2]{};
     double lift[2]{},inward[2]{},peak[2]{},speed=0;
     auto check=[&](const Pose& p,const SceneFrame& s){
       rig.evaluate(p,true);
       if(s.visible())stage.prepare(rig,s,p);
       auto original=rig.stream;
       shoulder::pose(rig,s);
       ++frames;
       for(int j=0;j<int(rig.shapes.size());j++){
         const auto& m=rig.shapes[j];
         // Non-garment vertices, including both hands and the cup, must not move.
         if(j!=2&&j!=3&&j!=4&&j!=37&&j!=38){
           assert(!memcmp(&original[m.firstVertex],&rig.stream[m.firstVertex],sizeof(Vertex)*m.n));
           continue;
         }
         for(int k=0;k<m.n;k++){
           const auto& v=rig.stream[m.firstVertex+k];
           assert(std::isfinite(v.x)&&std::isfinite(v.y)&&v.alpha>=0&&v.alpha<=1.00001);
         }
         const int n=j==2?23:11;
         for(int row=0;row+1<m.n/n;row++)for(int col=0;col<n-1;col++)for(int z:{0,1}){
           const int a=m.firstVertex+row*n+col;
           auto tri=[&](const vector<Vertex>& v){return area(v[a+z],v[a+(z?n+1:1)],v[a+n]);};
           double before=tri(original),after=tri(rig.stream);
           assert(before*after>=0);
           if(before!=0)ratio=std::min(ratio,after/before);
         }
       }
       for(int side:{0,1}){
         // Track the two collarbone tips independently in unscaled art pixels.
         const int k=rig.shapes[2].firstVertex+5*23+(side?16:6);
         auto d=(screen(rig.stream[k])-screen(original[k]))*(1./s.zoom);
         const auto stepDelta=d-prev[side];
         speed=std::max(speed,std::hypot(stepDelta.x,stepDelta.y)*hz/60.);
         peak[side]=std::max(peak[side],std::hypot(d.x,d.y));
         lift[side]=std::max(lift[side],-d.y);
         inward[side]=std::max(inward[side],d.x*(side?-1:1));
         prev[side]=d;
       }
     };
     check(idle,{});
     for(int side:{0,1})assert(peak[side]<.01);
     if(scene<0){
       ActionPlayer a; a.play(Action(i));
       while(a.active()){
         auto p=a.tick(dt,idle);
         check(p,{});
         if(a.t>=cut){
           GestureHandoff h;h.begin(p,idle,&a);
           while(h.remaining()>0)check(h.tick(dt,idle),{});
           break;
         }
       }
     }else{
       ScenePlayer a;
       if(scene<end)a.begin(Scene(scene));
       else a.deskCue(scene==end?Scene::Book:Scene::Reply);
       while(a.active()){
         if(a.frame.t>=cut&&!a.closing())a.cancel();
         auto p=a.tick(dt,idle);
         check(p,a.frame);
       }
     }
     check(idle,{});
     if(cut>90){
       if(i==int(Action::Wave))assert(lift[1]>12&&peak[0]<2);
       if(i==int(Action::AdjustGlasses))assert(lift[0]>12&&peak[1]<2);
       if(i==int(Action::MilkTea))for(int side:{0,1})assert(lift[side]>6&&inward[side]>4);
       if(scene==int(Scene::Rain))assert(lift[0]>6&&peak[1]<2);
       if(scene==int(Scene::Game))assert(inward[0]>3&&inward[1]>3&&lift[0]<1&&lift[1]<1);
       if(scene>=int(Scene::Hair)&&scene<end)assert(peak[0]==0&&peak[1]==0); // Already posed in Stage.
     }
     step=std::max(speed,step);limit=std::max({limit,peak[0],peak[1]});
   }
 }
 // Even a fast cancellation must not snap the shoulder or flatten a garment triangle.
 assert(step<3.5&&limit<27&&ratio>.10);
 std::cout<<"PASS "<<frames<<" shoulder poses at 30/60/120 Hz, unchanged hand and prop vertices, "
          <<"no new folds, max step at 60 Hz equivalent "<<step<<" px\n";
}
