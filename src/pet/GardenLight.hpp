#pragma once
// A single local-time reading lights both the painted room and the matching
// empty plate. The moving cutouts sample these same textures at 30 fps.
#import <AppKit/AppKit.h>
#include <algorithm>
#include <cmath>

namespace garden {
enum class Daypart { Morning, Afternoon, Evening, Night };
constexpr NSInteger sunrise=5,noon=12,sunset=17,nightfall=20;
inline Daypart daypart(NSDate *date,NSCalendar *calendar){
 NSInteger hour=[calendar component:NSCalendarUnitHour fromDate:date];
 if(hour<sunrise||hour>=nightfall)return Daypart::Night;
 if(hour<noon)return Daypart::Morning;
 if(hour<sunset)return Daypart::Afternoon;
 return Daypart::Evening;
}
// Ask for the next local wall-clock hour. The night spanning a change to or
// from daylight saving time is not necessarily nine hours long.
inline NSDate *nextDaypart(NSDate *date,NSCalendar *calendar){
 NSInteger hour=[calendar component:NSCalendarUnitHour fromDate:date];
 NSInteger next=hour<sunrise||hour>=nightfall?sunrise:hour<noon?noon:hour<sunset?sunset:nightfall;
 return [calendar nextDateAfterDate:date matchingUnit:NSCalendarUnitHour value:next options:NSCalendarMatchNextTime];
}
inline Daypart localDaypart(){
 return daypart(NSDate.date,NSCalendar.autoupdatingCurrentCalendar);
}
inline NSString *periodName(Daypart p){
 switch(p){
   case Daypart::Morning:return @"早晨";
   case Daypart::Afternoon:return @"下午";
   case Daypart::Evening:return @"傍晚";
   case Daypart::Night:return @"黑夜";
 }
}

namespace light {
// All positions are in the 1670 x 941 painting, independent of screen size.
// Keep the brush texture in the shadows, using separate skylight and warm
// sources rather than tinting the UI, name tags and selection outlines.
struct RGB {
 float r,g,b;
 RGB operator+(RGB a)const{return {r+a.r,g+a.g,b+a.b};}
 RGB operator*(RGB a)const{return {r*a.r,g*a.g,b*a.b};}
 RGB operator*(float a)const{return {r*a,g*a,b*a};}
};
inline float sat(float v){return std::clamp(v,0.f,1.f);}
inline RGB mix(RGB a,RGB b,float k){return a*(1-k)+b*k;}
inline float zone(float x,float y,float rx,float ry){
 x/=rx;y/=ry;
 float a=std::max(0.f,1-x*x-y*y);
 return a*a;
}
// Render the luminous objects in the same coordinate space as the paint.
inline void disk(CGContextRef c,double x,double y,double r,unsigned tint,double alpha=1){
 color(c,tint,alpha);
 CGContextFillEllipseInRect(c,CGRectMake(x-r,y-r,r*2,r*2));
}
inline void glow(CGContextRef c,double x,double y,double radius,unsigned tint,double strength){
 auto cs=CGColorSpaceCreateDeviceRGB();
 CGFloat r=(tint>>16)/255.,g=(tint>>8&255)/255.,b=(tint&255)/255.;
 CGFloat values[]={r,g,b,strength,r,g,b,strength*.43,r,g,b,0};
 CGFloat pos[]={0,.29,1};
 auto stops=CGGradientCreateWithColorComponents(cs,values,pos,3);
 CGContextDrawRadialGradient(c,stops,{x,y},0,{x,y},radius,0);
 CGGradientRelease(stops);CGColorSpaceRelease(cs);
}
// All the fluted glass fittings use the same amber falloff and hot core.
inline void glassBulb(CGContextRef c,CGPoint p,double size){
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,kCGBlendModeScreen);
 glow(c,p.x,p.y,66*size,0xffbb4d,.94);
 glow(c,p.x,p.y,25*size,0xffe598,.98);
 disk(c,p.x,p.y,7.5*size,0xfff4ce);
 CGContextRestoreGState(c);
}
} // namespace light
} // namespace garden

#include "GardenExposure.hpp"
#include "GardenLamps.hpp"
#include "GardenCoast.hpp"

