#pragma once
// The artwork is 1670 × 941. Paths are in two local portrait coordinate
// systems at 2x. The same joint transforms drive ink, hit zones and strokes.
#import <AppKit/AppKit.h>
#include <algorithm>
#include <cmath>
#include <cstdlib>
#include <vector>
#include <optional>

namespace garden {
constexpr CGFloat width=1670, height=941, footer=84, cycle=5.6;
inline CGPoint origin(bool tea){return tea?CGPointMake(120,280):CGPointMake(1260,340);}
inline double ease(double a,double b,double t){
 double k=std::clamp((t-a)/(b-a),0.,1.);
 return k*k*(3-2*k);
}
inline double bell(double t,double center,double half){return ease(half,0.,std::abs(t-center));}
inline CGAffineTransform joint(double x,double y,double angle,double dx=0,double dy=0){
 const double c=cos(angle),s=sin(angle);
 return {c,s,-s,c,dx+x-c*x+s*y,dy+y-s*x-c*y};
}
inline void color(CGContextRef c,unsigned hex,double a=1){
 const CGFloat rgba[]={((hex>>16)&255)/255.,((hex>>8)&255)/255.,(hex&255)/255.,a};
 CGContextSetRGBFillColor(c,rgba[0],rgba[1],rgba[2],a);
 CGContextSetRGBStrokeColor(c,rgba[0],rgba[1],rgba[2],a);
}
// A tiny absolute M/L/Q/C/Z reader for the hand traced, immutable contours below.
struct Shape {
 CGMutablePathRef p=CGPathCreateMutable();
 mutable CGPathRef hitRim=nullptr;
 explicit Shape(const char *s){
   auto coord=[&](){char *end=nullptr;double v=strtod(s,&end);s=end;return v;};
   auto point=[&](){return CGPoint{coord(),coord()};};
   while(*s){
     char op=*s++;
     if(op==' '||op=='\n')continue;
     if(op=='Z'){CGPathCloseSubpath(p);continue;}
     auto a=point();
     if(op=='M')CGPathMoveToPoint(p,nullptr,a.x,a.y);
     else if(op=='L')CGPathAddLineToPoint(p,nullptr,a.x,a.y);
     else if(op=='Q'){
       auto b=point();CGPathAddQuadCurveToPoint(p,nullptr,a.x,a.y,b.x,b.y);
     }else if(op=='C'){
       auto b=point(),d=point();CGPathAddCurveToPoint(p,nullptr,a.x,a.y,b.x,b.y,d.x,d.y);
     }else abort();
   }
 }
 bool contains(CGPoint q) const{
   // Mouse moves can arrive much faster than the animation. Reuse the
   // tolerance around the resting contour instead of stroking it per event.
   if(!CGRectContainsPoint(CGRectInset(CGPathGetBoundingBox(p),-27,-27),q))return false;
   if(CGPathContainsPoint(p,nullptr,q,true))return true;
   if(!hitRim)hitRim=CGPathCreateCopyByStrokingPath(p,nullptr,54,kCGLineCapRound,kCGLineJoinRound,1);
   return CGPathContainsPoint(hitRim,nullptr,q,false);
 }
 Shape(const Shape&)=delete;
 ~Shape(){if(hitRim)CGPathRelease(hitRim);CGPathRelease(p);}
};
} // namespace garden
#include "GardenPiano.hpp"
#include "GardenLight.hpp"

