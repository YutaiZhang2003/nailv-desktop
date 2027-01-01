#pragma once
#include "Vignettes.hpp"

namespace tea {
namespace shoulder {
// Interpolate inside the actual triangles of the blouse. Coordinates here
// refer to the 1066 px art, not window coordinates or scene magnification.
inline Pt onCape(const Rig& rig,double x,double y){
 const double xx=(x-194.)*(22./652.),yy=(y-480.)*(35./998.);
 const int i=int(xx),j=int(yy);
 auto at=[&](int k){return screen(rig.stream[rig.shapes[2].firstVertex+23*j+i+k]);};
 const double u=xx-i,v=yy-j;
 if(u+v<1.)return at(0)*(1-u-v)+at(1)*u+at(23)*v;
 return at(24)*(u+v-1)+at(1)*(1-v)+at(23)*(1-u);
}

// The bare shoulder in the portrait sits above the seam in the shawl.
// Use this joint for the waving elbow, sleeve and hanging fold alike.
inline Pt leftJoint(const Rig& rig){return onCape(rig,622.,590.);}
// The other shoulder is hidden under the hair and the pinned plaid.
inline Pt rightJoint(const Rig& rig){return onCape(rig,419.,590.);}
}

// Shoulder tip displacement relative to the moving rib cage, in art pixels.
// Both the scene solver and the baked gestures use this same neckline.
struct Clavicle {
 double lift=0,forward=0;
 double turn=0; // Lateral rotation of the upper arm in radians.

 // Targeted scenes set the clavicles before either wrist. The keyed
 // wave sets its own shoulder when it solves the left arm.
 static bool beforeHands(Scene id){return everyday(id)||id==Scene::Echo||id==Scene::Polish;}

 // Lift from the medial end of the clavicle, in the moving chest
 // frame. The strap, shoulder cap and upper ribs share the rotation.
 // The projected span opens as the shoulder rolls out of the portrait.
 static double wave(Rig& rig,double q,double sway){
   const Pt base=shoulder::onCape(rig,548.,574.);
   const Pt chest=shoulder::onCape(rig,585.,571.)-shoulder::onCape(rig,490.,571.);
   const Pt lateral=chest*(1./std::max(1.,std::hypot(chest.x,chest.y)));
   const double lead=ease(.012,.61,q),carry=ease(.29,.91,q);
   const double roll=.085*lead+.054*carry+.026*sway;
   const Pt slide=lateral*(7.*lead+3.4*carry+.5*sway);
   const auto& body=rig.shapes[2];
   for(int k=0;k<body.n;k++){
     const double x=194.+652.*(k%23)/22.,y=480.+998.*(k/23)/35.;
     const double ribs=ease(617.,743.,y)*ease(673.,598.,x);
     const double follow=span(x,548.,605.,660.,823.)*span(y,495.,565.,662.,813.)*(1.-.9*ribs);
     if(!follow)continue;
     auto& v=rig.stream[body.firstVertex+k];
     const Pt local=screen(v)-base;
     const Pt offset=local.turn(-roll)-local+slide;
     place(v,screen(v)+offset*follow);
   }
   return roll;
 }

 static void pose(Rig& rig,const SceneFrame& s,const Clavicle (&arms)[2]){
   const auto& body=rig.shapes[2];
   const double chest=.055*(arms[0].lift+arms[1].lift);
   for(int k=0;k<body.n;k++){
     const double x=194.+652.*(k%23)/22.-526.,y=480.+998.*(k/23)/35.;
     if(y<=510||y>=900)continue;
     const int side=x>0;
     const double sign=side?1.:-1.,radius=std::abs(x);
     const auto& a=arms[side];
     // Rotate about the base of the neck. The collar stays close to
     // the spine while the outer seam follows the end of the clavicle.
     const double lift=a.lift-.10*arms[1-side].lift;
     const Pt bone{std::clamp(radius-32.,0.,112.),std::clamp(y-616.,-24.,34.)};
     Pt d=bone.turn(-atan2(lift,112.))-bone;
     d.x-=a.forward*ease(32.,140.,radius);
     d=d*(span(y,510,582,661,823)*ease(24.,98.,radius));
     // The upper fold takes up the slack. Let the plaid hang below
     // the armpit, without lifting the entire panel or the waist.
     const double fold=span(y,629,723,747,900)*ease(104.,183.,radius);
     d=d+Pt{.10*lift-.26*a.forward,-.29*lift}*fold;
     // The exposed shoulder cap and the top of the cotton sleeve
     // rotate with the humerus. Keep the collar and bodice in place.
     if(a.turn){
       const Pt upper{std::clamp(radius-105.,-22.,26.),y-594.};
       const double cap=ease(85.,135.,radius)*span(y,512.,586.,642.,768.);
       d=d+(upper.turn(-a.turn)-upper)*cap;
     }
     d.x*=sign;
     // Both pins are painted on this grid. Translate the pair together.
     const double pins=span(x,-139,-102,-29,-2)*span(y,587,643,742,812);
     d=lerp(d,{.27*a.forward,-.29*lift},pins);
     d.y-=chest*span(y,514,576,713,881);
     if(d.x==0&&d.y==0)continue;
     auto& v=rig.stream[body.firstVertex+k];
     place(v,screen(v)+d*s.zoom);
   }
 }
};
}
