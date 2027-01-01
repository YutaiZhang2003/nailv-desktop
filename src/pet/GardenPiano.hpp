#pragma once
// All coordinates here are in the same local 2x drawing space as Lulu.
#include <cstdint>
#include <cstring>

namespace garden::piano {
// J. S. Bach, WTC I, C major prelude BWV 846, bars 1–4.
// Autograph (1722), D-B Mus.ms. Bach P 415, first page.
// https://commons.wikimedia.org/wiki/File:Bach-wtc1-prelude1-ms.jpg
// The left hand sustains the two lower voices beneath each broken chord.
constexpr int pitches[4][5]={{60,64,67,72,76},{60,62,69,74,77},
                             {59,62,67,74,77},{60,64,67,72,76}};
constexpr int pattern[]={0,1,2,3,4,2,3,4};
constexpr int notes=64;
constexpr double step=60./80/4,lead=.20,period=lead+notes*step+.8;
constexpr int whites=20;
constexpr int ivory(int key){
 constexpr int scale[]={0,2,4,5,7,9,11};
 return 48+12*((key+2)/7)+scale[(key+2)%7]; // E3 through C6
}
constexpr bool hasBlack(int i){return i>=0&&i<whites-1&&ivory(i+1)-ivory(i)==2;}
inline int whiteIndex(int pitch){
 for(int i=0;i<whites;++i)if(ivory(i)==pitch)return i;
 return -1;
}
struct Note {
 int pitch,voice;
 double onset,length;
 explicit Note(int n):pitch(pitches[n/16][pattern[n%8]]),voice(pattern[n%8]),onset(lead+n*step),
    length((voice<2?8-voice:1)*step-.018){}
 double press(double t)const{
   double a=t-onset;
   return ease(-.025,.028,a)*ease(length+.043,length-.02,a);
 }
};
struct Frame {
 // Approach, key travel and release use the same note clock. Move the
 // hand into position first; the final stroke is down, never sideways.
 double key[96]={},ready[96]={},contact[96]={};
 double t,phase,roll=0;
 explicit Frame(double time):t(time),phase((time-lead)/step){
   for(int i=0;i<notes;i++){
     const Note n(i);
     double a=t-n.onset;
     if(a<-.40||a>n.length+.35)continue;
     int p=n.pitch;
     key[p]=std::max(key[p],n.press(t));
     double begin=std::max(-n.onset,-.265);
     ready[p]=std::max(ready[p],ease(begin,-.085,a)*ease(n.length+.245,n.length+.075,a));
     contact[p]=std::max(contact[p],ease(-.110,-.025,a)*ease(n.length+.145,n.length+.043,a));
     // The wrist leads a change of direction by a fraction of a beat.
     // Overlapping arcs soften the quick return from finger 5 to 1.
     if(n.voice==2||n.voice==4)roll+=(n.voice==2?-1:1)*bell(a,-.041,step*1.87);
   }
 }
 // The left hand can cover A3–E4 without changing position. The treble
 // thumb has already released when the fifth finger finishes a bar.
 double treble(int voice)const{
   double bar=0;
   double advance=(4-voice)*.40;
   for(int m=1;m<4;m++){
     double start=m*16.+.15-advance;
     bar+=ease(start,start+1.54,phase);
   }
   int i=std::min(int(bar),2);
   int a=whiteIndex(pitches[i][voice]),b=whiteIndex(pitches[i+1][voice]);
   return a+(b-a)*(bar-i);
 }
};
// Both key faces and pointer tests use these two perspective rails.
// x follows pitch, d runs from the lip (0) to the fallboard (1).
inline CGPoint rail(double x,double d,double depress=0){
 double u=x/whites;
 double y=420+193*u+27*u*u;
 double a=384+146*u+41*u*u;
 return {a+d*(470+196*u+25*u*u-a),y+d*(415+181*u+16*u*u-y)+depress*(1-.65*d)};
}
inline CGPathRef bed(){
 static const Shape board("M370 412 L699 401 L697 612 L620 616 Q575 620 570 663 L370 465 Z");
 return board.p;
}
inline int keyAt(CGPoint q){
 if(!CGPathContainsPoint(bed(),nullptr,q,false))return 0;
 double lo=0,hi=whites;
 for(int k=0;k<12;k++){
   double x=(lo+hi)*.5;auto a=rail(x,0),b=rail(x,1);
   if(q.y<a.y+(q.x-a.x)*(b.y-a.y)/(b.x-a.x))hi=x;else lo=x;
 }
 double x=(lo+hi)*.5;
 auto a=rail(x,0),b=rail(x,1);
 double depth=(q.x-a.x)/(b.x-a.x);
 if(depth<-.035||depth>1.01||q.y<rail(0,depth).y-1||q.y>rail(whites,depth).y+13)return 0;
 // Black keys stand above the ivory. Project that height back onto the
 // rail before looking up the interval underneath the pointer.
 double black=x+4*(1-.65*depth)/(10+2*x/whites);
 int border=int(round(black));
 if(hasBlack(border-1)&&depth>.43&&fabs(black-border)<.35)return ivory(border-1)+1;
 return ivory(int(x));
}
inline void gradient(CGContextRef c,CGPoint a,CGPoint b,unsigned start,unsigned end){
 auto cs=CGColorSpaceCreateDeviceRGB();
 auto g=CGGradientCreateWithColors(cs,(__bridge CFArrayRef)@[(id)gallery::rgb(start).CGColor,(id)gallery::rgb(end).CGColor],nullptr);
 CGContextDrawLinearGradient(c,g,a,b,kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);
 CGGradientRelease(g);CGColorSpaceRelease(cs);
}
inline void quad(CGContextRef c,CGPoint a,CGPoint b,CGPoint d,CGPoint e){
 CGPoint v[]={a,b,d,e};CGContextAddLines(c,v,4);CGContextClosePath(c);
}
inline void segment(CGContextRef c,CGPoint a,CGPoint b,double width,unsigned tint,double alpha){
 color(c,tint,alpha);CGContextSetLineWidth(c,width);
 CGContextMoveToPoint(c,a.x,a.y);CGContextAddLineToPoint(c,b.x,b.y);CGContextStrokePath(c);
}
inline void keys(CGContextRef c,const Frame &f,int hover,int pressed,double force){
 CGContextSaveGState(c);
 // Preserve the curved wooden end block in front of the last keys.
 CGContextAddPath(c,bed());CGContextClip(c);
 CGContextSetLineJoin(c,kCGLineJoinRound);
 color(c,0x765051);
 for(int i=0;i<whites;i++){
   quad(c,rail(i,0,18),rail(i,1),rail(i+1,1),rail(i+1,0,18));CGContextFillPath(c);
 }
 for(int i=whites-1;i>=0;i--){
   int p=ivory(i);
   double manual=p==pressed?force:0;
   double hit=std::max(f.key[p],manual),d=hit*5.;
   auto a=rail(i,0,d),b=rail(i+1,0,d),m=rail(i,1,d),n=rail(i+1,1,d);
   quad(c,a,b,rail(i+1,0,16),rail(i,0,16));
   color(c,0xe2c9bf);CGContextFillPath(c);
   segment(c,{a.x,a.y+4},rail(i,0,15),1.3,0x906d67,.58);
   quad(c,a,b,n,m);
   color(c,i%2?0xfffaf2:0xfff7f1);CGContextFillPath(c);
   // A warm, reflected shadow from the wooden case.
   quad(c,rail(i,.48,d),rail(i+1,.48,d),n,m);
   color(c,0xae7770,.17);CGContextFillPath(c);
   segment(c,a,m,1.35,0x996760,.46);
   segment(c,a,b,2.1,0xfffefd,.82);
   if(hit>.001||hover==p){
     unsigned tint=(manual>0||hover==p)?0xffac27:0x49c5e6;
     color(c,tint,hover==p?.34+.46*manual:.62*hit);
     quad(c,a,b,n,m);CGContextFillPath(c);
     color(c,tint,.92*hit);
     quad(c,a,b,rail(i+1,0,15),rail(i,0,15));CGContextFillPath(c);
     segment(c,rail(i+.35,.08,d),rail(i+.35,.82,d),2,0xffffff,.68*hit);
   }
 }
 for(int i=0;i<whites-1;i++)if(hasBlack(i)){
   int p=ivory(i)+1;
   double hit=std::max(f.key[p],p==pressed?force:0.);
   double d=-4+4*hit;
   double k=i+1;
   auto a=rail(k-.304,.456,d),b=rail(k+.304,.456,d),m=rail(k-.304,1,d),n=rail(k+.304,1,d);
   CGContextSetLineCap(c,kCGLineCapRound);
   segment(c,rail(k,.445,2),rail(k,.997,2),8,0x725c68,.44);
   quad(c,a,b,n,m);color(c,0x271e2c);CGContextSetLineWidth(c,2.4);CGContextDrawPath(c,kCGPathFillStroke);
   segment(c,rail(k-.1,.494,d),rail(k-.1,.96,d),3.25,0x625862,.9);
   segment(c,rail(k-.14,.495,d),rail(k-.14,.6,d),1.9,0xffeee0,.92);
   if(hit>.001||hover==p)segment(c,rail(k,.47,d),rail(k,.985,d),5.5,0xffb340,hover==p?.53+.47*hit:hit);
 }
 // A neighbouring raised black key can hide the face of a depressed
 // white one. Keep its cool reflection visible in the narrow gap.
 for(int i=1;i<whites-1;i++){
   double hit=f.key[ivory(i)];
   if(hit>.001&&hasBlack(i-1)&&hasBlack(i))
     segment(c,rail(i+.5,.51,-4),rail(i+.5,.96,-4),2.25,0x84e4fc,.87*hit);
 }
 CGContextRestoreGState(c);
}

// Fingers are ordered from the far to the near edge of the illustration.
// Bass changes 3–1, 3–2, 4–2, 3–1. Treble uses 1–3–5 with fingers 2 and 4
// curved just above their neighbours. Depth is measured along each key.
struct Hand {
 bool near;
 CGPoint wrist,root[5],tip[5];
 double strike[5]={},contact[5]={};
 Hand(const Frame &f,bool right):near(right){
   double on=ease(0,.43,f.t)*ease(period-.1,period-.91,f.t);
   double pulse=on*sin(f.phase*M_PI/4.-.6);
   if(right){
     double low=f.treble(2),mid=f.treble(3),high=f.treble(4);
     double shift=3.1*(low-9)+3.6*(mid-12)+3.4*(high-14);
     wrist={432+.87*shift+3.8*f.roll,539+shift+4.5*f.roll+1.5*pulse};
     // Rotate the line of knuckles about the wrist. The thumb sits on
     // the far side of the palm and plays with the side of its pad.
     const double x[]={20,43,48,47,41},y[]={-12,-20,-13,-5,5};
     const double flex[]={-.5,-1,.2,1.9,3.1};
     for(int i=0;i<5;i++)root[i]={wrist.x+x[i]-f.roll*y[i]*.13,
       wrist.y+y[i]+flex[i]*f.roll};
     const double depth[]={.315,.36,.078},height[]={1.8,5.7,4.6};
     const double index[]={low,mid,high};
     const double dx[]={55,93,79},dy[]={-19,-2,13};
     for(int k=0;k<3;k++){
       int i=k*2;
       // The thumb tucks under the index as the hand rolls outwards.
       double x=wrist.x+dx[k],y=wrist.y+dy[k]+2.5*k*f.roll;
       place(f,i,index[k],depth[k],(k==0?.17:.45)*on,{x,y},height[k]);
     }
     // The two passive fingers share the motion of adjacent tendons but
     // stay clear of the key bed, even on the widest broken chord.
     const double arch=.65*std::max(0.,root[1].y-tip[0].y-3);
     root[1].y+=3.6*contact[0]+1.6*strike[0]-arch;
     root[2].y-=.61*arch;
     root[3].y-=.24*arch;
     double outer=tip[4].y-wrist.y-13;
     root[4].x+=.21*outer;
     root[4].y+=.30*outer;
     tip[1]={wrist.x+83-.8*f.roll,root[1].y+7-2*strike[0]+2.4*strike[2]};
     tip[3]={wrist.x+92-.8*f.roll-2*strike[4],.55*tip[2].y+.45*tip[4].y};
   }else{
     double bass=f.contact[59]-f.contact[64];
     wrist={403+.95*pulse-1.8*bass,471+1.3*pulse-2.5*bass+1.1*(f.key[60]+f.key[62])};
     const double depth[]={.34,.38,.40,.347,.12};
     const double x[]={21,29,34,33,25},y[]={-15,-13,-8,-1,9};
     const double dx[]={44,55,66,68,52},dy[]={-17,-12,-6,3,13};
     const double follow[]={.28,.38,.64,.64,.64};
     for(int i=0;i<5;i++){
       root[i]={wrist.x+x[i],wrist.y+y[i]};
       place(f,i,3+i,depth[i],follow[i]*on,{wrist.x+dx[i],wrist.y+dy[i]},3.6);
     }
   }
 }
 void place(const Frame &f,int i,double index,double depth,double follow,CGPoint rest,double height){
   // A change of position crosses the space between two keys. Rounding
   // the key number here would make the fingertip jump halfway across.
   auto at=[&](const double *v){
     int k=int(index);
     double a=v[ivory(k)],b=v[ivory(k+1)];
     return a+(b-a)*(index-k);
   };
   double reach=follow+(1-follow)*at(f.ready);
   strike[i]=at(f.key);
   contact[i]=at(f.contact);
   auto pad=rail(index+.5,depth,5*strike[i]);
   double y=pad.y-4.65-height*(1-contact[i]);
   tip[i]={rest.x+(pad.x-rest.x)*reach,rest.y+(y-rest.y)*reach};
 }
 CGAffineTransform sleeve(bool upper=false)const{
   const CGPoint elbow=near?CGPoint{258,561}:CGPoint{296,496};
   const CGPoint anchor=near?CGPoint{425,551}:CGPoint{405,476};
   if(near){
     // Solve the bent arm in the plane of the illustration. The shoulder
     // stays under the collar, and the two sleeve pieces meet at the elbow.
     const CGPoint shoulder={226,471};
     const double arm=hypot(elbow.x-shoulder.x,elbow.y-shoulder.y);
     const double fore=hypot(anchor.x-elbow.x,anchor.y-elbow.y);
     const double dx=wrist.x-shoulder.x,dy=wrist.y-shoulder.y,d=hypot(dx,dy);
     double angle=atan2(dy,dx)+acos(std::clamp((d*d+arm*arm-fore*fore)/(2*arm*d),-1.,1.));
     if(upper)return joint(shoulder.x,shoulder.y,angle-atan2(elbow.y-shoulder.y,elbow.x-shoulder.x));
     double bend=atan2(dy-arm*sin(angle),dx-arm*cos(angle))-atan2(anchor.y-elbow.y,anchor.x-elbow.x);
     return joint(anchor.x,anchor.y,bend,wrist.x-anchor.x,wrist.y-anchor.y);
   }
   double angle=atan2(wrist.y-elbow.y,wrist.x-elbow.x)-atan2(anchor.y-elbow.y,anchor.x-elbow.x);
   return joint(anchor.x,anchor.y,angle,wrist.x-anchor.x,wrist.y-anchor.y);
 }
 // Each joint leads into the rounded pad. The upper edge also defines
 // the tapered ink between two fingers, so it follows a curling fingertip.
 struct Arc {CGPoint a,b,c,d;};
 Arc edge(int i)const{
   auto a=root[i],b=tip[i];
   double dx=b.x-a.x;
   double curl=(near?4.:2.)-1.9*strike[i];
   if(near&&i==0)
     return {{a.x-7,a.y},{a.x+8,a.y-6},{b.x-5,b.y-5-10*contact[i]},{b.x+5,b.y-2}};
   bool thumb=!near&&i==4;
   double lift=thumb?0:curl;
   return {{a.x-4,a.y-6},{a.x+.48*dx,a.y-7-lift},
           {b.x-(thumb?9:4),std::min(b.y-15,a.y-7-lift)},{b.x+(thumb?5:4.5),b.y-2}};
 }
 void finger(CGMutablePathRef path,int i)const{
   auto e=edge(i);
   auto a=root[i],b=tip[i];
   bool thumb=i==(near?0:4);
   double r=thumb?5.5:4.8;
   CGPathMoveToPoint(path,nullptr,e.a.x,e.a.y);
   CGPathAddCurveToPoint(path,nullptr,e.b.x,e.b.y,e.c.x,e.c.y,e.d.x,e.d.y);
   CGPathAddCurveToPoint(path,nullptr,b.x+r+1,b.y+4,b.x-1,b.y+7,b.x-r,b.y+2);
   if(near&&thumb){
     CGPathAddQuadCurveToPoint(path,nullptr,a.x+13,a.y+8,a.x,a.y+9);
   }else{
     double dx=b.x-a.x;
     CGPathAddCurveToPoint(path,nullptr,b.x-.27*dx,b.y-7,a.x+.52*dx,a.y+6+strike[i]*2,a.x-5,a.y+2);
   }
   CGPathCloseSubpath(path);
 }
 // Span the knuckles to halfway along the first phalanges. This keeps
 // the webbing continuous when adjacent fingertips have different heights.
 void fingers(CGMutablePathRef path)const{
   int first=near?1:0;
   for(int i=first;i<5;i++)finger(path,i);
   CGPathMoveToPoint(path,nullptr,root[first].x,root[first].y);
   for(int i=first;i<5;i++){
     auto e=edge(i);
     CGPathAddLineToPoint(path,nullptr,(e.a.x+3*(e.b.x+e.c.x)+e.d.x)/8,
                          (e.a.y+3*(e.b.y+e.c.y)+e.d.y)/8+5);
   }
   CGPathAddLineToPoint(path,nullptr,root[4].x,root[4].y);
   CGPathCloseSubpath(path);
 }
 void palm(CGMutablePathRef path)const{
   // Match the tangent at the two outer knuckles. No straight seam
   // should appear where the highest finger rises out of the palm.
   double x=wrist.x,y=wrist.y;
   auto e=edge(near?1:0);
   auto r=root[4];
   CGPathMoveToPoint(path,nullptr,x-4,y-15);
   CGPathAddCurveToPoint(path,nullptr,x+11,y-14,e.a.x-.42*(e.b.x-e.a.x),
                         e.a.y-.42*(e.b.y-e.a.y),e.a.x,e.a.y);
   CGPathAddCurveToPoint(path,nullptr,e.a.x+11,e.a.y+5,r.x+8,r.y-2,r.x-5,r.y+2);
   CGPathAddCurveToPoint(path,nullptr,r.x-15,r.y-1,x+11,y+17,x-3,y+14);
   CGPathCloseSubpath(path);
 }
 void palm(CGContextRef ctx)const{
   auto path=CGPathCreateMutable();
   palm(path);CGContextAddPath(ctx,path);CGPathRelease(path);
 }
 bool covers(CGPoint q)const{
   if(q.x<wrist.x-6||q.y<wrist.y-58||q.y>wrist.y+52)return false;
   auto path=CGPathCreateMutable();
   palm(path);
   if(near)finger(path,0);
   fingers(path);
   bool hit=CGPathContainsPoint(path,nullptr,q,false);
   CGPathRelease(path);
   return hit;
 }
 void paint(CGContextRef ctx)const{
   CGContextSaveGState(ctx);
   CGContextSetLineJoin(ctx,kCGLineJoinRound);CGContextSetLineCap(ctx,kCGLineCapRound);
   for(int i=0;i<5;i++)if(strike[i]>.01){
     color(ctx,0x954738,.22*strike[i]);
     CGContextFillEllipseInRect(ctx,CGRectMake(tip[i].x-9,tip[i].y+2,18,5));
   }
   auto path=CGPathCreateMutable();
   palm(path);
   fingers(path);
   CGContextAddPath(ctx,path);color(ctx,0x843e34);CGContextSetLineWidth(ctx,4.25);CGContextStrokePath(ctx);
   if(near){
     // Only the exposed edge of the opposed thumb is visible behind
     // the index. Shade the underside before filling the rest of the hand.
     auto thumb=CGPathCreateMutable();finger(thumb,0);
     CGContextAddPath(ctx,thumb);CGContextStrokePath(ctx);
     CGContextAddPath(ctx,thumb);CGPathRelease(thumb);
     CGContextSetRGBFillColor(ctx,.99,.76,.64,1);
     CGContextFillPath(ctx);
   }
   CGContextSaveGState(ctx);CGContextAddPath(ctx,path);CGContextClip(ctx);CGPathRelease(path);
   gradient(ctx,{wrist.x+18,wrist.y-22},{wrist.x+24,wrist.y+20},0xfff2e2,0xf9b99f);
   // Reflected sleeve colour at the cuff, fading over the wrist.
   double x=wrist.x,y=wrist.y;
   for(int j=0;j<3;j++){
     color(ctx,0x974954,.095);
     CGContextMoveToPoint(ctx,x-10,y-24);
     CGContextAddQuadCurveToPoint(ctx,x+12+4*j,y-6,x+7+3*j,y+19);
     CGContextAddLineToPoint(ctx,x-10,y+21);CGContextFillPath(ctx);
   }
   for(int i=1;i<5;i++){
     auto a=root[i],b=tip[i];
     bool thumb=i==4&&!near;
     if(i==1&&near)continue;
     // The separation lines taper out before the knuckles.
     double w=thumb?2.8:2.25;
     auto e=edge(i);
     CGContextMoveToPoint(ctx,e.d.x,e.d.y);
     CGContextAddCurveToPoint(ctx,e.c.x,e.c.y,e.b.x,e.b.y,a.x+1,a.y-5);
     CGContextAddCurveToPoint(ctx,e.b.x,e.b.y-w,e.c.x+2,e.c.y-w,e.d.x+1,e.d.y);
     color(ctx,0xb86554,.85);CGContextFillPath(ctx);
     segment(ctx,{b.x-9,b.y-8},{b.x-5,b.y-4},2.5,0xfff8e9,.83);
   }
   segment(ctx,{x+7,y-15},{x+27,y-20},2.6,0xfffbeb,.95);
   CGContextRestoreGState(ctx);CGContextRestoreGState(ctx);
 }
};

// On-demand piano voices for interactive keys and the public-domain score.
// Damped, slightly detuned strings with a brief hammer transient. No samples.
constexpr int sampleRate=32000;
inline NSData *wave(int single=0){
 int count=int(sampleRate*(single?1.18:period));
 std::vector<float> mix(count,0);
 auto strike=[&](int pitch,double start,double hold,double gain){
   double f=440.*exp2((pitch-69)/12.);
   int at=int(start*sampleRate),length=std::min(count-at,int((hold+.68)*sampleRate));
   static constexpr double partials[]={.59,.255,.095,.092,.036,.019,.018,.009,.003};
   for(int h=1;h<=9;h++){
     double freq=h*f*sqrt(1+.00013*h*h);
     // Two detuned strings on the strong partials.
     int strings=h<=3?2:1;
     for(int s=0;s<strings;s++){
       double w=2*M_PI*freq*(strings==1?1:s?1.00074:.99926)/sampleRate;
       double decay=exp(-(.94+h*h*.225)/sampleRate);
       double a=2*cos(w)*decay,b=decay*decay;
       double q=0,r=-sin(w)*gain*partials[h-1]/strings;
       for(int i=0;i<length;i++){
         double v=a*q-b*r;r=q;q=v;
         double t=i/double(sampleRate);
         mix[at+i]+=v*ease(0,.004,t)*(1-ease(hold,hold+.61,t));
       }
     }
   }
 };
 if(single)strike(single,0,.42,.58);
 else for(int j=0;j<notes;j++){
   const Note n(j);
   double accent=(j%8==0?1.08:j%8==4?1:.88)*(.91+.11*sin(j*M_PI/64));
   strike(n.pitch,n.onset,n.length,accent*(n.voice<2?.34:.43));
 }
 NSMutableData *data=[NSMutableData dataWithLength:44+count*2];
 auto *buf=(uint8_t*)data.mutableBytes;
 auto put=[&](int offset,uint32_t i,int bytes=4){for(int j=0;j<bytes;j++)buf[offset+j]=(i>>(8*j))&255;};
 memcpy(buf,"RIFF",4);put(4,36+2*count);memcpy(buf+8,"WAVEfmt ",8);
 put(16,16);put(20,1,2);put(22,1,2);put(24,sampleRate);put(28,2*sampleRate);
 put(32,2,2);put(34,16,2);memcpy(buf+36,"data",4);put(40,2*count);
 for(int i=0;i<count;i++){
   if(i>1091)mix[i]+=.112*mix[i-1091];
   if(i>2549)mix[i]+=.067*mix[i-2549];
   double v=mix[i]*ease(count-1,count-1-.12*sampleRate,i);
   put(44+2*i,(int16_t)(32700*tanh(v*1.34)),2);
 }
 return data;
}
} // namespace garden::piano