namespace garden {
struct Duet {
 piano::Frame keys;
 piano::Hand far,near;
 explicit Duet(double t):keys(t),far(keys,false),near(keys,true){}
};
struct Part {
 const Shape *shape;
 CGAffineTransform pose=CGAffineTransformIdentity;
};
using Layers=std::vector<Part>;
// Use the same eased lift for the pose and the sound's starting position.
// Locking a card halfway through a return joins at the matching height on
// the way up, so the main event (flash, sip, etc.) is still ahead.
struct Lift {
 double from,held,release,rest;
 double cue(double t)const{
   if(t>=rest)return 0;
   if(t<=release)return std::min(t,held);
   return from+(held-from)*(rest-t)/(rest-release);
 }
 double at(double t)const{return ease(from,held,cue(t));}
};
constexpr Lift waterLift{.02,.88,2.89,3.85};
inline double pour(double t){
 return waterLift.at(t)*(.95+.05*sin(4.9*t));
}
inline CGAffineTransform wateringCan(double t){
 const double k=pour(t);
 return joint(316,518,.29*k,10*k,-22*k);
}
struct Pose {
 Layers layers;
 CGAffineTransform head,can;
 std::optional<Duet> hands;
 Pose(bool tea,double t){
   if(tea)water(t);else play(t);
 }
 void water(double t){
   static const Shape coat(
    "M199 386 Q168 398 149 454 C119 506 119 519 114 559 Q22 676 78 694 "
    "Q55 736 88 746 L82 783 L90 787 L76 830 L94 844 L74 933 Q77 940 89 942 "
    "Q90 952 118 957 L116 964 Q134 976 155 971 L175 977 L179 986 L164 1026 "
    "L172 1031 Q162 1066 166 1092 L198 1102 L207 1092 Q224 1123 291 1115 "
    "L292 1098 Q315 1101 335 1093 Q341 1078 311 1061 L282 1019 Q306 1009 275 996 "
    "L268 979 L291 971 L331 961 L331 956 Q355 952 358 942 L342 872 L367 854 "
    "L357 811 L346 747 Q384 699 378 663 L321 621 L310 541 L352 479 L327 404 L280 381 Z");
   static const Shape face(
    "M141 243 C59 245 174 100 213 75 C288 16 404 57 415 141 Q442 113 447 185 "
    "Q461 187 462 198 Q516 215 487 237 Q511 264 476 276 Q482 291 469 296 "
    "L477 333 L460 346 L463 377 L446 388 L441 427 L414 438 L428 379 "
    "Q405 413 395 409 Q371 444 321 419 L290 394 Q305 481 263 493 "
    "Q244 494 246 479 Q270 487 273 438 L216 392 Q193 389 185 384 "
    "Q160 410 140 382 Q110 355 129 330 Q94 289 141 243 Z");
   static const Shape arm("M217 605 Q236 548 240 522 Q245 500 280 499 L318 495 L328 530 L314 543 L279 576 Z");
   static const Shape jug(
    "M301 508 Q313 485 349 478 Q365 471 393 497 Q447 512 429 585 L412 627 "
    "L470 595 Q486 589 490 611 Q489 621 471 614 L410 657 L395 661 Q395 674 380 677 "
    "Q364 698 321 670 L318 651 L287 629 Q281 617 310 598 Q304 560 323 533 L307 531 Z "
    "M389 512 Q377 530 353 537 L357 544 Q392 549 419 573 Q429 530 389 512 Z "
    "M320 587 L344 559 L340 534 Q317 550 320 587 Z");
   double nod=ease(0,.8,t)*ease(4.52,3.49,t);
   head=joint(240,390,.071*nod-.048*bell(t,4.05,.52)+.021*bell(t,2.12,.53),1.1*nod,4*nod);
   // The watering can and both gripping hands share one rigid transform.
   // Work backwards from the handle to the elbow under the shawl.
   can=wateringCan(t);
   CGPoint grip=CGPointApplyAffineTransform(CGPointMake(316,518),can);
   double a=atan2(grip.y-565,grip.x-199)-atan2(518.-565,316.-199);
   auto cuff=joint(316,518,a,grip.x-316,grip.y-518);
   layers={{&coat},{&arm,cuff},{&face,head},{&jug,can}};
 }
 void play(double t){
   static const Shape body(
    "M155 390 L115 459 L98 481 L126 504 Q110 531 116 553 L105 580 Q75 620 74 661 "
    "L78 669 L61 694 Q62 708 84 710 Q81 722 129 732 L121 754 Q203 784 277 747 "
    "L325 754 Q308 801 306 866 L301 955 Q286 968 288 1020 L323 1030 L336 1027 "
    "Q399 1066 426 1037 C427 1004 384 999 369 958 L358 954 Q362 875 386 804 "
    "L442 930 L438 938 L442 982 Q481 998 513 980 Q552 985 569 962 "
    "L567 933 L536 927 L500 906 Q489 897 438 753 Q417 681 391 670 "
    "L393 653 L353 639 L347 595 L311 469 Q296 416 270 398 Q265 367 244 341 L184 350 Z");
   static const Shape face(
    "M112 299 C85 295 80 254 97 203 C120 139 171 84 228 65 C292 45 351 80 345 120 C402 144 456 262 416 307 "
    "Q415 342 385 347 Q387 366 367 372 Q346 406 314 402 L327 388 L296 386 "
    "Q288 404 255 383 L255 367 Q252 384 232 394 C251 374 226 364 225 344 "
    "L219 341 L217 357 L225 371 Q208 368 205 362 Q196 393 178 391 "
    "Q162 404 159 392 Q111 403 94 358 Q64 344 92 314 Q76 309 79 297 "
    "Q84 309 112 299 Z");
   static const Shape leftSleeve(
    "M273 489 Q295 439 324 464 Q364 445 379 454 L403 452 L406 508 Q402 516 380 517 "
    "Q341 552 305 548 L259 539 Z");
   static const Shape shoulder(
    "M194 489 Q228 420 257 467 L284 519 L275 577 "
    "Q247 592 258 606 Q181 571 194 489 Z");
   static const Shape rightSleeve(
    "M220 508 Q245 527 281 521 Q302 501 324 528 Q355 511 380 537 "
    "L416 529 Q432 538 423 595 L380 602 Q357 636 256 611 Q214 588 220 508 Z");
   auto &phrase=hands.emplace(t);
   // Pivot under the ear. Keep the base of the neck in the sailor collar.
   double on=ease(0,.43,t)*ease(piano::period-.13,piano::period-1,t);
   double beat=phrase.keys.phase*M_PI/4.;
   double nod=on*(.031*sin(beat-.54)+.012*sin(2*beat-.3));
   head=joint(216,342,.016+nod,-19,14+1.2*on*sin(beat));
   layers={{&body},{&leftSleeve,phrase.far.sleeve()},{&face,head},
           {&shoulder,phrase.near.sleeve(true)},{&rightSleeve,phrase.near.sleeve()}};
 }
};

inline const Pose &rest(bool tea){
 static const Pose a(true,0),b(false,0);
 return tea?a:b;
}
inline void star(CGContextRef c,CGFloat x,CGFloat y,double r){
 CGContextMoveToPoint(c,x,y-r);
 for(int side=0;side<4;side++){
   double a=side*M_PI_2;
   CGContextAddQuadCurveToPoint(c,x+r*.14*(cos(a)+sin(a)),y+r*.14*(sin(a)-cos(a)),x+r*cos(a),y+r*sin(a));
 }
 CGContextFillPath(c);
}
// A drop retains the spout's position and velocity at the instant it
// detached. The stream, highlights and splashes all sample this trajectory.
struct Water {
 static constexpr double gravity=2360.;
 CGPoint lip;
 double flow,vx,vy,flight;
 explicit Water(double born,double spread=0,bool drip=false){
   const double k=pour(born);
   lip=CGPointApplyAffineTransform({484+spread*1.8,612-spread*1.9},wateringCan(born));
   flow=ease(.565,.924,k);
   const double pulse=sin(6.8*born)+.45*sin(10.4*born);
   vx=drip?26:125+105*flow+15*pulse+spread*78;
   vy=drip?16:54+29*flow-18*spread;
   // The higher flowers are farther back. Terminate each trail inside
   // the flower bed and use the same contact point for the little rebound.
   const double y=drip?701:725-15*spread*spread+6*pulse;
   flight=(sqrt(vy*vy+2*gravity*(y-lip.y))-vy)/gravity;
 }
 CGPoint at(double age)const{return {lip.x+vx*age,lip.y+age*(vy+.5*gravity*age)};}
 double angle(double age)const{return atan2(vy+gravity*age,vx);}
};
inline void bead(CGContextRef c,CGPoint center,double size,double angle,double alpha,double stretch=1.3){
 if(alpha<=.002||size<.2)return;
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,center.x,center.y);CGContextRotateCTM(c,angle);
 CGContextScaleCTM(c,size*stretch,size);
 color(c,0x308cac,.78*alpha);CGContextFillEllipseInRect(c,CGRectMake(-1.05,-1.04,2.2,2.2));
 color(c,0x8edff6,.90*alpha);CGContextFillEllipseInRect(c,CGRectMake(-.98,-1.,1.97,1.68));
 color(c,0xf3ffff,alpha);CGContextFillEllipseInRect(c,CGRectMake(-.70,-.83,1.25,.84));
 CGContextRestoreGState(c);
}
inline void waterDrops(CGContextRef c,const Pose& p,double t){
 if(t<=.355||t>=4.49)return;
 CGContextSaveGState(c);
 CGContextSetLineCap(c,kCGLineCapRound);
 // A single tapered ribbon, thinner as the falling water accelerates.
 // Compute both banks from the local tangent, including the pour's tail.
 struct Slice{CGPoint pos;double nx,ny;};
 Slice path[45];int count=0;
 for(int i=0;i<45;i++){
   double age=i*.008;
   Water w(t-age);
   if(w.flow<.006||age>w.flight)continue;
   double speed=hypot(w.vx,w.vy+Water::gravity*age);
   double ripple=1+.132*sin((t-age)*49+10*age);
   double radius=5.6*sqrt(w.flow*228/speed)*ripple*ease(w.flight+.01,w.flight-.011,age);
   path[count++]={w.at(age),-sin(w.angle(age))*radius,cos(w.angle(age))*radius};
 }
 auto band=[&](double a,double b,unsigned tone,double opacity){
   if(count<2)return;
   auto edge=[](Slice s,double k){return CGPoint{s.pos.x+k*s.nx,s.pos.y+k*s.ny};};
   auto start=edge(path[0],a);CGContextMoveToPoint(c,start.x,start.y);
   for(int i=1;i<count;i++){auto q=edge(path[i],a);CGContextAddLineToPoint(c,q.x,q.y);}
   for(int i=count-1;i>=0;i--){auto q=edge(path[i],b);CGContextAddLineToPoint(c,q.x,q.y);}
   color(c,tone,opacity);CGContextFillPath(c);
 };
 band(-1.06,1.05,0x267f9f,.54);
 band(-.94,.72,0x8ad9ea,.68);
 band(-.87,-.37,0xf4ffff,.96);
 band(.15,.44,0xc1f5fc,.69);
 auto lip=CGPointApplyAffineTransform({484,612},p.can);
 double tilt=pour(t);
 double wet=ease(.38,.61,tilt);
 if(wet>0)bead(c,lip,4.3*wet,.39,.84);
 // Broken glints advect with the water, rather than blinking in place.
 for(int j=0;j<21;j++){
   double born=.56+.135*j,age=t-born;
   if(age<0||age>.31)continue;
   Water w(born);
   if(age>=w.flight)continue;
   auto q=w.at(age);
   piano::segment(c,w.at(std::max(0.,age-.021)),q,2.8,0xffffff,.96*w.flow);
 }
 // A few stray droplets leave either side of the rose. When the jug
 // returns upright two slower drops fall straight down from the brass lip.
 for(int i=0;i<34;i++){
   const bool last=i>=32;
   double born=last?(i==32?3.37:3.57):.49+.091*i+.013*sin(i*3.7);
   double age=t-born;
   if(age<0||age>.85)continue;
   double side=i%3==1?0:(i%2?1:-1)*(.6+.48*fabs(sin(2.47*i)));
   Water w(born,side,last);
   double r=last?(i==32?4.55:3.2):2.+1.48*fabs(sin(i*5.3));
   if(age<w.flight){
     if(i%3!=1||last)bead(c,w.at(age),r,w.angle(age),ease(0,.048,age),1.+1.05*age/w.flight);
     continue;
   }
   double u=age-w.flight;
   auto hit=w.at(w.flight);
   if(u<.165){
     color(c,0xeeffff,.97*ease(.165,0,u));star(c,hit.x,hit.y,10+5*bell(u,.04,.047));
     for(double sign:{-1.,1.}){
       double dx=sign*(91.+22*cos(i*.97)),dy=-159-24*sign*sin(i);
       bead(c,{hit.x+dx*u,hit.y+dy*u+890*u*u},r*.76,atan2(dy+1780*u,dx),ease(.165,.07,u));
     }
   }
   if(i%4==0||last)bead(c,{hit.x+1.5,hit.y+u*6},r*.95,.08,.92*ease(.49,.08,u));
 }
 CGContextRestoreGState(c);
}
inline void melody(CGContextRef c,double t){
 // Short-lived notes over the piano, away from Lulu's face and the book.
 for(int j=0;j<16;j++){
   double u=(t-piano::Note(j*4).onset)/1.2;
   if(u<=0||u>=1)continue;
   double alpha=ease(0,.14,u)*ease(1,.66,u);
   CGContextSaveGState(c);
   CGContextTranslateCTM(c,491+48*(j%2)+24*sin(5*u+j),407-210*u);
   CGContextRotateCTM(c,.15+.20*sin(5*u+j));
   CGFloat size=(.83+.17*alpha)*(j%2?.87:1);
   CGContextScaleCTM(c,size,size);
   static const Shape note("M4 3 L4 -35 C19 -31 27 -24 22 -10 Q16 -20 10 -20 L10 9 C8 26 -22 26 -15 11 Q-8 0 4 3 Z");
   color(c,0xfff7dc,alpha);CGContextSetLineWidth(c,9);
   CGContextSetLineJoin(c,kCGLineJoinRound);CGContextAddPath(c,note.p);CGContextStrokePath(c);
   color(c,j%2?0x428bc7:0xf7a524,alpha);
   CGContextAddPath(c,note.p);CGContextFillPath(c);
   color(c,0xfff7cc,alpha);star(c,34,11,10+6*sin(u*M_PI));
   CGContextRestoreGState(c);
 }
}
inline void glasses(CGContextRef c,CGAffineTransform head){
 CGContextSaveGState(c);CGContextConcatCTM(c,head);
 static const Shape frames(
   "M229 305 L268 316 Q270 300 302 303 Q339 306 330 335 Q324 360 290 351 Q267 345 268 316 "
   "M331 324 Q340 320 346 326 M346 326 C357 296 382 298 379 318 C374 355 337 358 346 326 Z");
 color(c,0x332c40,.98);CGContextSetLineWidth(c,4.5);
 CGContextSetLineCap(c,kCGLineCapRound);CGContextAddPath(c,frames.p);CGContextStrokePath(c);
 CGContextRestoreGState(c);
}
inline void picture(NSImage *im,bool tea){
 const CGPoint o=origin(tea);
 gallery::draw(im,NSMakeRect(-2*o.x,-2*o.y,2*width,2*height));
}
// Reconstruct the lining concealed by the pot in the still. At full tilt
// the supporting palm moves left with the pot and exposes the inner sleeve.
inline void lining(CGContextRef c,CGAffineTransform can){
 const auto wrist=CGPointApplyAffineTransform({355,679},can);
 CGContextSaveGState(c);
 static const Shape fold("M287 619 L317 596 L386 627 L384 680 L363 697 L331 700 L306 658 Z");
 color(c,0x463037);
 CGContextAddPath(c,fold.p);CGContextFillPath(c);
 // Reveal the plaid edge under the moving white cuff.
 static const Shape shawl("M227 593 Q238 538 261 513 Q247 549 236 586 Z");
 color(c,0x4c2830);CGContextAddPath(c,shawl.p);CGContextFillPath(c);
 color(c,0xbd775d);
 CGContextMoveToPoint(c,308,617);
 CGContextAddLineToPoint(c,341,647);
 CGContextAddLineToPoint(c,332,699);
 CGContextAddLineToPoint(c,309,686);
 CGContextClosePath(c);CGContextFillPath(c);
 // Keep the hem at the elbow and join the other end to the moving palm.
 CGContextMoveToPoint(c,wrist.x-20,wrist.y-16);
 CGContextAddCurveToPoint(c,wrist.x+30,wrist.y-9,392,680,345,742);
 CGContextAddQuadCurveToPoint(c,324,686,wrist.x-20,wrist.y-16);
 color(c,0x543436);CGContextFillPath(c);
 color(c,0x291925);CGContextSetLineWidth(c,7);
 CGContextMoveToPoint(c,wrist.x+17,wrist.y-12);
 CGContextAddQuadCurveToPoint(c,400,677,345,743);CGContextStrokePath(c);
 color(c,0xd99740);CGContextSetLineWidth(c,3);
 CGContextMoveToPoint(c,wrist.x+17,wrist.y-12);
 CGContextAddQuadCurveToPoint(c,400,677,345,743);CGContextStrokePath(c);
 CGContextRestoreGState(c);
}
// The neck and its shadow remain anchored to the shirt, beneath the jaw
// and the loose front lock. The rim is drawn behind this whole overlap.
inline void collar(CGContextRef c){
 CGContextSaveGState(c);
 static const Shape nape("M167 352 L249 343 Q276 374 249 399 L255 415 Q229 387 185 386 Z");
 CGContextAddPath(c,nape.p);CGContextClip(c);
 piano::gradient(c,{235,369},{228,404},0xd1867a,0xffdcc6);
 static const Shape shade("M200 353 L275 344 L270 404 Q228 399 198 377 Z");
 color(c,0x8a5263,.13);CGContextAddPath(c,shade.p);CGContextFillPath(c);
 CGContextRestoreGState(c);
 static const Shape edge("M187 386 Q222 380 255 416");
 color(c,0x38335c);CGContextSetLineWidth(c,3);CGContextAddPath(c,edge.p);CGContextStrokePath(c);
}
// The still contains the outline of the resting elbow twice, in both the
// cardigan and the far sleeve. Extend the shadows beneath the moving arm.
inline void knit(CGContextRef c,NSImage *scene,bool back){
 static const Shape side("M176 506 Q208 446 237 466 L297 529 L355 517 L355 620 "
                         "C255 642 187 586 176 506 Z");
 static const Shape inner("M280 519 Q306 497 324 522 Q354 508 369 519 L371 540 "
                          "L350 566 L274 548 Z");
 CGContextSaveGState(c);
 CGContextAddPath(c,back?inner.p:side.p);CGContextClip(c);
 if(back){
   piano::gradient(c,{335,512},{343,536},0x8487af,0x555683);
 }else{
   // Continue the original cable stitch and placket from the adjacent
   // row of the cardigan, including the button exposed when the arm lifts.
   CGContextSaveGState(c);
   CGContextTranslateCTM(c,11,-33);picture(scene,false);
   CGContextRestoreGState(c);
   static const Shape placket("M208 611 L232 569 L355 581 L355 625 L218 631 Z");
   CGContextSaveGState(c);CGContextAddPath(c,placket.p);CGContextClip(c);
   CGContextTranslateCTM(c,10,-42);picture(scene,false);
   CGContextRestoreGState(c);
   color(c,0x32305c,.27);CGContextFillRect(c,CGRectMake(170,456,200,182));
 }
 CGContextRestoreGState(c);
}
inline void render(CGContextRef c,NSImage *scene,NSImage *clean,bool tea,double t,bool spectacles,bool locked,
                   bool preview,int hover,int pressed,double pressure,Daypart daylight=Daypart::Afternoon){
 const Pose p(tea,t);
 // Only the moving silhouettes can uncover pixels. Leave stationary
 // feet, chair and contact shadows untouched, even during a selection.
 const auto &base=rest(tea).layers;
 CGContextSaveGState(c);
 for(size_t i=1;i<base.size();i++)CGContextAddPath(c,base[i].shape->p);
 CGContextSetLineWidth(c,tea?12:18);CGContextSetLineJoin(c,kCGLineJoinRound);
 CGContextReplacePathWithStrokedPath(c);CGContextClip(c);
 picture(clean,tea);
 CGContextRestoreGState(c);
 for(size_t i=1;i<base.size();i++){
   CGContextSaveGState(c);CGContextAddPath(c,base[i].shape->p);CGContextEOClip(c);
   picture(clean,tea);
   CGContextRestoreGState(c);
 }
 if(!tea){
   // The source hands were painted across the key tops. Restore the bed
   // before drawing the new moving keys, fingers and cuffs independently.
   static const Shape oldHands("M272 355 L396 300 L448 280 L449 365 L464 407 "
     "L490 454 L598 612 L564 668 L338 618 L266 584 Z");
   CGContextSaveGState(c);CGContextAddPath(c,oldHands.p);CGContextClip(c);
   picture(clean,false);CGContextRestoreGState(c);
   piano::keys(c,p.hands->keys,hover,pressed,pressure);
   light::pianoLight(c,daylight);
 }
 // Back to front: shared outer rim, white keyline, original painted layers.
 // Drawing all the ink last hides every internal joint of the silhouette.
 CGContextSetLineJoin(c,kCGLineJoinRound);
 if(preview)for(int pass=0;pass<2;pass++){
   // Ivory follows the pointer. The stronger gold edge belongs only to
   // the locked selection, even while the other figure is moving.
   color(c,pass?0xfffef5:locked?0xffb21b:0xe4b676);
   CGContextSetLineWidth(c,locked?(pass?13:28):(pass?17:22));
   for(const auto &part:p.layers){
     CGContextSaveGState(c);CGContextConcatCTM(c,part.pose);
     CGContextAddPath(c,part.shape->p);CGContextDrawPath(c,kCGPathEOFillStroke);
     CGContextRestoreGState(c);
   }
   if(!tea)for(auto *hand:{&p.hands->near,&p.hands->far}){
     hand->palm(c);CGContextSetLineWidth(c,pass?8:15);CGContextDrawPath(c,kCGPathFillStroke);
   }
 }
 for(const auto &part:p.layers){
   if(!tea&&part.shape==base[1].shape){
     collar(c);p.hands->far.paint(c);
     light::pianoLight(c,daylight,&p.hands->far);
   }
   if(!tea&&part.shape==base[3].shape){
     p.hands->near.paint(c);
     light::pianoLight(c,daylight,&p.hands->near);
   }
   CGContextSaveGState(c);CGContextConcatCTM(c,part.pose);
   CGContextAddPath(c,part.shape->p);CGContextEOClip(c);
   picture(scene,tea);
   if(tea&&part.shape==base.front().shape)lining(c,p.can);
   if(!tea&&part.shape==base[0].shape)knit(c,scene,false);
   if(!tea&&part.shape==base[1].shape)knit(c,scene,true);
   CGContextRestoreGState(c);
 }
 if(tea)waterDrops(c,p,t);
 else{
   if(spectacles)glasses(c,p.head);
   melody(c,t);
 }
}
} // namespace garden

