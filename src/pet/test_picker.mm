#import "Characters.hpp"
#include <cassert>

static void checkTea(){
 using namespace garden::walk;
 const CGPoint lip={577.8,450.7},rim={594.6,471},crown={538,348};
 auto at=[](CGPoint p,CGAffineTransform m){return CGPointApplyAffineTransform(p,m);};
 auto distance=[](CGPoint a,CGPoint b){return hypot(a.x-b.x,a.y-b.y);};
 CGPoint prev=crown;
 for(int i=0;i<=336;i++){
   const double t=i/60.;
   const Gesture g(Dining,true,t);
   const auto hat=at(crown,g.look),mouth=at(lip,g.look),edge=at(rim,g.reach);
   const double tilt=atan2(g.look.b,g.look.a);
   assert(tilt>=0&&tilt<.11&&distance(prev,hat)<1.2);
   assert(hit(Dining,true,at({569,366},g.look),t));
   assert(hit(Dining,true,at({610,480},g.reach),t));
   assert(!hit(Dining,true,{682,443},t));
   if(t>=.86&&t<=1.03){
     assert(g.breath>.98&&tilt>.10&&mouth.y>lip.y+3.5);
     assert(edge.y>mouth.y+5&&distance(edge,mouth)<12);
   }
   if(t>=1.42&&t<=1.93)assert(!g.breath&&tilt<.07&&distance(edge,mouth)<1.5);
   if(t>=3.24)assert(CGPointEqualToPoint(hat,crown)&&CGPointEqualToPoint(edge,rim));
   const double cue=selectionCue(Dining,true,t);
   const Gesture lock(Dining,true,cue,t>teacup.release?cue:0);
   assert(distance(hat,at(crown,lock.look))<.001&&fabs(g.breath-lock.breath)<.001);
   assert(distance(edge,at(rim,lock.reach))<.001);
   prev=hat;
 }
 puts("Tea lift, slight bow, blowing gap, rim contact, hover handoff and return passed");
}
static void checkCake(){
 using namespace garden::walk;
 using namespace garden::walk::cake;
 auto distance=[](CGPoint a,CGPoint b){return hypot(a.x-b.x,a.y-b.y);};
 CGPoint lastHat={1350,366},lastWrist=wrist,lastTip=morsel;
 for(int i=0;i<=336;++i){
   const double t=i/60.;
   const Pose p(t);
   auto hat=at({1350,366},p.head),mouth=at(lips,p.head);
   auto w=at(wrist,p.hand),e=at(elbow,p.arm),tip=at(morsel,p.fork);
   assert(distance(w,at(wrist,p.arm))<.001&&distance(at(grip,p.hand),at(grip,p.fork))<.001);
   assert(fabs(distance(w,e)-distance(wrist,elbow))<.001);
   assert(distance(at({1351,586},p.bicep),{e.x,e.y-4})<.001);
   assert(fabs(distance(at({1363,544},p.bicep),at({1351,586},p.bicep))-54)<.001);
   assert(distance(lastHat,hat)<.8&&distance(lastWrist,w)<1.4&&distance(lastTip,tip)<4);
   assert(cake::hit(at({1342,403},p.head),t)&&cake::hit(w,t)&&cake::hit(tip,t));
   assert(!cake::hit({1145,587},t)&&!cake::hit({1209,725},t));
   if(t>.765&&t<.83)assert(hat.x>1340&&hat.x<1343&&p.open>.95&&p.amount==1&&distance(tip,mouth)>10);
   if(t>=1.16&&t<=1.25)assert(distance(mouth,tip)<1.5&&p.amount>0&&p.amount<1);
   if(t>1.51&&t<2.56)assert(!p.amount&&p.eyes>.99&&p.open<.01);
   if(t>3.2&&t<3.43)assert(distance(tip,{1172,561})<1&&p.gaze>.98);
   if(t>=loaded)assert(p.amount==1&&distance(w,wrist)<.001&&distance(mouth,lips)<.001);
   const double cue=selectionCue(Dining,false,t);
   assert(collecting(t)||cue<=1.8);
   const Pose lock(cue);
   assert(distance(tip,at(morsel,lock.fork))<.001&&distance(hat,at({1350,366},lock.head))<.001);
   assert(fabs(p.eyes-lock.eyes)<.001&&fabs(p.amount-lock.amount)<.001);
   lastWrist=w;lastHat=hat;lastTip=tip;
 }
 assert(Pose(1.63).chew>Pose(2.04).chew&&Pose(2.04).chew>Pose(2.44).chew);
 assert(Pose(1.84).chew<.01&&Pose(2.25).chew<.01);
 puts("Cake: approach, bite, eyes, chewing, wrist, plate, contacts and seamless handoff passed");
}
static void checkClock(){
 using garden::Daypart;
 assert([garden::periodName(Daypart::Morning) isEqualToString:@"早晨"]);
 auto clock=[[NSCalendar alloc]initWithCalendarIdentifier:NSCalendarIdentifierGregorian];
 clock.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];
 auto start=[clock dateWithEra:1 year:2026 month:6 day:1 hour:0 minute:0 second:0 nanosecond:0];
 // Sample both sides of every boundary, including midnight. No global
 // replacement of the user's clock, locale or default time zone.
 for(int minute=0;minute<=24*60;minute++){
   auto date=[start dateByAddingTimeInterval:minute*60.];
   auto part=minute<300?Daypart::Night:minute<720?Daypart::Morning:
     minute<1020?Daypart::Afternoon:minute<1200?Daypart::Evening:Daypart::Night;
   assert(garden::daypart(date,clock)==part);
   assert(garden::daypart([date dateByAddingTimeInterval:59],clock)==part);
 }
 auto noon=[start dateByAddingTimeInterval:12*3600];
 for(int offset:{-8,-5,0,5,8}){
   clock.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:offset*3600];
   auto part=offset==-5?Daypart::Morning:offset==0?Daypart::Afternoon:
             offset==5?Daypart::Evening:Daypart::Night;
   assert(garden::daypart(noon,clock)==part);
 }
 // Ensure the alarm goes to a boundary, never midnight or the same second.
 clock.timeZone=[NSTimeZone timeZoneForSecondsFromGMT:0];
 for(int hour=0;hour<24;++hour){
   auto date=[start dateByAddingTimeInterval:3600*hour];
   int next=hour<5?5:hour<12?12:hour<17?17:hour<20?20:29;
   auto expected=[start dateByAddingTimeInterval:3600*next];
   for(double offset:{0.,3599.}){
     auto alarm=garden::nextDaypart([date dateByAddingTimeInterval:offset],clock);
     assert([alarm isEqualToDate:expected]);
   }
 }
 clock.timeZone=[NSTimeZone timeZoneWithName:@"America/New_York"];
 for(int month:{3,10}){
   auto evening=[clock dateWithEra:1 year:2026 month:month day:month==3?7:31 hour:20 minute:0 second:0 nanosecond:0];
   auto dawn=garden::nextDaypart(evening,clock);
   assert([dawn timeIntervalSinceDate:evening]==(month==3?8:10)*3600);
   assert(garden::daypart(dawn,clock)==Daypart::Morning);
 }
 puts("Four local periods, midnight, five time zones and both DST transitions passed");
}

