#pragma once

// The fixed view is painted once, behind the door jambs and the two pots.
// Space above the horizon includes the original overhanging vine and chime.
namespace garden::light::coast {
constexpr CGRect view{{677,175},{375,312.5}};
constexpr CGPoint beacon{992,279};
constexpr CGFloat horizon=313.5;

inline void landscape(CGContextRef c,CGImageRef bay){
 static const Shape gardenEdge(
   "M677.5 234 L1051 234 L1050.5 360 "
   "Q1042 356 1039 366 Q1033 361 1024 376 Q1011 368 1000 380 "
   "Q991 377 985 389 L975 401 L959 414 Q950 417 954 433 L960 440 "
   "L957 458 L966 475 L748 475 L746 466 Q768 468 754 450 "
   "L765 447 Q761 435 753 429 L749 419 L759 415 L751 406 "
   "Q747 382 730 388 Q717 373 709 373 L698 364 L677.5 354 Z");
 CGContextSaveGState(c);
 CGContextAddPath(c,gardenEdge.p);CGContextClip(c);
 CGContextBeginTransparencyLayer(c,nullptr);
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,view.origin.x,CGRectGetMaxY(view));
 CGContextScaleCTM(c,1,-1);
 CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
 CGContextDrawImage(c,{{0,0},view.size},bay);
 CGContextRestoreGState(c);
 // Join the two painted skies above the cape and the flagstones at the sill.
 auto space=CGColorSpaceCreateDeviceGray();
 CGFloat stops[]={0,0,0,1,0,1,0,0},places[]={0,30./241,201./241,1};
 auto feather=CGGradientCreateWithColorComponents(space,stops,places,4);
 CGContextSetBlendMode(c,kCGBlendModeDestinationIn);
 CGContextDrawLinearGradient(c,feather,{0,234},{0,475},0);
 CGGradientRelease(feather);CGColorSpaceRelease(space);
 CGContextEndTransparencyLayer(c);
 CGContextRestoreGState(c);
}

// Three rises from the path end at the level deck. From inside, the deck
// hides the risers and most of the two intermediate treads. Keep the rails,
// treads, plank joints and shadows in a single projection at the bay scale.
inline void porch(CGContextRef c,CGImageRef timber){
 static const Shape opening(
   "M751 367 L970 367 L969 404 L959 414 Q950 417 954 433 L960 440 "
   "L958 446 L964 445 Q960 452 960 458 L967 453 L966 449 "
   "L972 453 L977 445 L981 455 L985 451 L985 458 L995 458 "
   "L997 461 Q1005 464 1015 461 L1017 457 L1028 458 L1029 461 "
   "L1037 461 Q1032 468 1036 476 Q1002 480 1001 487 "
   "L1001 490.5 L636 490.5 L677.5 477 L677.5 456 L684 456 "
   "L688 469.5 Q698 471 710 469.5 L712 458 L718 461 L719 469 "
   "Q724 470 725 466 L727 461 L730 456 L735 462 L739 462 "
   "L743 467 L745 465 L744 460 Q753 455 757 465 Q767 458 754 450 "
   "L765 447 Q761 435 753 429 L749 419 L759 415 L751 406 Z");
 CGContextSaveGState(c);
 CGContextAddPath(c,opening.p);CGContextClip(c);
 CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
 CGContextBeginTransparencyLayer(c,nullptr);
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,view.origin.x,491);
 CGContextScaleCTM(c,1,-1);
 CGContextDrawImage(c,{{0,0},view.size},timber);
 // Only the triangular sliver under the open left leaf extends past
 // the bay. Reflect the adjacent boards there without widening the stair.
 CGContextScaleCTM(c,-1,1);
 CGContextDrawImage(c,{{0,0},view.size},timber);
 CGContextRestoreGState(c);
 // Let the path meet the existing hydrangeas above the two handrails.
 auto space=CGColorSpaceCreateDeviceGray();
 CGFloat stops[]={0,0,0,1};
 auto fade=CGGradientCreateWithColorComponents(space,stops,nullptr,2);
 CGContextSetBlendMode(c,kCGBlendModeDestinationIn);
 CGContextDrawLinearGradient(c,fade,{0,367},{0,381},kCGGradientDrawsAfterEndLocation);
 CGGradientRelease(fade);CGColorSpaceRelease(space);
 CGContextEndTransparencyLayer(c);
 // Contact shadows under the pots and along the open door leaves.
 lamps::pool(c,{710,463},88,23,0x453459,.96,kCGBlendModeMultiply);
 lamps::pool(c,{701,469},43,7,0x392848,.93,kCGBlendModeMultiply);
 lamps::pool(c,{1004,453},80,27,0x473556,.95,kCGBlendModeMultiply);
 lamps::pool(c,{1007,461},41,7,0x362043,.88,kCGBlendModeMultiply);
 lamps::pool(c,{641,477},58,18,0x443257,.62,kCGBlendModeMultiply);
 CGContextRestoreGState(c);
}

