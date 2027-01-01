#pragma once
#import <AppKit/AppKit.h>

// Preferences contain an identifier only. Asset paths and the available runtimes
// come exclusively from the local bundle, never from a notification or preference.
namespace gallery {
inline NSString *const selection=@"selectedCharacter";
// Relative height is independent of the user's four desktop sizes. Measure
// the sole line from the top of each unscaled illustration, not the hat.
inline NSRect characterFrame(NSDictionary *row,NSRect box,bool flipped){
 const CGFloat floorLine=.978; // Nailv's shoe contact in the shared 4:7 canvas.
 NSNumber *scale=row[@"displayScale"],*sole=row[@"soleLine"];
 CGFloat s=[scale isKindOfClass:NSNumber.class]?scale.doubleValue:1;
 CGFloat foot=[sole isKindOfClass:NSNumber.class]?sole.doubleValue:floorLine;
 if(!(s>0&&s<=1&&foot>0&&foot<=1))return box;
 CGFloat bottom=(1-floorLine)-s*(1-foot);
 return NSMakeRect(NSMinX(box)+NSWidth(box)*(1-s)/2,
   NSMinY(box)+NSHeight(box)*(flipped?1-s-bottom:bottom),NSWidth(box)*s,NSHeight(box)*s);
}
inline NSDictionary *entry(NSArray<NSDictionary*> *items,NSString *key){
 for(NSDictionary *item in items)if([item[@"id"] isEqual:key])return item;
 return nil;
}
inline NSDictionary *catalog(NSString *folder){
 NSData *data=[NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:@"characters.json"]];
 NSDictionary *index=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
 if([index isKindOfClass:NSDictionary.class]&&[index[@"characters"] isKindOfClass:NSArray.class]){
   NSMutableSet *ids=[NSMutableSet set];
   for(NSDictionary *row in index[@"characters"]){
     if(![row isKindOfClass:NSDictionary.class])return nil;
     for(NSString *key in @[@"id",@"name",@"shortName",@"costume",@"runtime",@"location",@"symbol",@"accent"])
       if(![row[key] isKindOfClass:NSString.class]||![row[key] length])return nil;
     NSString *key=row[@"id"];
     if([ids containsObject:key]||![key isEqual:key.lastPathComponent]||[key hasPrefix:@"."]||
        ![@[@"nailv",@"artmesh"] containsObject:row[@"runtime"]])return nil;
     [ids addObject:key];
   }
   if([ids containsObject:index[@"defaultCharacter"]])return index;
 }
 return nil;
}
inline NSDictionary *legacy(){
 return @{@"defaultCharacter":@"nailv",@"characters":@[@{@"id":@"nailv",@"name":@"明前奶绿",
    @"shortName":@"奶绿",@"costume":@"春秋常服",@"runtime":@"nailv"}]};
}
// Inspect saved values, not the registration domain shared with first launch.
inline bool firstRun(NSDictionary *pet,NSDictionary *board,bool migrating){
 if(migrating||[pet[selection] isKindOfClass:NSString.class])return false;
 for(NSString *k in @[@"desktopFrame",@"petSize",@"idleMode",@"randomActions",@"mixScenes",
                      @"keepOnTop",@"clickThrough",@"followPointer"])if(pet[k])return false;
 return !board[@"flower.welcome.v2"]&&!board[@"origin"];
}
inline bool dark(){
 return [[NSAppearance.currentDrawingAppearance bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua,NSAppearanceNameDarkAqua]] isEqual:NSAppearanceNameDarkAqua];
}
inline NSColor *rgb(unsigned v){
 return [NSColor colorWithSRGBRed:((v>>16)&255)/255. green:((v>>8)&255)/255. blue:(v&255)/255. alpha:1];
}
inline NSColor *ink(){return rgb(dark()?0xfff6e9:0x432f28);}
inline NSColor *paper(){return rgb(dark()?0x262321:0xfffcf7);}
inline NSColor *sun(){return rgb(0xffb729);}
inline NSColor *muted(){return rgb(dark()?0xcec3b9:0x776c63);}
inline NSBezierPath *roundBox(NSRect rect,CGFloat r){
 return [NSBezierPath bezierPathWithRoundedRect:rect xRadius:r yRadius:r];
}
inline void fill(NSRect rect,CGFloat r,NSColor *color){
 [color setFill];[roundBox(rect,r) fill];
}
inline void label(NSString *title,CGFloat x,CGFloat midY,CGFloat pt,NSFontWeight weight,NSColor *color,
                  CGFloat maxW=500,bool centered=false){
 NSMutableParagraphStyle *p=[NSMutableParagraphStyle new];
 p.lineBreakMode=NSLineBreakByTruncatingTail;
 if(centered)p.alignment=NSTextAlignmentCenter;
 auto a=@{NSFontAttributeName:[NSFont systemFontOfSize:pt weight:weight], NSForegroundColorAttributeName:color, NSParagraphStyleAttributeName:p};
 CGFloat h=ceil([title sizeWithAttributes:a].height);
 [title drawInRect:NSMakeRect(x,floor(midY-h/2),maxW,h+2) withAttributes:a];
}
inline void draw(NSImage *image,NSRect bounds){
 [image drawInRect:bounds fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}
inline void icon(NSString *name,CGFloat x,CGFloat midY,CGFloat pt,NSColor *color){
 auto cfg=[NSImageSymbolConfiguration configurationWithPointSize:pt weight:NSFontWeightMedium];
 cfg=[cfg configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[color]]];
 NSImage *im=[[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil] imageWithSymbolConfiguration:cfg];
 draw(im,NSMakeRect(x-im.size.width/2,midY-im.size.height/2,im.size.width,im.size.height));
}
inline NSImage *art(NSString *base,NSString *file){
 return [[NSImage alloc]initWithContentsOfFile:[base stringByAppendingPathComponent:file]];
}
constexpr CGFloat width=642,height=600,margin=30,card=282,cardH=432,gap=18,top=80;
}