static void checkPaintGuide(){
 using namespace garden::light;
 using garden::walk::lighting::entrance;
 using garden::walk::lighting::treadLight;
 using garden::Daypart;
 // White space outside a character has zero coverage. A partially
 // covered edge should receive the same exposure as the opaque centre.
 uint8_t cutout[5*5*4]={};
 for(int y=0;y<5;y++)for(int x=1;x<5;x++){
   auto p=cutout+4*(5*y+x);
   p[0]=p[1]=p[2]=x==1?90:180;
   p[3]=x==1?128:255;
 }
 const PaintGuide smooth(cutout,5,5,true);
 assert(smooth.visibility(1,2,{90,90,90},128.f/255)>.99f);
 assert(smooth.visibility(4,4,{180,180,180})>.99f);
 auto ink=cutout+4*(5*2+2);
 ink[0]=ink[1]=ink[2]=25;
 const PaintGuide creased(cutout,5,5,true);
 assert(creased.visibility(2,2,{25,25,25})<.10f);
 assert(creased.visibility(1,2,{90,90,90},128.f/255)>.99f);
 // Landing and two horizontal treads alternate with the three risers.
 for(float y:{634.f,714.f,785.f})assert(treadLight(836,y)>.99f);
 for(float y:{684.f,748.f,825.f})assert(treadLight(836,y)==0);
 assert(treadLight(563,714)==0);
 for(auto time:{Daypart::Evening,Daypart::Night}){
   RGB c{152,141,137};
   auto full=entrance(c,time,586,391,1,true);
   auto half=entrance(c*.5f,time,586,391,.5f,true);
   assert(fabs(2*half.r-full.r)+fabs(2*half.g-full.g)+fabs(2*half.b-full.b)<.01f);
   auto light=Light(time);
   auto lit=light.shade(c,1540,480,1),dark=light.shade(c,1540,480,.04f);
   assert(lit.g>dark.g+5&&lit.r>dark.r+5);
   auto sea=light.shade(c,856,318,1),unchanged=light.shade(c,856,318,0);
   assert(sea.r==unchanged.r&&sea.g==unchanged.g&&sea.b==unchanged.b);
   assert(entrance(c,time,398,353,1,false,15,1).r>
          entrance(c,time,398,353,1,false,15,.04f).r+5);
 }
 puts("Shop and doorway exposure, alpha edges, stair projection and sea isolation passed");
}

static void checkShopLighting(){
 using garden::Daypart;
 using namespace garden::light;
 // Compare a neutral surface under the shelf, wall, reading and piano
 // lights, beside the lantern, on the mat and in the open doorway.
 constexpr RGB neutral{185,185,185};
 constexpr CGPoint indoor[]={{83,410},{536,323},{1211,435},{1540,480},{525,709},{824,813}};
 for(auto time:{Daypart::Evening,Daypart::Night}){
   Light light(time);
   auto sky=light.shade({143,207,254},855,290);
   auto threshold=light.shade(neutral,855,461);
   for(auto p:indoor){
     auto lit=light.shade(neutral,p.x,p.y);
     assert(lit.r>lit.g&&lit.g>lit.b);
     if(time==Daypart::Night)assert(lit.r>threshold.r);
   }
   if(time==Daypart::Night)assert(sky.b>sky.r&&threshold.b>threshold.r);
   else assert(sky.r>sky.b&&threshold.r>threshold.b);
 }
 puts("Warm shop lights and separate sunset / moonlit doorway passed");
}

// Compare the actual picker layers with the same scene rendered without
// the fixture sheet. This catches missing daylight loads as well as missing
// paint calls, even if the underlying illumination is exactly right.
static void checkFixtures(NSString *base,GardenCard *card){
 using garden::Daypart;
 auto bay=gallery::art(base,@"seaside-path.png"),deck=gallery::art(base,@"seaside-porch.png");
 const bool lit=card.daylight==Daypart::Evening||card.daylight==Daypart::Night;
 for(bool empty:{false,true})@autoreleasepool{
   auto source=gallery::art(base,empty?@"seaside-clean.png":@"seaside.png");
   auto bare=garden::light::illuminate(source,card.daylight,nil,bay,deck);
   auto plate=empty?card.clean:card.scene;
   auto actual=[plate CGImageForProposedRect:nullptr context:nil hints:nil];
   auto reference=[bare CGImageForProposedRect:nullptr context:nil hints:nil];
   assert(actual&&reference&&CGImageGetBitsPerPixel(actual)==32);
   auto a=CGDataProviderCopyData(CGImageGetDataProvider(actual));
   auto b=CGDataProviderCopyData(CGImageGetDataProvider(reference));
   const auto stride=CGImageGetBytesPerRow(actual);
   assert(a&&b&&stride==CGImageGetBytesPerRow(reference)&&CFDataGetLength(a)==CFDataGetLength(b));
   auto changed=[&](int x,int y,int width,int height){
     int n=0;
     for(int row=y;row<y+height;row++)for(int col=x;col<x+width;col++){
       auto offset=row*stride+4*col;
       if(memcmp(CFDataGetBytePtr(a)+offset,CFDataGetBytePtr(b)+offset,3))++n;
     }
     return n;
   };
   assert(changed(523,194,63,66)>500);    // sconce and bracket
   assert(changed(1150,340,14,94)>240);   // reading lamp stem
   assert(changed(1486,354,74,43)>380);   // brass lamp on the piano
   assert((changed(490,587,67,130)>300)==lit); // portable lantern
   assert((changed(484,213,20,30)>200)==lit);  // amber spill beside the sconce
   CFRelease(a);CFRelease(b);
 }
}

static void checkDiningLight(){
 using namespace garden::diningLight;
 using garden::walk::lighting::dining;
 using garden::walk::lighting::entrance;
 using garden::Daypart;
 const Surface milk{{-1.68,3.02,top}},lulu{{.48,3.02,top}},middle{{-.6,3.02,top}};
 assert(surface(943,556).table>.98f&&surface(875,865).table==0);
 assert(tableShade({-.6f,3.02f,0},lamps[1].position)>.95f);
 assert(tableShade({-.6f,4.9f,0},lamps[1].position)==0);
 assert(incident(milk,Island).r>incident(lulu,Island).r*2);
 assert(incident(lulu,Side).r>incident(milk,Side).r*2);
 assert(incident(middle,Passage).r>incident(middle,Sofa).r*4);
 assert(incident({{-1.82,5.12,.78}},Sofa).r>incident(middle,Sofa).r*2);
 assert(incident(surface(151,620),Sofa).r>3*incident(surface(151,770),Sofa).r);
 assert(incident(surface(835,557),All).r<.2f*incident(surface(882,557),All).r);
 // A tiny depth change where Lulu overlaps the table must not make the
 // tabletop cast a full shadow on itself.
 Surface edge=middle;edge.p.z-=.0001f;
 assert(incident(edge,All).r>.999f*incident(middle,All).r);
 assert(incident(surface(1226,615),All).r>.9f*incident(surface(1224,615),All).r);
 auto same=[](RGB a,RGB b){return a.r==b.r&&a.g==b.g&&a.b==b.b;};
 RGB c{176,155,126};
 for(auto time:{Daypart::Evening,Daypart::Night}){
   assert(same(fill({0,0,0},time,middle,All),{0,0,0}));
   assert(same(fill({255,255,255},time,middle,All),{255,255,255}));
   for(CGPoint p:{CGPoint{551,418},CGPoint{1327,461},CGPoint{821,586},CGPoint{954,551}}){
     auto was=dining(c,time,p.x,p.y,0);
     auto now=dining(c,time,p.x,p.y);
     assert(now.r>was.r&&now.g>was.g);
   }
   // The outdoor light and the characters on the porch are separate.
   assert(same(dining(c,time,1157,276),dining(c,time,1157,276,0)));
   assert(same(entrance(c,time,585,386,1,true),entrance(c,time,585,386,1,true,0)));
   assert(same(entrance(c,time,857,404,1,false),entrance(c,time,857,404,1,false,0)));
   assert(entrance(c,time,821,437,1,false).r>entrance(c,time,821,437,1,false,0).r);
 }
 puts("v7 dining lighting, table occlusion, near and distant windows and seating passed");
}

