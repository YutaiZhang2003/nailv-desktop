#import <AppKit/AppKit.h>
#include "Render.hpp"
#include <memory>
#include "Actions.hpp"
#include "PetShortcuts.hpp"
enum class BoardDestination { Show, Settings, Butler, Calendar };
using namespace tea;
enum Choice {Once=1,Smile,Auto,Continuous,Calm,Follow,Pass,Pin,Pause,Home,Hide,End,Jump,Occasional,ShowBoard,Settings,Small=20,Medium,Large,Huge,DailyStart=40,PolishGlasses=DailyStart+ActionPlayer::count,EchoBubble,HairTuck,RestCheek,ScrollPhone,SceneStart=60,Tour=SceneStart+sceneCount,StopScene,AmbientScenes};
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
 NSMenu *gestures,*scenarios;
 ScenePlayer theatre;
 NSInteger afterScene;
 BOOL mixScenes;
 int untilScene,lastScene;
 Scene lastGesture;
 double testPeak,testDrift;
 Pose screenPose;
 GestureHandoff release;
 BOOL placing;
 NSPanel *window;
 CharacterView *view;
 PetSurface *surface;
 NSMenu *actions;
 NSStatusItem *status;
 NSTimer *hitTimer;
 BOOL through, selftest, openedMenu;
 int sizeIndex,drawCount;
 double clockTime,lastClosingWave;
 NSString *nextReaction;
 double nextReactionUntil,lastReaction;
}
-(void)clicked:(BOOL)wink;
-(void)popup:(NSEvent*)e;
-(void)clamp;
-(void)savePlacement;
-(BOOL)cancelJump;
-(void)startJump;
-(void)request:(NSInteger)tag;
-(void)storeOption:(NSInteger)tag;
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
 else if(e.clickCount>=2&&!(e.modifierFlags&NSEventModifierFlagOption))[self.host request:DailyStart+int(tea::Action::Pout)];
 else [self.host request:(e.modifierFlags&NSEventModifierFlagOption)?Smile:Once];
}
-(void)rightMouseDown:(NSEvent*)e{[self.host popup:e];}
@end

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
   if(i==int(tea::Action::AdjustGlasses))
     [self add:gestures name:@"擦眼镜" tag:PolishGlasses symbol:@"sparkles"].toolTip=@"摘下眼镜，用眼镜布擦净两片镜片再戴好";
   if(i==int(tea::Action::Pout))item.toolTip=@"也可以双击奶绿";
 }
 [self add:gestures name:@"不许复读！" tag:EchoBubble symbol:@"bubble.left.and.bubble.right"].toolTip=@"把「本质上来说」一个一个戳破";
 [self add:gestures name:@"整理刘海" tag:HairTuck symbol:@"comb"].toolTip=@"把碎发轻轻拨到耳边";
 [self add:gestures name:@"撑脸发呆" tag:RestCheek symbol:@"cloud"].toolTip=@"托着脸走神一会儿";
 [self add:gestures name:@"低头玩手机" tag:ScrollPhone symbol:@"iphone"].toolTip=@"刷两下手机，看到有趣的东西偷笑";
 NSMenuItem *more=[[NSMenuItem alloc]initWithTitle:@"日常动作" action:nil keyEquivalent:@""];
 more.image=[NSImage imageWithSystemSymbolName:@"sparkle" accessibilityDescription:nil];
 more.submenu=gestures;[actions addItem:more];
 scenarios=[[NSMenu alloc]initWithTitle:@"场景动作"];scenarios.autoenablesItems=NO;scenarios.delegate=self;
 NSArray *icons=@[@"umbrella",@"leaf",@"gamecontroller",@"music.mic",@"sparkles",@"figure.strengthtraining.traditional",@"soccerball",@"book.closed",@"message.fill"];
 for(int i=0;i<sceneCount;i++)[self add:scenarios name:[NSString stringWithUTF8String:sceneNames[i]] tag:SceneStart+i symbol:icons[i]];
 [scenarios addItem:NSMenuItem.separatorItem];
 [self add:scenarios name:@"依次播放九个场景" tag:Tour symbol:@"play.circle"];
 [self add:scenarios name:@"结束场景" tag:StopScene symbol:@"stop.circle"];
 [self add:scenarios name:@"待机时偶尔进入场景" tag:AmbientScenes symbol:nil].toolTip=@"自然待机并开启随机动作时，每隔两三个日常动作播放一个场景";
 NSMenuItem *sceneMenu=[[NSMenuItem alloc]initWithTitle:@"场景动作" action:nil keyEquivalent:@""];
 sceneMenu.image=[NSImage imageWithSystemSymbolName:@"theatermasks" accessibilityDescription:nil];
 sceneMenu.submenu=scenarios;[actions addItem:sceneMenu];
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
 [self add:actions name:@"花店设置…" tag:Settings symbol:@"gearshape"].keyEquivalent=@",";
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
  if(item.tag>=SceneStart&&item.tag<Tour){
   item.state=theatre.active()&&!theatre.closing()&&item.tag==SceneStart+int(theatre.frame.id);
   continue;
  }
  switch(item.tag){
   case Tour:item.state=theatre.tour;break;
   case StopScene:item.enabled=theatre.active();break;
   case AmbientScenes:item.state=mixScenes;break;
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
-(void)menuWillOpen:(NSMenu*)menu{
 if(menu==actions){
   openedMenu=YES;
   [surface updatePointer:NSZeroPoint time:CACurrentMediaTime() enabled:NO];
 }
}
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
 view.preferredFramesPerSecond=motion.calm&&!hop.active&&!daily.active()&&!theatre.active()?30:60;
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
 if(!window.isVisible||motion.paused||view.down||openedMenu||hop.active||placing||theatre.active())return;
 if(!selftest&&NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)return;
 const double now=CACurrentMediaTime();
 if(lastClosingWave>0&&now-lastClosingWave<4)return;
 lastClosingWave=now;
 [self play:tea::Action::Wave];
}
// The board sends a fixed cue, never a message or a task. Don't interrupt
// a hand pose, a manual scene, a drag, or a user's quiet/paused setting.
-(void)deskReaction:(NSNotification*)note {
 NSString *cue=note.userInfo[@"cue"];
 if(![cue isKindOfClass:NSString.class]||
    ![@[@"think",@"note",@"done",@"tea",@"sleep",@"pout",@"hello",@"message",@"smile",@"paper"] containsObject:cue])return;
 if(!window.isVisible||motion.paused||motion.calm||view.down||openedMenu||placing||
    (theatre.active()&&!theatre.frame.desk)||NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)return;
 if(self->nextReaction&&[cue isEqual:@"think"])return;
 nextReaction=[cue copy];nextReactionUntil=CACurrentMediaTime()+5.6;
}
-(void)deliverReaction:(double)now {
 if(!nextReaction)return;
 if(now>nextReactionUntil||motion.paused||motion.calm||!window.isVisible||view.down||placing||
    NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){nextReaction=nil;return;}
 if(openedMenu||hop.active||theatre.active()||daily.active()||release.remaining()>0||now-lastReaction<1.2)return;
 NSString *cue=nextReaction;nextReaction=nil;lastReaction=now;
 if([cue isEqual:@"note"]||[cue isEqual:@"paper"]||[cue isEqual:@"message"]){
   motion.lastTap=motion.smileAt=-20;daily.resetDelay();
   theatre.deskCue([cue isEqual:@"message"]?Scene::Reply:Scene::Book);
   [self syncPlayback];
 }else if([cue isEqual:@"done"])[self startJump];
 else if([cue isEqual:@"smile"])motion.wink();
 else [self play:[cue isEqual:@"tea"]?Action::MilkTea:
        [cue isEqual:@"sleep"]?Action::Doze:[cue isEqual:@"pout"]?Action::Pout:
        [cue isEqual:@"hello"]?Action::Wave:Action::Ponder];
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
 BOOL continuous=motion.constant;
 if(wink){motion.constant=false;motion.lastTap=-20;motion.wink();}
 else {motion.sway();if(motion.constant)motion.constant=false;}
 if(continuous)[self storeOption:Auto];
 [window orderFrontRegardless];[self syncPlayback];
}
-(void)showCompanion:(NSNotification*)note {
 [NSApp unhideWithoutActivation];[window orderFrontRegardless];[self syncPlayback];
}
// Both menus use the pet's own preferences. Cross-process notifications
// are just invalidations, never arbitrary keys or values to apply.
-(void)storeOption:(NSInteger)tag {
 if(selftest)return;
 NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
 switch(tag){
  case Auto:case Continuous:case Calm:[prefs setInteger:tag-Auto forKey:@"idleMode"];break;
  case Occasional:[prefs setBool:daily.occasional forKey:@"randomActions"];break;
  case AmbientScenes:[prefs setBool:mixScenes forKey:@"mixScenes"];break;
  case Follow:[prefs setBool:motion.follow forKey:@"followPointer"];break;
  case Pin:[prefs setBool:window.level==NSFloatingWindowLevel forKey:@"keepOnTop"];break;
  case Pass:[prefs setBool:through forKey:@"clickThrough"];break;
  case Small:case Medium:case Large:case Huge:[prefs setInteger:sizeIndex forKey:@"petSize"];break;
  default:return;
 }
 [prefs synchronize];
 [NSDistributedNotificationCenter.defaultCenter postNotificationName:@"io.github.nailv-desktop.teatime.changed"
   object:@"io.github.nailv-desktop.teatime" userInfo:nil deliverImmediately:YES];
}
-(void)loadOptions:(NSNotification*)note {
 if(selftest)return;
 NSUserDefaults *prefs=NSUserDefaults.standardUserDefaults;
 if(note)[prefs synchronize];
 NSInteger size=[prefs integerForKey:@"petSize"];
 if([prefs objectForKey:@"petSize"] && size>=0 && size<4 && size!=sizeIndex){
   BOOL paused=motion.paused;
   [self resize:(int)size atHome:NO];[self savePlacement];
   motion.paused=paused;
 }
 NSInteger mode=[prefs integerForKey:@"idleMode"];
 motion.constant=mode==1;motion.calm=mode==2;
 motion.follow=[prefs boolForKey:@"followPointer"];
 window.level=[prefs boolForKey:@"keepOnTop"]?NSFloatingWindowLevel:NSNormalWindowLevel;
 through=[prefs boolForKey:@"clickThrough"];
 window.ignoresMouseEvents=through;
 if(!daily.occasional && [prefs boolForKey:@"randomActions"])daily.wait=13.5;
 daily.occasional=[prefs boolForKey:@"randomActions"];
 if(mixScenes!=[prefs boolForKey:@"mixScenes"])untilScene=3;
 mixScenes=[prefs boolForKey:@"mixScenes"];
 [self syncPlayback];
}
-(void)openBoard:(BoardDestination)destination {
 NSString *identifier=@"io.github.nailv-desktop.taskbubbles";
 NSString *name;
 switch(destination){
   case BoardDestination::Show:name=@"show";break;
   case BoardDestination::Settings:name=@"settings";break;
   case BoardDestination::Butler:name=@"butler";break;
   case BoardDestination::Calendar:name=@"calendar";break;
 }
 if([NSRunningApplication runningApplicationsWithBundleIdentifier:identifier].count){
   [NSDistributedNotificationCenter.defaultCenter postNotificationName:[NSString stringWithFormat:@"%@.%@",identifier,name]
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
   cfg.activates=NO;cfg.addsToRecentItems=NO;cfg.arguments=@[destination==BoardDestination::Show?@"--show-companions":[@"--" stringByAppendingString:name]];
   [NSWorkspace.sharedWorkspace openApplicationAtURL:url configuration:cfg completionHandler:^(NSRunningApplication *target,NSError *err){
     if(!target||err)dispatch_async(dispatch_get_main_queue(),failure);
   }];
   return;
 }
 failure();
}
-(void)openChat:(id)sender{[self openBoard:BoardDestination::Butler];}
-(void)openCalendar:(id)sender{[self openBoard:BoardDestination::Calendar];}
// Finish withdrawing the current prop before moving to another hand path.
-(void)request:(NSInteger)tag {
 nextReaction=nil;
 motion.paused=false;
 if(!window.isVisible)[window orderFrontRegardless];
 if(theatre.active()){
   afterScene=tag==StopScene?0:tag;
   theatre.cancel();[self syncPlayback];return;
 }
 static_assert(ScrollPhone-PolishGlasses+1==int(Scene::None)-int(Scene::Polish));
 if(tag>=PolishGlasses&&tag<=ScrollPhone){
   [self cancelJump];[self endDaily];
   motion.lastTap=motion.smileAt=-20;
   lastGesture=Scene(int(Scene::Polish)+tag-PolishGlasses);
   theatre.begin(lastGesture);
   [self syncPlayback];return;
 }
 if(tag>=SceneStart&&tag<=Tour){
   [self cancelJump];[self endDaily];
   motion.lastTap=motion.smileAt=-20;
   lastScene=tag==Tour?0:int(tag-SceneStart);
   theatre.begin(Scene(lastScene),tag==Tour);
   untilScene=3+daily.next()%2;
   [self syncPlayback];return;
 }
 if(tag>=DailyStart&&tag<DailyStart+ActionPlayer::count){
   [self play:tea::Action(tag-DailyStart)];return;
 }
 if(tag==Jump){[self startJump];return;}
 if(tag==Once||tag==Smile){[self clicked:tag==Smile];return;}
 if(tag==Auto||tag==Continuous||tag==Calm){
   [self cancelJump];[self endDaily];motion.constant=tag==Continuous;motion.calm=tag==Calm;
   [self storeOption:tag];
   motion.lastTap=motion.smileAt=-20;
 }
 [self syncPlayback];
}
-(void)choose:(NSMenuItem*)s{
 if((s.tag>=DailyStart&&s.tag<=ScrollPhone)||(s.tag>=SceneStart&&s.tag<=StopScene)||
    s.tag==Jump||(s.tag>=Once&&s.tag<=Calm)){[self request:s.tag];return;}
 switch(s.tag){
  case Settings:case ShowBoard:[self openBoard:s.tag==Settings?BoardDestination::Settings:BoardDestination::Show];return;
  case Occasional:daily.occasional=!daily.occasional;if(daily.occasional)daily.wait=13.5;break;
  case AmbientScenes:
   mixScenes=!mixScenes;untilScene=3;
   break;
  case Follow:motion.follow=!motion.follow;break;
  case Pin:window.level=window.level==NSFloatingWindowLevel?NSNormalWindowLevel:NSFloatingWindowLevel;break;
  case Pass:through=!through;window.ignoresMouseEvents=through;break;
  case Pause:motion.paused=!motion.paused;break;
  case Home:[self resize:sizeIndex atHome:YES];[self savePlacement];[window orderFrontRegardless];break;
  case Hide:if(window.isVisible)[window orderOut:nil];else [window orderFrontRegardless];break;
  case End:[NSApp terminate:nil];return;
  default:if(s.tag>=Small&&s.tag<=Huge){[self resize:int(s.tag-Small) atHome:NO];[self savePlacement];}break;
 }
 [self storeOption:s.tag];
 [self syncPlayback];
}
-(void)pointer:(NSTimer*)sender {
 BOOL enabled=window.isVisible&&!view.down&&!openedMenu&&!through;
 if(!enabled){
   [surface updatePointer:NSZeroPoint time:CACurrentMediaTime() enabled:NO];
   return;
 }
 auto m=NSEvent.mouseLocation;auto f=window.frame;
 NSPoint p=NSMakePoint(m.x-f.origin.x,m.y-f.origin.y);
 BOOL button=[surface updatePointer:p time:CACurrentMediaTime() enabled:YES];
 BOOL skip=!button&&!renderer->hit(p.x/f.size.width,p.y/f.size.height);
 if(window.ignoresMouseEvents!=skip)window.ignoresMouseEvents=skip;
}
-(void)mtkView:(MTKView*)v drawableSizeWillChange:(CGSize)size{}
-(void)drawInMTKView:(MTKView*)v {
 @autoreleasepool{
  if(!renderer||placing)return;
  auto now=CACurrentMediaTime();double dt=now-clockTime;clockTime=now;
  [self deliverReaction:now];
  auto f=window.frame;auto m=NSEvent.mouseLocation;
  double dx=m.x-NSMidX(f),dy=m.y-(NSMinY(f)+f.size.height*.711);
  double limit=MAX(135.,f.size.height*.83);
  double q=std::sqrt(dx*dx+dy*dy+limit*limit);
  dt=std::clamp(dt,0.,.075);
  if(openedMenu||motion.paused)dt=0.;
  motion.step(dt,dx/q,dy/q,daily.active()||hop.active||theatre.active());
  const bool active=hop.active;
  const bool idle=!daily.active();
  daily.idle(dt,motion,!active&&!theatre.active()&&!view.down&&release.remaining()<=0&&window.isVisible);
  if(idle&&daily.active()&&mixScenes&&--untilScene<=0&&!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){
    int i=daily.next()%sceneCount;
    if(i==lastScene)i=(i+1+daily.next()%(sceneCount-1))%sceneCount;
    [self request:SceneStart+i];
  }else if(idle&&daily.active()){
    const auto gesture=tea::daily::alternate(daily,lastGesture,NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion);
    if(gesture!=Scene::None)[self request:PolishGlasses+int(gesture)-int(Scene::Polish)];
  }
  const bool acting=daily.active();
  // Hold the first, neutral frame until the previous hand can let go.
  double motionDt=release.nextStep(dt);
  const bool onstage=theatre.active();
  if(onstage){
    screenPose=theatre.tick(std::max(0.,dt-release.remaining()),motion.pose);
    if(!theatre.active()){
      const NSInteger next=afterScene;afterScene=0;
      daily.resetDelay();[self syncPlayback];
      if(next)[self request:next];
    }
  }else screenPose=active?hop.tick(motionDt,motion.pose):daily.tick(motionDt,motion.pose);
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
  auto buffer=renderer->render(draw.texture,screenPose,draw,false,theatre.frame);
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
 PetShortcut *chat=[[PetShortcut alloc]initWithSymbol:@"ellipsis.bubble" label:@"对话 · 奶绿小管家" target:self action:@selector(openChat:)];
 PetShortcut *calendar=[[PetShortcut alloc]initWithSymbol:@"calendar" label:@"花店日历" target:self action:@selector(openCalendar:)];
 surface=[[PetSurface alloc]initWithCharacter:view chat:chat calendar:calendar];
 window.contentView=surface;[self resize:1 atHome:YES];[self restorePlacement];[self makeMenu];
 if(selftest)window.alphaValue=.05;
 [window orderFrontRegardless];view.delegate=self;[self syncPlayback];
 daily.state=arc4random()|1u;motion.lastTap=.8;
 untilScene=3;lastScene=-1;
 if(!selftest){
   [NSUserDefaults.standardUserDefaults registerDefaults:@{@"keepOnTop":@YES,@"followPointer":@YES,@"randomActions":@YES}];
   [self loadOptions:nil];
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(loadOptions:)
     name:@"io.github.nailv-desktop.teatime.reload" object:@"io.github.nailv-desktop.taskbubbles"
     suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(showCompanion:)
     name:@"io.github.nailv-desktop.teatime.show" object:@"io.github.nailv-desktop.together"
     suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(closingTime:)
     name:@"io.github.nailv-desktop.taskbubbles.clockOut" object:@"io.github.nailv-desktop.taskbubbles"
     suspensionBehavior:NSNotificationSuspensionBehaviorDrop];
   [NSDistributedNotificationCenter.defaultCenter addObserver:self selector:@selector(deskReaction:)
     name:@"io.github.nailv-desktop.taskbubbles.reaction" object:@"io.github.nailv-desktop.taskbubbles"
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
    passed&=self->gestures.numberOfItems==ScrollPhone-DailyStart+1;
    passed&=[[self->actions itemWithTag:ShowBoard].title isEqualToString:@"打开花店弹幕机"];
    passed&=[[self->actions itemWithTag:Settings].title isEqualToString:@"花店设置…"];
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
    [self endDaily];
    NSMenuItem *clean=[self->gestures itemWithTag:PolishGlasses];
    passed&=clean!=nil&&[clean.title isEqualToString:@"擦眼镜"]&&clean.target==self;
    [self choose:clean];
    passed&=self->theatre.frame.id==Scene::Polish&&!self->daily.active()&&!self->theatre.tour;
    for(int n=0;n<180;n++)self->theatre.tick(1./60,self->motion.pose);
    [self choose:[self->scenarios itemWithTag:StopScene]];
    passed&=self->theatre.closing();
    for(int n=0;n<86;n++)self->theatre.tick(1./60,self->motion.pose);
    passed&=!self->theatre.active();
    NSMenuItem *echo=[self->gestures itemWithTag:EchoBubble];
    passed&=echo&&[echo.title isEqualToString:@"不许复读！"]&&echo.target==self;
    [self choose:echo];
    passed&=self->theatre.frame.id==Scene::Echo&&!self->theatre.tour;
    for(int n=0;n<390;n++)self->theatre.tick(1./60,self->motion.pose);
    passed&=!self->theatre.active();
    NSArray<NSString *> *routines=@[@"整理刘海",@"撑脸发呆",@"低头玩手机"];
    passed&=routines.count==ScrollPhone-HairTuck+1;
    for(int tag=HairTuck;tag<=ScrollPhone;tag++){
      NSMenuItem *item=[self->gestures itemWithTag:tag];
      passed&=[item.title isEqual:routines[tag-HairTuck]]&&item.target==self&&item.image!=nil;
      [self choose:item];
      auto id=Scene(int(Scene::Hair)+tag-HairTuck);
      passed&=self->theatre.frame.id==id&&!self->theatre.tour&&!self->daily.active();
      for(int n=0;n<120;n++)self->theatre.tick(1./60,self->motion.pose);
      passed&=self->theatre.frame.contact>.99;
      [self choose:[self->scenarios itemWithTag:StopScene]];
      for(int n=0;n<85;n++)self->theatre.tick(1./60,self->motion.pose);
      passed&=!self->theatre.active();
    }
    for(int i=0;i<sceneCount;i++){
      NSMenuItem *item=[self->scenarios itemWithTag:SceneStart+i];
      passed&=item!=nil&&item.target==self&&[item.title isEqualToString:[NSString stringWithUTF8String:sceneNames[i]]];
      [self choose:item];
      passed&=int(self->theatre.frame.id)==i&&!self->daily.active();
      for(int n=0;n<170;n++)self->theatre.tick(1./60,self->motion.pose);
      [self choose:[self->actions itemWithTag:Pause]];
      passed&=self->motion.paused&&self->view.paused;
      [self choose:[self->scenarios itemWithTag:StopScene]];
      passed&=self->theatre.closing()&&!self->motion.paused;
      for(int n=0;n<84;n++)self->theatre.tick(1./60,self->motion.pose);
      passed&=!self->theatre.active();
    }
    NSMenuItem *tourItem=[self->scenarios itemWithTag:Tour];
    passed&=[tourItem.title isEqualToString:@"依次播放九个场景"]&&sceneCount==9;
    [self choose:tourItem];
    passed&=self->theatre.tour;
    [self choose:[self->scenarios itemWithTag:SceneStart+2]];
    [self choose:[self->actions itemWithTag:Jump]];
    passed&=self->afterScene==Jump&&!self->hop.active&&!self->theatre.tour;
    // Exercise the real receiver and dispatch paths with local objects only.
    // Never broadcast the test to a live desktop pet.
    auto emit=[&](id value){
      [self deskReaction:[NSNotification notificationWithName:@"io.github.nailv-desktop.taskbubbles.reaction"
       object:@"io.github.nailv-desktop.taskbubbles" userInfo:@{@"cue":value}]];
    };
    emit(@"note");passed&=self->nextReaction==nil; // A manual scene has priority.
    self->theatre={};self->afterScene=0;self->release={};self->daily={};
    self->motion.paused=true;emit(@"done");passed&=self->nextReaction==nil;
    self->motion.paused=false;self->motion.calm=true;emit(@"message");passed&=self->nextReaction==nil;
    self->motion.calm=false;
    emit(@"unrecognized");emit(@1);passed&=self->nextReaction==nil;
    for(NSString *cue in @[@"note",@"paper",@"message"]){
      self->lastReaction=0;
      emit(cue);emit(@"think");
      [self deliverReaction:CACurrentMediaTime()];
      if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)passed&=!self->theatre.active();
      else passed&=self->theatre.frame.desk&&self->theatre.frame.id==([cue isEqual:@"message"]?Scene::Reply:Scene::Book);
      self->theatre={};
    }
    fprintf(stderr,"Local reaction dispatch, prop selection, priority and quiet-mode checks %s\n",passed?"passed":"failed");
    fprintf(stderr,"%d scene choices, tour, pause, cancel and queued switch %s\n",sceneCount,passed?"passed":"failed");
    fprintf(stderr,"Closing-time wave, pause and duplicate checks %s\n",passed?"passed":"failed");
    fprintf(stderr,"app test %s, frames=%d, in-place hop (%.1f pt, x drift %.1f), drag, pause, click, double click, %ld actions, idle toggle, transparent panel and menu\n",passed?"passed":"failed",self->drawCount,self->testPeak,self->testDrift,(long)self->gestures.numberOfItems);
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
