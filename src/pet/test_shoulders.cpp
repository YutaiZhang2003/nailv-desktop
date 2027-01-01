#include "Drape.hpp"
#include <cassert>
using namespace tea;

// Exercise the last deformation applied by Renderer, after all prop and hand constraints.
static double area(const Vertex& a,const Vertex& b,const Vertex& c){
 return (b.x-a.x)*double(c.y-a.y)-(c.x-a.x)*double(b.y-a.y);
}
// Sample the triangle containing the painted index tip (77,-58) as
// the oblique grip turns out from behind the narrow side profile.
static Pt checkGripTurn(const Rig& rig,int side,double reach,bool book){
 const int grip=48+side,edge=53+2*side;
 auto mesh=[&](int id){return rig.stream.data()+rig.shapes[id].firstVertex;};
 const auto* profile=mesh(edge);
 const auto* hand=mesh(grip);
 const int corner=3*11+9;
 const Pt tip=screen(hand[corner]);
 const Pt index=tip+(screen(hand[corner-1])-tip)*(9.-103.*10./117.)
                   +(screen(hand[corner-11])-tip)*(3.-22.*13./101.);
 const Pt narrow=lerp(screen(profile[14]),screen(profile[23]),17./23.);
 if(profile[14].alpha>0&&hand[0].alpha>0)
   assert(Drape::norm(index-narrow)<1.5);
 if(book){
   // Keep one solid fingertip through the handoff, in both directions.
   assert(hand[0].alpha==1.f||profile[14].alpha==1.f);
   if(reach>=.13){
     assert(hand[0].alpha==1.f);
     const int rest=52+2*side;
     for(int k=0;k<rig.shapes[rest].n;k++)assert(!mesh(rest)[k].alpha);
   }
   if(reach>=.17)assert(mesh(41+side)[0].alpha==1.f);
 }
 if(reach>=(book?.158:.17)){
   assert(hand[0].alpha==1.);
   for(int k=0;k<rig.shapes[edge].n;k++)assert(!profile[k].alpha);
 }
 for(int id:{41+side,grip,edge}){
   const auto* v=mesh(id);
   const int cols=id==edge?9:11;
   const double sign=side?-1.:1.;
   // The keyed side view sums several single-precision rig weights.
   const float opaque=id==edge&&reach<=.095?1.000001f:1.f;
   for(int k=0;k<rig.shapes[id].n;k++){
     assert(v[k].alpha>=0.&&v[k].alpha<=opaque);
     if(k%cols==cols-1||k+cols>=rig.shapes[id].n||(!v[k].alpha&&(!book||id==edge)))continue;
     assert(sign*area(v[k],v[k+1],v[k+cols])>0);
     assert(sign*area(v[k+1],v[k+cols+1],v[k+cols])>0);
   }
 }
 if(!book){
   const double length=Drape::norm(index-Stage::anchor(rig,56+side,17));
   if(reach>.27&&reach<.32)assert(length>54.&&length<72.);
   if(reach>.53)assert(length>96.);
 }
 return hand[0].alpha==1.?index:narrow;
}
// The folded side view must not be visible under a second set of
// knuckles. Include the short desk variants and interrupted releases.
static void checkHandTurn(const Rig& rig,const Stage& stage,const SceneFrame& s,const Pose& p){
 for(int side:{0,1}){
   const double q=rig.fold[side];
   if(s.id==Scene::Book){
     if(q>=.101)checkGripTurn(rig,side,q,true);
     continue;
   }
   if(q<.13)continue;
   if(s.id==Scene::Polish||(!side&&!s.visible()&&p[Adjust]>0)){
     auto at=[&](int id,int k){return Stage::anchor(rig,id,k);};
     const Pt wrist=at(56+side,17);
     const bool wipe=s.id==Scene::Polish;
     const Pt tip=wipe?at(48+side,42):at(46,17);
     // Reaching the glasses must not lengthen either the forearm
     // or the fingers. Check both directions and cancelled gestures.
     assert(Drape::norm(wrist-at(37+side,126))<=Stage::forearmLength+.1);
     assert(Drape::norm(tip-wrist)<96.);
     if(wipe)assert(Drape::norm(at(48+side,62)-wrist)<72.);
   }
   auto mesh=[&](int i){return rig.stream.data()+rig.shapes[i].firstVertex;};
   for(int id:{52+2*side,53+2*side})
     for(int k=0;k<rig.shapes[id].n;k++)assert(mesh(id)[k].alpha==0.f);
   const bool loaded=s.id==Scene::Game||s.id==Scene::Polish||s.id==Scene::Garden||p[Adjust]>0;
   if(q>=.415&&!loaded)continue;
   // A painted grip in the prop atlas replaces the entire keyed palm.
   const bool clasp=s.id==Scene::Ring,phone=s.id==Scene::Reply||s.id==Scene::Scroll;
   const bool rain=s.id==Scene::Rain,wish=s.id==Scene::Fireworks&&s.t>=show::launch;
   const bool lighting=!side&&s.id==Scene::Fireworks&&!wish;
   if(clasp||phone||rain||wish||lighting){
     const int hand=(rain||lighting)?50:48+side;
     for(int id:{hand,hand-7})assert(mesh(id)[0].alpha==0.f);
     const auto tile=clasp?Tile::Clasp:phone?Tile::PhoneHold:rain?Tile::RainGrip:
                     lighting?Tile::SparkPalm:side?Tile::Wish1:Tile::Wish0;
     const auto& c=cuts[int(tile)];
     int count=0;
     for(const auto& v:stage.fx[Stage::Held]){
       if(v.u<c.u-1.e-6||v.u>c.u+c.du+1.e-6||v.v<c.v-1.e-6||v.v>c.v+c.dv+1.e-6)continue;
       assert(v.alpha==1.f&&std::isfinite(v.edge));
       ++count;
     }
     assert(count>0);
     if(lighting){
       const auto& triangles=stage.fx[Stage::Held];
       for(size_t j=0;j<triangles.size();j+=3)
         assert(area(triangles[j],triangles[j+1],triangles[j+2])>0.);
     }
     continue;
   }
   if(s.id==Scene::Football||s.id==Scene::Echo||s.id==Scene::Hair||
      s.id==Scene::Rest)continue;
   const int hand=side?(p[Wave]?51:49):p[Flower]?50:p[Adjust]?46:p[Think]?47:48;
   assert(mesh(hand)[0].alpha==1.f);
   if(hand==51)continue; // The wave has its own 16-column winding check.
   const double sign=side?-1.:1.;
   auto checkGrid=[&](int id){
     const auto* v=mesh(id);
     for(int k=0;k+11<rig.shapes[id].n;k++)if(k%11!=10){
       assert(sign*area(v[k],v[k+1],v[k+11])>0);
       assert(sign*area(v[k+1],v[k+12],v[k+11])>0);
     }
   };
   checkGrid(hand);
 }
}
// Compare the final cuff rows to the arm and palm on both sides of
// the book. A short projected forearm used to reverse on a page turn,
// taking the cuff across the palm even with the fingers on the cover.
static void checkBookWrists(const Rig& rig,const SceneFrame& s){
 if(s.contact<.23)return;
 auto alignment=[](Pt a,Pt b){
   return (a.x*b.x+a.y*b.y)/(Drape::norm(a)*Drape::norm(b));
 };
 for(int side:{0,1}){
   const Pt wrist=Stage::anchor(rig,56+side,17);
   const Pt forearm=wrist-Stage::anchor(rig,37+side,126);
   const Pt cuff=wrist-Stage::anchor(rig,56+side,24);
   const Pt palm=Stage::anchor(rig,48+side,62)-wrist;
   assert(Drape::norm(forearm)>23.*s.zoom);
   if(s.contact>.99){
     // On both covers the projected arm stays longer than the grip.
     // Reconstruct the fixed bone length independently of the zoom.
     const Pt elbow=wrist-forearm;
     const auto depth=Stage::propDepth(s,wrist,elbow);
     const Pt bone=forearm*(1./s.zoom)+HandView::eyeRay(wrist,s.zoom)*depth.wrist;
     assert(std::abs(std::hypot(Drape::norm(bone),depth.forearm)-Stage::forearmLength)<.01);
     assert(Drape::norm(forearm)>85.*s.zoom&&Drape::norm(forearm)>Drape::norm(palm));
     assert(depth.wrist>=0.&&depth.wrist<110.);
   }
   assert(alignment(cuff,forearm)>.88&&alignment(cuff,palm)>.55);
   if(s.contact>.83){
     assert(forearm.y<-18.*s.zoom);
     assert((side?-1.:1.)*palm.x>14.*s.zoom);
     assert(alignment(forearm,palm)>.80&&alignment(cuff,palm)>.94);
   }
 }
}
// During a hop the hands fan out without closing. The white sleeves
// must still be connected to the elbow and the cuff on both sides.
static void checkHopArms(Rig& rig,Stage& stage,Drape& drape,const Pose& idle,int hz){
 const double dt=1./hz;
 HopPlayer hop;hop.start(0,180,392);
 Pt last[2]{};
 int checked[2]={};
 for(int f=0;f<hz*1.4;f++){
   const Pose p=hop.tick(dt,idle);
   rig.evaluate(p,true);
   stage.prepare(rig,{},p);
   shoulder::pose(rig,{});
   drape.pose(rig,{},dt);
   for(int i:{0,1}){
     auto check=[&](int start,int cols,int rows,int sign){
       const auto* v=rig.stream.data()+start;
       for(int k=0;k+cols<cols*rows;k++)if(k%cols!=cols-1){
         const double a=sign*area(v[k],v[k+1],v[k+cols]);
         const double b=sign*area(v[k+1],v[k+cols+1],v[k+cols]);
         assert(a>0.&&b>0.);
       }
     };
     const auto& sleeve=rig.shapes[3+i];
     check(sleeve.firstVertex,11,14,i?-1:1);
     check(drape.overhand[i],Drape::acrossFold,Drape::downFold,1);
     check(drape.underside[i],Drape::acrossFold,Drape::backRows,1);
     const Pt wrist=Stage::anchor(rig,56+i,17),elbow=Stage::anchor(rig,37+i,126);
     const Pt corner=drape.foldPoint(rig,i,i?784.:242.,881.);
     if(last[i].x)assert(Drape::norm(corner-last[i])*hz/60.<30.);
     last[i]=corner;
     if(p[Lift]>.92f){
       assert(!rig.fold[i]);
       auto knit=[&](int row){return Stage::anchor(rig,3+i,row*11+5);};
       assert(Drape::norm(knit(0)-elbow)<.05&&Drape::norm(knit(13)-wrist)<.05);
       const Pt support=lerp(wrist,elbow,.34);
       const Pt d=corner-support;
       assert(Drape::norm(d)<55&&d.y<-8.);
       checked[i]++;
     }
   }
 }
 assert(checked[0]&&checked[1]);
}
int main(){
 Rig rig("Nailv/Nailv.moc3");
 shoulder::bind(rig);
 Drape drape;
 drape.bind(rig);
 // The idle render omits the moving grids. No original draw may
 // reference them, and no cell within the detached shoulder may
 // still draw the fixed arm on the torso.
 const auto& panel=drape.left;
 for(int k=0;k<int(rig.triangles.size());k++)
   assert((rig.triangles[k]>=panel.lining)==(k>=panel.firstIndex));
 assert(drape.shortIndex==panel.firstIndex+LeftSleeve::indices);
 assert(drape.shortIndex+Drape::shortIndices==int(rig.triangles.size()));
 for(int k=0;k<int(rig.triangles.size());k++)
   assert((rig.triangles[k]>=drape.shortPlain)==(k>=drape.shortIndex));
 for(int y=LeftSleeve::y0;y<LeftSleeve::y1;y++)
   for(int x=LeftSleeve::x0;x<LeftSleeve::x1;x++)
     for(int k=0;k<6;k++){
       const int offset=rig.triangles[panel.blouseIndex+6*(22*y+x)+k]-panel.source;
       assert(offset>=0&&offset<LeftSleeve::original);
     }
 double teaPeak[2]{},fastestHem=0.;
 double restingEdge=0;
 for(int k=1;k<9;k++)restingEdge+=drape.rest[0].length[k];
 Stage stage;
 Pose idle{};
 idle[Breath]=.5; idle[RightOpen]=idle[LeftOpen]=1;
 rig.evaluate(idle,true);
 const double standingArm=Drape::norm(Stage::anchor(rig,38,126)-shoulder::onCape(rig,622.,590.));
 int frames=0;
 double step=0,limit=0,ratio=1,brushLift=0,foldStep=0,outerLift=0,innerLift=0,rimStep=0;
 for(int hz:{30,60,120}){
   const double dt=1./hz;
   checkHopArms(rig,stage,drape,idle,hz);
   // Seven keyed clips, the full set of vignettes, then the two short chat cues.
   constexpr int end=int(Scene::None);
   for(int i=0;i<ActionPlayer::count+end+2;i++)for(double cut:{.34,.65,1.18,1.82,2.21,3.32,3.94,6.21,100.}){
     const int scene=i-ActionPlayer::count;
     const bool cup=i==int(Action::MilkTea);
     const bool cleaning=scene==int(Scene::Polish);
     if((cut==3.32||cut==3.94)&&!cleaning)continue;
     if(cut==2.21&&!cleaning&&scene!=int(Scene::Book)&&scene!=end)continue;
     if(cut==6.21&&scene!=int(Scene::Book))continue;
     if(cut==.34&&!cup)continue;
     if(cut==1.18&&scene!=int(Scene::Hair)&&scene!=int(Scene::Rest))continue;
     Pt previousIndex[2]{};
     Pt lastElbow{},nearArm{},farArm{};
     Pt standingHem{},lastHem{},nearHem{},farHem{};
     bool sampledHem=false;
     double minLift=1e9,maxLift=0.,trailing=0.;
     double outer=0.,inner=1e9;
     Pt prev[2]{},previousRoll[2]{},previousSeat{},previousWrist{};
     bool foldedUp=false,foldedDown=false;
     bool turnedUp=false,turnedDown=false;
     double lastFace=1.;
     bool carriedLeft=false,seatedLeft=false;
     bool tightFold=false,looseFold=false;
     Pt lastLeft{},lastLip{};
     Pt lastEdge[LeftSleeve::rows+1]{};
     double minTurn=1e9,maxTurn=-1e9,lowElbow=1e9,highElbow=-1e9;
     double lastSlide=0,drop=0,waveTime=0;
     double priorHeight[2]{},peakHem[2]{},outward[2]{},inwardSwing[2]{};
     Pt above{},previousRim{};
     double lift[2]{},inward[2]{},peak[2]{},speed=0;
     auto check=[&](const Pose& p,const SceneFrame& s){
       rig.evaluate(p,true);
       // Measure the pre-solved gestures from the moving torso, before
       // Stage changes the blouse. Exclude magnification and framing.
       auto tip=[&](int side){
         return side?shoulder::onCape(rig,663,625):shoulder::onCape(rig,357,644);
       };
       const Pt start[]={tip(0),tip(1)};
       const bool wave=i==int(Action::Wave)&&!s.visible();
       // Compare with this frame's own torso, including its sway.
       auto collar=[&]{return shoulder::onCape(rig,548.,574.);};
       auto strap=[&]{return shoulder::onCape(rig,600.,584.);};
       auto cap=[&]{return shoulder::onCape(rig,622.,590.);};
       auto outside=[&]{return shoulder::onCape(rig,642.,608.);};
       const Pt neck=collar(),seam=strap(),head=cap(),edge=outside();
       // The bare shoulder and ribbed top are both painted on the
       // bodice. Measure their relative turn before solving the wrist.
       auto upper=[](const Rig& r){return shoulder::onCape(r,650,662)-shoulder::onCape(r,631,581);};
       const Pt relaxedArm=upper(rig);
       const int first=rig.shapes[41].firstVertex;
       vector<Vertex> keyed;
       if(cup)keyed.assign(rig.stream.begin()+first,rig.stream.begin()+rig.shapes[56].firstVertex);
       const bool pushing=!s.visible()&&p[Adjust]>80;
       const Pt index=pushing?Stage::anchor(rig,46,17):Pt{};
       stage.prepare(rig,s,p);
       if(pushing)assert(Drape::norm(Stage::anchor(rig,46,17)-index)<.01);
       if(!cup)checkHandTurn(rig,stage,s,p);
       if(cup){
         // The prop trajectory, resting hand and planted grip are authored.
         const auto& prop=rig.shapes[44];
         assert(!memcmp(keyed.data()+(prop.firstVertex-first),&rig.stream[prop.firstVertex],prop.n*sizeof(Vertex)));
         if(p[Tea]==0)
           assert(!memcmp(keyed.data(),&rig.stream[first],keyed.size()*sizeof(Vertex)));
         for(int side:{0,1}){
           if(p[Tea]>=53){
             // The planted hand grows around the original cup contact.
             // Verify both sides of the cup against the unmodified rig.
             auto original=[&](int id,int k){return screen(keyed[rig.shapes[id].firstVertex+k-first]);};
             const Pt pin=original(48+side,62);
             for(int id:{41+side,48+side})for(int k=0;k<rig.shapes[id].n;k++){
               const Pt offset=original(id,k)-pin;
               assert(Drape::norm(Stage::anchor(rig,id,k)-pin-offset*(1.16/1.065))<.002);
             }
           }
           const Pt point=checkGripTurn(rig,side,p[Tea]*.01,false);
           if(previousIndex[side].y&&cut>90.)
             assert(Drape::norm(point-previousIndex[side])*hz/60.<16.);
           previousIndex[side]=point;
         }
       }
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
           // Stage may already have reshaped these panels before the
           // last attachment pass. Check their actual winding as well.
           if(Clavicle::beforeHands(s.id))assert((j==4||j==38)?after<0:after>0);
           if(before!=0)ratio=std::min(ratio,after/before);
         }
       }
       for(int side:{0,1}){
         if(scene>=int(Scene::Echo)&&scene<end){
           const Pt framed=Pt{440+s.dx,1495+s.dy}+(start[side]-Pt{440,1495})*s.zoom;
           const Pt roll=s.visible()?(tip(side)-framed)*(1./s.zoom):Pt{};
           const Pt delta=roll-previousRoll[side];
           assert(std::hypot(delta.x,delta.y)*hz/60.<2.5);
           previousRoll[side]=roll;
           if(scene==int(Scene::Hair)&&s.visible()){
             if(side)assert(std::hypot(roll.x,roll.y)<6);
             else{
               brushLift=std::max(brushLift,-roll.y);
               const Pt arm=Stage::anchor(rig,37,126)-Stage::socket(rig,0);
               assert(std::hypot(arm.x,arm.y)<160);
               assert(-roll.y<32&&std::abs(roll.x)<10);
               if(cut>90){
                 if(s.t>1.6&&s.t<1.85)assert(-roll.y>24);
                 if(s.t>2.85&&s.t<3.1)assert(-roll.y<16);
               }
             }
           }
         }
         // Track the two collarbone tips independently in unscaled art pixels.
         const int k=rig.shapes[2].firstVertex+5*23+(side?16:6);
         auto d=(screen(rig.stream[k])-screen(original[k]))*(1./s.zoom);
         if(wave)d=tip(side)-start[side];
         const auto stepDelta=d-prev[side];
         speed=std::max(speed,std::hypot(stepDelta.x,stepDelta.y)*hz/60.);
         peak[side]=std::max(peak[side],std::hypot(d.x,d.y));
         lift[side]=std::max(lift[side],-d.y);
         inward[side]=std::max(inward[side],d.x*(side?-1:1));
         prev[side]=d;
       }
       // Check the actual draw geometry as well as the input arm guides.
       const Pt wrist[]={Stage::anchor(rig,56,17),Stage::anchor(rig,57,17)};
       if(cleaning&&s.visible()){
         // Measure in the moving chest frame, before the shawl reuses
         // the elbow guide. The contact patch must not pull the arm long.
         const Pt pivot=shoulder::leftJoint(rig),elbow=Stage::anchor(rig,38,126);
         const Pt arm=(elbow-pivot)*(1./s.zoom);
         const Pt chest=shoulder::onCape(rig,526.,590.);
         const Pt relative=(elbow-chest)*(1./s.zoom);
         assert(Drape::norm(arm)<standingArm+5.);
         if(lastElbow.y)assert(Drape::norm(relative-lastElbow)*hz/60.<9.);
         lastElbow=relative;
         if(cut>90&&s.t>2.30&&s.t<4.10){
           assert(Drape::norm(arm)>standingArm-14.);
           assert(Drape::norm(elbow-wrist[1])>88.*s.zoom);
           const Pt reach{(pivot.x-chest.x)/s.zoom,arm.x};
           if(s.t<2.90){
             nearArm=reach;
             outer=std::max(outer,arm.x);
             inner=std::min(inner,arm.x);
           }else if(s.t>3.75)farArm=reach;
         }
       }
       if(p[Wave]>0&&!s.visible()){
         // Measure before Drape reuses the elbow guide for the cotton.
         // The joint is the painted shoulder centre, not the lower plaid seam.
         const Pt humerus=Stage::anchor(rig,38,126)-shoulder::onCape(rig,622.,590.);
         assert(std::abs(Drape::norm(humerus)-standingArm)<2.);
         // The arm is carried from the neck. The entire cap moves
         // before the hand opens, without stretching its outline.
         assert(Drape::norm(collar()-neck)<.1);
         assert(std::abs(Drape::norm(outside()-cap())-Drape::norm(edge-head))<.5);
         const Pt shift=cap()-head;
         if(p[Wave]>25.&&p[Wave]<40.)assert(shift.x>2.&&shift.y< -1.);
         if(p[Wave]>98.){
           assert(shift.x>9.&&shift.x<16.&&shift.y< -7.);
           assert((strap()-seam).x>7.&&(strap()-seam).y< -4.);
         }
         const auto z=rig.depth[1];
         const Pt fore=wrist[1]-Stage::anchor(rig,38,126);
         const Pt bone=fore+HandView::eyeRay(wrist[1],1.)*z.wrist;
         assert(std::abs(std::hypot(Drape::norm(bone),z.forearm)-Stage::forearmLength)<.01);
         if(std::abs(fore.y)<13.){
           assert(z.wrist>74.&&Drape::norm(fore)<72.);
           if(cut>90)(waveTime<1.?foldedUp:foldedDown)=true;
         }
         const auto* palm=rig.stream.data()+rig.shapes[51].firstVertex;
         if(palm[0].alpha){
           for(int id:{54,55})assert(!rig.stream[rig.shapes[id].firstVertex].alpha);
           for(int k=0;k<19*16;k++)if(k%16!=15){
             assert(area(palm[k],palm[k+1],palm[k+16])>0);
             assert(area(palm[k+1],palm[k+17],palm[k+16])>0);
           }
           if(p[Wave]>98){
             const double finger=Drape::norm(screen(palm[24])-wrist[1]);
             assert(finger>100&&finger<117);
           }
         }
       }
       const Pt leftJoint=Stage::anchor(rig,38,126);
       const double turn=(upper(rig).x-relaxedArm.x)/s.zoom;
       if(wave&&p[Wave]>98.){
         assert(turn>7.);
         minTurn=std::min(minTurn,turn);maxTurn=std::max(maxTurn,turn);
         lowElbow=std::min(lowElbow,leftJoint.x);highElbow=std::max(highElbow,leftJoint.x);
       }
       if(s.id==Scene::Echo&&s.contact>.99&&act::poke(s.t,1)>.96)assert(turn>9.);

       const Pt joint=Stage::anchor(rig,37,126);
       const Pt shoulderAt=Stage::socket(rig,0);
       const Pt relaxed=Drape::body(rig,drape.rest[0].wrist);
       const Pt sideHem=shoulder::onCape(rig,290,1110);
       const Pt sideReturn=shoulder::onCape(rig,370,1080);
       const Pt adjacent=shoulder::onCape(rig,410,1100);
       const Pt lapel=Stage::anchor(rig,2,20*23+10);
       auto art=[&](double x,double y){return shoulder::onCape(rig,x,y);};
       const Pt restHem[]={art(300,1104),art(735,1068)},front=art(628,1131);
       drape.pose(rig,s,dt);
       if(s.id==Scene::Book)checkBookWrists(rig,s);
       const bool both=s.id==Scene::Scroll||s.id==Scene::Reply||s.id==Scene::Ring||
                       s.id==Scene::Game||s.id==Scene::Garden||s.id==Scene::Football||
                       s.id==Scene::Book||s.id==Scene::Polish||s.id==Scene::Echo;
       if(both&&s.contact>.999){
         // Check the final knit and cotton after the projecting arm
         // has been fitted to the shawl, at each scene's own zoom.
         for(int side:{0,1}){
           auto spanWidth=[&](int id,int a,int b){
             return Drape::norm(Stage::anchor(rig,id+side,b)-Stage::anchor(rig,id+side,a))/s.zoom;
           };
           const double cuff=spanWidth(56,14,20);
           const double sleeve=spanWidth(39,4*11+3,4*11+7);
           // The pointing hand uses the narrower raised cuff.
           const double expected=(s.id==Scene::Echo?44.:48.)*1.075;
           assert(std::abs(cuff-expected)<.01&&sleeve>54.&&sleeve<56.);
           if(s.id==Scene::Book){
             // The cuff curves in front of the wrist. The far end of
             // the sleeve narrows and darkens towards the bent elbow.
             auto at=[&](int k){return Stage::anchor(rig,56+side,k);};
             const Pt rim=lerp(at(14),at(20),.5)-at(17);
             assert(Drape::norm(rim)>1.*s.zoom&&Drape::norm(rim)<6.1*s.zoom);
             const auto* cotton=rig.stream.data()+rig.shapes[39+side].firstVertex;
             assert(spanWidth(39,8*11+3,8*11+7)<63.);
             assert(cotton[8*11+5].shade>cotton[4*11+5].shade+.06);
           }
         }
       }
       // Follow the checks in material space. Sliding a mask across
       // two coincident surfaces used to erase the pattern in place.
       constexpr int w=Drape::pleatCols,h=Drape::pleatRows;
       constexpr int b=Drape::rimCols,m=Drape::rimRows;
       constexpr int n=Drape::tuftCols,q=Drape::tuftRows;
       const Vertex* cloth=rig.stream.data()+drape.plaidStart;
       const Vertex* inner=rig.stream.data()+drape.plainStart;
       const Vertex* rim=rig.stream.data()+drape.rimStart;
       const Vertex* tufts=rig.stream.data()+drape.tuftStart;
       auto border=[&](int j){return lerp(screen(rim[j*b+2]),screen(rim[j*b+3]),.5);};
       auto region=[](const Vertex* v,int nx,int ny){
         for(int k=0;k<nx*ny;k++){
           assert(std::isfinite(v[k].x)&&std::isfinite(v[k].y));
           assert(v[k].alpha>=0.&&v[k].alpha<=1.);
           assert(v[k].shade>=0.&&v[k].shade<=1.);
           if(k%nx==nx-1||k+nx>=nx*ny)continue;
           assert(area(v[k],v[k+1],v[k+nx])>0.);
           assert(area(v[k+1],v[k+nx+1],v[k+nx])>0.);
         }
       };
       // Follow the same material points on both the painted and the
       // detached fringe, before and after the wrist returns to rest.
       if(i==int(Action::MilkTea)){
         Pt hem[]={art(300,1104),art(735,1068)},end[]={art(300,1173),art(735,1137)};
         if(tufts[1].alpha){
           hem[0]=lerp(screen(tufts[1]),screen(tufts[n+1]),18./37.);
           end[0]=screen(tufts[5*n+1]);
         }
         const bool drinking=cut>90.&&waveTime>1.45&&waveTime<2.45;
         if(drinking){
           const double near=adjacent.y-art(410,1100).y,shortSide=front.y-art(628,1131).y;
           assert(near>9.&&near<22.&&shortSide>26.&&shortSide<46.);
           assert(Drape::norm(lapel-Stage::anchor(rig,2,20*23+10))<.001);
         }
         for(int k:{0,1}){
           const double height=restHem[k].y-hem[k].y;
           const Pt drop=end[k]-hem[k];
           const double swing=(k?1.:-1.)*drop.x;
           fastestHem=std::max(fastestHem,std::abs(height-priorHeight[k])*hz/60.);
           priorHeight[k]=height;
           peakHem[k]=std::max(peakHem[k],height);
           if(height>50.){
             outward[k]=std::max(outward[k],swing);
             inwardSwing[k]=std::max(inwardSwing[k],-swing);
           }
           if(p==idle)assert(std::abs(height)<.01);
           assert(drop.y>63.&&drop.y<74.);
           if(drinking){
             assert(height>68.&&height<94.);
             assert(std::abs(swing)<3.);
           }
         }
       }
       // The sit and forward lean compress the skirt but not the free
       // yarn. Include the middle fringe that stays on the body.
       if(s.id==Scene::Ring||s.id==Scene::Fireworks){
         for(Pt at:{Pt{490.,1033.},Pt{628.,1131.},Pt{735.,1068.}}){
           const Pt drop=(art(at.x,at.y+69.)-art(at.x,at.y))*(1./s.zoom);
           assert(drop.y>61.&&drop.y<74.&&std::abs(drop.x)<14.);
         }
       }
       // The short return overlays the body and stays behind the
       // carried plaid and sleeve. Both faces use one material seam.
       constexpr int sw=Drape::shortCols,sh=Drape::shortRows,tw=Drape::trimCols;
       const Vertex* reverse=rig.stream.data()+drape.shortPlain;
       const Vertex* checks=rig.stream.data()+drape.shortPlaid;
       const Vertex* trim=rig.stream.data()+drape.shortTrim;
       const int band=(sh*2/3)*sw;
       if(drape.turning&&s.id==Scene::Polish){
         region(trim,tw,sh);
         // During turnover the trim must follow the edge between the
         // two faces. Neither pulling the arm back nor cancelling a
         // wipe may leave a second line on the underlying checks.
         for(int j=0;j<sh;j++){
           const auto* row=trim+j*tw;
           const Pt outer=screen(checks[(j+1)*sw-1]),inner=screen(reverse[j*sw]);
           const Pt join=lerp(screen(row[0]),screen(row[1]),2./3.);
           assert(Drape::norm(join-inner)+Drape::norm(join-outer)<Drape::norm(outer-inner)+.01*s.zoom);
           for(int k=0;k<tw;k++){
             assert(std::abs(row[k].v*shoulder::height-(2700.+24.*k))<.001);
             assert(row[k].alpha==row[0].alpha);
           }
           if(j==0||j==sh-1)assert(!row[0].alpha);
         }
       }else for(int k=0;k<tw*sh;k++)assert(!trim[k].alpha);
       if(drape.turning){
         region(reverse,sw,sh);
         region(checks,sw,sh);
         for(int j=0;j<sh;j++){
           const int base=j*sw;
           assert(Drape::norm(screen(checks[base])-screen(reverse[base]))<.001);
           for(int k=0;k<sw;k++){
             const Pt source=Drape::shortMaterial(k/double(sw-1),j/double(sh-1));
             const auto& face=checks[base+k];
             assert(std::abs(face.u*shoulder::width+186.-source.x)<.001);
             assert(std::abs(face.v*shoulder::height+472.-source.y)<.001);
             assert(std::isfinite(face.edge)&&std::isfinite(reverse[base+k].edge));
             if(j==sh-1)assert(Drape::norm(screen(reverse[base+k])-art(source.x,source.y))<.002);
           }
         }
       }
       if(p==idle&&!s.visible())assert(!drape.turning);
       if(!drape.turning)for(int k=0;k<sw*sh;k++)assert(!reverse[k].alpha&&!checks[k].alpha);
       if(cleaning){
         // Sample the painted binding and the actual free tips. Ignore
         // movement shared with the torso, including interrupted wipes.
         const Pt root=art(735,1068);
         const Pt hem=(root-restHem[1])*(1./s.zoom);
         const Pt strand=(art(735,1137)-root)*(1./s.zoom);
         if(!sampledHem){standingHem=lastHem=hem;sampledHem=true;}
         assert(Drape::norm(hem-lastHem)*hz/60.<10.);
         assert(strand.y>63.&&strand.y<74.&&std::abs(strand.x)<15.);
         lastHem=hem;
         if(!s.visible())assert(Drape::norm(hem-standingHem)<.01);
         if(cut>90.&&s.t>2.27&&s.t<4.14){
           // No second turn of the fabric with each circular stroke.
           assert(drape.turning&&reverse[band+sw/2].alpha==1);
           for(int k=0;k<sw;k++)assert(checks[band+k].edge<0.);
           // Once fully turned the binding extends without a gap
           // from below the elbow to the original fringed band.
           for(int row=8;row<sh-2;row++){
             const auto* border=trim+row*tw;
             const Pt join=lerp(screen(border[0]),screen(border[1]),2./3.);
             assert(border[0].alpha==1.);
             assert(Drape::norm(join-screen(reverse[row*sw]))<.05*s.zoom);
             const double width=Drape::norm(screen(border[2])-screen(border[0]))/s.zoom;
             assert(width>9.&&width<15.);
           }
           // The point of the upper fold meets the inside edge below it.
           const Pt tip=drape.foldPoint(rig,1,678.,996.);
           int j=1;
           while(j<sh-1&&screen(reverse[j*sw]).y<tip.y)++j;
           const Pt a=screen(reverse[(j-1)*sw]),b=screen(reverse[j*sw]);
           assert(a.y<=tip.y&&tip.y<=b.y);
           const double crease=blend(a.x,b.x,(tip.y-a.y)/(b.y-a.y));
           assert(std::abs(tip.x-crease)<1.6*s.zoom);
           if(s.t<2.95){
             nearHem=hem;
             minLift=std::min(minLift,-hem.y);
             maxLift=std::max(maxLift,-hem.y);
           }else if(s.t>3.75)farHem=hem;
           else trailing=std::max(trailing,strand.x);
         }
       }
       if(i==int(Action::MilkTea)&&cut>90.){
         auto width=[&](const Vertex* v){
           return Drape::norm(screen(v[band+sw-1])-screen(v[band]));
         };
         const double visible=reverse[band].alpha?width(checks)/width(reverse):1.;
         if(visible>.24&&visible<.81){
           if(waveTime<1.45&&visible<lastFace)turnedUp=true;
           if(waveTime>2.45&&visible>lastFace)turnedDown=true;
         }
         if(waveTime>1.45&&waveTime<2.45){
           assert(visible<.12&&reverse[band+sw/2].alpha==1&&reverse[band+sw/2].edge>1);
           for(int k=0;k<sw;k++)assert(checks[band+k].edge<-1);
           assert(inner[20*w+6].alpha==1&&cloth[20*w+6].alpha==1);
         }
         assert(std::abs(visible-lastFace)*hz/60.<.25);
         lastFace=visible;
       }
       // The standing portrait and the moving shoulder must never
       // both be visible. Check the actual draw vertices after draping.
       const auto& left=drape.left;
       const auto* painted=rig.stream.data()+left.source;
       const auto* sleeveTop=rig.stream.data()+left.arm;
       const auto& hanging=rig.shapes[4];
       if(cleaning&&s.contact>.5)assert(sleeveTop->alpha);
       if(cleaning&&s.visible()){
         const auto* upper=rig.stream.data()+rig.shapes[38].firstVertex;
         const auto* lower=rig.stream.data()+rig.shapes[40].firstVertex;
         const double height=(leftJoint.y-wrist[1].y)/s.zoom;
         if(cut>90.&&height> -119.&&height< -98.){
           // On both the lift and the return the wrist has cleared
           // the edge but the elbow is still behind the plaid.
           assert(lower[2*11+5].edge>1.&&lower[8*11+5].edge< -1.);
           assert(upper[12*11+5].edge< -1.);
           // The real hem must be carried past the wrist. A second strip
           // drawn across the checks used to give the arm its own slit.
           const Pt corner=drape.foldPoint(rig,1,784.,881.);
           const Pt tip=drape.foldPoint(rig,1,678.,996.);
           assert(tip.x<wrist[1].x-20.*s.zoom&&tip.y<wrist[1].y+30.*s.zoom);
           assert(corner.x>leftJoint.x+20.*s.zoom&&corner.y<tip.y);
           for(int k=0;k<Drape::cols*Drape::rows;k++)assert(!rig.stream[drape.lipStart[1]+k].alpha);
           // Find where the centre of the knit disappears. Compare that
           // point to the illustrated edge sampled independently of the mask.
           int row=2;
           while(row<8&&lower[(row+1)*11+5].edge>0.)++row;
           const auto* v=lower+row*11+5;
           const Pt crossing=lerp(screen(v[0]),screen(v[11]),v[0].edge/(v[0].edge-v[11].edge));
           const Pt hem[]={corner,drape.foldPoint(rig,1,758.,890.),drape.foldPoint(rig,1,734.,916.),
                           drape.foldPoint(rig,1,713.,943.),tip};
           double gap=1e3;
           for(int j=1;j<5;j++){
             const Pt d=hem[j]-hem[j-1],p=crossing-hem[j-1];
             const double u=std::clamp((p.x*d.x+p.y*d.y)/(d.x*d.x+d.y*d.y),0.,1.);
             gap=std::min(gap,Drape::norm(p-d*u));
           }
           assert(gap<9.*s.zoom);
         }
         if(cut>90.&&height> -72.&&height< -57.){
           // On both passes the point must clear the top of the
           // projected sleeve before the hand changes draw depth.
           const Pt tip=drape.foldPoint(rig,1,678.,996.);
           const Pt d=(tip-leftJoint)*(1./s.zoom),axis=leftJoint-wrist[1];
           const double gap=(d.x*axis.y-d.y*axis.x)/Drape::norm(axis);
           assert(gap>29.&&gap<43.);
         }
         if(s.contact>.95&&rig.fold[1]>.75){
           // Once seated, the old diagonal must not clip the wrist as
           // the hand circles the far lens.
           for(int row=0;row<=5;row++)for(int col=3;col<=7;col++)
             assert(lower[row*11+col].edge>=1.);
           // The wrap now covers the biceps. The knit below it
           // still has to follow the shoulder strip down to the elbow.
           assert(upper[4*11+5].edge< -1.);
           for(int row=4;row<=12;row++){
             const auto& v=upper[row*11+5];
             assert(v.alpha==1.&&std::isfinite(v.edge));
             assert(upper[row*11].edge<0.);
             const int q=55+2*(row-12);
             assert(Drape::norm(screen(v)-screen(sleeveTop[q*11+5]))<.01*s.zoom);
           }
           assert(Drape::norm(screen(upper[12*11+5])-screen(lower[8*11+5]))<1.1*s.zoom);
         }
       }
       if(sleeveTop->alpha){
         assert(wave||s.id==Scene::Echo||s.id==Scene::Polish);
         for(int k=0;k<LeftSleeve::original;k++)assert(!painted[k].alpha);
         for(int k=0;k<hanging.n;k++)assert(!rig.stream[hanging.firstVertex+k].alpha);
         region(sleeveTop,LeftSleeve::armCols+1,LeftSleeve::rows+1);
         region(rig.stream.data()+left.wrap,LeftSleeve::wrapCols+1,LeftSleeve::rows+1);
         region(rig.stream.data()+left.chest,LeftSleeve::cols+1,LeftSleeve::rows+1);
         region(rig.stream.data()+left.lining,LeftSleeve::liningCols+1,LeftSleeve::rows+1);
         if(s.id==Scene::Echo||cleaning){
           for(int j=1;j<=LeftSleeve::rows;j++){
             assert(left.outerEdge[j].y>left.outerEdge[j-1].y);
             assert(left.innerEdge[j].y>left.innerEdge[j-1].y);
           }
         }
         if(wave){
           if(p[Wave]>98.){
             // The crease where the bare shoulder meets the blouse
             // rises and opens relative to the moving chest itself.
             const auto& crease=rig.stream[left.chest+17*(LeftSleeve::cols+1)+LeftSleeve::cols];
             const Pt flat=shoulder::onCape(rig,186.+crease.u*shoulder::width,472.+crease.v*shoulder::height);
             const Pt offset=screen(crease)-flat;
             assert(offset.x>7.&&offset.x<12.&&offset.y< -7.&&offset.y> -13.);
           }
           // Walk the posed fabric, not the old torso silhouette. From
           // the top of the cuff to mid-arm there must be no strip of
           // white above the plaid, even on the way down.
           for(int row=20;row<=36;row++){
             const Pt outside=screen(sleeveTop[(row+1)*(LeftSleeve::armCols+1)-1]);
             assert(left.outsideX(outside.y)>outside.x+3.*s.zoom);
           }
           for(int j=1;j<=LeftSleeve::rows;j++){
             const auto edge=left.outerEdge[j];
             assert(edge.y>left.outerEdge[j-1].y);
             assert(left.innerEdge[j].y>left.innerEdge[j-1].y);
             if(lastEdge[j].y&&cut>90)
               assert(Drape::norm(edge-lastEdge[j])<11.*dt*60);
             lastEdge[j]=edge;
           }
         }
       }else{
         const auto* blouse=rig.stream.data()+rig.shapes[2].firstVertex;
         for(int y=LeftSleeve::y0;y<=LeftSleeve::y1;y++)
           for(int x=LeftSleeve::x0;x<=LeftSleeve::x1;x++)
             assert(!memcmp(painted+(y-LeftSleeve::y0)*(LeftSleeve::x1-LeftSleeve::x0+1)+x-LeftSleeve::x0,
                            blouse+y*23+x,sizeof(Vertex)));
         for(int k=LeftSleeve::original;k<LeftSleeve::vertices;k++)
           assert(!rig.stream[left.source+k].alpha);
       }
       const auto& base=rig.stream[rig.shapes[2].firstVertex+21*23+4];
       if(cloth[0].alpha){
         assert(base.edge<0.);
         region(inner,w,h);
         region(cloth,w,h);
         if(rim[b].alpha){
           region(rim,b,m);
           assert(Drape::norm(border(0)-drape.foldPoint(rig,0,242.,881.))<.01);
         }
         for(int k=0;k<w*h;k++){
           assert(cloth[k].alpha==1&&inner[k].alpha==1);
           assert(inner[k].v==cloth[k].v&&inner[k].u<cloth[k].u);
           assert(cloth[k].edge==1&&std::isfinite(inner[k].edge));
           assert(cloth[k].u==float(1200+10*(k%w))/shoulder::width);
         }
         // Resolve the inked binding in the actual deformed grid.
         auto hem=[&](int i){
           const double row=(1103.-.46*(10.*i-30.)-720.)/15.;
           const auto* v=inner+int(row)*w+i;
           return lerp(screen(v[0]),screen(v[w]),row-int(row));
         };
         auto onHem=[&](Pt p){
           int i=1;
           while(i<15&&hem(i).x<p.x)++i;
           const Pt l=hem(i-1),r=hem(i);
           return lerp(l,r,std::clamp((p.x-l.x)/(r.x-l.x),0.,1.));
         };
         assert(Drape::norm(border(m-1)-onHem(border(m-1)))<.02);
         for(int i=0;i<Drape::fringeCount;i++){
           const Vertex* v=tufts+i*q*n;
           region(v,n,q);
           const Pt root=lerp(screen(v[1]),screen(v[n+1]),18./37.);
           assert(v[1].alpha==1&&v[5*n+1].alpha==1);
           assert(std::abs((root.y-onHem(root).y)/s.zoom-6.)<.5);
           const Pt drop=(screen(v[5*n+1])-root)*(1./s.zoom);
           assert(drop.y>60&&drop.y<77&&std::abs(drop.x)<19);
         }
         if(oneHand(s.id)){
           const Pt center=border(m/2);
           if(previousRim.y)rimStep=std::max(rimStep,Drape::norm(center-previousRim)*hz/(60.*s.zoom));
           previousRim=center;
         }
       }else{
         assert(base.edge==1&&!inner[0].alpha&&!rig.stream[drape.skirtStart].alpha);
         assert(!rim[12*b+3].alpha&&!tufts[n].alpha);
         previousRim={};
       }
       if(p==idle&&!s.visible())assert(!cloth[0].alpha);
       if(oneHand(s.id)&&cut>90&&s.t>1.65&&s.t<2.30){
         const Pt outside=screen(inner[26*w+3]),inside=screen(inner[24*w+11]);
         const double outer=(sideHem.y-outside.y)/s.zoom,near=(sideReturn.y-inside.y)/s.zoom;
         // The whole first group lifts. The next fold stays at the waist.
         assert(cloth[0].alpha==1&&outer>90&&near>62);
         assert(rim[12*b+3].alpha==1.);
         // Trace the ink line on the returned face, interpolating the
         // actual projected row heights, which shorten near the elbow.
         auto silhouette=[&](int j){
           constexpr float u=float(Drape::returnEdgeU)/shoulder::width;
           const auto* v=inner+j*w;
           int i=0;
           while(i+1<w&&v[i+1].u<u)++i;
           assert(i+1<w&&v[i].u<u&&v[i+1].u>=u);
           return lerp(screen(v[i]),screen(v[i+1]),(u-v[i].u)/(v[i+1].u-v[i].u));
         };
         for(int j=9;j<=24;j++){
           const Pt a=silhouette(j-1),mid=silhouette(j),b=silhouette(j+1);
           assert(a.y<mid.y&&mid.y<b.y);
           const double along=(mid.y-a.y)/(b.y-a.y);
           assert(std::abs(mid.x-lerp(a,b,along).x)<.5*s.zoom);
         }
         const auto* row=cloth+14*w;
         assert((screen(row[7]).x-screen(inner[14*w+7]).x)/s.zoom>22.);
         assert(screen(row[13]).x-screen(row[7]).x<screen(inner[14*w+13]).x-screen(inner[14*w+7]).x);
         assert(Drape::norm(adjacent-shoulder::onCape(rig,410,1100))<.01);
         const Pt strand=(screen(tufts[5*n+1])-screen(tufts[n+1]))*(1./s.zoom);
         assert(strand.y>54&&strand.y<65&&std::abs(strand.x)<9);
         if(s.id==Scene::Hair){
           assert(outer>135&&near>95);
           outerLift=std::max(outerLift,outer);
           innerLift=std::max(innerLift,near);
         }
       }
       for(int side:{0,1}){
         const Pt d=Stage::anchor(rig,56+side,17)-wrist[side];
         assert(std::hypot(d.x,d.y)<.001);
         const auto* rib=rig.stream.data()+drape.ribStart[side];
         for(int k=0;k<35;k++){
           assert(rib[k].shade>=0&&rib[k].shade<=1);
           assert(rib[k].alpha>=0&&rib[k].alpha<=1.00001);
           assert(std::isfinite(rib[k].x)&&std::isfinite(rib[k].y));
         }
         constexpr int cols=Drape::acrossFold,rows=Drape::downFold;
         const auto* face=rig.stream.data()+drape.overhand[side];
         const auto* under=rig.stream.data()+drape.carried[side];
         const auto* back=rig.stream.data()+drape.underside[side];
         for(int k=0;k<cols*rows;k++){
           assert(std::isfinite(face[k].x)&&std::isfinite(face[k].y));
           // As the arm emerges, the same material must stay behind it.
           assert(face[k].x==under[k].x&&face[k].y==under[k].y);
           assert(face[k].u==under[k].u&&face[k].v==under[k].v);
           assert(std::isfinite(face[k].edge)&&face[k].shade==under[k].shade);
           assert(face[k].alpha==0||face[k].alpha==1);
           assert(under[k].alpha==0||under[k].alpha==1);
           assert(under[k].alpha==1||(face[k].alpha==1&&face[k].edge>0));
           const int b=k-cols*(rows-Drape::backRows);
           if(b>=0){
             assert(face[k].x==back[b].x&&face[k].y==back[b].y);
             assert(back[b].alpha>=0&&back[b].alpha<=1);
           }
           if(k+cols>=cols*rows||k%cols==cols-1)continue;
           assert(area(face[k],face[k+1],face[k+cols])>0);
           assert(area(face[k+1],face[k+cols+1],face[k+cols])>0);
         }
         if(p==idle&&!s.visible()){
           // Both ribbed cuffs peek out at the diagonal in the front portrait.
           const int col=side?7:3;
           const Pt edge=lerp(screen(face[cols*13+col]),screen(face[cols*14+col]),6./22.);
           const Pt delta=edge-wrist[side];
           assert(under[0].alpha==0&&face[0].edge==1);
           assert(face[0].alpha==1&&std::abs(delta.x)<6.);
           assert(std::abs(delta.y)<6.);
           const Pt tip=screen(face[side?17*cols+4:20*cols+8]);
           assert(tip.y-edge.y>(side?70:116));
           assert((side?-1.:1.)*(tip.x-edge.x)>45.);
           assert(rib[17].alpha>.99&&Drape::norm(screen(rib[17])-wrist[side])<.001);
           const auto& binding=rig.shapes[37+side];
           for(int k=0;k<binding.n;k++)assert(!rig.stream[binding.firstVertex+k].alpha);
         }
         // Check the woven edge as well as the resting layout that
         // must be restored after the arm returns.
         constexpr int n=Drape::cols;
         const Vertex *lip=rig.stream.data()+drape.lipStart[side];
         const Vertex *shadow=rig.stream.data()+drape.shadowStart[side];
         const int sign=side?-1:1;
         for(int k=0;k<n*Drape::rows;k++){
           // The back layer casts a soft shadow. It must never sample
           // the old bare upper arm between the elbow and shoulder.
           assert(shadow[k].u==1854.f/shoulder::width&&shadow[k].v==2429.f/shoulder::height);
           assert(shadow[k].alpha>=0&&shadow[k].alpha<=.241f);
           assert(std::isfinite(shadow[k].x)&&std::isfinite(shadow[k].y));
           assert(std::isfinite(lip[k].x)&&std::isfinite(lip[k].y));
           assert(lip[k].alpha>=0&&lip[k].alpha<=1);
           if(!lip[k].alpha||k+n>=n*Drape::rows||k%n==n-1)continue;
           assert(sign*area(lip[k],lip[k+1],lip[k+n])>0);
           assert(sign*area(lip[k+1],lip[k+n+1],lip[k+n])>0);
         }
         const bool pointing=s.visible()&&s.id==Scene::Echo;
         const bool waving=side&&p[Wave]>0&&!s.visible();
         if(pointing||waving){
           // The cuff and the elbow sample the same piece of cotton.
           // Rows must stay ordered even as the end rolls into view.
           const auto* arm=rig.stream.data()+rig.shapes[39+side].firstVertex;
           for(int k=11;k<121;k++)assert(arm[k].u>arm[k-11].u);
           if(waving)assert(Drape::norm(screen(arm[8*11+5])-leftJoint)<1.1);
           assert(lip[17].u==794.f/shoulder::width);
           assert(lip[17].v==2712.f/shoulder::height);
           if(side&&cut>90){
             // Track the same two points of the short end in both
             // directions, independent of white sleeve draw order.
             const Pt b=drape.foldPoint(rig,1,784,881),end=drape.foldPoint(rig,1,678,996);
             const Pt hold=(b-leftJoint)*(1./s.zoom),hang=(end-b)*(1./s.zoom);
             if(lastLeft.y)assert(Drape::norm(b-lastLeft)<21.*dt*60);
             lastLeft=b;
             const double time=waving?waveTime:s.t;
             if(waving&&time>.60&&time<2.36){
               // Both ends and the middle of the binding stay opaque
               // while sliding off the forearm and returning to it.
               for(int k:{15,17,19})assert(lip[k].alpha>.99&&lip[k].edge==1);
               if(lastLip.y)assert(Drape::norm(lastLip-screen(lip[17]))<20.*dt*60);
               lastLip=screen(lip[17]);
               if(time>.78&&time<2.28){
                 const Pt top=drape.foldPoint(rig,1,724,778);
                 assert(Drape::norm(screen(lip[17])-lerp(top,b,.5))<1.);
                 assert(Drape::norm(screen(lip[14])-b)<1.5);
               }
             }
             if(waving?(time>.61&&time<.68):(time>1.20&&time<1.33)){
               // The wrist has cleared the binding, but the elbow
               // is still behind the plaid while the corner rides up.
               assert(lip[17].alpha>.75&&arm[8*11+5].edge<0);
               assert(Drape::norm(b-screen(lip[17]))<44*s.zoom);
               assert(hold.y<-22&&hang.y>105);
               carriedLeft=true;
             }
             if(waving?(time>1.15&&time<1.91):(time>1.95&&time<4.81)){
               // The tip of the elbow is free, the support is higher
               // and closer to the ribs, and the corner hangs below it.
               assert(arm[8*11+5].edge>1);
               // Follow the exposed skin, ribbed cuff and elbow on the
               // same strip of portrait, even behind the foreground fold.
               auto point=[&](int row,int col=LeftSleeve::armCols/2){
                 const Vertex& v=sleeveTop[row*(LeftSleeve::armCols+1)+col];
                 assert(v.alpha==1&&v.edge>0);
                 return screen(v);
               };
               const Pt origin=shoulder::onCape(rig,622.,590.);
               const Pt bone=(leftJoint-origin)*(1./s.zoom);
               const Pt band=(point(22,8)-point(22,2))*(1./s.zoom);
               assert(Drape::norm(point(55)-leftJoint)<.01*s.zoom);
               assert(Drape::norm(point(16)-point(22))>13.*s.zoom);
               assert(Drape::norm(band)>29.);
               assert(std::abs(band.x*bone.x+band.y*bone.y)<.75*Drape::norm(bone));
               if(waving)assert(band.y<-16.);
               if(waving){
                 // At the crook the same cloth passes behind the
                 // elbow. The check still covers the top of the fold.
                 const Pt end=point(48,LeftSleeve::armCols);
                 const Pt crease=drape.foldPoint(rig,1,724.,778.);
                 assert(left.outsideX(end.y)<end.x-15.*s.zoom);
                 assert(left.outsideX(crease.y)>crease.x+5.*s.zoom);
                 assert(hold.x<-30&&hold.x>-42&&hold.y<-15&&hold.y>-30);
                 assert(arm[8*11+7].shade>arm[8*11+3].shade+.1);
                 // The rounded end reaches under the binding. Compare
                 // rib spacing with the taut outside to factor out tilt.
                 assert(screen(arm[8*11+7]).x<b.x-4.);
                 const auto spacing=[&](int col){
                   return Drape::norm(screen(arm[7*11+col])-screen(arm[6*11+col]));
                 };
                 const double gap=spacing(5)/spacing(3);
                 const double height=leftJoint.y-wrist[1].y;
                 if(height>154.){
                   assert(gap<.78);
                   tightFold=true;
                 }else if(height<144.){
                   assert(gap>.84);
                   looseFold=true;
                 }
               }else{
                 assert(!lip[17].alpha);
                 assert(hold.x<0&&hold.x>-20&&hold.y<-24&&hold.y>-47);
               }
               assert(hang.x<-14&&hang.y>130);
               seatedLeft=true;
             }
           }
           const auto z=rig.depth[side];
           assert(z.forearm>0.&&z.wrist>=0.&&z.wrist<120.);
           if(z.wrist>50.){
             // The curved cuff takes over from the flat band. Keep the
             // moving plaid on the elbow side of the open rim.
             assert(!rig.stream[rig.shapes[56+side].firstVertex+17].alpha);
             assert(Drape::norm(screen(lip[17])-wrist[side])>14.*s.zoom);
           }
         }else if(side||!oneHand(s.id)){
           const auto* cotton=rig.stream.data()+rig.shapes[39+side].firstVertex;
           const auto& elbow=cotton[8*11+5];
           if(elbow.alpha>0.){
             const Pt target=side?leftJoint:joint;
             // The joint does not move with the cloth as the sleeve
             // emerges. The extended slot must include the round tip.
             assert(Drape::norm(screen(elbow)-target)<1.1*s.zoom);
             assert(elbow.v==2688.f/shoulder::height);
             assert(cotton[10*11+5].u==1594.f/shoulder::width);
             assert(lip[17].u==794.f/shoulder::width&&lip[17].v==2712.f/shoulder::height);
             const auto* upper=rig.stream.data()+rig.shapes[37+side].firstVertex;
             if(i==int(Action::MilkTea)&&elbow.edge<=0.)assert(!upper[0].alpha);
             if(upper[0].alpha){
               assert(Drape::norm(screen(upper[12*11+5])-target)<.002);
               for(int k=0;k<17*11;k++){
                 // Neither end of the short return can project through
                 // the point of the elbow or up past the plaid.
                 assert(std::isfinite(upper[k].edge));
                 if(k<11||k>=14*11)assert(upper[k].edge<0);
               }
             }
             if(rig.fold[side]>.75&&s.contact>.95){
               assert(!lip[17].alpha&&elbow.edge>1.);
               assert(under[0].alpha==1.);
               assert(!face[0].alpha);
               if(cleaning&&side==1){
                 // The painted outer corner rides on the moving humerus,
                 // independent of which lens the wrist is reaching for.
                 const Pt pivot=shoulder::leftJoint(rig);
                 const Pt arm=(leftJoint-pivot)*(1./s.zoom);
                 const double length=Drape::norm(arm);
                 const Pt axis=arm*(1./length);
                 const Pt d=(drape.foldPoint(rig,1,784.,881.)-pivot)*(1./s.zoom);
                 const double along=(d.x*axis.x+d.y*axis.y)/length;
                 const double outside=d.x*axis.y-d.y*axis.x;
                 assert(along>.74&&along<.84&&outside>30.&&outside<41.);
                 const auto& cloth=under[10*cols+6];
                 const Pt check=(screen(cloth)-pivot)*(1./s.zoom);
                 assert(cloth.alpha==1.&&cloth.edge>1.);
                 assert(std::abs(check.x*axis.y-check.y*axis.x)<21.);
                 // The first visible width of lining straddles the
                 // elbow crease as the arm turns. Its inside edge
                 // hangs below the joint and its outer edge sits above.
                 const Pt inner=(screen(reverse[3*sw])-leftJoint)*(1./s.zoom);
                 const Pt outer=(screen(reverse[4*sw-1])-leftJoint)*(1./s.zoom);
                 assert(inner.x< -25.&&inner.y>12.&&outer.y< -15.);
                 assert(std::abs((inner.y+outer.y)*.5)<12.);
                 // Below the bend, the unpatterned side hangs free.
                 const Pt tip=drape.foldPoint(rig,1,678.,996.);
                 assert(tip.y>leftJoint.y+45.*s.zoom);
                 const Pt drop=(screen(reverse[20*sw+sw/2])-screen(reverse[7*sw+sw/2]))*(1./s.zoom);
                 assert(drape.turning&&drop.y>68.&&std::abs(drop.x)<.55*drop.y);
                 assert(reverse[20*sw+sw/2].alpha==1.&&checks[20*sw+sw/2].edge<0.);
                 for(int k=0;k<cols*rows;k++)assert(!face[k].alpha);
               }
             }
             if(s.id==Scene::Game&&s.contact>.97){
               assert(under[0].alpha==1&&!face[0].alpha&&!lip[17].alpha);
               assert(elbow.edge>1&&cotton[9*11+5].edge>1);
             }
           }else{
             assert(elbow.u==1556.f/shoulder::width&&elbow.v==2416.f/shoulder::height&&elbow.edge==1);
             assert(lip[17].u==1872.f/shoulder::width&&lip[17].v==2414.f/shoulder::height&&!lip[17].shade);
           }
         }
         if(lip[0].alpha>0&&(side||!oneHand(s.id))){
           const Pt onArm=Stage::anchor(rig,39+side,8*11+5);
           assert(Drape::norm(screen(lip[2*n+3])-onArm)<.001);
         }
       }
       // Hands and props, including their opacity, keep the solved pose.
       for(int j=41;j<56;j++){
         const auto& m=rig.shapes[j];
         assert(!memcmp(&original[m.firstVertex],&rig.stream[m.firstVertex],sizeof(Vertex)*m.n));
       }
       for(int j:{2,3,4,37,38,39,40,56,57}){
         const auto& m=rig.shapes[j];
         const int n=j==2?23:j>40?7:11;
         const int sign=j==4||j==38||j==40||j==57?-1:1;
         const Vertex *v=rig.stream.data()+m.firstVertex;
         for(int k=0;k<m.n;k++){
           assert(std::isfinite(v[k].x)&&std::isfinite(v[k].y)&&std::isfinite(v[k].edge));
           assert(v[k].alpha>=0&&v[k].alpha<=1.00001);
           assert(v[k].shade>=0&&v[k].shade<=1.);
           if(k+n>=m.n||k%n==n-1)continue;
           if(j==39||j==40){
             if(v[k].alpha==0)continue;
           }
           assert(sign*area(v[k],v[k+1],v[k+n])>0);
           assert(sign*area(v[k+1],v[k+n+1],v[k+n])>0);
         }
       }
       const auto* sleeve=rig.stream.data()+rig.shapes[39].firstVertex;
       const auto& fold=rig.stream[drape.lipStart[0]+2*Drape::cols+3];
       if(oneHand(s.id)&&s.contact>.36){
         // The shoulder panel covers the upper arm and tapers towards
         // the crease. The projecting elbow itself is outside the wrap.
         constexpr double edge[]={363,347,334,326,319,313};
         for(int j=0;j<6;j++){
           Pt outside=shoulder::onCape(rig,edge[j],480.+998.*(6+j)/35.);
           if(outside.y<shoulderAt.y||outside.y>joint.y)continue;
           const double q=(outside.y-shoulderAt.y)/(joint.y-shoulderAt.y);
           const double margin=(lerp(shoulderAt,joint,q).x-outside.x)/s.zoom;
           if(q<.8)assert(margin>28.*(1.-q));
           if(q<.5)assert(margin>20.);
         }
         // The elbow stays in place even while the cloth still covers it.
         assert(Drape::norm(screen(sleeve[8*11+5])-joint)<2*s.zoom);
         if(s.contact>.72){
           const auto& tip=sleeve[9*11+5];
           assert(tip.alpha>.99&&tip.v>2560.f/shoulder::height);
           assert((screen(tip).y-joint.y)>11*s.zoom);
           assert(!rig.stream[drape.overhand[0]].alpha);
           assert(rig.stream[drape.carried[0]].alpha==1);
           if(s.contact>.97&&cut>90){
             assert(tip.edge>=1&&!fold.alpha);
             const Pt bend=drape.foldPoint(rig,0,242.,881.);
             const Pt hang=drape.foldPoint(rig,0,383.,1049.)-bend;
             assert(bend.x>joint.x+10.*s.zoom&&bend.x<joint.x+33.*s.zoom);
             assert(std::abs(bend.y-joint.y)<18.*s.zoom);
             assert(hang.y>185*s.zoom&&std::abs(hang.x)<.16*hang.y);
           }
         }
       }
       if(s.id==Scene::Hair){
         const Pt seat=drape.foldPoint(rig,0,242.,881.);
         // The wrist takes the inside route past the elbow. Its apparent
         // length shortens as the forearm turns towards the viewer.
         const Pt fore=(wrist[0]-joint)*(1./s.zoom);
         if(std::abs(fore.y)<25){
           assert(fore.x>20&&Drape::norm(fore)<76);
           if(s.t<1.5)foldedUp=true;
           if(s.t>3.2)foldedDown=true;
         }
         if(s.t<1.5)assert(wrist[0].x>relaxed.x-6*s.zoom);
         auto edge=[&](int k){return Stage::anchor(rig,37,3*11+k);};
         if(cut>90){
           // Track the plaid's actual leading edge along the forearm.
           // Its contact shadow must move down the cotton with it.
           const Pt load=(screen(fold)-wrist[0])*(1./s.zoom);
           const double slide=-(load.x*fore.x+load.y*fore.y)/(fore.x*fore.x+fore.y*fore.y);
           auto center=[&](int row)->const Vertex&{return sleeve[11*row+5];};
           // In the end-on view the plaid runs along the back of the
           // cuff, not through the opening. Measure on the arm axis.
           if(s.contact>.37&&s.contact<.47){
             const double behind=-(load.x*fore.x+load.y*fore.y)/Drape::norm(fore);
             assert(behind>25.);
             if(s.t<1.5)assert(behind<32.&&fold.alpha>.98);
           }
           // The outside of the cotton roll reaches the edge before
           // its middle. Verify that the round end is sampled, without
           // turning the knit texture inside out during the reveal.
           if(s.t>1.18&&s.t<1.32){
             const auto* outer=sleeve+3;
             for(int j=1;j<=10;j++)assert(outer[11*j].u>=outer[11*(j-1)].u);
             if(s.contact>.81&&s.contact<.84)
               assert(outer[8*11].u>(1210.+2.*159.)/shoulder::width);
           }
           if(s.t>.65&&s.t<.85)assert(center(8).edge<0.);
           if(s.t>.95&&s.t<1.05){
             assert(slide>.28&&slide<.50&&fold.alpha>.99);
             assert(center(1).edge>1.&&center(6).edge<0.);
             assert(center(4).shade>center(1).shade+.17);
           }
           if(s.t>1.04&&s.t<1.30){
             assert(slide+.004>lastSlide);
             lastSlide=slide;
             if(!above.y||screen(fold).y<above.y)above=screen(fold);
             drop=std::max(drop,(screen(fold).y-above.y)/s.zoom);
           }
           if(s.t>1.18&&s.t<1.23)assert(center(5).edge>0.&&fold.alpha>0.);
           if(s.t>1.48&&s.t<3.75)assert(center(9).edge>=1&&!fold.alpha);
           // When the elbow first catches the returning edge, its
           // contact strip must not project out onto the background.
           if(s.t>3.90&&s.t<4.01){
             const auto* lip=rig.stream.data()+drape.lipStart[0]+2*Drape::cols;
             const double radius=Drape::norm(screen(sleeve[8*11+3])-joint);
             for(int k=0;k<Drape::cols;k++){
               const Pt v=screen(lip[k])-joint;
               if(lip[k].alpha>0.&&v.x<0.)assert(Drape::norm(v)<radius);
             }
           }
           if(s.t>4.04&&s.t<4.14)assert(center(8).edge<0&&center(1).edge>1.);
           if(previousSeat.y)foldStep=std::max(foldStep,Drape::norm(seat-previousSeat)*hz/(60.*s.zoom));
           previousSeat=seat;
           if(s.t>.39&&s.t<1.49)assert(wrist[0].y<previousWrist.y);
           if(s.t>3.53&&s.t<4.36)assert(wrist[0].y>previousWrist.y);
           previousWrist=wrist[0];
         }
         // Measure along the painted binding, including on cancellation.
         double arc=0;
         for(int k=1;k<9;k++)arc+=Drape::norm(edge(k+1)-edge(k))/s.zoom;
         assert(arc>.90*restingEdge&&arc<1.08*restingEdge);
         if(cut>90&&s.t>1.65&&s.t<2.3){
           // At the brow both cloth edges meet inside the bend.
           // The free end and fringe hang below the exposed elbow.
           const Pt d=edge(9)-joint;
           const Pt fringe=screen(tufts[5*n+1]);
           const Pt corner=drape.foldPoint(rig,0,383.,1049.);
           assert(Drape::norm(edge(9)-seat)<13*s.zoom);
           assert(fringe.y>corner.y);
           assert(std::abs(arc/restingEdge-1.)<.015);
           assert(d.x>15*s.zoom&&d.y<0&&Drape::norm(d)<35*s.zoom);
           assert(edge(9).y-wrist[0].y>100*s.zoom&&edge(1).y-edge(9).y>150*s.zoom);
           assert(fringe.y-edge(1).y>120*s.zoom);
           // The side panel lifts independently of the front. By now
           // only the inside of the cotton elbow is pressed into shadow.
           assert(Drape::norm(lapel-Stage::anchor(rig,2,20*23+10))<.001);
           const auto* knit=rig.stream.data()+rig.shapes[3].firstVertex;
           assert(sleeve[8*11+7].shade>sleeve[8*11+4].shade+.15);
           assert(knit[7*11+1].alpha==1&&knit[7*11+6].alpha==1);
           assert(rig.stream[rig.shapes[2].firstVertex+7*23+10].shade>.29);
           assert(!rig.stream[drape.ribStart[0]+17].alpha);
           assert(rig.stream[drape.overhand[1]].alpha==1);
           assert(rig.stream[rig.shapes[39].firstVertex].alpha>.99);
           assert(rig.stream[rig.shapes[40].firstVertex].alpha==0);
         }
       }
     };
     check(idle,{});
     for(int side:{0,1})assert(peak[side]<.01);
     if(scene<0){
       ActionPlayer a; a.play(Action(i));
       while(a.active()){
         auto p=a.tick(dt,idle);
         waveTime=a.t;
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
       if(cleaning){
         // The shoulder rolls inward, the elbow closes more than the
         // shoulder, and the smaller circles also move the upper arm.
         assert(nearArm.x-farArm.x>6.&&nearArm.y-farArm.y>50.);
         assert(outer-inner>8.);
         // The near lens gets a quiet ripple. Crossing the bridge
         // carries the edge inward and down while the tassels trail.
         assert(maxLift-minLift>2.&&maxLift-minLift<10.);
         assert(nearHem.x-farHem.x>20.&&farHem.y-nearHem.y>14.);
         assert(trailing>4.);
       }
       if(scene==int(Scene::Hair))assert(foldedUp&&foldedDown&&drop>22);
       if(i==int(Action::Wave)||scene==int(Scene::Echo))assert(carriedLeft&&seatedLeft);
       if(i==int(Action::Wave)){
         assert(lift[1]>12&&peak[0]<2&&foldedUp&&foldedDown);
         assert(maxTurn-minTurn>3.&&highElbow-lowElbow>8.);
         assert(tightFold&&looseFold);
       }
       if(i==int(Action::AdjustGlasses))assert(lift[0]>12&&peak[1]<2);
       if(i==int(Action::MilkTea))assert(turnedUp&&turnedDown&&lastFace==1.);
       if(i==int(Action::MilkTea))for(int side:{0,1}){
         assert(lift[side]>6&&inward[side]>4);
         assert(peakHem[side]>70&&peakHem[side]<95.);
         assert(outward[side]>3.&&inwardSwing[side]>3.);
         teaPeak[side]=std::max(teaPeak[side],peakHem[side]);
       }
       if(scene==int(Scene::Rain))assert(lift[0]>6&&peak[1]<2);
       if(scene==int(Scene::Game))assert(inward[0]>3&&inward[1]>3&&lift[0]<1&&lift[1]<1);
       if(scene>=int(Scene::Echo)&&scene<end)assert(peak[0]==0&&peak[1]==0); // Already posed in Stage.
     }
     step=std::max(speed,step);limit=std::max({limit,peak[0],peak[1]});
   }
 }
 // Even a fast cancellation must not snap the shoulder or flatten a garment triangle.
 assert(step<3.5&&limit<27&&ratio>.10);
 assert(foldStep<16.&&rimStep<14.);
 assert(fastestHem<11.);
 std::cout<<"PASS "<<frames<<" shoulder and shawl poses at 30/60/120 Hz, unchanged hand and prop vertices, "
          <<"no mesh inversions, first pleat outer/inner lift "<<outerLift<<"/"<<innerLift
          <<" px, milk tea hem lift "<<teaPeak[0]<<"/"<<teaPeak[1]<<" px, max tea hem step "<<fastestHem
          <<" px, shoulder lift "<<brushLift<<" px, max border step "<<rimStep<<" px, max fold step "<<foldStep
          <<" px, max post-solve step at 60 Hz equivalent "<<step<<" px\n";
}
