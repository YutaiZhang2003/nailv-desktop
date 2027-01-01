// Developer target. Use the desktop app's window, interaction, action dispatch,
// Metal renderer and model, with an independent bundle ID and playback clock.
#define VDESK_ACTION_REVIEW
#import "App.mm"

namespace review {
constexpr int shortBook=80,shortReply=81;
constexpr double dt=1./60.;
struct Frame {
 Pose pose;
 SceneFrame scene;
 double height;
 Drape before;
};
// Cache simulation state, never screen pixels. In particular the springs of
// both hems and the fringe must run forwards even when the playhead goes back.
struct Timeline {
 Animator base;
 ScenePlayer scene;
 ActionPlayer gesture;
 HopPlayer jump;
 vector<Frame> frames;
 Drape next;
 int count=0;
 void start(const Companion *pet){
   frames.clear();
   base=pet->motion;scene=pet->theatre;gesture=pet->daily;jump=pet->hop;
   base.paused=false;base.follow=false;
   next=pet->renderer->teaShop->drape;
   for(auto& s:next.swing)s={};
   next.fringe={};
   count=scene.active()?int(std::ceil(scene.frame.duration*60.-1e-7)):
     gesture.active()?clips[gesture.current].intervals:int(round(hopTime*60));
   frames.reserve(count);
 }
 id<MTLCommandBuffer> draw(Renderer& model,int index,id<MTLTexture> target,id<CAMetalDrawable> drawable){
   auto render=[&](const Frame& f,bool present){
     model.drape=f.before;
     return model.render(present?target:nil,f.pose,present?drawable:nil,false,f.scene,dt);
   };
   if(index<int(frames.size()))return render(frames[index],true);
   id<MTLCommandBuffer> command=nil;
   while(int(frames.size())<=index){
     base.step(dt,0,0,true);
     Pose pose=scene.active()?scene.tick(dt,base.pose):jump.active?jump.tick(dt,base.pose):gesture.tick(dt,base.pose);
     frames.push_back({pose,scene.frame,jump.active?jump.y-jump.floor:0.,next});
     command=render(frames.back(),int(frames.size())==index+1);
     next=model.drape;
   }
   return command;
 }
};
}

@interface ActionReview : Companion {
 @public
 NSPanel *controls;
 NSPopUpButton *list;
 NSSegmentedControl *speed;
 NSSlider *timeline;
 NSTextField *counter,*seconds;
 NSButton *toggle,*repeat;
 NSArray<NSNumber*> *order;
 review::Timeline track;
 NSInteger current;
 int cursor;
 double remainder,lift;
 BOOL reviewing,playing,checking;
}
@end