@interface GalleryButton : NSButton
@property BOOL hovered, primary;
-(NSTrackingAreaOptions)trackingOptions;
@end
@implementation GalleryButton
-(NSTrackingAreaOptions)trackingOptions{
 return NSTrackingInVisibleRect|NSTrackingMouseEnteredAndExited|NSTrackingActiveAlways;
}
-(instancetype)initWithFrame:(NSRect)frame{
 if((self=[super initWithFrame:frame])){
   self.bordered=NO;self.title=@"";
   [self addTrackingArea:[[NSTrackingArea alloc]initWithRect:NSZeroRect options:self.trackingOptions owner:self userInfo:nil]];
 }
 return self;
}
-(BOOL)isFlipped{return YES;}
-(BOOL)acceptsFirstMouse:(NSEvent*)event{return YES;}
-(void)mouseEntered:(NSEvent*)e{self.hovered=YES;self.needsDisplay=YES;}
-(void)mouseExited:(NSEvent*)e{self.hovered=NO;self.needsDisplay=YES;}
-(void)resetCursorRects{if(self.enabled)[self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];}
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 BOOL over=self.hovered,down=self.cell.isHighlighted;
 auto quiet=dark()?rgb(0x474039):rgb(0xf0ebe4);
 NSColor *bg=_primary?(down?rgb(0xf0a018):over?rgb(0xffc548):sun()):(over?quiet:NSColor.clearColor);
 auto color=_primary?rgb(0x432f28):muted();
 if(!self.enabled){bg=quiet;color=muted();}
 fill(self.bounds,13,bg);
 CGFloat w=self.bounds.size.width,mid=NSMidY(self.bounds)+(down?1:0);
 label(self.title,0,mid,15,_primary?NSFontWeightSemibold:NSFontWeightMedium,color,w-(_primary?18:0),true);
 if(_primary)icon(@"arrow.right",w-22,mid,14,color);
}
@end

@interface CharacterCard : GalleryButton
@property(copy) NSDictionary *record;
@property(strong) NSImage *portrait,*landscape,*animation;
@property BOOL current, chosen;
@end
@implementation CharacterCard
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 CGFloat w=NSWidth(self.bounds),h=NSHeight(self.bounds),split=h-76;
 auto box=NSInsetRect(self.bounds,1.5,1.5);
 NSBezierPath *edge=roundBox(box,20);
 [NSGraphicsContext saveGraphicsState];[edge addClip];
 NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
 [(_chosen?rgb(dark()?0x433523:0xfff6df):rgb(dark()?0x332f2c:0xffffff)) setFill];NSRectFill(self.bounds);
 [NSGraphicsContext saveGraphicsState];
 NSRectClip(NSMakeRect(0,0,w,split));
 if(_landscape.size.height>0){
   CGFloat bw=split*_landscape.size.width/_landscape.size.height;
   draw(_landscape,NSMakeRect((w-bw)*[_record[@"focus"] doubleValue],0,bw,split));
   [[NSColor.whiteColor colorWithAlphaComponent:.21]setFill];NSRectFillUsingOperation(self.bounds,NSCompositingOperationSourceOver);
 }
 if(_portrait.size.width>0){
   CGFloat body=split-12,size=body*4./7;
   NSRect figure=characterFrame(_record,NSMakeRect((w-size)/2,3,size,body),true);
   CGFloat shade=102*NSWidth(figure)/size;
   // Ground both poses at the same baseline, including during a reaction.
   [[rgb(0x433944) colorWithAlphaComponent:.16]setFill];
   [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect((w-shade)/2,split-25,shade,15)]fill];
   NSShadow *shadow=[NSShadow new];shadow.shadowColor=[rgb(0x443324) colorWithAlphaComponent:.23];
   shadow.shadowOffset=NSMakeSize(0,-2);shadow.shadowBlurRadius=7;[shadow set];
   draw(_animation?:_portrait,figure);
 }
 [NSGraphicsContext restoreGraphicsState];
 if(_current){
   fill(NSMakeRect(11,11,70,24),13,[NSColor.whiteColor colorWithAlphaComponent:.96]);
   fill(NSMakeRect(20,20,7,7),3.5,rgb(0x52a565));
   label(@"陪伴中",32,23,12,NSFontWeightSemibold,rgb(0x493931));
 }
 label(_record[@"name"],20,split+25,21,NSFontWeightBold,ink(),w-83);
 NSColor *accent=rgb((unsigned)strtoul([_record[@"accent"] UTF8String],nullptr,16));
 if(dark())accent=[accent blendedColorWithFraction:.44 ofColor:NSColor.whiteColor];
 icon(_record[@"symbol"],28,split+53,14,accent);
 label(_record[@"location"],42,split+53,13,NSFontWeightMedium,accent,w-102);
 NSRect radio=NSMakeRect(w-47,split+25,26,26);
 if(_chosen){
   fill(radio,13,sun());
   auto mark=[NSBezierPath bezierPath];mark.lineWidth=2.6;mark.lineJoinStyle=NSLineJoinStyleRound;mark.lineCapStyle=NSLineCapStyleRound;
   [mark moveToPoint:NSMakePoint(NSMidX(radio)-5,NSMidY(radio))];
   [mark relativeLineToPoint:NSMakePoint(3.5,3.5)];[mark relativeLineToPoint:NSMakePoint(7,-8)];
   [rgb(0x432f28)setStroke];[mark stroke];
 }else{
   auto ring=[NSBezierPath bezierPathWithOvalInRect:NSInsetRect(radio,1,1)];
   ring.lineWidth=1.6;[rgb(self.hovered?0xe8ab40:dark()?0x857b70:0xd9d2c8) setStroke];[ring stroke];
 }
 [NSGraphicsContext restoreGraphicsState];
 edge.lineWidth=_chosen?3:self.hovered?2:1;
 [(_chosen?sun():self.hovered?rgb(0xe9bc69):rgb(dark()?0x514a46:0xe6ded4)) setStroke];[edge stroke];
}
@end

#include "Garden.hpp"