namespace garden::light {
struct Light {
 Daypart time;
 float sunX,sunY;
 explicit Light(Daypart p):time(p),sunX(p==Daypart::Morning?904:p==Daypart::Evening?760:902),
   sunY(p==Daypart::Morning?234:p==Daypart::Evening?291:210){}
 RGB shade(RGB c,float x,float y,float visibility=1)const{
   const bool night=time==Daypart::Night,dusk=time==Daypart::Evening;
   float lum=.26f*c.r+.62f*c.g+.12f*c.b;
   float bright=sat((lum-176)/74);
   // Cone of each pendant widens towards the floor. Its brightest area
   // falls across the two faces and continues down to the pots and keys.
   float left=zone(x-390+.28f*(y-160),y-380,164+.34f*y,655);
   float right=zone(x-1500+.20f*(y-160),y-410,174+.32f*y,650);
   float pool=sat(left+right);
   float floor=sat((y-425)/70);
   float lane=zone(x-sunX-(dusk?.46f:-.39f)*(y-345),y-510,180+.24f*y,840);
   RGB room;
   if(night){
     RGB blue=c*RGB{.24,.304,.484}+RGB{1,10,36};
     blue=blue+RGB{44,71,79}*(lane*floor*(.28f+.72f*bright));
     RGB lamp=c*RGB{1.08,.918,.71}+RGB{8,6,14};
     room=mix(blue,lamp,pool*(.78f+.22f*bright));
   }else if(dusk){
     RGB shade=c*RGB{.59,.505,.724}+RGB{21,6,34};
     RGB gold=c*RGB{1.07,.785,.54}+RGB{18,8,21};
     float ray=floor*lane;
     room=mix(shade,gold,sat(.08f+.59f*pool+.35f*bright+.5f*ray));
     room=room+RGB{60,37,2}*(ray*(.40f+.6f*bright));
   }else{
     RGB cool=c*RGB{.58,.803,.88}+RGB{18,24,25};
     RGB dawn=c*RGB{1.02,.92,.775}+RGB{24,16,28};
     room=mix(cool,dawn,sat(.43f*pool+.55f*bright+.51f*lane));
     room=room+RGB{26,13,6}*(floor*lane);
   }
   // Soft shafts from the open doorway fan towards opposite walls.
   if(!night&&y>380){
     float axis=x-(dusk?.81f:-.88f)*(y-401);
     float shaft=sat((y-380)/110)*(1-sat((y-575)/362))*
        (zone(axis-813,0,71,1)+.65f*zone(axis-959,0,30,1));
     room=room+RGB{47,33,14}*shaft;
   }
   // Confine the additional practical lights to the shop. Leave the
   // seascape untouched, including the lighthouse, bell and sky.
   RGB ambient=room;
   if(night||dusk){
     float inside=sat(std::max({676-x,x-1053,158-y,y-449})/39);
     if(inside>0)room=mix(room,lamps::bounce(c,room,x,y,bright,night,visibility),inside);
     // The flanking lamps reach the two ends of the landing. Leave the
     // middle of the staircase open to the moon's reflection.
     if(night&&y>380&&y<491&&x>653&&x<1053){
       float spill=zone(x-779,y-489,126,109)+zone(x-927,y-489,126,109);
       room=room+c*RGB{.24,.15,.059}*(spill*sat((491-y)/9));
     }
   }
   if(y>452)return room;

   // Through the open doors, the sea and headland separate the skylight
   // from the interior. Retain the leaves, posts and glass wind chime.
   float glass=sat((c.b-c.r+5)/23)*sat((c.b-c.g+8)/19);
   float opening=sat(std::min({x-676,1053-x,y-158,449-y})/5);
   float ridge=coast::horizon-std::max(0.f,x-783)*.084f;
   // The tapered white tower, lantern gallery and pointed copper roof
   // overlap the sky. Keep the sunset visible right up to their edges.
   float dx=std::abs(x-coast::beacon.x);
   float radius=y<277?.79f*(y-272.6f):y<282?3.75f:2.82f+.068f*(y-282);
   float tower=sat(radius+.42f-dx)*sat((301-y)/2);
   float sky=opening*sat((ridge-y+2)/4)*sat((c.b-154)/67)*(1-tower);
   float cloud=sat((c.r-133)/119);
   float h=sat((y-143)/(opening>0?172:187));
   RGB air;
   if(night){
     air=mix({9,19,65},{46,111,173},h*h)+RGB{24,26,43}*cloud;
   }else if(dusk){
     air=mix({110,72,158},{255,108,70},sat(h*1.43f));
     air=mix(air,{255,189,85},h*h*h)+RGB{84,69,42}*cloud;
   }else{
     air=mix({82,186,218},{255,173,143},h)+RGB{78,57,43}*cloud;
   }
   // The same sky is visible in small gaps between the glass roof beams.
   float roof=sat((168-y)/22)*sat((c.b-196)/35);
   // End the window light above the gramophone and the heads. The right
   // window has a curtain and a vase of hydrangeas in front of the glass.
   float leftPane=sat(std::min(x-317,506-x)/12)*sat((358-y)/29);
   float rightPane=sat(std::min(x-1141,1654-x)/15)*sat((386-y)/54);
   rightPane*=1-sat((x-1490)/50)*sat((y-263)/36);
   // Narrow lit-through strips beside the hat and the piano lid.
   leftPane=std::max(leftPane,sat(std::min(x-348,378-x)/10)*sat((400-y)/12));
   rightPane=std::max(rightPane,sat(std::min(x-1414-.72f*(y-370),1490-x)/13)*sat((448-y)/13));
   float curtain=sat((75-std::abs(x+.49f*(y-105)-1416))/20);
   float pane=(leftPane+rightPane)*(1-curtain)*sat((y-155)/43);
   if(night||dusk){
     // The green plant in front of the right curtain catches the room
     // light. Keep the original skylight in the panes behind it.
     float leaves=sat((c.g-c.b-8)/23)*sat((y-254)/16)*sat((x-1310)/15)*sat((1465-x)/15);
     pane*=1-leaves;
     room=mix(room,ambient,std::max(roof*glass,pane));
   }
   if(night)room=mix(room,c*RGB{.09,.24,.52}+RGB{2,11,38},pane*(.68f+.13f*glass));
   if(dusk)room=mix(room,c*RGB{1.23,.585,.28}+RGB{13,13,46},pane*.85f);
   room=mix(room,air,std::max(sky*std::max(glass,bright),roof*glass*.84f));
   if(opening>0){
     float band=opening*glass*(1-sky);
     RGB shore=night?c*RGB{.16,.34,.52}+RGB{0,2,24}:
              dusk?c*RGB{.82,.49,.49}+RGB{63,4,29}:c*RGB{.91,.90,.85}+RGB{42,14,14};
     if(y>coast::horizon){
       float ripple=zone(x-sunX,y-337,54,26)*sat((lum-103)/121)*sat((y-coast::horizon)/8);
       if(night)shore=shore+RGB{111,139,128}*ripple;
       else if(dusk)shore=shore+RGB{169,123,30}*ripple;
       else shore=shore+RGB{87,70,28}*ripple;
     }
     room=mix(room,shore,band);
     if(tower>0){
       RGB stone=night?c*RGB{.42,.5,.65}:dusk?c*RGB{.95,.71,.68}:c*RGB{.99,.94,.92};
       room=mix(room,stone,tower*.84f);
     }
     if(!night){
       float haze=zone(x-sunX,y-coast::horizon,392,dusk?58:82);
       room=mix(room,dusk?RGB{255,160,77}:RGB{255,215,192},haze*opening*(dusk?.23f:.36f));
     }
     // Keep the glass bulb translucent. Its paper tail swings down-left.
     float u=x-970,v=y-191,t=sat((y-209)/46);
     float bulb=sat((397-u*u-v*v)/65);
     float paper=sat((7-std::abs(u+19*t*t))/3)*sat((y-207)/7)*sat((257-y)/6);
     float chime=std::max(bulb,paper);
     if(chime>0){
       auto tint=night?RGB{.65,.76,.97}:dusk?RGB{1.16,.84,.75}:RGB{1.03,.99,1};
       room=mix(room,c*tint,chime*(.57f+.34f*bright));
     }
   }
   return room;
 }
};

inline void glint(CGContextRef c,double x,double y,double r){
 CGContextMoveToPoint(c,x,y-r);
 for(int sign:{1,-1}){
   CGContextAddQuadCurveToPoint(c,x+.12*r*sign,y-.12*r*sign,x+.7*r*sign,y);
   CGContextAddQuadCurveToPoint(c,x+.12*r*sign,y+.12*r*sign,x,y+r*sign);
 }
 color(c,0xfffce9,.95);CGContextFillPath(c);
}
inline void garland(CGContextRef c){
 // The ends of each cable are tied to the wooden crossbeam.
 for(int span=0;span<5;span++){
   double a=390+222*span,y=83,drop=span==2?47:39;
   CGContextSetBlendMode(c,kCGBlendModeNormal);
   color(c,0x231932,.76);CGContextSetLineWidth(c,1.9);
   CGContextMoveToPoint(c,a,y);
   CGContextAddQuadCurveToPoint(c,a+111,y+2*drop,a+222,y);
   CGContextStrokePath(c);
   CGContextSetBlendMode(c,kCGBlendModeScreen);
   for(int i=0;i<5;i++){
     double p=(i+.5)/5.,x=a+222*p,h=y+4*p*(1-p)*drop;
     double reach=h+5+2*(i%2);
     piano::segment(c,{x,h},{x,reach},1.5,0xeea64d,.62);
     glow(c,x,reach,31,0xff9024,.65);
     glow(c,x,reach,10,0xffcd54,.93);
     disk(c,x,reach,3.1,0xffedbb);
   }
 }
}
inline void skyAccents(CGContextRef c,const Light &s){
 const bool night=s.time==Daypart::Night,dusk=s.time==Daypart::Evening;
 const float x=s.sunX,y=s.sunY;
 if(night){
   garland(c);
   // Leave the lunar crescent and its reflection clear of the wind chime.
   glow(c,x,y,87,0x739fee,.62);
   glow(c,x,y,36,0xffeeca,.46);
   CGContextMoveToPoint(c,x+8,y-17);
   CGContextAddCurveToPoint(c,x-24,y-25,x-26,y+19,x,y+19);
   CGContextAddCurveToPoint(c,x+10,y+19,x+17,y+13,x+19,y+4);
   CGContextAddCurveToPoint(c,x+2,y+17,x-12,y-8,x+8,y-17);
   color(c,0xfff2be);CGContextFillPath(c);
   // Fixed placements keep the stars still while only one card redraws.
   constexpr CGPoint stars[]={{780,208},{803,183},{853,172},{942,188},{1009,195},
     {828,216},{882,259},{759,239},{997,263},{809,248},{940,226},{712,261},
     {792,226},{956,172},{933,273},{916,252},{1018,242},{773,257},{854,204},
     {833,176},{872,191},{728,288},{706,246},{859,266},{986,213},{788,283},
     {744,203},{796,192},{824,251},{944,262},{875,226},{810,280},{890,173}};
   for(size_t i=0;i<std::size(stars);i++){
     auto a=stars[i];
     if(i%4==0){
       glow(c,a.x,a.y,11,0x81cfff,.56);
       glint(c,a.x,a.y,i%8?3.2:5.7);
     }else disk(c,a.x,a.y,i%3?.95:1.4,0xfff7d7,.83);
   }
 }else{
   glow(c,x,y,dusk?186:173,dusk?0xff9224:0xffcf80,.82);
   glow(c,x,y,61,0xffb642,.83);
   disk(c,x,y,dusk?21:16,0xfff4ca);
 }
 // Broken reflections stay on the water between the cape and the beach.
 CGContextSetLineCap(c,kCGLineCapRound);
 for(int i=0;i<(dusk?18:12);i++){
   double u=x+sin(i*4.3)*(11+i*.52),v=(dusk?316:321)+i*1.76;
   double half=2+7*(1+cos(2.1*i));
   piano::segment(c,{u-half,v},{u+half,v},.87+i%3*.43,night?0xb7f6ff:0xffe388,.3+i%4*.14);
 }
}
inline void accents(CGContextRef c,const Light &s,CGImageRef fixtures){
 const bool night=s.time==Daypart::Night;
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,kCGBlendModeScreen);
 if(s.time!=Daypart::Afternoon)skyAccents(c,s);
 lamps::draw(c,s.time,fixtures);
 if(night||s.time==Daypart::Evening){
   coast::lantern(c,night);
   for(double u:{390.,1500.}){
     glow(c,u,163,112,0xff9c32,night?.29:.18);
     glassBulb(c,{u,163},1);
   }
 }
 CGContextRestoreGState(c);
}