// Measure the actual composited illustration against the same shot with
// only the original pendant, cooker lights and daylight. Reject either
// a broad veil or a fix that simply disables the extra sources.
static void checkDiningClarity(NSString *folder,NSImage *scene,garden::Daypart time){
 using namespace garden::walk;
 auto unfilled=lightRoom(gallery::art(folder,@"teatime.png"),Dining,time,false,nil,0);
 auto a=[unfilled CGImageForProposedRect:nullptr context:nil hints:nil];
 auto b=[scene CGImageForProposedRect:nullptr context:nil hints:nil];
 assert(a&&b&&CGImageGetWidth(a)==canvas&&CGImageGetHeight(a)==garden::height);
 assert(CGImageGetWidth(a)==CGImageGetWidth(b)&&CGImageGetHeight(a)==CGImageGetHeight(b));
 auto before=CGDataProviderCopyData(CGImageGetDataProvider(a));
 auto after=CGDataProviderCopyData(CGImageGetDataProvider(b));
 const size_t stride=CGImageGetBytesPerRow(a);
 assert(before&&after&&stride==CGImageGetBytesPerRow(b)&&CGImageGetBitsPerPixel(b)==32);
 auto yAt=[](const UInt8 *p){return (.2126*p[0]+.7152*p[1]+.0722*p[2]);};
 auto region=[&](int x,int y,int width,int height,bool tabletop){
   double u=0,v=0,uu=0,vv=0,n=width*height;
   int lifted=0;
   for(int j=y;j<y+height;j++)for(int i=x;i<x+width;i++){
     size_t at=j*stride+4*i;
     double p=yAt(CFDataGetBytePtr(before)+at),q=yAt(CFDataGetBytePtr(after)+at);
     u+=p;v+=q;uu+=p*p;vv+=q*q;
     lifted+=(q-p>=4);
   }
   double initial=sqrt(n*uu/(u*u)-1),lit=sqrt(n*vv/(v*v)-1);
   assert(lit>=initial*.97);
   if(tabletop)assert((v-u)/n>2);
   else assert(lifted<n*.45);
 };
 region(0,0,canvas,garden::height,false);
 region(560,501,665,157,true);
 CFRelease(before);CFRelease(after);
}

static void checkRoomLighting(){
 using namespace garden::walk::lighting;
 using garden::Daypart;
 constexpr RGB grey{185,185,185},sky{187,223,242};
 for(auto p:{Daypart::Evening,Daypart::Night}){
   auto window=dining(sky,p,1150,286);
   auto distant=entrance(sky,p,814,369,1,false);
   assert((window.b>window.r)==(p==Daypart::Night)&&(distant.b>distant.r)==(window.b>window.r));
   for(auto c:{dining(grey,p,287,393),dining(grey,p,917,564),dining(grey,p,1330,477),
               entrance(grey,p,398,343,1,false),entrance(grey,p,586,391,1,true)})
     assert(c.r>c.g&&c.g>c.b);
 }
 auto night=Daypart::Night;
 auto step=entrance(grey,night,836,718,1,false),path=entrance(grey,night,836,903,1,false);
 assert(step.r>path.r+40&&step.r>step.b&&path.b>path.r);
 assert(!pane(1338,422)&&!pane(988,299)&&pane(1150,292));
 auto am=Daypart::Morning;
 assert(dining(grey,am,72,785).b>grey.b+20&&entrance(grey,am,1570,498,1,false).b>grey.b+20);
 puts("Door and dining room daylight, tree canopy, warm lamps and shadowed steps passed");
}

