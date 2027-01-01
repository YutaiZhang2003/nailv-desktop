// Exercise the actual AppKit bindings in a dedicated process. No live
// preferences, screen events or distributed notifications are used.
#define VDESK_SWITCH_TEST
#import "App.mm"
#include <cassert>

@interface TestPanel : NSPanel
@end
@implementation TestPanel
-(void)orderFrontRegardless{}
@end
@interface TestCompanion : Companion
@property(copy) NSString *stored;
@property int writes;
@end
@implementation TestCompanion
-(void)storeOption:(NSInteger)tag {
 if(tag==Picker){self.stored=character[@"id"];self.writes++;}
}
@end
static void drain(TestCompanion *app){
 auto deadline=[NSDate dateWithTimeIntervalSinceNow:15];
 while(app->selecting&&deadline.timeIntervalSinceNow>0)
   [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
 assert(!app->selecting&&!app->picker);
}
static void checkTimeFade(CharacterPicker *picker){
 auto page=(GalleryPage*)picker.contentView;
 bool reduced=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 assert(picker.clockTimer.valid);
 auto change=[&](){
   auto cal=NSCalendar.autoupdatingCurrentCalendar;
   auto date=[cal dateBySettingHour:page.daylight==garden::Daypart::Morning?21:7 minute:0 second:0
                   ofDate:[NSDate dateWithTimeIntervalSinceNow:7*86400] options:0];
   auto time=garden::daypart(date,cal);
   [picker syncDaylightAt:date];
   auto deadline=[NSDate dateWithTimeIntervalSinceNow:6];
   while(page.daylight!=time&&deadline.timeIntervalSinceNow>0)
     [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
   assert(page.daylight==time&&picker.pianist.daylight==time);
 };
 change();
 if(!reduced){
   assert(picker.lightFade.superview==page);
   assert(![picker.lightFade hitTest:NSMakePoint(111,111)]);
   auto p=NSMakePoint(NSWidth(page.bounds)*586/1672,(NSHeight(page.bounds)-garden::footer)*373/941);
   assert([page hitTest:[page convertPoint:p toView:page.superview]]==picker.cards[0]);
   [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:1.0]];
   assert(!picker.lightFade.superview);
 }else assert(!picker.lightFade);
 change();
 [picker visit:garden::walk::Dining animated:NO];
 assert(!picker.lightFade.superview&&!picker.travel&&!picker.confirm.enabled);
 [picker visit:garden::walk::Entrance animated:NO];
 puts("Idle fade, pointer passthrough and immediate scene change passed");
}
static void checkPiano(TestCompanion *app){
 using namespace garden::piano;
 auto panel=app->picker;
 auto page=panel.contentView;
 auto tile=panel.pianist;
 assert(tile&&!panel.previewSound);
 for(GardenCard *card in panel.cards)card.previewVolume=0; // Exercise NSSound silently.
 auto mouse=[&](NSEventType type,CGPoint q,int pitch){
   auto o=garden::origin(false);
   NSPoint local={(o.x+.5*q.x)*NSWidth(page.bounds)/garden::width,
                  (o.y+.5*q.y)*NSMaxY(tile.frame)/garden::height};
   assert([tile hitTest:local]==tile&&[tile pitchAt:local]==pitch);
   auto event=[NSEvent mouseEventWithType:type location:[page convertPoint:local toView:nil]
     modifierFlags:0 timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber
     context:nil eventNumber:1 clickCount:1 pressure:0];
   if(type==NSEventTypeLeftMouseDown)[tile mouseDown:event];
   else if(type==NSEventTypeLeftMouseDragged)[tile mouseDragged:event];
   else [tile mouseUp:event];
   assert(tile.struck==pitch&&tile.keyVoices.count&&tile.keyVoices.lastObject.volume==0);
   assert(!tile.chosen&&!tile.hovered&&!panel.confirm.enabled&&panel.selected<0);
 };
 mouse(NSEventTypeLeftMouseDown,rail(16.5,.26),ivory(16));
 [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.32]];
 assert(tile.playingKey&&!tile.releaseKey&&tile.pressure==1);
 mouse(NSEventTypeLeftMouseDragged,rail(17,.7,-4),ivory(16)+1);
 mouse(NSEventTypeLeftMouseUp,rail(17,.7,-4),ivory(16)+1);
 assert(!tile.playingKey);
 auto wait=[](double seconds,auto condition){
   auto deadline=[NSDate dateWithTimeIntervalSinceNow:seconds];
   while(!condition()&&deadline.timeIntervalSinceNow>0)
     [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
   assert(condition());
 };
 wait(2,[&]{return tile.struck==0&&!tile.releaseKey;});
 assert(!panel.previewSound&&!panel.confirm.enabled&&!app.writes);
 puts("Manual keys, drag and release independent of selection passed");
}
static void checkPerformance(TestCompanion *app){
 using namespace garden::walk;
 auto panel=app->picker;
 auto tile=panel.pianist;
 auto wait=[](double seconds,auto condition){
   auto deadline=[NSDate dateWithTimeIntervalSinceNow:seconds];
   while(!condition()&&deadline.timeIntervalSinceNow>0)
     [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
   assert(condition());
 };
 BOOL reduce=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 assert(tile.chosen&&panel.previewSound&&panel.previewSound.volume==0);
 wait(3,[&]{return panel.previewSound.playing&&panel.previewSound.currentTime>.22&&(reduce||tile.elapsed>.20);});
 assert(reduce||fabs(tile.elapsed-panel.previewSound.currentTime)<.15);
 auto first=panel.previewSound;
 [tile performClick:nil];assert(panel.previewSound==first);
 auto tea=(GardenCard*)panel.cards[0];
 [panel gardenCard:tea hovered:YES];
 if(!reduce)wait(3,[&]{return tea.elapsed>.98;});
 double start=selectionCue(Shop,true,tea.elapsed);
 [panel selectIndex:0];
 auto water=panel.previewSound;
 assert(tea.chosen&&panel.soundOwner==tea&&water&&water!=first&&!first.playing);
 assert(water.volume==0&&fabs(water.duration-garden::cycle)<.002);
 assert(fabs(water.currentTime-start)<.15&&(reduce||fabs(tea.elapsed-start)<.15));
 wait(3,[&]{return water.playing&&water.currentTime>.95&&(reduce||tea.elapsed>.9);});
 assert(reduce||fabs(tea.elapsed-water.currentTime)<.15);
 [tea performClick:nil];assert(panel.previewSound==water&&water.currentTime>.9);
 [panel gardenCard:tile hovered:YES];[panel gardenCard:tile hovered:NO];assert(panel.previewSound==water);
 wait(garden::cycle+2,[&]{return !panel.previewSound;});
 assert(tea.chosen&&!panel.soundOwner&&(reduce||panel.pulse.valid));
 [panel gardenCard:tea hovered:YES];[panel gardenCard:tea hovered:NO];assert(!panel.previewSound);
 [tea performClick:nil];assert(panel.previewSound&&panel.previewSound!=water);
 auto replay=panel.previewSound;
 auto checkTake=[&](GardenCard *card,double duration){
   auto take=panel.previewSound;
   assert(card.chosen&&panel.soundOwner==card&&take&&take.volume==0);
   assert(fabs(take.duration-duration)<.002);
   wait(2,[&]{return take.playing&&take.currentTime>.14;});
   assert(reduce||fabs(card.elapsed-take.currentTime)<.15);
   [card performClick:nil];assert(take==panel.previewSound);
   return take;
 };
 [panel visit:Dining animated:NO];assert(!replay.playing);
 auto sip=checkTake(tea,3.1);
 [panel gardenCard:tile hovered:YES];assert(panel.previewSound==sip);
 if(!reduce)wait(2,[&]{return tile.elapsed>.45;});
 [tile performClick:nil];assert(!sip.playing);
 auto cake=checkTake(tile,2.55);
 if(!reduce){
   wait(2.5,[&]{return cake.currentTime>=1.31;});
   assert(fabs(tile.elapsed-cake.currentTime)<.15);
   [tea performClick:nil];[panel gardenCard:tile hovered:YES];
   tile.elapsed=3.3;tile.started=NSProcessInfo.processInfo.systemUptime-tile.elapsed;
   [tile performClick:nil];
   assert(panel.pendingBite&&!panel.previewSound&&fabs(tile.elapsed-3.3)<.01);
   // Cancelling before the next bite must leave no scheduled sound.
   [tea performClick:nil];assert(!panel.pendingBite&&panel.soundOwner==tea);
   [panel gardenCard:tile hovered:YES];tile.elapsed=4.21;
   tile.started=NSProcessInfo.processInfo.systemUptime-tile.elapsed;
   [tile performClick:nil];[tile performClick:nil];assert(panel.pendingBite&&!panel.previewSound);
   wait(1.5,[&]{return panel.previewSound.playing;});
   assert(!panel.pendingBite&&panel.soundOwner==tile&&tile.elapsed<.25);
   cake=checkTake(tile,2.55);
   puts("Cake: hover on empty fork, cancellation and single playback after pickup passed");
 }
 [panel visit:Entrance animated:YES];
 if(panel.travel)assert(!panel.previewSound);
 [panel visit:Dining animated:NO];
 assert(!cake.playing&&panel.soundOwner==tile&&!panel.travel);
 [tea performClick:nil];[panel visit:Entrance animated:NO];
 auto leaves=checkTake(tea,3.7);
 [panel gardenCard:tile hovered:YES];
 if(!reduce)wait(2,[&]{return tile.elapsed>.97;});
 assert(panel.previewSound==leaves);
 [tile performClick:nil];assert(!leaves.playing);
 auto shutter=checkTake(tile,1.9);
 wait(2,[&]{return shutter.currentTime>=1.31;});
 assert(reduce||fabs(tile.elapsed-1.31)<.14);
 wait(3,[&]{return !panel.previewSound;});
 [panel gardenCard:tile hovered:NO];assert(!panel.previewSound);
 [tile performClick:nil];assert(panel.previewSound&&panel.previewSound!=shutter);
 puts("Bouquet, shutter, tea and cake: timing, exclusive playback, re-entry and interrupted travel passed");
 [panel selectIndex:0];[panel visit:Shop animated:NO];assert(panel.previewSound&&panel.soundOwner==tea);
 [panel stopPreview];assert(!panel.previewSound&&!panel.soundOwner&&!panel.pulse);
 puts("Watering: clock sync, hover handoff, single take, hover, replay, re-entry and shutdown passed");
 [panel visit:Entrance animated:NO];[panel selectIndex:1];
 assert(tile.chosen&&panel.previewSound&&panel.soundOwner==tile);
 [panel.threshold performClick:nil];
 if(panel.travel)assert(!panel.previewSound);
 wait(3,[&]{return !panel.travel&&panel.previewSound.playing;});
 assert(tile.place==Shop&&tile.chosen);
 [panel.nearDoor performClick:nil];assert(tile.place==Dining&&(!panel.travel||!panel.previewSound));
 wait(3,[&]{return !panel.travel;});
 checkTake(tile,2.55);
 [panel visit:Shop animated:NO];assert(panel.previewSound&&tile.chosen);
 wait(garden::piano::period+4,[&]{return !panel.previewSound;});
 assert(panel.confirm.enabled&&tile.chosen&&(reduce||panel.pulse.valid));
 [panel gardenCard:tile hovered:YES];[panel gardenCard:tile hovered:NO];
 assert(!panel.previewSound); // A finished phrase never restarts from a hover.
 [tile performClick:nil];assert(panel.previewSound&&panel.previewSound!=first);
 [panel stopPreview];assert(!panel.previewSound&&!panel.pulse&&!app.writes);
 puts("Autoplay, single voice, silent hover, key sync, travel, natural completion and replay passed");
}
static void checkHover(TestCompanion *app){
 auto panel=app->picker;
 auto tea=(GardenCard*)panel.cards[0],lulu=(GardenCard*)panel.cards[1];
 auto move=[&](CGFloat x,CGFloat y){
   NSPoint local={x*NSWidth(panel.contentView.bounds),y*NSMaxY(tea.frame)};
   [panel sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved
      location:[panel.contentView convertPoint:local toView:nil] modifierFlags:0
      timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:panel.windowNumber
      context:nil eventNumber:1 clickCount:0 pressure:0]];
 };
 const BOOL reduced=NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion;
 auto watch=[&](GardenCard *figure){
   if(reduced){assert(!panel.pulse&&figure.elapsed==0);return;}
   const auto last=figure.elapsed;
   auto deadline=[NSDate dateWithTimeIntervalSinceNow:3];
   while(figure.elapsed==last&&deadline.timeIntervalSinceNow>0)
     [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
   assert(panel.pulse.valid&&figure.elapsed!=last);
 };
 move(.162,.47);watch(tea);
 assert(!panel.confirm.enabled&&panel.selected==-1&&!lulu.previewing&&!panel.previewSound);
 auto first=panel.pulse;
 move(.226,.74);assert(!first.valid&&!panel.pulse&&!tea.previewing&&tea.elapsed==0);
 move(.162,.47);watch(tea);
 auto start=tea.started;
 auto timer=panel.pulse;
 [tea performClick:nil];move(.5,.5);
 assert(tea.chosen&&!tea.hovered&&tea.started==start&&timer==panel.pulse);
 auto water=panel.previewSound;
 assert(water&&panel.soundOwner==tea);
 move(.849,.51);watch(lulu);watch(tea);
 assert(lulu.hovered&&!lulu.chosen&&panel.selected==0&&timer==panel.pulse&&panel.previewSound==water);
 start=lulu.started;
 [lulu performClick:nil];move(.5,.5);watch(lulu);
 assert(!water.playing&&panel.soundOwner==lulu);
 assert(lulu.chosen&&panel.previewSound&&!lulu.hovered&&lulu.started==start&&tea.elapsed==0&&panel.selected==1);
 assert(!app->renderer&&!app.writes&&!app->selecting);
 puts("Hover motion, leave, uninterrupted lock, independent preview and delayed commit passed");
}
static void checkGreeting(TestCompanion *app,int i){
 auto tile=app->picker.cards[i];
 [tile performClick:nil];
 if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion){assert(!tile.animation);return;}
 NSImage *last=nil;int frames=0;double previous=0;
 auto deadline=[NSDate dateWithTimeIntervalSinceNow:8];
 while(frames<8&&deadline.timeIntervalSinceNow>0){
   [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
   if(app->picker.seaside){
     auto chosen=(GardenCard*)tile,other=(GardenCard*)app->picker.cards[1-i];
     assert(other.elapsed==0&&!other.chosen);
     if(chosen.elapsed!=previous){previous=chosen.elapsed;frames++;}
   }else if(tile.animation&&tile.animation!=last){frames++;last=tile.animation;}
 }
 assert(frames==8&&tile.chosen&&!app->picker.cards[1-i].animation);
 NSLog(@"%@ delivered %d frames to the selected card",tile.record[@"name"],frames);
}
static void pick(TestCompanion *app,NSString *key){
 [app openPicker:nil];
 if(app->picker.seaside)for(GardenCard *card in app->picker.cards)card.previewVolume=0;
 for(CharacterCard *tile in app->picker.cards)if([tile.record[@"id"]isEqual:key]){
   if([key isEqual:@"lulu"]&&app->picker.seaside)assert(((GardenCard*)tile).glasses==app->luluGlasses);
   [tile performClick:nil];assert(tile.chosen);
   [app->picker.confirm performClick:nil];drain(app);return;
 }
 assert(false);
}
int main(int argc,char**argv){
 @autoreleasepool{
   auto root=argc>1?[NSString stringWithUTF8String:argv[1]]:@".";
   [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
   auto dev=MTLCreateSystemDefaultDevice();
   auto app=[TestCompanion new];app->selftest=YES;app->resources=root;
   app->catalog=gallery::catalog([root stringByAppendingPathComponent:@"Characters"]);
   NSArray *entries=app->catalog[@"characters"];
   assert(dev&&[entries count]>=2);
   app->previewWorker=[NSOperationQueue new];app->previewWorker.maxConcurrentOperationCount=1;
   NSRect origin=NSMakeRect(210,140,224,392);
   app->window=[[TestPanel alloc]initWithContentRect:origin styleMask:NSWindowStyleMaskNonactivatingPanel|NSWindowStyleMaskBorderless backing:NSBackingStoreBuffered defer:NO];
   app->view=[[CharacterView alloc]initWithFrame:NSMakeRect(0,0,224,392) device:dev];app->view.host=app;
   app->view.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
   app->surface=[[PetSurface alloc]initWithCharacter:app->view chat:[PetShortcut new] calendar:[PetShortcut new]];
   app->window.contentView=app->surface;app->window.level=NSFloatingWindowLevel;
   app->sizeIndex=2;app->through=YES;app->motion.follow=false;app->motion.calm=true;
   [app makeMenu];
   [app choose:[app->actions itemWithTag:Picker]];
   assert(!app->renderer&&app->picker.initial&&app.writes==0);
   assert(app->picker.seaside&&!app->picker.pulse&&app->picker.selected==-1&&!app->picker.confirm.enabled);
   [app->picker accept:nil];assert(!app->selecting&&!app.writes);
   // Let the live presenter run without making a visible or clickable window.
   app->picker.ignoresMouseEvents=YES;app->picker.alphaValue=0;
   [app->picker orderFrontRegardless];
   if(app->picker.rail){
     auto picker=app->picker;
     assert(picker.pianist.place==garden::walk::Entrance&&!picker.travel&&!picker.previewSound);
     assert(!picker.steps.hidden&&!picker.previewSound&&picker.selected==-1);
     checkTimeFade(picker);
     [picker visit:garden::walk::Shop animated:NO];
   }
   checkPiano(app);
   checkHover(app);
   if(app->picker.rail)checkPerformance(app);
   checkGreeting(app,1);checkGreeting(app,0);
   if(app->picker.rail){
     auto picker=app->picker;
     using namespace garden::walk;
     for(auto place:{Entrance,Shop,Dining,Shop}){
       auto sign=place==Dining||picker.pianist.place==Dining?picker.nearDoor:picker.threshold;
       assert(!sign.hidden&&sign.tag==place);
       [sign performClick:nil];
       auto deadline=[NSDate dateWithTimeIntervalSinceNow:3];
       while(picker.camera&&deadline.timeIntervalSinceNow>0)
         [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
       assert(!picker.camera&&!picker.travel&&picker.selected==0);
       assert(picker.previewSound&&picker.soundOwner.tea&&picker.soundOwner.place==place);
       assert(!picker.pianist.traveling&&picker.pianist.place==place&&picker.selected==0);
       checkGreeting(app,1);checkGreeting(app,0);
       assert(!app.writes&&!app->renderer);
     }
     puts("Four doorway clicks, live transitions, locked choice and gestures passed");
   }
   [app->picker.cards[1] performClick:nil];[app->picker.cards[0] performClick:nil];
   assert(app.writes==0);
   pick(app,@"nailv");
   assert(!app->stage&&app->renderer->teaShop&&app.writes==1&&[app.stored isEqual:@"nailv"]);
   auto panel=app->window;
   auto status=app->status;
   [app choose:[app->actions itemWithTag:Picker]];
   assert(app->picker&&!app->picker.initial);
   if(app->picker.rail)assert(app->picker.pianist.place==garden::walk::Entrance&&!app->picker.confirm.enabled);
   for(GardenCard *card in app->picker.cards)card.previewVolume=0;
   [app->picker.cards[1]performClick:nil];
   auto cancelledSound=app->picker.previewSound;
   NSTimer *cancelled=app->picker.pulse;
   [app->picker cancelOperation:nil];
   assert(!cancelled.valid&&!cancelledSound.playing&&app->renderer->teaShop);
   assert(!app->picker&&app.writes==1);
   [app choose:[app->scenarios itemWithTag:Tour]];
   assert(app->theatre.active());
   [app choose:[app->actions itemWithTag:Pause]];
   pick(app,@"lulu");
   assert(app.writes==2&&[app.stored isEqual:@"lulu"]&&app->stage&&!app->renderer->teaShop);
   assert(app->window==panel&&app->status==status&&NSEqualRects(origin,panel.frame)&&app->sizeIndex==2);
   assert(app->through&&!app->motion.follow&&app->motion.paused&&app->motion.calm&&!app->theatre.active());
   // Scaling the illustration should never rescale the window or accumulate on resize.
   for(int h:{392,196,280,518,392}){
     const double w=round(h*4./7);
     [panel setContentSize:NSMakeSize(w,h)];
     NSRect body=app->view.frame;
     NSRect card=gallery::characterFrame(app->character,NSMakeRect(0,0,w,h),true);
     assert(fabs(NSWidth(body)-.94*w)<.01&&fabs(NSHeight(body)-.94*h)<.01);
     assert(fabs(NSMidX(body)-w/2)<.01&&fabs(NSMinY(body)+.026*NSHeight(body)-.022*h)<.01);
     assert(fabs(NSMaxY(body)+NSMinY(card)-h)<.01&&NSEqualSizes(body.size,card.size));
     auto eye=[app->view gazeOrigin];
     assert(eye.y<h*.69&&app->renderer->hit((eye.x-NSMinX(body))/NSWidth(body),(eye.y-NSMinY(body))/NSHeight(body)));
     assert(!NSPointInRect(NSMakePoint(w/2,h*.965),body));
   }
   [panel setFrameOrigin:origin.origin];
   assert(app->gestures.numberOfItems==app->stage->dailyCount&&app->stage->sceneTotal==9);
   assert(![app->gestures itemWithTag:PolishGlasses]);
   auto glasses=[app->actions itemWithTag:WearGlasses];
   assert(glasses&&[glasses.title isEqual:@"佩戴眼镜"]&&!glasses.state);
   const bool paused=app->motion.paused;
   [app choose:glasses];
   assert(glasses.state&&app->stage->glasses&&app->motion.paused==paused&&app.writes==2);
   const auto grin=app->stage->index(@"Grin");
   assert(grin>=0&&grin<app->stage->dailyCount);
   auto face=[app->gestures itemWithTag:ArtStart+grin];
   assert([face.title isEqual:@"露露大白牙"]&&![app->scenarios itemWithTag:ArtStart+grin]);
   [app choose:face];
   assert(app->stage->current==grin&&app->stage->glasses&&!app->stage->scene());
   [app doubleTap];assert(app->stage->current==app->stage->index(@"DoubleV"));
   [app choose:[app->actions itemWithTag:ArtStart+app->stage->index(@"Cry")]];
   assert(app->stage->current==app->stage->index(@"Cry")&&app->stage->glasses);
   [app choose:glasses];
   assert(!glasses.state&&!app->stage->glasses&&app->stage->current==app->stage->index(@"Cry"));
   for(NSString *key in @[@"Clever",@"Focus"]){
     int i=app->stage->index(key);
     assert(i>=app->stage->dailyCount+app->stage->sceneTotal);
     auto button=[app->actions itemWithTag:ArtStart+i];
     assert(button&&[button.title isEqual:app->stage->items[i][@"name"]]);
     [app choose:button];
     if(app->stage->returning)app->stage->step(.5,0,0,0);
     app->stage->step(1.5,0,0,0);
     assert(app->stage->current==i&&!app->stage->glasses&&!glasses.state&&!app->luluGlasses);
   }
   app->stage->step(4,0,0,0);
   assert(!app->stage->active()&&!app->stage->glasses&&!glasses.state&&app.writes==2);
   [app choose:glasses];
   [app choose:[app->scenarios itemWithTag:Tour]];assert(app->stage->scene()&&app->stage->tour);
   app->stage->step(1.5,0,0,0);finish(app->stage->render(offscreen(dev,240)));
   [app choose:[app->scenarios itemWithTag:StopScene]];
   app->stage->step(.5,0,0,0);assert(!app->stage->active());
   auto record=gallery::entry(entries,app.stored);
   // Recreate from the saved ID, then offer a deliberately missing candidate.
   assert(!gallery::firstRun(@{gallery::selection:app.stored},@{},false));
   auto restored=tea::prepare(root,record,dev);assert(restored&&restored->stage);
   auto failed=tea::prepare([root stringByAppendingPathComponent:@"missing-test-assets"],record,dev);
   assert(!failed&&app->stage&&app->renderer->hit(.5,.75)&&app.writes==2);
   restored.reset();
   pick(app,@"nailv");
   assert(app.writes==3&&app->window==panel&&NSEqualRects(origin,panel.frame));
   assert(!app->stage&&[app.stored isEqual:@"nailv"]&&[app->gestures itemWithTag:PolishGlasses]);
   assert(NSEqualRects(app->view.frame,app->surface.bounds));
   pick(app,@"nailv");assert(app.writes==3);
   assert(![app->actions itemWithTag:WearGlasses]);
   pick(app,@"lulu");assert(app.writes==4&&app->stage->glasses);
   assert([app->actions itemWithTag:WearGlasses].state);
   [app choose:[app->actions itemWithTag:WearGlasses]];
   pick(app,@"nailv");pick(app,@"lulu");
   assert(!app->stage->glasses&&![app->actions itemWithTag:WearGlasses].state);
   puts("Wearing glasses, live toggles, role isolation and return passed");
   [app applicationWillTerminate:[NSNotification notificationWithName:NSApplicationWillTerminateNotification object:NSApp]];
   puts("First run, cancellation, switches, pose reset, saved ID restore, unavailable model, menus, placement and pause passed");
 }
}
