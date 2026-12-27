#include "Stage.hpp"
#include <cassert>
using namespace tea;
// Verify rendered geometry, including which side of the hair and fingers
// the pole lands on. The wrist, runner and canopy share the same axis.
static void checkUmbrella(const Rig& rig,const Stage& stage,double t,Pt palm){
 static_assert(Stage::split[Stage::Held]>43 && Stage::split[Stage::Held]<=50);
 const auto& held=stage.fx[Stage::Held];
 if(held.empty())return;
 const auto& cut=cuts[int(Tile::Shaft)];
 assert(held.size()>=18 && std::abs(held[0].u-cut.u)<1e-6 && std::abs(held[0].v-cut.v)<1e-6);
 const Pt upper=(screen(held[0])+screen(held[1]))*.5;
 const Pt lower=(screen(held[2])+screen(held[5]))*.5;
 assert(lower.y-upper.y>505);
 const auto axis=[&](double y){return lerp(upper,lower,(y-upper.y)/(lower.y-upper.y));};
 assert(std::abs(axis(palm.y).x-palm.x)<.02);
 const Umbrella u(t,palm);
 assert(std::abs(axis(u.hub.y).x-u.hub.x)<.02);
 if(u.open>.01)assert(u.tip(0).x>12 && u.tip(1).x<868 && u.hub.y>42);
 // Sample the rendered left rim. Include the thickness of the pole.
 for(int row=0;row<8;row++){
   Pt rim=screen(rig.stream[rig.shapes[22].firstVertex+row*21+1]);
   assert(rim.x-axis(rim.y).x>16);
 }
}
// Measure from the rendered can, so an incorrect pivot or scale cannot
// also move the reference used by this test. Sample the two knit cuffs
// against the handle and the underside of the spout in stage-art.mjs.
static void checkCan(const Rig& rig,const Stage& stage,double contact){
 const auto& held=stage.fx[Stage::Held];
 if(held.empty())return;
 assert(held.size()==6);
 const auto& tile=cuts[int(Tile::Can)];
 const Pt origin=screen(held[0]),x=screen(held[1])-origin,y=screen(held[2])-origin;
 auto local=[&](int mesh,int vertex){
   const auto d=screen(rig.stream[rig.shapes[mesh].firstVertex+vertex])-origin;
   auto axis=[&](Pt v){return (v.x*d.x+v.y*d.y)/(v.x*v.x+v.y*v.y);};
   return Pt{tile.x+tile.w*axis(x),tile.y+tile.h*axis(y)};
 };
 auto handle=local(50,62)-Pt{17,-9};
 assert(std::hypot(handle.x,handle.y)<.04);
 if(contact>=.9999){
   auto grip=local(49,62)-Pt{138,188};
   assert(std::hypot(grip.x,grip.y)<.04);
 }
 // Inner grid corners of the painted cuffs must stay inside the arch
 // and below the curved spout, even on the way in and out.
 for(int k:{8,12,22,26}){
   auto cuff=local(56,k),other=local(57,k);
   assert(cuff.y>3 && cuff.x>-83 && cuff.x<44);
   assert(other.y>190-.6*(other.x-147));
 }
}
// Identify a sprite in the rendered triangle list and reconstruct its
// physical pivot without depending on the order of individual particles.
static bool locate(const Stage& stage,Stage::Layer layer,Tile tile,Pt& out,Pt local={},int side=-1){
 const auto &list=stage.fx[layer];
 const auto &cut=cuts[int(tile)];
 const Pt uv{cut.u+cut.du*(local.x-cut.x)/cut.w,cut.v+cut.dv*(local.y-cut.y)/cut.h};
 // Find the containing UV triangle. A bent leaf or a book board has
 // several quads and cannot be extrapolated from the first corner.
 for(size_t j=0;j<list.size();j+=3){
   const auto& a=list[j];const auto& b=list[j+1];const auto& c=list[j+2];
   if(a.u<cut.u-1e-6||a.u>cut.u+cut.du+1e-6||a.v<cut.v-1e-6||a.v>cut.v+cut.dv+1e-6)continue;
   const Pt p{uv.x-a.u,uv.y-a.v},q{b.u-a.u,b.v-a.v},r{c.u-a.u,c.v-a.v};
   auto cross=[](Pt x,Pt y){return x.x*y.y-y.x*x.y;};
   const double det=cross(q,r);
   if(std::abs(det)<1e-12)continue;
   const double u=cross(p,r)/det,v=cross(q,p)/det;
   if(u<-.0001||v<-.0001||u+v>1.0001)continue;
   out=screen(a)*(1-u-v)+screen(b)*u+screen(c)*v;
   if(side<0||side==int(out.x>=440.))return true;
 }
 return false;
}
// Sample rendered geometry, not just the desired path. A moving mouse
// must sit under the same part of the palm throughout each drag.
static void verifyContacts(Rig& rig,Stage& stage,const Pose& base,int fps){
 const double dt=1./fps;
 auto point=[&](int m,int k){return screen(rig.stream[rig.shapes[m].firstVertex+k]);};
 auto len=[](Pt p){return std::hypot(p.x,p.y);};
 auto alignment=[&](Pt a,Pt b){return (a.x*b.x+a.y*b.y)/(len(a)*len(b));};
 auto mouse=[&](const SceneFrame& s,const Pose& pose,Pt& at){
   rig.evaluate(pose,true);
   stage.prepare(rig,s,pose);
   return locate(stage,Stage::Table,Tile::Mouse,at);
 };
 ScenePlayer game;game.begin(Scene::Game);
 Pt last{},after{};
 bool seen=false,dragging=false,held=false;
 int strokes=0;
 for(int f=0;game.active();f++){
   const auto pose=game.tick(dt,base);
   const auto& s=game.frame;
   if(!s.visible())continue;
   Pt at;
   if(!mouse(s,pose,at))continue;
   const bool moved=seen&&len(at-last)>.0002;
   if(moved){
     if(!dragging)strokes++;
     assert(s.contact>=.99999&&s.t>1.72&&s.t<5.42);
     const Pt palm=point(49,62);
     assert(len(palm-at+Pt{6,6})<.035);
     assert(len(at-last)<260.*dt);
   }
   if(s.t<1.70)assert(len(at-Pt{499,1055})<.02);
   if(s.t>5.4){
     if(!held)after=at;
     assert(len(after-at)<.001);
     held=true;
   }
   last=at;seen=true;dragging=moved;
   if(f%(fps/10)==0||moved){
     auto quit=game;
     quit.cancel();
     while(quit.active()){
       const auto p=quit.tick(dt,base);
       const auto& k=quit.frame;
       if(k.visible()){
         assert(len(k.mouse-s.mouse)<1.e-9);
         if(f%(fps/2)==0&&mouse(k,p,at))assert(len(at-last)<.001);
       }
     }
   }
 }
 assert(strokes==6&&held);
 ScenePlayer rain;rain.begin(Scene::Rain);
 int samples=0;
 while(rain.active()){
   const auto pose=rain.tick(dt,base);
   const auto& s=rain.frame;
   if(!s.visible()||s.t<1.94||s.t>6.5)continue;
   rig.evaluate(pose,true);stage.prepare(rig,s,pose);
   const Pt wrist=point(56,17),elbow=point(37,126),hand=point(50,62);
   const Pt cuff=point(56,10)-point(56,24);
   assert(len(wrist-elbow)>62*s.zoom&&len(wrist-elbow)<150*s.zoom);
   assert(alignment(hand-wrist,cuff)>.85 && alignment(hand-wrist,wrist-elbow)>.73);
   Pt center,heel,hook,thumb;
   assert(locate(stage,Stage::Held,Tile::RainGrip,center));
   assert(locate(stage,Stage::Held,Tile::RainGrip,heel,Umbrella::wrist));
   assert(locate(stage,Stage::Table,Tile::RainThumb,thumb));
   assert(locate(stage,Stage::Held,Tile::Hook,hook));
   assert(len(center-hook)<.05&&len(heel-wrist)<.05&&len(thumb-center)<.05);
   assert(locate(stage,Stage::Front,Tile::Crook,heel,{0,36}));
   const Pt down=heel-hook;
   assert(std::abs(len(down)-36*.81)<.02);
   for(double level:{-26.,-9.,6.,21.}){
     Pt p,q;
     assert(locate(stage,Stage::Held,Tile::RainGrip,p,{-18,level}));
     assert(locate(stage,Stage::Held,Tile::RainGrip,q,{11,level}));
     auto side=[&](Pt at){return ((at.x-hook.x)*down.y-(at.y-hook.y)*down.x)/len(down);};
     assert(side(p)<-11.&&side(q)>7.);
   }
   samples++;
 }
 assert(samples>4.4*fps);
}

