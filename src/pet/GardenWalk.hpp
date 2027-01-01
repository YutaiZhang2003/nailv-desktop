#pragma once
#include "GardenDining.hpp"
// The doorway uses two full figures on a transparent sheet. In the dining
// room the table hides part of each sitter. Trace only the visible islands.
namespace garden::walk {
// The rail, Option-arrows and the camera all follow the path into the house.
enum Place : NSInteger { Entrance, Shop, Dining };
inline NSString *symbol(Place p){
 return p==Entrance?@"door.left.hand.open":p==Shop?@"water.waves":@"cup.and.saucer.fill";
}
constexpr double canvas=1672, sheetW=1374, sheetH=1145;
inline NSString *name(Place p){
 return p==Shop?@"海边花店":p==Entrance?@"花店门口":@"共享餐厅";
}
inline NSString *activity(Place p,bool tea){
 if(p==Shop)return tea?@"浇花":@"弹钢琴";
 if(p==Entrance)return tea?@"整理花束":@"拍照";
 return tea?@"喝茶":@"尝草莓蛋糕";
}
inline NSRect frame(Place p,bool tea,CGFloat w,CGFloat h){
 CGFloat bw=ceil((p==Shop?.285:.5)*w),y=floor((p==Shop?.25:p==Entrance?.085:.19)*h);
 return NSMakeRect(tea?0:w-bw,y,bw,h-y);
}
// Stand 1.20 m behind the v7 garden marker. Both leaves are held fully open
// while the two people are here. They stand between the leaves, off the stairs.
namespace porch {
constexpr double pitch=3*M_PI/180, eye=1.02, path=19.45+1.20;
inline CGPoint project(double x,double y,double z=0){
 const double a=cos(pitch),b=sin(pitch),d=path-y,h=eye-z;
 const double k=canvas*.5/(d*a+h*b);
 return {canvas*.5+x*k,height*.5+(h*a-d*b)*k};
}
// The v7 opening is fixed. Swing each full-width leaf about its jamb.
constexpr double gateY=15.60,halfGate=1.40,leafHeight=2.09;
inline CGPoint latch(double angle){
 return {halfGate*(1-cos(angle)),gateY+halfGate*sin(angle)};
}
constexpr double openAngle(){return 120*M_PI/180;}
constexpr double actorX=1.20,actorY=16.68;
}
constexpr CGFloat porchScale=.309;
inline CGFloat deckX(bool tea){return porch::project(tea?-porch::actorX:porch::actorX,porch::actorY).x;}
inline CGFloat labelX(bool tea,CGFloat width){
 // Keep the entire name button (including the hit slop) off the steps.
 CGFloat left=std::min(deckX(true)*width/canvas,.389*width-63);
 return tea?left:width-left;
}
inline CGFloat sole(bool tea){return tea?1134:1128;}
inline CGAffineTransform standing(bool tea){
 return CGAffineTransformMake(porchScale,0,0,porchScale,
      deckX(tea)-(tea?386:998)*porchScale,porch::project(0,porch::actorY).y-sole(tea)*porchScale);
}
inline NSRect movingArea(bool tea){
 // Head, hands and camera flash, with a margin for the moving contour.
 auto source=tea?CGRectMake(136,-38,555,755):CGRectMake(716,46,540,594);
 return CGRectApplyAffineTransform(source,standing(tea));
}
inline const Shape &coat(bool tea){
 static const Shape left(
  "M304 336 L421 334 Q464 350 479 377 L534 524 Q526 538 547 575 "
  "Q554 592 530 638 L546 682 L531 711 L539 730 L547 779 L528 807 L499 819 "
  "L522 918 Q483 960 403 963 L398 986 L417 1018 L410 1033 "
  "C417 1073 469 1066 463 1107 Q449 1118 418 1114 L416 1129 "
  "Q380 1142 337 1126 L317 1111 L302 1114 L280 1108 L282 1070 "
  "Q276 1057 291 1022 L285 1014 L303 981 L304 957 Q248 951 206 919 "
  "L212 902 L205 897 L240 812 L196 783 L216 743 Q201 735 224 696 "
  "Q186 649 195 626 L210 610 Q187 568 218 547 L258 501 "
  "Q239 475 269 438 Q268 367 304 336 Z");
 static const Shape right(
  "M968 365 L1083 377 Q1102 428 1151 492 Q1131 513 1095 515 L1094 545 "
  "Q1156 580 1139 617 L1146 640 L1183 675 Q1164 721 1067 747 "
  "Q1035 807 1051 818 Q1084 847 1128 958 Q1189 1002 1150 1037 "
  "Q1151 1094 1091 1103 Q1058 1095 1087 1023 Q1098 990 1061 945 L1023 886 "
  "Q1022 978 1041 1032 L1048 1099 Q1047 1133 974 1125 "
  "Q951 1123 969 1071 L983 1037 Q987 997 958 908 L948 815 L936 758 "
  "Q888 743 874 721 L894 670 L883 664 L888 640 Q869 619 905 568 "
  "L923 505 L928 427 Z");
 return tea?left:right;
}
inline const Shape &head(bool tea){
 static const Shape left(
  "M201 201 Q159 178 202 113 C263 -6 409 -35 454 66 L459 92 "
  "Q487 70 493 136 L529 164 L528 215 Q590 256 527 294 L512 285 "
  "L512 330 L492 341 L483 318 Q469 352 413 350 L405 330 L373 327 "
  "Q377 379 351 393 L343 390 L358 351 Q291 367 255 342 "
  "Q212 359 205 317 Q182 309 190 271 Q164 251 201 201 Z");
 static const Shape right(
  "M934 166 C945 74 1090 55 1147 136 Q1228 252 1192 321 "
  "Q1198 358 1170 375 Q1161 416 1092 408 L1078 415 L1043 377 "
  "Q987 400 949 369 Q894 383 881 336 L877 304 Q841 257 934 166 Z");
 return tea?left:right;
}
inline const Shape &held(bool tea){
 static const Shape left(
  "M343 565 L374 514 L419 527 L413 485 L392 417 L405 412 Q395 363 450 344 "
  "L470 358 Q473 335 513 343 L518 312 Q545 314 559 347 L570 368 "
  "Q595 337 627 351 L609 378 L622 404 L611 411 Q651 425 647 455 "
  "L628 455 L631 491 L602 489 L603 502 L571 501 L531 521 "
  "Q548 538 502 571 L515 624 L493 619 L488 641 L476 599 L467 663 "
  "L454 653 L438 663 L447 629 L413 624 L409 593 L424 575 L394 571 Q368 582 343 565 Z");
 static const Shape right(
  "M794 431 L804 424 Q777 329 858 343 L867 361 L875 360 L875 341 "
  "L928 343 L930 363 L944 364 L950 373 L958 374 L956 445 "
  "Q978 449 986 475 Q1028 464 1044 511 L1067 542 L1047 576 "
  "Q987 603 920 550 Q861 590 813 513 Q778 487 801 454 Z");
 return tea?left:right;
}
// Keep the beret, side ribbon, glasses, earring and front curl on the
// same joint. The chin crosses the neckline, not the patterned shawl.
inline const Shape &teaHead(){
 static const Shape shape(
  "M488 424 C465 421 474 382 503 361 C522 346 543 342 561 353 "
  "Q573 360 571 371 Q574 366 585 380 L586 383 Q593 384 593 388 "
  "Q601 389 601 396 Q607 401 605 405 Q611 408 608 415 "
  "Q627 422 612 427 Q623 442 604 447 Q603 465 580 466 "
  "L572 462 Q565 462 558 459 Q567 475 558 488 Q560 472 543 463 "
  "Q542 471 534 467 Q528 477 513 472 Q502 477 495 465 Q483 465 483 452 "
  "Q470 445 488 424 Z");
 return shape;
}
inline const Shape &sitter(bool tea){
 static const Shape left(
  "M529 474 L529 458 L545 451 L577 448 Q592 466 595 479 "
  "L605 507 Q607 520 614 532 L545 560 L545 572 L570 577 "
  "Q649 581 655 617 L670 686 Q664 697 640 697 L637 705 "
  "Q648 735 662 746 Q676 765 649 765 Q644 783 587 759 L587 737 "
  "L595 707 Q568 709 550 688 L567 645 L547 630 Q516 652 497 633 "
  "L503 614 Q492 594 506 572 L511 538 Q512 497 529 474 Z");
 static const Shape right(
  "M1303 400 C1315 336 1413 358 1429 435 Q1435 457 1422 470 "
  "Q1435 505 1384 512 L1400 560 L1384 574 L1356 692 "
  "Q1295 718 1222 675 L1222 651 L1271 608 Q1233 601 1229 598 "
  "Q1238 572 1274 585 L1303 586 Q1302 523 1325 505 Q1305 505 1293 484 "
  "L1281 469 Q1261 450 1303 400 Z "
  // The near table leg occludes the lap. Its left side and the apron
  // bound the legs even while the fork is lifted and the outline is lit.
  "M1144 653 L1193 658 L1196 703 Q1177 755 1178 784 Q1186 803 1182 818 "
  "L1161 822 L1157 818 Q1101 834 1101 807 Q1041 799 1110 769 "
  "Q1124 763 1127 738 Z");
 return tea?left:right;
}
inline const Shape &cupShape(){
 static const Shape cup(
  "M567 496 Q572 472 587 471 L593 471 L593 469 Q605 465.5 624 467.5 "
  "Q624 475 621 486 Q629 491 613 501 L605 505 L602 509 "
  "Q592 511 595 498 Q596 495 601 492 L595 486 L591 486 L588 492 L579 504 Q573 504 567 496 Z");
 return cup;
}
// A small tolerance in artwork pixels makes fine details easy to point at,
// without treating the whole table, chair or a gap between limbs as a pet.
inline bool hitShape(const Shape &s,CGPoint q){
 if(!CGRectContainsPoint(CGRectInset(CGPathGetBoundingBox(s.p),-3,-3),q))return false;
 for(auto d:{CGPoint{0,0},CGPoint{-3,0},CGPoint{3,0},CGPoint{0,-3},CGPoint{0,3}})
   if(CGPathContainsPoint(s.p,nullptr,{q.x+d.x,q.y+d.y},false))return true;
 return false;
}
constexpr Lift bouquet{.02,1.18,1.18,2.34},camera{.06,.96,1.68,2.56};
constexpr Lift teacup{.14,1.41,1.94,3.24};
struct Gesture {
 CGAffineTransform look=CGAffineTransformIdentity,reach=CGAffineTransformIdentity;
 double flash=0,breath=0;
 Gesture(Place place,bool tea,double t,double teaJoin=0){
   if(place==Entrance){
     if(tea){
       const double gather=bouquet.at(t),twist=bell(t,2.44,1.37);
       look=joint(377,335,.054*gather-.026*twist,1.8*twist,3*gather);
       reach=joint(431,545,-.088*gather+.053*twist,-4*gather+4*twist,-12*gather-3*twist);
     }else{
       const double lift=camera.at(t);
       flash=bell(t,1.31,.16);
       const double press=bell(t,1.36,.15)-.45*bell(t,1.59,.15);
       look=joint(1019,375,-.055*lift+.025*bell(t,3.1,.84),-3*lift,3*lift);
       reach=joint(1031,536,.132*lift,-1*lift,-5*lift+3*press);
     }
   }else if(tea){
     // Let the cup pause below her mouth, then tilt it around the near
     // rim. The head follows the hands a beat later and rises as she sips.
     const double phase=teacup.cue(t);
     const double lift=ease(teacup.from,.84,phase),sip=ease(1.05,teacup.held,phase);
     // Reversing a lowering cup rejoins the lift at the same height.
     // Ease the new exhale in from the relaxed return pose as well.
     breath=ease(.57,.83,t)*ease(1.30,1.04,t)*ease(teaJoin,teaJoin+.22,t);
     auto bow=[](double k){return joint(554,464,.104*k,.85*k,1.55*k);};
     constexpr double sipping=.58;
     look=bow(ease(.25,.91,phase)*(sipping+(1-sipping)*breath));
     // Aim for the final lip position throughout the approach, even if
     // the sound takes over while the cup is being lowered on hover.
     const auto lips=CGPointApplyAffineTransform({577.8,450.7},bow(sipping));
     const double dx=-8.1*lift*(1-sip)+(lips.x+.9-594.6)*sip;
     const double dy=-9.2*lift*(1-sip)+(lips.y+1.0-471)*sip;
     reach=joint(594.6,471,-.082*lift-.145*sip-.038*bell(t,1.69,.37),dx,dy);
   }
 }
};
inline void outline(CGContextRef c,const Layers &layers,bool chosen,double scale){
 CGContextSaveGState(c);
 // Intersect the exteriors before stroking: a resting hand on a sleeve
 // is not an outer edge, even where two moving contours overlap.
 for(auto &part:layers){
   CGContextAddRect(c,CGRectMake(-30,-30,canvas+60,sheetH+60));
   CGContextSaveGState(c);CGContextConcatCTM(c,part.pose);
   CGContextAddPath(c,part.shape->p);CGContextRestoreGState(c);CGContextEOClip(c);
 }
 CGContextSetLineJoin(c,kCGLineJoinRound);
 for(int pass=0;pass<2;++pass){
   color(c,pass?0xfffef5:chosen?0xffb21b:0xe4b676);
   CGContextSetLineWidth(c,(chosen?(pass?6.5:14):(pass?8.5:11))*scale);
   for(const Part &p:layers){
     CGContextSaveGState(c);CGContextConcatCTM(c,p.pose);
     CGContextAddPath(c,p.shape->p);CGContextStrokePath(c);CGContextRestoreGState(c);
   }
 }
 CGContextRestoreGState(c);
}
inline void texture(CGContextRef c,NSImage *art,NSRect paint,const Part &part){
 CGContextSaveGState(c);CGContextConcatCTM(c,part.pose);
 CGContextAddPath(c,part.shape->p);CGContextClip(c);
 gallery::draw(art,paint);CGContextRestoreGState(c);
}
inline void frames(CGContextRef c,bool doorway){
 static const Shape near(
  "M908 281 L925 286 C946 267 973 292 961 317 C949 343 923 319 925 286 "
  "M963 307 Q975 300 986 316 C991 289 1045 296 1047 319 C1049 352 986 359 986 316 M1047 319 L1086 313");
 static const Shape far(
  "M1291 455 Q1308 445 1311 463 C1314 480 1292 481 1291 455 "
  "M1311 464 Q1317 460 1322 467 C1326 454 1352 459 1350 471 C1347 487 1319 483 1322 467 M1350 471 L1370 466");
 color(c,0x3e3648,.96);CGContextSetLineWidth(c,doorway?3.2:1.45);
 CGContextAddPath(c,doorway?near.p:far.p);CGContextStrokePath(c);
}
} // namespace garden::walk
#include "GardenCake.hpp"
namespace garden::walk {
inline double selectionCue(Place place,bool tea,double t){
 if(place==Shop)return tea?waterLift.cue(t):0;
 if(place==Entrance)return (tea?bouquet:camera).cue(t);
 if(tea)return teacup.cue(t);
 // An empty fork must never reverse into a full one on selection.
 return t>=cake::loaded?0:t;
}
inline bool hit(Place place,bool tea,CGPoint q,double t,double teaJoin=0){
 if(place==Dining&&!tea)return cake::hit(q,t);
 Gesture g(place,tea,t,teaJoin);
 auto test=[&](const Shape &shape,CGAffineTransform pose){
   return hitShape(shape,CGPointApplyAffineTransform(q,CGAffineTransformInvert(pose)))||hitShape(shape,q);
 };
 if(place==Dining)return hitShape(sitter(true),q)||test(teaHead(),g.look)||test(cupShape(),g.reach);
 q=CGPointApplyAffineTransform(q,CGAffineTransformInvert(standing(tea)));
 return hitShape(coat(tea),q)||test(head(tea),g.look)||test(held(tea),g.reach);
}

inline void path(CGContextRef c,const Shape &shape,unsigned tint,double opacity=1){
 color(c,tint,opacity);CGContextAddPath(c,shape.p);CGContextFillPath(c);
}
inline void entrance(CGContextRef c,NSImage *art,bool tea,bool active,bool chosen,double t,bool glasses,Daypart time){
 const NSRect paint=NSMakeRect(0,0,sheetW,sheetH);
 const Gesture g(Entrance,tea,t);
 // The cast shadow stays on the planks. The two porch lights are now
 // outside the pair, so their shadows fall toward the centre at dusk.
 const bool lamps=time==Daypart::Evening||time==Daypart::Night;
 const CGFloat shear=lamps?(tea?-.185:.185):time==Daypart::Morning?-.21:.215;
 CGContextSaveGState(c);
 // Only the floor strip between the bottom rail of the open door and
 // the nearer wooden handrail can receive this shadow.
 const auto tip=porch::latch(porch::openAngle());
 const auto toe=porch::project(-tip.x,tip.y);
 CGPoint rim[]={porch::project(-porch::halfGate,porch::gateY),{639,594},{617,664},{toe.x,664},toe};
 if(!tea)for(auto &p:rim)p.x=canvas-p.x;
 CGContextAddLines(c,rim,sizeof(rim)/sizeof(*rim));
 CGContextClosePath(c);CGContextClip(c);
 CGContextConcatCTM(c,standing(tea));
 CGContextConcatCTM(c,CGAffineTransformMake(1,0,shear,.105,-shear*sole(tea),.895*sole(tea)));
 color(c,0x36213e,lamps?.27:.18);
 for(const Shape *piece:{&coat(tea),&head(tea),&held(tea)})CGContextAddPath(c,piece->p);
 CGContextFillPath(c);
 CGContextRestoreGState(c);
 CGContextConcatCTM(c,standing(tea));
 const NSRect box=NSMakeRect(tea?90:695,-20,607,1195);
 CGContextClipToRect(c,box);
 // Contact at the two soles and a broader soft shadow on the floorboards.
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,tea?365:1040,tea?1108:1104);
 CGContextScaleCTM(c,1,.208);light::glow(c,0,0,264,0x492320,.48);
 light::glow(c,tea?0:-38,52,121,0x412122,.42);
 CGContextRestoreGState(c);
 const Part face={&head(tea),g.look},hands={&held(tea),g.reach};
 if(active)outline(c,{{&coat(tea)},face,hands},chosen,1/porchScale);
 if(CGAffineTransformIsIdentity(g.look)&&CGAffineTransformIsIdentity(g.reach)){
   gallery::draw(art,paint);
   if(!tea&&glasses)frames(c,true);
   return;
 }
 // Leave the feet on the floor. Only the collar and the inner sleeves are
 // exposed under the two articulated layers near the limits of travel.
 CGContextSaveGState(c);
 for(auto part:{face,hands}){
   CGContextAddRect(c,box);CGContextAddPath(c,part.shape->p);CGContextEOClip(c);
 }
 gallery::draw(art,paint);CGContextRestoreGState(c);
 CGContextSaveGState(c);
 CGContextAddPath(c,coat(tea).p);CGContextClip(c);
 // Extend the fabric only into the opening underneath the original crop.
 // This preserves the painted choker, embroidery and seams at the wrists.
 texture(c,art,NSOffsetRect(paint,0,-9),{face.shape});
 CGContextAddPath(c,hands.shape->p);CGContextClip(c);
 if(tea){
   gallery::draw(art,NSOffsetRect(paint,169,-103));
   CGContextClipToRect(c,CGRectMake(412,571,116,127));
   gallery::draw(art,NSOffsetRect(paint,15,-217));
 }else{
   // The dark blouse ends just above the belt, behind the raised camera.
   gallery::draw(art,NSOffsetRect(paint,-24,6));
   CGContextClipToRect(c,CGRectMake(907,524,131,60));
   gallery::draw(art,NSOffsetRect(paint,-6,-16));
 }
 CGContextRestoreGState(c);
 texture(c,art,paint,face);
 if(!tea&&glasses){CGContextSaveGState(c);CGContextConcatCTM(c,g.look);frames(c,true);CGContextRestoreGState(c);}
 texture(c,art,paint,hands);
 if(!active)return;
 CGContextConcatCTM(c,g.reach);
 if(!tea){
   // The shutter reflection travels across the lens immediately before exposure.
   double focus=bell(t,1.06,.28);
   color(c,0xf0fdff,.86*focus);star(c,859+26*focus,393,10);
   if(g.flash>0){
     light::glow(c,894,357,112,0xfffcdb,.9*g.flash);
     color(c,0xfffef6,g.flash);star(c,892,357,42*g.flash);
   }
 }else{
   // Two small glints along the florist's ribbon, after the bouquet settles.
   for(int i=0;i<2;i++){
     double k=bell(t,2.28+i*.28,.39);
     color(c,0xfff6b5,k);star(c,461+i*36,534-i*23,14*k);
   }
 }
}
inline void steam(CGContextRef c,const Gesture &g,double t){
 // Two tapered wisps start at the rim. A breath bends their tips first
 // across the cup, then away from her face. Keep the glasses clear.
 const auto top=CGPointApplyAffineTransform({614,469},g.reach);
 const double warm=ease(0,.32,t)*ease(cycle,cycle-.6,t)*ease(597,605,top.x);
 const double breeze=.82*g.breath+.18*bell(t,1.2,.43);
 if(warm<=.001)return;
 CGContextSaveGState(c);
 CGContextSetLineCap(c,kCGLineCapRound);
 for(int j=0;j<2;j++){
   // One stroke per wisp avoids bright dots where translucent caps meet.
   CGContextMoveToPoint(c,top.x-5+j*7,top.y-1);
   for(int i=1;i<=14;i++){
     const double u=i/14.,phase=6.5*u-4*t+j*1.7;
     const double drift=breeze*pow(u,1.45);
     const CGPoint p={top.x-5+j*7+u*(6+4*sin(phase))+drift*(30+5*j),
                      top.y-1-(36+6*j)*u+drift*22+2*u*cos(phase)};
     CGContextAddLineToPoint(c,p.x,p.y);
   }
   color(c,0xfffae8,warm*(.38+.08*sin(4*t+j*1.7))*(1-.2*breeze));
   CGContextSetLineWidth(c,1.7-.2*j);
   CGContextStrokePath(c);
 }
 CGContextRestoreGState(c);
}
inline CGGradientRef teaFeather(){
 static CGGradientRef alpha=[]{
   auto space=CGColorSpaceCreateDeviceGray();
   const CGFloat stops[]={1,1,1,0};
   auto result=CGGradientCreateWithColorComponents(space,stops,nullptr,2);
   CGColorSpaceRelease(space);return result;
 }();
 return alpha;
}
inline void teaFace(CGContextRef c,NSImage *art,NSRect paint,const Gesture &g){
 texture(c,art,paint,{&teaHead(),g.look});
 if(g.breath<.001)return;
 // The smile narrows while she gently blows across the top of the cup.
 CGContextSaveGState(c);
 CGContextConcatCTM(c,g.look);
 CGContextSetAlpha(c,g.breath);
 CGContextClipToRect(c,CGRectMake(568,446,19,9));
 CGContextBeginTransparencyLayer(c,nullptr);
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,578,450);CGContextScaleCTM(c,1.4,3.1);CGContextTranslateCTM(c,-577,-454.3);
 gallery::draw(art,paint);
 CGContextRestoreGState(c);
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,kCGBlendModeDestinationIn);
 CGContextTranslateCTM(c,577.45,450.5);CGContextScaleCTM(c,1,.5);
 CGContextDrawRadialGradient(c,teaFeather(),CGPointZero,4.8,CGPointZero,8.7,
                             kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
 CGContextRestoreGState(c);
 color(c,0x9e4c38,.87);
 CGContextFillEllipseInRect(c,CGRectMake(576.4,449.4,3.7,2.65));
 color(c,0xfaa082,.85);
 CGContextFillEllipseInRect(c,CGRectMake(577.1,450.9,2.35,.94));
 CGContextEndTransparencyLayer(c);
 CGContextRestoreGState(c);
}
inline void teaPose(CGContextRef c,NSImage *art,NSRect paint,const Gesture &g,double t,bool chosen){
 const Part headPart={&teaHead(),g.look},hand={&cupShape(),g.reach};
 const bool bends=!CGAffineTransformIsIdentity(g.look),lifts=!CGAffineTransformIsIdentity(g.reach);
 if(bends){
   // Reveal wall and countertop behind the moving hat and bob. Sample the
   // lit plate at the same height, so all four lighting states follow it.
   static const Shape behindHat("M487 374 C474 388 464 426 490 426 L500 396 Z");
   static const Shape behindCurl("M484 426 Q471 444 486 455 L491 443 Z");
   texture(c,art,NSOffsetRect(paint,11,0),{&behindHat});
   texture(c,art,NSOffsetRect(paint,15,0),{&behindCurl});
   CGContextSaveGState(c);
   CGContextAddPath(c,teaHead().p);CGContextClip(c);
   gallery::draw(art,NSOffsetRect(paint,13,0));
   CGContextSaveGState(c);
   CGContextClipToRect(c,CGRectMake(479,338,110,40));
   gallery::draw(art,NSOffsetRect(paint,0,15));
   CGContextRestoreGState(c);
   CGContextClipToRect(c,CGRectMake(466,447,69,31));
   gallery::draw(art,NSOffsetRect(paint,64,0));
   CGContextRestoreGState(c);
 }
 if(lifts){
   static const Shape oldCup(
    "M588 475 L591 466 L626 465 L627 488 Q631 494 608 506 L606 510 L591 512 Z");
   CGContextSaveGState(c);
   const double reveal=ease(.14,.45,teacup.cue(t));
   CGContextAddPath(c,oldCup.p);CGContextClip(c);
   // Continue the cabinet face and the brass pull behind the raised palm.
   CGContextTranslateCTM(c,627,0);CGContextScaleCTM(c,8,1);CGContextTranslateCTM(c,-628.6,0);
   auto uncover=[&]{
     [art drawInRect:paint fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
            fraction:reveal respectFlipped:YES hints:nil];
   };
   uncover();
   CGContextRestoreGState(c);
   // Extend the dark placket only into the gap left by the moving wrists.
   static const Shape shirt("M564 494 L574 477 L592 470 L597 489 Q593 501 590 517 Q590 530 583 528 L568 532 Z");
   CGContextSaveGState(c);
   CGContextAddPath(c,shirt.p);CGContextClip(c);
   CGContextBeginTransparencyLayer(c,nullptr);
   CGContextSaveGState(c);
   CGContextTranslateCTM(c,585,527);CGContextScaleCTM(c,2.4,3.8);CGContextTranslateCTM(c,-585.9,-527);
   uncover();
   CGContextRestoreGState(c);
   // Blend back into the painted seam below the cuffs.
   CGContextSetBlendMode(c,kCGBlendModeDestinationIn);
   CGContextDrawLinearGradient(c,teaFeather(),{580,519},{588,525},
                               kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
   CGContextEndTransparencyLayer(c);
   CGContextRestoreGState(c);
   // The sleeve follows the rotation at the cuff but stays fixed at the
   // elbow. Both hands and the cup share one rigid transform.
   static const Shape near("M567 494 L582 500 Q585 513 577 529 Q567 551 558 544 Q550 536 567 494 Z");
   static const Shape far("M594 498 L607 503 Q609 530 603 535 Q585 545 594 498 Z");
   auto fit=[&](const Shape &s,CGPoint cuff,CGPoint elbow){
     auto q=CGPointApplyAffineTransform(cuff,g.reach);
     const double a=g.reach.a,b=g.reach.b;
     const double dx=(q.x-elbow.x-a*(cuff.x-elbow.x))/(cuff.y-elbow.y);
     const double dy=(q.y-elbow.y-b*(cuff.x-elbow.x))/(cuff.y-elbow.y);
     texture(c,art,paint,{&s,CGAffineTransformMake(a,b,dx,dy,(1-a)*elbow.x-dx*elbow.y,
                                                          (1-dy)*elbow.y-b*elbow.x)});
   };
   fit(far,{600,505},{598,536});fit(near,{575,499},{563,545});
 }
 if(bends)teaFace(c,art,paint,g);
 outline(c,{{&sitter(true)},headPart,hand},chosen,1);
 if(lifts)texture(c,art,paint,hand);
 steam(c,g,t);
}
inline void dining(CGContextRef c,NSImage *art,bool tea,bool active,bool chosen,double t,bool glasses,double teaJoin=0){
 const NSRect paint=NSMakeRect(0,0,canvas,height);
 if(!active){if(!tea&&glasses)frames(c,false);return;}
 if(tea)teaPose(c,art,paint,Gesture(Dining,true,t,teaJoin),t,chosen);
 else cake::draw(c,art,paint,t,glasses,chosen);
}
inline void render(CGContextRef c,NSImage *art,Place place,bool tea,bool active,bool chosen,double t,bool glasses,Daypart time,double teaJoin=0){
 if(place==Entrance)entrance(c,art,tea,active,chosen,t,glasses,time);
 else dining(c,art,tea,active,chosen,t,glasses,teaJoin);
}

// The camera backs up along the centreline of the path without changing
// the floor plan, eye height, or 90 degree horizontal lens.
// Only map the painting at scene load. Nothing moves with the animation timer.
namespace porch {

inline bool onSteps(CGPoint p){
 static const CGPoint side[]={project(.65,17.10),project(.65,17.10,-.16),
   project(.65,17.42,-.16),project(.65,17.42,-.32),project(.65,17.74,-.32),project(.65,17.74,-.48)};
 auto last=side[0];
 if(p.y<last.y)return false;
 for(size_t n=1;n<sizeof(side)/sizeof(*side);++n){
   auto next=side[n];
   if(p.y<=next.y){
     CGFloat right=last.x+(next.x-last.x)*(p.y-last.y)/(next.y-last.y);
     return fabs(p.x-canvas*.5)<=right-canvas*.5;
   }
   last=next;
 }
 return false;
}
struct Strip {
 double row,left,right;
 CGPoint corner; // right corner in screen coordinates, reflected about the centre
};
// Project only the two moving leaves. The wall, lanterns, interior, figures
// and landing retain their registered positions, even behind transparent glass.
// All material coordinates refer to the 1672 x 941 porch painting.
struct DoorRay {
 static constexpr double D=path-gateY;
 double dx,dy,oldDy,forward,slope;
 DoorRay(CGPoint end,CGPoint oldEnd,double row):
   dx(end.x-halfGate),dy(end.y-gateY),oldDy(oldEnd.y-gateY) {
   const double f=canvas*.5,down=row-height*.5;
   forward=f*cos(pitch)-down*sin(pitch);
   slope=(f*sin(pitch)+down*cos(pitch))/forward;
 }
 template<class Sampler>
 light::RGB paint(bool west,double side,float u,float v,light::RGB color,const Sampler &sample)const{
   // Intersection at horizontal leaf fraction t, height z above the porch.
   double ratio=(canvas*.5-side)/forward;
   double t=(ratio*D-halfGate)/(dx+ratio*dy);
   double z=eye-slope*(D-dy*t);
   // The fixed top beam and the decking extend behind the old stiles.
   // Continue the header by one glazing bay and the floor by whole
   // board widths, with spacing increasing away from the horizon.
   const float at=west?u:canvas-u;
   auto tex=[&](float x,float y){return sample(west?x:canvas-x,y);};
   if(at>=418&&at<=614){
     float k=std::clamp((609-at)/168,0.f,1.f);
     float topEdge=249-69*k,foot=596+59*k;
     float fade=std::clamp(std::min((at-418)/10,(614-at)/5),0.f,1.f);
     if(v>topEdge-9&&v<252){
       float alpha=fade*std::clamp((v-topEdge+9)/6,0.f,1.f);
       color=light::mix(color,tex(at+(v<209?107:260),v),alpha);
     }
     if(v>590&&v<foot+5){
       float alpha=fade*std::clamp((foot+5-v)/3,0.f,1.f);
       float x=at+6*(v-427)*.245f;
       color=light::mix(color,tex(x,v)*.93f,alpha);
     }
   }
   // Project the physical point back into the original painted leaf.
   // Side stiles have their own thickness. Light and flowers seen
   // through the new area of glass belong to the stationary shop.
   double s=t*(D-oldDy)/(D-oldDy*t);
   double along=std::clamp(s,0.,1.);
   // The two seams in the original art are slightly asymmetric.
   const double hinge=west?609:1061,seam=west?441:1228;
   float across=s>1?seam+(west?-255:255)*(s-1):hinge+(seam-hinge)*s;
   float downArt=596+59*along-(347+128*along)*z/leafHeight;
   float local=west?across:canvas-across;
   float amount=std::min({1.f,(local-429.f)*.8f,(611-local)*.9f,
                          float((leafHeight-z)*181+1.6),float(z*185+2.8)});
   if(amount>0){
     auto frame=sample(across,downArt);
     if(side<435&&local>452&&local<500){
       const float fy=1-z/leafHeight;
       float pane=std::min({1.f,(local-453)/3,(499-local)/4,
                          (fy-.035f)*150,(.934f-fy)*150,float((435-side)*.06)});
       for(float rail:{.207f,.398f,.58f,.764f})
         pane=std::min(pane,(fabsf(fy-rail)-.0145f)*145);
       if(pane>0)frame=light::mix(frame,color,.86f*pane);
     }
     color=light::mix(color,frame,amount);
   }
   return color;
 }
};
// Art coordinates refer to the upper edge of each nosing, not the shadow
// below its fascia. Pin the full tread and the back seam of each riser.
inline void registerView(uint8_t *dst,size_t w,size_t h){
 if(w!=size_t(canvas)||h!=size_t(height))return;
 const auto end=latch(openAngle());
 // Match the stationary walls and floor to the pose in the source painting.
 const auto oldEnd=latch(atan2(1.34,-.32));
 const auto toe=project(oldEnd.x,oldEnd.y),top=project(oldEnd.x,oldEnd.y,leafHeight);
 const Strip marks[]={
   {0,651,1021,{1021,0}},
   {180,651,1021,{1021,top.y}},
   {249,651,1021,{1021,project(halfGate,gateY,leafHeight).y}},
   {300,651,1022,project(2.4,9.60,2.70)},
   {443,655,1018,{1019,project(0,3.555,.76).y}},
   {509,655,1018,project(2.4,9.60)},
   {545,656,1017,{1016,project(0,13.21).y}},
   {596,656,1017,{1016,project(halfGate,gateY).y}},
   {655,675,992,{995,toe.y}},
   {662,682,984,project(.65,17.10)},
   {703,682,984,project(.65,17.10,-.16)},
   {727,665,1001,project(.65,17.42,-.16)},
   {771,667,999,project(.65,17.42,-.32)},
   {808,646,1019,project(.65,17.74,-.32)},
   {853,648,1017,project(.65,17.74,-.48)},
   {941,646,1018,{1021,941}}
 };
 // Bilinear texture sampling across the continuous surface. Preserve
 // the frame edges, even where the sides of the staircase diverge.
 std::vector<uint8_t> pixels(dst,dst+4*w*h);
 const auto *src=pixels.data();
 const Strip *m=marks;
 const auto hingeTop=project(halfGate,gateY,leafHeight),hinge=project(halfGate,gateY);
 dispatch_apply(h,DISPATCH_APPLY_AUTO,^(size_t row){
   auto hi=m+1;
   while(hi->corner.y<row)++hi;
   const auto &lo=hi[-1];
   float t=(row-lo.corner.y)/(hi->corner.y-lo.corner.y);
   auto interp=[&](double a,double b){return float(a+(b-a)*t);};
   float v=interp(lo.row,hi->row),l=interp(lo.left,hi->left),r=interp(lo.right,hi->right);
   float b=interp(lo.corner.x,hi->corner.x),a=canvas-b;
   // Map each meeting stile to the projected free end, independently
   // of the hinge. The seam on the white stile is vertical in the art.
   float fraction=std::clamp((row-top.y)/(toe.y-top.y),0.,1.);
   float right=top.x+(toe.x-top.x)*fraction,left=canvas-right;
   float weight=std::clamp(std::min((row-110.)/65.,(717.-row)/60.),0.,1.);
   float sl=left*l/a,sr=r+(right-b)*(canvas-r)/(canvas-b);
   sl+=(442-sl)*weight;sr+=(1229-sr)*weight;
   // Do not let the change of reference between the lintel and the rear
   // sliding doors put a kink in the long vertical edges of the leaves.
   float q=std::clamp((row-hingeTop.y)/(hinge.y-hingeTop.y),0.,1.);
   float hr=hingeTop.x+(hinge.x-hingeTop.x)*q,hl=canvas-hr;
   float hw=std::clamp(std::min((row-180.)/65.,(653.-row)/56.),0.,1.);
   float ul=sl+(hl-left)*(l-sl)/(a-left),ur=r+(hr-b)*(sr-r)/(right-b);
   ul+=(609-ul)*hw;ur+=(1061-ur)*hw;
   const DoorRay ray(end,oldEnd,row);
   auto sample=[&](float u,float v){
     u=std::clamp(u,0.f,float(w-1));
     v=std::clamp(v,0.f,float(h-1));
     auto x=std::min(size_t(u),w-2),y=std::min(size_t(v),h-2);
     float fx=u-x,fy=v-y;
     auto top=src+(y*w+x)*4,bot=top+w*4;
     auto chan=[&](int k){
       float t0=top[k]+fx*(top[k+4]-top[k]),t1=bot[k]+fx*(bot[k+4]-bot[k]);
       return t0+(t1-t0)*fy;
     };
     return light::RGB{chan(0),chan(1),chan(2)};
   };
   for(size_t col=0;col<w;col++){
     float u=col<left?sl*col/left:col<hl?sl+(col-left)*(ul-sl)/(hl-left):
       col<a?ul+(col-hl)*(l-ul)/(a-hl):col<=b?l+(col-a)*(r-l)/(b-a):
       col<hr?r+(col-b)*(ur-r)/(hr-b):col<right?ur+(col-hr)*(sr-ur)/(right-hr):
       sr+(col-right)*(canvas-sr)/(canvas-right);
     auto color=sample(u,v);
     bool west=col<canvas*.5;
     double side=west?col:canvas-col;
     if(side>345&&side<612&&row>166&&row<664){
       color=ray.paint(west,side,u,v,color,sample);
     }
     auto out=dst+(row*w+col)*4;
     out[0]=uint8_t(color.r+.5f);out[1]=uint8_t(color.g+.5f);out[2]=uint8_t(color.b+.5f);
     out[3]=255;
   }
 });
}
} // namespace porch
// Use the painted leaves to separate the canopy from the gaps in the sky.
// Both the distant dining window seen through the door and the much closer
// window at tea time look out on the same trees.
namespace lighting {
using namespace garden::light;
inline RGB throughGlass(RGB paint,RGB room,Daypart part,float u,float v){
 const float wood=ease(3,27,paint.r-1.1f*paint.g);
 float lum=.25f*paint.r+.6f*paint.g+.15f*paint.b;
 float gap=std::max(ease(147,212,paint.b)*ease(145,195,paint.g),ease(220,248,lum));
 float hue=zone(u-.36f,v-.40f,.53f,.70f);
 RGB tree,sky;
 if(part==Daypart::Morning){
   tree=paint*RGB{.65,.93,.94}+RGB{29,22,55};
   sky=mix({148,218,243},{255,246,216},sat(.21f+v*.58f+.30f*hue));
 }else if(part==Daypart::Evening){
   tree=mix({50,40,86},{254,142,71},ease(113,235,lum)*(.57f+.42f*hue));
   sky=mix({252,124,134},{255,222,138},sat(.22f+v*.42f+.58f*hue));
 }else{
   tree=RGB{10,20,54}+RGB{31,57,81}*(ease(96,246,lum)*(.90f-.30f*v));
   sky=mix({37,72,155},{116,167,222},sat(v*.42f+.46f*hue));
 }
 return mix(room,mix(tree,sky,gap),1-wood);
}

// A low sun paints warm pools through the roof and dining window. The
// diagonal streaks are broken up by the leaf shadows in the original art.
inline float shafts(float x,float y,bool gate){
 const float axis=gate?x-.68f*y:x+.90f*(y-296);
 const float a=gate?95:1156,b=gate?395:1360;
 return (zone(axis-a,0,gate?114:74,1)+.62f*zone(axis-b,0,gate?55:101,1))*
        ease(180,456,y)*ease(1080,791,y);
}
inline RGB morning(RGB c,float a,float bright,float sun,float beam){
 RGB sky=c*RGB{.56,.79,.97}+RGB{18,32,41}*a;
 RGB honey=c*RGB{1.02,.96,.78}+RGB{24,17,24}*a;
 float sunlit=sat(sun+.43f*bright+.29f*beam);
 return mix(sky,honey,sunlit)+RGB{32,24,12}*(beam*a*(.60f+.40f*bright));
}

// Match the registered porch geometry. The landing and horizontal boards
// face the overhead lamps, while each vertical riser sits under a lip.
inline float treadLight(float x,float y){
 if(y<580||y>856)return 0;
 auto band=[&](double front,double end,double z){
   auto near=porch::project(.65,end,z);
   auto far=porch::project(.65,front,z);
   float t=sat((y-far.y)/(near.y-far.y));
   float half=(far.x-canvas*.5)*(1-t)+(near.x-canvas*.5)*t;
   return fade(far.y-5,far.y+5,y)*fade(near.y+4,near.y-3,y)*
          fade(half+5,half-17,std::abs(x-836));
 };
 return band(porch::gateY,17.10,0)+band(17.10,17.42,-.16)+band(17.42,17.74,-.32);
}

// The glasshouse faces the sea. Lanterns light the flower stalls to either
// side, and a narrower pool follows the three treads down to the path.
inline RGB entrance(RGB c,Daypart time,float x,float y,float a,bool sprite,
                    unsigned lights=diningLight::All,float visibility=1){
 if(a<=0)return {};
 const float edge=std::min(x,float(canvas)-x),lum=.26f*c.r+.58f*c.g+.16f*c.b;
 const float bright=ease(153*a,251*a,lum);
 const float inside=ease(534,623,edge)*ease(671,556,y)*ease(181,276,y);
 const float face=zone(edge-593,y-394,137,204);
 const float plants=zone(edge-341,y-807,435,165);
 const float dx=x-805;
 const bool pendant=(y>=370+dx*dx/29&&y<388)||dx*dx+(y-386)*(y-386)<22;
 const bool window=!sprite&&x>759&&x<902&&y>362&&y<423&&!pendant;
 const bool night=time==Daypart::Night;
 RGB result;
 if(time==Daypart::Morning){
   float sun=.58f*zone(x-337,y-212,727,763)+.34f*zone(x-934,y-638,541,594)+
             .27f*inside+.19f*face+.21f*plants;
   result=morning(c,a,bright,sun,shafts(x,y,true));
   if(!sprite){
     float haze=zone(x-197,y-93,1042,474);
     result=mix(result,{255,248,218},.19f*haze);
   }
 }else{
   const float sconces=zone(edge-398,y-367,234+.24f*std::max(0.f,y-343),321);
   const float tread=sprite?0:treadLight(x,y);
   const float step=zone(x-836,y-664,235+.18f*(y-615),274)*(.28f+.72f*tread);
   float pool=1.02f*sconces+.33f*zone(edge-324,y-540,349,242)+.55f*inside+
        .39f*face+.54f*zone(x-686,y-402,138,145)+.52f*zone(x-805,y-427,211,159)+
        .48f*zone(x-836,y-570,380,225)+.33f*step;
   if(sprite)pool+=.28f+.20f*face;
   else pool+=.22f*zone(edge-311,y-382,254,250)+.12f*zone(edge-541,y-689,228,162);
   RGB ambient;
   if(night){
     // Preserve blue, violet and green flowers in the moonlight, with a
     // little reflected light along the path and the rims of the petals.
     float moon=.53f*zone(x-492,y-70,920,450)+.68f*plants+.53f*zone(x-827,y-902,624,146);
     ambient=c*RGB{.145,.253,.465}+RGB{3,9,29}*a+
       RGB{52,70,75}*(moon*(.12f+.88f*bright)*(.48f+.52f*visibility)*a);
     if(!sprite&&y>614){
       // Pick out the tops of the blue hydrangeas below the deck without
       // lifting the dark spaces between petals and leaves.
       float petal=fade(8,61,c.b-c.r)*fade(63,156,lum)*fade(655,736,y);
       ambient=expose(ambient,{.23f,.64f,1.24f},.41f*petal*plants*visibility);
       // The balustrade shades the sides of each tread. A small amount
       // of spill falls on the flowers immediately below the lanterns.
       float center=zone(x-836,0,210,1)*ease(907,694,y);
       pool+=ease(614,667,y)*(.40f*center*(.22f+.78f*tread)*(.57f+.43f*bright)+
           .26f*zone(edge-385,y-655,331,171)+.16f*zone(edge-633,y-707,76,161));
     }
   }else{
     float sunset=.70f*zone(x-1494,y-143,871,628)+.58f*zone(x-1170,y-748,906,304);
     float beam=zone(x+.82f*y-1657,0,352,1);
     ambient=mix(c*RGB{.56,.45,.70}+RGB{16,6,31}*a,c*RGB{1.1,.71,.49}+RGB{18,8,26}*a,
        sat(.24f*bright+.80f*sunset+beam*.29f));
     ambient=ambient+RGB{45,18,1}*(beam*a*bright);
   }
   RGB gold=c*(night?RGB{1.04,.865,.688}:RGB{1.05,.915,.78})+RGB{9,6,9}*a;
   // RGB is premultiplied on the two transparent character cutouts.
   // Apply the same falloff as the dining view in straight colour.
   float local=sat(pool);
   float key=local*(.87f+.13f*visibility);
   RGB base=mix(ambient,gold,key)*(1/a);
   float ink=1-(sprite?.075f:.095f)*(1-visibility);
   float opening=zone(x-836,y-560,264,105);
   float light=sprite?.19f+.18f*face:
         .24f*sconces+.22f*opening+.16f*tread+.09f*local;
   float contact=sprite?0:zone(x-deckX(true),y-637,57,10)+zone(x-deckX(false),y-637,57,10);
   float gain=light*(1-.93f*contact)*visibility*midtone(base);
   result=expose(base*ink,{1,.75,.48},gain)*a;
   if(!sprite){
     // The blue sky between the roof beams and beyond the tree line is
     // farther away than the warm reflections on the glazed front doors.
     float upper=std::max(float(ease(231,152,y)),float(ease(181,66,edge)*ease(551,324,y)));
     float sky=upper*ease(5,39,c.b-c.r)*ease(85,194,c.g);
     RGB horizon=night?RGB{37,65,138}+RGB{19,26,25}*bright:
         mix({235,119,155},{255,195,119},sat(x/2220.f+y/452.f));
     result=mix(result,horizon,sky);
     // Key just the painted blue panes of the cottage, behind the roof.
     if(night&&x>1558&&x<1611&&y>30&&y<83){
       float pane=ease(13,46,c.b-c.r)*ease(220,149,c.r);
       result=mix(result,{252,184,84},pane*(.51f+.45f*ease(32,79,y)));
     }
   }
 }
 if(window)return throughGlass(c,result,time,(x-759)/143,(y-362)/61);
 if(!sprite&&time!=Daypart::Morning&&x>655&&x<925&&y>327&&y<474){
   float depth=ease(655,724,x)*ease(925,904,x)*ease(327,354,y)*ease(474,452,y);
   RGB lit=diningLight::fill(result,time,diningLight::distant(x,y),lights);
   result=mix(result,lit,.76f*depth);
 }
 return result;
}

// Keep the hanging brass shade, the muntins and Lulu's beret in front
// of the view outside. Only the foliage and the sky change behind them.
inline bool pane(float x,float y){
 if(x<17&&y>232&&y<467)return true;
 if(x<971||x>1483||y<243-.064f*(x-970)||y>433+.027f*(x-970))return false;
 if(x>1265&&y>355&&CGPathContainsPoint(sitter(false).p,nullptr,{x,y},false))return false;
 return !(x<1019&&y<314&&y>254+.008f*(x-937)*(x-937));
}
inline RGB dining(RGB c,Daypart time,float x,float y,unsigned lights=diningLight::All,float visibility=1){
 const bool night=time==Daypart::Night;
 float bright=ease(161,249,.26f*c.r+.58f*c.g+.16f*c.b);
 float faces=zone(x-550,y-450,205,222)+zone(x-1337,y-482,215,229);
 float table=zone(x-925,y-574,691,217);
 float window=zone(x-1194,y-321,597,426);
 float rays=shafts(x,y,false);
 RGB result;
 if(time==Daypart::Morning){
   float sun=.32f*window+.35f*table+.26f*faces+.49f*zone(x-42,y-405,430,369)+
       .46f*zone(x-568,y-450,233,287)+.18f*zone(x-1348,y-500,169,161);
   result=morning(c,1,bright,sun,rays)+RGB{9,11,16};
   result=result+RGB{36,21,6}*(zone(x-173,y-439,719,527)*(.42f+.58f*bright));
 }else{
   float lamp=zone(x-937,y-399,228+.54f*(y-284),342);
   float stove=zone(x-281,y-414,254,198);
   float pool=lamp+.92f*table+.79f*stove+.65f*faces+
      .38f*zone(x-855,y-753,595,244)+.20f*zone(x-311,y-510,633,368)+
      .19f*zone(x-1310,y-581,404,376);
   RGB shade;
   if(night){
     // Cool reflections in the glass and on the floor fade towards the
     // kitchen. Under the pendant the tea service stays a warm ivory.
     shade=c*RGB{.26,.325,.526}+RGB{8,9,25}+
       RGB{24,49,69}*((.53f*window+.47f*rays)*(.45f+.55f*bright));
   }else{
     float wash=sat(.51f*window+.55f*rays+.27f*bright);
     shade=mix(c*RGB{.59,.461,.656}+RGB{18,6,28},c*RGB{1.064,.676,.516}+RGB{13,11,24},wash);
     shade=shade+RGB{54,29,6}*(rays*bright);
   }
   RGB gold=c*(night?RGB{1.038,.866,.726}:RGB{1.069,.915,.765})+RGB{9,7,11};
   result=mix(shade,gold,sat(pool));
   // The ceiling catches an indirect amber reflection from the pendant.
   result=result+RGB{67,29,3}*zone(x-913,y-76,448,194);
 }
 if(pane(x,y))return throughGlass(c,result,time,(x-971)/512,(y-229)/212);
 if(lights&&(time==Daypart::Evening||night)){
   auto surface=diningLight::surface(x,y);
   surface.visibility*=visibility;
   result=diningLight::fill(result,time,surface,lights);
 }
 return result;
}
inline void accents(CGContextRef c,Daypart time,bool door){
 const bool night=time==Daypart::Night;
 CGContextSetBlendMode(c,kCGBlendModeScreen);
 if(time==Daypart::Morning){
   if(door)glow(c,302,75,428,0xffefb8,.32);
   else glow(c,1158,289,312,0xfff4cd,.36);
 }else if(door){
   if(night){
     // See the same five loops of lights from the other side of the beam.
     CGContextSaveGState(c);
     CGContextTranslateCTM(c,1065+.412*390,246-.412*83);
     CGContextScaleCTM(c,-.412,.412);
     garland(c);
     CGContextRestoreGState(c);
     glow(c,1585,57,71,0xffb15b,.27);
     for(auto p:{CGPoint{287,74},CGPoint{377,29},CGPoint{1258,70},CGPoint{1294,42}}){
       glow(c,p.x,p.y,9,0xfff2c8,.32);
       disk(c,p.x,p.y,1.65,0xfff6dc,.84);
     }
   }else glow(c,1475,120,303,0xff9343,.17);
   for(auto pt:{CGPoint{398,343},CGPoint{1274,343}}){
     glow(c,pt.x,pt.y,98,0xffac49,night?.45:.31);
     glow(c,pt.x,pt.y,30,0xffe9af,.77);
   }
   glow(c,683,388,54,0xffb754,.41);
   glow(c,805,385,42,0xffb754,.57);
 }else{
   if(!night)glow(c,1159,302,278,0xffad51,.52);
   else{
     for(auto p:{CGPoint{1158,274},CGPoint{1123,321},CGPoint{1342,252}}){
       glow(c,p.x,p.y,9,0xcae6ff,.50);
       disk(c,p.x,p.y,1.75,0xfff5d4,.92);
     }
   }
   glow(c,937,307,204,0xffae41,night?.81:.55);
   glow(c,937,307,47,0xffedc5,.93);
   for(float x:{249.f,312.f}){
     glow(c,x,365,89,0xffaa3a,.49);
     glow(c,x,361,21,0xffdfa3,.77);
   }
 }
}
} // namespace lighting

// Local time is shared by all three cameras. At the front of the shop the
// garden stays in skylight while the open doorway reveals a lit interior.
inline NSImage *lightRoom(NSImage *image,Place place,Daypart part,bool sprites=false,NSImage *verge=nil,
                         unsigned lights=diningLight::All){
 if(part==Daypart::Afternoon&&(place!=Entrance||sprites))return image;
 CGImageRef src=[image CGImageForProposedRect:nullptr context:nil hints:nil];
 if(!src)return nil;
 const size_t w=CGImageGetWidth(src),h=CGImageGetHeight(src);
 auto cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 auto c=CGBitmapContextCreate(nullptr,w,h,8,4*w,cs,kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast);
 CGColorSpaceRelease(cs);
 if(!c)return image;
 CGContextDrawImage(c,CGRectMake(0,0,w,h),src);
 auto data=static_cast<uint8_t*>(CGBitmapContextGetData(c));
 const bool door=place==Entrance;
 if(door&&!sprites){
   porch::registerView(data,w,h);
   // The path is drawn in the final camera's coordinates. Light it together
   // with the floor, before compositing either selectable figure.
   auto border=[verge CGImageForProposedRect:nullptr context:nil hints:nil];
   if(border&&CGImageGetWidth(border)==w&&CGImageGetHeight(border)<h)
     CGContextDrawImage(c,CGRectMake(0,0,w,CGImageGetHeight(border)),border);
 }
 const auto l=standing(true),r=standing(false);
 const bool relight=(door||lights)&&(part==Daypart::Evening||part==Daypart::Night);
 const light::PaintGuide guide(relight?data:nullptr,w,h,sprites);
 const auto *paint=&guide; // dispatch_apply finishes before the guide leaves scope.
 if(part!=Daypart::Afternoon)dispatch_apply((h+15)/16,DISPATCH_APPLY_AUTO,^(size_t strip){
   using namespace light;
   for(size_t j=strip*16;j<std::min(h,16*strip+16);++j){
     auto px=data+4*j*w;
     for(size_t i=0;i<w;++i,px+=4){
       if(!px[3])continue;
       const auto q=sprites?CGPointApplyAffineTransform({i*sheetW/w,j*sheetH/h},i<w/2?l:r):
                             CGPointMake(i*canvas/w,j*height/h);
       const float x=q.x,y=q.y,a=px[3]/255.f;
       RGB v={float(px[0]),float(px[1]),float(px[2])};
       float visibility=paint->visibility(i,j,v,a);
       v=door?lighting::entrance(v,part,x,y,a,sprites,lights,visibility):
              lighting::dining(v,part,x,y,lights,visibility);
       auto chan=[&](float u){return uint8_t(std::clamp(u+.5f,0.f,float(px[3])));};
       px[0]=chan(v.r);px[1]=chan(v.g);px[2]=chan(v.b);
     }
   }
 });
 if(!sprites&&part!=Daypart::Afternoon){
   CGContextTranslateCTM(c,0,h);CGContextScaleCTM(c,w/canvas,-double(h)/height);
   lighting::accents(c,part,door);
 }
 auto result=CGBitmapContextCreateImage(c);CGContextRelease(c);
 if(!result)return image;
 auto lit=[[NSImage alloc]initWithCGImage:result size:image.size];CGImageRelease(result);
 return lit;
}
} // namespace garden::walk