@interface GalleryPage : NSView
@property(strong) NSImage *scene;
@property garden::walk::Place place;
@property garden::Daypart daylight;
@property(strong) NSArray<NSImage*> *cutouts;
@property double seaTime;
@property(strong) NSTimer *seaTimer;
-(void)drawShop:(NSRect)box;
-(void)watchBay;
-(void)stopBay;
@property CGFloat actionsStart;
@property(copy) NSString *companion;
@property BOOL initial;
@property NSUInteger available;
@property(strong) NSImage *wordmark,*inverted;
@end
@implementation GalleryPage
-(BOOL)isFlipped{return YES;}
-(BOOL)mouseDownCanMoveWindow{return YES;}
-(void)drawShop:(NSRect)box{
 gallery::draw(_scene,box);
 if(_place!=garden::walk::Shop)return;
 auto c=NSGraphicsContext.currentContext.CGContext;
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,NSMinX(box),NSMinY(box));
 CGContextScaleCTM(c,NSWidth(box)/garden::width,NSHeight(box)/garden::height);
 garden::light::coast::breeze(c,_cutouts,_daylight,_seaTime);
 CGContextRestoreGState(c);
}
-(void)syncBay:(NSNotification*)note{
 if(!(self.window.occlusionState&NSWindowOcclusionStateVisible)||
    NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
   [_seaTimer invalidate];_seaTimer=nil;return;
 }
 if(_seaTimer.valid)return;
 // Resume from the last pose after a hidden window or a sleep.
 __weak GalleryPage *weak=self;
 __block double previous=NSProcessInfo.processInfo.systemUptime;
 _seaTimer=[NSTimer timerWithTimeInterval:1./24 repeats:YES block:^(NSTimer *timer){
   GalleryPage *page=weak;
   if(!page.window.visible){[timer invalidate];return;}
   double now=NSProcessInfo.processInfo.systemUptime;
   page.seaTime+=std::min(.1,now-previous);previous=now;
   auto region=garden::light::coast::motionRect;
   auto scale=CGAffineTransformMakeScale(NSWidth(page.bounds)/garden::width,
                 (NSHeight(page.bounds)-garden::footer)/garden::height);
   [page setNeedsDisplayInRect:NSInsetRect(CGRectApplyAffineTransform(region,scale),-1,-1)];
 }];
 [NSRunLoop.mainRunLoop addTimer:_seaTimer forMode:NSRunLoopCommonModes];
}
-(void)watchBay{
 if(!_cutouts)return;
 [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syncBay:)
   name:NSWindowDidChangeOcclusionStateNotification object:self.window];
 [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(syncBay:)
   name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
 [self syncBay:nil];
}
-(void)stopBay{
 [_seaTimer invalidate];_seaTimer=nil;
 [NSNotificationCenter.defaultCenter removeObserver:self name:NSWindowDidChangeOcclusionStateNotification object:self.window];
 [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self name:NSWorkspaceAccessibilityDisplayOptionsDidChangeNotification object:nil];
}
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 [paper() setFill];NSRectFill(self.bounds);
 if(_scene){
   const CGFloat w=NSWidth(self.bounds),h=NSHeight(self.bounds)-garden::footer;
   NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
   if(NSMinY(dirty)<h)[self drawShop:NSMakeRect(0,0,w,h)];
   if(NSMaxY(dirty)<=h)return;
   CGFloat x=24;
   if(w>=740){
     draw(dark()?_inverted:_wordmark,NSMakeRect(x,h+31,99,22));
     fill(NSMakeRect(145,h+24,1,36),.5,rgb(dark()?0x514a46:0xe6ded4));
     x=169;
   }
   BOOL compact=_actionsStart-x<274;
   label(@"选择桌宠",x,h+30,compact?18:20,NSFontWeightBold,ink());
   if(_companion){
     CGFloat dot=x+(compact?84:99);
     fill(NSMakeRect(dot,h+27,7,7),3.5,rgb(0x5aa26b));
     label([_companion stringByAppendingString:@"陪伴中"],dot+13,h+30,compact?11:12,NSFontWeightMedium,muted(),compact?60:74);
   }
   // The passive time indicator stays in the footer, outside all hit areas.
   if(_actionsStart-x>=(_companion?216:170)){
     using garden::Daypart;
     NSString *symbol=_daylight==Daypart::Morning?@"sunrise.fill":_daylight==Daypart::Afternoon?
       @"sun.max.fill":_daylight==Daypart::Evening?@"sunset.fill":@"moon.stars.fill";
     NSColor *tint=_daylight==Daypart::Night?rgb(dark()?0xb1c9ff:0x56619b):
          rgb(_daylight==Daypart::Evening?0xed8653:0xeaa12d);
     CGFloat mark=x+(_companion?(compact?166:199):110);
     fill(NSMakeRect(mark-(compact?7:12),h+23,1,14),.5,rgb(dark()?0x514a46:0xe6ded4));
     icon(symbol,mark+8,h+30,14,tint);
     label(garden::periodName(_daylight),mark+23,h+30,12,NSFontWeightMedium,muted(),42);
   }
   label(@"点击选人",x,h+56,13,NSFontWeightRegular,muted(),_actionsStart-x-8);
   return;
 }
 label(@"选择桌宠",margin,49,26,NSFontWeightBold,ink());
 auto rays=[NSBezierPath bezierPath];rays.lineWidth=3.1;rays.lineCapStyle=NSLineCapStyleRound;
 for(int i=0;i<3;i++){
   double a=-1.24+.62*i;
   [rays moveToPoint:NSMakePoint(139+7*cos(a),46+7*sin(a))];
   [rays lineToPoint:NSMakePoint(139+(i==1?17:14)*cos(a),46+(i==1?17:14)*sin(a))];
 }
 [sun() setStroke];[rays stroke];
 if(_available>2)label([NSString stringWithFormat:@"共 %lu 位　上下滚动查看更多",(unsigned long)_available],171,50,12,NSFontWeightMedium,muted());
 draw(dark()?_inverted:_wordmark,NSMakeRect(width-margin-99,38,99,22));
 icon(_initial?@"clock.arrow.circlepath":@"pin",margin+8,height-44,14,muted());
 label(_initial?@"下次打开时，会记住你的选择":@"切换后保留当前位置和大小",margin+24,height-44,13,NSFontWeightRegular,muted());
}
@end

@interface CharacterList : NSView
@end
@implementation CharacterList
-(BOOL)isFlipped{return YES;}
@end

