#pragma once
#include "Vignettes.hpp"
#include "StageAtlas.hpp"

namespace tea {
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
 template<class Map> void surface(Layer layer,Tile tile,int nx,int ny,double opacity,Map position){
   if(tile!=Tile::CheerBack&&tile!=Tile::RainGrip&&tile<Tile::Sweep)opacity*=alpha;
   if(opacity<.002)return;
   const auto &c=cuts[int(tile)];
   auto vertex=[&](int x,int y){
     const double u=double(x)/nx,v=double(y)/ny;
     Vertex p{0,0,float(c.u+c.du*u),float(c.v+c.dv*v),float(std::min(1.,opacity))};
     place(p,position(c.x+c.w*u,c.y+c.h*v));return p;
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
   const bool garden=s.id==Scene::Garden;
   const bool clean=s.id==Scene::Polish;
   const bool palm=game||side||clean||(s.id==Scene::Fireworks&&s.t>=show::launch);
   const int hand=palm?48+side:50,thumb=palm?41+side:43;
   const Pt origin=screen(rig.stream[rig.shapes[hand].firstVertex+5*11+7]);
   const double q=s.contact;
   const Pt center=lerp(origin,target,q);
   // Share the folded arm's reach, especially when lifting the umbrella,
   // with the upper panel. The shoulder seam never moves.
   const double carry=clean?.57:s.id==Scene::Fireworks?.61:.32*(1.-ease(80,133,std::hypot((center-origin).x,(center-origin).y)));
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
       double w=sleeve?std::clamp((208-cloth)/196.,0.,1.):1.;
       auto local=screen(v)-origin;
       if(sleeve)w=carry+(1-carry)*w;
       if(mesh==3+side){place(v,screen(v)+(center-origin)*(carry*ease(12,3,j/11)));continue;}
       // A load turns the opening of the bell sleeve with the knit cuff.
       // Relax the roll towards the elbow to keep the seam on the upper arm.
       double roll=1.;
       if(garden){
         if(sleeve)roll=ease(199,8,cloth);
       }else if(sleeve||mesh==56+side)roll=(game?.35:.79)*(sleeve?.32*w:1.);
       double twist=angle*q*roll;
       Pt d=local.turn(twist);
       if(game&&mesh==hand){
        // Index leads the other fingers by a fraction of a keystroke.
        double u=double(j%11)/10,vv=double(j/11)/13;
        d.y+=q*ease(.70,.94,u)*((side?4.:8.)*press(s.t-.048*vv,side)-3);
       }
       place(v,origin+d+(center-origin)*w);
     }
   }
   return center;
 }
 // Use one transform for each half of the sleeve. Set the elbow
 // below the shoulder, with a little lateral room for a folded forearm.
 Pt pairGrip(Rig& rig,const SceneFrame& s,Pt target,double turn,int side){
   auto at=[&](int id,int j){return anchor(rig,id,j);};
   const double z=s.zoom,q=s.contact,sign=side?1.:-1.;
   const Pt shoulder=at(3+side,126),seam=at(3+side,27),elbow=at(37+side,126);
   const bool umbrella=s.id==Scene::Rain;
   const bool scroll=s.id==Scene::Scroll;
   const double seat=scroll?ease(.04,.68,q):0.;
   const Pt socketAt=scroll?lerp(shoulder,socket(rig,side),seat):shoulder;
   const int hand=umbrella?50:48+side,thumb=umbrella?43:41+side;
   // Settle the fingers over the object before lifting its weight.
   const bool carrying=s.id==Scene::Ring||s.id==Scene::Book||s.id==Scene::Reply||s.id==Scene::Scroll;
   const double reach=carrying?blend(q,1.,ease(.09,.72,q)):q;
   const Pt wrist=at(56+side,17),palm=at(hand,62);
   Pt grasp=lerp(palm,target,reach);
   double twist=q*turn;
   Pt cuff=grasp+(wrist-palm).turn(twist);
   if(scroll)cuff=lerp(cuff,grasp+Pt{sign*16,53}.turn(turn-sign*.51),ease(.16,.78,q));
   const Pt fore=elbow-wrist;
   Pt joint;
   double roll;
   if(umbrella){
     // Rotate the folded forearm about the elbow rather than passing
     // the wrist through it when the hand turns from down to up.
     const Pt held=target+Umbrella::wrist.turn(turn)*z;
     const double take=ease(1.92,3.32,s.t);
     const Pt goal=shoulder+Pt{-44.-23.*take,158.+2.*take}*z;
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
     cuff=joint+Pt{0,-blend(length(fore),blend(89.*z,length(folded),steering),q)}.turn(bend);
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
   const Pt join=joint+(seam-elbow).turn(.38*roll);
   auto map=[](Pt d,Pt from,Pt to){
     return d+(to-from)*((d.x*from.x+d.y*from.y)/std::max(1.,from.x*from.x+from.y*from.y));
   };
   for(int id:{3+side,37+side,39+side,thumb,hand,52+2*side,53+2*side,56+side}){
     auto& m=rig.shapes[id];
     for(int k=0;k<m.n;k++){
       auto &v=rig.stream[m.firstVertex+k];const Pt pt=screen(v);
       if(id==3+side)place(v,socketAt+map(pt-shoulder,seam-shoulder,join-socketAt));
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
   const double t=s.t,shop=1-ease(2.31,3.26,t);
   const Umbrella u(t,parasol(t));
   const double q=s.contact,z=s.zoom;
   const Pt palm=pairGrip(rig,s,u.grip,u.angle,0);
   const double opacity=blend(1.,ease(.836,.998,q),ease(1.88,1.95,t))*ease(.64,.97,s.remainingTime);
   // Use the same back of the hand from the first touch through
   // release. The thumb is behind the shaft; all four fingers curl
   // around its near side. Keep the wrist seated inside the cuff.
   const double skin=ease(.31,.656,q);
   const double curl=ease(.829,1.,q)*ease(1.65,1.88,t);
   const double spread=ease(.42,.882,q);
   const Pt base=anchor(rig,56,17)-palm;
   const double r=atan2(-base.x,base.y)-atan2(-Umbrella::wrist.x,Umbrella::wrist.y);
   // During the turn the hand first presents its narrow edge.
   // Project the width about the cuff, keeping that seam stationary.
   const double cant=atan2(-Umbrella::wrist.x,Umbrella::wrist.y);
   const Pt root=base.turn(-r)*(1./z);
   auto hand=[&](Pt p){
     Pt d=(p-root).turn(-cant);
     d.x=blend(.53,1.,spread)*d.x;
     d.y=blend(.82,1.,spread)*d.y;
     return palm+(root+d.turn(cant)).turn(r)*z;
   };
   for(int id:{43,50,52,53}){
     const auto& m=rig.shapes[id];
     for(int i=0;i<m.n;i++)rig.stream[m.firstVertex+i].alpha*=1.-ease(.24,1.,skin);
   }
   const double weather=1-ease(5.43,6.12,t);
   draw(Back,Tile::Market,{437,1474+53*(1-shop)},1-.05*(1-shop),0,shop);
   draw(Back,Tile::Pool,{440,1471},.98,0,.97);
   draw(Back,Tile::Shadow,{440+s.dx,1499},.59,0,.74);
   draw(Back,Tile::Rack,{184,1435},1.015,0,shop);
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
   draw(Table,Tile::RainThumb,hand({-6*(1.-curl),0}),z,r-.18*(1.-curl),skin*spread);
   draw(Held,Tile::Shaft,u.grip,u.shaft,u.angle,opacity,.84/u.shaft);
   draw(Held,Tile::Folded,u.hub,1,u.angle,opacity*(1-ease(.01,.19,u.open)));
   draw(Held,Tile::Dome,u.hub,u.height,u.angle,opacity*ease(.01,.16,u.open),u.width/u.height);
   draw(Held,Tile::Hook,u.grip,.81,u.angle,opacity);
   draw(Front,Tile::Crook,u.grip,.81,u.angle,opacity);
   if(skin>.001){
     const Pt slack=root-Umbrella::wrist;
     surface(Held,Tile::RainGrip,12,15,ease(0.,.78,skin),[&](double x,double y){
       const double tip=ease(-19,26,x);
       const double open=spread*(1.-curl)*tip;
       const Pt local=Pt{x+11*open,y+(y*.15-3.)*open}+slack*ease(7.,49.,y);
       return hand(local);
     });
   }
   for(int i=0;i<4;i++){
     const double q=fmod(t*1.51+i*.427,1.),when=t-q/1.51;
     const Umbrella from(when,parasol(when));
     draw(Front,Tile::Drop,from.tip(i)+Pt{0,340*q*q},.66,0,
          weather*opacity*ease(.94,1,from.open)*span(q,0,.13,.5,.94));
   }
   draw(Front,Tile::Flash,u.hub+Pt{217,83}.turn(u.angle),.66+.34*u.open,0,opacity*beat(t-3.43,.288));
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
   const Pt palm=grip(rig,s,watering(t),angle*.82-.258-1.1*reach);
   const WateringCan can{palm,angle};
   grip(rig,s,can.support()+Pt{0,191*reach},.335+.78*angle,1);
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
    draw(Table,Tile::Glow,target,.83,0,.46*press(t,i)*s.contact);
    if(!i)draw(Table,Tile::Press,target+Pt{29,13},.72,0,.93*press(t,i));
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
 // In a frontal two-hand gesture the elbows stay beside the ribs. The
 // wrists still follow the prop; shoulders do not travel with the hands.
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

 // Rotate the hand from its gesturing view to a side view as the wrists
 // turn inward. Draw behind the existing cuff, never over the knit edge.
 void wish(Rig& rig,const SceneFrame& s,int side){
   const double q=s.contact;
   if(q<=.038)return;
   auto at=[&](int i,int j){return screen(rig.stream[rig.shapes[i].firstVertex+j]);};
   const Pt wrist=at(56+side,17);
   const Pt fingers=at(48+side,62)-wrist;
   const double inward=side?-1.:1.,z=s.zoom;
   const double heading=atan2(std::abs(fingers.x),-fingers.y);
   // The palms turn edge-on as the forearms rise. Ease the fingertips
   // onto a single contact line, then close the heels of the hands.
   const double approach=blend(heading-.445,2.96*pow(1.-q,2.27),ease(.036,.194,q));
   const double scale=z*(.68+.32*ease(.25,.93,q));
   const double room=inward*(440+s.dx-wrist.x);
   const double gap=z*14*(1.-ease(.375,.815,q));
   const double target=std::clamp((room-gap)/scale,64.,126.);
   const double touch=asin(target/std::hypot(64.,110.))-atan2(64.,110.);
   const double tilt=blend(approach,touch,ease(.411,.687,q));
   const double emerge=ease(.038,.174,q);
   const double tuckAway=1.-ease(.105,.237,q);
   for(int i:{41+side,48+side,52+2*side,53+2*side}){
     const auto& mesh=rig.shapes[i];
     for(int j=0;j<mesh.n;j++)rig.stream[mesh.firstVertex+j].alpha*=tuckAway;
   }
   draw(Held,side?Tile::Wish1:Tile::Wish0,wrist,scale,inward*tilt,emerge);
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
   const Pt resting{419+48*c.across+5*wave(t,.52),747+7*wave(t,.84)+3*c.wipe*sin(c.phase)};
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
   const Pt fixed=onFrame({-137,8});
   grip(rig,s,fixed,-.30+.16*c.lift);
   const double traverse=79-151*c.across+16*cos(c.phase);
   const Pt cloth=onFrame({traverse,1+14*sin(c.phase)});
   const Pt wiping=lerp(onFrame({137,9}),cloth+Pt{36,15},c.wipe);
   const Pt palm=grip(rig,s,wiping,.32-.13*c.lift+.095*c.wipe*sin(c.phase),1);
   double roll=angle-.115+.16*cos(c.phase-.4);
   const Pt pressed=palm-Pt{36,15};
   draw(Held,Tile::Hem,pressed+Pt{-10,24},.85,roll+.20*cos(c.phase-.84),c.wipe);
   draw(Held,Tile::Kerchief,pressed,.93,roll,c.wipe);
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
   draw(Front,Tile::Wick,launch,focus*(1.-burn));
   // The hand leads the lighter and touches the tip of the fuse once.
   if(t<show::launch){
     const double bend=show::crouch(t),reach=ease(.76,1.96,t);
     const double angle=-.24+.22*bend;
     const Pt goal=show::fuse+Pt{78,23}*(1.-reach)-Pt{20,10}*ease(show::ignition,2.26,t);
     const Pt palm=grip(rig,s,goal-Pt{-110,-36}.turn(angle),.205);
     const double lighter=span(t,.92,1.40,2.19,2.46)*ease(.48,.74,s.remainingTime);
     draw(Held,Tile::Lighter,palm,1,angle,lighter);
     const Pt flame=palm+Pt{-110,-5}.turn(angle);
     const double lit=span(t,1.32,1.535,2.16,2.32)*lighter;
     draw(Front,Tile::Glow,flame+Pt{0,-28},1.,0,.43*lit);
     draw(Front,Tile::Flame,flame,.84+.071*wave(t,6.38),-.096*wave(t,4.74),lit);
   }else{
     // Anchor both cuffs in body space. The fingertips meet at the
     // sternum and settle slightly with the nod, below the chin.
     const double y=1495+s.dy-s.zoom*(727+10*beat(t-show::burst+.23,.25)-(6+2*wave(t,.58))*show::bow(t));
     for(int side:{0,1}){
       const Pt target{440+s.dx+(side?64.:-64.)*s.zoom,y};
       auto at=[&](int i,int j){return screen(rig.stream[rig.shapes[i].firstVertex+j]);};
       const Pt offset=at(48+side,62)-at(56+side,17);
       grip(rig,s,target+offset,0.,side);
     }
   }
   const double shower=span(t,2.07,2.245,2.7,2.92);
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
   const double opacity=ease(.126,.164,fold);
   if(opacity<.002)return;
   const double t=s.t,z=s.zoom,mirror=side?-1.:1.;
   const Pt wrist=anchor(rig,56+side,17);
   const Pt down=anchor(rig,56+side,24)-anchor(rig,56+side,10);
   const double cuff=atan2(-down.x,down.y);
   const double support=side?0.:span(t,.43,.91,1.89,2.54)*ease(.61,1.29,s.remainingTime);
   const double lift=act::lift(t,side)*ease(.61,1.29,s.remainingTime);
   const double press=span(t-.062*side,2.23,2.96,4.22,4.71);
   // Track the actual leading fingertip of the edge mesh (13,-58).
   // As the wrist rolls, reveal the palm's width before folding the
   // fingers. Both the thumb and the knuckles use the same projection.
   const int edge=53+2*side;
   const auto& narrow=rig.shapes[edge];
   const double cover=ease(.146,.193,fold);
   for(int j=0;j<narrow.n;j++)rig.stream[narrow.firstVertex+j].alpha*=1.-cover;
   const Pt tip=(lerp(anchor(rig,edge,14),anchor(rig,edge,23),17./23.)-wrist).turn(-cuff);
   const double face=ease(.137,.302,fold);
   if(everyday(s.id)){
     dailyHand(s,side,wrist,cuff,tip,opacity,face);
     return;
   }
   const double settle=ease(.045,.93,s.contact);
   const double flex=mirror*(.035+.102*lift-.107*support*settle-.098*(1.-settle));
   const double angle=cuff+blend(atan2(tip.x,-tip.y),flex,ease(.14,.254,fold));
   // Turning a hand changes its visible width, never its bone length.
   // The heel to knuckle distance remains fixed, even at the ear.
   constexpr double sy=.672;
   const double sx=blend(.34,.64,face);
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
 // Replace the underlying gesture only while the wrist is raised.
 void gesture(Rig& rig,const SceneFrame& s,int side){
   const double t=s.t,z=s.zoom,q=s.contact,sign=side?1.:-1.;
   const double k=ease(.33,.78,q);
   for(int mesh:{41+side,48+side,52+2*side,53+2*side}){
     const auto& m=rig.shapes[mesh];
     for(int j=0;j<m.n;j++)rig.stream[m.firstVertex+j].alpha*=1.-k;
   }
   const double roll=sign*.37;
   const Pt wrist=anchor(rig,56+side,17);
   draw(Held,side?Tile::Point1:Tile::Point0,wrist,z,roll,k);
   const Pt tip=wrist+Pt{-sign*23,-142}.turn(roll)*z;
   if(s.id==Scene::Echo){
     for(int i=side;i<3;i+=2){
       const double u=t-act::pops[i],approach=ease(-1.02,-.175,u);
       // Approach along the outside of the glasses, then drift in from
       // below the cheek. Impact and the first spark use the same point.
       const double outside=span(u,-1.14,-.69,-.34,-.031);
       const double size=.805+.076*beat(u+1.18,.135)-.074*beat(u,.085)-.38*outside;
       const double r=sign*.067*wave(t,.55)*(1.-approach);
       const double x=blend(440+sign*128,tip.x,ease(-.54,-.012,u));
       const Pt pos{blend(x,440+sign*319,outside),
                    blend(149+18*i+7*wave(t,.73),tip.y-82*size,approach)};
       draw(Front,Tile::EchoBubble,pos,size,r,span(u,-1.5,-1.20,-.024,.048));
       draw(Front,Tile::Burst,tip,.4+.9*ease(-.02,.28,u),u*.83,span(u,-.018,.044,.16,.34));
       for(int j=0;j<5;j++){
         const double ray=j*1.2566+i*.36;
         draw(Front,Tile::Flash,tip+Pt{0,-47-248*u}.turn(ray),.49+.18*wave(u,2.3),ray+u*3,span(u,0,.082,.22,.43));
       }
     }
   }
 }
 // Hold an edge, with the thumb on its far side. The lower end is
 // pinned to the moving knit cuff and the fingertips to the prop.
 void wrap(Rig& rig,const SceneFrame& s,int i,double r,bool round=false){
   const double q=ease(.402,.822,s.contact);
   if(q<=.001)return;
   const double sign=i?-1.:1.,z=s.zoom;
   const Pt hand=anchor(rig,48+i,62),wrist=anchor(rig,56+i,17);
   const Pt flex=(wrist-hand).turn(-r)*(1./z)-Pt{0,82};
   for(int id:{41+i,48+i,52+2*i,53+2*i}){
     const auto& m=rig.shapes[id];
     for(int j=0;j<m.n;j++)rig.stream[m.firstVertex+j].alpha*=1.-q;
   }
   surface(Held,round?Tile::Clasp:Tile::Cradle,2,10,ease(0.,.84,q),[&](double x,double y){
     const Pt p=Pt{x*sign,y}+flex*ease(3,82,y);
     return hand+p.turn(r)*z;
   });
 }

 // The blouse, necklace, skin of the exposed shoulder and loose cape
 // all live on mesh 2. Move the collarbone in material coordinates, then
 // take each arm socket from that same displaced grid. The belt stays put.
 void shoulders(Rig& rig,const SceneFrame& s){
   const double t=s.t,q=s.contact;
   const double chest=q*(oneHand(s.id)?3:-3);
   const auto& m=rig.shapes[2];
   for(int j=0;j<m.n;j++){
     auto& v=rig.stream[m.firstVertex+j];
     const double x=108.+652.*(j%23)/22.-440.,y=520.+998.*(j/23)/35.;
     const double sign=x>0?1.:-1.,outside=std::abs(x);
     const double f=q+sign*.21*q*(1.-q);
     const double raise=f*(.52+.48*ease(.09,.89,f));
     const double upper=ease(995,636,y),outer=ease(47,134,outside);
     double lift=0,draw=0;
     if(s.id==Scene::Scroll){
       lift=raise*(3+2*wave(t,.51));
       draw=-12*raise;
     }else if(x<0){
       lift=raise*(s.id==Scene::Rest?14-9*daily::lean(t):11+13*daily::brush(t));
       draw=raise*(s.id==Scene::Rest?-10:5);
     }
     const double drape=ease(680,848,y)*ease(1250,885,y)*ease(84,193,outside);
     // The taut fold from the armpit to the loose outer panel fans out
     // with the upper arm. It relaxes before the heavier fringe follows.
     const double pull=ease(110,176,outside)*span(y,598,704,768,952)*lift;
     Pt delta{sign*(outer*upper*draw+drape*lift*.15),-upper*(chest+outer*lift)-drape*lift*.55};
     // Keep both enamel pins rigid as the lapel slides underneath.
     const double pins=span(x,-132,-89,-27,-2)*span(y,584,651,757,849);
     delta=lerp(delta,{.16*draw,-.93*chest-.17*lift},pins);
     delta.x+=sign*.34*pull;
     delta.y-=.25*pull;
     place(v,screen(v)+delta);
   }
 }
 static Pt socket(const Rig& rig,int side){
   // The seam in the plaid sits lower than the bare shoulder.
   auto row=[&](int j){return lerp(anchor(rig,2,23*j+(side?15:6)),anchor(rig,2,23*j+(side?16:7)),side?.34:.52);};
   return lerp(row(5),row(6),side?.38:.95);
 }
 // Rotate each pose from the same edge-on fingers that leave the cuff.
 // Keep the heel seated. The distal parts close independently on contact.
 void dailyHand(const SceneFrame& s,int side,Pt wrist,double cuff,Pt tip,double opacity,double face){
   const double t=s.t,q=s.contact,sign=side?1.:-1.;
   const double close=ease(.38,.96,q);
   const double stroke=daily::brush(t);
   const double rest=daily::lean(t);
   const double twist=s.id==Scene::Hair?.12-.34*stroke:-.045-.17*rest;
   const double diff=twist-cuff;
   const double angle=cuff+blend(atan2(tip.x,-tip.y),close*atan2(sin(diff),cos(diff)),face);
   const double width=blend(.47,1.,face);
   const Tile tile=s.id==Scene::Hair?Tile::Sweep:Tile::Cheek;
   surface(Held,tile,22,29,opacity,[&](double x,double y){
     const double h=-y;
     const double finger=ease(28,75,h);
     const double late=ease(40,78,h);
     if(s.id==Scene::Hair){
       const double curl=span(t,1.47,2.14,2.54,3.05)*close;
       const double middle=ease(-6,7,x);
       x+=finger*(3.-5.4*middle)*(.65+.35*curl);
       y+=late*(4*curl*middle+3*(1.-close));
     }else{
       // Soft compression against the cheek, strongest at the little finger.
       x+=finger*rest*close*(4.1-.11*x);
       y+=finger*(.65+.018*x)*(5.4*rest*close+2*beat(t-2.13,.18));
     }
     return wrist+Pt{-sign*x*width,y}.turn(angle);
   });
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
   const Pt joint=goal+Pt{sign*(s.id==Scene::Rest?54.:43.),151.};
   // Two arcs overlap. The elbow lags the wrist on the way up. The
   // forearm shortens in projection as it passes towards the viewer.
   const double u=f-.62*f*(1.-f),v=f+.63*f*(1.-f);
   const double free=ease(0,.156,f);
   const double upper=blend(blend(angle(elbow-base),2.85,free),angle(joint-shoulder),u);
   const double towards=angle(goal-joint)+2*M_PI;
   const double lower=blend(blend(M_PI-atan2(sign*fore.x,fore.y),2.61,free),towards,f);
   const double l1=blend(blend(length(elbow-base),137,free),length(joint-shoulder),u);
   const double l2=blend(blend(length(fore),148,free),length(goal-joint),v)-71.*std::sin(M_PI*f);
   const Pt pivot=shoulder+Pt{0,-l1}.turn(sign*upper);
   const Pt wrist=pivot+Pt{0,-l2}.turn(sign*lower);
   const double roll=sign*lower-atan2(fore.x,-fore.y);
   const Pt join=pivot+(seam-elbow).turn(roll)*(1.-.57*free);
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
         place(a,shoulder+rotate(pt-base,seam-base,join-shoulder,1.-(.12+.085*cap)*fit));
       }else if(mesh==37+side||mesh==39+side){
         const double along=(mesh==37+side?-24.:78.)+17*(j/11);
         const double hem=ease(142,12,along);
         const double edge=std::abs((j%11)-5)*.2;
         // The knit stays against the wrist as the loose outer edge
         // falls back. The shade uses the same material coordinates.
         Pt local=rotate(pt-hand,fore,wrist-pivot,1.-(.13+.09*hem)*fit);
         local.y+=fit*hem*edge*edge*8.;
         place(a,wrist+local);
       }else{
         const double size=mesh==56+side?1.-.17*fit:1.;
         place(a,wrist+(pt-hand).turn(turn)*size);
       }
     }
   }
   raisedHand(rig,s,side,p[side?FoldL:FoldR]*.01);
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
     const double sweep=daily::brush(t),release=ease(2.64,3.71,t);
     const double spring=beat(t-3.49,.196)-.48*beat(t-3.84,.21);
     const double push=s.alpha*(sweep*(1.-release)-.18*spring);
     // The coloured strand is an independent mesh below the lens.
     // Keep its roots fixed and let the tip follow the fingers late.
     auto root=[&](Pt v){
       const double section=span(v.x,-266,-184,-140,-88)*span(v.y,4,74,161,264);
       return v+Pt{-21,-6}*(section*push);
     };
     shape(5,root);
     shape(6,[&](Pt v){
       const double tip=ease(120,331,v.y);
       const double lag=blend(push,s.alpha*(daily::brush(t-.13)*(1.-ease(2.76,3.8,t))-.24*spring),tip);
       return root(v)+Pt{-76.,-46.}*(lag*tip);
     });
     const Pt wrist=lerp({-130,221},{-169,106},sweep)+Pt{-36*release,19*release};
     openArm(rig,s,p,0,head(wrist));
   }else if(s.id==Scene::Rest){
     const double settle=daily::lean(t);
     openArm(rig,s,p,0,head({-113+14*settle,138-29*settle}));
   }
 }

 void encore(Rig& rig,const SceneFrame& s){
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
     const double depth=cos(.19+.12*effort+.95*sit+.23*(1.-q));
     const Pt center=body(11*wave(t,.41)*effort+10*sit,767+act::pressDown(t)+349*sit+11*act::pant(t)+4*wave(t,.76)+117*(1.-q));
     auto at=[&](Pt v){return center+v.turn(angle)*z;};
     const double band=span(t,.19,.78,7.63,8.39);
     const Pt bow=head({-206,-103});
     draw(Table,Tile::BandEnd,bow,z,lean+.22*wave(t-.081,1.23)-.33*effort+.18*sit,band);
     draw(Table,Tile::Headband,head({0,-135}),z,lean,band);
     draw(Back,Tile::Flask,{735,1484},.889,0,span(t,.18,.77,7.84,8.39));
     // The tube has constant gauge, even when lowered towards the lap.
     surface(Held,Tile::Spring,88,1,show,[&](double x,double y){
       const double a=x*2.*M_PI/410.,c=cos(a),sine=sin(a);
       const Pt norm{ry*c,rx*sine};
       return at(Pt{rx*c,ry*sine*depth}+norm*(y/std::hypot(norm.x,norm.y)));
     });
     for(int i:{0,1}){
       const double sign=i?1.:-1.;
       const Pt hand=at({sign*rx,0});
       pairGrip(rig,s,hand,sign*(.72+.15*sit-.08*effort)+angle,i);
       draw(Held,Tile::Handle,hand,z*(1-.28*sit),angle,show,1./(1.-.28*sit));
       wrap(rig,s,i,angle+.12*sign,true);
       draw(Front,Tile::Rush,at({sign*(rx+77),-41}),z*.77,sign*1.29,show*effort*.83);
     }
     draw(Held,Tile::Pin,at({0,ry*depth}),.91*z,angle,show);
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
       const Pt target=lerp(rest,head({-225,111}),ear);
       const double turn=sign*(.485+.243*lift+.562*ear);
       const Pt offset=anchor(rig,48+i,62)-anchor(rig,56+i,17);
       pairGrip(rig,s,target+offset.turn(q*turn),turn,i);
       draw(Front,Tile::Rush,head({sign*294,-138}),.78,sign*1.11,cheer);
     }
     draw(Front,Tile::Drop,head({162,-48+93*ease(4.61,5.8,t)}),1.37,-.18,span(t,4.47,4.91,5.72,6.12));

   }else if(s.id==Scene::Book){
     const double shut=1.-raised*(1.-act::shut(t)),open=1.-shut,hide=act::hide(t),peek=act::peek(t);
     const double hit=beat(t-4.61,.094),flutter=act::leafLift(t),shock=s.desk?0:act::notice(t);
     const double roll=.029*wave(t,.57)+.055*flutter-.095*hit+.057*hide+.12*peek;
     const Pt tucked=head({8+54*peek,109+84*peek+4*wave(t,.93)});
     const auto book=lerp(body(5*wave(t,.61),778+108*(1.-q)-25*shock+9*flutter-21*hit+7*wave(t,.51)),tucked,hide*raised);
     auto at=[&](Pt p){return book+p.turn(roll)*z;};
     const double hinge=-101*shut+4*wave(t,.45)*open;
     const double pitch=.19+.045*flutter+.066*shock-.17*hide;
     // The reader sees the insides. From here the spine is nearest,
     // the title board is at screen right and the back swings away.
     const double spine=20.+3.*open;
     const double yaw=.46*open+.035*wave(t,.57);
     const double extent[2]={-200.*open*cos(yaw),200.*cos(yaw)};
     auto board=[&](int i,double u,double y){
       const double side=i?1.:-1.;
       const double depth=u*(i?200*sin(yaw):200*(.48*open+.72*shut));
       const double perspective=1./(1.+depth/1160.);
       return Pt{hinge+side*(spine-5)+extent[i]*u*perspective,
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
     draw(Held,Tile::GildedEdge,at({hinge-spine,-151}),.55,roll,show*open,(spine+1)/57.);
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
     draw(Held,Tile::Ribbon,knot,z,swing,show);
     draw(Held,Tile::Tassel,knot+Pt{0,100*z}.turn(swing),z,swing+.21*wave(t-.15,1.47),show);
     for(int i:{0,1}){
       if(!i&&open<.008)continue;
       surface(Held,i&&!s.desk?Tile::Binding:Tile::Endboard,8,2,show,[&](double x,double y){
         return at(board(i,.5+(i?x:-x)/208.,y));
       });
     }
     draw(Held,Tile::BindingSide,at({hinge,0}),z*cos(pitch),roll,show,spine/(22*cos(pitch)));
     for(int side:{0,1}){
       const double sign=side?1.:-1.;
       const double turn=side?0.:flutter;
       Pt edge=board(side,1.,45.-19*turn-11*hide);
       if(!side)edge=lerp({hinge-6,43.-13*hide},edge,open);
       edge.x-=sign*(side?18.:18.*open);
       pairGrip(rig,s,at(edge),roll+sign*(.63+.13*hide-.14*turn),side);
       wrap(rig,s,side,roll-.09*sign);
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
     const double angle=.039*wave(t,.36)+.027*(first-second)-.069*smile;
     const Pt cell=body(6*wave(t,.28)-13*smile,789+6*wave(t,.5)-8*(first+second)-17*smile+118*(1.-q));
     constexpr double size=.73;
     auto phone=[&](Pt v){return cell+v.turn(angle)*size;};
     const double swing=.139*wave(t-.12,.95)+.21*(daily::swipe(t-.12,0)-daily::swipe(t-.12,1));
     const Pt loop=phone({48,133});
     draw(Held,Tile::Strand,loop,size,swing,show);
     draw(Held,Tile::Gem,loop+Pt{0,88*size}.turn(swing),size,swing+.16*wave(t,1.28),show);
     for(int i:{0,1}){
       const double sign=i?1.:-1.,flick=i?second:first;
       // Only the outer edge of a thumb is visible from behind the phone.
       const Pt pivot=phone({sign*101,49-7*flick});
       draw(Held,Tile::ScrollThumb,pivot,.96,
            angle-sign*(.46-.59*flick),ease(.43,.84,q),-sign);
     }
     draw(Held,Tile::Phone,cell,size,angle,show);
     for(int i:{0,1}){
       const double sign=i?1.:-1.,flick=i?second:first;
       const Pt palm=pairGrip(rig,s,phone({sign*90,58-7*flick}),angle+sign*.51,i);
       const Pt wrist=anchor(rig,56+i,17);
       const double grip=ease(.38,.77,q);
       for(int id:{41+i,48+i,52+2*i,53+2*i}){
         const auto& m=rig.shapes[id];
         for(int j=0;j<m.n;j++)rig.stream[m.firstVertex+j].alpha*=1.-grip;
       }
       // The heel reaches the cuff along its own axis, including while
       // the palm is still facing down. A vertical squeeze here would
       // fold the skin onto itself halfway through the turn.
       const Pt heel{sign*16,53},axis=wrist-palm;
       const double roll=atan2(axis.y,axis.x)-atan2(heel.y,heel.x);
       surface(Held,Tile::PhoneHold,15,20,grip,[&](double x,double y){
         const double pad=ease(4,22,x);
         const Pt v{-sign*(x-2.6*pad*flick),y+3*pad*flick};
         const double f=(v.x*heel.x+v.y*heel.y)/(heel.x*heel.x+heel.y*heel.y);
         return palm+(v-heel*f).turn(roll)+axis*f;
       });
     }
   }else if(s.id==Scene::Reply){
     const double wait=s.desk?0:act::stunned(t),buzz=s.desk?span(t,1.27,1.42,1.68,1.88):span(t,2.63,2.74,3.02,3.23);
     const double reread=span(t,4.43,4.92,5.26,5.82);
     const double angle=-.072+.047*buzz*wave(t,5.16)+.189*wait-.15*reread;
     const Pt cell=body(-7+12*wait,727+6*wave(t,.41)+52*wait-71*reread-(s.desk?0:24*beat(t-3.07,.165))+140*(1.-q));
     auto mobile=[&](Pt v){return cell+v.turn(angle)*z;};
     draw(Held,Tile::Phone,cell,z,angle,show);
     const Pt tether=mobile({48,133});
     const double swing=.125*wave(t,.92)+.34*beat(t-3.18,.33)*wave(t,2.71)+.26*wave(t-.28,.94)*reread;
     draw(Held,Tile::Strand,tether,z,swing,show);
     draw(Held,Tile::Gem,tether+Pt{0,88*z}.turn(swing),z,swing+.16*wave(t-.08,1.33),show);
     for(int i:{0,1}){
       const double sign=i?1.:-1.;
       pairGrip(rig,s,mobile({sign*83,37}),angle+sign*.48,i);
       wrap(rig,s,i,angle+sign*.09);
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
       pairGrip(rig,s,body(sign*(113+44*push),797-41*push+9*wave(t,.74,i)),sign*(.39+.15*push),i);
     }
     draw(Front,Tile::Steam,head({150,-141}),.69+.13*wave(t,1.63),.21,span(t,1.13,1.64,4.58,4.94));
   }
 }

 void prepare(Rig& rig,const SceneFrame& s,const Pose& p){
  for(auto& v:fx)v.clear();
  alpha=s.alpha;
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
  if(everyday(s.id))shoulders(rig,s);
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
     encore(rig,s);
     if(s.id==Scene::Football)for(int i:{0,1})raisedHand(rig,s,i,p[i?FoldL:FoldR]*.01);
     if(s.id==Scene::Echo)for(int i:{0,1})gesture(rig,s,i);
     break;
   default:break;
  }
  if(s.id==Scene::Polish||(s.id==Scene::Fireworks&&s.t>=show::launch)){
    for(int side:{0,1}){
      tuck(rig,s,side,p[side?FoldL:FoldR]*.01);
      if(s.id==Scene::Fireworks)wish(rig,s,side);
    }
  }
 }
};
}