inline void lantern(CGContextRef c,bool night){
 auto [x,y]=beacon;
 glow(c,x,y,night?31:18,0xff9940,night?.69:.49);
 glow(c,x,y,9,0xffcc62,.88);
 color(c,0xfff2ad);CGContextFillRect(c,CGRectMake(x-2.7,y-1.2,5.4,2.6));
 disk(c,x,y,1.7,0xfffdea);
}

// Prepare the four transparent cutouts once. One cell holds the sailboat,
// the others hold individually rooted flower stems. Keep their alpha when
// tinting them to match the sky and the reflected light on the hillside.
inline NSArray<NSImage*> *cutouts(NSImage *art,Daypart time){
 auto sheet=[art CGImageForProposedRect:nullptr context:nil hints:nil];
 if(!sheet||CGImageGetWidth(sheet)!=1254||CGImageGetHeight(sheet)!=1254)return nil;
 auto result=[NSMutableArray<NSImage*> arrayWithCapacity:4];
 auto cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 constexpr size_t size=144;
 auto c=CGBitmapContextCreate(nullptr,size,size,8,4*size,cs,kCGImageAlphaPremultipliedLast);
 CGColorSpaceRelease(cs);
 if(!c)return nil;
 CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
 for(int i=0;i<4;i++){
   auto cell=CGImageCreateWithImageInRect(sheet,CGRectMake((i%2)*627,(i/2)*627,627,627));
   if(!cell)break;
   const CGRect box=CGRectMake(0,0,size,size);
   CGContextSetBlendMode(c,kCGBlendModeCopy);
   CGContextDrawImage(c,box,cell);
   CGImageRelease(cell);
   if(time!=Daypart::Afternoon){
     auto *bytes=static_cast<uint8_t*>(CGBitmapContextGetData(c));
     for(size_t j=0;j<size*size;j++){
       auto *p=bytes+4*j;
       if(!p[3])continue;
       RGB base{float(p[0]),float(p[1]),float(p[2])};
       RGB lit=time==Daypart::Night?base*RGB{.17,.32,.54}:
               time==Daypart::Evening&&i==0?base*RGB{1.02,.78,.54}+RGB{13,6,20}*(p[3]/255.f):
               time==Daypart::Evening?base*RGB{.80,.50,.57}+RGB{63,8,30}*(p[3]/255.f):
               base*RGB{.92,.93,.88}+RGB{32,13,11}*(p[3]/255.f);
       auto ch=[&](float v){return uint8_t(std::min(float(p[3]),v+.5f));};
       p[0]=ch(lit.r);p[1]=ch(lit.g);p[2]=ch(lit.b);
     }
   }
   auto raster=CGBitmapContextCreateImage(c);
   if(!raster)break;
   [result addObject:[[NSImage alloc]initWithCGImage:raster size:{size,size}]];
   CGImageRelease(raster);
 }
 CGContextRelease(c);
 return result.count==4?result:nil;
}

// The wake and hull follow the same projected waterline. The boat passes
// behind the headland on the right before its next trip across the bay.
inline void sail(CGContextRef c,NSImage *boat,Daypart time,double t){
 double age=fmod(t+(time==Daypart::Evening?26.:12.5),68.);
 if(age>49)return;
 double x=654+7.55*age;
 double wave=2.38*t+.027*x;
 double y=334-8.8*ease(733,969,x)+.48*sin(wave);
 double size=40-8*ease(697,985,x);
 bool dusk=time==Daypart::Evening;
 CGContextSaveGState(c);
 static const Shape water("M678 296 L925 296 L941 310 L955 317 L973 321 L984 322 L994 325 L1008 326 L1024 331 L1044 342 L1044 354 L678 354 Z");
 CGContextAddPath(c,water.p);CGContextClip(c);
 for(int j=0;j<6;j++){
   double v=y+1.7+1.48*j+.32*sin(3*j-wave);
   double u=x+sin(j*3+wave)*j*.64;
   double span=6-j*.65+sin(1.9*j+wave);
   piano::segment(c,{u-span,v},{u+span,v},.72,dusk?0xffcf89:0xeeffff,.46-.06*j);
 }
 piano::segment(c,{x-15,y-.1},{x+9,y-.1},.88,dusk?0xffde92:0xe0fbff,.65);
 CGContextTranslateCTM(c,x,y);
 CGContextRotateCTM(c,.036*sin(wave-.67)+.011*sin(4*t));
 gallery::draw(boat,NSMakeRect(-size*.517,-size*.808,size,size));
 CGContextRestoreGState(c);
}