#include "GardenWalk.hpp"
@class GardenCard;
@protocol GardenCardTarget <NSObject>
-(void)gardenCard:(GardenCard*)card hovered:(BOOL)inside;
@end

@interface GardenCard : CharacterCard
@property(strong) NSImage *scene,*clean;
@property(strong) NSImage *walkArt;
@property garden::walk::Place place;
@property BOOL traveling;
@property garden::Daypart daylight;
@property NSTimeInterval elapsed,started,teaJoin;
@property BOOL tea,glasses;
@property NSInteger litKey,struck;
@property double pressure;
@property float previewVolume;
@property BOOL playingKey;
@property(strong) NSMutableArray<NSSound*> *keyVoices;
@property(strong) NSTimer *releaseKey;
@property(readonly) BOOL previewing;
-(void)trackPointer:(NSEvent*)event;
-(NSInteger)pitchAt:(NSPoint)point;
-(void)stopKey;
-(NSRect)nameRect;
@end
@implementation GardenCard
-(BOOL)previewing{return self.hovered||self.chosen;}
-(NSTrackingAreaOptions)trackingOptions{
 return [super trackingOptions]|NSTrackingMouseMoved;
}
-(void)trackPointer:(NSEvent*)event{
 if(_traveling||!self.enabled||self.window.attachedSheet)return;
 // The tracking area is rectangular. Resolve every move against the same
 // silhouette and name tag as a click, including moves onto nearby props.
 NSPoint point=[self.superview convertPoint:event.locationInWindow fromView:nil];
 BOOL left=event.type==NSEventTypeMouseExited;
 NSInteger pitch=left?0:[self pitchAt:point];
 if(_litKey!=pitch){
   _litKey=pitch;self.needsDisplay=YES;
   [self.window invalidateCursorRectsForView:self];
 }
 BOOL inside=!left&&!pitch&&[self hitTest:point]==self;
 if(inside!=self.hovered)[(id<GardenCardTarget>)self.target gardenCard:self hovered:inside];
}
-(CGPoint)artPoint:(NSPoint)point{
 auto o=garden::origin(_tea);
 return {2*(point.x*garden::width/NSWidth(self.superview.bounds)-o.x),
         2*(point.y*garden::height/NSMaxY(self.frame)-o.y)};
}
-(NSInteger)pitchAt:(NSPoint)point{
 if(_place!=garden::walk::Shop||_tea||!NSPointInRect(point,self.frame))return 0;
 auto q=[self artPoint:point];
 int pitch=garden::piano::keyAt(q);
 if(!pitch||q.x>557)return pitch;
 if(self.chosen){
   garden::Duet hands(_elapsed);
   return hands.far.covers(q)||hands.near.covers(q)?0:pitch;
 }
 const auto &hands=*garden::rest(false).hands;
 if(hands.far.covers(q)||hands.near.covers(q))return 0;
 return pitch;
}
-(void)stopKey{
 [_releaseKey invalidate];_releaseKey=nil;
 for(NSSound *voice in _keyVoices)[voice stop];
 _keyVoices=nil;_struck=0;_pressure=0;
 _playingKey=NO;_litKey=0;self.needsDisplay=YES;
}
-(void)playKey:(NSInteger)pitch{
 [_releaseKey invalidate];_releaseKey=nil;
 _struck=pitch;_pressure=1;self.needsDisplay=YES;
 // Let the previous note decay during a glissando. Bound the number of
 // live voices, including during rapid back-and-forth drags.
 if(!_keyVoices)_keyVoices=[NSMutableArray array];
 while(_keyVoices.count&&(_keyVoices.count>=6||!_keyVoices.firstObject.playing)){
   [_keyVoices.firstObject stop];[_keyVoices removeObjectAtIndex:0];
 }
 auto voice=[[NSSound alloc]initWithData:garden::piano::wave((int)pitch)];
 voice.volume=_previewVolume;
 if([voice play])[_keyVoices addObject:voice];
}
-(void)liftKey{
 if(!_struck||_releaseKey)return;
 // A held key stays down, including when the note has decayed.
 const double at=NSProcessInfo.processInfo.systemUptime;
 __weak GardenCard *weak=self;
 _releaseKey=[NSTimer timerWithTimeInterval:1./30 repeats:YES block:^(NSTimer *timer){
   GardenCard *card=weak;
   double age=NSProcessInfo.processInfo.systemUptime-at;
   card.pressure=garden::ease(.15,.025,age);
   card.needsDisplay=YES;
   if(!card||age>=.15){card.struck=0;[timer invalidate];card.releaseKey=nil;}
 }];
 [NSRunLoop.mainRunLoop addTimer:_releaseKey forMode:NSRunLoopCommonModes];
}
-(void)mouseDown:(NSEvent*)event{
 if(!self.enabled||self.window.attachedSheet)return;
 NSInteger pitch=[self pitchAt:[self.superview convertPoint:event.locationInWindow fromView:nil]];
 if(!pitch){[super mouseDown:event];return;}
 _playingKey=YES;_litKey=pitch;[self playKey:pitch];
}
-(void)mouseDragged:(NSEvent*)event{
 if(!_playingKey){[super mouseDragged:event];return;}
 NSInteger pitch=[self pitchAt:[self.superview convertPoint:event.locationInWindow fromView:nil]];
 if(pitch&&pitch!=_litKey)[self playKey:pitch];
 if(!pitch)[self liftKey];
 _litKey=pitch;self.needsDisplay=YES;
}
-(void)mouseUp:(NSEvent*)event{
 if(!_playingKey){[super mouseUp:event];return;}
 _playingKey=NO;[self liftKey];[self trackPointer:event];
}
-(void)mouseEntered:(NSEvent*)event{[self trackPointer:event];}
-(void)mouseMoved:(NSEvent*)event{[self trackPointer:event];}
-(void)mouseExited:(NSEvent*)event{[self trackPointer:event];}
-(void)setHovered:(BOOL)inside{
 if(inside==self.hovered)return;
 [super setHovered:inside];
 [self.window invalidateCursorRectsForView:self];
 self.needsDisplay=YES;
}
-(NSRect)nameRect{
 CGFloat w=NSWidth(self.superview.bounds);
 CGFloat center=_tea?.146:.85;
 if(_place==garden::walk::Entrance)center=garden::walk::labelX(_tea,w)/w;
 if(_place==garden::walk::Dining)center=_tea?.337:.77;
 CGFloat cx=center*w-NSMinX(self.frame);
 // Reserve the bottom of Lulu's outlined shoe, including on short displays.
 CGFloat inset=std::clamp(floor((w-470)/62),2.,8.);
 CGFloat h=std::min(31.,floor(NSMaxY(self.frame)*(1-873./garden::height))-inset-1);
 if(_place==garden::walk::Entrance){
   // Keep labels just under the edge of the veranda, clear of the shoes.
   const CGFloat y=round(NSMaxY(self.frame)*731/garden::height-NSMinY(self.frame)-h*.5);
   return NSMakeRect(round(cx)-57,y,114,h);
 }
 return NSMakeRect(round(cx)-57,NSHeight(self.bounds)-h-inset,114,h);
}
-(NSView*)hitTest:(NSPoint)point{
 if(self.hidden||_traveling||!NSPointInRect(point,self.frame))return nil;
 NSPoint local=[self convertPoint:point fromView:self.superview];
 if(NSPointInRect(local,NSInsetRect(self.nameRect,-3,-3)))return self;
 if(_place!=garden::walk::Shop){
   CGPoint q={point.x*garden::walk::canvas/NSWidth(self.superview.bounds),
              point.y*garden::height/NSMaxY(self.frame)};
   return garden::walk::hit(_place,_tea,q,self.previewing?_elapsed:0,_teaJoin)?self:nil;
 }
 auto q=[self artPoint:point];
 if(!_tea&&garden::piano::keyAt(q))return self;
 // Include the moving wrists and a little tolerance for small screens.
 // Empty floor and other characters' keepsakes do not select anyone.
 for(const auto &part:garden::rest(_tea).layers)
   if(part.shape->contains(CGPointApplyAffineTransform(q,CGAffineTransformInvert(part.pose))))return self;
 if(!_tea&&(garden::rest(false).hands->near.covers(q)||garden::rest(false).hands->far.covers(q)))return self;
 return nil;
}
-(void)resetCursorRects{
 if((self.hovered||_litKey)&&self.enabled)[self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];
}
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 if(_place!=garden::walk::Shop){
   [NSGraphicsContext saveGraphicsState];
   NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
   auto c=NSGraphicsContext.currentContext.CGContext;
   CGContextTranslateCTM(c,-NSMinX(self.frame),-NSMinY(self.frame));
   CGContextScaleCTM(c,NSWidth(self.superview.bounds)/garden::walk::canvas,NSMaxY(self.frame)/garden::height);
   garden::walk::render(c,_walkArt,_place,_tea,self.previewing,self.chosen,self.previewing?_elapsed:0,_glasses,_daylight,_teaJoin);
   [NSGraphicsContext restoreGraphicsState];
 }else if(self.previewing||!_tea){
   [NSGraphicsContext saveGraphicsState];
   NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
   auto c=NSGraphicsContext.currentContext.CGContext;
   auto o=garden::origin(_tea);
   CGFloat sx=NSWidth(self.superview.bounds)/garden::width,sy=NSMaxY(self.frame)/garden::height;
   CGContextTranslateCTM(c,o.x*sx-NSMinX(self.frame),o.y*sy-NSMinY(self.frame));
   CGContextScaleCTM(c,.5*sx,.5*sy);
   garden::render(c,_scene,_clean,_tea,self.previewing?_elapsed:0,_glasses,self.chosen,
                  self.previewing,_litKey,_struck,_pressure,_daylight);
   [NSGraphicsContext restoreGraphicsState];
   if(_litKey){
     // The label sits on the wooden panel so the pointer never covers it.
     static NSArray *names=@[@"C",@"C♯",@"D",@"D♯",@"E",@"F",@"F♯",@"G",@"G♯",@"A",@"A♯",@"B"];
     NSString *name=[NSString stringWithFormat:@"%@%ld",names[_litKey%12],(long)_litKey/12-1];
     NSRect note=NSMakeRect(round(1574*sx-NSMinX(self.frame)-24),
         round(485*sy-NSMinY(self.frame)-11),48,22);
     fill(note,11,[rgb(0x442d28)colorWithAlphaComponent:.88]);
     label(name,NSMinX(note),NSMidY(note),13,NSFontWeightSemibold,
           _pressure>0?sun():rgb(0xfff8e8),48,true);
   }
 }
 if(_traveling)return;
 NSRect tag=self.nameRect;
 if(!NSIntersectsRect(dirty,NSInsetRect(tag,-6,-6)))return;
 if(self.cell.isHighlighted)tag.origin.y+=1;
 NSColor *accent=rgb((unsigned)strtoul([self.record[@"accent"] UTF8String],nullptr,16));
 NSColor *brown=rgb(0x432f28);
 [NSGraphicsContext saveGraphicsState];
 NSShadow *shadow=[NSShadow new];shadow.shadowColor=[rgb(0x5b3828) colorWithAlphaComponent:.28];
 shadow.shadowOffset=NSMakeSize(0,-1);shadow.shadowBlurRadius=5;[shadow set];
 fill(tag,NSHeight(tag)*.5,self.chosen?sun():rgb(self.hovered?0xfff1ca:0xfffcf5));
 [NSGraphicsContext restoreGraphicsState];
 auto edge=roundBox(NSInsetRect(tag,.75,.75),NSHeight(tag)*.5);
 [(self.chosen?rgb(0xffedbd):self.hovered?rgb(0xefbd62):[accent colorWithAlphaComponent:.36]) setStroke];
 edge.lineWidth=1.5;[edge stroke];
 if(self.chosen){
   auto mark=[NSBezierPath bezierPath];mark.lineWidth=2.1;
   mark.lineJoinStyle=NSLineJoinStyleRound;mark.lineCapStyle=NSLineCapStyleRound;
   [mark moveToPoint:NSMakePoint(NSMinX(tag)+15,NSMidY(tag))];
   [mark relativeLineToPoint:NSMakePoint(4,4)];[mark relativeLineToPoint:NSMakePoint(8,-9)];
   [brown setStroke];[mark stroke];
 }else icon(self.record[@"symbol"],NSMinX(tag)+20,NSMidY(tag),14,accent);
 label(self.record[@"name"],NSMinX(tag)+25,NSMidY(tag),NSHeight(tag)<24?12:14,NSFontWeightSemibold,brown,80,true);
}
@end