// Simulate a clock advance without touching the computer's time or zone.
// Use future dates so the actual main run loop cannot expire these alarms.
static void checkLiveTime(NSDictionary *index,NSString *base){
 using namespace garden::walk;
 auto panel=[[CharacterPicker alloc]initWithIndex:index folder:base active:nil room:NSMakeSize(1200,800)];
 auto page=(GalleryPage*)panel.contentView;
 auto tea=(GardenCard*)panel.cards[0],lulu=panel.pianist;
 assert(panel.clockTimer.valid&&page.daylight==garden::localDaypart());
 [panel selectIndex:1];
 auto calendar=NSCalendar.autoupdatingCurrentCalendar;
 auto nextWeek=[NSDate dateWithTimeIntervalSinceNow:7*86400];
 auto date=[&](int h){return [calendar dateBySettingHour:h minute:0 second:0 ofDate:nextWeek options:0];};
 auto wait=[&](garden::Daypart expected){
   auto limit=[NSDate dateWithTimeIntervalSinceNow:6];
   while(page.daylight!=expected&&limit.timeIntervalSinceNow>0)
     [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
   assert(page.daylight==expected&&panel.clockTimer.valid);
 };
 for(int hour:{5,12,17,20,0}){
   auto place=!panel.rail||hour==17?Shop:hour==12||hour==20?Dining:Entrance;
   [panel visit:place animated:NO];
   [panel gardenCard:tea hovered:YES];
   double start=lulu.started;
   auto title=panel.confirm.title;
   auto previous=panel.clockTimer;
   auto before=page.scene;
   auto old=page.daylight;
   auto now=date(hour);
   auto part=garden::daypart(now,calendar);
   [panel syncDaylightAt:now];
   wait(part);
   assert(!previous.valid&&[panel.clockTimer.fireDate isEqualToDate:garden::nextDaypart(now,calendar)]);
   assert((page.scene==before)==(part==old));
   assert(page.place==place&&[page.accessibilityLabel containsString:garden::periodName(part)]);
   assert(page.scene==(place==Shop?tea.scene:place==Entrance?panel.entrance:panel.dining));
   assert(tea.daylight==part&&lulu.daylight==part&&lulu.clean==tea.clean&&lulu.scene==tea.scene);
   assert(tea.walkArt==lulu.walkArt&&tea.walkArt==(place==Shop?nil:place==Entrance?panel.flowers:panel.dining));
   assert(panel.selected==1&&lulu.chosen&&tea.hovered&&lulu.started==start);
   assert(panel.confirm.enabled&&[panel.confirm.title isEqual:title]);
 }
 // A second change supersedes the first while the render is in flight.
 [panel syncDaylightAt:date(12)];
 [panel syncDaylightAt:date(5)];
 wait(garden::Daypart::Morning);
 NSTimer *alarm=panel.clockTimer;
 [alarm fire];
 wait(garden::localDaypart());
 assert(alarm!=panel.clockTimer&&!alarm.valid);
 for(NSString *event in @[NSSystemClockDidChangeNotification,NSSystemTimeZoneDidChangeNotification,NSWorkspaceDidWakeNotification]){
   NSTimer *previous=panel.clockTimer;
   auto center=[event isEqual:NSWorkspaceDidWakeNotification]?NSWorkspace.sharedWorkspace.notificationCenter:NSNotificationCenter.defaultCenter;
   [center postNotificationName:event object:nil];
   assert(!previous.valid&&panel.clockTimer.valid);
 }
 auto last=panel.clockTimer;
 [panel close];assert(!last.valid&&!panel.clockTimer&&!panel.clockFolder);
 puts("Open picker follows local time without losing camera, lock, hover or gesture phase");
}

static void checkScene(){
 using namespace garden::piano;
 for(int i=0;i<whites;++i){
   // On the last key only the lip is visible in front of the end block.
   assert(keyAt(rail(i+.5,i==whites-1?.06:.24))==ivory(i));
   if(hasBlack(i))assert(keyAt(rail(i+1,.70,-4))==ivory(i)+1);
 }
 // The left-hand fingering changes between bars. Check the actual pad
 // against its white key before the descent, during travel and until lift.
 const int bass[4][2]={{2,4},{2,3},{1,3},{2,4}};
 const double leftDepth[]={.34,.38,.40,.347,.12},rightDepth[]={.315,.36,.078};
 for(int i=0;i<notes;i++){
   Note n(i);
   bool right=n.voice>=2;
   int finger=right?(n.voice-2)*2:bass[i/16][n.voice];
   double index=whiteIndex(n.pitch)+.5;
   double depth=right?rightDepth[n.voice-2]:leftDepth[finger];
   auto key=rail(index,depth);
   assert(keyAt(key)==n.pitch);
   Hand prep(Frame(n.onset-.08),right);
   assert(fabs(prep.tip[finger].x-key.x)<.01);
   if(right)assert(prep.tip[finger].y+4.65<key.y-.5);
   for(double offset:{.045,n.length-.025})assert(Frame(n.onset+offset).key[n.pitch]>.99);
   for(double offset=-.025;offset<=n.length+.043;offset+=1./120){
     Frame f(n.onset+offset);
     Hand h(f,right);
     auto tip=h.tip[finger];
     auto pad=rail(index,depth,5*f.key[n.pitch]);
     assert(hypot(tip.x-pad.x,tip.y+4.65-pad.y)<.01);
     assert(h.covers(tip));
   }
   assert(Frame(n.onset+n.length+.05).key[n.pitch]<.01||!right);
 }
 auto distance=[](CGPoint a,CGPoint b){return hypot(a.x-b.x,a.y-b.y);};
 for(bool right:{false,true}){
   Hand start(Frame(0),right),last=start;
   for(int j=1;j<=period*60;j++){
     Hand h(Frame(j/60.),right);
     assert(distance(h.wrist,last.wrist)<1.6);
     for(int k=0;k<5;k++){
       assert(distance(h.tip[k],last.tip[k])<4.);
       assert(distance(h.root[k],last.root[k])<2.5);
       if(k)assert(h.tip[k].y>h.tip[k-1].y+(right?5.:1.));
       if(right&&(k==1||k==3))assert(!h.strike[k]);
     }
     last=h;
   }
   assert(distance(last.wrist,start.wrist)<.001);
   for(int k=0;k<5;k++)assert(distance(last.tip[k],start.tip[k])<.001);
 }
 for(double t:{0.,period}){
   Frame f(t);
   for(double v:f.key)assert(!v);
 }
 for(int frame=0;frame<period*30;frame++){
   const garden::Duet both(frame/30.);
   auto &h=both.near;
   const auto upper=h.sleeve(true),lower=h.sleeve();
   CGPoint elbow={258,561},shoulder={226,471};
   auto a=CGPointApplyAffineTransform(elbow,upper),b=CGPointApplyAffineTransform(elbow,lower);
   auto s=CGPointApplyAffineTransform(shoulder,upper),w=CGPointApplyAffineTransform({425,551},lower);
   assert(hypot(a.x-b.x,a.y-b.y)<.001&&hypot(s.x-shoulder.x,s.y-shoulder.y)<.001);
   assert(hypot(w.x-h.wrist.x,w.y-h.wrist.y)<.001);
 }
 // Locking a moving can preserves tilt to within its small wrist sway.
 for(int i=0;i<round(garden::cycle*60);i++){
   double t=i/60.,cue=garden::walk::selectionCue(garden::walk::Shop,true,t);
   assert(cue>=0&&cue<=.88&&fabs(garden::pour(t)-garden::pour(cue))<.101);
   double tilt=garden::ease(.02,.88,t)*garden::ease(3.85,2.89,t)*(.95+.05*sin(4.9*t));
   assert(fabs(garden::pour(t)-tilt)<1e-10);
   using namespace garden::walk;
   for(auto place:{Entrance,Dining})for(bool tea:{true,false}){
     if(place==Dining&&!tea)continue; // Non-reversible bite covered by checkCake.
     auto lift=place==Entrance?(tea?bouquet:camera):teacup;
     double start=selectionCue(place,tea,t);
     assert(start>=0&&start<=lift.held&&fabs(lift.at(t)-lift.at(start))<1e-10);
     double old=garden::ease(lift.from,lift.held,t)*garden::ease(lift.rest,lift.release,t);
     assert(fabs(lift.at(t)-old)<1e-10);
   }
 }
 for(double born:{.55,1.2,2.,3.24,3.75}){
   garden::Water w(born);
   CGPoint start=CGPointApplyAffineTransform({484,612},garden::wateringCan(born));
   assert(CGPointEqualToPoint(w.at(0),start));
   assert(w.flight>0&&w.flight<.35);
   auto end=w.at(w.flight);
   assert(end.y>=694&&end.y<=738&&end.x>start.x);
 }
 puts("Key projection, 64 prepared strokes, sustained contacts, 780 frames of both hands, 390 arm poses and water trajectories passed");
}

// Exercise the exact layer used in a live window without touching the
// system clock. Nothing outside the doorway should move with the breeze.
static void checkBay(GalleryPage *page){
 assert(page.cutouts.count==4&&!page.seaTimer);
 constexpr int w=835,h=471;
 auto frame=[&](double t){
   auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
     bytesPerRow:4*w bitsPerPixel:32];
   auto gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
   auto c=gc.CGContext;
   CGContextTranslateCTM(c,0,h);CGContextScaleCTM(c,1,-1);
   [NSGraphicsContext saveGraphicsState];
   NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
   page.seaTime=t;
   [page drawShop:NSMakeRect(0,0,w,h)];
   [NSGraphicsContext restoreGraphicsState];
   return rep;
 };
 auto first=frame(0),second=frame(1.6);
 int moving=0;
 for(int i=0;i<w*h;i++)if(memcmp(first.bitmapData+4*i,second.bitmapData+4*i,4)){
   assert(i%w>=337&&i%w<528&&i/w>=92&&i/w<224);
   moving++;
 }
 assert(moving>40);
 page.seaTime=0;
}

// Send ordinary window-local moves without repositioning the user's cursor.
static void movePointer(CharacterPicker *panel,NSPoint pt){
 [panel sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved
     location:[panel.contentView convertPoint:pt toView:nil] modifierFlags:0
     timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber
     context:nil eventNumber:1 clickCount:0 pressure:0]];
}