#include "GardenTravel.hpp"

namespace gallery {
// Always light fresh originals. Build the entire set before switching any
// views, including both layers of each animation and the distant sea.
struct GardenArt {
 NSImage *scene=nil,*clean=nil,*entrance=nil,*flowers=nil,*dining=nil;
 NSArray<NSImage*> *cutouts=nil;
 bool route()const{return entrance&&flowers&&dining;}
 bool load(NSString *folder,garden::Daypart time){
   using namespace garden::walk;
   auto source=art(folder,@"seaside.png"),empty=art(folder,@"seaside-clean.png");
   auto bay=art(folder,@"seaside-path.png");
   if(!source.valid||!empty.valid||!bay.valid)return false;
   auto lamps=art(folder,@"seaside-lamps.png");
   auto deck=art(folder,@"seaside-porch.png");
   scene=garden::light::illuminate(source,time,lamps,bay,deck);
   clean=garden::light::illuminate(empty,time,lamps,bay,deck);
   if(!scene||!clean){scene=source;clean=empty;}
   cutouts=garden::light::coast::cutouts(art(folder,@"seaside-breeze.png"),time);
   auto gate=art(folder,@"entrance.png"),cast=art(folder,@"flowers-camera.png"),tea=art(folder,@"teatime.png");
   if(gate.valid&&cast.valid&&tea.valid){
     entrance=lightRoom(gate,Entrance,time,false,art(folder,@"entrance-verge.png"));
     flowers=lightRoom(cast,Entrance,time,true);
     dining=lightRoom(tea,Dining,time);
   }
   return true;
 }
};
}

