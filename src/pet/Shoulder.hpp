#pragma once
#include "Stage.hpp"

namespace tea {
namespace shoulder {
// The first 2048 rows retain the original atlas coordinates. The
// upper-arm and forearm guides now sample the knit and the turned edge.
constexpr int width=2048, height=2816;
inline void bind(Rig& rig){
 require(rig.shapes.size()==58 && rig.shapes[2].n==23*36,"Unexpected garment grid");
 for(auto& v:rig.stream)v.v*=2048.f/height;
 for(int side:{0,1})for(int id:{3+side,37+side}){
   const auto& m=rig.shapes[id];
   const bool edge=id>=37;
   require(m.n==11*(edge?17:14),"Unexpected arm grid");
   for(int i=0;i<m.n;i++){
     auto& v=rig.stream[m.firstVertex+i];
     v.u=(edge?588.+40.*(i%11):16.+38.*(i/11))/width;
     v.v=(edge?2606.+4.*(i/11-3):2576.+21.*(i%11))/height;
   }
 }
}
struct Arm {
 double reach;    // sleeve opens out of its hanging fold
 Clavicle joint;
};

inline Arm measure(const Rig& r,const SceneFrame& s,int side){
 const double sign=side?1.:-1.;
 const auto at=[&](int mesh,int i){return Stage::anchor(r,mesh+side,i);};
 const auto mid=at(3,82)-onCape(r,side?667:381,side?714:724);
 const auto edge=at(3,97)-onCape(r,side?686:350,side?688:690);
 const double offset=std::max(std::hypot(mid.x,mid.y),std::hypot(edge.x,edge.y))/s.zoom;
 const double reach=ease(4.,34.,offset);
 if(Clavicle::beforeHands(s.id))return {reach,{}};
 // Compare to the wrist's resting point in the moving torso frame. This
 // rejects global motion, e.g. a hop, the seated pose or tilting the head.
 const auto travel=(at(56,17)-onCape(r,side?749:283,915))*(1./s.zoom);
 const double up=-travel.y,in=-sign*travel.x;
 const double carry=ease(8.,228.,up);
 const double high=ease(140.,378.,up);
 const double spread=ease(10.,125.,-in);
 const double across=ease(8.,162.,in);
 const double load=ease(7.,48.,offset);
 // Start the roll with the upper arm. A bent elbow can carry the wrist
 // a long way across the chest without dragging the shoulder with it.
 const Pt elbow=(at(37,126)-onCape(r,side?685:365,785))*(1./s.zoom);
 const double open=ease(6.,68.,sign*elbow.x);
 const double elevated=ease(5.,66.,-elbow.y);
 const double use=1.-(1.-load)*(1.-carry);
 const double rise=s.id==Scene::Game?-4.*load:
     use*(8.*carry+7.*high+2.5*spread+3.*open+3.*elevated-3.*ease(10.,116.,-up));
 const double forward=use*(9.*across-7.*spread-2.*open-2.*high);
 if(s.id==Scene::Garden){
   const double load=ease(.56,.99,s.contact),pour=drip(s.t+.1);
   return {reach,{rise+load*(side?-3.-2.*pour:3.+6.*pour),forward+load*(side?5.:8.)*pour}};
 }
 return {reach,{rise,forward}};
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
 // A raised upper arm turns the sleeve head with it. Keep the far
 // edge rounded rather than pinching all the rows into a fixed seam.
 const Pt root=side?onCape(r,655,649):onCape(r,391,656);
 const Pt axis=Stage::anchor(r,3+side,27)-root;
 const double length=std::max(1.,std::hypot(axis.x,axis.y));
 const double swing=ease(.38,.94,std::abs(axis.x)/length);
 // At the temples the elbows point towards the viewer. Ease the
 // attachment on the short projected upper arm so its inside edge
 // retains some of the original space between the knit rows.
 const double forward=s.id==Scene::Polish?ease(156.,81.,length/s.zoom):0.;
 const Pt across=Pt{axis.y,-axis.x}*((side?32.:-32.)/length);
 for(int id:{3+side,37+side}){
   const auto& m=r.shapes[id];
   const bool upper=id<37;
   for(int k=0;k<=10;k++){
     const double u=.2*(k-5);
     const double f=std::clamp((k-5)*.25,0.,1.);
     const double edge=f*f*(3.-2.*f)*(1.-reach)*s.zoom;
     const auto rest=side?onCape(r,655.+23.*u,649.-18.*u):onCape(r,391.-26.*u,656.-20.*u);
     const auto seam=lerp(rest,root+across*u,.78*swing);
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
           a=lerp(a,lerp(guide,seam,(j-5.)/(7.+swing)),(.86-.17*forward)*reach);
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
 // waveArm already rotated the shoulder to establish its elbow guide.
 const bool waving=!s.visible()&&rig.depth[1].forearm>0.;
 if(!waving&&!Clavicle::beforeHands(s.id))Clavicle::pose(rig,s,{arms[0].joint,arms[1].joint});
 for(int i:{0,1})attach(rig,s,i,arms[i]);
}
}
}
