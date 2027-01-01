#pragma once
#include "Clavicle.hpp"
#include "StageAtlas.hpp"

namespace tea {
// Project the palm and the two finger segments from the moving wrist.
// The wave, pointing hand and brush share the same projection. The
// resting cheek still uses its apparent forearm length.
struct HandView {
 // Match the change in the handset grip. The original art for each
 // gesture has its own scale, projection and point of contact.
 static constexpr double phoneSize=1.16;
 static constexpr double handSize=phoneSize/1.065;
 static constexpr double sleeveWidth=1.075;
 double tilt=0,depth=0,aperture=0;
 bool portrait=false;
 // Same portrait scale as the outstretched arm in the other 880 px rig.
 static constexpr double focal=565.;
 static double nearScale(double z){return focal/(focal-z);}
 static Pt eyeRay(Pt wrist,double zoom){
   return (Pt{440,720}-wrist)*(1./(zoom*focal));
 }
 double knitScale(double fraction=1.)const{
   return portrait?nearScale(depth*fraction):scale(depth*fraction);
 }
 // Cuff coordinates in the forearm frame. The cotton, the palm mask
 // and the moving fold all need the same projected near edge.
 double cuffScale()const{return knitScale()*(.83+.155*aperture);}
 double mouth()const{return .07+.74*aperture;}
 double rimOffset()const{return -6.5*(1.-aperture)-4.*span(aperture,.02,.20,.21,.48);}
 double nearWall(double x,double y)const{
   const double arc=std::sqrt(std::max(0.,1.-x*x/(26.*26.)));
   return rimOffset()+(21.*arc-1.)*mouth()+y*(1.28-.89*aperture);
 }
 double cut(double x)const{
   const double k=cuffScale();
   return blend(1.,k*nearWall(x/(k*sleeveWidth),4.),ease(.14,.24,aperture));
 }
 static HandView from(const SceneFrame& s,Pt forearm,Rig::ArmDepth z){
   if(s.id==Scene::Hair){
     // The wrist turns after the forearm, then opens towards the brow.
     const double t=std::clamp((s.contact-.064)/.277,0.,1.);
     const double roll=t*t*(3.-2.*t)*ease(.88,.41,s.contact);
     const double length=std::hypot(forearm.x,forearm.y)/s.zoom;
     const double tilt=roll*std::atan2(z.forearm,length);
     return {tilt,z.wrist,span(s.contact,.16,.37,.48,.734),true};
   }
   const double apparent=std::hypot(forearm.x,forearm.y)/s.zoom;
   if(z.forearm>0.){
     // At the end of a wave the palm faces us, but the cuff no longer
     // does. Compute its opening from the arm, not the palm's rotation.
     const double opening=ease(0.,68.,z.wrist);
     return {opening*std::atan2(z.forearm,apparent),z.wrist,.76*opening,true};
   }
   if(s.id!=Scene::Rest)return {};
   const double roll=span(s.contact,.136,.325,.437,.832);
   if(!roll)return {};
   const double arm=174.;
   const double reach=std::sqrt(std::max(0.,arm*arm-apparent*apparent));
   return {roll*std::atan2(reach,apparent),roll*reach};
 }
 static double scale(double z){return 2600./(2600.-z);}
 Pt project(Pt local,double curl=0.)const{
   if(!depth)return local;
   const double h=-local.y;
   const double palm=std::min(h,30.),first=std::clamp(h-30.,0.,19.),end=std::max(0.,h-49.);
   // The last joint turns back towards the fringe. The pads retain
   // their rounded ends even when the knuckles overlap in projection.
   const double a=(portrait?.93:.81)*tilt,b=tilt*(.82+.045*curl),c=tilt*(.28+.14*curl);
   const double forward=palm*std::sin(a)+first*std::sin(b)+end*std::sin(c);
   const double along=palm*std::cos(a)+first*std::cos(b)+end*std::cos(c);
   if(portrait){
     const double size=nearScale(depth+.42*forward);
     // Foreshorten the phalanges before increasing palm width. Do not
     // lengthen the finger again as it reaches the bubble.
     return Pt{local.x*(1.-.10*aperture),-along*(1.-.028*span(aperture,0.,.13,.31,.56))}*size;
   }
   return Pt{local.x,-along}*scale(depth+forward);
 }
};

// The tabletop is below the sleeves. Held objects pass in front of the
// head and thumb but behind the curled fingers, including the entire pole.
struct Stage {
 enum Layer { Back, Table, Held, Front, Count };
 static constexpr int split[]={0,37,44,58};
 std::array<vector<Vertex>,Count> fx;
 double alpha=1;
 void draw(Layer layer,Tile tile,Pt pivot,double scale=1,double r=0,double opacity=1,double stretch=1){
   // The hand profiles belong to the character. Keep them opaque
   // when a cancelled scene begins to fade behind her.
   const bool skin=tile==Tile::Wish0||tile==Tile::Wish1||(tile>=Tile::Point0&&tile<=Tile::RainGrip);
   if(!skin)opacity*=alpha;
   if(opacity<.002||scale<.001||std::abs(stretch)<.0001)return;
   auto& c=cuts[int(tile)];
   auto dot=[&](double u,double v){
     const auto pos=pivot+Pt{(c.x+u*c.w)*scale*stretch,(c.y+v*c.h)*scale}.turn(r);
     Vertex p{0,0,float(c.u+c.du*u),float(c.v+c.dv*v),float(std::min(1.,opacity))};
     place(p,pos);return p;
   };
   const Vertex A=dot(0,0),B=dot(1,0),C=dot(0,1),D=dot(1,1);
   auto& dst=fx[layer];dst.insert(dst.end(),{A,B,C,C,B,D});
 }
 // Subdivide a prop in its own coordinates. Hinged covers, curved
 // paper, the flexible hoop and the ribbons all keep their printed UVs.
 template<class Map> void surface(Layer layer,Tile tile,int nx,int ny,double opacity,Map position,double uEnd=1.){
   const bool hand=tile==Tile::Wish0||tile==Tile::Wish1||tile==Tile::CheerBack||
                   (tile>=Tile::RainGrip&&tile<=Tile::BrushBand)||
                   tile==Tile::SparkPalm||tile==Tile::SparkFingers||tile==Tile::ClaspThumb;
   // The lighter shares the hand's reveal even on interruption.
   if(!hand&&tile!=Tile::Lighter&&tile!=Tile::SparkKey)opacity*=alpha;
   if(opacity<.002)return;
   const auto &c=cuts[int(tile)];
   auto vertex=[&](int x,int y){
     const double u=uEnd*x/nx,v=double(y)/ny;
     Vertex p{0,0,float(c.u+c.du*u),float(c.v+c.dv*v),float(std::min(1.,opacity))};
     const double yArt=c.y+c.h*v;
     // The painted base ends in a closed line. Bury that line in
     // the wrist patch even when we see the hand almost end-on.
     if(tile==Tile::Sweep||tile==Tile::Cheek)p.edge=std::clamp(7.-yArt,-1.,1.);
     place(p,position(c.x+c.w*u,yArt));return p;
   };
   auto& out=fx[layer];
   for(int i=0;i<ny;i++){
     Vertex a=vertex(0,i),b=vertex(0,i+1);
     for(int j=1;j<=nx;j++){
       const Vertex d=vertex(j,i),e=vertex(j,i+1);
       out.insert(out.end(),{a,d,b,b,d,e});
       a=d;b=e;
     }
   }
 }

