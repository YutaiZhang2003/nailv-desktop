#pragma once
// Afternoon tea at the right-hand seat. All positions are in the 1672 by
// 941 dining painting, including the part of the lap behind the table.
namespace garden::walk::cake {
inline const Shape &hair(){
 static const Shape p(
  "M1304 401 C1301 382 1325 361 1349 362 C1382 362 1424 401 1430 439 "
  "Q1433 459 1420 470 Q1433 484 1418 494 Q1417 506 1401 506 "
  "Q1396 514 1389 510 Q1379 516 1370 508 Q1361 510 1359 505 "
  "Q1350 501 1350 495 Q1335 506 1315 500 Q1302 506 1299 491 "
  "Q1291 483 1292 476 Q1287 482 1283 477 Q1289 480 1288 471 "
  "Q1280 472 1280 464 Q1273 463 1276 447 C1278 432 1291 411 1304 401 Z");
 return p;
}
inline const Shape &blouse(){
 static const Shape p(
  "M1325 496 L1351 486 L1375 507 Q1391 515 1400 562 L1381 594 "
  "L1313 608 L1302 588 Q1301 565 1310 540 Q1315 515 1325 510 Z");
 return p;
}
inline const Shape &seated(){
 static const Shape p(
  "M1379 547 L1397 562 Q1374 577 1379 592 L1360 645 L1356 692 "
  "Q1295 718 1222 675 L1222 651 L1271 608 Q1233 601 1229 598 "
  "Q1230 588 1248 583 L1273 587 L1303 588 L1318 561 Z "
  "M1144 653 L1193 658 L1196 703 Q1177 755 1178 784 Q1186 803 1182 818 "
  "L1161 822 L1157 818 Q1101 834 1101 807 Q1041 799 1110 769 "
  "Q1124 763 1127 738 Z");
 return p;
}
// Trace the patterned knit on the near sleeve to continue the far sleeve
// when the elbow comes out from behind the body.
inline const Shape &upper(){
 static const Shape p(
  "M1350 542 Q1363 527 1377 543 C1379 553 1369 567 1367 577 "
  "Q1365 598 1352 602 Q1330 605 1335 582 L1343 566 Z");
 return p;
}
inline const Shape &sleeve(){
 static const Shape p(
  "M1268 544 Q1264 540 1274 538 L1282 529 Q1290 532 1293 542 "
  "Q1305 552 1307 567 Q1309 580 1303 585 Q1284 595 1279 574 "
  "Q1270 564 1271 556 Q1265 551 1268 544 Z");
 return p;
}
inline const Shape &fingers(){
 static const Shape p(
  "M1270 540 Q1255 532 1254 523 Q1251 521 1255 516 "
  "Q1257 507 1261 507 L1267 504 Q1270 502 1271 508 "
  "L1272 512 Q1280 519 1282 530 Q1283 540 1270 544 Z");
 return p;
}
inline const Shape &silver(){
 static const Shape p("M1268 510 L1279 502 L1282 497 L1295 490 L1298 494 "
                       "L1285 504 L1281 505 L1271 512 Z");
 return p;
}
inline const Shape &crumb(){
 static const Shape p(
  "M1283 496 Q1285 492 1289 490 L1291 486 Q1293 482 1298 488 "
  "Q1301 492 1300 498 Q1297 503 1288 503 Z");
 return p;
}
inline CGPoint at(CGPoint p,CGAffineTransform m){return CGPointApplyAffineTransform(p,m);}
inline CGAffineTransform move(CGPoint from,CGPoint to,double angle,double scale=1){
 const auto c=scale*cos(angle),s=scale*sin(angle);
 return {c,s,-s,c,to.x-c*from.x+s*from.y,to.y-s*from.x-c*from.y};
}
constexpr CGPoint lips={1316.7,487.7},morsel={1293.6,493.4},grip={1270,510},
                  wrist={1274.5,539.5},elbow={1297.5,580};
constexpr double loaded=4.62;
inline bool collecting(double t){return t>1.8&&t<loaded;}
struct Pose {
 CGAffineTransform head,shoulder,bicep,arm,hand,fork,food;
 double lean,smile,chew,eyes,open,amount,reach,gaze;
 explicit Pose(double t){
   // The hand leads. The neck inclines a little further than the shoulders.
   double approach=ease(.5,1.205,t)*ease(1.80,1.24,t);
   double bite=ease(.33,1.12,t)*ease(1.97,1.35,t);
   reach=ease(2.03,3.19,t)*ease(loaded,3.44,t);
   double scoop=ease(2.92,3.24,t)*ease(3.7,3.4,t);
   lean=bite+.72*reach;
   gaze=.62*ease(.055,.44,t)*ease(1.64,1.08,t)+ease(2.49,2.84,t)*ease(4.53,3.52,t);
   smile=ease(1.16,1.51,t)*ease(4.54,3.60,t);
   eyes=ease(1.21,1.48,t)*ease(2.94,2.58,t);
   chew=bell(t,1.63,.202)+.8*bell(t,2.04,.202)+.48*bell(t,2.44,.18);
   open=.16+.84*ease(.32,.81,t)-ease(1.17,1.40,t)+.16*ease(2.68,3.5,t);
   double bob=.8*bell(t,1.72,.22)+.58*bell(t,2.14,.21)+.33*bell(t,2.51,.2);
   head=joint(1338,507,-.059*lean+.024*eyes-.016*bob,
              -4.6*lean+1.2*eyes,1.15*lean-2.1*eyes+1.54*bob);
   shoulder=joint(1349,604,-.047*lean,-.3*lean,.32*bob);
   // Keep the fork in the pinch, and solve for the wrist from the lip
   // contact. Between bites the far arm reaches across for a fresh piece.
   auto mouth=at(lips,head);
   const double turn=.094*approach-1.04*reach;
   auto lift=joint(morsel.x,morsel.y,.094*approach,
         (mouth.x-1.05-morsel.x)*approach,(mouth.y-morsel.y)*approach-3.24*bell(t,.58,.56));
   auto w=at(wrist,lift);
   w.x-=55*reach;
   w.y+=10*reach+7*scoop-4.3*bell(t,3.87,.42);
   auto e=elbow;
   e.x-=32.4*reach;e.y+=-11.4*reach+3*scoop;
   // Preserve the two segment lengths. As the far shoulder comes forward
   // under the collar, aim the upper sleeve back from the solved elbow.
   const double r=hypot(wrist.x-elbow.x,wrist.y-elbow.y)/hypot(w.x-e.x,w.y-e.y);
   e={w.x+(e.x-w.x)*r,w.y+(e.y-w.y)*r};
   auto s=at({1332-15*reach,533},shoulder);
   const double k=54/hypot(s.x-e.x,s.y-e.y+4);
   s={e.x+(s.x-e.x)*k,e.y-4+(s.y-e.y+4)*k};
   constexpr CGPoint cap={1363,544},hem={1351,586};
   const auto ang=atan2(e.y-4-s.y,e.x-s.x)-atan2(hem.y-cap.y,hem.x-cap.x);
   const auto length=54/hypot(hem.x-cap.x,hem.y-cap.y);
   bicep=move(cap,s,ang,.87);
   // Extend the long axis only. The width stays constant at the elbow.
   const auto extra=(length/.87-1),x=hem.x-cap.x,y=hem.y-cap.y;
   const auto d=extra/(x*x+y*y);
   bicep=CGAffineTransformConcat({1+d*x*x,d*x*y,d*x*y,1+d*y*y,
       -d*x*(x*cap.x+y*cap.y),-d*y*(x*cap.x+y*cap.y)},bicep);
   const double bend=atan2(w.y-e.y,w.x-e.x)-atan2(wrist.y-elbow.y,wrist.x-elbow.x);
   arm=move(elbow,e,bend);
   hand=move(wrist,w,turn);
   // The tines turn down over the plate. The grip stays fixed in the palm.
   const auto pinch=at(grip,hand);
   double roll=ease(2.18,3.15,t)*ease(4.42,3.54,t);
   fork=move(grip,pinch,turn-2.15*roll,1-.19*sin(M_PI*roll)-.12*roll);
   double swallowed=ease(1.05,1.365,t);
   amount=1-swallowed+ease(3.21,3.48,t);
   auto tip=at(morsel,fork);
   const auto inside=swallowed*(1-ease(1.36,1.55,t));
   tip.x+=inside*1.25;tip.y-=inside*.44;
   food=move(morsel,tip,.094*approach-.35*roll,amount);
 }
 Layers layers() const{
   Layers list={{&seated()},{&upper(),bicep},{&blouse(),shoulder},{&hair(),head},{&sleeve(),arm},
                {&fingers(),hand},{&silver(),fork}};
   if(amount>.04)list.push_back({&crumb(),food});
   return list;
 }
};
inline bool hit(CGPoint q,double t){
 for(const Part &p:Pose(t).layers())
   if(hitShape(*p.shape,at(q,CGAffineTransformInvert(p.pose)))||hitShape(*p.shape,q))return true;
 return false;
}

// A strip from the same timed painting keeps the skin, wall and knit
// colors in step with the four lighting passes. The source stays immutable.
inline void patch(CGContextRef c,NSImage *art,NSRect paint,const Shape &mask,
                  CGPoint a,CGPoint b,double sx=1,double sy=1){
 CGContextSaveGState(c);
 CGContextAddPath(c,mask.p);CGContextClip(c);
 CGContextTranslateCTM(c,b.x,b.y);CGContextScaleCTM(c,sx,sy);CGContextTranslateCTM(c,-a.x,-a.y);
 gallery::draw(art,paint);
 CGContextRestoreGState(c);
}
// Feather the edges of the skin under the moving lids and lips. The skin
// hue is sampled next to the nose, never from a hard-coded daytime color.
inline void skin(CGContextRef c,NSImage *art,NSRect paint,CGPoint center,
                 double rx,double ry,double angle,bool eye){
 static CGGradientRef feather=[]{
   auto space=CGColorSpaceCreateDeviceGray();
   const CGFloat gray[]={1,1,1,.6,1,0},stops[]={0,.44,1};
   auto gradient=CGGradientCreateWithColorComponents(space,gray,stops,3);
   CGColorSpaceRelease(space);return gradient;
 }();
 CGContextSaveGState(c);
 CGContextClipToRect(c,CGRectMake(center.x-rx-3,center.y-ry-3,2*rx+6,2*ry+6));
 CGContextBeginTransparencyLayer(c,nullptr);
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,center.x,center.y);
 CGContextScaleCTM(c,rx/4.1,eye?ry/5.8:ry/2.35);
 CGContextTranslateCTM(c,-1318,eye?-473:-479.8);
 gallery::draw(art,paint);CGContextRestoreGState(c);
 if(eye){
   light::glow(c,center.x+1,center.y+10,14,0xfc866e,.52);
   light::glow(c,center.x,center.y-10,13,0xc26045,.33);
 }
 CGContextSetBlendMode(c,kCGBlendModeDestinationIn);
 CGContextTranslateCTM(c,center.x,center.y);
 CGContextRotateCTM(c,angle);CGContextScaleCTM(c,rx,ry);
 CGContextDrawRadialGradient(c,feather,CGPointZero,.656,CGPointZero,1,
                             kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
 CGContextEndTransparencyLayer(c);
 CGContextRestoreGState(c);
}
inline void lookDown(CGContextRef c,NSImage *art,NSRect paint,double k){
 if(k<=0)return;
 // Keep the lashes fixed. Only the painted irises track the dessert.
 static const Shape far("M1300 458 Q1303 451 1308.4 458 L1309 466 Q1307 473 1300 470 Z");
 static const Shape near("M1327 465 Q1331 457 1343 465 L1348 471 Q1341 481 1328 476 Z");
 for(auto s:{&far,&near}){
   auto x=s==&near?1335.:1305.,y=s==&near?461.:455.;
   patch(c,art,paint,*s,{x,y},{x-k*(s==&near?1.48:.65),y+1.34*k},1,1+.055*k);
 }
}
inline void lids(CGContextRef c,NSImage *art,NSRect paint,const Pose &p){
 const double k=p.eyes;
 if(k<=0)return;
 // Cover the iris from both sides instead of scaling it down. The lash
 // tracks the upper lid all the way to the happy, closed eye.
 CGContextSaveGState(c);
 CGContextClipToRect(c,CGRectMake(1291,447,70,39));
 CGContextSetAlpha(c,ease(0,.31,k));
 CGContextBeginTransparencyLayer(c,nullptr);
 for(int i=0;i<2;++i){
   const double x=i?1338:1304,y=i?470.6:464.8;
   if(i)skin(c,art,paint,{1338,468.4},20.7,15.1,.26,true);
   else{
     skin(c,art,paint,{1304.3,462.6},8.42,14.7,-.055,true);
     static const Shape fringe("M1293 453 Q1295 455 1299 454 L1299 462 L1295 461 Z");
     patch(c,art,paint,fringe,{1296.5,465},{1296.5,457},1,1.5);
   }
   const double aperture=ease(.92,.015,k);
   const auto tilt=joint(0,0,i?.135:.06,x,y-6.8*aperture);
   const auto lid=CGAffineTransformScale(tilt,i?1:-.49,i?1:.80);
   const auto upper=[&]{
     CGContextMoveToPoint(c,-10,1.5);
     CGContextAddCurveToPoint(c,-7,-4.8,.5,-7.3,8.9,-1.8);
   };
   if(aperture>.025){
     CGContextSaveGState(c);
     CGContextConcatCTM(c,lid);
     upper();
     CGContextAddCurveToPoint(c,10.2,15*aperture-3,-6.3,22*aperture-4.8,-10,1.5);
     CGContextClip(c);CGContextConcatCTM(c,CGAffineTransformInvert(lid));
     gallery::draw(art,paint);
     CGContextRestoreGState(c);
   }
   CGContextSaveGState(c);CGContextConcatCTM(c,lid);
   color(c,0x452331,.93);
   upper();
   CGContextAddQuadCurveToPoint(c,11.3,-1.2,13,-3.5);
   CGContextAddQuadCurveToPoint(c,12.5,-.7,10.7,0);
   CGContextAddLineToPoint(c,13.1,.65);
   CGContextAddQuadCurveToPoint(c,9.7,2.9,6.4,.2);
   CGContextAddQuadCurveToPoint(c,-2.6,-5.2,-10,1.5);
   CGContextFillPath(c);
   CGContextRestoreGState(c);
 }
 CGContextEndTransparencyLayer(c);
 CGContextRestoreGState(c);
}
inline void mouth(CGContextRef c,NSImage *art,NSRect paint,const Pose &p,double t){
 const double k=ease(.02,.20,t)*ease(loaded,4.13,t);
 if(k<=0)return;
 CGContextSaveGState(c);
 CGContextClipToRect(c,CGRectMake(1304,475,26,25));
 CGContextSetAlpha(c,k);CGContextBeginTransparencyLayer(c,nullptr);
 // Sample the clear area between the nose and the near cheek.
 skin(c,art,paint,{1317,487.6},12.1,9.45,.14,false);
 const double jaw=p.chew,open=std::clamp(p.open,0.,1.);
 CGContextTranslateCTM(c,lips.x-.88*jaw,lips.y+.98*jaw);
 CGContextRotateCTM(c,.104);
 const double w=4.95+1.9*open-1.48*jaw,top=-.82-4.25*open;
 const double smile=3.28-2.24*jaw;
 auto edge=[&]{
   CGContextMoveToPoint(c,-w,top+.68*open);
   CGContextAddQuadCurveToPoint(c,-.42,top+smile-3.88*open,w,top+.5*open);
 };
 CGContextSetLineCap(c,kCGLineCapRound);
 if(open>.002){
   edge();
   CGContextAddCurveToPoint(c,w+.62,top+13.26*open,-w+.7,top+15.6*open,-w,top+.68*open);
   color(c,0x9e3f3a,.93);CGContextFillPath(c);
   color(c,0xfa9480,.96);CGContextFillEllipseInRect(c,CGRectMake(-.68*w,top+4.34*open,1.43*w,6.24*open));
   color(c,0xffecd2,.96);CGContextFillEllipseInRect(c,CGRectMake(-w*.74,top-.28*open,1.39*w,2.2*open));
 }
 edge();color(c,0x843538,.93);CGContextSetLineWidth(c,1.13-.37*open);CGContextStrokePath(c);
 if(p.smile>0){
   color(c,0xb94b38,p.smile*.31);
   CGContextFillEllipseInRect(c,CGRectMake(5.4+.6*jaw,-.85,1.35,1.15));
 }
 CGContextEndTransparencyLayer(c);
 CGContextRestoreGState(c);
}
inline void expression(CGContextRef c,NSImage *art,NSRect paint,const Pose &p,double t,bool glasses){
 texture(c,art,paint,{&hair(),p.head});
 CGContextSaveGState(c);CGContextConcatCTM(c,p.head);
 lookDown(c,art,paint,p.gaze*(1-p.eyes));
 lids(c,art,paint,p);
 mouth(c,art,paint,p,t);
 if(glasses)frames(c,false);
 CGContextRestoreGState(c);
}

// The plate includes Lulu in the resting pose. Restore just the narrow
// strips exposed by the head, the sleeve and the withdrawing fork.
inline void recover(CGContextRef c,NSImage *art,NSRect paint){
 static const Shape behindHat(
   "M1310 390 Q1322 357 1357 361 C1392 365 1429 406 1432 438 "
   "Q1436 461 1421 473 L1394 450 L1348 393 Z");
 static const Shape behindHair("M1367 466 L1416 466 Q1435 486 1418 496 Q1413 508 1402 507 "
   "Q1397 515 1386 512 L1379 515 L1366 508 Z");
 static const Shape behindEar("M1324 472 L1381 484 L1381 505 L1356 524 L1306 519 L1306 493 Z");
 static const Shape wall("M1279 487 L1296 473 L1320 492 L1329 512 L1316 538 L1309 557 "
   "L1292 555 L1251 535 L1251 503 L1280 494 Z");
 static const Shape bench("M1266 532 L1306 532 L1316 562 L1267 562 Z");
 static const Shape table("M1267 561 L1302 561 L1316 573 L1306 594 L1275 587 Z");
 static const Shape back("M1365 507 L1383 510 Q1396 520 1401 561 L1381 575 L1361 553 Z");
 patch(c,art,paint,behindHat,{1440,447},{1420,447});
 patch(c,art,paint,behindHair,{1444,490},{1414,490});
 patch(c,art,paint,behindEar,{1245,499},{1333,499},11,1);
 patch(c,art,paint,wall,{1246,518},{1285,518},11,1);
 patch(c,art,paint,bench,{1253,545},{1285,543},3.45,1);
 patch(c,art,paint,table,{1222,570},{1290,570},1,1);
 patch(c,art,paint,back,{1404,529},{1391,530},1.3,1);
 // The back of the chair sits in front of the shoulder.
 static const Shape chair("M1379 579 Q1382 567 1393 562 L1409 551 L1414 568 L1391 585 Z");
 texture(c,art,paint,{&chair});
}
inline void drawFork(CGContextRef c,const Pose &p){
 CGContextSaveGState(c);CGContextConcatCTM(c,p.fork);
 CGContextTranslateCTM(c,grip.x,grip.y);CGContextRotateCTM(c,-.575);
 CGContextSetLineCap(c,kCGLineCapRound);
 // After contact, the three silver tines slide out under the closed lips.
 for(int pass=0;pass<2;pass++){
   color(c,pass?0xe4d2ad:0x714541,pass?.98:.93);
   double top=pass?-.45:0;
   CGContextSetLineWidth(c,pass?1.56:3.22);
   CGContextMoveToPoint(c,-3,top);CGContextAddLineToPoint(c,15.7,top);CGContextStrokePath(c);
   CGContextSetLineWidth(c,pass?1.15:2.17);
   for(int i=-1;i<=1;i++){
     CGContextMoveToPoint(c,14,top);
     CGContextAddQuadCurveToPoint(c,17,top+i*2.24,19,top+i*2.24);
     CGContextAddLineToPoint(c,27.75,top+i*2.24);
   }
   CGContextStrokePath(c);
 }
 CGContextRestoreGState(c);
}
inline void draw(CGContextRef c,NSImage *art,NSRect paint,double t,bool glasses,bool chosen){
 const Pose p(t);
 const Layers parts=p.layers();
 if(t>.02&&t<loaded){
   // Fade the restored underpainting only while the joints are at rest.
   CGContextSaveGState(c);
   CGContextClipToRect(c,CGRectMake(1140,346,310,290));
   CGContextSetAlpha(c,ease(.02,.14,t)*ease(loaded,4.52,t));
   CGContextBeginTransparencyLayer(c,nullptr);
   recover(c,art,paint);
   // The pale cuff and upper arm meet behind the hand resting on the table.
   CGContextSaveGState(c);CGContextConcatCTM(c,p.bicep);
   CGContextAddPath(c,upper().p);CGContextClip(c);gallery::draw(art,paint);
   color(c,0x514164,.18);CGContextFillRect(c,CGRectMake(1330,520,56,90));
   color(c,0x513856,.75);CGContextSetLineWidth(c,1.65);
   CGContextAddPath(c,upper().p);CGContextStrokePath(c);
   CGContextRestoreGState(c);
   texture(c,art,paint,{&blouse(),p.shoulder});
   texture(c,art,paint,{&sleeve(),p.arm});
   static const Shape rest("M1230 597 Q1241 577 1258 583 L1270 587 Q1277 585 1282 587 "
     "L1330 596 L1364 570 L1375 580 L1369 627 L1284 619 L1249 602 Z");
   texture(c,art,paint,{&rest});
   expression(c,art,paint,p,t,glasses);
   drawFork(c,p);
   texture(c,art,paint,{&fingers(),p.hand});
   if(p.amount>.04)texture(c,art,paint,{&crumb(),p.food});
   CGContextEndTransparencyLayer(c);CGContextRestoreGState(c);
 }else if(glasses)frames(c,false);
 outline(c,parts,chosen,1);
 const double twinkle=bell(t,2.12,.56);
 if(twinkle>0){
   color(c,0xffefaa,twinkle);star(c,1418,368-10*twinkle,10*twinkle);
 }
 // The timber is in front of her knees.
 static const Shape wood("M1128 638 L1221 645 L1222 844 L1206 844 L1193 658 L1128 652 Z");
 texture(c,art,paint,{&wood});
}
} // namespace garden::walk::cake