// Render the real AppKit controls, even when no desktop pet is running.
static void snapshot(NSView *page,NSString *file){
 const auto rect=page.bounds;
 NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:rect.size.width*2
     pixelsHigh:rect.size.height*2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
     colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
 rep.size=rect.size;
 [page layoutSubtreeIfNeeded];
 [page displayRectIgnoringOpacity:rect inContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
 assert([[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]writeToFile:file atomically:YES]);
}
// The camera sees an open shop. The pair enter the landing after the leaves
// are secured. The wider five-person study keeps its outer two marks free of
// the entire swing. Check both, including the intermediate positions.
static void checkDoorSwing(){
 using namespace garden::walk::porch;
 constexpr double radius=.32,trim=.035;
 assert(halfGate==1.40&&fabs(latch(0).x)<1e-10&&latch(0).y==gateY);
 const auto end=latch(openAngle());
 assert(end.y+trim<17.10&&fabs(end.x-2.10)<1e-9&&fabs(end.y-16.8124355653)<1e-9);
 double openGap=10.,outerGap=10.,sweptGap=10.,lamp=10.,pots=10.;
 for(double sign:{-1.,1.}){
   double yd=actorY-gateY;
   assert(yd>radius&&yd+radius<1.50&&actorX-radius>.72+.083);
   for(double door:{-1.,1.})for(int j=0;j<=720;j++){
     const auto edge=latch(openAngle()*j/720.);
     double dx=door*(edge.x-halfGate),dy=edge.y-gateY;
     assert(fabs(hypot(dx,dy)-1.4)<1e-10);
     auto clearance=[&](double x,double y,double r){
       double xx=x-door*halfGate;
       double a=std::clamp((xx*dx+y*dy)/(halfGate*halfGate),0.,1.);
       return hypot(xx-a*dx,y-a*dy)-r-trim;
     };
     assert(clearance(sign*.72,1.48,.12)>.07);
     pots=std::min(pots,clearance(sign*2.12,.40,.34));
     lamp=std::min(lamp,clearance(sign*1.83,.22,.119));
     double gap=clearance(sign*actorX,yd,radius);
     if(j==720)openGap=std::min(openGap,gap);
     sweptGap=std::min(sweptGap,gap);
     outerGap=std::min(outerGap,clearance(sign*2.64,yd,radius));
   }
 }
 assert(openGap>.35&&outerGap>.20&&sweptGap<0);
 assert(pots>.048&&lamp>.108);
 printf("120 degree sweep: %.1f cm to flowers, %.1f cm to lights.\n",pots*100.,lamp*100.);
 printf("Closed 2 x 1.40 m, held-open clearance %.1f cm. Clear the pair before closing. Outer marks %.1f cm clear throughout.\n",openGap*100.,outerGap*100.);
}
// Inspect the very first frame before navigating, for both first-run and
// returning users. No scene change, piano or pet may start on its own.
static void checkOpening(CharacterPicker *panel){
 using namespace garden::walk;
 auto page=(GalleryPage*)panel.contentView;
 assert(panel.selected==-1&&!panel.confirm.enabled&&!panel.pulse&&!panel.camera&&!panel.travel&&!panel.previewSound);
 assert(page.actionsStart==NSMinX(panel.confirm.frame)-(panel.initial?0:80));
 for(NSView *view in page.subviews)if([view isKindOfClass:NSButton.class])
   assert(![[(NSButton*)view accessibilityLabel] containsString:@"听露露弹琴"]);
 if(!panel.rail){
   assert(page.place==Shop&&page.scene==panel.pianist.scene&&!panel.previewSound);
   return;
 }
 assert(page.place==Entrance&&page.scene==panel.entrance&&page.scene.valid);
 assert(!page.seaTimer&&!panel.previewSound&&!panel.steps.hidden&&!panel.threshold.hidden);
 assert(panel.steps.tag==Shop&&panel.threshold.tag==Shop&&panel.nearDoor.hidden&&panel.cards.count==2);
 assert([page.accessibilityLabel containsString:name(Entrance)]);
 CGFloat end=0;
 for(auto place:{Entrance,Shop,Dining}){
   WalkStop *stop=(WalkStop*)panel.rail.subviews[place];
   assert(stop.tag==place&&NSMinX(stop.frame)>=end&&[stop.title isEqual:name(place)]);
   end=NSMaxX(stop.frame);
   assert(stop.current==(stop.tag==Entrance)&&[stop.accessibilityValue boolValue]==stop.current);
 }
 for(GardenCard *tile in panel.cards){
   assert(tile.place==Entrance&&tile.walkArt==panel.flowers&&tile.walkArt.valid);
   assert(!tile.chosen&&!tile.previewing&&!tile.elapsed&&!tile.traveling);
   assert([tile.accessibilityLabel containsString:activity(Entrance,tile.tea)]);
   auto pt=NSMakePoint(deckX(tile.tea)*NSWidth(page.bounds)/canvas,380*NSMaxY(tile.frame)/garden::height);
   assert([page hitTest:[page convertPoint:pt toView:page.superview]]==tile);
 }
}
// Exercise actual panel hit testing, including marker expansion and dismissal.
static void checkMarkers(CharacterPicker *panel){
 using namespace garden::walk;
 auto page=(GalleryPage*)panel.contentView;
 auto place=page.place;
 auto selected=panel.selected;
 NSRect stage=page.bounds;stage.size.height-=garden::footer;
 assert(panel.threshold.hidden==(place==Dining)&&panel.nearDoor.hidden==(place==Entrance));
 assert(panel.steps.hidden==(place!=Entrance));
 for(WalkMarker *sign in @[panel.threshold,panel.nearDoor]){
   if(sign.hidden)continue;
   Place dest=place==Shop?(sign.behind?Dining:Entrance):Shop;
   NSRect box=sign.frame;
   assert(sign.tag==dest&&[sign.accessibilityLabel containsString:name(dest)]);
   assert(NSContainsRect(stage,box)&&!NSIntersectsRect(panel.rail.frame,box));
   if(!panel.steps.hidden)assert(!NSIntersectsRect(box,panel.steps.frame));
   for(GardenCard *figure in panel.cards){
     assert(!NSIntersectsRect(box,[figure convertRect:NSInsetRect(figure.nameRect,-3,-3) toView:page]));
   }
   for(CGFloat dx:{0.,-43.,43.}){
     NSPoint p=NSMakePoint(NSMidX(box)+dx,NSMidY(box));
     movePointer(panel,p);
     assert([page hitTest:[page convertPoint:p toView:page.superview]]==sign);
     assert(sign.hovered&&NSEqualRects(sign.frame,box)&&!panel.travel);
     for(GardenCard *tile in panel.cards)assert(!tile.hovered);
   }
   movePointer(panel,NSMakePoint(NSMidX(stage),NSHeight(stage)*.36));
   assert(!sign.hovered&&page.place==place&&selected==panel.selected);
 }
}
static void checkWalk(CharacterPicker *panel,NSString *shots){
 using namespace garden::walk;
 auto page=(GalleryPage*)panel.contentView;
 auto tea=(GardenCard*)panel.cards[0],lulu=panel.pianist;
 checkOpening(panel);
 assert(panel.rail.subviews.count==3);
 checkMarkers(panel);
 [panel visit:Shop animated:NO];
 checkMarkers(panel);
 auto at=[&](CGFloat x,CGFloat y){return NSMakePoint(x*NSWidth(page.bounds)/canvas,y*NSMaxY(tea.frame)/garden::height);};
 auto hit=[&](CGFloat x,CGFloat y){return [page hitTest:[page convertPoint:at(x,y) toView:page.superview]];};
 auto save=[&](NSString *suffix){
   if(!shots)return;
   NSString *f=[NSString stringWithFormat:@"%@-%@%@.png",name(page.place),garden::periodName(page.daylight),suffix];
   snapshot(page,[shots stringByAppendingPathComponent:f]);
 };
 // A pass through the doorway must not commit, even if a key was illuminated.
 lulu.litKey=69;lulu.struck=69;lulu.pressure=1;
 assert(hit(864,510)==panel.threshold&&panel.threshold.tag==Entrance);
 [panel.threshold performClick:nil];
 assert(page.place==Entrance&&!page.seaTimer&&!lulu.struck&&!lulu.litKey&&!lulu.pressure);
 if(panel.travel){
   panel.travel.phase=.16;assert(panel.camera.valid);save(@"转身");
   [panel endTravel];
 }
 assert(!panel.previewSound&&![lulu pitchAt:at(1556,566)]&&panel.selected==-1&&!panel.confirm.enabled);

 // The v7 view looks down the three rises. Gestures and soles belong to the
 // cards. The door piers, mat, planter and handrails must stay inert.
 assert(hit(586,373)==tea&&hit(628,417)==tea&&hit(584,630)==tea);
 assert(hit(1095,389)==lulu&&hit(1049,415)==lulu&&hit(1085,631)==lulu);
 assert(hit(46,487)==page&&hit(398,343)==page&&hit(1274,343)==page&&hit(1629,526)==page);
 assert(hit(447,461)==page&&hit(1226,465)==page&&hit(896,554)==page&&hit(516,812)==page&&hit(1126,795)==page);
 assert(hit(835,519)==page&&hit(854,506)==page&&hit(849,581)==panel.threshold);
 // No hidden shortcut through the rug or the distant dining table.
 assert(hit(704,466)==page&&hit(817,439)==page&&hit(836,595)==panel.threshold);
 assert(!panel.steps.hidden&&hit(832,689)==panel.steps&&hit(833,735)==panel.steps);
 assert(hit(662,685)==page&&hit(662,819)==panel.steps&&hit(836,875)==page);
 // The five-person concept never creates new cards or invisible targets.
 assert(panel.cards.count==2&&hit(553,870)==page&&hit(1111,866)==page);
 assert(hit(409,898)==page&&hit(1271,907)==page&&hit(878,364)==page);
 assert(hit(286,373)==page&&hit(1348,415)==page);
 if(shots&&page.daylight==garden::Daypart::Afternoon){
   tea.hidden=lulu.hidden=YES;save(@"空景");tea.hidden=lulu.hidden=NO;
 }
 save(@"");
 movePointer(panel,at(586,373));assert(tea.hovered&&!lulu.hovered);
 [tea performClick:nil];assert(panel.selected==0&&tea.chosen&&!lulu.chosen&&panel.confirm.enabled);
 movePointer(panel,at(1049,415));assert(tea.chosen&&lulu.hovered);
 tea.elapsed=1.18;lulu.elapsed=1.31;save(@"理花拍照");
 for(bool left:{true,false}){
   const auto pose=Gesture(Entrance,left,left?tea.elapsed:lulu.elapsed);
   CGPoint contact=CGPointApplyAffineTransform(left?CGPoint{510,450}:CGPoint{880,402},pose.reach);
   contact=CGPointApplyAffineTransform(contact,standing(left));
   assert(hit(contact.x,contact.y)==(left?tea:lulu));
 }
 movePointer(panel,at(832,735));assert(panel.steps.hovered&&panel.threshold.hovered);
 movePointer(panel,at(662,685));assert(!panel.steps.hovered&&!panel.threshold.hovered);
 BOOL stairs=page.daylight==garden::Daypart::Afternoon;
 auto entry=stairs?hit(833,735):hit(836,595);
 [(NSButton*)entry performClick:nil];
 assert(page.place==Shop&&panel.selected==0&&tea.chosen&&!lulu.hovered);
 if(panel.travel){
   assert(panel.travel.inward&&!panel.travel.turn);
   // A second click while the camera is moving must not open the next door.
   [panel walkTo:panel.nearDoor];assert(page.place==Shop);
 }
 if(panel.travel){
   // A zooming scene must never obscure the footer, even at peak zoom.
   auto footer=[&](){
     auto w=NSWidth(page.bounds),h=NSHeight(page.bounds);
     auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
       bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
       bytesPerRow:4*w bitsPerPixel:32];
     [page displayRectIgnoringOpacity:page.bounds inContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
     return [NSData dataWithBytes:rep.bitmapData+int(4*w*(h-garden::footer+1)) length:4*w*(garden::footer-1)];
   };
   panel.travel.phase=.5;auto mid=footer();
   panel.travel.phase=.82;save(@"进门");[panel endTravel];
   assert([mid isEqual:footer()]);
 }
 assert(!panel.previewSound&&page.scene==tea.scene);
 checkMarkers(panel);
 auto nearPoint=NSMakePoint(NSMidX(panel.nearDoor.frame),NSMidY(panel.nearDoor.frame));
 movePointer(panel,nearPoint);
 assert(panel.nearDoor.hovered&&!panel.threshold.hovered);
 [panel.nearDoor performClick:nil];
 if(panel.travel){assert(panel.travel.turn&&panel.travel.inward);[panel endTravel];}
 assert(page.place==Dining&&panel.selected==0&&tea.chosen&&!lulu.hovered&&!lulu.chosen);
 checkMarkers(panel);
 assert(!panel.previewSound&&panel.threshold.hidden&&panel.steps.hidden&&page.scene==lulu.walkArt);
 assert(hit(541,434)==tea&&hit(610,479)==tea&&hit(625,748)==tea);
 assert(hit(1325,465)==lulu&&hit(1263,522)==lulu&&hit(1162,696)==lulu&&hit(1144,807)==lulu);
 assert(hit(1209,725)==page&&hit(1250,804)==page&&hit(1145,587)==page&&hit(825,540)==page);
 save(@"");
 movePointer(panel,at(1338,472));assert(lulu.hovered&&!lulu.chosen&&tea.chosen);
 lulu.elapsed=1.18;tea.elapsed=1.64;save(@"下午茶");
 [lulu performClick:nil];assert(panel.selected==1&&lulu.chosen&&!tea.chosen);
 movePointer(panel,at(850,532));assert(!lulu.hovered&&lulu.chosen);
 save(@"选露露");
 [panel.nearDoor performClick:nil];
 assert(page.place==Shop&&lulu.chosen);
 if(panel.travel){assert(panel.travel.turn&&!panel.travel.inward);[panel endTravel];}
 [panel.threshold performClick:nil];
 assert(page.place==Entrance&&lulu.chosen&&lulu.traveling==!!panel.travel);
 [panel endTravel];
 // The rail retains direct jumps between non-adjacent stops.
 [panel.rail.subviews[Dining] performClick:nil];
 assert(page.place==Dining&&lulu.chosen);
 [panel.rail.subviews[Entrance] performClick:nil];
 assert(page.place==Entrance&&lulu.chosen&&lulu.traveling==!!panel.travel);
 [panel.rail.subviews[Shop] performClick:nil];
 [panel endTravel];
 assert(page.place==Shop&&!panel.camera&&!panel.previewSound&&panel.steps.hidden&&page.scene==tea.scene);
 assert(panel.selected==1&&lulu.chosen&&!lulu.traveling&&!tea.traveling);
 for(auto expected:{Dining,Dining,Shop,Entrance,Entrance,Shop}){
   int key=(expected==Dining||(expected==Shop&&page.place==Entrance))?124:123;
   assert([panel performKeyEquivalent:[NSEvent keyEventWithType:NSEventTypeKeyDown
      location:NSZeroPoint modifierFlags:NSEventModifierFlagOption timestamp:0
      windowNumber:panel.windowNumber context:nil characters:@"" charactersIgnoringModifiers:@""
      isARepeat:NO keyCode:key]]);
   [panel endTravel];
   assert(page.place==expected&&panel.selected==1&&lulu.chosen);
 }
}
int main(int argc,char **argv){
 @autoreleasepool{
  [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
  checkTea();checkCake();checkClock();checkDoorSwing();checkPaintGuide();checkShopLighting();checkRoomLighting();checkDiningLight();checkScene();
  using namespace gallery;
  NSString *base=argc>1?[NSString stringWithUTF8String:argv[1]]:@"Characters";
  NSDictionary *index=catalog(base);assert(index);
  checkLiveTime(index,base);
  auto porch=art(base,@"seaside-porch.png");
  auto timber=[porch CGImageForProposedRect:nullptr context:nil hints:nil];
  assert(timber&&CGImageGetWidth(timber)==1374&&CGImageGetHeight(timber)==1145);
  auto fixtures=art(base,@"seaside-lamps.png");
  auto sheet=[fixtures CGImageForProposedRect:nullptr context:nil hints:nil];
  assert(garden::light::lamps::valid(sheet));
  assert(CGImageGetAlphaInfo(sheet)!=kCGImageAlphaNone);
  assert(firstRun(@{},@{},false)&&!firstRun(@{@"clickThrough":@NO},@{},false));
  assert(!firstRun(@{},@{@"flower.welcome.v2":@YES},false)&&!firstRun(@{},@{},true));
  assert(!firstRun(@{selection:@"unknown"},@{},false));
  NSString *a=index[@"defaultCharacter"];
  assert(entry(index[@"characters"],a)&&!entry(index[@"characters"],@"removed"));
  using garden::Daypart;
  const Daypart parts[]={Daypart::Afternoon,Daypart::Evening,Daypart::Night,Daypart::Morning};
  for(int i=0;i<4;i++)@autoreleasepool{
   auto panel=[[CharacterPicker alloc]initWithIndex:index folder:base active:i==0?nil:i==3?index[@"characters"][1][@"id"]:a room:NSMakeSize(1200,800) daylight:parts[i]];
   panel.appearance=[NSAppearance appearanceNamed:i==2?NSAppearanceNameDarkAqua:NSAppearanceNameAqua];
   __block NSInteger count=0;
   panel.applyChoice=^(NSDictionary *row){assert([row[@"id"]isEqual:index[@"characters"][1][@"id"]]);count++;};
   assert(panel.cards.count==[index[@"characters"] count]);
   assert(panel.seaside&&!panel.confirm.enabled&&!panel.pulse&&panel.selected==-1);
   assert(!!panel.rail==!!(art(base,@"entrance.png").valid&&
                            art(base,@"flowers-camera.png").valid&&art(base,@"teatime.png").valid));
   auto tea=(GardenCard*)panel.cards[0],lulu=(GardenCard*)panel.cards[1];
   assert(!tea.chosen&&!lulu.chosen&&tea.elapsed==0&&lulu.elapsed==0);
   [panel accept:nil];assert(count==0);
   auto page=(GalleryPage*)panel.contentView;
   if(panel.rail&&(parts[i]==Daypart::Evening||parts[i]==Daypart::Night))
     checkDiningClarity(base,panel.dining,parts[i]);
   assert(!panel.clockTimer&&!panel.clockFolder);
   assert(page.daylight==parts[i]&&tea.daylight==parts[i]&&lulu.daylight==parts[i]);
   checkOpening(panel);
   auto save=[&](NSString *name){
     if(argc>2)snapshot(page,[[NSString stringWithUTF8String:argv[2]] stringByAppendingPathComponent:name]);
   };
   if(i==0)save(@"初次选择.png");
   if(i==3)save(@"露露陪伴中.png");
   [panel visit:garden::walk::Shop animated:NO];
   assert(page.scene==tea.scene&&page.scene==lulu.scene&&tea.clean==lulu.clean);
   assert(tea.scene.valid&&tea.clean.valid);
   checkFixtures(base,tea);
   checkBay(page);
   auto hit=[&](CGFloat x,CGFloat y){
     NSPoint q=NSMakePoint(x*NSWidth(page.bounds)/1000.,y*(NSHeight(page.bounds)-garden::footer)/563.);
     return [page hitTest:[page convertPoint:q toView:page.superview]];
   };
   assert(hit(162,265)==tea&&hit(173,337)==tea);
   assert(hit(849,286)==lulu&&hit(899,367)==lulu);
   assert(hit(245,239)==page&&hit(383,463)==page&&hit(508,491)==page&&hit(717,296)==page);
   assert(hit(515,257)==page&&hit(515,272)==page&&hit(515,282)==page); // path, steps and landing
   assert(hit(480,348)==page&&hit(950,301)==page&&hit(226,416)==page);
   for(GardenCard *tile in @[tea,lulu]){
     NSPoint label=[tile convertPoint:NSMakePoint(NSMidX(tile.nameRect),NSMidY(tile.nameRect)) toView:page];
     assert([tile hitTest:label]==tile);
   }
   NSString *period=garden::periodName(parts[i]);
   save([NSString stringWithFormat:@"海边花店-%@.png",period]);
   assert(panel.acceptsMouseMovedEvents);
   BOOL reduced=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
   movePointer(panel,{245,239}); // phonograph, inside the rectangular tracking area
   assert(!tea.previewing&&!lulu.previewing&&!panel.pulse);
   movePointer(panel,{162,265});
   assert(tea.hovered&&tea.previewing&&!tea.chosen&&!lulu.previewing);
   assert(panel.selected==-1&&!panel.confirm.enabled&&![tea.accessibilityValue boolValue]);
   [panel accept:nil];assert(count==0);
   tea.elapsed=1.2;
   movePointer(panel,{173,337}); // can
   assert(tea.elapsed==1.2);
   if(i==0)save(@"悬停预览.png");
   movePointer(panel,{226,416}); // flowers, still in the same tracking area
   assert(!tea.previewing&&!tea.elapsed&&!panel.pulse);
   movePointer(panel,{849,286});assert(lulu.hovered&&!tea.hovered&&!panel.confirm.enabled);
   movePointer(panel,{950,301}); // piano
   assert(!lulu.previewing&&!lulu.elapsed&&!panel.pulse);
   auto keyPoint=garden::piano::rail(17,.70,-4);
   movePointer(panel,{(1260+.5*keyPoint.x)*NSWidth(page.bounds)/garden::width,
                      (340+.5*keyPoint.y)*NSMaxY(lulu.frame)/garden::height});
   assert(lulu.litKey==garden::piano::ivory(16)+1&&!lulu.previewing&&!panel.confirm.enabled);
   if(i==0)save(@"琴键试奏.png");
   movePointer(panel,{146,540});assert(tea.hovered&&!tea.chosen);
   tea.elapsed=1.42;
   auto start=tea.started;
   auto pulse=panel.pulse;
   [tea performClick:nil];
   assert(tea.chosen&&!lulu.chosen&&panel.confirm.enabled&&count==0);
   assert(tea.started==start&&tea.elapsed==(reduced?0:1.42)&&panel.pulse==pulse);
   movePointer(panel,{480,348});
   assert(!tea.hovered&&tea.previewing&&tea.chosen&&tea.elapsed==(reduced?0:1.42));
   tea.elapsed=1.42;
   if(i==0)save(@"奶绿浇花.png");
   NSString *title=panel.confirm.title;
   movePointer(panel,{849,286});
   assert(tea.chosen&&lulu.hovered&&lulu.previewing&&!lulu.chosen&&panel.selected==0);
   assert([panel.confirm.title isEqual:title]&&[tea.accessibilityValue boolValue]&&![lulu.accessibilityValue boolValue]);
   lulu.elapsed=1.25;
   if(i==0)save(@"锁定与预览.png");
   save([NSString stringWithFormat:@"双人动作-%@.png",period]);
   assert(page.daylight==parts[i]&&page.scene==tea.scene&&page.scene==lulu.scene);
   movePointer(panel,{717,296});
   assert(!lulu.previewing&&lulu.elapsed==0&&tea.previewing&&panel.selected==0);
   movePointer(panel,{899,367});
   lulu.elapsed=1.25;
   start=lulu.started;
   [lulu performClick:nil];
   assert(lulu.chosen&&!tea.previewing&&tea.elapsed==0&&count==0);
   assert(lulu.elapsed==(reduced?0:1.25)&&lulu.started==start&&!panel.previewSound); // offline panel
   movePointer(panel,{530,415});
   assert(panel.selected==1&&lulu.previewing&&!lulu.hovered);
   lulu.elapsed=1.25;
   if(i==1)save(@"切换桌宠.png");
   if(i==2)save(@"深色模式.png");
   if(i==3){lulu.glasses=YES;save(@"选角眼镜.png");}
   auto key=[&](unsigned short code){
     [panel performKeyEquivalent:[NSEvent keyEventWithType:NSEventTypeKeyDown location:NSZeroPoint
        modifierFlags:0 timestamp:0 windowNumber:panel.windowNumber context:nil characters:@""
        charactersIgnoringModifiers:@"" isARepeat:NO keyCode:code]];
   };
   key(123);assert(panel.selected==0&&lulu.elapsed==0);
   key(124);assert(panel.selected==1&&count==0);
   movePointer(panel,{160,280}); // Enter must commit Lulu even while previewing Nailv.
   assert(tea.hovered&&!tea.chosen&&panel.selected==1&&lulu.chosen);
   if(i==0)key(36);else [panel.confirm performClick:nil];
   assert(count==1);
   if(panel.rail){
     auto fresh=[[CharacterPicker alloc]initWithIndex:index folder:base active:panel.initial?nil:a
         room:NSMakeSize(1200,800) daylight:parts[i]];
     fresh.appearance=panel.appearance;fresh.applyChoice=panel.applyChoice;
     checkWalk(fresh,argc>2?[NSString stringWithUTF8String:argv[2]]:nil);
     [fresh close];
     assert(count==1);
     [panel visit:garden::walk::Dining animated:NO];
     [panel.confirm performClick:nil];assert(count==2);
     [panel visit:garden::walk::Entrance animated:YES];
   }
   [panel close];
   assert(!panel.pulse&&!page.seaTimer&&!panel.camera&&!panel.travel&&!tea.hovered&&!lulu.hovered);
  }
  puts("Fixed lamps in all four periods, evening lantern and glow on both picker layers passed");
  for(CGFloat w:{560.,660.,719.,720.,740.,820.,1000.}){
   auto small=[[CharacterPicker alloc]initWithIndex:index folder:base active:a room:NSMakeSize(w+32,800)];
   assert(((GalleryPage*)small.contentView).daylight==garden::localDaypart());
   assert(NSWidth(small.contentView.bounds)==w);
   checkOpening(small);
   [small visit:garden::walk::Shop animated:NO];
   if(small.rail)checkMarkers(small);
   for(CharacterCard *button in small.cards){
     GardenCard *figure=(GardenCard*)button;
     const auto origin=garden::origin(figure.tea);
     const auto bottom=(origin.y+(figure.tea?567:533))*NSMaxY(figure.frame)/garden::height;
     assert(bottom<NSMinY(figure.frame)+NSMinY(figure.nameRect));
     assert(NSContainsRect(figure.bounds,figure.nameRect));
     movePointer(small,[figure convertPoint:NSMakePoint(NSMidX(figure.nameRect),NSMidY(figure.nameRect)) toView:small.contentView]);
     assert(figure.hovered&&!figure.chosen&&!small.confirm.enabled);
     movePointer(small,NSMakePoint(w*(figure.tea?.162:.849),NSMaxY(figure.frame)*(figure.tea?.47:.51)));
     assert(figure.previewing);
     movePointer(small,NSMakePoint(w/2,NSHeight(small.contentView.bounds)/2));
     assert(!figure.previewing&&!small.pulse);
   }
   [small selectIndex:1];
   ((GardenCard*)small.cards[1]).elapsed=.93;
   if(w==560&&argc>2)snapshot(small.contentView,[[NSString stringWithUTF8String:argv[2]] stringByAppendingPathComponent:@"小窗口.png"]);
   if(small.rail)for(auto place:{garden::walk::Entrance,garden::walk::Dining}){
     [small visit:place animated:NO];
     assert(NSContainsRect(small.contentView.bounds,small.rail.frame));
     checkMarkers(small);
     for(GardenCard *tile in small.cards){
       assert(NSContainsRect(tile.bounds,tile.nameRect));
       const bool outside=place==garden::walk::Entrance;
       const CGFloat limit=outside?664:843;
       assert(NSMinY(tile.frame)+NSMinY(tile.nameRect)>NSMaxY(tile.frame)*limit/garden::height);
       if(outside){
         auto foot=CGPointApplyAffineTransform(tile.tea?CGPoint{370,1127}:CGPoint{1000,1120},
                                              garden::walk::standing(tile.tea));
         assert(foot.y>594&&foot.y<664);
         movePointer(small,NSMakePoint(foot.x*w/garden::walk::canvas,foot.y*NSMaxY(tile.frame)/garden::height));
         assert(tile.hovered);
         auto pt=[tile convertPoint:NSMakePoint(NSMidX(tile.nameRect),NSMidY(tile.nameRect)) toView:small.contentView];
         assert([tile hitTest:pt]==tile&&abs(pt.x-garden::walk::labelX(tile.tea,w))<=1);
         auto button=[tile convertRect:NSInsetRect(tile.nameRect,-3,-3) toView:small.contentView];
         assert(!NSIntersectsRect(button,small.steps.frame));
       }
     }
     if(w==560&&argc>2)snapshot(small.contentView,[[NSString stringWithUTF8String:argv[2]]
       stringByAppendingPathComponent:[garden::walk::name(place) stringByAppendingString:@"-小窗口.png"]]);
   }
   [small close];
  }
  NSMutableDictionary *large=[index mutableCopy];large[@"characters"]=[index[@"characters"] arrayByAddingObjectsFromArray:index[@"characters"]];
  auto panel=[[CharacterPicker alloc]initWithIndex:large folder:base active:nil];
  assert(!panel.seaside&&panel.selected<0&&!panel.confirm.enabled);
  for(CharacterCard *card in panel.cards)assert(card.portrait.valid&&card.landscape.valid);
  [panel selectIndex:3];[panel selectIndex:4];
  assert(panel.selected==3&&panel.cards.lastObject.chosen&&NSContainsRect(panel.cards.lastObject.superview.visibleRect,panel.cards.lastObject.frame));
  puts("Doorway and steps, shop and dining round trip, direct rail jumps and Option-arrow boundaries passed");
  puts("Hover, seamless lock, previewing the other figure, props, keyboard, commit, seven widths and fallback OK");
 }
 return 0;
}