// A short burst of wing strokes, then a long glide. Bend at the wrist
// independently of the shoulder. The birds recede before the glass chime.
inline void gull(CGContextRef c,Daypart time,double t,double lag,double span){
 double age=fmod(t+31.4-lag,26.);
 if(age>=13.6)return;
 double x=720+age*16.1,y=258-43*sin(age*.192)-lag*5+2.8*sin(age*1.4+lag);
 double beat=t+lag*.63;
 double flap=bell(fmod(beat,4.8),2.4,1.38);
 double lift=.34+flap*.63*sin(beat*9.2);
 double flex=.16+flap*.37*sin(beat*9.2-.95);
 bool dusk=time==Daypart::Evening;
 CGContextSaveGState(c);
 CGContextSetAlpha(c,ease(0,2.2,age)*ease(13.6,11,age));
 CGContextTranslateCTM(c,x,y);
 double s=span*(1-.35*age/13.6);
 CGContextScaleCTM(c,s,s);
 CGContextRotateCTM(c,-.21+.22*sin(.8*age+lag));
 for(double side:{-1.,1.}){
   double elbow=side*.51;
   CGContextMoveToPoint(c,0,0);
   CGContextAddQuadCurveToPoint(c,elbow*.82,-lift*.5,elbow,-lift*.5);
   CGContextAddQuadCurveToPoint(c,side*.8,-lift*.5+flex*.20,side,-lift*.5+flex);
   CGContextAddQuadCurveToPoint(c,side*.68,-lift*.35+flex*.35,elbow,-lift*.5+.14);
   CGContextAddQuadCurveToPoint(c,elbow*.56,-lift*.43+.16,0,.19);
   CGContextClosePath(c);
   color(c,dusk?0x714d72:0x4b6fa3,.72);
   if(dusk)CGContextSetRGBFillColor(c,.45,.29,.41,.97);
   else CGContextSetRGBFillColor(c,1,.998,.965,.98);
   CGContextSetLineWidth(c,.045);CGContextDrawPath(c,kCGPathFillStroke);
 }
 CGContextFillEllipseInRect(c,{{-.115,.02},{.29,.16}});
 CGContextRestoreGState(c);
}

// Only this rectangle changes while the window is open. The camera,
// fence, flower pots and threshold stay fixed.
constexpr CGRect motionRect{{677,187},{375,258}};
inline void breeze(CGContextRef c,NSArray<NSImage*> *parts,Daypart time,double t){
 if(parts.count!=4)return;
 CGContextSaveGState(c);
 CGContextClipToRect(c,motionRect);
 CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
 bool night=time==Daypart::Night,dusk=time==Daypart::Evening;
 for(int i=0;i<22;i++){
   double phase=t*(1.6+.09*(i%4))+i*5.1;
   double a=(.5+.5*cos(phase));
   double x=708+fmod(37.7*i,207.)+1.2*sin(phase*.64);
   double y=320+fmod(8.2*i,25.);
   piano::segment(c,{x-1.5*a,y},{x+2.8*a,y},.92,night?0x98dbff:dusk?0xffdd91:0xf2ffff,.73*a*a);
 }
 if(!night){
   sail(c,parts[0],time,t);
   gull(c,time,t,0,11.7);gull(c,time,t,2.1,9.6);
 }else{
   double sweep=bell(fmod(t+3.,8.),4.,1.2);
   CGContextSetBlendMode(c,kCGBlendModeScreen);
   glow(c,beacon.x,beacon.y,18,0xffc35a,.77*sweep);
   CGContextSetBlendMode(c,kCGBlendModeNormal);
 }
 struct Stem {int cell;double x,y,size,lean;};
 constexpr Stem stems[]={{2,724,384,39,-.14},{1,745,386,45,.11},{3,699,380,43,.08},
                         {1,1016,373,38,-.23},{2,990,387,49,.13},{3,966,384,34,-.05}};
 for(auto stem:stems){
   double phase=t-(stem.x-677)*.004;
   double gust=sin(phase*1.83)+.42*sin(phase*3.6+stem.y*.17);
   double tilt=stem.lean+.076*gust*(.74+.26*sin(phase*.8));
   CGContextSaveGState(c);
   CGContextTranslateCTM(c,stem.x,stem.y);
   // The end of each stem stays hidden within the flower bed.
   CGContextClipToRect(c,CGRectMake(-stem.size,-stem.size,2*stem.size,stem.size*.88));
   CGContextRotateCTM(c,tilt);
   gallery::draw(parts[stem.cell],NSMakeRect(-.5*stem.size,-.84*stem.size,stem.size,stem.size));
   CGContextRestoreGState(c);
 }
 CGContextRestoreGState(c);
}

} // namespace garden::light::coast