 // The cuff and palm have the same transform. Its influence at the elbow
 // diminishes along the *cloth* coordinate, independent of forearm angle.
 Pt grip(Rig& rig,const SceneFrame& s,Pt target,double angle,int side=0){
   const bool game=s.id==Scene::Game;
   double stroke[4]{};
   if(game){
     if(side)stroke[0]=.72*press(s.t,1);
     else for(auto& k:keys){
       const double u=s.t-k.time;
       // Lift the active finger, press, then spring off the cap.
       stroke[k.finger]+=beat(u,.052)-.53*beat(u+.083,.042)-.29*beat(u-.071,.048);
     }
   }
   const bool garden=s.id==Scene::Garden;
   const bool clean=s.id==Scene::Polish;
   // The index base is pinned by the prop. Close the free fingertips
   // around it, keeping the heel and thumb in the original wrist frame.
   const double contact=(clean||garden)?ease(.28,.96,s.contact):0.;
   const double load=garden?.68+.32*drip(s.t+.08):0.;
   const double pour=garden?tip(s.t):0.;
   double pressure=0.,phase=0.;
   if(clean){
     const Cleaning wipe(s.t,s.remainingTime);
     pressure=wipe.wipe;phase=wipe.phase;
   }
   const bool palm=game||side||clean||(s.id==Scene::Fireworks&&s.t>=show::launch);
   const int hand=palm?48+side:50,thumb=palm?41+side:43;
   const bool lighting=s.id==Scene::Fireworks&&!palm;
   const Pt origin=lighting?anchor(rig,56,17):anchor(rig,hand,62);
   const double q=s.contact;
   Pt center=lerp(origin,target,q);
   // Continue inwards as the grip relaxes. Returning straight to the
   // keyed flower pose here would swing the wrist back into the sparks.
   if(lighting)center.x+=46.*span(s.t,2.196,2.411,2.411,show::launch)*ease(.12,.73,s.remainingTime);
   // Share the folded arm's reach, especially when lifting the umbrella,
   // with the upper panel. The shoulder seam never moves.
   const double carry=lighting?.53:clean?.57:s.id==Scene::Fireworks?.61:.32*(1.-ease(80,133,std::hypot((center-origin).x,(center-origin).y)));
   auto follow=[&](double cloth){return carry+(1.-carry)*std::clamp((208.-cloth)/196.,0.,1.);};
   Pt inward{};
   if(lighting){
     // Guide the elbow from the moving wrist. The open flower pose
     // rolls the opposite way halfway through withdrawing the lighter.
     const double w=follow(163.);
     const Pt fore=(anchor(rig,37,126)-origin).turn(angle*q*.79*.32*w)-(center-origin)*(1.-w);
     const double lean=.285+.132*ease(1.21,1.96,s.t)-.17*ease(show::ignition,2.38,s.t);
     inward.x=(-fore.y*std::tan(lean)-fore.x)*ease(.06,.62,q);
   }
   // The hand turns from the back through a narrow edge to the palm.
   // All three views must follow one wrist during their crossfade.
   const int back=52+2*side;
   for(int mesh:{3+side,37+side,39+side,56+side,thumb,hand,back,back+1}){
     if(!game&&!garden&&!clean&&s.id!=Scene::Fireworks&&(mesh==back||mesh==back+1))continue;
     auto& m=rig.shapes[mesh];
     for(int j=0;j<m.n;j++){
       Vertex& v=rig.stream[m.firstVertex+j];
       const bool sleeve=mesh==37+side||mesh==39+side;
       double cloth=mesh==37+side?-24+17*(j/11):78+17*(j/11);
       const double w=sleeve?follow(cloth):1.;
       auto local=screen(v)-origin;
       if(mesh==3+side){place(v,screen(v)+((center-origin)*carry+inward)*ease(12,3,j/11));continue;}
       // A load turns the opening of the bell sleeve with the knit cuff.
       // Relax the roll towards the elbow to keep the seam on the upper arm.
       double roll=1.;
       if(garden){
         if(sleeve)roll=ease(199,8,cloth);
       }else if(sleeve||mesh==56+side)roll=(game?.35:.79)*(sleeve?.32*w:1.);
       double twist=angle*q*roll;
       Pt d=local.turn(twist);
       if(lighting&&sleeve)d=d+inward*ease(0.,163.,cloth);
       if(game&&mesh==hand){
         const Pt p=gripArt(j,false),root=gripArt(62,false);
         const double pad=ease(34.,63.,p.x)*ease(0.,15.,std::hypot(p.x-root.x,p.y-root.y));
         const double rows[]={-57.,-42.,-23.5,-5.};
         double depth=0.;
         for(int k=0;k<4;k++)depth+=stroke[k]*beat(p.y-rows[k],10.);
         const double force=pad*q*depth;
         d.x+=(side?-1.:1.)*1.85*force;
         d.y+=6.7*force-1.5*pad*q;
       }
       if(contact&&mesh==hand&&palm){
         const Pt p=gripArt(j,false),root=gripArt(62,false);
         const double pad=ease(22.,70.,p.x)*ease(0.,19.,std::hypot(p.x-root.x,p.y-root.y));
         const double u=p.y-root.y;
         const double outer=ease(3.,40.,u),distal=ease(47.,83.,p.x);
         Pt bend;
         if(garden){
           // The index hooks over the rim while the three lower pads
           // curl upwards under the vessel as the can empties.
           bend=Pt{-4.3+6.1*outer,-(.21*u+2.6*outer)*load}.turn(pour);
         }else if(!side){
           // Pinch the hinge rather than spreading four fingers on glass.
           bend=Pt{-5.8*distal-5.1*outer,-.265*u-2.7*outer}*(1.-.09*pressure*cos(phase));
         }else{
           // The pad leading each circular wipe flattens first.
           const double drag=pressure*sin(phase-.56*outer);
           bend={4.4*distal+3.6*outer+pressure*(2.7*cos(phase)-3.),-.21*u+3.2*drag};
         }
         d=d+bend*(pad*contact*s.zoom);
       }
       place(v,origin+d+(center-origin)*w);
     }
   }
   return center;
 }
 // The back of the handset faces the viewer. Holding the device, typing
 // and scrolling share the same palm proportions at the character scale.
 static double phoneScale(const SceneFrame& s){return HandView::phoneSize*s.zoom;}
 static Pt phoneHeel(double sign,double touch){
   return {sign*(35.-3.*touch),41.+2.5*touch};
 }
 static double phoneTap(const SceneFrame& s,int i){
   if(s.id==Scene::Scroll)return daily::swipe(s.t,i);
   const double t=s.t;
   if(s.desk)return i?beat(t-1.57,.134)+.67*beat(t-2.07,.135):
                       .74*beat(t-1.32,.12)+beat(t-1.82,.12);
   return i?beat(t-1.96,.125)+.84*beat(t-2.43,.123):
            .72*beat(t-1.72,.12)+beat(t-2.2,.128)+.88*beat(t-2.71,.105);
 }
 // Use one transform for each half of the sleeve. Set the elbow
 // below the shoulder, with a little lateral room for a folded forearm.
 Pt pairGrip(Rig& rig,const SceneFrame& s,Pt target,double turn,int side){
   auto at=[&](int id,int j){return anchor(rig,id,j);};
   const double z=s.zoom,q=s.contact,sign=side?1.:-1.;
   const Pt shoulder=at(3+side,126),seam=at(3+side,27),elbow=at(37+side,126);
   const bool umbrella=s.id==Scene::Rain;
   const bool book=s.id==Scene::Book;
   const bool scroll=s.id==Scene::Scroll;
   const bool phone=scroll||s.id==Scene::Reply;
   const double seat=scroll?ease(.04,.68,q):0.;
   const double load=book?ease(.23,.68,q):0.;
   const Pt socketAt=(scroll||book)?lerp(shoulder,socket(rig,side),book?load:seat):shoulder;
   const int hand=umbrella?50:48+side,thumb=umbrella?43:41+side;
   // Settle the fingers over the object before lifting its weight.
   const bool carrying=s.id==Scene::Ring||book||phone;
   const double reach=carrying?blend(q,1.,ease(.09,.72,q)):q;
   const Pt wrist=at(56+side,17),palm=at(hand,62);
   Pt grasp=lerp(palm,target,reach);
   double twist=q*turn;
   Pt cuff=grasp+(wrist-palm).turn(twist);
   if(book){
     // The fingers stay on the cover. Project the wrist outside its
     // edge, then below the knuckles as the book rises towards the face.
     const Pt handFromShoulder=(grasp-socketAt)*(1./z);
     const double high=ease(92.,-54.,handFromShoulder.y);
     const double spread=ease(-5.,50.,sign*handFromShoulder.x);
     const Pt offset=Pt{sign*(42.-10.*high-8.*spread),48.+22.*high}.turn(turn);
     cuff=lerp(cuff,grasp+offset*(HandView::handSize*z),load);
   }
   if(s.id==Scene::Ring){
     const double press=act::squeeze(s.t),sit=act::sit(s.t);
     const Pt heel=Pt{sign*(28.+7.*press),59.-5.*press-13.*sit}*HandView::handSize;
     cuff=lerp(cuff,grasp+heel.turn(turn-sign*(.72+.15*sit-.08*press))*z,ease(.15,.74,q));
   }
   if(phone){
     // The palm heel sits outboard of the fingertips. Only the thumb
     // travels the full stroke; the metacarpals yield a few pixels.
     const double touch=phoneTap(s,side);
     const Pt heel=phoneHeel(sign,touch);
     cuff=lerp(cuff,grasp+heel.turn(turn-sign*.51)*phoneScale(s),ease(.12,.72,q));
   }
   const Pt fore=elbow-wrist;
   Pt joint;
   double roll;
   if(umbrella){
     // Rotate the folded forearm about the elbow rather than passing
     // the wrist through it when the hand turns from down to up.
     const Pt held=target+Umbrella::wrist.turn(turn)*(z*HandView::handSize);
     const double take=ease(1.92,3.32,s.t);
     const Pt goal=shoulder+Pt{-44.-23.*take,158.+2.*take-23.*liftUmbrella(s.t)}*z;
     joint=lerp(elbow,goal,q);
     auto angle=[](Pt v){return M_PI*.5+atan2(v.y,v.x);};
     auto length=[](Pt v){return std::hypot(v.x,v.y);};
     const double start=angle(wrist-elbow);
     // As the set fades the shoulder is returning to its full size.
     // Let go of the angle before the old grip drops below the elbow.
     const Pt delta=held-goal;
     const Pt folded={delta.x,std::min(delta.y,-32.*z)};
     const double steering=ease(.14,.76,q);
     const double bend=blend(start,blend(.16,angle(folded),steering),q);
     roll=bend-start;
     // Come forward alongside the open bay. When the wrist turns
     // towards the viewer its projected arc stays clear of the chest.
     const double reach=blend(length(fore),blend(89.*z,length(folded),steering),q);
     const double forward=span(q,.06,.36,.52,.93)*sin(bend)*ease(1.9,1.65,s.t);
     cuff=joint+Pt{0,-reach*(1.-.49*forward*forward)}.turn(bend);
     const double natural=angle(palm-wrist);
     const double guide=blend(natural,bend,ease(.005,.38,q));
     const double knuckles=blend(guide,angle(target-held),ease(.54,1.,q));
     twist=knuckles-natural;
     grasp=cuff+Pt{0,-blend(length(palm-wrist),length(held-target),q)}.turn(knuckles);
   }else{
     const double low=ease(-20,182,(cuff.y-shoulder.y)/z);
     const Pt goal=socketAt+Pt{sign*(33+31*low),150+52*low}*z;
     const double mix=ease(0.,.75,q);
     Pt aim=lerp(elbow,goal,mix)-cuff;
     // As the forearm points at the viewer, the elbow must go round the
     // wrist, never through it. Use the same continuous angle on return.
     const double y=aim.y/z,x=sign*aim.x/z;
     const double clearance=60.-std::hypot(y,23.);
     const double offset=.5*(clearance-x+std::hypot(clearance-x,12.));
     aim.x+=sign*z*offset*ease(0.,.29,q);
     if(book){
       // Follow each cover with its elbow. Keep room below the wrist
       // while the forearm points at us, within the upper arm's reach.
       // Round both limits so turning a page cannot snap the sleeve.
       const Pt local=(cuff-socketAt)*(1./z);
       auto slack=[](double d){return .5*(d+std::hypot(d,16.));};
       const double hold=ease(.41,.88,q);
       // Let the elbow trail the turning page while the wrist
       // follows the outer edge. The other hand supports the spine.
       const double turnPage=side?0.:hold*act::leafLift(s.t-.09);
       const double support=blend(42.,49.,hold);
       const double out=support+slack(sign*local.x+blend(31.,43.,hold)+9.*turnPage-support);
       const double outside=out-slack(out-blend(116.,121.,hold));
       const double limit=std::sqrt(241.*241.-outside*outside);
       const double drop=154.+slack(local.y+blend(61.,103.,hold)+8.*turnPage-154.);
       const Pt supported{sign*outside,drop-slack(drop-limit)};
       aim=lerp(aim,(supported-local)*z,load);
     }
     if(s.id==Scene::Ring){
       // Allow the elbows to move inwards with the push, and settle
       // towards the thighs when the ring tips away from the viewer.
       const double press=act::squeeze(s.t-.052);
       const Pt local=(cuff-socketAt)*(1./z);
       const double out=74.+.27*sign*local.x-12.*press;
       const double limit=std::sqrt(238.*238.-out*out);
       const double y=188.+.34*(local.y-100.)+9.*press;
       aim=lerp(aim,(Pt{sign*out,.5*(y+limit-std::hypot(y-limit,18.))}-local)*z,ease(.2,.80,q));
     }
     if(phone){
       // Make room for the larger palm by opening the elbow slightly.
       // The projected forearm shortens as it turns towards the viewer.
       const Pt local=(cuff-socketAt)*(1./z);
       const double out=45.+27.*std::tanh((sign*local.x+19.)/37.);
       const double limit=std::sqrt((scroll?216.*216.:239.*239.)-out*out);
       const double drop=local.y+74.;
       const double high=156.+.5*(drop-156.+std::hypot(drop-156.,15.));
       const double y=.5*(high+limit-std::hypot(high-limit,14.));
       aim=lerp(aim,(Pt{sign*out,y}-local)*z,ease(.18,.77,q));
     }
     if(s.id==Scene::Football){
       // The forearm can shorten in projection while it swings past
       // the camera. At full extension let the elbow follow the wrist.
       const double length=std::hypot(aim.x,aim.y)/z;
       if(length>138.){
         const double projected=138.+27.*std::tanh((length-138.)/27.);
         aim=aim*blend(1.,projected/length,ease(.04,.64,q));
       }
     }
     roll=sign*(atan2(aim.y,sign*aim.x)-atan2(fore.y,sign*fore.x));
     joint=cuff+aim;
   }
   const Pt aim=joint-cuff;
   // When holding the phone the upper sleeve tucks behind the folded
   // elbow. Keep its rear seam inside the silhouette of the forearm.
   const Pt join=joint+lerp((seam-elbow).turn(.38*roll),(socketAt-joint)*.055,seat);
   auto map=[](Pt d,Pt from,Pt to){
     return d+(to-from)*((d.x*from.x+d.y*from.y)/std::max(1.,from.x*from.x+from.y*from.y));
   };
   for(int id:{3+side,37+side,39+side,thumb,hand,52+2*side,53+2*side,56+side}){
     auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++){
       auto &v=rig.stream[m.firstVertex+k];const Pt pt=screen(v);
       if(id==3+side){
         Pt d=pt-shoulder;
         const Pt arm=seam-shoulder;
         if(scroll){
           const double along=(d.x*arm.x+d.y*arm.y)/std::max(1.,arm.x*arm.x+arm.y*arm.y);
           d=d-(d-arm*along)*(.19*seat*ease(.1,.8,along));
         }
         place(v,socketAt+map(d,arm,join-socketAt));
       }
       else if(id==37+side||id==39+side){
         Pt d=pt-wrist;
         if(scroll)d=d-(d-fore*((d.x*fore.x+d.y*fore.y)/(fore.x*fore.x+fore.y*fore.y)))*(.13*seat);
         place(v,cuff+map(d,fore,aim.turn(-roll)).turn(roll));
       }
       else if(id==56+side)place(v,cuff+(pt-wrist).turn(.76*roll+.24*twist)*(1.-.14*seat));
       else place(v,grasp+(pt-palm).turn(twist));
     }
   }
   return grasp;
 }
 void rain(Rig& rig,const SceneFrame& s){
   const double t=s.t,shop=1-ease(2.62,3.48,t);
   const Umbrella u(t,parasol(t));
   const double q=s.contact,z=s.zoom;
   const Pt palm=pairGrip(rig,s,u.grip,u.handAngle,0);
   const double opacity=blend(1.,ease(.836,.998,q),ease(1.88,1.95,t))*ease(.64,.97,s.remainingTime);
   // Use the same back of the hand from the first touch through
   // release. The thumb is behind the shaft; all four fingers curl
   // around its near side. Keep the wrist seated inside the cuff.
   const bool palmOut=rig.fold[0]>=palmStart;
   const double curl=ease(.829,1.,q)*ease(1.65,1.88,t);
   const double spread=ease(.42,.882,q);
   const Pt base=anchor(rig,56,17)-palm;
   const double r=atan2(-base.x,base.y)-atan2(-Umbrella::wrist.x,Umbrella::wrist.y);
   // During the turn the hand first presents its narrow edge.
   // Project the width about the cuff, keeping that seam stationary.
   const double cant=atan2(-Umbrella::wrist.x,Umbrella::wrist.y);
   const double size=z*HandView::handSize;
   const Pt root=base.turn(-r)*(1./size);
   auto hand=[&](Pt p){
     Pt d=(p-root).turn(-cant);
     d.x=blend(.74,1.,spread)*d.x;
     d.y=blend(.82,1.,spread)*d.y;
     return palm+(root+d.turn(cant)).turn(r)*size;
   };
   if(palmOut)hideHand(rig,0,50);
   const double weather=1-ease(5.43,6.12,t);
   draw(Back,Tile::Market,{437,1474+53*(1-shop)},1-.05*(1-shop),0,shop);
   draw(Back,Tile::Pool,{440,1471},.98,0,.97);
   draw(Back,Tile::Shadow,{440+s.dx,1499},.59,0,.74);
   draw(Table,Tile::Rack,Umbrella::rack,Umbrella::rackScale,0,shop);
   for(int i=0;i<33;i++){
    double x=47+std::fmod(127.*i+67,798.);
    const double q=std::fmod(.41+i*.2181+t*(1.04+.053*(i%8)),1.);
    double y=q*1343+73;
    x+=(.5-q)*79;
    const double outside=ease(298,393,std::abs(x-437)),above=1-ease(120,401,y);
    const double rainAlpha=weather*(.59+.41*u.open)*std::max(outside,above);
    draw(Back,Tile::Rain,{x,y},.42+.21*(i%3),.083,rainAlpha*span(q,0,.1,.85,1));
   }
   for(int i=0;i<6;i++){
    double q=std::fmod(.42*i+t*(.91+.04*i),1.);
    draw(Front,Tile::Ripple,{90+138.*i,1453.+26*(i%3)},.18+.58*q,0,span(q,.01,.13,.38,1)*.78);
   }
   draw(Table,Tile::RainThumb,hand({-6*(1.-curl),0}),size,r-.18*(1.-curl),spread);
   draw(Held,Tile::Shaft,u.grip,u.shaft,u.angle,opacity,.84/u.shaft);
   draw(Held,Tile::Folded,u.hub,u.foldLength,u.angle,opacity*(1-ease(.01,.19,u.open)),u.foldWidth/u.foldLength);
   draw(Held,Tile::Dome,u.hub,u.height,u.angle,opacity*ease(.01,.16,u.open),u.width/u.height);
   draw(Held,Tile::Ferrule,u.hub,u.foldLength,u.angle,opacity,blend(.91,1.18,u.open)/u.foldLength);
   // The fork and lip cover only the seated umbrella. Move the pole
   // in front once the tip is free, while both layers still separate.
   const auto rackLayer=u.inRack?Held:Table;
   draw(rackLayer,Tile::RackFront,Umbrella::rack,Umbrella::rackScale,0,shop);
   for(double bay:{-60.,0.,60.})for(double side:{-1.,1.}){
     const Pt hinge=Umbrella::rack+Pt{bay+side*23.,-214.}*Umbrella::rackScale;
     const double release=bay>0?span(t,1.98,2.20,2.26,2.52):0.;
     draw(rackLayer,Tile::RackClip,hinge,Umbrella::rackScale,0,shop,-side*blend(.78,.12,release));
   }
   draw(Held,Tile::Hook,u.grip,u.handle,u.angle,opacity,.81/u.handle);
   draw(Held,Tile::Crook,u.grip,u.handle,u.angle,opacity,.81/u.handle);
   if(palmOut){
     const Pt slack=root-Umbrella::wrist;
     const Pt wrist=palm+base;
     const PalmRoll project(rig,0,hand({6,-36})-wrist,.69,.232);
     surface(Held,Tile::RainGrip,12,15,1.,[&](double x,double y){
       const double tip=ease(-19,26,x);
       const double open=spread*(1.-curl)*tip;
       const Pt local=Pt{x+11*open,y+(y*.15-3.)*open}+slack*ease(7.,49.,y);
       return project(hand(local)-wrist);
     });
   }
   for(int i=0;i<4;i++){
     const double q=fmod(t*1.51+i*.427,1.),when=t-q/1.51;
     const Umbrella from(when,parasol(when));
     draw(Front,Tile::Drop,from.tip(i)+Pt{0,340*q*q},.66,0,
          weather*opacity*ease(.94,1,from.open)*span(q,0,.13,.5,.94));
   }
   draw(Front,Tile::Flash,u.hub+Pt{217,83}.turn(u.angle),.66+.34*u.open,0,opacity*beat(t-3.67,.288));
 }
 void garden(Rig& rig,const SceneFrame& s){
   const double t=s.t,angle=tip(t);
   draw(Back,Tile::Conservatory,{441,1459},.978);
   draw(Back,Tile::Bush,{145,1473},.77,.06);
   draw(Back,Tile::Shadow,{428,1496},.94);
   for(int i=0;i<14;i++){
    double q=std::fmod(t*.241+.278*i,1.);
    draw(Back,Tile::Glow,{101.+i*52+sin(5*q+2*i)*38,1220.-981*q},.23+.11*(i%3),0,.9*span(q,0,.15,.67,1));
   }
   // Roll in under the handle. The other hand approaches from below the
   // spout on a shallow arc, then stays fixed to the can as it tips.
   const double reach=1.-s.contact;
   const double lift=drip(t+.08);
   const Pt palm=grip(rig,s,watering(t),angle*.70-.258-1.1*reach-.11*lift);
   const WateringCan can{palm,angle};
   grip(rig,s,can.support()+Pt{0,191*reach},.190+.79*angle-.046*lift,1);
   // Load the lower hand before tipping. The handle elbow rises,
   // the supporting elbow settles under the spout. Keep both wrists
   // on the can and distribute each change over both sleeve panels.
   const double weight=ease(.58,.99,s.contact);
   for(int i:{0,1})if(weight){
     const Pt step=(i?Pt{7.-10.*lift,36.+11.*lift}:Pt{8.+20.*lift,-6.-29.*lift})*weight;
     const Pt elbow=anchor(rig,37+i,126);
     for(int m:{3+i,37+i,39+i}){
       const bool upper=m==3+i;
       const Pt pivot=upper?anchor(rig,3+i,126):anchor(rig,56+i,17);
       const Pt axis=(upper?anchor(rig,3+i,27):elbow)-pivot;
       const double length2=std::max(1.,axis.x*axis.x+axis.y*axis.y);
       const auto& panel=rig.shapes[m];
       for(int j=0;j<panel.n;j++){
         auto& v=rig.stream[panel.firstVertex+j];
         const Pt local=screen(v)-pivot;
         place(v,screen(v)+step*((local.x*axis.x+local.y*axis.y)/length2));
       }
     }
   }
   draw(Held,Tile::Can,can.at({0,0}),can.scale,angle,s.canOpacity);
   double open=ease(3.35,4.89,t);
   const double nod=.072*wave(t,.64)*drip(t-.45)+.15*beat(t-4.43,.185)-.076*beat(t-4.77,.18);
   draw(Front,Tile::Pot,{693,1481});
   const Pt stem{692,1347};
   draw(Front,Tile::LilyBud,stem,.96,nod,1-ease(.28,.8,open));
   draw(Front,Tile::Lily,stem,.8+.2*open+.061*beat(t-4.57,.19),nod,ease(0,.66,open));
   for(int lane=-1;lane<=1;lane++)for(int i=0;i<9;i++){
     const double u=std::fmod(2.46*t+i/9.+lane*.034+1,1.);
     const double at=t-u/2.46;
     // A bead leaves the rose at its position at launch, not the current pose.
     const auto source=WateringCan{watering(at),tip(at)}.nozzle(lane);
     const double flow=ease(.266,.427,tip(at))*ease(.56,.75,s.remainingTime+u/2.46);
     const double x=source.x+(61+lane*19)*u;
     const double y=source.y+52*u+(1325-source.y-52)*u*u;
     draw(Front,Tile::Drop,{x,y},.51+.095*lane,-.38+.27*u,flow*span(u,0,.1,.88,1));
   }
   for(int i=0;i<6;i++){
    const double u=std::fmod(t*2.22+i*.178,1.);
    draw(Front,Tile::Drop,{642+u*(i-3)*24,1315-165*u*(1.-u)},.41,0,drip(t-.42)*span(u,.05,.17,.63,1));
   }
   for(int i=0;i<3;i++){
    const double u=t-4.09-i*.227;
    draw(Front,Tile::Flash,{610.+i*89,1065.-(i%2)*40-46*u},.66+.33*beat(u-.38,.17),.22*wave(t,.62),span(u,0,.33,.69,1.27));
   }
 }
 void game(Rig& rig,const SceneFrame& s){
   double t=s.t,win=victory(t);
   draw(Back,Tile::Chair,{411,1471},.994);
   draw(Back,Tile::Shadow,{441,1487},1);
   draw(Table,Tile::Desk,deskOrigin);
   draw(Table,Tile::Keys,keysOrigin);
   draw(Table,Tile::Mouse,s.mouse);
   for(int i=0;i<2;i++){
    auto target=i?s.mouseHand():keyboard(t);
    grip(rig,s,target,i?-.408:.393,i);
    if(i)draw(Table,Tile::Glow,target,.83,0,.46*press(t,i)*s.contact);
    else for(auto& k:keys){
      const double weight=s.contact*beat(t-k.time,.064);
      draw(Table,Tile::Glow,k.key(),.82,0,.46*weight);
      draw(Table,Tile::Press,k.key(),.66,0,.93*weight);
    }
   }
   draw(Front,Tile::Monitor,monitorOrigin);
   draw(Front,Tile::Cup,{99,1100},.77,-.018);
   draw(Front,Tile::Glow,{548,857},1.24,0,.13+.10*press(t,0));
   // Three cards fan out in time with the last clicks, then resolve.
   for(int i=0;i<3;i++){
     double start=2.12+i*.673,q=ease(start,start+.46,t);
     double fly=ease(4.39+i*.263,4.78+i*.26,t);
     Pt at={670.+(i-1)*63*q-11*fly,741-218*q-20*(i==1)+54*fly+6*wave(t,.65,.8*i)};
     draw(Front,Tile::Card,at,.73+.18*beat(t-start-.51,.12),.32*(i-1)*q,q*(1-fly));
   }
   draw(Front,Tile::Glow,{678,506},1.67,0,win);
   draw(Front,Tile::Medal,{686,546-48*win},.51+.45*win+.15*beat(t-5.8,.107),-.15*wave(t,1.39),win);
   for(int i=0;i<6;i++){auto dir=Pt{0,-113-21.*(i%2)}.turn(i*1.047+t*.24);
     draw(Front,Tile::Flash,Pt{683,490}+dir*win,.54,0,win*(.78+.22*wave(t,2,i)));}
 }
 void song(Rig& rig,const SceneFrame& s,const Pose& p){
   const double t=s.t;
   draw(Back,Tile::Arc,{440,1520});
   for(double i:{-1.,1.}){
    const double rot=.25*i+.076*wave(t,.32,i);
    draw(Back,Tile::Spot,{440+i*211,168},1,rot,.97);
    draw(Back,Tile::Glow,{440+i*211,168},.72+.18*voice(t));
   }
   draw(Back,Tile::Shadow,{440,1425},.71);
   // Aim the grille just below the mouth, even during a tilted long note.
   const Pt mouth=screen(rig.stream[rig.shapes[24].firstVertex+17]);
   double angle=.34+.058*wave(t-.11,.312);
   auto center=grip(rig,s,mouth+Pt{-66,205+11*wave(t,.56)-12*voice(t)},.064*wave(t,.35));
   draw(Held,Tile::Mic,center,.921,angle,ease(21,45,p[Flower]));
   for(int i=0;i<10;i++){
     double b=t-(1.31+i*.55+(i>=5?.18:0)),sg=i%2?1:-1;
     const double f=span(b,0,.24,.84,1.46);
     if(f==0)continue;
     Pt q={440+sg*(246+54*b+19*wave(b,.74)),606-214*b};
     draw(Front,Tile(int(Tile::Note0)+i%3),q,.45+.29*f,.23*sg*wave(b,.67),f);
   }
   for(int i=0;i<8;i++){
    const double q=std::fmod(.38*t+i*.407,1.);
    draw(Back,Tile::Flash,{440+(i%2?1:-1)*(240.+82*sin(i+q*1.2)),1244-911*q},.34+.40*beat(q-.58,.14),.51*q,span(q,0,.22,.7,1));
   }
 }
 // Gather both hands from the wide cup pose before they take the prop.
 // Cleaning uses its own shoulder and elbow once the arm has lifted.
 void tuck(Rig& rig,const SceneFrame& s,int side,double fold){
   const double open=ease(.03,.355,fold);
   if(open<=0.)return;
   auto at=[&](int i,int k){return screen(rig.stream[rig.shapes[i].firstVertex+k]);};
   const int upper=3+side,lower=37+side;
   const Pt shoulder=at(upper,126),join=at(upper,27);
   const Pt old=at(lower,126),cuff=at(56+side,17);
   const double sign=side?1.:-1.,z=s.zoom;
   const double low=ease(941*z,701*z,1495+s.dy-cuff.y);
   const double bend=low*ease(.18,.39,fold);
   const Pt target{440+s.dx+sign*(165-18*bend)*z,1495+s.dy-z*(657-69*bend)};
   const Pt move=(target-old)*(.90*open);
   const double free=1.-ease(.285,.94,s.contact);
   const double gather=s.id==Scene::Fireworks?17.:34.;
   const Pt handStep{sign*(-gather*z*open*free),12*z*open*free};
   const Pt from=old-cuff,to=from+move-handStep;
   const double len2=from.x*from.x+from.y*from.y;
   // A nearly end-on forearm has no stable projected angle. Resolve
   // the pull in its existing basis, with a soft limit on twist and stretch.
   const double support=len2+z*z*42*42;
   const double turn=.76*std::tanh((from.x*to.y-from.y*to.x)/(.76*support));
   const double ratio=1.+.185*std::tanh((from.x*to.x+from.y*to.y-len2)/(.185*support));
   const Pt axis=from*(1./std::sqrt(std::max(len2,1.)));
   auto forearm=[&](Pt q){
     const double along=q.x*axis.x+q.y*axis.y;
     return (q+axis*((ratio-1.)*along)).turn(turn);
   };
   const Pt shift=cuff+handStep+forearm(from)-old;
   const Pt axis2=join-shoulder;
   const double length2=axis2.x*axis2.x+axis2.y*axis2.y;
   for(int mesh:{upper,lower,39+side,56+side,41+side,48+side,52+2*side,53+2*side}){
     const auto& m=rig.shapes[mesh];
     for(int j=0;j<m.n;j++){
       auto& v=rig.stream[m.firstVertex+j];
       auto point=screen(v);
       if(mesh==upper){
         auto d=point-shoulder;
         place(v,point+shift*((d.x*axis2.x+d.y*axis2.y)/length2));
       }else{
         const bool sleeve=mesh==lower||mesh==39+side;
         const Pt local=point-cuff;
         auto part=sleeve?forearm(local):local.turn(turn*(mesh==56+side?.69:.42*free));
         place(v,cuff+handStep+part);
       }
     }
   }
 }