// The keyboard and the playing hands are vector layers. Receive the same
// warm light, without changing the outer selection stroke or the note label.
inline void pianoLight(CGContextRef c,Daypart time,const piano::Hand *hand=nullptr){
 if(time==Daypart::Afternoon)return;
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,kCGBlendModeMultiply);
 if(hand){
   auto path=CGPathCreateMutable();
   hand->palm(path);hand->fingers(path);
   if(hand->near)hand->finger(path,0);
   CGContextAddPath(c,path);
   CGPathRelease(path);
 }else{
   // bed() only cuts out the rounded end block. Its upper-right corner
   // includes the sloping wooden lid, already lit by the room pass.
   CGContextAddPath(c,piano::bed());CGContextClip(c);
   auto first=piano::rail(0,0,16);
   CGContextMoveToPoint(c,first.x,first.y);
   for(int i=0;i<=piano::whites;++i){
     auto edge=piano::rail(i,1);
     CGContextAddLineToPoint(c,edge.x,edge.y);
   }
   for(int i=piano::whites;i>=0;--i){
     auto lip=piano::rail(i,0,16);
     CGContextAddLineToPoint(c,lip.x,lip.y);
   }
   CGContextClosePath(c);
 }
 if(time==Daypart::Night)color(c,hand?0xffe9d3:0xf5debc);
 else if(time==Daypart::Evening)color(c,hand?0xfff1e4:0xf9ebd5);
 else color(c,0xfff2e4);
 CGContextFillPath(c);
 CGContextRestoreGState(c);
}

