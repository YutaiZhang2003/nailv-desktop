#pragma once
#include "Stage.hpp"

namespace tea {
namespace shoulder {
// The first 2048 rows retain the original atlas coordinates. Each arm
// has two new panels whose patterns match across their common eight rows.
constexpr int width=2048, height=2560;
inline void bind(Rig& rig){
 require(rig.shapes.size()==58 && rig.shapes[2].n==23*36,"Unexpected garment grid");
 for(auto& v:rig.stream)v.v*=2048.f/height;
 for(int side:{0,1})for(int id:{3+side,37+side}){
   const auto& m=rig.shapes[id];
   const bool upper=id<37;
   const int rows=upper?13:16;
   require(m.n==11*(rows+1),"Unexpected sleeve grid");
   for(int i=0;i<m.n;i++){
     auto& v=rig.stream[m.firstVertex+i];
     v.u=(16.+side*680.+(upper?324.:0.)+(i%11)*29.)/width;
     v.v=(2070.+(i/11)*(upper?365.:449.)/rows)/height;
   }
 }
}
// Interpolate inside the actual triangles of the blouse. Coordinates here
// refer to the 1066 px art, not window coordinates or scene magnification.
inline Pt onCape(const Rig& rig,double x,double y){
 const double xx=(x-194.)*(22./652.),yy=(y-480.)*(35./998.);
 const int i=int(xx),j=int(yy);
 auto at=[&](int k){return Stage::anchor(rig,2,23*j+i+k);};
 const double u=xx-i,v=yy-j;
 if(u+v<1.)return at(0)*(1-u-v)+at(1)*u+at(23)*v;
 return at(24)*(u+v-1)+at(1)*(1-v)+at(23)*(1-u);
}

struct Arm {
 double reach;    // sleeve opens out of its hanging fold
 double rise;     // clavicle elevation in art pixels
 double forward;  // positive towards the sternum
};

inline Arm measure(const Rig& r,const SceneFrame& s,int side){
 const double sign=side?1.:-1.;
 const auto at=[&](int mesh,int i){return Stage::anchor(r,mesh+side,i);};
 const auto mid=at(3,82)-onCape(r,side?667:381,side?714:724);
 const auto edge=at(3,97)-onCape(r,side?686:350,side?688:690);
 const double offset=std::max(std::hypot(mid.x,mid.y),std::hypot(edge.x,edge.y))/s.zoom;
 const double reach=ease(4.,34.,offset);
 // Compare to the wrist's resting point in the moving torso frame. This
 // rejects global motion, e.g. a hop, the seated pose or tilting the head.
 const auto travel=(at(56,17)-onCape(r,side?749:283,915))*(1./s.zoom);
 const double up=-travel.y,in=-sign*travel.x;
 const double carry=ease(24.,204.,up);
 const double high=ease(150.,362.,up);
 const double spread=ease(10.,100.,-in);
 const double across=ease(8.,167.,in);
 const double load=ease(7.,48.,offset);
 // Gradual lead from the hand. A low reach towards the desk settles
 // down, while a hand rising above the collar also rolls outwards.
 const double use=1.-(1.-load)*(1.-carry);
 const double rise=use*(10.*carry+10.*high+4.*spread-4.5*(1.-carry)*load);
 const double forward=use*(10.*across-8.*spread-4.*high);
 return {reach,rise,forward};
}

inline void follow(Rig& rig,const SceneFrame& s,const Arm arms[2]){
 // These three poses already drive the neckline, brooch and shoulder
 // sockets before solving for an exact cheek, hair or phone contact.
 if(everyday(s.id))return;
 const auto& m=rig.shapes[2];
 for(int j=0;j<m.n;j++){
   const double x=194.+652.*(j%23)/22.-526.,y=480.+998.*(j/23)/35.;
   if(y<=530||y>=918||std::abs(x)<34)continue;
   const int side=x>0;
   const auto& a=arms[side];
   const double sign=side?1.:-1.;
   const double outer=ease(34.,141.,std::abs(x));
   const double shoulder=span(y,530,591,658,846)*outer;
   const double drape=span(y,615,717,749,918)*outer;
   const double counter=arms[1-side].rise*.075;
   Pt delta{-sign*a.forward*(shoulder+.32*drape),
            -a.rise*(shoulder+.27*drape)+counter*shoulder};
   // Let the lapel slide under the rigid enamel pins.
   const double pins=span(x,-135,-101,-28,-2)*span(y,587,640,740,814);
   delta=lerp(delta,{-sign*a.forward*.24,-a.rise*.28},pins);
   auto& v=rig.stream[m.firstVertex+j];
   if(delta.x!=0||delta.y!=0)place(v,screen(v)+delta*s.zoom);
 }
}

inline void attach(Rig& r,const SceneFrame& s,int side,Arm arm){
 // Offset the outside edge to match the illustrated silhouette at rest.
 // Sampling the same row in both panels also keeps the elbow registered.
 static constexpr double hem[2][22]={
   {0,0,-1,-3,-4,-5,-5,-6,-7,-7,-6,-4,-3,-3,-6,-10,-11,-11,-11,-11,-10,-10},
   {0,0,0,0,-1,-1,-2,-2,-3,-2,1,5,6,3,-2,-5,-2,3,8,10,10,10}
 };
 const double reach=arm.reach;
 const auto border=side?onCape(r,682,680):onCape(r,349,680);
 for(int id:{3+side,37+side}){
   const auto& m=r.shapes[id];
   const bool upper=id<37;
   for(int k=0;k<=10;k++){
     const double u=.2*(k-5);
     const double f=std::clamp((k-5)*.25,0.,1.);
     const double edge=f*f*(3.-2.*f)*(1.-reach)*s.zoom;
     const auto seam=side?onCape(r,655.+23.*u,649.-18.*u):onCape(r,391.-26.*u,656.-20.*u);
     const double inner=ease(2.4,.9,k);
     for(int j=0;j<m.n/11;j++){
       auto& v=r.stream[m.firstVertex+11*j+k];
       const int row=j+(upper?8:0);
       auto a=screen(v);
       a.x+=hem[side][row]*edge;
       v.alpha*=1.-inner*ease(4.,10.,row)*(1.-reach);
       if(upper){
         // Anchor each warp thread at the shoulder, easing from the last
         // common elbow rows. Leave wrists, hands and prop pivots alone.
         if(j>=5){
           const auto guide=Stage::anchor(r,3+side,55+k);
           a=lerp(a,lerp(guide,seam,(j-5.)/7.),.86*reach);
         }
         const double closed=ease(8.75,6.,j);
         const double open=ease(12.,9.45,j+ease(0.,-.9,u)*2.);
         const double inside=(side?1.:-1.)*(border.x-a.x)+(side?.32:.45)*(a.y-border.y);
         const double rim=ease(15.,2.,inside/s.zoom)*reach;
         v.alpha*=blend(blend(closed,open,reach),1.,rim);
       }
       place(v,a);
     }
   }
 }
}

// Called once after solving scene constraints, including for guide poses.
// Stateless so cancelling, pausing and seeking share the same resting pose.
inline void pose(Rig& rig,const SceneFrame& s){
 const Arm arms[]={measure(rig,s,0),measure(rig,s,1)};
 follow(rig,s,arms);
 for(int i:{0,1})attach(rig,s,i,arms[i]);
}
}
}