 // The baked push reaches the frame by lengthening the fingers. The
 // two-handed wipe inherits a much lower elbow from the cup motion.
 // Hold the visible contact, solve the wrist back from it, then lift
 // the elbow before the sleeve exceeds the forearm's projected length.
 static void glassesArm(Rig& rig,int side,const SceneFrame& s){
   const bool wipe=s.visible()&&s.id==Scene::Polish;
   const double q=rig.fold[side],open=ease(palmStart,.405,q);
   const double swing=wipe?ease(.018,.120,q):0.;
   if(!open&&!swing)return;
   const int hand=wipe?48+side:46;
   const Pt wrist=anchor(rig,56+side,17),elbow=anchor(rig,37+side,126);
   const Pt shoulder=anchor(rig,3+side,126),join=anchor(rig,3+side,27);
   // Row one of the two raised fingers pushes the lower rim. During
   // cleaning the grip point of the dorsal mesh holds the hinge or pad.
   const Pt pin=anchor(rig,hand,wipe?62:17);
   const Pt handAxis=pin-wrist;
   auto length=[](Pt p){return std::max(1.,std::hypot(p.x,p.y));};
   const double reach=length(handAxis);
   auto limit=[](double x,double max,double knee){
     return .5*(x+max-std::hypot(x-max,knee));
   };
   // Keep the old reach limit at the face. The extra breadth can
   // open across the knuckles without stretching a finger up the lens.
   const double size=blend(1.,limit(reach*HandView::handSize,wipe?70.:92.,9.)/reach,open);
   const double high=ease(754.,555.,wrist.y)*open;
   const Cleaning c(s.t,s.remainingTime);
   const double carry=c.lift*(.80+.28*c.wipe*(1.-c.across));
   const double angle=wipe?(side?.27*high+.08*carry:-.27*high-carry):0.;
   const Pt cuff=pin-handAxis.turn(angle)*size;
   const Pt from=elbow-wrist;
   const double rise=ease(wipe?749.:856.,549.,wrist.y)*open;
   Pt root,target;
   if(wipe){
     const Pt cap=side?shoulder::leftJoint(rig):shoulder::rightJoint(rig);
     // The sleeve seam is below the shoulder. Swing from the bare
     // shoulder instead and project the humerus towards the camera.
     const double face=s.contact*(1.-c.lift);
     // Let the elbow follow only part of each stroke, about 40 ms
     // behind the wrist. The larger arc transfers to the other lens.
     const double sweep=side?c.wipe*(.23-.45*c.across+.044*cos(c.phase-.48)):
                             c.wipe*(-.18+.083*c.across);
     const double yaw=blend(side?.336:.273,.43+.12*face+sweep+.18*(1.-s.contact),
                            ease(.038,.34,q));
     const double radius=193.-50.*face-(side?3.*c.wipe*(1.-sin(c.phase-.48)):0.);
     target=lerp(elbow,cap+Pt{(side?1.:-1.)*sin(yaw),cos(yaw)}*(radius*s.zoom),swing);
     root=lerp(shoulder,lerp(cap,target,.21),swing);
   }else{
     // A single finger pushing the rim keeps the original arm guide.
     root=shoulder+Pt{0.,-6.*rise};
     target=lerp(elbow,{root.x-33.,elbow.y-50.},rise);
   }
   const Pt reachArm=target-cuff;
   const double extension=length(reachArm);
   const Pt to=reachArm*blend(1.,limit(extension,forearmLength,14.)/extension,std::max(open,swing));
   const Pt joint=cuff+to;
   auto map=[](Pt v,Pt src,Pt dst){
     const double f=(v.x*src.x+v.y*src.y)/std::max(1.,src.x*src.x+src.y*src.y);
     return v+(dst-src)*f;
   };
   const double turn=atan2(from.x*to.y-from.y*to.x,from.x*to.x+from.y*to.y);
   const Pt seam=joint+(join-elbow)*(1.-.35*rise);
   // Change lengths along the joint axes. Preserve the cross-sections
   // of the sleeve, and move the thumb and the palm as one piece.
   for(int id:{3+side,37+side,39+side,56+side,hand,41+side}){
     if(!wipe&&id==41+side)continue;
     const auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++){
       auto& v=rig.stream[m.firstVertex+k];
       const Pt p=screen(v);
       if(id==3+side){
         place(v,root+map(p-shoulder,join-shoulder,seam-root));
       }else if(id==37+side||id==39+side){
         place(v,cuff+map(p-wrist,from,to));
       }else if(id==56+side){
         place(v,cuff+(p-wrist).turn(.78*turn+.22*angle));
       }else{
         // Keep the heel wide enough to seat inside the knit cuff.
         const Pt d=p-pin;
         const Pt lateral=map(d,handAxis,{});
         const double width=blend(1.,HandView::handSize,open);
         place(v,pin+(d*size+lateral*(.38*(1.-size)+width-1.)).turn(angle));
       }
     }
   }
 }

 // Rotate the hand from its gesturing view to a side view as the wrists
 // turn inward. Draw behind the existing cuff, never over the knit edge.
 void wish(Rig& rig,const SceneFrame& s,int side){
   const double q=s.contact;
   if(rig.fold[side]<palmStart)return;
   auto at=[&](int i,int j){return screen(rig.stream[rig.shapes[i].firstVertex+j]);};
   const Pt wrist=at(56+side,17);
   const Pt fingers=at(48+side,62)-wrist;
   const double inward=side?-1.:1.,z=s.zoom;
   const double heading=atan2(std::abs(fingers.x),-fingers.y);
   // The palms turn edge-on as the forearms rise. Ease the fingertips
   // onto a single contact line, then close the heels of the hands.
   const double approach=blend(heading-.445,2.96*pow(1.-q,2.27),ease(.036,.194,q));
   const double scale=z*HandView::handSize*(.68+.32*ease(.25,.93,q));
   const double room=inward*(440+s.dx-wrist.x);
   const double gap=z*7*(1.-ease(.375,.815,q));
   const double target=std::clamp((room-gap)/scale,64.,126.);
   const double touch=asin(target/std::hypot(64.,110.))-atan2(64.,110.);
   const double tilt=blend(approach,touch,ease(.25,.51,q));
   hideHand(rig,side,48+side);
   const auto tile=side?Tile::Wish1:Tile::Wish0;
   const double angle=inward*tilt;
   const PalmRoll project(rig,side,Pt{inward*51,-114}.turn(angle)*scale,.82,.251);
   surface(Held,tile,1,1,1.,[&](double x,double y){
     return project(Pt{x,y}.turn(angle)*scale);
   });
 }

 void polish(Rig& rig,const SceneFrame& s){
   const double t=s.t;
   const Cleaning c(t,s.remainingTime);
   // Track the real bridge on the original half-rim mesh. The same two
   // meshes travel with the hands and settle back onto the moving face.
   auto rim=[&](int j){return screen(rig.stream[rig.shapes[22].firstVertex+j]);};
   const Pt bridge=(rim(73)+rim(94))*.5;
   const auto axis=rim(82)-rim(64);
   const double theta=std::atan2(axis.y,axis.x);
   // Pass the frame between the hands at the top of the chest.
   // The holding hand brings each lens towards the centre in turn.
   const Pt resting{424.+c.wipe*(-55.+91.*c.across)+5.*wave(t,.52),
                    637.+29.*c.wipe+7.*wave(t,.84)+3.*c.wipe*sin(c.phase)};
   const Pt center=lerp(bridge,resting,c.lift);
   const double angle=blend(theta,.055*wave(t,.56)+.034*cos(c.phase)*c.wipe,c.lift);
   const double scale=1+.138*c.lift;
   auto onFrame=[&](Pt v){return center+v.turn(angle)*scale;};
   for(int i:{22,23}){
     auto &m=rig.shapes[i];
     for(int j=0;j<m.n;j++){
       auto &v=rig.stream[m.firstVertex+j];
       place(v,center+(screen(v)-bridge).turn(angle-theta)*scale);
     }
   }
   const double focus=ease(.14,.95,c.lift);
   for(int i:{-1,1})
     draw(Held,Tile::Lens,onFrame({80.*i,-2}),scale*.94,angle,.94*focus);
   draw(Held,Tile::NoseWire,onFrame({0,-1}),scale,angle,focus);
   // Left fingers hold a hinge. The cloth is offset from the other palm,
   // so the two sets of fingertips stay clear when crossing the bridge.
   const Pt fixed=onFrame({-141,5});
   grip(rig,s,fixed,-.35+.15*c.lift+.56*(angle-theta)*c.lift);
   const double traverse=79-151*c.across+16*cos(c.phase);
   const Pt cloth=onFrame({traverse,1+14*sin(c.phase)});
   const Pt wiping=lerp(onFrame({141,5}),cloth+Pt{36,15},c.wipe);
   const Pt palm=grip(rig,s,wiping,.32-.13*c.lift+.095*c.wipe*sin(c.phase),1);
   const double roll=angle-.115+.13*cos(c.phase-.4);
   const Pt pressed=palm-Pt{36,15};
   // The folded part stays on the lens. The free corner hangs from
   // the fold and trails each stroke, including the longer return.
   const double trail=sin(c.phase-.63)+1.8*beat(t-3.39,.29)-1.9*beat(t-4.51,.23);
   const Pt fold=pressed+Pt{-7.,17.}.turn(roll);
   surface(Held,Tile::Hem,9,14,c.wipe,[&](double x,double y){
     const double fall=ease(0.,118.,y);
     const double drift=fall*(18.*trail+4.*sin(c.phase-.015*y));
     const Pt offset{x*(.8-.08*fall)+drift,y*.86-8.*fall*cos(c.phase-.55)};
     return fold+offset.turn(roll*(1.-fall));
   });
   const auto first=fx[Held].size();
   surface(Held,Tile::Kerchief,16,16,c.wipe,[&](double x,double y){
     const double free=ease(13.,68.,std::hypot(x,y));
     const double tuck=ease(2.,64.,x)*ease(70.,14.,std::abs(y-12.));
     return pressed+Pt{.87*x+free*(3.*trail-6.*tuck),.84*y+free*(4.*sin(c.phase-.6)+.07*x)}.turn(roll);
   });
   for(size_t n=first;n<fx[Held].size();n++){
     auto& v=fx[Held][n];
     const Pt d=screen(v)-palm;
     v.shade=.23*ease(49.,15.,std::hypot(d.x+7.,d.y-8.));
   }
   for(int j=0;j<2;j++){
     double sine=beat(t-(j?4.52:3.22),.127);
     draw(Front,Tile::Flash,onFrame({j?-97.:103.,-24}),.53+.24*sine,.23*t,c.lift*sine);
   }
   double sparkle=beat(t-5.51,.127)*c.closing;
   draw(Front,Tile::Flash,onFrame({101,-22}),.44+.23*sparkle,.15, sparkle);
 }
 static double noise(int n){
   const double v=sin(n*31.133+6.31)*7981.453;
   return v-floor(v);
 }
 void ember(Pt point,double size,double strength,int tone){
   draw(Front,Tile(int(Tile::Ember0)+tone*2),point,size,0,strength);
 }
 // The streak starts at the hot tip and extends back along its velocity.
 void trail(Pt point,Pt velocity,double length,double size,double strength,int tone){
   draw(Front,Tile(int(Tile::Streak0)+tone*2),point,length/75.,
        atan2(velocity.x,-velocity.y),strength,75.*size/length);
 }
 static double lighterAngle(double t){
   // Raise the tip just after pressing. Keep the wrist steady until
   // the fuse catches, then lead the retreat with the heel of the hand.
   return -.256+.17*ease(1.26,2.01,t)+.048*beat(t-1.68,.123)-.205*ease(2.165,2.395,t);
 }
 // The lighter is carried by the wrist. The keyed flower grip would
 // otherwise roll the knuckles off the handle as the forearm turns.
 void lightFuse(Rig& rig,const SceneFrame& s,Pt coal,double shower){
   const double t=s.t,q=s.contact*ease(.26,.72,s.remainingTime),k=s.zoom/.632;
   const double reach=ease(1.13,2.01,t),back=ease(show::ignition,2.365,t);
   const double settle=span(t,1.30,1.515,2.239,2.331);
   const double squeeze=span(t,1.505,1.64,2.145,2.248);
   const double angle=lighterAngle(t);
   const Pt flame=show::fuse+Pt{0,31}+Pt{77,9}*(1.-reach)+Pt{37,9}*back
                  +Pt{0,6}*beat(t-1.49,.165);
   constexpr Pt outlet{-110,-4},heel{16,-36};
   const Pt target=flame+((heel-outlet)*k).turn(angle);
   grip(rig,s,target,.43+angle);
   if(rig.fold[0]<palmStart)return;
   hideHand(rig,0,50);
   const auto delta=[&](Pt p){return ((p-heel)*k).turn(angle);};
   const double curl=ease(.18,.54,q),held=ease(.16,.56,q);
   const PalmRoll project(rig,0,delta({-6,31.-11.*curl}),.465,.212);
   const double press=5.6*squeeze*ease(.21,.66,q);
   // Solve the two thumb segments in the handle frame. The pad follows
   // the key, the joint stays above it and the web stays on the palm.
   constexpr Pt base{-2,-21},joint{-17,-29},pad{-28,-22};
   const double fold=1.-ease(.10,.56,q);
   const Pt touch=pad+Pt{1.6*(1.-settle)+2.3*fold,press-2.9*(1.-settle)+4.7*fold};
   const Pt chord=touch-base;
   const double len=std::hypot(chord.x,chord.y);
   const Pt axis=chord*(1./len);
   const auto length2=[](Pt p){return p.x*p.x+p.y*p.y;};
   const double upper=length2(joint-base),lower=length2(pad-joint);
   const double along=(upper-lower+len*len)/(2.*len);
   const Pt hinge=base+axis*along+Pt{-axis.y,axis.x}*std::sqrt(std::max(0.,upper-along*along));
   auto turn=[](Pt a,Pt b){return std::atan2(a.x*b.y-a.y*b.x,a.x*b.x+a.y*b.y);};
   const double proximal=turn(joint-base,hinge-base),distal=turn(pad-joint,touch-hinge);
   const size_t firstPalm=fx[Held].size();
   const double relax=ease(.405,.102,q);
   const double edge=ease(.214,palmStart,rig.fold[0]);
   surface(Held,Tile::SparkPalm,24,24,1.,[&](double x,double y){
     const Pt p{x,y};
     Pt skin=p;
     if(x<1.&&y<0.){
       // Extend the last joint's displacement through the transparent
       // margin instead of twisting the empty corners of the grid.
       const Pt sample{std::max(x,-32.),std::min(y,-20.)};
       const Pt a=base+(sample-base).turn(proximal);
       const Pt b=touch+(sample-pad).turn(distal);
       skin=p+(lerp(a,b,ease(-12.,-23.,x))-sample)*(ease(1.,-14.,x)*ease(0.,-21.,y));
     }
     // Once the pad has cleared the key the thumb adducts along the
     // palm. Keep the heel full as the fingers roll out of sight.
     const double tuck=relax*ease(-4.,-27.,skin.x)*ease(16.,-19.,skin.y);
     skin.y+=11.*tuck;
     skin.x+=4.5*relax*ease(-14.,-32.,skin.x)*ease(5.,-14.,skin.y);
     const double spread=ease(0.,19.,y)*(1.-curl);
     skin=skin+Pt{.12*x*spread,-.60*curl*std::max(0.,y)-11.*edge*spread*ease(-10.,20.,x)};
     const Pt local=delta(skin);
     const double h=(local.x*project.axis.x+local.y*project.axis.y)/k;
     const double widen=.53*edge*ease(19.,0.,h);
     const double cross=std::clamp(local.y*project.axis.x-local.x*project.axis.y,-12.,12.);
     return project(local+Pt{-project.axis.y,project.axis.x}*(cross*widen));
   });
   // The knitted band becomes transparent towards the elbow. End the
   // skin under its solid lower rim and let that rim cast a soft shadow.
   const Pt wrist=anchor(rig,56,17);
   const Pt fore=(wrist-anchor(rig,37,126)).turn(gripBend(rig,s,0));
   const Pt down=fore*(1./std::max(1.,std::hypot(fore.x,fore.y)));
   const Pt handle=project(delta({}));
   const Pt normal=Pt{0,1}.turn(angle+project.angle);
   for(size_t j=firstPalm;j<fx[Held].size();j++){
     auto& v=fx[Held][j];
     const Pt d=screen(v)-wrist;
     const double h=(d.x*down.x+d.y*down.y)/k;
     v.edge=1.4+h;
     // The cuff and the handle turn about different axes. Only the
     // cuff leaves a shadow on the open hand after the handle is gone.
     const Pt p=screen(v)-handle;
     const double y=(p.x*normal.x+p.y*normal.y)/k;
     const double contact=held*ease(-24.,-12.,y)*ease(4.,-7.,y);
     v.shade=.32*ease(15.,3.,h)+.20*contact;
   }
   const Pt tip=project(delta(outlet));
   const double lit=span(t,1.585,1.666,2.148,2.232)*ease(.93,1.,held);
   // The lit wick takes over from the moving flame. Its contribution
   // drops away with the distance to the retreating thumb.
   const Pt gap=project(delta(touch))-coal;
   const double embers=.55*shower*ease(154.,74.,std::hypot(gap.x,gap.y));
   const double light=alpha*(lit*(.93+.07*wave(t,6.38))+(1.-lit)*embers);
   // Each paint pair shares a grid. Reuse its projected triangles,
   // including the cuff cut and the fade of the uncurling fingers.
   auto reflect=[&](size_t first,Tile skin,Tile warm){
     if(light<.002)return;
     const auto& a=cuts[int(skin)];
     const auto& b=cuts[int(warm)];
     auto& list=fx[Held];
     const size_t end=list.size();
     for(size_t j=first;j<end;j++){
       Vertex v=list[j];
       v.u+=b.u-a.u;v.v+=b.v-a.v;
       // The signed cuff distance can be much greater than one. Don't
       // let it multiply a dim reflection back up to full intensity.
       v.edge=std::min(1.f,v.edge);
       v.alpha*=light;
       list.push_back(v);
     }
   };
   reflect(firstPalm,Tile::SparkPalm,Tile::SparkPalmLight);
   // Reveal the shell from the heel of the hand out to the tip.
   // Keep the crossing over the palm opaque as the barrel appears.
   auto reveal=[&](Tile tile,Pt offset){
     if(held<=0.)return;
     auto& list=fx[Held];
     const size_t first=list.size();
     surface(Held,tile,1,1,1.,[&](double x,double y){return project(delta(Pt{x,y}+offset));});
     if(held>=1.)return;
     const auto& c=cuts[int(tile)];
     for(size_t j=first;j<list.size();j++){
       auto& v=list[j];
       const double x=c.x+(v.u-c.u)*c.w/c.du+offset.x;
       const double y=c.y+(v.v-c.v)*c.h/c.dv+offset.y;
       v.edge=(blend(-62.,143.,held)+x+.32*y)/16.;
     }
   };
   reveal(Tile::SparkKey,{-28.,-22.+press});
   reveal(Tile::Lighter,{});
   // Roll the tips up from the lower edge. The little finger takes
   // the handle last and releases it first as the hand draws away.
   const size_t firstFinger=fx[Held].size();
   surface(Held,Tile::SparkFingers,14,9,ease(.33,.437,q),[&](double x,double y){
     const double outer=ease(-18.,17.,x);
     const double bend=ease(.35+.04*outer,.68+.04*outer,q);
     const double roll=.40+.60*bend;
     const double load=squeeze*ease(14.,-5.,y);
     return project(delta({x+(.7-outer)*load,20.+(y-20.)*roll+5.*(1.-curl)-(1.85-outer)*load}));
   });
   reflect(firstFinger,Tile::SparkFingers,Tile::SparkFingersLight);
   draw(Front,Tile::Glow,tip+Pt{0,-24},.87,0,.38*lit);
   draw(Front,Tile::Flame,tip,.62+.048*wave(t,6.38),-.066*wave(t,4.74),lit);
 }

 void fireworks(Rig& rig,const SceneFrame& s){
   const double t=s.t,wide=show::pullBack(t);
   draw(Back,Tile::Twilight,{440,1483});
   draw(Back,Tile::Shadow,{440+s.dx,1485},.59,0,.79);
   for(int i=0;i<16;i++){
     const Pt at={92+690*noise(i),134+645*noise(338+i)};
     draw(Back,Tile::Flash,at,.113+.055*noise(110+i),.29,(.27+.23*wave(t,.47,i))*(1-ease(2.61,3.18,t)));
   }
   const double focus=1.+1.02*(1-wide);
   const Pt launch=lerp(Pt{223,1058},show::base,wide);
   // Pull back from the print to the fuse. Then accelerate the whole
   // assembly out of frame, leaving the little stand on the ground.
   draw(Back,Tile::Stand,launch,(1474.-launch.y)/298.,0,1.,.96);
   const double flight=std::clamp((t-show::launch)/.95,0.,1.);
   const double size=focus*(1.-.937*ease(.07,1.,flight));
   const Pt nozzle=flight==0?launch:show::rocket(flight);
   const double rolling=flight>0?.045*sin(3*M_PI*flight):0.;
   if(t<show::burst)draw(Front,Tile::Rocket,nozzle,size,rolling,ease(show::burst,3.54,t));
   const double burn=ease(show::ignition,show::launch,t);
   const Pt coal=launch+Pt{62,65}*(focus*(1.-burn));
   const double shower=span(t,2.07,2.245,2.7,2.92);
   draw(Front,Tile::Wick,launch,focus*(1.-burn));
   // The hand leads the lighter and touches the tip of the fuse once.
   if(t<show::launch){
     lightFuse(rig,s,coal,shower);
   }else{
     // Anchor both cuffs in body space. The fingertips meet at the
     // sternum and settle slightly with the nod, below the chin.
     const double y=1495+s.dy-s.zoom*(727+10*beat(t-show::burst+.23,.25)-(6+2*wave(t,.58))*show::bow(t));
     for(int side:{0,1}){
       const Pt target{440+s.dx+(side?64.:-64.)*s.zoom*HandView::handSize,y};
       auto at=[&](int i,int j){return screen(rig.stream[rig.shapes[i].firstVertex+j]);};
       const Pt offset=at(48+side,62)-at(56+side,17);
       grip(rig,s,target+offset,0.,side);
     }
   }
   draw(Front,Tile::Flash,coal,.71+.116*wave(t,4.),t*2.3,shower);
   draw(Front,Tile::Glow,coal,1.33,0,.68*shower);
   for(int i=0;i<32;i++){
     double q=fmod(t*3.41+noise(20+i),1.);
     auto v=Pt{48+83*noise(70+i),0}.turn(i*2.399);
     auto head=coal+v*q+Pt{0,123*q*q};
     trail(head,v+Pt{0,246*q},22.,.37,shower*(1.-q),i%3);
     ember(head,.21+.21*noise(i),shower*(1.-q*q),i%3);
   }
   if(t>=show::launch&&t<show::burst){
     // Irregular gold exhaust beads are left behind at the rocket's
     // actual earlier positions. The final dot hangs briefly in darkness.
     for(int i=0;i<41;i++){
       double age=.0061*i, q=(t-show::launch-age)/.95;
       if(q<0||q>1.)continue;
       auto tip=show::rocket(q);
       double strength=(1.-i/41.)*ease(1.,.76,q);
       Pt v=tip-show::rocket(std::max(0.,q-.025));
       double length=15+101*(1-q);
       if(i<25)trail(tip,v,length,.34+.89*(1-q),strength,0);
       ember(tip+Pt{(noise(i)-.5)*1.9*i,age*74},.23+.28*noise(i),strength,1);
     }
     draw(Front,Tile::Glow,nozzle,.5+size,0,.61);
     ember(nozzle,.85+.7*size,.96,0);
   }
   const double age=t-show::burst;
   if(age<=0||age>3.25)return;
   // One central flash, with a short ring of incandescent debris.
   draw(Back,Tile::Glow,show::sky,2.74,0,.92*exp(-age*5.9));
   for(int j=0;j<89;j++){
     const double u=age-.085*noise(j+155);
     if(u<=0)continue;
     const double travel=1.-exp(-4.8*u);
     Pt offset=Pt{(j%4==0?359.:214.)*(.52+.46*noise(j+4)),0}.turn(2.4*j);
     offset.y*=.75;
     Pt vel=offset*(4.8*(1.-travel))+Pt{0,214*u};
     const Pt dot=show::sky+offset*travel+Pt{0,107*u*u};
     const double fade=ease(1.48-.7*noise(30+j),.18,u);
     if(fade<.004)continue;
     draw(Back,Tile::Streak0,dot,.21+1.09*(1.-travel),atan2(vel.x,-vel.y),fade,.6);
     draw(Back,Tile::Ember1,dot,.43+.28*noise(j+18),0,fade*(.83+.17*wave(t,2.45,j)));
   }
   for(int i=0;i<2;i++){
     const double elapsed=age-.012*i;
     draw(Back,i?Tile::Word1:Tile::Word0,show::sky+Pt{i?149.:-149.,0},1.,0,
          span(elapsed,.11,.38,1.63,2.25));
   }
   int j=0;
   for(const auto& p:sparkPoints){
     j++;
     const double u=age-.051*noise(j);
     if(u<0)continue;
     const double q=1.-pow(std::max(0.,1.-u/.297),3.);
     const Pt goal{(p.glyph?149.:-149.)+p.x,double(p.y)};
     const double dust=std::max(0.,u-1.64-.49*noise(9+j));
     const Pt pos=show::sky+goal*q+Pt{0,-19*std::sin(q*M_PI)}
                   +Pt{(noise(j*3)-.5)*86*dust,173*dust*dust};
     const double light=(.78+.22*wave(t,2.53,441*j))*ease(.94,.21,dust);
     if(q<1)trail(pos,goal,75*(1.-q)+4,.48,light,p.glyph);
     ember(pos,.29+.31*noise(73+j),light,p.glyph);
     const double f=fmod(t*1.66+noise(491+j),1.);
     const Pt spark=Pt{9+28*noise(177+j),0}.turn(2.4*j);
     ember(pos+spark*f+Pt{0,14*f*f},.18+.139*noise(518+j),light*(1.-f*f),1);
     if(j%11==0)draw(Front,Tile::Flash,pos,.136+.052*noise(j),.27*t,light*beat(f-.42,.17));
   }
 }

 // In the seated pose the skirt gathers at the hips. Shoes pivot out
 // from the ankles independently and the crown continues to breathe.
 static Pt seated(Pt p,const SceneFrame& s,int mesh){
   const double sit=s.alpha*act::sit(s.t),z=s.zoom;
   const double sink=s.alpha*act::pressDown(s.t);
   const double h=(1495-p.y)/z,sign=mesh?1.:-1.;
   if(mesh<2){
     Pt ankle{440+sign*48*z,1495-95*z};
     return ankle+(p-ankle).turn(-sign*1.03*sit)+Pt{sign*96,22}*(sit*z);
   }
   const double fold=mesh==2?std::clamp((h-2)/576.,0.,1.):1.;
   p.x+=(p.x-440)*.29*sit*span(h,10,111,181,640);
   p.y+=z*((348*sit+sink)*fold+9*s.alpha*act::pant(s.t)*ease(540,840,h));
   return p;
 }
 static Pt anchor(const Rig& rig,int i,int j){
   return screen(rig.stream[rig.shapes[i].firstVertex+j]);
 }
 // At the narrowest profile the relaxed fingers are already behind
 // the palm. Use one solid surface from here through release, even
 // when the object or the scene itself is fading out.
 static constexpr double palmStart=.130;
 static void hideHand(Rig& rig,int side,int hand){
   for(int id:{52+2*side,53+2*side,hand,hand-7}){
     const auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++)rig.stream[m.firstVertex+k].alpha=0;
   }
 }
 // The leading fingertip of the painted profile lies at (13,-58).
 // Project a new silhouette about the same wrist and fingertip. Open
 // the row of knuckles later than the leading digit. Nothing here
 // depends on the direction of travel or on the previous frame.
 struct PalmRoll {
   Pt wrist,axis;
   double length,width,angle;
   PalmRoll(const Rig& rig,int side,Pt tip,double spread,double end){
     const int edge=53+2*side;
     wrist=anchor(rig,56+side,17);
     const Pt lead=lerp(anchor(rig,edge,14),anchor(rig,edge,23),17./23.)-wrist;
     const double reach=std::max(1.,std::hypot(tip.x,tip.y));
     axis=tip*(1./reach);
     const double open=ease(palmStart,end,rig.fold[side]);
     length=blend(std::hypot(lead.x,lead.y)/reach,1.,open);
     width=blend(spread,1.,ease(palmStart,end+.032,rig.fold[side]));
     angle=atan2(axis.x*lead.y-axis.y*lead.x,axis.x*lead.x+axis.y*lead.y)*(1.-open);
   }
   Pt operator()(Pt delta)const{
     const Pt along=axis*(axis.x*delta.x+axis.y*delta.y);
     return wrist+(along*length+(delta-along)*width).turn(angle);
   }
 };
 // Keyed fingers for pushing the frame, the cheek, stems, and
 // reaching for the keyboard. The palm anchor is also a constraint
 // for the prop, so roll across that ray without moving either end.
 static void turnPalm(Rig& rig,int side,int hand,double contact=0.){
   const double q=rig.fold[side];
   if(q<palmStart||q>=.415)return;
   const auto& edge=rig.shapes[53+2*side];
   for(int k=0;k<edge.n;k++)rig.stream[edge.firstVertex+k].alpha=0;
   const bool grip=hand>=48;
   const Pt wrist=anchor(rig,56+side,17);
   const Pt palm=anchor(rig,hand,62)-wrist;
   const double length=std::hypot(palm.x,palm.y);
   const Pt axis=palm*(1./std::max(length,1.));
   const double open=ease(palmStart,.239,q);
   const double lift=span(q,.151,.266,.312,.415)*(1.-ease(.05,.64,contact));
   const double width=1.+(grip?1.14:1.24)*(1.-open)+.05*lift;
   const double roll=(side?-1.:1.)*(.19*(1.-open)-.21*lift);
   for(int id:{hand,hand-7}){
     if(id!=hand&&!grip)break;
     const auto& mesh=rig.shapes[id];
     for(int k=0;k<mesh.n;k++){
       auto& v=rig.stream[mesh.firstVertex+k];
       const Pt p=screen(v)-wrist;
       const double h=p.x*axis.x+p.y*axis.y,x=p.y*axis.x-p.x*axis.y;
       // The knuckles turn towards the viewer. Shorten the part past
       // the anchored palm, then let the fingertips reach the object.
       const double finger=std::max(0.,h-length);
       const double y=h+x*roll-(grip?.38:.28)*lift*finger;
       place(v,wrist+axis*y+Pt{-axis.y,axis.x}*(x*width));
       v.alpha=id==hand?1.:ease(.159,.211,q);
       v.shade=lift*.16*ease(length,0.,h);
     }
   }
   if(!grip&&q<.21){
     // The two face gestures have no prop constraint. Register the
     // longest finger (row one of the rim and cheek grids) directly.
     const Pt tip=anchor(rig,hand,11+(hand==46?6:4))-wrist;
     const PalmRoll project(rig,side,tip,1.,.21);
     const auto& m=rig.shapes[hand];
     for(int k=0;k<m.n;k++){
       auto& v=rig.stream[m.firstVertex+k];
       place(v,project(screen(v)-wrist));
     }
   }
 }
 // The wrist is the origin of the knit cuff. Use its longitudinal
 // axis even while braking or changing pose. In this view the thumbs
 // sit *behind* the four knuckles, on the outside of the silhouette.
 void raisedHand(Rig& rig,const SceneFrame& s,int side,double fold){
   // Keep the resting fingers and the narrow, edge-on view. From the
   // first glimpse of the back of the hand, use this one articulated
   // surface. The cup grip must never appear between these two views.
   for(int mesh:{41+side,48+side}){
     const auto& m=rig.shapes[mesh];
     for(int j=0;j<m.n;j++)rig.stream[m.firstVertex+j].alpha=0;
   }
   // At the narrowest view align the two silhouettes and hand off
   // once. Blending their outlines produces a second set of knuckles.
   const bool dailyPose=Clavicle::beforeHands(s.id);
   const double turnOver=dailyPose?(oneHand(s.id)?.081:.102):palmStart;
   const double opacity=double(fold>=turnOver);
   // The first speech bubble enters while the hand is still at rest.
   if(opacity<.002&&s.id!=Scene::Echo)return;
   const double t=s.t,z=s.zoom,mirror=side?-1.:1.;
   const Pt wrist=anchor(rig,56+side,17);
   const Pt down=anchor(rig,56+side,24)-anchor(rig,56+side,10);
   const double cuff=atan2(-down.x,down.y);
   // Track the actual leading fingertip of the edge mesh (13,-58).
   // As the wrist rolls, reveal the palm's width before folding the
   // fingers. Both the thumb and the knuckles use the same projection.
   const int edge=53+2*side;
   for(int mesh:{edge-1,edge}){
     const auto& hand=rig.shapes[mesh];
     for(int j=0;j<hand.n;j++)rig.stream[hand.firstVertex+j].alpha*=1.-opacity;
   }
   const Pt tip=(lerp(anchor(rig,edge,14),anchor(rig,edge,23),17./23.)-wrist).turn(-cuff);
   const double face=ease(turnOver,.302,fold);
   const Pt fore=wrist-anchor(rig,37+side,126);
   const HandView view=HandView::from(s,fore,rig.depth[side]);
   if(s.id==Scene::Echo){
     pointHand(s,side,wrist,cuff,tip,opacity,face,view);
     return;
   }
   if(s.id==Scene::Scroll||s.id==Scene::Reply){
     phoneHand(rig,s,side,wrist,anchor(rig,48+side,62),tip.turn(cuff),opacity,face);
     return;
   }
   if(s.id==Scene::Hair){
     brushHand(s,wrist,cuff,tip,opacity,face,view,fore,rig.depth[side].forearm);
     return;
   }
   if(s.id==Scene::Rest){
     cheekHand(s,side,wrist,cuff,tip,opacity,face,view);
     return;
   }
   const double support=side?0.:span(t,.43,.91,1.89,2.54)*ease(.61,1.29,s.remainingTime);
   const double lift=act::lift(t,side)*ease(.61,1.29,s.remainingTime);
   const double press=span(t-.062*side,2.23,2.96,4.22,4.71);
   const double settle=ease(.045,.93,s.contact);
   const double flex=mirror*(.035+.102*lift-.107*support*settle-.098*(1.-settle));
   const double angle=cuff+blend(atan2(tip.x,-tip.y),flex,ease(.14,.254,fold));
   // Turning a hand changes its visible width, never its bone length.
   // The heel to knuckle distance remains fixed, even at the ear.
   constexpr double sy=.672*HandView::handSize;
   const double sx=blend(.34,.64,face)*HandView::handSize;
   auto local=[&](Pt p){return wrist+Pt{mirror*p.x*sx,p.y*sy}.turn(angle)*z;};
   const double open=blend(.945,blend(.024*(1.-press),.935,support),settle);
   draw(Held,Tile::CheerThumb,local({-27+6*open,-16+6*open}),z*sy*(.976+.03*open),angle-mirror*(-.056+.45*open),opacity,mirror*sx/sy);
   // Two projected phalanges share a row of knuckles. Form the
   // metacarpal arch first, then extend the fingers independently.
   // The short rounded crests stay visible when the tips turn away.
   surface(Held,Tile::CheerBack,16,33,opacity,[&](double x,double y){
     const double finger=std::clamp((x+29.)/61.,0.,1.);
     const double curl=.203*finger*finger+.061*ease(.29,.02,finger);
     const double extended=std::clamp(open*(1.-curl*face)+(.5-finger)*.73*face*open*(1.-open),0.,1.);
     const double h=-y,travel=std::clamp(h-69.,0.,16.),end=std::max(h-85.,0.);
     // Keep the central metacarpal rigid. Finish the shallow arch
     // before the finger joints fold, so the outer mesh never inverts.
     const double arch=1.-.000089*std::max(0.,x*(x+28.))*ease(7.,68.,h);
     const double fist=(h-.759*travel-.245*end)*arch;
     const double reach=h+(.24-.00034*(x+8.)*(x+8.))*travel;
     const double width=1.+(1.-extended)*.046*ease(25.,67.,h);
     return local({width*x+.17*extended*travel,-blend(fist,reach,extended)});
   });
 }
 // The heel follows the cuff even when the palm is still facing down.
 // Roll off the narrow edge onto the same four-finger grip in all three
 // phone clips. The far thumb pivots on the radial side, behind the case.
 void phoneHand(const Rig& rig,const SceneFrame& s,int side,Pt wrist,Pt palm,Pt edge,double opacity,double face){
   const double sign=side?1.:-1.,touch=phoneTap(s,side),size=phoneScale(s);
   const double load=ease(.14,.72,s.contact);
   const Pt heel=lerp({sign*16,53},phoneHeel(sign,touch),load);
   const Pt axis=wrist-palm;
   const double roll=atan2(axis.y,axis.x)-atan2(heel.y,heel.x);
   const bool scroll=s.id==Scene::Scroll;
   const double brace=scroll?daily::swipe(s.t-.064,1-side):0.;
   // Fold the fingertips together as the hand comes forward. Let the
   // index emerge first and the palm open only as it meets the case.
   const double folded=scroll?(1.-ease(.14,.54,s.contact))*face:0.;
   const double width=blend(.50,1.,face)*(1.-.15*folded);
   const double near=span(s.contact,.04,.20,.29,.57);
   auto project=[&](Pt v){
     const double f=(v.x*heel.x+v.y*heel.y)/(heel.x*heel.x+heel.y*heel.y);
     const double foreshorten=1.-(.16*near+.09*folded)*ease(.8,-.22,f);
     return ((v-heel*f)*(width*(1.+.07*near))+heel*((f-1.)*foreshorten)).turn(roll)*size;
   };
   const Pt tip=project({-sign*8,-27});
   const double angle=(1.-face)*atan2(tip.x*edge.y-tip.y*edge.x,tip.x*edge.x+tip.y*edge.y);
   const double scale=blend(std::hypot(edge.x,edge.y)/std::max(1.,std::hypot(tip.x,tip.y)),1.,face);
   // Turn the heel into the band without stretching it. The turn
   // falls to zero before the knuckles so the pads stay on the case.
   const Pt down=(anchor(rig,37+side,126)-wrist).turn(gripBend(rig,s,side));
   const Pt base=project(heel+Pt{0,1}).turn(angle);
   const double turn=atan2(base.x*down.y-base.y*down.x,base.x*down.x+base.y*down.y);
   const double bend=std::clamp(turn,-.36,.36)*span(s.contact,.12,.38,.57,.81);
   auto onHand=[&](Pt v){
     const Pt d=project(v).turn(angle)*scale;
     const double fit=ease(42.,13.,std::hypot(d.x,d.y)/s.zoom);
     return wrist+d.turn(bend*fit);
   };
   // The thumb shares the turning palm before the phone is visible.
   // Put it behind the glass, leaving the other four fingers in front.
   auto& held=fx[Held];
   const auto behind=held.size();
   surface(Held,Tile::ScrollThumb,6,10,opacity*ease(.18,.8,face),[&](double x,double y){
     const double tip=ease(-1.,-43.,y);
     const double tuck=blend(2.,25.+5.*touch,load);
     return onHand({sign*(10.-.82*x-tuck*tip),-6.+(.565+.245*touch)*y});
   });
   std::rotate(held.begin(),held.begin()+behind,held.end());
   const auto first=held.size();
   // Distribute the closing motion from the knuckles to the pads.
   // Flex the little finger separately on the lower hand. The nail
   // beds are all on the inward side of the bezel.
   const double support=scroll&&side?load:0.;
   // The last four of twenty columns are transparent padding.
   // Stop at x = 28.8 so the enlarged meshes stay on their own sides
   // of the phone even when the case tilts. Keep the same UV spacing.
   surface(Held,Tile::PhoneHold,16,25,opacity,[&](double x,double y){
     const double index=ease(-8.,-23.,y),little=ease(3.,17.,y);
     const double pad=ease(2.,23.,x),knuckle=ease(-24.,4.,x);
     const double seat=ease(6.,55.,y);
     const double grip=ease(.24+.07*little,.70+.075*little,s.contact);
     const double curve=folded*(4.2+3.7*little)+grip*(.8+2.6*index)*touch;
     const double curl=pad*(curve+brace*(1.2+1.35*little)+1.55*little*grip);
     const double close=folded*(3.6*index-2.6*little)+grip*(index*(1.85+1.05*touch)-.7*little*brace);
     const double arch=knuckle*(support*(3.8*little-.7*index)+close);
     Pt v{-sign*(x-curl),y+arch};
     v=v+(heel-Pt{sign*16,53})*seat;
     return onHand(v);
   },.8);
   trimGrip(rig,s,side,wrist,first,Tile::PhoneHold,61.);
 }
 // The index is drawn in the prop atlas. Its original reach fixes the
 // bubble cues, independently of the hand size in the portrait.
 static constexpr double pointReference=.51,pointScale=.61*HandView::handSize;
 static constexpr double pointFlex=.21;
 static Pt indexTip(int side,double width=1.){return {(side?-23.:23.)*width,-142.};}
 static double pointTurn(double t,int side,double cuff){
   const double push=side?act::poke(t+.047,1):act::poke(t+.047,0)+act::poke(t+.047,2);
   return std::clamp((side?1.:-1.)*(.16+.46*push)-cuff,-.51,.51);
 }
 // The edge-on hand opens into a pointing index on the same wrist.
 // Aim the finger a little ahead of each tap, relaxing between bubbles.
 void pointHand(const SceneFrame& s,int side,Pt wrist,double cuff,Pt edge,double opacity,double face,HandView view){
   const double t=s.t,z=s.zoom,q=s.contact,sign=side?1.:-1.;
   // Keep the narrow profile registered until the knuckles turn into view.
   const double scale=blend(pointReference*HandView::handSize,pointScale,face);
   const double width=blend(.69,1.,face);
   const Pt local=indexTip(side,width);
   const double narrow=atan2(edge.x,-edge.y)-atan2(local.x,-local.y);
   // Lead the sleeve with the index while the knuckles are coming
   // toward us. At contact retain the authored fingertip exactly.
   const double lead=sign*.23*view.aperture;
   const double roll=cuff+blend(narrow,lead+ease(.41,.84,q)*pointTurn(t,side,cuff),face);
   const auto tile=side?Tile::Point1:Tile::Point0;
   auto project=[&](Pt v){
     // The index straightens as the other three fingertips curl.
     v.y+=.56*std::max(0.,-v.y-86.)*ease(.24,0.,face);
     Pt local=view.project(v*pointReference).turn(roll-cuff)*(scale/pointReference);
     // The heel disappears under the curved front wall. Extend only
     // the part behind the cuff; the point of contact stays fixed.
     local.y+=11.*view.aperture*ease(3.,22.,v.y);
     return wrist+local.turn(cuff)*z;
   };
   cuffRim(view,wrist,cuff,z,opacity);
   const size_t first=fx[Held].size();
   if(!view.depth)draw(Held,tile,wrist,z*scale,roll,opacity,width);
   else surface(Held,tile,10,21,opacity,[&](double x,double y){return project({x*width,y});});
   // End the pointing hand inside the opaque part of the ribbing.
   // The cut is perpendicular to the arm even when the index leads.
   for(size_t k=first;k<fx[Held].size();++k){
     auto& v=fx[Held][k];
     const Pt p=(screen(v)-wrist).turn(-cuff)*(1./z);
     v.edge=view.cut(p.x)-p.y;
     v.shade=.21*view.aperture*ease(30.,-6.,-p.y);
   }
   cuffBand(view,wrist,cuff,z,opacity,Held);
   const Pt tip=project(local);
   for(int i=side;i<3;i+=2){
     const double u=t-act::pops[i],approach=ease(-1.02,-.175,u);
     // Approach along the outside of the glasses, then drift in from
     // below the cheek. Impact and the first spark use the same point.
     const double outside=span(u,-1.14,-.69,-.34,-.031);
     const double size=.805+.076*beat(u+1.18,.135)-.11*ease(-.34,-.06,u)-.38*outside;
     const double r=sign*.067*wave(t,.55)*(1.-approach);
     const double x=blend(440+sign*128,tip.x,ease(-.54,-.012,u));
     const double gap=22.*span(u,-.34,-.19,-.15,-.01);
     const Pt pos{blend(x,440+sign*319,outside),
                  blend(149+18*i+7*wave(t,.73),tip.y-82*size-gap,approach)};
     draw(Front,Tile::EchoBubble,pos,size,r,span(u,-1.5,-1.20,-.024,.048));
     draw(Front,Tile::Burst,tip,.4+.9*ease(-.02,.28,u),u*.83,span(u,-.018,.044,.16,.34));
     for(int j=0;j<5;j++){
       const double ray=j*1.2566+i*.36;
       draw(Front,Tile::Flash,tip+Pt{0,-47-248*u}.turn(ray),.49+.18*wave(u,2.3),ray+u*3,span(u,0,.082,.22,.43));
     }
   }
 }
 // Both grips use the same 11 by 14 meshes. The thumb is drawn
 // before the prop, the back of the hand after it.
 static Pt gripArt(int vertex,bool thumb){
   const double u=(vertex%11)/10.,v=(vertex/11)/13.;
   return thumb?Pt{-17.+81*u,-86.+99*v}:Pt{-26.+117*u,-80.+101*v};
 }
 // The palm follows the cuff, but the fingers flatten against the
 // moving board. Work in the same local coordinates for both hands.
 static void bookHand(Rig& rig,const SceneFrame& s,int i,double roll){
   const double fold=rig.fold[i],sign=i?-1.:1.;
   constexpr double revealStart=.101,edgeEnd=.158;
   if(fold<revealStart)return;
   const Pt wrist=anchor(rig,56+i,17);
   const Pt hand=(anchor(rig,48+i,62)-wrist)*(1./s.zoom);
   if(fold>=palmStart)hideHand(rig,i,48+i);
   // The grip point is column 7, row 5 on the 11 by 14 dorsal mesh.
   const Pt grip=gripArt(62,false);
   const double len=std::hypot(grip.x,grip.y);
   const Pt dir=grip*(1./len),base{sign*hand.x,hand.y};
   const double reach=std::max(1.,std::hypot(base.x,base.y));
   const Pt fwd=base*(1./reach),across{-fwd.y,fwd.x};
   const double close=ease(.29,.72,s.contact);
   const double near=span(fold,.162,.263,.299,.422);
   const double profile=1.-ease(palmStart,.228,fold);
   const double width=HandView::handSize*blend(.69,.98,ease(.157,.42,fold));
   const double lift=i?0.:act::leafLift(s.t)*close;
   // Align the heel to the cuff while the palm turns past the elbow.
   const Pt arm=(wrist-anchor(rig,37+i,126)).turn(gripBend(rig,s,i));
   const Pt cuff{arm.x*sign,arm.y};
   const double bend=atan2(fwd.x*cuff.y-fwd.y*cuff.x,fwd.x*cuff.x+fwd.y*cuff.y);
   const double flex=.84*bend*ease(.19,.27,fold);
   const double coverAngle=sign*roll+(i?.18:.12);
   auto project=[&](Pt p,bool thumb){
     // Open the thumb while reaching, then tuck it behind the fore-edge.
     if(thumb){
       const double pad=ease(6.,63.,-p.y);
       p.x+=pad*(.27*(35.-p.x)+blend(-8.+6.*near,15.,close)-5.*profile);
       p.y+=pad*(blend(-3.4-2.*near,2.,close)+9.*profile);
     }else{
       // The index settles first and lifts with a turned page.
       // The little finger follows, leaving the grip point fixed.
       const double finger=ease(-55.,-7.,p.y);
       const double curl=ease(.25+.14*finger,.63+.12*finger,s.contact);
       const double tip=ease(grip.x,83.,p.x);
       const double little=ease(-26.,-4.,p.y)*ease(33.,71.,p.x);
       const double index=ease(grip.y,-57.,p.y)*ease(30.,73.,p.x);
       p.x+=tip*(4.-1.8*curl)+little*(5.7+1.7*curl)-index*(1.7+1.4*lift);
       p.y+=tip*((.5-finger)*(10.*curl-2.)+1.7*curl)-little*1.2*curl-index*(.6+2.7*lift);
     }
     const double h=p.x*dir.x+p.y*dir.y,u=p.y*dir.x-p.x*dir.y;
     const double heel=flex*ease(38.,0.,h)*ease(36.,12.,std::abs(u));
     // The little and ring fingers are tucked on the far side
     // when the palm first turns out from under the shawl.
     const double tucked=profile*ease(6.,65.,h);
     const double trail=ease(-1.,39.,u);
     const Pt palm=(fwd*(h*reach/len*(1.-.15*tucked*trail))+
           across*(width*(u-.12*tucked*(u+2.)))).turn(heel);
     const Pt contact=base+(p-grip).turn(coverAngle)*HandView::handSize;
     Pt d=lerp(palm,contact,.74*close*ease(-4.,70.,h));
     d=d-fwd*(near*.17*h);
     return Pt{sign*d.x,d.y}*s.zoom;
   };
   const Pt index=project({77,-58},false);
   const PalmRoll turn(rig,i,index,.76,.212);
   // Roll the visible edge onto the same wrist-to-index line as the
   // emerging knuckles. Expose the heel first and the fingertip last.
   const double reveal=ease(revealStart,palmStart,fold);
   if(fold<edgeEnd){
     const int side=53+2*i;
     const auto& edge=rig.shapes[side];
     const Pt axis=lerp(anchor(rig,side,14),anchor(rig,side,23),17./23.)-wrist;
     const Pt tip=turn(index)-wrist;
     const double length2=std::max(1.,axis.x*axis.x+axis.y*axis.y);
     const double narrow=1.-.58*ease(.12,edgeEnd,fold);
     for(int k=0;k<edge.n;++k){
       auto& v=rig.stream[edge.firstVertex+k];
       const Pt d=screen(v)-wrist;
       const double h=(d.x*axis.x+d.y*axis.y)/length2;
       const double u=(d.y*axis.x-d.x*axis.y)/length2;
       const double first=.013*ease(.94,.26,h);
       place(v,wrist+tip*h+Pt{-tip.y,tip.x}*(u*narrow));
       v.alpha=1.-ease(.136-first,edgeEnd-first,fold);
     }
   }
   for(int id:{41+i,48+i}){
     const bool thumb=id==41+i;
     const auto& m=rig.shapes[id];
     for(int k=0;k<m.n;++k){
       auto& v=rig.stream[m.firstVertex+k];
       const Pt p=gripArt(k,thumb);
       place(v,turn(project(p,thumb)));
       v.alpha=thumb?ease(palmStart,.17,fold):reveal;
       v.shade=thumb?.16*ease(10.,53.,-p.y):0.;
     }
   }
 }

 // Hold an edge, with the thumb on its far side. The lower end is
 // pinned to the moving knit cuff and the fingertips to the prop.
 // In a two-hand grip the wrist bends between the palm and the
 // forearm. Share that angle with the knit band at the same joint.
 static double gripBend(const Rig& rig,const SceneFrame& s,int i){
   if(!i&&s.id==Scene::Fireworks&&s.t<show::launch){
     const Pt fore=anchor(rig,37,126)-anchor(rig,56,17);
     const double bend=lighterAngle(s.t)+.43-std::atan2(fore.x,-fore.y);
     return .48*bend*ease(.15,.62,s.contact);
   }
   const bool carrying=s.id==Scene::Garden;
   if(!carrying&&s.id!=Scene::Polish&&s.id!=Scene::Ring&&s.id!=Scene::Book&&
      s.id!=Scene::Reply&&s.id!=Scene::Scroll)return 0.;
   const Pt wrist=anchor(rig,56+i,17);
   const Pt arm=anchor(rig,37+i,126)-wrist,palm=wrist-anchor(rig,carrying&&!i?50:48+i,62);
   const double turn=atan2(arm.x*palm.y-arm.y*palm.x,arm.x*palm.x+arm.y*palm.y);
   const double share=s.id==Scene::Scroll?.51:(carrying||s.id==Scene::Polish)?.40:.66;
   const double bend=s.id==Scene::Scroll?ease(.26,.69,s.contact):ease(.40,.82,s.contact);
   return share*std::clamp(turn,-1.85,1.85)*bend;
 }
 // Fingers wrap in order from the index towards the little finger.
 // Tension builds just before each push and lingers as the hoop recoils.
 void ringHand(Rig& rig,const SceneFrame& s,int i,double roll,double pitch,double effort){
   const double sign=i?-1.:1.,z=s.zoom;
   const double r=roll-sign*(.10+.062*effort);
   const Pt hand=anchor(rig,48+i,62),wrist=anchor(rig,56+i,17);
   if(rig.fold[i]<palmStart)return;
   hideHand(rig,i,48+i);
   const auto tile=Tile::Clasp;
   const double t=s.t,pressure=std::max(0.,.63*act::squeeze(t+.062)+.37*act::squeeze(t-.118));
   const double fatigue=act::sit(t);
   const double grip=ease(.24,.74,s.contact);
   const double load=grip*pressure;
   const auto first=fx[Held].size();
   // Until the fingers meet the prop, the palm follows the wrist.
   // Rotate in its own frame so an end-on forearm cannot reverse the
   // mesh. Keep the original hand, heel and bend at full contact.
   const Pt base=(wrist-hand).turn(-r)*(1./z);
   const double seat=ease(.26,.822,s.contact)*ease(28.,47.,base.y);
   const double angle=r+atan2(-base.x,base.y)*(1.-seat);
   const Pt heel=(wrist-hand).turn(-angle)*(1./z);
   const double near=span(rig.fold[i],.162,.261,.299,.422);
   const double reach=blend(heel.y/82.,(.88-.118*fatigue)*HandView::handSize,seat);
   const double width=blend(.694+.046*near,.96,seat);
   const double straighten=1.-ease(.205,.674,s.contact);
   auto local=[&](double x,double y){
     // The knuckles face the viewer, the fingertips recede at the rim.
     const double pad=ease(-7.,32.,x);
     const double last=ease(-35.,26.,y);
     const double curl=ease(.21+.15*last,.63+.15*last,s.contact);
     const double pressureX=(5.-4.*last)*(1.-curl)-load*(4.+3.*last);
     const double pressureY=load*(3.5-6.5*last)+2.*(1.-curl)*(2.*last-1.);
     // Uncurl about the knuckles until the object is within reach.
     // Reduce the bend towards the heel to leave the cuff in place.
     const double taper=1.-.16*ease(41.,82.,y);
     const double bend=-sign*.55*straighten*ease(82.,-20.,y);
     Pt d=Pt{x*sign*taper,y}.turn(bend);
     d.x+=sign*(12.*straighten*ease(62.,-28.,y)+pad*pressureX);
     d.y+=pad*pressureY;
     d.x*=HandView::handSize*blend(width,1.,.67*ease(40.,82.,y));
     d.y*=reach;
     d=d+(heel-Pt{0,82.*reach})*ease(3.,82.,y);
     d.y+=near*(heel.y-d.y)*.219;
     return (d-heel).turn(angle)*z;
   };
   const PalmRoll project(rig,i,local(5.,-49.),.62,.212);
   // Seat the thumb behind the foam. The pad is on the inside rim
   // while the web is further from the viewer. As the top of the hoop
   // tips away, the far side projects down behind the index finger.
   const double wrap=ease(.33,.84,s.contact);
   // Keep the pivot at the index knuckle as the ring comes to rest on
   // the lap. Projecting around the hub would slide it to the ring finger.
   const Pt index=(project(local(24.,-33.))-hand).turn(-roll)*(1./z);
   surface(Table,Tile::ClaspThumb,8,12,1.,[&](double x,double y){
     const Pt open=project(local(.8*x-24.,.8*y-11.));
     const double tip=ease(-16.,-50.,y);
     const double back=14.-11.*ease(14.,42.,x);
     const double along=index.y+(y+33.+1.4*load*tip)*cos(pitch)+back*sin(pitch);
     const double rim=29.*(1.-.095*std::max(0.,effort)*span(along,-73.,-42.,29.,68.));
     const double inward=rim+(x-29.)*(1.-.09*load-.17*fatigue)-tip*2.4*load;
     return lerp(open,hand+Pt{sign*inward,along}.turn(roll)*z,wrap);
   });
   surface(Held,tile,12,22,1.,[&](double x,double y){return project(local(x,y));});
   trimGrip(rig,s,i,wrist,first,tile,86.);
 }
 void trimGrip(const Rig& rig,const SceneFrame& s,int i,Pt wrist,size_t first,Tile tile,double end){
   const double z=s.zoom;
   const auto& cut=cuts[int(tile)];
   // The grip is in front of the prop. Trim only its closed base
   // where it tucks into the band, matching the angle of the cuff.
   const Pt axis=(anchor(rig,37+i,126)-wrist).turn(gripBend(rig,s,i));
   const Pt normal=axis*(1./(std::max(z,std::hypot(axis.x,axis.y))*z));
   for(auto k=first;k<fx[Held].size();k++){
     auto& v=fx[Held][k];
     const Pt d=screen(v)-wrist;
     const double y=cut.y+cut.h*(v.v-cut.v)/cut.dv;
     v.edge=std::min(end-y,1.-d.x*normal.x-d.y*normal.y);
   }
 }

 // Establish the two shoulder sockets before solving hand contacts.
 // Start the roll as the elbow leaves the side and relax it while the
 // wrist is still up. Contact also goes smoothly to zero on cancellation.
 void shoulders(Rig& rig,const SceneFrame& s){
   const double t=s.t,q=s.contact;
   Clavicle arms[2];
   if(s.id==Scene::Polish){
     // Raise the shoulders to the temples, then lead the change of
     // lens with a small forward roll on the wiping side.
     const Cleaning c(t+.055,s.remainingTime);
     const double across=c.wipe*c.across;
     const double up=1.-c.lift;
     const double press=c.wipe*sin(c.phase);
     const double lead=ease(.008,.31,rig.fold[1])*(1.-q);
     arms[0]={5.*lead+q*(8.+14.*up),q*(4.+6.*c.lift*c.across)};
     arms[1]={6.*lead+q*(5.+17.*up+5.*across-2.1*press),
              q*(3.+20.*across-5.*c.wipe+2.*c.wipe*cos(c.phase)),
              .09*lead+q*(.12+.11*c.wipe-.22*across)};
   }else if(s.id==Scene::Hair){
     const daily::Brush b(t);
     const double roll=span(t,.52,1.45,1.78,2.72);
     arms[0]={q*(15+12*roll-5*b.away+8*(1-q)),q*(3+8*b.reach-9*b.sweep)};
     arms[1]={-q*(1+3*roll),-2*q*roll};
   }else if(s.id==Scene::Rest){
     const double weight=daily::load(t);
     arms[0]={q*(16-6*weight),q*(10+3*weight)};
     arms[1]={q*(3*weight-1),-2*q*weight};
   }else for(int i:{0,1}){
     if(s.id==Scene::Echo){
       const double tap=i?act::poke(t,1):act::poke(t,0)+act::poke(t,2);
       arms[i]={q*(6+8*tap),q*(6-11*tap),i?q*(.05+.17*tap):0.};
     }else{
       const double settle=span(t,.63,1.25,1.41,1.92);
       const double tilt=(i?1.:-1.)*span(t,3.31,3.85,4.1,4.55);
       arms[i]={q*(2+5*settle+3*tilt),q*(10-2*tilt)};
     }
   }
   Clavicle::pose(rig,s,arms);
 }
 static Pt socket(const Rig& rig,int side){
   // The seam in the plaid sits lower than the bare shoulder.
   auto row=[&](int j){return lerp(anchor(rig,2,23*j+(side?15:6)),anchor(rig,2,23*j+(side?16:7)),side?.34:.52);};
   return lerp(row(5),row(6),side?.38:.95);
 }
 // The tip used to solve the wrist is a point on the painted finger.
 // Arch the last two fingers on the way in and relax them as it slips out.
 static constexpr double dailyScale=.91;
 static Pt combFinger(Pt v,double close,const daily::Brush& brush){
   const double pad=ease(29,73,-v.y),outer=ease(2,22,v.x);
   const double curl=1.-close*(1.-brush.away);
   const double press=close*(brush.sweep-brush.away);
   // Lead with the middle finger. The outer two open in sequence,
   // fold a little as the lock passes under them, then release last.
   const double fan=close*brush.reach*(1.-brush.tuck);
   const double gather=outer*close*brush.tuck*(1.-brush.away);
   v.x+=pad*((3.-.16*v.x)*curl-4.*press+(.145*v.x-.4)*fan-3.2*gather);
   v.y+=pad*(curl*(5.+10.*outer)+press*(2.+5.*outer)+5.*gather-2.*outer*fan);
   return v;
 }
 // The far half of the white ribbing is behind the palm. The near
 // half returns over its heel, leaving the fingers free to turn.
 void cuffRim(HandView view,Pt wrist,double cuff,double zoom,double opacity){
   surface(Held,Tile::BrushRim,3,3,opacity*ease(.19,.38,view.aperture),[&](double x,double y){
     return wrist+Pt{x*HandView::sleeveWidth,view.rimOffset()+y*view.mouth()}.turn(cuff)*(zoom*view.cuffScale());
   });
 }
 void cuffBand(HandView view,Pt wrist,double cuff,double zoom,double opacity,Layer layer){
   surface(layer,Tile::BrushBand,24,3,opacity*ease(.14,.24,view.aperture),[&](double x,double y){
     return wrist+Pt{x*HandView::sleeveWidth,view.nearWall(x,y)}.turn(cuff)*(zoom*view.cuffScale());
   });
 }
 // Keep the hand in the elbow's 3D frame through the short view.
 // In particular the palm must not inherit atan2 of the sleeve when
 // the forearm points almost straight into the camera.
 void brushHand(const SceneFrame& s,Pt wrist,double cuff,Pt tip,double opacity,
                double face,HandView view,Pt fore,double reach){
   const daily::Brush brush(s.t);
   const double q=s.contact,open=ease(.48,.79,q);
   const double close=blend(ease(.38,.96,q),.67,std::sin(view.tilt));
   const double gathered=ease(.238,.14,q);
   const double width=blend(.65,dailyScale,face);
   const double length=blend((std::hypot(tip.x,tip.y)/HandView::handSize-3.*gathered)/74.,dailyScale,face);
   const Pt lead=combFinger({3,-75},close,brush);
   const double start=cuff+atan2(tip.x,-tip.y)-atan2(lead.x*width,-lead.y*length);
   const double finish=brush.angle()-.14*brush.approach(q);
   const Pt arm=fore*(1./s.zoom);
   const double turn=view.aperture;
   // The sleeve mouth is normal to the forearm. Reveal the far lip
   // behind the heel and let the short axis grow as the hand comes out.
   if(turn>0.){
     cuffRim(view,wrist,cuff,s.zoom,1.);
     cuffBand(view,wrist,cuff,s.zoom,1.,Front);
   }
   const double bend=atan2(reach,arm.y);
   const double pitch=blend((bend-.07)*ease(.083,.385,q),M_PI,open);
   const double yaw=blend(blend(asin(sin(start)),.35*atan2(arm.x,hypot(arm.y,reach)),
                                ease(.14,.32,q)),finish,open);
   const double roll=M_PI*ease(.030,.740,q);
   const double cp=cos(pitch),sp=sin(pitch),cy=cos(yaw),sy=sin(yaw);
   const double cr=cos(roll),sr=sin(roll);
   // Unit vectors along the metacarpals and across the knuckles.
   // z grows toward the camera. The palm has a rounded cross section
   // even where the projected metacarpals almost vanish.
   const Pt along{sy,cy*cp},across{-cy*cr,sy*cp*cr+sp*sr};
   const double dz=cy*sp,uz=sy*sp*cr-cp*sr;
   const Pt rim{across.y,-across.x};
   const double front=dz*dz;
   const Pt palm=along+rim*(.145*front*front);
   const double over=turn*front;
   // Art distances are measured from the wrist. Lead and flex are
   // angles in the pitch and yaw planes. Splay is across the hand.
   struct Digit {Tile tile;double joint,lead,splay,flex,slope;Pt nail;};
   // The thumb is behind the palm. The index and middle fingers
   // clear the knuckle line first, the two relaxed ones follow.
   for(Digit d: {Digit{Tile::BrushThumb,12.,-.17,-.25,.22,-.08,{-23,-44}},
                 {Tile::Sweep,0.,0.,0.,0.,0.,{}},
                 {Tile::BrushLittle,21.,-.17,-.38,-.09,.36,{27,-47}},
                 {Tile::BrushRing,32.,-.02,-.28,-.108,.30,{17,-64}},
                 {Tile::BrushMiddle,37.,.20,-.10,.095,.18,{3,-73}},
                 {Tile::BrushIndex,35.,.33,.115,.255,.15,{-11,-65}}}){
     const bool base=d.tile==Tile::Sweep;
     const Layer layer=base||d.tile==Tile::BrushThumb?Held:Front;
     const double flexion=pitch+front*d.lead,side=yaw+front*d.flex;
     const Pt finger{sin(side),cos(side)*cos(flexion)};
     const double fz=cos(side)*sin(flexion);
     // The visible contour moves around the pad as the fingertip
     // faces us. Preserve its radius even when the nail is edge-on.
     const double normal=finger.x*rim.x+finger.y*rim.y;
     const double round=hypot(std::max(0.,normal),.11*front);
     const double sideway=(finger.x*across.x+finger.y*across.y)/(1.-uz*uz)+front*d.splay;
     const Pt distal=rim*(round/(1.-uz*uz))+across*sideway;
     const Pt pad=rim*.83-across*(sideway+d.slope);
     const double end=-d.nail.y-5.;
     auto project=[&](double x,double y){
       Pt p=lerp(combFinger({x,y},close,brush),{x,y},front);
       // At the handoff from the resting profile the digits are still
       // in pairs. Open them as the wrist comes clear of the shawl.
       if(d.tile==Tile::BrushIndex)p.x+=5.5*gathered*ease(22.,57.,-y);
       if(d.tile==Tile::BrushLittle)p.x-=4.*gathered*ease(21.,47.,-y);
       const double w=p.x*blend(dailyScale,width,ease(-3.,-31.,p.y));
       const double h=-p.y*length;
       const double u=h-d.joint*length;
       // Round the bend across the knuckle instead of a sharp hinge.
       const double f=base?0.:(std::abs(u)<9.?(u+9.)*(u+9.)/36.:std::max(0.,u));
       const double cap=base?0.:std::max(0.,h-end*length)*front;
       const double z=uz*w+dz*(h-f)+fz*f;
       const double scale=HandView::nearScale(view.depth+z)*HandView::handSize;
       const double heel=base?std::min(0.,h+2.6)*.98*over:0.;
       const double parallax=layer==Front?5.*over:0.;
       return wrist+(palm*(h-f)+distal*f+across*w+pad*cap+rim*(heel-parallax))*scale;
     };
     const size_t first=fx[layer].size();
     surface(layer,d.tile,base?16:7,base?22:18,opacity,project);
     const auto& c=cuts[int(d.tile)];
     for(size_t k=first;k<fx[layer].size();k++){
       auto &v=fx[layer][k];
       const double h=-c.y-c.h*(v.v-c.v)/c.dv;
       if(base){
         // Where the side and front views overlap, stop the skin in
         // the opaque part of the ribbing, even on interrupted turns.
         const Pt p=(screen(v)-wrist).turn(-cuff)*(1./(s.zoom*view.cuffScale()));
         const double stop=blend(-5.5,view.nearWall(p.x/HandView::sleeveWidth,1.),ease(.09,.23,turn));
         const double heel=7.+12.*turn+h;
         const double clear=std::max(ease(.24,.52,turn),ease(.65,.74,q));
         v.edge=std::clamp(blend(std::min(heel,stop-p.y),heel,clear),-1.,1.);
       }
       v.shade=front*(base?.20*ease(45.,5.,h):.19*ease(end,d.joint,h));
     }
     if(layer==Front){
       // The nail sits on the back, behind the pad when seen end on.
       surface(layer,Tile::BrushNail,2,3,opacity*ease(.92,.54,front),[&](double x,double y){
         const Pt p=d.nail+Pt{x,y}.turn(d.slope);
         return project(p.x,p.y);
       });
     }
   }
 }

 // Soft compression against the cheek, strongest at the little finger.
 void cheekHand(const SceneFrame& s,int side,Pt wrist,double cuff,Pt tip,double opacity,double face,HandView view){
   const double t=s.t,q=s.contact,sign=side?1.:-1.;
   const double close=blend(ease(.38,.96,q),.67,std::sin(view.tilt));
   const double rest=daily::load(t);
   const double twist=-.045-.17*rest;
   const double width=blend(.565,dailyScale,face);
   const double depth=blend(std::hypot(tip.x,tip.y)/(70.*HandView::handSize),dailyScale,face);
   const double align=atan2(tip.x,-tip.y)-atan2(-5.*width,70.*depth);
   const double roll=std::clamp((q-.071)/.493,0.,1.);
   const double turn=blend(3.62,twist,roll*roll*(3.-2.*roll));
   const double delta=turn-cuff-align;
   const double angle=cuff+align+ease(.14,.252,q)*atan2(sin(delta),cos(delta));
   const size_t first=fx[Held].size();
   surface(Held,Tile::Cheek,22,29,opacity,[&](double x,double y){
     const double finger=ease(28,75,-y);
     x+=finger*rest*close*(4.1-.11*x);
     y+=finger*(.65+.018*x)*(5.4*rest*close+2*beat(t-2.29,.18));
     const double breadth=blend(dailyScale,width,ease(-3.,-31.,y));
     const double arch=ease(-12.,26.,x);
     return wrist+view.project({-sign*x*breadth,y*depth},arch).turn(angle)*HandView::handSize;
   });
   if(view.depth){
     const auto& c=cuts[int(Tile::Cheek)];
     for(size_t k=first;k<fx[Held].size();k++){
       auto& v=fx[Held][k];
       const double h=-c.y-c.h*(v.v-c.v)/c.dv;
       v.shade=.24*std::sin(view.tilt)*ease(39.,4.,h);
     }
   }
 }
 // Fit the cloth after solving the joints. The cup pose underneath has
 // its own pinches and wrist roll, which don't follow a lifted forearm.
 // Use the original material coordinates for the plaid and its shadows.
 void dailySleeve(Rig& rig,const SceneFrame& s,int side,double fold){
   const double fit=ease(.035,.255,fold);
   if(fit==0)return;
   const double mirror=side?-1.:1.,z=s.zoom;
   const Pt wrist=anchor(rig,56+side,17),elbow=anchor(rig,37+side,126);
   const Pt down=elbow-wrist;
   const double length=std::hypot(down.x,down.y)/z;
   const double angle=atan2(-down.x,down.y);
   const double gravity=mirror*sin(angle);
   const double raised=ease(.35,.95,s.contact);
   // The knit turns part way with the hand. The wider lined opening
   // hangs below it, particularly with the forearm across the body.
   double flex=0;
   if(s.id==Scene::Rest)flex=-.23;
   if(s.id==Scene::Hair)flex=.55*(daily::Brush(s.t).angle()-.35);
   if(s.id==Scene::Echo)flex=-mirror*pointFlex;
   double tilt=flex*raised;
   if(s.id==Scene::Scroll){
     const Pt palm=(anchor(rig,48+side,62)-wrist).turn(-angle);
     tilt=.55*atan2(palm.x,-palm.y);
   }
   auto set=[&](Vertex& v,Pt local,double turn){
     place(v,lerp(screen(v),wrist+local.turn(turn)*z,fit));
   };
   const auto& rib=rig.shapes[56+side];
   for(int k=0;k<rib.n;k++){
     const double u=(k%7-3)*(76./6),v=(k/7-2)*11.25;
     const double width=.855+.045*ease(-20.,16.,v);
     set(rig.stream[rib.firstVertex+k],{mirror*width*u,.78*v+.002*u*u},angle+tilt);
   }
   // Compress the woven part when the elbow points at the viewer.
   // Keep the binding thick and let the loose corner settle under gravity.
   const double projection=std::min(1.,length/102.);
   if(s.id==Scene::Scroll)tilt*=projection;
   const double depth=.45+.00124*length;
   const double hem=6+26*depth;
   auto cloth=[&](double u,double v){
     const double flare=ease(158,24,v),rim=ease(135,25,v);
     const double edge=u/80,corner=edge*edge;
     const double lower=ease(-.18,.85,edge*gravity);
     const double pucker=beat(v-124+11*edge,25);
     const double fullness=.78+.106*flare-.016*pucker+.026*beat(v-161,21);
     // The cloth may sag between joints. Keep the centre vertex of
     // the elbow on the same ray used in the perspective solve.
     const double falloff=(s.id==Scene::Hair||s.id==Scene::Echo)?ease(163.,130.,v):1.;
     const double hang=gravity*(12*flare+8*lower*rim+8*beat(v-104,40)*falloff);
     const double x=u*fullness+hang;
     double y=v<44?(6+(v-18)*depth)*projection:v<=163?blend(hem*projection,length,(v-44)/119):length+.74*(v-163);
     y+=projection*rim*(corner*(3+7*cos(angle))+edge*2+8*lower*gravity*gravity);
     y+=projection*edge*(4*beat(v-120,20)-3*beat(v-156,20));
     return Pt{mirror*x,y}.turn(.44*tilt*rim);
   };
   for(int id:{37+side,39+side}){
     const auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++){
       const double u=(k%11-5)*17.6,v=(id==37+side?-24:78)+17*(k/11);
       set(rig.stream[m.firstVertex+k],cloth(u,v),angle);
     }
   }
 }

 // The arm swings in front of the ribs and back towards the fringe.
 // Solve in the shoulder frame, with z pointing out of the screen.
 static constexpr double forearmLength=174.;
 static double forward(Pt v){
   return std::sqrt(std::max(0.,forearmLength*forearmLength-v.x*v.x-v.y*v.y));
 }
 // Intersect the wrist's image ray with a sphere about the elbow.
 // Only the change in depth relative to the two key poses magnifies
 // the hand. A planted finger therefore stays on its target.
 static Rig::ArmDepth armDepth(Pt wrist,Pt pivot,double z,double base,double lift){
   const Pt v=(wrist-pivot)*(1./z),ray=HandView::eyeRay(wrist,z);
   const double a=1.+ray.x*ray.x+ray.y*ray.y,b=base+v.x*ray.x+v.y*ray.y;
   const double c=base*base+v.x*v.x+v.y*v.y-forearmLength*forearmLength;
   const double reach=lift>0.?std::max(0.,(sqrt(std::max(0.,b*b-a*c))-b)/a):0.;
   return {base+reach,reach};
 }
 // Project the cuff beyond the supported two-hand pose, using
 // the wrist actually holding the book, glasses or cleaning cloth.
 static Rig::ArmDepth propDepth(const SceneFrame& s,Pt wrist,Pt elbow,double approach=0.){
   const double full=forward((wrist-elbow)*(1./s.zoom));
   const double hold=std::max(approach,ease(.30,.82,s.contact));
   return armDepth(wrist,elbow,s.zoom,blend(full,std::min(58.,full),hold),hold);
 }
 // The daily cup comes forward between the two wrists before it rises.
 // This envelope also rounds the cotton at the near side of each wrist.
 static double cupReach(double q){return span(q,.156,.269,.315,.479);}
 static void cupHands(Rig& rig,double q){
   // Keep the standing fingers and the final two contacts on the cup.
   // Everything in between is a function of reach, also on cancellation.
   if(q<=.095||q>=.53)return;
   const double lift=cupReach(q),roll=ease(.144,.291,q);
   const double twist=blend(.73,-.087,roll)+.26*ease(.316,.43,q);
   const double sw=sin(twist),cw=cos(twist);
   const double open=ease(.123,.224,q),width=blend(.55,1.,ease(.118,.184,q));
   const double trail=1.-ease(.131,.183,q),carry=ease(.095,.176,q);
   const Pt index=Pt{77.,-58.}.turn(-1.08);
   for(int side:{0,1}){
     const double sign=side?-1.:1.;
     const Pt wrist=anchor(rig,56+side,17),elbow=anchor(rig,37+side,126);
     const Pt fore=wrist-elbow;
     const double reach=std::hypot(fore.x,fore.y);
     const double aim=std::atan2(sign*fore.x,fore.y)+.018*(1.-roll)+.53*ease(.235,.415,q);
     const auto z=armDepth(wrist,elbow,1.,blend(forward(fore),107.,lift),lift);
     const double tilt=blend(.72,.83*atan2(z.forearm,reach),lift);
     const double palm=tilt*(1.-.16*lift),sp=sin(palm),cp=cos(palm);
     auto project=[&](Pt local,bool thumb){
       // Length along the palm, proximal phalanx and pad. Turn the row
       // of knuckles about this axis, keeping its depth in the projection.
       const double h=-local.y,outer=ease(-15.,27.,local.x);
       const double a=std::min(38.,h),b=std::clamp(h-38.,0.,26.),c=std::max(0.,h-64.);
       const double flex=tilt*(1.+.095*outer)+lift*(.105+.055*outer);
       const double distal=flex*.68;
       const double x=.895*local.x,offset=x*sw;
       const double depth=a*sp+b*sin(flex)+c*sin(distal)+offset*cp;
       double along=a*cp+b*cos(flex)+c*cos(distal)-offset*sp;
       double across=x*cw+.24*(1.-roll)*local.x*ease(43.,-4.,h);
       // Gather the fingertips as they pass the binding. The thumb
       // swings behind the cup while the other fingers come around it.
       const double fan=ease(16.,80.,h),gather=(1.-open)*fan;
       across+=4.*(gather-trail*outer)-lift*fan*(.127*local.x+.9);
       across*=width;
       along-=gather*(16.-13.*outer);
       if(thumb){
         across+=ease(1.,45.,h)*(12.-16.*roll+3.*lift);
         along*=.84;
       }
       const double size=.84*HandView::nearScale(z.wrist+.68*depth);
       return wrist+Pt{-sign*across,along}.turn(-sign*aim)*size;
     };
     // Track the same painted fingertip on the side and dorsal views.
     // Only the distal end follows this correction. The heel stays put.
     const int edge=53+2*side;
     const Pt tip=lerp(anchor(rig,edge,14),anchor(rig,edge,23),17./23.);
     const Pt shift=(tip-project(index,false))*(1.-carry);
     for(int id:{41+side,48+side}){
       const bool thumb=id==41+side;
       const auto& m=rig.shapes[id];
       const double opacity=thumb?ease(.157,.188,q):ease(.109,.134,q);
       for(int k=0;k<m.n;k++){
         auto& v=rig.stream[m.firstVertex+k];
         // Both 11 by 14 grids use the same wrist origin in the art.
         const Pt p=gripArt(k,thumb);
         const Pt local=p.turn(-1.08);
         // Index and thumb seat first. The little finger closes last.
         const double last=ease(-17.,24.,local.x);
         const double close=ease(.323+.024*last,.504+.026*last,q);
         const Pt joint=project(local,thumb)+shift*ease(0.,88.,-local.y);
         place(v,lerp(joint,screen(v),close));
         v.alpha=opacity;
         v.shade=lift*(thumb?.19:.18*ease(41.,7.,-local.y));
       }
     }
     // Retire the side view from heel to fingertip. Its outline rolls
     // onto the index before the knuckles underneath become visible.
     const auto& profile=rig.shapes[edge];
     for(int k=0;k<profile.n;k++){
       auto& v=rig.stream[profile.firstVertex+k];
       if(q>=.17){v.alpha=0;continue;}
       const double x=(k%9)*9.-32.,h=74.-(k/9)*9.2;
       const double u=x*(.91-.21*ease(32.,54.,h))-13.5*ease(-2.,23.,h)
                        +(index.x+4.4)*ease(23.,54.,h);
       place(v,lerp(screen(v),project({u,index.y*h/58.},false),carry));
       const double cover=ease(50.,16.,h)*.012;
       v.alpha=1.-ease(.151-cover,.17-cover,q);
     }
   }
 }
 // The greeting lives in the original rig. Keep the keyed rhythm,
 // splay and finger lag, and bring the elbow up under the open palm.
 void waveArm(Rig& rig,const Pose& p){
   const double q=p[Wave]*.01;
   if(q<=0)return;
   const Pt home=anchor(rig,57,17),old=anchor(rig,38,126);
   const double rise=ease(.065,.39,q),hold=ease(.34,.96,q);
   // Carry the resting arm with the shoulder first. Only the
   // remaining outward rotation belongs to the upper arm itself.
   const Pt rest=old-shoulder::leftJoint(rig);
   const double sway=hold*p[WaveArc];
   const double roll=Clavicle::wave(rig,q,sway);
   const Pt joint=shoulder::leftJoint(rig);
   const double hanging=blend(atan2(rest.x,rest.y),.36,ease(.0,.24,q));
   const double swing=hanging+roll+.315*ease(.34,.97,q)+.011*sway;
   // The painted shoulder centre to the idle elbow measures 195 art pixels.
   const double upper=blend(std::hypot(rest.x,rest.y),195.,ease(0.,.09,q));
   const Pt elbow=joint+Pt{sin(swing),cos(swing)}*upper;
   // The wrist is free. Take up the reach limit here, without pulling
   // the elbow off its arc or changing the timing of the fingers.
   const Pt aim=home-Pt{44.,0.}*span(q,.07,.37,.46,.92);
   const Pt axis=aim-elbow;
   const double length=std::max(1.,std::hypot(axis.x,axis.y));
   const double excess=std::clamp(length-150.,0.,36.);
   const Pt fore=axis*(std::min(168.,length-excess*excess/72.)/length);
   const Pt wrist=elbow+fore;
   const double lift=span(q,.06,.36,.47,.93);
   rig.depth[1]=armDepth(wrist,elbow,1.,blend(forward(fore),blend(81.,52.,hold),lift),lift);
   const auto view=HandView::from({},fore,rig.depth[1]);
   const Pt cuff=anchor(rig,57,10)-anchor(rig,57,24);
   const double angle=atan2(fore.x,-fore.y);
   const double turn=angle-atan2(cuff.x,-cuff.y);
   cuffRim(view,wrist,angle,1.,1.);
   cuffBand(view,wrist,angle,1.,1.,Front);
   // Read the live finger direction before moving the palm. Roll
   // about the wrist, bending the fingers less than the palm itself.
   // The open-palm atlas includes a wrist extension beneath the old
   // cuff. Measure from its first palm row instead of counting it twice.
   const Pt base=lerp(home,anchor(rig,51,264),.75*ease(.24,.61,q));
   const Pt lead=anchor(rig,51,24)-base;
   const double pitch=atan2(lead.x,-lead.y);
   const double open=ease(.13,.53,q);
   // At the change of profile the fingers are still gathered.
   // Keep the heel as wide as the cotton cuff during the turn.
   const double stretch=blend(.91,.895,open)+.105*ease(.33,.16,q);
   const double tilt=view.tilt;
   const double slope=std::cos(.88*tilt),tip=std::cos(.58*tilt);
   // Exchange the two profiles once, at their narrowest silhouette.
   const bool palmOut=q>=palmStart;
   for(int id:{38,40,51,54,55,57}){
     const auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++){
       auto& v=rig.stream[m.firstVertex+k];
       const Pt local=screen(v)-home;
       if(id==38||id==40){
         place(v,screen(v)+(elbow-old));
       }else if(id==57){
         place(v,wrist+local.turn(rise*turn));
       }else if(id==51){
         const Pt a=(screen(v)-base).turn(-pitch);
         const double h=-a.y,distal=std::max(0.,h-57.);
         const double z=std::sin(tilt)*std::max(0.,h-.4*distal)*stretch;
         const double u=-61.+113.*(k%16)/15.;
         const double gather=ease(.30,.155,q);
         const double spread=blend(.67,.78,ease(.22,.42,q))-.24*gather*ease(4.,65.,h);
         // Open the palm above the wrist. The heel still fits the knit.
         const double palmWidth=.80+.15*ease(0.,36.,h)-.075*view.aperture*ease(10.,68.,h);
         // Present the little finger edge first. The thumb stays near
         // the index while the outer two fingers uncurl in succession.
         const double curled=1.-ease(palmStart,.272,q);
         const double fan=ease(12.,58.,h)*curled;
         const double thumb=ease(-21.,-52.,u);
         const double closed=u+fan*(11.*thumb+1.8*ease(-9.,-26.,u)-3.*ease(2.,36.,u));
         const double x=blend(closed*spread,a.x*palmWidth,ease(.21,.36,q));
         const double y=-stretch*((h-distal)*slope+distal*tip)
                        +fan*(5.*ease(1.,36.,u)-1.5*thumb);
         const double roll=pitch+view.aperture*(.50*(angle-pitch)-.18);
         Pt palm=Pt{x,y}.turn(roll-angle)*HandView::nearScale(view.depth+.45*z);
         const double heel=ease(23.,-7.,h);
         palm.x=blend(palm.x,.91*u,heel*view.aperture);
         palm.y+=heel*view.aperture*17.;
         palm=palm*HandView::handSize;
         place(v,wrist+palm.turn(angle));
         v.shade=.33*view.aperture*ease(54.,-4.,h);
         v.edge=view.cut(palm.x)-palm.y;
         v.alpha=palmOut;
       }else{
         if(id==55&&palmOut)v.alpha=0;
         place(v,wrist+local.turn(.38*rise*turn));
       }
     }
   }
   if(palmOut&&q<.265){
     const auto& mesh=rig.shapes[51];
     const Pt tip=anchor(rig,51,24)-wrist;
     const PalmRoll project(rig,1,tip,.94,.233);
     for(int k=0;k<mesh.n;k++){
       auto& v=rig.stream[mesh.firstVertex+k];
       const Pt palm=project(screen(v)-wrist);
       place(v,palm);
       const Pt local=(palm-wrist).turn(-angle);
       v.edge=view.cut(local.x)-local.y;
     }
   }
 }
 static Pt brushArm(const SceneFrame& s,Pt socket,Pt elbow,Pt fore,Pt goal,
                    Pt& pivot,Rig::ArmDepth& depth){
   const double q=s.contact,z=s.zoom;
   const daily::Brush brush(s.t);
   const Pt target=(goal-socket)*(1./z);
   const double free=ease(0.,.135,q);
   const Pt upper=lerp((elbow-socket)*(1./z),{-22.,135.},free);
   const Pt start=lerp(fore*(1./z),{-81.,130.},free);
   const double radius=157.+16.*ease(86.,145.,-target.y);
   const double dx=12.+28.*std::tanh((target.x+44.+13.*brush.sweep)/28.);
   const Pt end{dx,-std::sqrt(radius*radius-dx*dx)};
   const Pt finish=target-end;
   // Let the elbow move aside as the wrist passes it in depth.
   const double t=std::min(1.,q/.423);
   const double open=t*(1.+t*(1.-t)),close=ease(.44,1.,q);
   const double room=blend(-104.,-91.,brush.away);
   const double x=blend(blend(upper.x,room,open),finish.x,close);
   const double y=blend(upper.y,finish.y,q*(.29+.71*q));
   pivot=socket+Pt{x,y}*z;
   // Rotate a fixed-length forearm through two angles. Its projection
   // shortens as it points forward, even while the wrist keeps moving.
   auto yaw=[](double x){return std::asin(std::clamp(x/forearmLength,-1.,1.));};
   const double fromZ=forward(start),toZ=forward(end);
   const double lateral=blend(blend(yaw(start.x),yaw(53.),open),yaw(end.x),close)
                       -.042*brush.approach(q);
   // The descent starts lower, by the temple, with a shallower bend.
   const double phase=q+q*(1.-q)*blend(.20-.60*q,.22,brush.away);
   const double bend=blend(std::atan2(fromZ,start.y),std::atan2(toZ,end.y),phase);
   const double reach=forearmLength*std::cos(lateral);
   const Pt forearm{forearmLength*std::sin(lateral),reach*std::cos(bend)};
   // Keep the wrist on its authored image ray. As it moves forward
   // the elbow slips behind it, shortening the visible sleeve. Solve
   // |(w-e) + ray*d|² + (base+d)² = L² for the nearer point.
   const double baseline=blend(fromZ,toZ,q);
   const Pt guide=forearm*HandView::scale(std::max(0.,reach*std::sin(bend)-baseline));
   const Pt wrist=pivot+guide*z;
   auto ramp=[](double t){t=std::clamp(t,0.,1.);return t*t*(3.-2.*t);};
   const double lift=ramp((q-.035)/.37)*ramp((.91-q)/.46);
   const double tuck=span(q,.11,.385,.43,.68);
   pivot=pivot+Pt{guide.x*.365,guide.y*.30}*(z*tuck);
   depth=armDepth(wrist,pivot,z,blend(forward(guide),baseline,lift),lift);
   return wrist;
 }

 // Fold the arm toward the face. Rotate both cloth panels in their
 // own bases to keep the plaid facing out.
 void openArm(Rig& rig,const SceneFrame& s,const Pose& p,int side,Pt goal){
   const double sign=side?1.:-1.;
   const double q=s.contact,delay=side?.21:-.21;
   const double f=q+delay*q*(1.-q);
   auto at=[&](int mesh,int k){return anchor(rig,mesh+side,k);};
   const Pt base=at(3,126),seam=at(3,27),elbow=at(37,126),hand=at(56,17);
   const Pt fore=hand-elbow,down=at(56,24)-at(56,10);
   const Pt shoulder=lerp(base,socket(rig,side),ease(.025,.69,f));
   auto length=[](Pt v){return std::hypot(v.x,v.y);};
   auto angle=[=](Pt v){return atan2(sign*v.x,-v.y);};
   const double z=s.zoom;
   const double tap=(side?act::poke(s.t,1):act::poke(s.t,0)+act::poke(s.t,2))*ease(.34,1.,f);
   const double free=ease(0,.156,f);
   Pt pivot,wrist;
   if(s.id==Scene::Hair){
     wrist=brushArm(s,socket(rig,side),elbow,fore,goal,pivot,rig.depth[side]);
   }else if(s.id==Scene::Rest){
     // Bend in front of the ribs. As the palm turns in, the forearm
     // points towards the viewer and shortens in the drawing. Its
     // projected tip crosses the elbow on the inside of the arm.
     const Pt bend{54.,-151.};
     const Pt start=lerp((elbow-base)*(1./z),{-22.,135.},free);
     const Pt folded=(goal-shoulder)*(1./z)-bend;
     const double rest=1.-q;
     // The elbow opens only a little, and rises after the wrist.
     const double room=blend(start.x,-77.,1.-rest*rest*rest*rest);
     const Pt offset{blend(room,folded.x,ease(.46,1.,q)),
                     blend(start.y,folded.y,q*q)};
     pivot=shoulder+offset*z;
     const Pt down=lerp(fore*(1./z),{-82.,130.},free);
     const Pt forward{126.,24.},inward{55.,-112.};
     wrist=pivot+(down*(rest*rest*rest)+forward*(3.*q*rest*rest)+
                  inward*(3.*q*q*rest)+bend*(q*q*q))*z;
   }else{
     // Solve back from the authored fingertip. Take up the extra
     // reach along the forearm and let the elbow follow only the
     // sideways component. This keeps the cuff angle at all three taps.
     const Pt reach{sign*(62*tap-44.),-110.-26.*tap};
     const Pt axis=reach*(1./length(reach));
     const double cuff=atan2(axis.x,-axis.y)+sign*pointFlex;
     const Pt back=indexTip(side).turn(cuff+pointTurn(s.t,side,cuff))*(pointReference-pointScale);
     const Pt end=reach+axis*(back.x*axis.x+back.y*axis.y);
     const Pt joint=goal+(back-end)*z;
     // On the approach the forearms pass in front of the waist. The
     // wrist comes toward the viewer first, before the index aims up.
     const double u=f-.62*f*(1.-f);
     const double upper=blend(blend(angle(elbow-base),2.92,free),angle(joint-shoulder),u);
     const double l1=blend(blend(length(elbow-base),137*z,free),length(joint-shoulder),u);
     pivot=shoulder+Pt{0,-l1}.turn(sign*upper);
     const Pt start=lerp(fore*(1./z),{sign*68.,134.},free);
     const double swing=ease(0.,1.,f);
     const double angleFrom=M_PI-atan2(sign*start.x,start.y);
     const double angleTo=2.*M_PI+atan2(sign*end.x,-end.y);
     const double theta=blend(angleFrom,angleTo,blend(swing,f,.59));
     const double radius=blend(length(start),length(end),swing)-79.*sin(M_PI*f);
     const Pt offset=Pt{0.,-radius}.turn(sign*theta);
     wrist=pivot+offset*z;
     const double lift=span(f,.05,.415,.54,.94);
     const double base=blend(forward(offset),blend(forward(start),forward(end),f),lift);
     rig.depth[side]=armDepth(wrist,pivot,z,base,lift);
   }
   const double lower=angle(wrist-pivot);
   const double roll=sign*lower-atan2(fore.x,-fore.y);
   const double raised=s.id==Scene::Hair?ease(.52,.95,f)*ease(72,135,(shoulder.y-goal.y)/z):0.;
   const Pt join=pivot+lerp((seam-elbow).turn(roll)*(1.-.57*free),(shoulder-pivot)*.12,raised);
   const Pt cuffAxis=down.turn(roll);
   const double correction=sign*lower-atan2(-cuffAxis.x,cuffAxis.y);
   const double turn=roll+free*atan2(sin(correction),cos(correction));
   auto rotate=[](Pt local,Pt from,Pt to,double width){
     const double scale=(local.x*from.x+local.y*from.y)/std::max(1.,from.x*from.x+from.y*from.y);
     const double r=atan2(to.y,to.x)-atan2(from.y,from.x);
     return (local-from*scale).turn(r)*width+to*scale;
   };
   for(int mesh:{3+side,37+side,39+side,56+side,52+2*side,53+2*side}){
     const auto& m=rig.shapes[mesh];
     for(int j=0;j<m.n;j++){
       auto& a=rig.stream[m.firstVertex+j];const auto pt=screen(a);
       const double fit=ease(.1,.65,f);
       if(mesh==3+side){
         const double cap=ease(6,11,j/11);
         const double width=1.-(.12+.085*cap)*fit-.23*raised*(1.-cap);
         place(a,shoulder+rotate(pt-base,seam-base,join-shoulder,width));
       }else if(mesh==37+side||mesh==39+side){
         const double along=(mesh==37+side?-24.:78.)+17*(j/11);
         const double hem=ease(142,12,along);
         const double edge=std::abs((j%11)-5)*.2;
         // The knit stays against the wrist as the loose outer edge
         // falls back. The shade uses the same material coordinates.
         Pt local=rotate(pt-hand,fore,wrist-pivot,1.-(.13+.09*hem)*fit);
         local.y+=fit*hem*edge*edge*8.*z;
         place(a,wrist+local);
       }else{
         const double size=mesh==56+side?1.-.17*fit:1.;
         place(a,wrist+(pt-hand).turn(turn)*size);
       }
     }
   }
   const double fold=p[side?FoldL:FoldR]*.01;
   dailySleeve(rig,s,side,fold);
   // Only the resting cheek uses the original join between panels.
   // A depth-solved elbow must not be dragged back to the old seam.
   const double joined=1.-ease(.065,.175,fold);
   if(joined>0&&f>0&&s.id==Scene::Rest){
     for(int mesh:{37+side,39+side}){
       const auto& m=rig.shapes[mesh];
       const int start=mesh==37+side?8:2;
       for(int k=11*start;k<m.n;k++){
         auto& v=rig.stream[m.firstVertex+k];
         const int row=k/11-start;
         const Pt to=at(3,11*row+k%11);
         const double w=joined*ease(0.,6.,row);
         place(v,lerp(screen(v),to,w));
       }
     }
   }
   raisedHand(rig,s,side,fold);
 }
 void routine(Rig& rig,const SceneFrame& s,const Pose& p){
   const double t=s.t;
   const Pt bridge=(anchor(rig,22,73)+anchor(rig,22,94))*.5;
   const auto axis=anchor(rig,22,82)-anchor(rig,22,64);
   const double lean=atan2(axis.y,axis.x);
   auto head=[&](Pt v){return bridge+v.turn(lean);};
   auto shape=[&](int id,auto move){
     const auto& m=rig.shapes[id];
     for(int i=0;i<m.n;i++){
       auto& v=rig.stream[m.firstVertex+i];
       const Pt local=(screen(v)-bridge).turn(-lean);
       place(v,head(move(local)));
     }
   };
   if(oneHand(s.id)){
     // Both cup hands share the tea channel. Keep the far arm's rest mesh.
     for(int id:{42,49}){
       const auto& m=rig.shapes[id];
       for(int i=0;i<m.n;i++)rig.stream[m.firstVertex+i].alpha=0;
     }
   }
   if(s.id==Scene::Hair){
     const daily::Brush brush(t);
     const double hold=s.alpha*ease(.71,1.28,s.remainingTime);
     // Carry the little points over the eyebrow first. The temple and
     // the loose end move later, and take longer to settle after release.
     const double fringe=hold*(span(t,1.60,2.13,2.22,2.84)-.12*beat(t-2.88,.15));
     const double temple=hold*(span(t,1.79,2.41,2.67,3.25)-.10*beat(t-3.33,.17));
     const double end=hold*(span(t,1.94,2.66,2.78,3.46)-.16*beat(t-3.56,.19)+.05*beat(t-3.88,.19));
     // Follow the moving finger pads in the tilted head frame. Only
     // short locks near the contact move, leaving the roots undisturbed.
     const Pt pad=brush.fingertip();
     const double press=hold*span(t,1.55,1.82,2.40,2.86);
     auto root=[&](Pt v){
       const double brow=span(v.x,-226,-118,-78,-12)*span(v.y,-186,-76,-35,5);
       const double side=span(v.x,-270,-186,-132,-66)*span(v.y,-135,-27,134,230);
       const double lift=press*beat(v.x-pad.x-9.,43.)*beat(v.y-pad.y,51.);
       return v+Pt{-22,-8}*(fringe*brow)+Pt{-19,2}*(temple*side)+Pt{-4,-8}*lift;
     };
     // These layers overlap at the brow and the green streak. Leave
     // the glasses, lashes, iris and the crown in their own frame.
     for(int id:{5,9,10,21})shape(id,root);
     shape(6,[&](Pt v){
       const double tip=ease(91,303,v.y);
       return root(v)+Pt{-54.,-25.}*(end*tip);
     });
     for(int id:{5,6,9,10,21}){
       const auto& lock=rig.shapes[id];
       for(int k=0;k<lock.n;k++){
         auto& v=rig.stream[lock.firstVertex+k];
         const Pt d=(screen(v)-bridge).turn(-lean)-pad;
         v.shade=.30*press*beat(d.x+7.,36.)*beat(d.y-28.,38.);
       }
     }
     // Aim for the brow directly. The fingers still open on the way
     // there, but the elbow need not visit the temple before contact.
     daily::Brush target=brush;
     target.reach=1.;
     const Pt tip=combFinger({3,-75},1,target).turn(target.angle())*dailyScale;
     // While the wrist points forward the original image ray controls
     // the drape. Take up the extra finger length on the final approach.
     const double size=blend(1.,HandView::handSize,ease(.53,.93,s.contact));
     openArm(rig,s,p,0,head(target.fingertip())-tip*size);
   }else if(s.id==Scene::Rest){
     // Plant the wrist relative to the shoulder before the head leans
     // into it. Only the cheek yields as the gaze wanders and comes back.
     const double weight=daily::load(t)*ease(.81,1,s.contact);
     shape(5,[&](Pt v){
       const double pad=span(v.x,-146,-109,-82,-25)*span(v.y,24,65,93,124);
       return v+Pt{5,-6}*(pad*weight);
     });
     const Pt palm=socket(rig,0)+Pt{33.-3*weight,-65.+3*weight};
     openArm(rig,s,p,0,palm);
   }
 }

 void encore(Rig& rig,const SceneFrame& s,const Pose& pose){
   const double t=s.t,z=s.zoom,q=s.contact;
   const Pt bridge=(anchor(rig,22,73)+anchor(rig,22,94))*.5;
   const auto axis=anchor(rig,22,82)-anchor(rig,22,64);
   const double lean=atan2(axis.y,axis.x);
   auto head=[&](Pt v){return bridge+v.turn(lean)*z;};
   // Widen the lids inside the rim, leaving the lenses and frame fixed.
   if(s.id==Scene::Book&&!s.desk){
     const double open=act::notice(t)*s.alpha;
     for(int side:{0,1}){
       const auto eye=head({side?72.:-72.,-2});
       for(int id:{11,12,13,14}){
         auto m=rig.shapes[id+5*side];
         for(int j=0;j<m.n;j++){
           auto& v=rig.stream[m.firstVertex+j];
           auto d=(screen(v)-eye).turn(-lean);
           d.y*=1.+.19*open;
           place(v,eye+d.turn(lean));
         }
       }
     }
   }
   auto body=[&](double x,double y){return Pt{440+s.dx,1495+s.dy}+Pt{x,y-1495}*z;};
   // When interrupted at the face or headset, lower the object to
   // chest height while the palms are still closed. Leave room for
   // the cuff to roll, even if the next menu choice arrives mid-lift.
   const double raised=ease(.61,1.29,s.remainingTime);
   const double show=ease(.225,.823,q);
   if(s.id==Scene::Ring)draw(Back,Tile::Mat,{440,1464});
   const double air=s.id==Scene::Football?act::jump(t):0.;
   if(s.id!=Scene::Scroll)draw(Back,Tile::Shadow,{440+s.dx,1496},(.63*z+.11)*(1.-.17*air),0,.7-.26*air);
   if(s.id==Scene::Ring){
     const double effort=act::squeeze(t),sit=act::sit(t);
     const double rx=168.-58.*effort,ry=act::longRadius(rx);
     const double angle=.038*wave(t,.48)+.045*wave(t,.71)*effort+.084*sit;
     const double pitch=.19+.12*effort+.95*sit+.23*(1.-q);
     const double depth=cos(pitch);
     const Pt center=body(11*wave(t,.41)*effort+10*sit,767+act::pressDown(t)+349*sit+11*act::pant(t)+4*wave(t,.76)+117*(1.-q));
     auto at=[&](Pt v){return center+v.turn(angle)*z;};
     const double band=span(t,.19,.78,7.63,8.39);
     const Pt bow=head({-206,-103});
     draw(Table,Tile::BandEnd,bow,z,lean+.22*wave(t-.081,1.23)-.33*effort+.18*sit,band);
     draw(Table,Tile::Headband,head({0,-135}),z,lean,band);
     draw(Back,Tile::Flask,{735,1484},.889,0,span(t,.18,.77,7.84,8.39));
     // The tube has constant gauge, even when lowered towards the lap.
     surface(Table,Tile::Spring,88,1,show,[&](double x,double y){
       const double a=x*2.*M_PI/410.,c=cos(a),sine=sin(a);
       const Pt norm{ry*c,rx*sine};
       return at(Pt{rx*c,ry*sine*depth}+norm*(y/std::hypot(norm.x,norm.y)));
     });
     for(int i:{0,1}){
       const double sign=i?1.:-1.;
       const Pt hand=at({sign*rx,0});
       pairGrip(rig,s,hand,sign*(.72+.15*sit-.08*effort)+angle,i);
       ringHand(rig,s,i,angle,pitch,effort);
       // A local indentation follows each palm, preserving the gold caps.
       surface(Table,Tile::Handle,8,18,show,[&](double x,double y){
         const double squeeze=std::max(0.,effort)*span(y,-73.,-42.,29.,68.);
         return hand+Pt{x*(1.-.095*squeeze),y*(1.-.28*sit)}.turn(angle)*z;
       });
       draw(Front,Tile::Rush,at({sign*(rx+77),-41}),z*.77,sign*1.29,show*effort*.83);
     }
     draw(Table,Tile::Pin,at({0,ry*depth}),.91*z,angle,show);
     for(double at:{2.06,3.26,4.69,5.84}){
       const double u=(t-at)/.77;
       draw(Front,Tile::Drop,head({184+39*u,-64+142*u*u}),z*(1.4+.5*u),-.29,span(u,0,.16,.71,1));
     }
     for(double at:{5.39,6.11,6.98}){
       const double u=(t-at)/.77;
       draw(Front,Tile::Breath,head({105+151*u,86-82*u*u}),z*(.41+.73*u),-.15-u*.3,span(u,0,.19,.56,1));
     }

   }else if(s.id==Scene::Football){
     const double jump=act::jump(t),ice=act::stone(t),listen=act::listen(t);
     const double cheer=span(t,2.77,3.57,4.09,4.87);
     const double live=span(t,.11,.68,6.51,7.14);
     const double post=t-act::woodwork;
     const Pt board{440,181-23*(1.-live)};
     draw(Back,Tile::CupFinal,board,1,0,live);
     draw(Back,Tile::Score,board+Pt{-174,-50},1.+.086*beat(t-4.62,.16),0,live);
     const Pt goal=board+Pt{83,-24};
     const double rattle=post>0?.044*wave(post,8.5)*exp(-6*post):0.;
     draw(Back,Tile::Goal,goal,1,rattle,live);
     for(int j=0;j<12;j++){
       const double u=fmod(1.73*t+.638*j,1.);
       const Pt pos=board+Pt{-319+57.*j,-112.+16*wave(j,.38)};
       draw(Back,Tile::Glow,pos,.51,0,live*(.28+.68*cheer)*beat(u-.48,.19));
       draw(Back,Tile::Flash,pos,.37,0,live*beat(u-.49,.12));
     }
     const auto shot=act::Shot(t);
     const Pt ball=board+shot.pos;
     draw(Back,Tile::Shadow,board+Pt{shot.pos.x,116},.14,0,live*(1.-.54*shot.shadow),.68);
     draw(Back,Tile::BallTrail,ball,.78,post<0?-.17:M_PI-.1,live*shot.smear);
     const double hit=beat(post,.054);
     draw(Back,Tile::Ball,ball,.637+.04*hit,shot.turn,live,1.-.15*hit);
     draw(Front,Tile::Burst,goal,.56+.61*ease(-.02,.33,post),.18,span(post,-.032,.036,.115,.32));
     draw(Front,Tile::Bounce,goal,.83+.15*wave(post,4.1),.25,span(post,.08,.17,.48,.79));
     const double wear=span(t,.32,.9,6.48,7.22);
     draw(Back,Tile::HeadbandMic,bridge,z,lean,wear);
     draw(Table,Tile::Headset,bridge,z,lean,wear);
     draw(Table,Tile::Boom,head({-247,38}),z,lean+.044*wave(t,2.26)*(1.-ice),wear);
     draw(Front,Tile::Freeze,head({-103,-122}),z,lean,ice);
     for(int i:{0,1}){
       const double sign=i?1.:-1.,lift=raised*act::lift(t,i),ear=i?0.:listen*raised;
       const double quake=3.4*wave(t,2.68,i*.8)*(1.-ice);
       const double drawIn=span(t-.065*i,2.20,2.85,3.16,3.57);
       // Lead with the wrist. Both forearms stay folded below the
       // hands; the elbows do not swing out when she starts to jump.
       const Pt rest=body(sign*(149-12*drawIn+12*lift+6*ice+5*i*(1.-lift)),
                        780+quake-13*drawIn-94*lift-20*jump*raised+12*ice+4*i);
       const Pt target=lerp(rest,head({-225,111+66.*(HandView::handSize-1.)}),ear);
       const double turn=sign*(.485+.243*lift+.562*ear);
       const Pt offset=anchor(rig,48+i,62)-anchor(rig,56+i,17);
       pairGrip(rig,s,target+offset.turn(q*turn),turn,i);
       draw(Front,Tile::Rush,head({sign*294,-138}),.78,sign*1.11,cheer);
     }
     draw(Front,Tile::Drop,head({162,-48+93*ease(4.61,5.8,t)}),1.37,-.18,span(t,4.47,4.91,5.72,6.12));

   }else if(s.id==Scene::Book){
     const double shut=1.-raised*(1.-act::shut(t)),open=1.-shut,hide=act::hide(t),peek=act::peek(t);
     const double hit=beat(t-4.61,.094),flutter=act::leafLift(t),shock=s.desk?0:act::notice(t);
     const double roll=.029*wave(t,.57)+.038*flutter-.095*hit+.057*hide+.12*peek;
     const Pt tucked=head({8+54*peek,109+84*peek+4*wave(t,.93)});
     // Let the wrists start to unroll before the weight drops. In
     // the short desktop cue the covers are still open on release.
     const double lower=108*(1.-q)*(1.-q);
     const double read=ease(.32,.89,q);
     // First bring the closed volume forward, then draw it back to
     // read. Both hands, the boards and the bookmark share the spine.
     const double level=778+lower-14.*read-25*shock+6*flutter-21*hit+7*wave(t,.51);
     const Pt book=lerp(body(5*wave(t,.61),level),tucked,hide*raised);
     const double reach=27.*span(t,.57,1.18,1.59,2.19)-18.*hide+7.*flutter;
     const double scale=z*HandView::nearScale(reach*raised);
     auto at=[&](Pt p){return book+p.turn(roll)*scale;};
     const double hinge=-101*shut+4*wave(t,.45)*open;
     const double pitch=.19+.045*flutter+.066*shock-.17*hide;
     // The reader sees the insides. From here the spine is nearest,
     // the title board is at screen right and the back swings away.
     const double spine=20.+3.*open;
     // Rotate each rigid cover about the spine. The far edge comes
     // towards us as the page lifts, the supporting hand stays back.
     const double yaw[2]={blend(M_PI*.5,.50-.17*flutter,open),
                          .46*open+.035*wave(t,.57)+.068*flutter};
     auto board=[&](int i,double u,double y){
       const double side=i?1.:-1.;
       const double depth=u*200.*sin(yaw[i]);
       const double perspective=1./(1.+depth/1160.);
       return Pt{hinge+side*(spine-5)+side*200.*cos(yaw[i])*u*perspective,
                 (y*cos(pitch)-depth*sin(pitch))*perspective};
     };
     // Inside edge of the paper block. Page thickness travels from the
     // left stack to the right with each turn. No text on the outer face.
     for(int i:{0,1}){
       if(!i&&open<.008)continue;
       const double sheets=act::leaf(t,0)+act::leaf(t,1);
       const double depth=open*(i?21+6*sheets:34-6*sheets)+7*shut;
       surface(Held,Tile::GildedEdge,9,1,show,[&](double x,double y){
         double u=x/209.;
         const double arch=sin(u*M_PI);
         Pt p=board(i,u,-139);
         return at(p+Pt{(i?-8.:8.)*(1.-y/38.),-depth*(1.-y/38.)-arch*11*open});
       });
     }
     draw(Held,Tile::GildedEdge,at({hinge-spine,-151}),.55*scale,roll,show*open,(spine+1)/57.);
     // Each leaf springs up from behind the top edge and travels over
     // the spine. The covers naturally occlude the foot of the page.
     for(int i:{0,1}){
       const double f=act::leaf(t,i),lift=sin(M_PI*f);
       if(lift<.005||open<.005)continue;
       surface(Held,Tile::Paper,13,3,show*open*ease(0.,.14,lift),[&](double x,double y){
         const double u=x/200.,v=y/94.;
         const double bend=f+.135*(u-.53)*lift;
         Pt p=lerp(board(0,u,-139),board(1,u,-139),.5-.5*cos(M_PI*bend));
         p.x+=24*lift*u*v;
         p.y-=16+(5+41*u+21*sin(M_PI*u))*lift+9*sin(M_PI*u)-v*(47+lift*24);
         return at(p);
       });
     }
     const double swing=.23*wave(t-.06,.72)+.22*flutter-.76*beat(t-4.69,.154)+.48*beat(t-4.93,.162)-roll;
     const Pt knot=at({hinge+16,115});
     draw(Held,Tile::Ribbon,knot,scale,swing,show);
     draw(Held,Tile::Tassel,knot+Pt{0,100*scale}.turn(swing),scale,swing+.21*wave(t-.15,1.47),show);
     for(int i:{0,1}){
       if(!i&&open<.008)continue;
       surface(Held,i&&!s.desk?Tile::Binding:Tile::Endboard,8,2,show,[&](double x,double y){
         return at(board(i,.5+(i?x:-x)/208.,y));
       });
     }
     draw(Held,Tile::BindingSide,at({hinge,0}),scale*cos(pitch),roll,show,spine/(22*cos(pitch)));
     for(int side:{0,1}){
       const double sign=side?1.:-1.;
       const double turn=side?0.:flutter;
       // Rest the fingers above centre on the low book. Slide back
       // towards the middle as the covers rise in front of the face.
       const double height=16.+10*hide-38.*read*(1.-hide*raised);
       Pt edge=board(side,1.,height-13*turn);
       if(!side){
         // The back cover already carries its opening angle. Applying
         // it a second time makes the hand drift across the artwork.
         edge.x+=9.*shut;
         edge.y=blend(height,edge.y,open);
       }
       edge.x-=sign*(side?12.:15.*open);
       pairGrip(rig,s,at(edge),roll,side);
       bookHand(rig,s,side,roll);
       draw(Front,Tile::Rush,at({sign*172.,-98}),.76*z,roll+sign*1.12,beat(t-4.67,.146));
       draw(Front,Tile::Breath,head({sign*(214.+37*hide),-88-26*wave(t,.89,side*.7)}),.53,1.4*sign,hide*(1.-peek));
     }
     if(s.desk){
       for(int i=0;i<3;i++){
         const double f=(t-2.37-.095*i)/.65;
         draw(Front,Tile::GoldDust,at({170+24.*i,-92-69*f+18*i}),.65+.24*wave(f,.5),f*1.8,span(f,0,.19,.56,1));
       }
       return;
     }
     for(int i=0;i<4;i++){
       const double f=(t-4.57-.035*i)/.51,sign=i%2?1.:-1.;
       draw(Front,Tile::GoldDust,at({sign*(69.+123*f),-146-88*f+66*f*f-26*(i/2)}),
            .8+.37*wave(f,.5),f*1.6,span(f,0,.09,.45,1));
     }

   }else if(s.id==Scene::Scroll){
     const double first=daily::swipe(t,0),second=daily::swipe(t,1);
     const double smile=span(t,3.26,3.77,4.07,4.61);
     const double angle=.039*wave(t,.36)+.064*(first-second)-.089*smile;
     const Pt cell=body(6*wave(t,.28)-9*smile+7*(first-second),765+6*wave(t,.5)-7*(first+second)-20*smile+126*(1.-q));
     constexpr double size=.73;
     auto phone=[&](Pt v){return cell+v.turn(angle)*size;};
     // The charm trails the moving corner, then swings back once.
     auto trail=[](double u){return daily::swipe(u,0)-daily::swipe(u,1);};
     const double swing=.067*wave(t-.12,.95)+.32*trail(t-.13)-.17*trail(t-.44);
     const double visible=ease(.30,.60,q);
     const Pt loop=phone({48,133});
     draw(Held,Tile::Strand,loop,size,swing,visible);
     draw(Held,Tile::Gem,loop+Pt{0,88*size}.turn(swing),size,swing+.16*wave(t,1.28),visible);
     // Stagger the two grips. The lower hand supports the rounded
     // corner and counters a stroke with a small delayed squeeze.
     const Pt grips[]={phone({-89.,50.-1.5*first}),phone({87.,91.-1.5*second})};
     draw(Held,Tile::Phone,cell,size,angle,visible);
     for(int i:{0,1}){
       const double sign=i?1.:-1.;
       const double brace=i?-.247+.035*first:-.03*second;
       pairGrip(rig,s,grips[i],angle+sign*.51+brace,i);
       const double fold=pose[i?FoldL:FoldR]*.01;
       dailySleeve(rig,s,i,fold);
       raisedHand(rig,s,i,fold);
     }
   }else if(s.id==Scene::Reply){
     const double wait=s.desk?0:act::stunned(t),buzz=s.desk?span(t,1.27,1.42,1.68,1.88):span(t,2.63,2.74,3.02,3.23);
     const double reread=span(t,4.43,4.92,5.26,5.82);
     const double angle=-.072+.047*buzz*wave(t,5.16)+.189*wait-.15*reread;
     const Pt cell=body(-7+12*wait,722+6*wave(t,.41)+27*wait-71*reread-(s.desk?0:24*beat(t-3.07,.165))+140*(1.-q));
     auto mobile=[&](Pt v){return cell+v.turn(angle)*z;};
     draw(Held,Tile::Phone,cell,z,angle,show);
     const Pt tether=mobile({48,133});
     const double swing=.125*wave(t,.92)+.34*beat(t-3.18,.33)*wave(t,2.71)+.26*wave(t-.28,.94)*reread;
     draw(Held,Tile::Strand,tether,z,swing,show);
     draw(Held,Tile::Gem,tether+Pt{0,88*z}.turn(swing),z,swing+.16*wave(t-.08,1.33),show);
     for(int i:{0,1}){
       const double sign=i?1.:-1.;
       pairGrip(rig,s,mobile({sign*83,37}),angle+sign*.51,i);
       raisedHand(rig,s,i,rig.fold[i]);
       draw(Front,Tile::Rush,mobile({sign*143,-84}),.64,sign*1.18,buzz);
     }
     if(s.desk)return;
     // Typing, arrival, a beat of silence, then the reaction. All text
     // and identity are part of the illustration, never live messages.
     const double enter=ease(1.18,1.76,t),exit=ease(6.02,6.71,t);
     const double sent=ease(2.72,2.92,t),pop=beat(t-2.92,.129);
     const double scale=.78+.209*enter+.066*pop+.044*beat(t-1.78,.12)-.26*exit;
     const Pt text{440,174+61*(1.-enter)+4*wave(t,.41)-9*pop-37*exit};
     const double active=enter*(1.-exit);
     draw(Front,Tile::Text,text,scale,0,active);
     for(int j=0;j<3;j++){
       const double lift=std::max(0.,wave(t-.117*j,1.39));
       draw(Front,Tile::Typing,text+Pt{18.+54*j,30-19*lift}*scale,scale*(.8+.27*lift),0,active*(1.-sent));
     }
     draw(Front,Tile::Message,text+Pt{58.,23+24*(1.-sent)}*scale,scale,0,sent*active);
     draw(Front,Tile::Freeze,head({-109,-119}),z*(.75+.26*wait),lean,wait);
     for(int i=0;i<4;i++){
       const double sign=i%2?1.:-1.,u=(t-3.14-.52*i)/1.81;
       const Pt pos{440+sign*(169+140*u+21*wave(u,1.33)),912-579*u};
       const double size=.69+.24*u+.08*wave(u,1.17,i);
       const double a=span(u,0,.20,.69,1)*.93;
       surface(Back,Tile::Wisp,2,11,a,[&](double x,double y){
         const double tail=ease(15,122,y);
         Pt local{-sign*x+33*wave(u-.0011*y,1.81,i)*tail,y* (1.+.16*tail*wave(u,1.46))};
         return pos+local.turn(.19*sign+.21*wave(u,.91))*size;
       });
       for(int j:{0,1})draw(Back,Tile::GoldDust,pos+Pt{-sign*(51+23.*j),62+93*u+28*j},.4+.18*j,2*u,a*.72);
     }

   }else if(s.id==Scene::Echo){
     for(int i:{0,1}){
       const double push=i?act::poke(t,1):act::poke(t,0)+act::poke(t,2);
       const double sign=i?1.:-1.;
       openArm(rig,s,pose,i,body(sign*(135+97*push),750-39*push+5*wave(t,.74,i)));
     }
     draw(Front,Tile::Steam,head({150,-141}),.69+.13*wave(t,1.63),.21,span(t,1.13,1.64,4.58,4.94));
   }
 }

 // Scale the painted meshes in their own plane about a common pin.
 // Keep the far thumb, profile and knuckles registered at the handoff.
 static void sizeMesh(Rig& rig,int id,Pt pin,double size){
   if(size==1.)return;
   const auto& m=rig.shapes[id];
   for(int k=0;k<m.n;k++){
     auto& v=rig.stream[m.firstVertex+k];
     place(v,pin+(screen(v)-pin)*size);
   }
 }
 static void sizeGrip(Rig& rig,int side,int hand,bool cup=false){
   // During the roll onto the cup, scale the narrow and dorsal
   // profiles together before transferring the pivot to the glass.
   const double closed=cup?ease(.18,.45,rig.fold[side]):1.;
   const Pt wrist=anchor(rig,56+side,17);
   const Pt pin=lerp(wrist,anchor(rig,hand,62),closed);
   const double size=blend(1.,HandView::handSize,ease(.0,.13,rig.fold[side]));
   sizeMesh(rig,hand,pin,size);
   sizeMesh(rig,hand-7,pin,size);
   if(cup)for(int id:{52+2*side,53+2*side})sizeMesh(rig,id,pin,size);
 }
 void prepare(Rig& rig,const SceneFrame& s,const Pose& p){
  for(auto& v:fx)v.clear();
  alpha=s.alpha;
  // The open hands also appear in the hop, the pout and the nod.
  // Ease in from the original standing pose. At a profile change the
  // narrow palm and the articulated fingers must already agree.
  const bool cup=!s.visible()&&p[Tea]>0;
  const bool custom=s.visible()&&(s.id==Scene::Reply||s.id==Scene::Scroll||s.id==Scene::Garden);
  if(!cup&&!custom){
    const double rest=s.visible()?0.:std::max({p[Lift],p[Doze],p[Puff],p[Startle]});
    for(int i:{0,1}){
      const double fit=ease(0.,.12,rig.fold[i]);
      const double show=std::max(fit,ease(.0,.65,rest));
      if(!show)continue;
      const Pt wrist=anchor(rig,56+i,17);
      const double size=blend(1.,HandView::handSize,show);
      for(int id:{52+2*i,53+2*i})sizeMesh(rig,id,wrist,size);
      if(rest>0.)sizeMesh(rig,56+i,wrist,blend(1.,HandView::sleeveWidth,ease(0.,.65,rest)));
    }
  }
  if(!s.visible()){
    waveArm(rig,p);
    cupHands(rig,.01*p[Tea]);
    if(p[Adjust]>0){
      turnPalm(rig,0,46);
      glassesArm(rig,0,s);
    }
    if(p[Think]>0){
      turnPalm(rig,0,47);
      sizeMesh(rig,47,anchor(rig,47,15),HandView::handSize);
    }
    if(p[Flower]>0){turnPalm(rig,0,50);sizeGrip(rig,0,50);}
    if(p[Tea]>0)for(int i:{0,1})sizeGrip(rig,i,48+i,true);
    return;
  }
  // Reuse the original 58-piece rig. The two props in the daily clips
  // are replaced only while staging a scene. Hit testing sees this pose.
  for(int i=0;i<58;i++){
   auto& m=rig.shapes[i];
   for(int k=0;k<m.n;k++){
    auto &v=rig.stream[m.firstVertex+k];
    if(i==44||i==45||(s.id==Scene::Garden&&(i==41||i==48)))v.alpha=0;
    auto pt=Pt{440+s.dx,1495+s.dy}+(screen(v)-Pt{440,1495})*s.zoom;
    if(s.id==Scene::Ring)pt=seated(pt,s,i);
    if(s.id==Scene::Fireworks){
      const double bend=show::crouch(s.t)*s.alpha*ease(1450,1110,pt.y);
      const Pt anchor{440+s.dx,1450+s.dy};
      pt=anchor+(pt-anchor).turn(-.137*bend)+Pt{0,23*bend};
    }
    place(v,pt);
   }
  }
  if(Clavicle::beforeHands(s.id))shoulders(rig,s);
  switch(s.id){
   case Scene::Rain:rain(rig,s);break;
   case Scene::Garden:garden(rig,s);break;
   case Scene::Game:game(rig,s);break;
   case Scene::Song:song(rig,s,p);break;
   case Scene::Fireworks:fireworks(rig,s);break;
   case Scene::Polish:polish(rig,s);break;
   case Scene::Hair:case Scene::Rest:
     routine(rig,s,p);break;
   case Scene::Scroll:case Scene::Ring:case Scene::Football:case Scene::Book:case Scene::Reply:case Scene::Echo:
     encore(rig,s,p);
     if(s.id==Scene::Football)for(int i:{0,1})raisedHand(rig,s,i,p[i?FoldL:FoldR]*.01);
     break;
   default:break;
  }
  if(s.id==Scene::Garden||s.id==Scene::Song){
    turnPalm(rig,0,50,s.contact);
    sizeGrip(rig,0,50);
  }
  if(s.id==Scene::Garden){
    turnPalm(rig,1,49,s.contact);
    sizeGrip(rig,1,49);
  }
  if(s.id==Scene::Polish||s.id==Scene::Game)for(int i:{0,1}){
    turnPalm(rig,i,48+i,s.contact);
    if(s.id==Scene::Game)sizeGrip(rig,i,48+i);
  }
  if(s.id==Scene::Polish||(s.id==Scene::Fireworks&&s.t>=show::launch)){
    for(int side:{0,1}){
      tuck(rig,s,side,p[side?FoldL:FoldR]*.01);
      if(s.id==Scene::Fireworks)wish(rig,s,side);
      else glassesArm(rig,side,s);
    }
  }
 }
};
}