static void props(const Rig& rig,const Stage& stage,const SceneFrame& s,Pt face){
 const double t=s.t;
 auto point=[&](int i,int k){return screen(rig.stream[rig.shapes[i].firstVertex+k]);};
 auto dist=[](Pt p){return std::hypot(p.x,p.y);};
 Pt x,y;
 // These checks measure the rendered anchor points, independent of
 // the curves that drive the gestures.
 if(s.id==Scene::Rain){
   const Pt upper=point(37,126)-point(3,126);
   assert(dist(upper)<180*s.zoom && upper.y>100*s.zoom);
   assert(dist(point(37,126)-point(3,27))<23*s.zoom);
   if(t>2.76&&t<6.14){
     assert(locate(stage,Stage::Held,Tile::RainGrip,x));
     assert(locate(stage,Stage::Held,Tile::RainGrip,y,Umbrella::wrist));
     assert(dist(point(50,62)-x)<.04 && dist(point(56,17)-y)<.04);
   }
 }
 if(paired(s.id)&&s.id!=Scene::Polish){
   for(int i:{0,1}){
     const Pt arm=point(37+i,126)-point(3+i,126);
     if(everyday(s.id)){
       // Brushing hair, supporting the cheek and holding the phone all
       // keep the elbow below the shoulder throughout the reach.
       assert(arm.y>0 && dist(arm)<219 && dist(point(56+i,17)-point(37+i,126))<174);
     }else assert(dist(arm)<245*s.zoom && arm.y>98*s.zoom);
     assert(dist(point(37+i,126)-point(3+i,27))<26*s.zoom);
   }
 }
 if(s.id==Scene::Ring&&s.contact>.9999){
   int count=0;
   const auto &list=stage.fx[Stage::Held];
   const auto &cut=cuts[int(Tile::Handle)];
   for(size_t j=0;j<list.size();j+=6){
     if(std::abs(list[j].u-cut.u)>1e-6||std::abs(list[j].v-cut.v)>1e-6)continue;
     assert(count<2);
     const Pt center=(screen(list[j])+screen(list[j+5]))*.5;
     assert(dist(point(48+count,62)-center)<.04);
     count++;
   }
   assert(count==2);
   assert(locate(stage,Stage::Held,Tile::Spring,x,{205,0}));
   assert(locate(stage,Stage::Held,Tile::Spring,y,{410,0}));
   assert(dist(point(48,62)-x)<.05&&dist(point(49,62)-y)<.05);
   const double rx=dist(point(48,62)-point(49,62))*.5/s.zoom;
   assert(std::abs(rx-(168.-58.*act::squeeze(t)))<.02);
   assert(locate(stage,Stage::Held,Tile::Clasp,x));
 }
 if(s.id==Scene::Football&&std::abs(t-act::woodwork)<.009){
   assert(locate(stage,Stage::Back,Tile::Ball,x));
   assert(locate(stage,Stage::Back,Tile::Goal,y));
   assert(std::abs((y.x-x.x)-36)<3 && std::abs(y.y-x.y)<5);
   assert(act::Shot(t-.06).pos.x<act::Shot(t).pos.x && act::Shot(t+.06).pos.x<act::Shot(t).pos.x);
 }
 if(s.id==Scene::Football&&t>4.8&&t<6.15)
   assert(act::stone(t)>.99 && locate(stage,Stage::Back,Tile::Score,x));
 if(s.id==Scene::Football&&s.contact>.9999){
   for(int i:{0,1}){
     // Measure the two rendered hands independently. Seen from the
     // back, index and thumb are on the outer edge of each wrist.
     auto onHand=[&](Tile tile,Pt uv){
       Pt result;
       assert(locate(stage,Stage::Held,tile,result,uv,i));
       return result;
     };
     const double sign=i?1.:-1.;
     const Pt w=point(56+i,17),axis=point(56+i,10)-point(56+i,24);
     const Pt base=onHand(Tile::CheerBack,{0,0}),hand=onHand(Tile::CheerBack,{0,-51})-w;
     const Pt index=onHand(Tile::CheerBack,{-31,-97}),little=onHand(Tile::CheerBack,{33,-97});
     const Pt top=onHand(Tile::CheerBack,{-9,-97}),thumb=onHand(Tile::CheerThumb,{-15,-35});
     const double length=dist(top-w)/s.zoom;
     assert(dist(base-w)<.04);
     assert((hand.x*axis.x+hand.y*axis.y)>.986*dist(hand)*dist(axis));
     assert((index.x-little.x)*sign>.65*dist(index-little));
     const Pt radial={-hand.y*sign,hand.x*sign};
     assert(((thumb.x-w.x)*radial.x+(thumb.y-w.y)*radial.y)>.71*dist(hand)*dist(hand));
     if(!i&&t>1.4&&t<1.88){
       // The fingers cradle the lower part of the earpiece, next to
       // its brass button. Both targets are in the headset mesh.
       assert(locate(stage,Stage::Table,Tile::Headset,x,{-255,49}));
       assert(locate(stage,Stage::Table,Tile::Headset,y,{-243,47}));
       assert(length>66&&length<68&&dist(x-index)<9*s.zoom&&dist(y-top)<7*s.zoom);
     }else if(i||t>2.55){
       assert(length>54&&length<57);
       assert(top.y<w.y-45*s.zoom && (top.x-w.x)*sign<12*s.zoom);
     }
   }
 }
 if(s.id==Scene::Reply&&t>1.85&&t<2.68){
   assert(locate(stage,Stage::Front,Tile::Typing,x));
   assert(!locate(stage,Stage::Front,Tile::Message,y));
 }
 if(s.id==Scene::Reply&&t>3.48&&t<5.82){
   assert(locate(stage,Stage::Front,Tile::Message,x));
   assert(!locate(stage,Stage::Front,Tile::Typing,y));
   assert(locate(stage,Stage::Front,Tile::Text,x));
   assert(locate(stage,Stage::Back,Tile::Wisp,y));
   assert(x.y<200);
   for(int i:{0,1}){
     assert(locate(stage,Stage::Held,Tile::Phone,x,{i?83.:-83.,37}));
     assert(dist(point(48+i,62)-x)<.04);
   }
 }
 if(s.id==Scene::Book&&t>5.4&&t<6.47){
   assert(locate(stage,Stage::Held,Tile::BindingSide,x));
   const double peek=act::peek(t);
   assert(std::abs(x.y-point(24,17).y-84*peek*s.zoom)<61);
   assert(locate(stage,Stage::Held,Tile::Binding,y));
   assert(!locate(stage,Stage::Held,Tile::Endboard,y));
 }
 if(s.id==Scene::Book&&t>2.02&&t<4.06){
   Pt spine;
   assert(locate(stage,Stage::Held,Tile::BindingSide,spine));
   assert(locate(stage,Stage::Held,Tile::Binding,x));
   assert(locate(stage,Stage::Held,Tile::Endboard,y));
   // The reading side faces inwards, with a single spine between the
   // full-width outside boards and top slivers of paper behind them.
   assert(x.x>spine.x+65 && y.x<spine.x-65);
   assert(locate(stage,Stage::Held,Tile::GildedEdge,y));
   assert(y.y<spine.y-110);
 }
 if(s.id==Scene::Echo){
   for(int i=0;i<3;i++)if(std::abs(t-act::pops[i])<.009){
     assert(locate(stage,Stage::Held,i%2?Tile::Point1:Tile::Point0,x,{i%2?-23.:23.,-142}));
     assert(locate(stage,Stage::Front,Tile::Burst,y));
     assert(dist(y-x)<.06);
   }
 }
 if(s.id==Scene::Polish){
   const Pt center=(point(22,73)+point(22,94))*.5;
   if(t<1.4||t>5.4)assert(dist(center-face)<.02);
   if(t>2.3&&t<4.1){
     assert(center.y>710&&center.y<790);
     assert(locate(stage,Stage::Held,Tile::Kerchief,x));
     assert(dist(point(49,62)-x-Pt{36,15})<.05);
     assert(dist(point(48,62)-point(49,62))>78);
     if(t<2.90||t>3.70)assert(dist(x-point(22,t<2.9?79:68))<58);
   }
 }
 if(s.id==Scene::Fireworks){
   if(t>.93&&t<1.1){
     assert(locate(stage,Stage::Front,Tile::Rocket,x));
     // Leave both corners of the close-up print on screen.
     assert(x.x>208&&x.x<242&&x.y<1090);
   }
   if(t>2.02&&t<2.14){
     assert(locate(stage,Stage::Front,Tile::Wick,x));
     assert(locate(stage,Stage::Front,Tile::Flame,y));
     assert(dist(x-show::base)<.02&&dist(y-Pt{0,31}-show::fuse)<1.5);
   }
   if(t>2.75&&t<3.5){
     assert(locate(stage,Stage::Front,Tile::Rocket,x));
     assert(dist(x-show::rocket((t-show::launch)/.95))<.05);
   }
   if(t>4.25&&t<5.48){
     assert(locate(stage,Stage::Back,Tile::Word0,x)&&locate(stage,Stage::Back,Tile::Word1,y));
     assert(x.x>150&&y.x<730&&y.x-x.x>285&&std::abs(x.y-y.y)<.05);
   }
 }
}
// Measure on the rendered sleeve, including the transitions through the
// belt line. Both arms should hang down even when a wrist is foreshortened.
static void checkElbows(Rig& rig,Stage& stage,const Pose& rest,Scene gesture,double dt){
 ScenePlayer player;
 player.begin(gesture);
 int checked=0;
 double lastGap=1e5,held=0;
 bool lifting=false,airborne=false;
 while(player.active()){
   const auto p=player.tick(dt,rest);
   const auto& s=player.frame;
   if(gesture==Scene::Fireworks&&s.t>show::launch+.14&&s.t<show::launch+.22){
     // Both wrists must turn on liftoff, before the ascent is a quarter over.
     assert(p[FoldR]>6&&p[FoldL]>6&&p[Flower]==0);
     lifting=true;
   }
   if(!s.visible()||p[FoldR]<23)continue;
   if(gesture==Scene::Fireworks&&s.t<show::launch)continue;
   rig.evaluate(p,true);
   stage.prepare(rig,s,p);
   auto at=[&](int i,int k){return screen(rig.stream[rig.shapes[i].firstVertex+k]);};
   for(int side:{0,1}){
     const Pt elbow=at(37+side,126);
     const Pt arm=elbow-at(3+side,126);
     const Pt seam=elbow-at(3+side,27);
     assert(arm.y>100*s.zoom);
     assert(std::abs(arm.x)<.47*arm.y); // within 25 degrees of vertical
     assert(std::hypot(seam.x,seam.y)<42*s.zoom);
   }
   if(gesture==Scene::Fireworks&&s.contact>.07){
     // Sample the actual inner contour at the tips and heel. The tips
     // meet once on the way in, and must not part until the wish ends.
     Pt tip[2],heel[2];
     for(int side:{0,1}){
       const auto tile=side?Tile::Wish1:Tile::Wish0;
       const double x=side?-64.:64.;
       Pt wrist;
       assert(locate(stage,Stage::Held,tile,wrist));
       const Pt offset=wrist-at(56+side,17);
       assert(std::hypot(offset.x,offset.y)<.01);
       assert(locate(stage,Stage::Held,tile,tip[side],{x,-110}));
       assert(locate(stage,Stage::Held,tile,heel[side],{x,-37}));
     }
     const double gap=(tip[1].x-tip[0].x)/s.zoom;
     assert(gap>-.01&&heel[0].x<=heel[1].x+.01);
     if(s.t<5.35)assert(gap<=lastGap+.01);
     else assert(gap>=lastGap-.01);
     lastGap=gap;
     if(s.t>show::launch+.75&&s.t<show::launch+.90){
       // The photo is still climbing when the palms join.
       Pt rocket;
       assert(locate(stage,Stage::Front,Tile::Rocket,rocket));
       assert(gap<.01&&std::abs(heel[0].x-heel[1].x)<.01);
       airborne=true;
     }
     if(s.t>=show::burst&&s.t<5.97){
       assert(gap<.01&&std::abs(heel[0].x-heel[1].x)<.01);
       assert(std::abs(tip[0].y-tip[1].y)<.01&&tip[0].y<heel[0].y-40);
       assert(p[LeftOpen]<.001&&p[RightOpen]<.001&&p[AngleY]<0);
       assert(tip[0].y>at(24,17).y+40);
       held+=dt;
     }
   }
   checked++;
 }
 assert(checked*dt>1.5);
 if(gesture==Scene::Fireworks)assert(lifting&&airborne&&held>2.07);
}
// Watch the hand *between* the resting and cheering poses as well. The
// old grip could pass a check at the earpiece while doubling in area on
// the way there. Measure in model units to factor out the camera zoom.
static void checkCheer(Rig& rig,Stage& stage,const Pose& base,int fps){
 const double dt=1./fps;
 for(double cut:{.58,.91,1.59,3.76,10.}){
   ScenePlayer player;player.begin(Scene::Football);
   double last[2][2]={};
   int samples=0;
   while(player.active()){
     if(player.frame.t>=cut&&!player.closing())player.cancel();
     auto p=player.tick(dt,base);
     const auto& s=player.frame;
     if(!s.visible())continue;
     rig.evaluate(p,true);stage.prepare(rig,s,p);
     for(int i:{0,1}){
       auto at=[&](int m,int v){return rig.stream[rig.shapes[m].firstVertex+v];};
       assert(at(41+i,0).alpha==0&&at(48+i,0).alpha==0);
       auto size=[&](Pt d){return std::hypot(d.x,d.y)/s.zoom;};
       const Pt wrist=screen(at(56+i,17));
       assert(size(wrist-screen(at(37+i,126)))<166.);
       const double fold=p[i?FoldL:FoldR];
       if(fold<16.5){last[i][0]=0; continue;}
       auto hand=[&](Pt uv){
         Pt x;assert(locate(stage,Stage::Held,Tile::CheerBack,x,uv,i));return x;
       };
       assert(size(hand({0,0})-wrist)<.05);
       if(fold>=19.4)assert(at(53+2*i,0).alpha==0);
       const double length=size(hand({-9,-97})-wrist);
       const double width=size(hand({42,-56})-hand({-42,-56}));
       assert(width>28&&width<57&&length>54&&length<68);
       // Palm bones do not scale with the wrist roll or finger curl.
       assert(std::abs(size(hand({0,-51})-wrist)-34.27)<.03);
       if(i==0&&s.t<1.88&&cut>1.88)assert(length>66&&length<67.5);
       if(last[i][0]>0){
         assert(std::abs(width-last[i][0])<295*dt);
         assert(std::abs(length-last[i][1])<92*dt);
       }
       last[i][0]=width;last[i][1]=length;
       samples++;
     }
   }
   assert(samples>0);
 }
}
static void checkDaily(Rig& rig,Stage& stage,const Pose& base,int fps){
 const double dt=1./fps;
 auto at=[&](int m,int k){return Stage::anchor(rig,m,k);};
 auto len=[](Pt v){return std::hypot(v.x,v.y);};
 for(Scene id:{Scene::Hair,Scene::Rest,Scene::Scroll}){
   for(double stop:{.49,.83,1.16,2.28,3.1,10.}){
     ScenePlayer player;player.begin(id);
     Pt last[2]{},axis[2]{},lastTip[2]{};
     bool cut=false;
     int n=0;
     while(player.active()){
       if(!cut&&player.frame.t>=stop){player.cancel();cut=true;}
       const Pose p=player.tick(dt,base);
       const auto& s=player.frame;
       if(!s.visible()){assert(p==base);break;}
       rig.evaluate(p,true);
       const Pt resting=at(57,17);
       const Pt leftShoulder=at(2,5*23+7),rightShoulder=at(2,5*23+15);
       const Pt belt=at(2,16*23+11);
       stage.prepare(rig,s,p);
       if(s.contact>.99){
         assert(len(belt-at(2,16*23+11))<.1);
         if(oneHand(id)){
           assert(leftShoulder.y-at(2,5*23+7).y>6.);
           assert(leftShoulder.y-at(2,5*23+7).y>rightShoulder.y-at(2,5*23+15).y);
         }
       }
       assert(!player.tour && !s.desk);
       if(oneHand(id)){
         assert(p[FoldL]==0 && len(at(57,17)-resting)<.01);
         for(int i:{42,49})assert(!rig.stream[rig.shapes[i].firstVertex].alpha);
       }
       for(int i:{0,1}){
         if(oneHand(id)&&i)continue;
         const Pt wrist=at(56+i,17),elbow=at(37+i,126);
         const Pt dir=at(56+i,10)-at(56+i,24);
         assert(len(elbow-at(3+i,27))<26 && len(wrist-elbow)<174 && len(elbow-at(3+i,126))<219);
         if(n){
           assert(len(wrist-last[i])<17.5*60*dt);
           const Pt d=dir.turn(-atan2(axis[i].y,axis[i].x));
           assert(std::abs(atan2(d.y,d.x))<.15*60*dt);
         }
         last[i]=wrist;axis[i]=dir;
         if(id!=Scene::Scroll&&p[i?FoldL:FoldR]>17){
           Pt origin,tip;
           const Tile tile=id==Scene::Hair?Tile::Sweep:Tile::Cheek;
           const Pt finger=id==Scene::Hair?Pt{9,-74}:Pt{-5,-70};
           assert(locate(stage,Stage::Held,tile,origin,{0,0},i));
           assert(locate(stage,Stage::Held,tile,tip,finger,i));
           assert(len(origin-wrist)<.05 && len(tip-wrist)>59 && len(tip-wrist)<79);
           if(lastTip[i].y)assert(len(lastTip[i]-tip)<24.*60*dt);
           lastTip[i]=tip;
         }
         if(s.contact>.999&&id==Scene::Scroll){
           Pt phone,grasp;
           assert(locate(stage,Stage::Held,Tile::Phone,phone));
           assert(locate(stage,Stage::Held,Tile::PhoneHold,grasp,{},i));
           assert(len(grasp-at(48+i,62))<.08 && len(grasp-phone)<82);
           Pt thumb,knuckle;
           assert(locate(stage,Stage::Held,Tile::ScrollThumb,thumb,{},i));
           assert(locate(stage,Stage::Held,Tile::PhoneHold,knuckle,{-10,-6},i));
           assert(len(thumb-knuckle)<5);
         }
       }
       const auto& held=stage.fx[Stage::Held];
       for(auto& v:held)assert(screen(v).x>0&&screen(v).x<880);
       for(size_t j=0;j<held.size();j+=3){
         // The finger bends must preserve winding within each skin.
         const auto& a=held[j];const auto& b=held[j+1];const auto& c=held[j+2];
         const double area=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
         assert(std::abs(area)>1e-9);
         if(id!=Scene::Scroll){
           // The first mesh may reach across the vertical centreline.
           const bool mirrored=!oneHand(id)&&j>=held.size()/2;
           assert((mirrored?-area:area)>0);
         }else{
           const auto& hand=cuts[int(Tile::PhoneHold)];
           if(a.u>=hand.u-1e-6 && a.u<=hand.u+hand.du+1e-6 &&
              a.v>=hand.v-1e-6 && a.v<=hand.v+hand.dv+1e-6)
             assert((a.x<0?area:-area)>0);
         }
       }
       // No message bubble or text from the separate phone scene.
       assert(stage.fx[Stage::Front].empty());
       n++;
     }
     assert(n>fps && n<=durations[int(id)]*fps+1);
   }
 }
}
int main(){
 static_assert(int(Scene::None)-int(Scene::Hair)==3);
 static_assert(sceneCount==9&&int(Scene::Football)==int(Scene::Ring)+1&&int(Scene::Book)==int(Scene::Football)+1);
 for(bool reduced:{false,true}){
   ActionPlayer player;
   Scene last=Scene::None;
   std::array<int,int(Scene::None)+1> count{};
   for(int i=0;i<600;i++){
     player.play(i%2?Action::Ponder:Action::AdjustGlasses);
     auto pick=daily::alternate(player,last,reduced);
     assert(pick>=Scene::Polish);
     if(everyday(pick))assert(!reduced && pick!=last);
     count[int(pick)]++;
     if(pick!=Scene::None)last=pick;
   }
   for(int i=int(Scene::Polish);i<=int(Scene::None);i++)
     assert((count[i]>0)==(!reduced||!everyday(Scene(i))));
 }
 static_assert(tourSeconds>70.999&&tourSeconds<71.001);
 Stage stage;
 Rig rig("Nailv/Nailv.moc3");
 assert(rig.shapes.size()==58);
 Animator a;
 a.step(.04,.91,-.53,true);
 auto base=a.pose;
 int total=0,cancels=0;
 for(int fps:{30,60,120}){
  for(Scene gesture:{Scene::Book,Scene::Reply}){
   for(int interrupt:{-1,fps/4,fps,2*fps,3*fps}){
    ScenePlayer cue;cue.deskCue(gesture);
    assert(cue.frame.desk&&!cue.tour&&cue.frame.duration<=4);
    int count=0;
    Pose pose=base;
    while(cue.active()){
     count++;
     assert(cue.frame.id==gesture&&cue.frame.desk&&count<=fps*4+1);
     if(count==interrupt){cue.cancel();assert(cue.tick(0,base)==pose);}
     pose=cue.tick(1./fps,base);
     for(auto v:pose)assert(std::isfinite(v));
     if(cue.frame.visible()){rig.evaluate(pose,true);stage.prepare(rig,cue.frame,pose);}
    }
    assert(pose==base);
   }
  }
  checkCheer(rig,stage,base,fps);
  checkDaily(rig,stage,base,fps);
  verifyContacts(rig,stage,base,fps);
  ScenePlayer tour;
  tour.begin(Scene::Rain,true);
  double dt=1./fps;
  for(Scene gesture:{Scene::Polish,Scene::Fireworks})checkElbows(rig,stage,base,gesture,dt);
  int count[sceneCount]={},last=-1;
  for(int i=0;tour.active();i++){
   int k=int(tour.frame.id);count[k]++;
   assert(k==last||k==last+1);last=k;
   Pose p=tour.tick(dt,base);
   assert(tour.tick(0,base)==p);
   if(tour.frame.id>=Scene::Ring&&tour.frame.id<=Scene::Reply&&tour.frame.visible()){
     rig.evaluate(p,true);
     stage.prepare(rig,tour.frame,p);
     props(rig,stage,tour.frame,{});
   }
   for(auto v:p)assert(std::isfinite(v));
   assert(p[AngleZ]*p[BodyX]<=1e-5&&p[RightOpen]>=0&&p[RightOpen]<=1&&p[LeftOpen]>=0&&p[LeftOpen]<=1);
   assert(i<=tourSeconds*fps+2);
  }
  for(int i=0;i<sceneCount;i++)assert(abs(count[i]-int(round(fps*durations[i])))<=1);
 }
 for(int i=0;i<int(Scene::None);i++){
  ScenePlayer player;player.begin(Scene(i));
  std::array<double,58> wrong{};
  std::array<int,58> sign{};
  std::array<Pt,58> before{},delta{};
  double worst=0,jolt=0;
  int worstTime=0,worstMesh=0;
  for(int f=0;player.active();f++){
   auto p=player.tick(f?1./60:0,base);
   if(f%3==0&&player.active()){
    auto stop=player;stop.cancel();
    assert(p==stop.tick(0,base));
    Pose q;
    for(int z=0;z<85;z++)q=stop.tick(1./60,base);
    assert(!stop.active()&&q==base);cancels++;
   }
   rig.evaluate(p,true);
   if(player.frame.visible()){
     // Back, edge and palm overlap as the support hand rolls. Their
     // relative spacing must survive the staged wrist transform.
     auto spacing=[&](int mesh){
       auto offset=screen(rig.stream[rig.shapes[mesh].firstVertex+rig.shapes[mesh].n/2])
                  -screen(rig.stream[rig.shapes[49].firstVertex+62]);
       return std::hypot(offset.x,offset.y);
     };
     const auto back=spacing(54),edge=spacing(55);
     const int rim=rig.shapes[22].firstVertex;
     const Pt face=(screen(rig.stream[rim+73])+screen(rig.stream[rim+94]))*.5;
     stage.prepare(rig,player.frame,p);
     props(rig,stage,player.frame,face);
     if(player.frame.id==Scene::Garden){
       assert(std::abs(spacing(54)-back*player.frame.zoom)<.03);
       assert(std::abs(spacing(55)-edge*player.frame.zoom)<.03);
       checkCan(rig,stage,player.frame.contact);
     }
     for(auto &group:stage.fx)for(auto& v:group){
       assert(std::isfinite(v.x+v.y+v.alpha)&&v.u>=0&&v.v>=0&&v.u<1&&v.v<1&&v.alpha>0&&v.alpha<=1);
     }
     for(int j:{44,45})assert(!rig.stream[rig.shapes[j].firstVertex].alpha);
     if(player.frame.contact>.9999){
       auto hand=[&](int j){return screen(rig.stream[rig.shapes[j].firstVertex+62]);};
       auto check=[&](int j,Pt q){auto d=hand(j)-q;assert(std::hypot(d.x,d.y)<.04);};
       auto t=player.frame.t;
       if(i==0){check(50,parasol(t));checkUmbrella(rig,stage,t,hand(50));}
       if(i==1)check(50,watering(t));
       if(i==2){check(48,keyboard(t));check(49,player.frame.mouseHand());}
       if(i==3){auto mouth=screen(rig.stream[rig.shapes[24].firstVertex+17]);
         assert(hand(50).y-mouth.y>175);}
     }
   }
   for(int j:{0,1,2,5,22,37,38,56,57}){
    auto m=rig.shapes[j];
    auto pos=screen(rig.stream[m.firstVertex+m.n/2]);
    Pt diff=pos-before[j],accel=diff-delta[j];
    if(f)worst=std::max(worst,std::hypot(diff.x,diff.y));
    if(f>1&&std::hypot(accel.x,accel.y)>jolt){
      jolt=std::hypot(accel.x,accel.y);worstTime=f;worstMesh=j;
    }
    before[j]=pos;delta[j]=diff;
   }
   size_t m=0;
   for(size_t k=0;k<rig.triangles.size();k+=3){
     auto j=rig.triangles[k];
     while(m+1<rig.shapes.size() && j>=rig.shapes[m+1].firstVertex)m++;
     auto v=rig.stream[j],b=rig.stream[rig.triangles[k+1]],c=rig.stream[rig.triangles[k+2]];
     if((m<37&&m!=3&&m!=4)||v.alpha<.001)continue;
     float det=(b.x-v.x)*(c.y-v.y)-(b.y-v.y)*(c.x-v.x);
     if(!sign[m])sign[m]=det>0?1:-1;
     if(det*sign[m]<1e-10)wrong[m]++;
   }
   total++;
  }
  std::cout<<i<<" speed="<<worst<<" accel="<<jolt<<" at frame "<<worstTime<<" mesh "<<worstMesh;
  for(int m=0;m<58;m++)if(wrong[m])std::cout<<" flips "<<m<<":"<<wrong[m];
  std::cout<<std::endl;
  assert(worst<17&&jolt<4);
  for(auto n:wrong)assert(!n);
 }
 std::cout<<"PASS scenes, prop gestures and 3 new daily gestures at 30/60/120 Hz, "<<total<<" poses, "<<cancels<<" cancellations, elbow angles, wish on liftoff, umbrella grip and arm length, mouse contact and release, inward fists and layer order\n";
}
