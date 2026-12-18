#import <AppKit/AppKit.h>
#include "Render.hpp"
#include <memory>
#include "Actions.hpp"
using namespace tea;
@class Companion;
@interface CharacterView : MTKView
@property(weak) Companion *host;
@property NSPoint startMouse, startOrigin;
@property BOOL down, dragged, caught;
@end
@interface Companion : NSObject <NSApplicationDelegate, MTKViewDelegate, NSMenuDelegate> {
 @public
 std::unique_ptr<Renderer> renderer;
 Animator motion;
 HopPlayer hop;
 ActionPlayer daily;
 NSMenu *gestures;
 double testPeak,testDrift;
 Pose screenPose;
 GestureHandoff release;
 BOOL placing;
 NSPanel *window;
 CharacterView *view;
 NSMenu *actions;
 NSStatusItem *status;
 NSTimer *hitTimer;
 BOOL through, selftest, openedMenu;
 int sizeIndex,drawCount;
 double clockTime,lastClosingWave;
}
-(void)clicked:(BOOL)wink;
-(void)popup:(NSEvent*)e;
-(void)clamp;
-(void)savePlacement;
-(BOOL)cancelJump;
-(void)startJump;
-(void)play:(tea::Action)index;
-(void)endDaily;
@end

@implementation CharacterView
-(BOOL)acceptsFirstMouse:(NSEvent*)event {return YES;}
-(BOOL)mouseDownCanMoveWindow{return NO;}
-(void)mouseDown:(NSEvent*)e{
 if(e.modifierFlags&NSEventModifierFlagControl){[self.host popup:e];return;}
 Companion *pet=self.host;
 self.caught=pet&&[pet cancelJump];
 self.down=YES;self.dragged=NO;self.startMouse=NSEvent.mouseLocation;self.startOrigin=self.window.frame.origin;
}
-(void)mouseDragged:(NSEvent*)e{
 if(!self.down)return;
 NSPoint now=NSEvent.mouseLocation;double dx=now.x-self.startMouse.x,dy=now.y-self.startMouse.y;
 if(!self.dragged&&hypot(dx,dy)<3)return;
 self.dragged=YES;
 [self.window setFrameOrigin:NSMakePoint(self.startOrigin.x+dx,self.startOrigin.y+dy)];
}
-(void)mouseUp:(NSEvent*)e{
 if(!self.down)return;
 self.down=NO;
 if(self.dragged){[self.host clamp];[self.host savePlacement];}
 else if(self.caught)return;
 else if(e.clickCount>=2&&!(e.modifierFlags&NSEventModifierFlagOption))[self.host play:tea::Action::Pout];
 else [self.host clicked:(e.modifierFlags&NSEventModifierFlagOption)!=0];
}
-(void)rightMouseDown:(NSEvent*)e{[self.host popup:e];}
@end
enum Choice {Once=1,Smile,Auto,Continuous,Calm,Follow,Pass,Pin,Pause,Home,Hide,End,Jump,Occasional,ShowBoard,Small=20,Medium,Large,Huge,DailyStart=40};
static const int heights[]={196,280,392,518};
@implementation Companion
-(NSMenuItem*)add:(NSMenu*)menu name:(NSString*)name tag:(int)tag symbol:(NSString*)icon{
 NSMenuItem *item=[[NSMenuItem alloc]initWithTitle:name action:@selector(choose:) keyEquivalent:@""];
 item.target=self;item.tag=tag;
 if(icon)item.image=[NSImage imageWithSystemSymbolName:icon accessibilityDescription:nil];
 [menu addItem:item];return item;
}
-(void)makeMenu {
 actions=[NSMenu new];actions.autoenablesItems=NO;actions.delegate=self;
 if (@available(macOS 14.0, *)) [actions addItem:[NSMenuItem sectionHeaderWithTitle:@"明前奶绿  ·  春秋常服"]];
 [self add:actions name:@"摇头晃脑" tag:Once symbol:@"music.note"];
 [self add:actions name:@"眨眼打招呼" tag:Smile symbol:@"sparkles"];
 [self add:actions name:@"原地小跳" tag:Jump symbol:@"arrow.up"];
 gestures=[[NSMenu alloc]initWithTitle:@"日常动作"];gestures.autoenablesItems=NO;
 NSArray *symbols=@[@"eyeglasses",@"moon.zzz",@"cup.and.saucer",@"leaf",@"questionmark.bubble",@"cloud.bolt",@"hand.wave"];
 for(int i=0;i<ActionPlayer::count;i++){
   auto item=[self add:gestures name:[NSString stringWithUTF8String:clips[i].title] tag:DailyStart+i symbol:symbols[i]];
   if(i==int(tea::Action::Pout))item.toolTip=@"也可以双击奶绿";
 }
 NSMenuItem *more=[[NSMenuItem alloc]initWithTitle:@"日常动作" action:nil keyEquivalent:@""];
 more.image=[NSImage imageWithSystemSymbolName:@"sparkle" accessibilityDescription:nil];
 more.submenu=gestures;[actions addItem:more];
 [actions addItem:NSMenuItem.separatorItem];
 [self add:actions name:@"自然待机" tag:Auto symbol:nil];
 [self add:actions name:@"持续摇头" tag:Continuous symbol:nil];
 [self add:actions name:@"安静待机" tag:Calm symbol:nil];
 [actions addItem:NSMenuItem.separatorItem];
 [self add:actions name:@"待机时随机做动作" tag:Occasional symbol:nil].toolTip=@"只在自然待机时生效，鼓脸需要双击或点菜单";
 [self add:actions name:@"跟随鼠标看" tag:Follow symbol:nil];
 [self add:actions name:@"保持置顶" tag:Pin symbol:nil];
 [self add:actions name:@"鼠标穿透" tag:Pass symbol:nil].toolTip=@"从菜单栏的叶子图标可关闭穿透";
 NSMenu *sizes=[[NSMenu alloc]initWithTitle:@"显示大小"];sizes.delegate=self;
 for(int i=0;i<4;i++)[self add:sizes name:@[@"小号",@"标准",@"大号",@"特大"][i] tag:Small+i symbol:nil];
 NSMenuItem *sizeItem=[[NSMenuItem alloc]initWithTitle:@"显示大小" action:nil keyEquivalent:@""];
 sizeItem.submenu=sizes;[actions addItem:sizeItem];
 [self add:actions name:@"回到屏幕右下角" tag:Home symbol:@"arrow.down.right.square"];
 [actions addItem:NSMenuItem.separatorItem];
 [self add:actions name:@"打开花店弹幕机" tag:ShowBoard symbol:@"bubble.left.and.bubble.right.fill"];
 [self add:actions name:@"暂停动作" tag:Pause symbol:@"pause"];
 [self add:actions name:@"隐藏奶绿" tag:Hide symbol:@"eye.slash"];
 [self add:actions name:@"退出明前奶绿" tag:End symbol:@"power"];
 status=[NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength];
 status.button.image=[NSImage imageWithSystemSymbolName:@"leaf.fill" accessibilityDescription:@"明前奶绿"];
 if(!status.button.image)status.button.title=@"绿";
 status.button.toolTip=@"明前奶绿 · 单击摇头，双击鼓脸，按住拖动，右键选动作";
 status.menu=actions;
}
-(void)menuNeedsUpdate:(NSMenu*)m{
 for(NSMenuItem *item in m.itemArray){
  switch(item.tag){
   case Occasional:item.state=daily.occasional;break;
   case Auto:item.state=!motion.constant&&!motion.calm;break;
   case Continuous:item.state=motion.constant;break;
   case Calm:item.state=motion.calm;break;
   case Follow:item.state=motion.follow;break;
   case Pin:item.state=window.level==NSFloatingWindowLevel;break;
   case Pass:item.state=through;break;
   case Pause:item.title=motion.paused?@"继续动作":@"暂停动作";item.image=[NSImage imageWithSystemSymbolName:motion.paused?@"play":@"pause" accessibilityDescription:nil];break;
   case Hide:item.title=window.isVisible?@"隐藏奶绿":@"显示奶绿";break;
   default:if(item.tag>=Small&&item.tag<=Huge)item.state=item.tag==Small+sizeIndex;break;
  }
 }
}
-(void)menuWillOpen:(NSMenu*)menu{if(menu==actions)openedMenu=YES;}
-(void)menuDidClose:(NSMenu*)menu{if(menu==actions){openedMenu=NO;clockTime=CACurrentMediaTime();}}
-(void)popup:(NSEvent*)e{
 if(!through)[NSMenu popUpContextMenu:actions withEvent:e forView:view];
}
-(void)clamp{
 NSRect safe=(window.screen?:NSScreen.mainScreen).visibleFrame;
 auto f=window.frame;
 [window setFrameOrigin:NSMakePoint(MAX(NSMinX(safe),MIN(f.origin.x,NSMaxX(safe)-f.size.width)),MAX(NSMinY(safe),MIN(f.origin.y,NSMaxY(safe)-f.size.height)))];
}
-(void)resize:(int)index atHome:(BOOL)home{
 [self cancelJump];
 sizeIndex=index;
 auto safe=(home?NSScreen.mainScreen:(window.screen?:NSScreen.mainScreen)).visibleFrame;
 double h=MIN(heights[sizeIndex],safe.size.height),w=round(h*4/7);
 auto f=window.frame;
 double x=home?NSMaxX(safe)-w-22:NSMidX(f)-w/2,y=home?NSMinY(safe)+10:NSMinY(f);
 [window setFrame:NSMakeRect(round(x),round(y),w,h) display:YES];
 [self clamp];
}
-(void)syncPlayback {
 clockTime=CACurrentMediaTime();view.paused=motion.paused||!window.isVisible;
 view.preferredFramesPerSecond=motion.calm&&!hop.active&&!daily.active()?30:60;
}
// Only cache a settled frame. Ignore an unavailable display at the next launch.
-(void)savePlacement {
 if(!selftest && !hop.active && window)
  [NSUserDefaults.standardUserDefaults setObject:NSStringFromRect(window.frame) forKey:@"desktopFrame"];
}
-(void)restorePlacement {
 if(selftest)return;
 NSArray<NSString*> *args=NSProcessInfo.processInfo.arguments;
 NSUInteger i=[args indexOfObject:@"--restore-placement"];
 BOOL handoff=(i!=NSNotFound && i+3<args.count);
 NSRect f;
 if(handoff){
   CGFloat x=args[i+1].doubleValue,top=args[i+2].doubleValue,h=args[i+3].doubleValue;
   f=NSMakeRect(x,NSMaxY(NSScreen.screens.firstObject.frame)-top-h,round(h*4/7),h);
 }else{
   NSString *saved=[NSUserDefaults.standardUserDefaults stringForKey:@"desktopFrame"];
   if(!saved.length)return;
   f=NSRectFromString(saved);
 }
 if(!std::isfinite(f.origin.x)||!std::isfinite(f.origin.y))return;
 for(int k=0;k<4;k++)if(f.size.height==heights[k] && f.size.width==round(heights[k]*4./7)){
   for(NSScreen *s in NSScreen.screens)if(NSContainsRect(s.visibleFrame,f)){
     sizeIndex=k;[window setFrame:f display:YES];if(handoff)[self savePlacement];return;
   }
 }
}
-(BOOL)cancelJump {
 if(!hop.active)return NO;
 hop.stop();[window setFrameOrigin:NSMakePoint(NSMinX(window.frame),hop.floor)];
 release.begin(screenPose,motion.pose);
 motion.paused=false;[self syncPlayback];
 return YES;
}
-(void)endDaily {
 if(daily.active()){
   release.begin(screenPose,motion.pose,&daily);
   daily.stop();
 }else daily.resetDelay();
}
-(void)play:(tea::Action)index {
 [self cancelJump];[self endDaily];
 motion.paused=false;motion.lastTap=motion.smileAt=-20;
 daily.play(index);
 if(!window.isVisible)[window orderFrontRegardless];
 [self syncPlayback];
}
// A single local cue. It never carries a task, a chat title or a command.
-(void)closingTime:(NSNotification*)note {
 if(!window.isVisible||motion.paused||view.down||openedMenu||hop.active||placing)return;
 if(!selftest&&NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)return;
 const double now=CACurrentMediaTime();
 if(lastClosingWave>0&&now-lastClosingWave<4)return;
 lastClosingWave=now;
 [self play:tea::Action::Wave];
}
-(void)startJump {
 [self cancelJump];[self endDaily];[self clamp];
 NSRect safe=(window.screen?:NSScreen.mainScreen).visibleFrame;
 auto f=window.frame;
 hop.start(NSMinY(f),NSMaxY(safe)-NSMaxY(f),f.size.height);
 motion.paused=false;motion.lastTap=motion.smileAt=-20;
 if(!window.isVisible)[window orderFrontRegardless];
 [self syncPlayback];
}
-(void)clicked:(BOOL)wink{
 [self cancelJump];[self endDaily];
 motion.paused=false;
 if(wink){motion.constant=false;motion.lastTap=-20;motion.wink();}
 else {motion.sway();if(motion.constant)motion.constant=false;}
 [window orderFrontRegardless];[self syncPlayback];
}
-(void)showCompanion:(NSNotification*)note {
 [NSApp unhideWithoutActivation];[window orderFrontRegardless];[self syncPlayback];
}
-(void)openBoard {
 NSString *identifier=@"io.github.nailv-desktop.taskbubbles";
 if([NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].count){
   [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"io.github.nailv-desktop.taskbubbles.show"
    object:@"io.github.nailv-desktop.together" userInfo:nil deliverImmediately:YES];
   return;
 }
 NSURL *sibling=[NSBundle.mainBundle.bundleURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:@"花店弹幕机.app"];
 NSURL *installed=[NSURL fileURLWithPath:@"/Applications/花店桌宠与弹幕机.app/Contents/Helpers/花店弹幕机.app"];
 void (^failure)(void)=^{
   NSAlert *a=[NSAlert new];a.messageText=@"无法打开花店弹幕机";
   a.informativeText=@"请打开「花店桌宠与弹幕机」，或把两个独立应用放在同一文件夹。";[a runModal];
 };
 for(NSURL *url in @[sibling,installed]){
   NSBundle *app=[NSBundle bundleWithURL:url];
   if(![app.bundleIdentifier isEqualToString:identifier]||![app.executableURL.lastPathComponent isEqualToString:@"NailvTasks"])continue;
   NSWorkspaceOpenConfiguration *cfg=NSWorkspaceOpenConfiguration.configuration;
   cfg.activates=NO;cfg.addsToRecentItems=NO;cfg.arguments=@[@"--show-companions"];
   [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:cfg completionHandler:^(NSRunningApplication *target,NSError *err){
     if(!target||err)dispatch_async(dispatch_get_main_queue(),failure);
   }];
   return;
 }
 failure();
}
-(void)choose:(NSMenuItem*)s{
 if(s.tag>=DailyStart&&s.tag<DailyStart+ActionPlayer::count){
   [self play:tea::Action(s.tag-DailyStart)];return;
 }
 switch(s.tag){
  case ShowBoard:[self openBoard];return;
  case Occasional:daily.occasional=!daily.occasional;if(daily.occasional)daily.wait=13.5;break;
  case Jump:[self startJump];return;
  case Once:[self clicked:NO];return;
  case Smile:[self clicked:YES];return;
  case Auto:case Continuous:case Calm:
   [self cancelJump];[self endDaily];motion.paused=false;motion.constant=s.tag==Continuous;motion.calm=s.tag==Calm;
   motion.lastTap=motion.smileAt=-20;[window orderFrontRegardless];break;
  case Follow:motion.follow=!motion.follow;break;
  case Pin:window.level=window.level==NSFloatingWindowLevel?NSNormalWindowLevel:NSFloatingWindowLevel;break;
  case Pass:through=!through;window.ignoresMouseEvents=through;break;
  case Pause:motion.paused=!motion.paused;break;
  case Home:[self resize:sizeIndex atHome:YES];[self savePlacement];[window orderFrontRegardless];break;
  case Hide:if(window.isVisible)[window orderOut:nil];else [window orderFrontRegardless];break;
  case End:[NSApp terminate:nil];return;
  default:if(s.tag>=Small&&s.tag<=Huge){[self resize:int(s.tag-Small) atHome:NO];[self savePlacement];}break;
 }
 [self syncPlayback];
}
-(void)pointer:(NSTimer*)sender {
 if(!window.isVisible||view.down||openedMenu)return;
 auto m=NSEvent.mouseLocation;auto f=window.frame;
 BOOL skip=through||!renderer->hit((m.x-f.origin.x)/f.size.width,(m.y-f.origin.y)/f.size.height);
 if(window.ignoresMouseEvents!=skip)window.ignoresMouseEvents=skip;
}
-(void)mtkView:(MTKView*)v drawableSizeWillChange:(CGSize)size{}
-(void)drawInMTKView:(MTKView*)v {
 @autoreleasepool{
  if(!renderer||placing)return;
  auto now=CACurrentMediaTime();double dt=now-clockTime;clockTime=now;
  auto f=window.frame;auto m=NSEvent.mouseLocation;
  double dx=m.x-NSMidX(f),dy=m.y-(NSMinY(f)+f.size.height*.711);
  double limit=MAX(135.,f.size.height*.83);
  double q=std::sqrt(dx*dx+dy*dy+limit*limit);
  dt=std::clamp(dt,0.,.075);
  if(openedMenu||motion.paused)dt=0.;
  motion.step(dt,dx/q,dy/q,daily.active()||hop.active);
  const bool active=hop.active;
  daily.idle(dt,motion,!active&&!view.down&&release.remaining()<=0&&window.isVisible);
  const bool acting=daily.active();
  // Hold the first, neutral frame until the previous hand can let go.
  double motionDt=release.nextStep(dt);
  screenPose=active?hop.tick(motionDt,motion.pose):daily.tick(motionDt,motion.pose);
  if(acting&&!daily.active())[self syncPlayback];
  if(release.remaining()>0)screenPose=release.tick(dt,screenPose);
  if(active){
    const double scale=window.backingScaleFactor;
    NSPoint here=NSMakePoint(NSMinX(f),hop.active?round(hop.y*scale)/scale:hop.floor);
    if(!NSEqualPoints(here,f.origin)){
      placing=YES;[window setFrameOrigin:here];placing=NO;
    }
    if(selftest){
      testPeak=std::max(testPeak,NSMinY(window.frame)-hop.floor);
      testDrift=std::max(testDrift,std::abs(NSMinX(window.frame)-NSMinX(f)));
    }
    if(!hop.active)[self syncPlayback];
  }
  id<CAMetalDrawable> draw=v.currentDrawable;if(!draw)return;
  auto buffer=renderer->render(draw.texture,screenPose,draw);
  if(selftest&&drawCount==0){[buffer waitUntilCompleted];if(buffer.error){NSLog(@"%@",buffer.error);exit(2);}}
  drawCount++;
 }
}
-(BOOL)applicationShouldHandleReopen:(NSApplication*)app hasVisibleWindows:(BOOL)visible{
 [window orderFrontRegardless];[self syncPlayback];return YES;
}
-(void)applicationDidChangeScreenParameters:(NSNotification*)n{if(window){[self cancelJump];[self clamp];[self syncPlayback];}}
-(void)applicationDidFinishLaunching:(NSNotification*)n{
 selftest=[NSProcessInfo.processInfo.arguments containsObject:@"--selftest"];
 auto dev=MTLCreateSystemDefaultDevice();
 NSString *dir=[NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"Nailv"];
 try{renderer=std::make_unique<Renderer>(dir,dev);}
 catch(const std::exception &e){
  NSLog(@"Startup failed: %s",e.what());
  if(!selftest){NSAlert *a=[NSAlert new];a.messageText=@"奶绿启动失败";a.informativeText=[NSString stringWithUTF8String:e.what()];[a runModal];}
  exit(1);
 }
 window=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,160,280) styleMask:NSWindowStyleMaskNonactivatingPanel|NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
 window.title=@"明前奶绿";window.opaque=NO;window.backgroundColor=NSColor.clearColor;
 window.level=NSFloatingWindowLevel;window.hasShadow=NO;window.hidesOnDeactivate=NO;
 window.releasedWhenClosed=NO;window.movableByWindowBackground=NO;window.animationBehavior=NSWindowAnimationBehaviorNone;
 window.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary|NSWindowCollectionBehaviorIgnoresCycle|NSWindowCollectionBehaviorStationary;
 view=[[CharacterView alloc]initWithFrame:NSMakeRect(0,0,160,280) device:dev];view.host=self;
 view.wantsLayer=YES;view.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
 view.colorPixelFormat=MTLPixelFormatBGRA8Unorm;view.framebufferOnly=YES;
 view.layer.opaque=NO;view.layer.backgroundColor=NSColor.clearColor.CGColor;
 view.clearColor=MTLClearColorMake(0,0,0,0);view.enableSetNeedsDisplay=NO;view.autoResizeDrawable=YES;
 window.contentView=view;[self resize:1 atHome:YES];[self restorePlacement];[self makeMenu];
 if(selftest)window.alphaValue=.05;
 [window orderFrontRegardless];view.delegate=self;[self syncPlayback];
 daily.state=arc4random()|1u;motion.lastTap=.8;
 if(!selftest){
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(showCompanion:)
     name:@"io.github.nailv-desktop.teatime.show" object:@"io.github.nailv-desktop.together"
     suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(closingTime:)
     name:@"io.github.nailv-desktop.taskbubbles.clockOut" object:@"io.github.nailv-desktop.taskbubbles"
     suspensionBehavior:NSNotificationSuspensionBehaviorDrop];
 }
 hitTimer=[NSTimer scheduledTimerWithTimeInterval:1./45 target:self selector:@selector(pointer:) userInfo:nil repeats:YES];
 if(selftest){
  const NSPoint start=window.frame.origin;
  [self choose:[actions itemWithTag:Jump]];
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(1.8*NSEC_PER_SEC)),dispatch_get_main_queue(),^{
    BOOL passed=self->drawCount>=8&&self->window.isVisible&&!self->window.isOpaque&&!self->view.layer.isOpaque;
    passed&=!self->hop.active&&self->testPeak>10&&self->testDrift==0&&NSEqualPoints(start,self->window.frame.origin);
    passed&=[[self->actions itemWithTag:Jump].title isEqualToString:@"原地小跳"];
    [self choose:[self->actions itemWithTag:Pause]];
    passed&=self->motion.paused&&self->view.paused;
    [self choose:[self->actions itemWithTag:Pause]];
    NSPoint at=self->window.frame.origin;
    // Events go only to the test view. No system mouse events are posted.
    NSEvent *(^click)(NSEventType,NSEventModifierFlags)=^NSEvent *(NSEventType type,NSEventModifierFlags flags){
      return [NSEvent mouseEventWithType:type location:NSMakePoint(80,170) modifierFlags:flags timestamp:0 windowNumber:self->window.windowNumber context:nil eventNumber:0 clickCount:1 pressure:1];
    };
    [self choose:[self->actions itemWithTag:Jump]];
    passed&=self->hop.active;
    [self->view mouseDown:click(NSEventTypeLeftMouseDown,0)];
    [self->view mouseUp:click(NSEventTypeLeftMouseUp,0)];
    passed&=!self->hop.active&&NSEqualPoints(at,self->window.frame.origin);
    [self->view mouseDown:click(NSEventTypeLeftMouseDown,NSEventModifierFlagShift)];
    [self->view mouseUp:click(NSEventTypeLeftMouseUp,NSEventModifierFlagShift)];
    passed&=!self->hop.active&&self->motion.lastTap==self->motion.time&&NSEqualPoints(at,self->window.frame.origin);
    [self->view mouseDown:click(NSEventTypeLeftMouseDown,0)];
    self->view.startMouse=NSMakePoint(NSEvent.mouseLocation.x+36,NSEvent.mouseLocation.y);
    [self->view mouseDragged:click(NSEventTypeLeftMouseDragged,0)];
    [self->view mouseUp:click(NSEventTypeLeftMouseUp,0)];
    passed&=!self->hop.active&&self->view.dragged;
    passed&=self->gestures.numberOfItems==ActionPlayer::count;
    passed&=[[self->actions itemWithTag:ShowBoard].title isEqualToString:@"打开花店弹幕机"];
    [self choose:[self->actions itemWithTag:Hide]];
    passed&=!self->window.isVisible;
    [self showCompanion:nil];
    passed&=self->window.isVisible;
    for(int i=0;i<ActionPlayer::count;i++){
      NSMenuItem *item=[self->gestures itemWithTag:DailyStart+i];
      passed&=item!=nil&&item.target==self;
      [self choose:item];
      passed&=self->daily.current==i&&!self->hop.active;
    }
    [self choose:[self->actions itemWithTag:Occasional]];
    passed&=!self->daily.occasional;
    [self choose:[self->actions itemWithTag:Occasional]];
    passed&=self->daily.occasional;
    NSEvent *twice=[NSEvent mouseEventWithType:NSEventTypeLeftMouseUp location:NSMakePoint(80,170) modifierFlags:0 timestamp:0 windowNumber:self->window.windowNumber context:nil eventNumber:0 clickCount:2 pressure:1];
    [self->view mouseDown:click(NSEventTypeLeftMouseDown,0)];
    [self->view mouseUp:twice];
    passed&=self->daily.current==int(tea::Action::Pout);
    [self choose:[self->actions itemWithTag:Jump]];
    passed&=!self->daily.active()&&self->hop.active;
    [self cancelJump];
    passed&=self->renderer->hit(.5,.75)&&!self->renderer->hit(.015,.98);
    for(int cmd:{(int)Continuous,(int)Calm,(int)Auto,(int)Pass,(int)Pass,(int)Smile,(int)Once,(int)Pause,(int)Pause,(int)Hide,(int)Hide})
     [self choose:[self->actions itemWithTag:cmd]];
    passed&=self->window.isVisible&&!self->through&&!self->motion.paused&&!self->motion.constant;
    [self choose:[self->actions itemWithTag:Pause]];
    [self closingTime:nil];
    passed&=self->motion.paused&&!self->daily.active();
    [self choose:[self->actions itemWithTag:Pause]];
    [self closingTime:nil];
    passed&=self->daily.current==int(tea::Action::Wave);
    const double firstCue=self->lastClosingWave;
    [self closingTime:nil];
    passed&=firstCue==self->lastClosingWave&&firstCue>0;
    fprintf(stderr,"Closing-time wave, pause and duplicate checks %s\n",passed?"passed":"failed");
    fprintf(stderr,"app test %s, frames=%d, in-place hop (%.1f pt, x drift %.1f), drag, pause, click, double click, 7 actions, idle toggle, transparent panel and menu\n",passed?"passed":"failed",self->drawCount,self->testPeak,self->testDrift);
    if(!passed)exit(3);[NSApp terminate:nil];
  });
 }
}
-(void)applicationWillTerminate:(NSNotification*)n{
 [NSDistributedNotificationCenter.defaultCenter removeObserver:self];
 [hitTimer invalidate];view.paused=YES;[NSStatusBar.systemStatusBar removeStatusItem:status];
}
@end
int main(int argc,char**argv) {
 @autoreleasepool{
   NSApplication *app=[NSApplication sharedApplication];
   [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
   Companion *delegate=[Companion new];app.delegate=delegate;
   [app run];(void)delegate;
 }
 return 0;
}