// Roll off the clipped window reflection on the treble end of the
// fallboard before applying the time of day. Preserve the red wood grain,
// the gold edge and the keys. Both source layers use painting coordinates.
inline void fallboard(uint8_t *pixels,size_t w,size_t h){
 for(size_t j=580*h/height;j<612*h/height;++j){
   for(size_t i=1602*w/width;i<1634*w/width;++i){
     float x=i*float(width)/w-1617.5f,y=j*float(height)/h-595.5f;
     auto p=pixels+4*(j*w+i);
     float glare=p[1]-(173+1.18f*x+.91f*y);
     if(glare<=0)continue;
     float k=ease(210,64,x*x+y*y)*glare*glare/(glare+14);
     p[1]=uint8_t(p[1]-k+.5f);
     p[2]=uint8_t(std::max(0.f,p[2]-1.12f*k)+.5f);
   }
 }
}

// Relight at opening and at local time boundaries, outside the animation timer. Work on independent
// strips of the bitmap and share the result between the page and both cards.
inline NSImage *illuminate(NSImage *source,Daypart time,NSImage *fixtures,NSImage *bay,NSImage *porch){
 auto src=[source CGImageForProposedRect:nullptr context:nil hints:nil];
 if(!src)return nil;
 size_t w=CGImageGetWidth(src),h=CGImageGetHeight(src);
 auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 auto ctx=CGBitmapContextCreate(nullptr,w,h,8,w*4,space,kCGBitmapByteOrder32Big|kCGImageAlphaPremultipliedLast);
 CGColorSpaceRelease(space);
 if(!ctx)return nil;
 CGContextDrawImage(ctx,CGRectMake(0,0,w,h),src);
 if(auto path=[bay CGImageForProposedRect:nullptr context:nil hints:nil]){
   CGContextSaveGState(ctx);
   CGContextTranslateCTM(ctx,0,h);
   CGContextScaleCTM(ctx,w/width,-double(h)/height);
   coast::landscape(ctx,path);
   if(auto timber=[porch CGImageForProposedRect:nullptr context:nil hints:nil])
     coast::porch(ctx,timber);
   CGContextRestoreGState(ctx);
 }
 const Light sun(time);
 auto data=static_cast<uint8_t*>(CGBitmapContextGetData(ctx));
 fallboard(data,w,h);
 if(time!=Daypart::Afternoon){
   const PaintGuide guide(time==Daypart::Morning?nullptr:data,w,h);
   const auto *paint=&guide;
   dispatch_apply((h+15)/16,DISPATCH_APPLY_AUTO,^(size_t strip){
     for(size_t j=strip*16;j<std::min(h,strip*16+16);j++){
       uint8_t *p=data+4*w*j;
       for(size_t i=0;i<w;i++,p+=4){
         RGB pigment{float(p[0]),float(p[1]),float(p[2])};
         auto value=sun.shade(pigment,i*float(width)/w,j*float(height)/h,
                              paint->visibility(i,j,pigment));
         auto channel=[](float v){return uint8_t(std::clamp(v+.5f,0.f,255.f));};
         p[0]=channel(value.r);p[1]=channel(value.g);p[2]=channel(value.b);
       }
     }
   });
 }
 // Afternoon uses the original colours, but still needs the furnishings.
 CGContextTranslateCTM(ctx,0,h);
 CGContextScaleCTM(ctx,w/width,-double(h)/height);
 accents(ctx,sun,[fixtures CGImageForProposedRect:nullptr context:nil hints:nil]);
 auto output=CGBitmapContextCreateImage(ctx);
 CGContextRelease(ctx);
 if(!output)return nil;
 auto lit=[[NSImage alloc]initWithCGImage:output size:source.size];
 CGImageRelease(output);
 return lit;
}
} // namespace garden::light