@implementation ActionReview
// A standalone test session must not change the live companion or start the board.
-(void)storeOption:(NSInteger)tag{}
-(void)savePlacement{}
-(void)restorePlacement{}
-(void)loadOptions:(NSNotification*)note{daily.occasional=false;motion.follow=false;}
-(void)makeMenu{
 [super makeMenu];
 status.button.image=[NSImage imageWithSystemSymbolName:@"play.rectangle.fill" accessibilityDescription:@"奶绿动作试播"];
 status.button.toolTip=@"奶绿动作试播";
 // Keep the actual daily and scene selectors, including their tags.
 for(NSMenuItem *i in scenarios.itemArray)if(i.tag>=Tour||i.isSeparatorItem)[scenarios removeItem:i];
 for(NSMenuItem *i in actions.itemArray)
   if(i.submenu!=gestures&&i.submenu!=scenarios&&i.tag!=Jump&&![i.title isEqual:@"显示大小"])[actions removeItem:i];
 [actions insertItemWithTitle:@"显示试播面板" action:@selector(showControls:) keyEquivalent:@"" atIndex:0].target=self;
 [actions addItem:NSMenuItem.separatorItem];
 [self add:actions name:@"桌面翻书" tag:review::shortBook symbol:@"book"];
 [self add:actions name:@"桌面回消息" tag:review::shortReply symbol:@"message"];
 [actions addItem:NSMenuItem.separatorItem];
 [self add:actions name:@"退出动作试播" tag:End symbol:@"power"];
}
-(void)menuNeedsUpdate:(NSMenu*)menu{
 [super menuNeedsUpdate:menu];
 for(NSMenuItem *item in menu.itemArray)
   if([order containsObject:@(item.tag)])item.state=reviewing&&item.tag==current;
}
-(void)showControls:(id)sender{
 [controls orderFrontRegardless];
 if(!window.isVisible)[window orderFrontRegardless];
}
-(void)windowWillClose:(NSNotification*)note{
 if(note.object==controls)[NSApp terminate:nil];
}
-(BOOL)applicationShouldHandleReopen:(NSApplication*)app hasVisibleWindows:(BOOL)visible{
 [self showControls:nil];return YES;
}
-(NSButton*)button:(NSString*)title frame:(NSRect)rect action:(SEL)sel{
 auto b=[NSButton buttonWithTitle:title target:self action:sel];
 b.frame=rect;b.bezelStyle=NSBezelStyleRounded;
 [controls.contentView addSubview:b];return b;
}
-(NSTextField*)label:(NSRect)rect{
 auto text=[NSTextField labelWithString:@""];
 text.frame=rect;text.textColor=NSColor.secondaryLabelColor;
 text.font=[NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightRegular];
 [controls.contentView addSubview:text];return text;
}
-(void)makeControls{
 using namespace review;
 controls=[[NSPanel alloc] initWithContentRect:NSMakeRect(0,0,340,184)
    styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskUtilityWindow
    backing:NSBackingStoreBuffered defer:NO];
 controls.title=@"奶绿 · 动作试播";controls.delegate=self;
 controls.hidesOnDeactivate=NO;controls.floatingPanel=YES;controls.level=NSFloatingWindowLevel;
 controls.releasedWhenClosed=NO;controls.movableByWindowBackground=YES;
 controls.collectionBehavior=NSWindowCollectionBehaviorCanJoinAllSpaces|NSWindowCollectionBehaviorFullScreenAuxiliary;
 auto host=controls.contentView;
 const auto green=[NSColor colorWithSRGBRed:.09 green:.45 blue:.34 alpha:1];
 [self button:@"上一段" frame:NSMakeRect(14,142,67,30) action:@selector(previous:)];
 [self button:@"下一段" frame:NSMakeRect(259,142,67,30) action:@selector(next:)];
 list=[[NSPopUpButton alloc]initWithFrame:NSMakeRect(87,143,166,28) pullsDown:NO];
 list.target=self;list.action=@selector(selectClip:);[host addSubview:list];
 NSMutableArray *tags=[NSMutableArray array];
 auto add=[&](int tag){
   auto item=[gestures itemWithTag:tag]?:[scenarios itemWithTag:tag]?:[actions itemWithTag:tag];
   [list addItemWithTitle:item.title];list.lastItem.tag=tag;
   [tags addObject:@(tag)];
 };
 auto group=[&](NSString *title){
   if(tags.count)[list.menu addItem:NSMenuItem.separatorItem];
   NSMenuItem *header=[[NSMenuItem alloc]initWithTitle:title action:nil keyEquivalent:@""];
   header.enabled=NO;header.tag=-1;
   if(@available(macOS 14.0,*))header=[NSMenuItem sectionHeaderWithTitle:title];
   [list.menu addItem:header];
 };
 auto sceneTag=[](Scene s){return SceneStart+int(s);};
 group(@"手机动作");
 add(ScrollPhone);add(sceneTag(Scene::Reply));add(shortReply);
 group(@"眼镜动作");
 add(DailyStart+int(Action::AdjustGlasses));add(PolishGlasses);
 group(@"握持与手指动作");
 add(sceneTag(Scene::Ring));add(sceneTag(Scene::Game));add(sceneTag(Scene::Garden));
 group(@"拿书和翻页");
 add(sceneTag(Scene::Book));add(shortBook);
 group(@"日常动作");
 for(NSMenuItem *item in gestures.itemArray)if(![tags containsObject:@(item.tag)])add(int(item.tag));
 add(Jump);
 group(@"场景动作");
 for(int i=0;i<sceneCount;i++)if(![tags containsObject:@(SceneStart+i)])add(SceneStart+i);
 order=tags.copy;
 seconds=[self label:NSMakeRect(18,115,158,18)];
 counter=[self label:NSMakeRect(171,115,151,18)];counter.alignment=NSTextAlignmentRight;
 timeline=[NSSlider sliderWithValue:0 minValue:0 maxValue:1 target:self action:@selector(scrub:)];
 timeline.frame=NSMakeRect(16,91,308,23);timeline.continuous=YES;timeline.trackFillColor=green;
 timeline.accessibilityLabel=@"动作进度";[host addSubview:timeline];
 [self button:@"上一帧" frame:NSMakeRect(14,52,72,32) action:@selector(back:)];
 toggle=[self button:@"暂停" frame:NSMakeRect(94,52,72,32) action:@selector(toggle:)];
 toggle.bezelColor=green;
 [self button:@"下一帧" frame:NSMakeRect(174,52,72,32) action:@selector(forward:)];
 [self button:@"重播" frame:NSMakeRect(254,52,72,32) action:@selector(replay:)];
 speed=[NSSegmentedControl segmentedControlWithLabels:@[@"¼ 倍",@"½ 倍",@"原速"] trackingMode:NSSegmentSwitchTrackingSelectOne target:self action:@selector(changeSpeed:)];
 speed.frame=NSMakeRect(16,15,198,27);speed.selectedSegment=2;[host addSubview:speed];
 repeat=[NSButton checkboxWithTitle:@"单段循环" target:nil action:nil];
 repeat.frame=NSMakeRect(232,18,97,22);repeat.state=NSControlStateValueOn;[host addSubview:repeat];
 NSRect safe=(window.screen?:NSScreen.mainScreen).visibleFrame;
 CGFloat x=NSMinX(window.frame)-NSWidth(controls.frame)-8;
 CGFloat y=NSMinY(safe)+MIN(86.,MAX(0.,NSHeight(safe)-NSHeight(controls.frame)));
 [controls setFrameOrigin:NSMakePoint(MAX(x,NSMinX(safe)),y)];
}
-(void)refresh{
 timeline.integerValue=cursor;
 seconds.stringValue=[NSString stringWithFormat:@"%.2f / %.2f 秒",(cursor+1)/60.,track.count/60.];
 counter.stringValue=[NSString stringWithFormat:@"第 %d / %d 帧",cursor+1,track.count];
 toggle.title=playing?@"暂停":@"继续";
}
-(void)setLift:(double)delta{
 const double scale=window.backingScaleFactor;
 delta=round(delta*scale)/scale;
 if(lift!=delta){
   NSPoint p=window.frame.origin;p.y+=delta-lift;
   placing=YES;[window setFrameOrigin:p];placing=NO;lift=delta;
 }
}
-(void)playClip:(NSInteger)tag{
 if(![order containsObject:@(tag)])return;
 [self setLift:0];
 reviewing=YES;current=tag;cursor=0;remainder=0;
 [list selectItemWithTag:tag];
 motion={};motion.follow=false;daily={};daily.occasional=false;
 theatre={};hop={};release={};afterScene=0;
 if(tag==review::shortBook||tag==review::shortReply)theatre.deskCue(tag==review::shortBook?Scene::Book:Scene::Reply);
 else [super request:tag];
 track.start(self);
 // The preview clock owns the clip from here. Keep mouse handling and
 // window management available without a second live motion advancing it.
 hop={};theatre={};daily.stop();playing=YES;
 timeline.maxValue=track.count-1;
 [self refresh];[self syncPlayback];
}
-(void)request:(NSInteger)tag{
 if([order containsObject:@(tag)])[self playClip:tag];
 else if(tag==Once||tag==Smile)[self playClip:current];
 else [super request:tag];
}
-(void)choose:(NSMenuItem*)sender{
 if([order containsObject:@(sender.tag)])[self playClip:sender.tag];
 else{
   [super choose:sender];
   if(sender.tag>=Small&&sender.tag<=Huge)[self playClip:current];
 }
}
-(void)selectClip:(id)sender{[self playClip:list.selectedTag];}
-(void)skip:(NSInteger)by{
 NSInteger n=order.count,k=[order indexOfObject:@(current)];
 [self playClip:order[(k+n+by)%n].integerValue];
}
-(void)next:(id)sender{[self skip:1];}
-(void)previous:(id)sender{[self skip:-1];}
-(void)replay:(id)sender{[self playClip:current];}
-(void)toggle:(id)sender{
 if(!playing&&cursor>=track.count-1){[self replay:nil];return;}
 playing=!playing;view.paused=!playing;clockTime=CACurrentMediaTime();[self refresh];
}
-(void)changeSpeed:(id)sender{clockTime=CACurrentMediaTime();remainder=0.;}
-(void)seek:(int)index{
 cursor=std::clamp(index,0,track.count-1);
 playing=NO;view.paused=YES;remainder=0;
 [self refresh];[view draw];
}
-(void)scrub:(id)sender{[self seek:int(round(timeline.doubleValue))];}
-(void)back:(id)sender{[self seek:cursor-1];}
-(void)forward:(id)sender{[self seek:cursor+1];}
-(void)advanceClock:(double)dt{
   if(playing&&!openedMenu&&!view.down){
     const double rates[]={.25,.5,1.};
     remainder+=dt*60*rates[speed.selectedSegment];
     int step=int(remainder);remainder-=step;
     cursor+=step;
     if(cursor>=track.count){
       if(repeat.state==NSControlStateValueOn)cursor%=track.count;
       else{cursor=track.count-1;playing=NO;view.paused=YES;}
     }
   }
}
-(void)drawInMTKView:(MTKView*)v{
 if(!reviewing||placing||!renderer)return;
 @autoreleasepool{
   double now=CACurrentMediaTime(),dt=std::clamp(now-clockTime,0.,.075);
   clockTime=now;
   [self advanceClock:dt];
   auto drawable=v.currentDrawable;if(!drawable)return;
   auto command=track.draw(*renderer->teaShop,cursor,drawable.texture,drawable);
   if(checking)finish(command);
   [self setLift:track.frames[cursor].height];
   [self refresh];drawCount++;
 }
}
-(void)applicationDidFinishLaunching:(NSNotification*)note{
 [super applicationDidFinishLaunching:note];
 [NSDistributedNotificationCenter.defaultCenter removeObserver:self];
 // No links to the chat board or calendar in the review bundle.
 surface=nil;
 [self resize:Huge-Small atHome:YES];
 // Leave the usual bottom-right corner free for a running regular pet.
 if([NSRunningApplication runningApplicationsWithBundleIdentifier:@"io.github.nailv-desktop.teatime"].count){
   NSRect safe=(window.screen?:NSScreen.mainScreen).visibleFrame;
   NSPoint p=window.frame.origin;
   p.x=MIN(p.x,MAX(NSMinX(safe)+360,p.x-NSWidth(window.frame)));
   [window setFrameOrigin:p];
 }
 [self makeControls];
 [self showControls:nil];
 [self playClip:order.firstObject.integerValue];
}
@end

#ifndef VDESK_REVIEW_TEST
int main(){
 @autoreleasepool{
   NSApplication *app=NSApplication.sharedApplication;
   [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
   ActionReview *review=[ActionReview new];app.delegate=review;
   [app run];(void)review;
 }
 return 0;
}
#endif