@interface CharacterPicker : NSPanel <GardenCardTarget,NSSoundDelegate>
@property(copy) NSArray<CharacterCard*> *cards;
@property(strong) GalleryButton *confirm;
@property(copy) void (^react)(CharacterCard*);
@property(copy) void (^applyChoice)(NSDictionary*);
@property NSInteger selected;
@property BOOL seaside;
@property(strong) NSTimer *pulse;
@property(copy) NSString *soundFolder;
-(NSData*)recordingFor:(GardenCard*)card;
@property(strong) NSSound *previewSound;
@property(weak) GardenCard *soundOwner;
@property BOOL pendingBite;
@property(weak) GardenCard *pianist;
@property(strong) NSImage *entrance,*flowers,*dining;
@property(strong) WalkRail *rail;
@property(strong) WalkMarker *threshold,*nearDoor;
@property(strong) WalkSteps *steps;
@property(strong) WalkSceneChange *travel;
@property(weak) WalkLightFade *lightFade;
@property(strong) NSTimer *camera,*clockTimer;
@property(copy) NSString *clockFolder;
-(void)syncDaylightAt:(NSDate*)now;
@property BOOL initial;
-(void)visit:(garden::walk::Place)place animated:(BOOL)animated;
-(void)endTravel;
-(void)arrive;
-(void)playSelectedSound;
-(void)stopSelectionSound;
-(void)stopPreview;
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active room:(NSSize)room daylight:(garden::Daypart)daylight;
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active room:(NSSize)room;
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active;
-(void)selectIndex:(NSInteger)index;
@end
@implementation CharacterPicker
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active{
 return [self initWithIndex:index folder:folder active:active room:NSScreen.mainScreen.visibleFrame.size];
}
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active room:(NSSize)room{
 if((self=[self initWithIndex:index folder:folder active:active room:room daylight:garden::localDaypart()])&&_seaside){
   _clockFolder=[folder copy];
   for(NSString *event in @[NSSystemClockDidChangeNotification,NSSystemTimeZoneDidChangeNotification])
     [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(syncDaylight:) name:event object:nil];
   [NSWorkspace.sharedWorkspace.notificationCenter addObserver:self selector:@selector(syncDaylight:)
     name:NSWorkspaceDidWakeNotification object:nil];
   [self syncDaylight:nil];
 }
 return self;
}
-(instancetype)initWithIndex:(NSDictionary*)index folder:(NSString*)folder active:(NSString*)active room:(NSSize)room daylight:(garden::Daypart)daylight{
 using namespace gallery;
 NSArray *rows=index[@"characters"];
 GardenArt views;
 BOOL gardenView=rows.count==2&&entry(rows,@"nailv")&&entry(rows,@"lulu")&&views.load(folder,daylight);
 CGFloat w=gardenView?floor(std::clamp(std::min(room.width-32,(room.height-116)*garden::width/garden::height),560.,1000.)):width;
 CGFloat h=gardenView?round(w*garden::height/garden::width)+garden::footer:height;
 if((self=[super initWithContentRect:NSMakeRect(0,0,w,h)
       styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskFullSizeContentView
       backing:NSBackingStoreBuffered defer:NO])){
   self.releasedWhenClosed=NO;self.hidesOnDeactivate=NO;self.level=NSFloatingWindowLevel;
   self.title=@"VDesk · 选择桌宠";self.titleVisibility=NSWindowTitleHidden;
   self.titlebarAppearsTransparent=YES;self.titlebarSeparatorStyle=NSTitlebarSeparatorStyleNone;
   self.movableByWindowBackground=YES;
   self.initial=!active;
   _seaside=gardenView;
   if(_seaside)self.acceptsMouseMovedEvents=YES;
   GalleryPage *page=[[GalleryPage alloc]initWithFrame:NSMakeRect(0,0,w,h)];
   page.initial=self.initial;page.wordmark=art(folder,@"wordmark.png");page.inverted=art(folder,@"wordmark-dark.png");
   self.contentView=page;
   page.available=rows.count;
   NSView *list=page;
   if(_seaside){
     _soundFolder=[folder copy];
     page.place=garden::walk::Shop;page.daylight=daylight;
     page.cutouts=views.cutouts;
     page.accessibilityLabel=[@"海边花店 · " stringByAppendingString:garden::periodName(daylight)];
     page.scene=views.scene;
     page.companion=entry(rows,active)[@"shortName"];
   }else{
     auto scroll=[[NSScrollView alloc]initWithFrame:NSMakeRect(margin-6,top-6,width-2*margin+12,cardH+12)];
     scroll.hasVerticalScroller=rows.count>2;scroll.scrollerStyle=NSScrollerStyleOverlay;
     scroll.drawsBackground=NO;scroll.automaticallyAdjustsContentInsets=NO;
     list=[[CharacterList alloc]initWithFrame:NSMakeRect(0,0,scroll.contentSize.width,((rows.count+1)/2)*(cardH+gap)-gap+12)];
     scroll.documentView=list;[page addSubview:scroll];
   }
   NSMutableArray *cards=[NSMutableArray array];
   for(NSDictionary *row in rows){
     NSInteger i=cards.count;
     CharacterCard *tile;
     if(_seaside){
       BOOL tea=[row[@"id"]isEqual:@"nailv"];
       auto figure=[[GardenCard alloc]initWithFrame:garden::walk::frame(garden::walk::Shop,tea,w,h-garden::footer)];
       figure.place=page.place;figure.tea=tea;figure.scene=views.scene;figure.clean=views.clean;figure.daylight=daylight;tile=figure;
       figure.previewVolume=.52;
       if(!tea)self.pianist=figure;
     }else{
       tile=[[CharacterCard alloc]initWithFrame:NSMakeRect(6+(i%2)*(card+gap),6+(i/2)*(cardH+gap),card,cardH)];
       NSString *base=[folder stringByAppendingPathComponent:row[@"id"]];
       tile.portrait=art(base,@"portrait.png");tile.landscape=art(base,@"landscape.webp");
     }
     tile.record=row;tile.current=[row[@"id"]isEqual:active];
     tile.tag=i;tile.target=self;tile.action=@selector(chooseCard:);
     [tile setAccessibilityRole:NSAccessibilityRadioButtonRole];
     NSString *activity=_seaside?garden::walk::activity(garden::walk::Shop,((GardenCard*)tile).tea):row[@"location"];
     tile.accessibilityLabel=[NSString stringWithFormat:@"%@，%@%@",row[@"name"],activity,tile.current?@"，陪伴中":@""];
     [list addSubview:tile];[cards addObject:tile];
   }
   self.cards=cards;
   CGFloat buttonY=h-(_seaside?64:66);
   self.confirm=[[GalleryButton alloc]initWithFrame:NSMakeRect(w-margin-166,buttonY,166,44)];
   _confirm.primary=YES;_confirm.target=self;_confirm.action=@selector(accept:);_confirm.keyEquivalent=@"\r";
   [page addSubview:_confirm];
   if(_seaside){
     page.actionsStart=NSMinX(_confirm.frame)-(_initial?0:80);
     if(views.route()){
       _entrance=views.entrance;_flowers=views.flowers;_dining=views.dining;
       [self installRoute];
     }
   }
   if(!self.initial){
     auto cancel=[[GalleryButton alloc]initWithFrame:NSMakeRect(w-margin-246,buttonY,70,44)];
     cancel.title=@"取消";cancel.target=self;cancel.action=@selector(cancelOperation:);cancel.keyEquivalent=@"\e";
     [page addSubview:cancel];
   }
   _selected=-1;
   _confirm.title=_initial?@"确认选择":@"确认切换";
   _confirm.accessibilityLabel=_confirm.title;_confirm.enabled=NO;
   for(CharacterCard *tile in _cards)tile.accessibilityValue=@NO;
   // Open on the path, without a transition, before the panel is shown.
   // Single-scene bundles still open in the shop.
   if(_rail)[self visit:garden::walk::Entrance animated:NO];
   else if(_seaside)[page watchBay];
 }
 return self;
}
// Only normal openings follow the wall clock. The explicit daylight
// initializer is pinned for artwork review, films and deterministic tests.
-(void)syncDaylight:(NSNotification*)note{
 if(!NSThread.isMainThread){
   dispatch_async(dispatch_get_main_queue(),^{[self syncDaylight:nil];});
   return;
 }
 [self syncDaylightAt:NSDate.date];
}
-(void)syncDaylightAt:(NSDate*)now{
 using namespace garden::walk;
 NSString *folder=_clockFolder;
 if(!folder)return;
 auto calendar=NSCalendar.autoupdatingCurrentCalendar;
 auto time=garden::daypart(now,calendar);
 [_clockTimer invalidate];
 __weak CharacterPicker *weak=self;
 NSTimer *timer=[NSTimer timerWithTimeInterval:1 repeats:NO block:^(NSTimer *){
   [weak syncDaylight:nil];
 }];
 timer.fireDate=garden::nextDaypart(now,calendar);
 _clockTimer=timer;
 [NSRunLoop.mainRunLoop addTimer:timer forMode:NSRunLoopCommonModes];
 if(((GalleryPage*)self.contentView).daylight==time)return;
 // Keep piano taps, pointer tracking and camera motion responsive. A clock
 // change, wake or closed window supersedes any unfinished render.
 dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED,0),^{
   @autoreleasepool{
     gallery::GardenArt art;
     if(!art.load(folder,time))return;
     dispatch_async(dispatch_get_main_queue(),^{
       auto panel=weak;
       if(panel.clockTimer!=timer||(panel.rail&&!art.route()))return;
       GalleryPage *page=(GalleryPage*)panel.contentView;
       // A still can fade out over another still. Never leave a frozen
       // duplicate on top of a live gesture, piano key or moving camera.
       [panel.lightFade removeFromSuperview];
       BOOL fade=panel.visible&&!panel.travel&&!panel.pulse.valid&&!panel.pianist.litKey&&
          !panel.pianist.struck&&!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
       auto still=fade?walkStill(page,panel.cards):nil;
       panel.entrance=art.entrance;panel.flowers=art.flowers;panel.dining=art.dining;
       page.daylight=time;page.cutouts=art.cutouts;
       page.scene=page.place==Shop?art.scene:page.place==Entrance?art.entrance:art.dining;
       page.accessibilityLabel=[NSString stringWithFormat:@"%@ · %@",name(page.place),garden::periodName(time)];
       for(GardenCard *card in panel.cards){
         card.daylight=time;card.scene=art.scene;card.clean=art.clean;
         card.walkArt=page.place==Entrance?art.flowers:page.place==Dining?art.dining:nil;
         card.needsDisplay=YES;
       }
       page.needsDisplay=YES;
       if(panel.travel){
         if(auto next=walkStill(page,panel.cards)){
           panel.travel.next=next;panel.travel.arriving=softFocus(next);
         }
       }else if(still){
         auto overlay=[[WalkLightFade alloc]initWithFrame:NSMakeRect(0,0,still.size.width,still.size.height)];
         overlay.image=still;overlay.imageScaling=NSImageScaleAxesIndependently;
         overlay.accessibilityElement=NO;
         [page addSubview:overlay positioned:NSWindowAbove relativeTo:panel.cards.lastObject];
         panel.lightFade=overlay;
         [NSAnimationContext runAnimationGroup:^(NSAnimationContext *context){
           context.duration=.65;
           overlay.animator.alphaValue=0;
         } completionHandler:^{[overlay removeFromSuperview];}];
       }
     });
   }
 });
}
-(void)stopClock{
 if(!_clockFolder)return;
 [_clockTimer invalidate];_clockTimer=nil;_clockFolder=nil;
 for(NSString *event in @[NSSystemClockDidChangeNotification,NSSystemTimeZoneDidChangeNotification])
   [NSNotificationCenter.defaultCenter removeObserver:self name:event object:nil];
 [NSWorkspace.sharedWorkspace.notificationCenter removeObserver:self name:NSWorkspaceDidWakeNotification object:nil];
}
-(void)dealloc{[_clockTimer invalidate];}
-(void)installRoute{
 using namespace garden::walk;
 auto page=(GalleryPage*)self.contentView;
 const CGFloat w=NSWidth(page.bounds),h=NSHeight(page.bounds)-garden::footer;
 const CGFloat cell=w<720?88:107,row=w<720?28:32;
 _threshold=[[WalkMarker alloc]initWithFrame:NSZeroRect];
 _nearDoor=[[WalkMarker alloc]initWithFrame:NSZeroRect];_nearDoor.behind=YES;
 for(WalkMarker *marker in @[_threshold,_nearDoor]){
   marker.target=self;marker.action=@selector(walkTo:);[page addSubview:marker];
 }
 _steps=[[WalkSteps alloc]initWithFrame:NSMakeRect(floor(.389*w),floor(.704*h),ceil(.222*w),ceil(.199*h))];
 _steps.tag=Shop;_steps.accessibilityElement=NO;
 _steps.target=self;_steps.action=@selector(walkTo:);[page addSubview:_steps];
 _rail=[[WalkRail alloc]initWithFrame:NSMakeRect(round((w-3*cell-22)/2),w<720?3:9,cell*3+22,row+22)];
 _rail.accessibilityLabel=@"切换场景";
 for(auto place:{Entrance,Shop,Dining}){
   auto button=[[WalkStop alloc]initWithFrame:NSMakeRect(11+place*cell,11,cell,row)];
   button.tag=place;button.title=garden::walk::name(place);button.current=place==Shop;
   button.target=self;button.action=@selector(walkTo:);
   button.accessibilityRole=NSAccessibilityRadioButtonRole;
   button.accessibilityLabel=button.title;button.accessibilityValue=@(button.current);
   button.toolTip=[button.title stringByAppendingString:@"  ·  ⌥← / ⌥→ 切换场景"];
   [_rail addSubview:button];
 }
 [page addSubview:_rail];
}
-(void)walkTo:(NSButton*)sender{
 if(sender.hidden||(_travel&&sender.superview!=_rail))return;
 [self visit:garden::walk::Place(sender.tag) animated:YES];
}
-(void)endTravel{
 [_lightFade removeFromSuperview];
 [_camera invalidate];_camera=nil;
 const BOOL wasTraveling=_pianist.traveling;
 [_travel removeFromSuperview];_travel=nil;
 if(wasTraveling){
   for(GardenCard *card in _cards)card.traveling=NO;
   [self syncPreviews];
 }
}
// Start only after a completed arrival. endTravel also cancels interrupted
// trips and runs during shutdown, neither of which should start a sound.
-(void)arrive{
 [self endTravel];
 [self playSelectedSound];
}
-(void)visit:(garden::walk::Place)place animated:(BOOL)animated{
 using namespace garden::walk;
 auto page=(GalleryPage*)self.contentView;
 if(!_rail||!_pianist.enabled||self.attachedSheet||place<Entrance||place>Dining||page.place==place)return;
 [self endTravel];
 const Place from=page.place;
 const CGFloat w=NSWidth(page.bounds),h=NSHeight(page.bounds)-garden::footer;
 animated=animated&&!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 if(animated)for(GardenCard *card in _cards)card.traveling=YES;
 NSImage *old=animated?walkStill(page,_cards):nil;
 [self stopSelectionSound];
 if(from==Shop){[page stopBay];[_pianist stopKey];}
 page.place=place;
 page.scene=place==Shop?_pianist.scene:place==Entrance?_entrance:_dining;
 if(place==Shop)[page watchBay];
 page.accessibilityLabel=[NSString stringWithFormat:@"%@ · %@",garden::walk::name(place),garden::periodName(page.daylight)];
 for(GardenCard *card in _cards){
   card.hovered=NO;card.place=place;card.elapsed=0;card.started=0;card.teaJoin=0;
   card.walkArt=place==Entrance?_flowers:place==Dining?_dining:nil;
   card.frame=garden::walk::frame(place,card.tea,w,h);
   card.accessibilityLabel=[NSString stringWithFormat:@"%@，%@%@",card.record[@"name"],activity(place,card.tea),
                            card.current?@"，陪伴中":@""];
   [self invalidateCursorRectsForView:card];card.needsDisplay=YES;
 }
 for(WalkStop *button in _rail.subviews){
   button.current=button.tag==place;button.accessibilityValue=@(button.current);button.needsDisplay=YES;
 }
 // The v7 exterior faces inland. Both interior cameras look away
 // from their connecting door, which is just behind the viewer.
 _steps.hidden=place!=Entrance;_steps.hovered=NO;
 _threshold.hidden=place==Dining;_threshold.hovered=NO;
 _nearDoor.hidden=place==Entrance;_nearDoor.hovered=NO;
 auto stage=NSMakeSize(w,h);
 if(place==Entrance)[_threshold pointTo:Shop title:@"进花店" inScene:stage];
 if(place==Shop){
   [_threshold pointTo:Entrance title:@"去门口" inScene:stage];
   [_nearDoor pointTo:Dining title:@"去餐厅" inScene:stage];
 }
 if(place==Dining){
   [_nearDoor pointTo:Shop title:@"回花店" inScene:stage];
   // The left diner's name sits farther in than in the shop. Leave the
   // name's full three-point hit margin clear, even at 560 pt.
   for(GardenCard *card in _cards)if(card.tea){
     auto nameBox=[card convertRect:card.nameRect toView:page];
     auto origin=_nearDoor.frame.origin;
     origin.x=std::max(origin.x,NSMaxX(nameBox)+7);
     [_nearDoor setFrameOrigin:origin];
   }
 }
 page.needsDisplay=YES;
 [self syncPreviews];
 if(!old){[self arrive];return;}
 auto next=walkStill(page,_cards);
 if(!next){[self arrive];return;}
 _travel=[[WalkSceneChange alloc]initWithFrame:NSMakeRect(0,0,w,h)];
 _travel.previous=old;_travel.next=next;_travel.inward=place>from;_travel.turn=place!=Entrance&&from!=Entrance;
 _travel.departing=softFocus(old);_travel.arriving=softFocus(next);
 [page addSubview:_travel positioned:NSWindowBelow relativeTo:_rail];
 const double start=NSProcessInfo.processInfo.systemUptime;
 __weak CharacterPicker *weak=self;
 _camera=[NSTimer timerWithTimeInterval:1./60 repeats:YES block:^(NSTimer *timer){
   auto panel=weak;
   double phase=(NSProcessInfo.processInfo.systemUptime-start)/.55;
   if(!panel.visible||phase>=1||NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
     [timer invalidate];[panel arrive];return;
   }
   panel.travel.phase=phase;panel.travel.needsDisplay=YES;
 }];
 [NSRunLoop.mainRunLoop addTimer:_camera forMode:NSRunLoopCommonModes];
}
-(void)stopPreview{
 [self endTravel];
 [_pulse invalidate];_pulse=nil;
 [self stopSelectionSound];[_pianist stopKey];
 if(_seaside)for(CharacterCard *tile in _cards)tile.hovered=NO;
}
-(void)close{
 [self stopClock];
 if(_seaside)[(GalleryPage*)self.contentView stopBay];
 [self stopPreview];[super close];
}
-(void)stopSelectionSound{
 _pendingBite=NO;
 if(!_previewSound)return;
 _previewSound.delegate=nil;[_previewSound stop];_previewSound=nil;
 // Carry the last audible pose into the silent loop without a jump.
 GardenCard *card=_soundOwner;
 if(card.started)card.started=NSProcessInfo.processInfo.systemUptime-card.elapsed;
 _soundOwner=nil;
}
-(void)sound:(NSSound*)sound didFinishPlaying:(BOOL)success{
 dispatch_async(dispatch_get_main_queue(),^{if(sound==self.previewSound)[self stopSelectionSound];});
}
// Live playback and the offscreen film use the same scene/character pair.
-(NSData*)recordingFor:(GardenCard*)card{
 using namespace garden::walk;
 NSString *file;
 if(card.place==Entrance)file=card.tea?@"bouquet.wav":@"shutter.wav";
 else if(card.place==Dining)file=card.tea?@"teacup.wav":@"shortcake.wav";
 else if(card.tea)file=@"watering.wav";
 else{
   static NSData *piano=garden::piano::wave();
   return piano;
 }
 return [NSData dataWithContentsOfFile:[_soundFolder stringByAppendingPathComponent:file]];
}
-(void)playSelectedSound{
 // Only an explicit choice or a completed arrival can start a take.
 if(!_seaside||_selected<0)return;
 GardenCard *card=(GardenCard*)_cards[_selected];
 if(_soundOwner==card&&_previewSound)return;
 [self stopSelectionSound];
 if(!self.visible||_travel||self.attachedSheet||!card.enabled||!card.chosen)return;
 // If she is already reaching for the next piece, finish that reach
 // before starting a new take. Use the existing preview clock, so changing
 // scene or character cancels it just like a playing sound.
 if(card.place==garden::walk::Dining&&!card.tea&&garden::walk::cake::collecting(card.elapsed)
    &&!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
   _pendingBite=YES;
   return;
 }
 NSData *recording=[self recordingFor:card];
 if(!recording.length)return;
 auto sound=[[NSSound alloc]initWithData:recording];
 sound.currentTime=garden::walk::selectionCue(card.place,card.tea,card.elapsed);
 sound.volume=card.previewVolume;sound.delegate=self;
 if(![sound play]){sound.delegate=nil;return;}
 _previewSound=sound;_soundOwner=card;
 if(card.place==garden::walk::Dining&&card.tea&&card.elapsed>garden::walk::teacup.release)
   card.teaJoin=sound.currentTime;
 card.elapsed=sound.currentTime;card.needsDisplay=YES;
}
-(void)syncPreviews{
 [_lightFade removeFromSuperview];
 // One timer drives the locked figure and any temporary preview. Each
 // figure keeps its own start time across hover, click and pointer exit.
 const BOOL reduce=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 const double now=NSProcessInfo.processInfo.systemUptime;
 BOOL running=NO;
 if(reduce)_pendingBite=NO;
 for(GardenCard *figure in _cards){
   if(!figure.previewing||reduce||figure.traveling){
     if(figure.started)figure.needsDisplay=YES;
     figure.started=0;figure.elapsed=0;figure.teaJoin=0;
     continue;
   }
   if(!figure.started)figure.started=now;
   running=YES;
 }
 if(!running){[_pulse invalidate];_pulse=nil;return;}
 if(_pulse.valid)return;
 __weak CharacterPicker *weak=self;
 _pulse=[NSTimer timerWithTimeInterval:1./30 repeats:YES block:^(NSTimer *timer){
   CharacterPicker *owner=weak;
   if(!owner.visible){[timer invalidate];return;}
   if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
     [owner syncPreviews];return;
   }
   double t=NSProcessInfo.processInfo.systemUptime;
   for(GardenCard *figure in owner.cards){
     if(!figure.started)continue;
     figure.elapsed=figure==owner.soundOwner?owner.previewSound.currentTime:
       fmod(t-figure.started,figure.tea||figure.place!=garden::walk::Shop?garden::cycle:garden::piano::period);
     if(owner.pendingBite&&figure==owner.pianist&&!garden::walk::cake::collecting(figure.elapsed))
       [owner playSelectedSound];
     if(figure.teaJoin&&figure.elapsed>=garden::walk::teacup.held)figure.teaJoin=0;
     // The shoes and name tag remain still throughout a take.
     NSRect animated=figure.bounds;
     if(figure.place==garden::walk::Shop)animated.size.height*=figure.tea?.74:.64;
     else{
       const bool door=figure.place==garden::walk::Entrance;
       NSRect box=door?garden::walk::movingArea(figure.tea):
                       (figure.tea?NSMakeRect(452,326,218,242):NSMakeRect(1140,312,322,324));
       animated=[figure convertRect:NSMakeRect(NSMinX(box)*NSWidth(figure.superview.bounds)/garden::walk::canvas,
          NSMinY(box)*NSMaxY(figure.frame)/garden::height,NSWidth(box)*NSWidth(figure.superview.bounds)/garden::walk::canvas,
          NSHeight(box)*NSMaxY(figure.frame)/garden::height) fromView:figure.superview];
     }
     [figure setNeedsDisplayInRect:animated];
   }
 }];
 [NSRunLoop.mainRunLoop addTimer:_pulse forMode:NSRunLoopCommonModes];
}
-(void)gardenCard:(GardenCard*)card hovered:(BOOL)inside{
 if(inside)for(CharacterCard *other in _cards)if(other!=card)other.hovered=NO;
 card.hovered=inside;
 [self syncPreviews];
}
-(void)sendEvent:(NSEvent*)event{
 // The background can receive moves between a figure and its name tag.
 // Resolve them here too, so a previous hover ends even without a view exit.
 if(_lightFade&&(event.type==NSEventTypeMouseMoved||event.type==NSEventTypeLeftMouseDown))
   [_lightFade removeFromSuperview];
 if(_seaside&&event.type==NSEventTypeMouseMoved){
   for(GardenCard *figure in _cards)[figure trackPointer:event];
   if(_rail&&!_travel){
     NSPoint p=[self.contentView convertPoint:event.locationInWindow fromView:nil];
     _steps.hovered=[_steps hitTest:p]!=nil;
     for(WalkMarker *marker in @[_threshold,_nearDoor]){
       BOOL over=[marker hitTest:p]||(marker==_threshold&&_steps.hovered);
       if(over!=marker.hovered){marker.hovered=over;marker.needsDisplay=YES;}
     }
   }
 }
 [super sendEvent:event];
}
-(void)selectIndex:(NSInteger)i{
 if(self.attachedSheet||i<0||i>=(NSInteger)_cards.count||!_cards[i].enabled)return;
 _selected=i;_confirm.enabled=YES;
 [self invalidateCursorRectsForView:_confirm];
 for(CharacterCard *tile in _cards){
   tile.chosen=tile.tag==i;
   if(_seaside&&!tile.chosen)tile.hovered=NO;
   tile.accessibilityValue=@(tile.chosen);
   tile.needsDisplay=YES;
 }
 CharacterCard *tile=_cards[i];
 if(_seaside){
   _confirm.title=tile.current?@"完成":[(_initial?@"确认选择":@"确认切换到") stringByAppendingString:tile.record[@"shortName"]];
   _confirm.accessibilityLabel=_confirm.title;_confirm.needsDisplay=YES;
   [self playSelectedSound];
   [self syncPreviews];
   return;
 }
 [_confirm setTitle:_initial?[@"就选" stringByAppendingString:tile.record[@"shortName"]]:
    tile.current?@"完成":[@"切换到" stringByAppendingString:tile.record[@"name"]]];
 _confirm.accessibilityLabel=_confirm.title;_confirm.needsDisplay=YES;
 [tile scrollRectToVisible:NSInsetRect(tile.bounds,-4,-4)];
 if(_react)_react(tile);
}
-(void)chooseCard:(CharacterCard*)sender{[self selectIndex:sender.tag];}
-(void)accept:(id)sender{if(_applyChoice&&_selected>=0&&_confirm.enabled&&!self.attachedSheet)_applyChoice(_cards[_selected].record);}
-(void)cancelOperation:(id)sender{[self performClose:sender];}
-(BOOL)performKeyEquivalent:(NSEvent*)event{
 if(self.attachedSheet)return [super performKeyEquivalent:event];
 if(_rail&&(event.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|
     NSEventModifierFlagOption))==NSEventModifierFlagOption&&
     (event.keyCode==123||event.keyCode==124)){
   NSInteger index=((GalleryPage*)self.contentView).place+(event.keyCode==123?-1:1);
   if(index>=garden::walk::Entrance&&index<=garden::walk::Dining)[self visit:garden::walk::Place(index) animated:YES];
   return YES;
 }
 if(!(event.modifierFlags&(NSEventModifierFlagCommand|NSEventModifierFlagControl|NSEventModifierFlagOption))){
   switch(event.keyCode){
    case 123:case 124:case 125:case 126:{
     if(_seaside){
       BOOL tea=event.keyCode==123||event.keyCode==126;
       for(CharacterCard *tile in _cards)if(((GardenCard*)tile).tea==tea)[self selectIndex:tile.tag];
       return YES;
     }
     NSInteger step=event.keyCode==123?-1:event.keyCode==124?1:event.keyCode==125?2:-2;
     [self selectIndex:_selected<0?(event.keyCode==124?1:0):_selected+step];return YES;
    }
    case 53:[self cancelOperation:nil];return YES;
    case 36:case 76:[self accept:nil];return YES;
   }
 }
 return [super performKeyEquivalent:event];
}
@end
