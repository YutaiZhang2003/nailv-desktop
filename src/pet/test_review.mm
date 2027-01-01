// Run with build-review.sh --test in a bundle with an independent ID.
#define VDESK_REVIEW_TEST
#import "ActionReview.mm"
#include <cassert>

static void checkPlayer(ActionReview *p){
 p->checking=YES;
 auto& track=p->track;
 assert(p->window.isVisible&&p->controls.isVisible&&p->drawCount>0);
 assert(!p->stage&&p->order.count==24&&[NSSet setWithArray:p->order].count==24);
 assert(p->current==ScrollPhone&&track.count==408&&p->playing);
 assert(p->list.selectedTag==p->current);
 [p toggle:nil];assert(p->view.paused&&!p->playing);
 [p next:nil];assert(p->current==SceneStart+int(Scene::Reply)&&track.count==432&&p->playing);
 [p next:nil];assert(track.scene.frame.desk&&track.count==219);
 [p next:nil];assert(p->current==DailyStart+int(Action::AdjustGlasses)&&track.count==144);
 [p next:nil];assert(p->current==PolishGlasses&&track.count==408);
 [p previous:nil];assert(track.count==144);
 [p replay:nil];assert(!p->cursor&&p->playing);
 for(NSNumber *number in p->order)@autoreleasepool{
   int tag=number.intValue;
   assert([p->list selectItemWithTag:tag]);
   [p selectClip:p->list];
   assert(p->current==tag&&p->cursor==0&&p->playing);
   if(tag==SceneStart+int(Scene::Book))assert(track.count==492&&!track.scene.frame.desk);
   if(tag==review::shortBook)assert(track.scene.frame.desk&&track.count==239);
   if(tag==review::shortReply)assert(track.scene.frame.desk&&track.count==219);
   if(tag==ScrollPhone)assert(track.scene.frame.id==Scene::Scroll);
   int mid=track.count/2;
   p->timeline.doubleValue=mid;
   int before=p->drawCount;
   [p scrub:p->timeline];assert(p->cursor==mid&&p->drawCount>before&&p->view.paused&&!p->playing);
   const auto& rig=p->renderer->teaShop->rig;
   auto snap=rig.stream;
   [p forward:nil];assert(p->cursor==mid+1);
   [p back:nil];assert(p->cursor==mid);
   assert(snap.size()==rig.stream.size());
   for(size_t k=0;k<snap.size();k++){
     const auto a=snap[k],b=rig.stream[k];
     if(a.alpha||b.alpha)assert(a.x==b.x&&a.y==b.y&&a.alpha==b.alpha);
   }
   [p seek:track.count-1];assert(track.frames.size()==track.count);
   [p back:nil];p->repeat.state=NSControlStateValueOff;
   [p toggle:nil];[p advanceClock:.06];
   assert(p->cursor==track.count-1&&!p->playing);
   p->repeat.state=NSControlStateValueOn;
   [p back:nil];[p toggle:nil];[p advanceClock:.06];
   assert(p->cursor<4&&p->playing);
   fprintf(stderr,"%s %d frames OK\n",p->list.titleOfSelectedItem.UTF8String,track.count);
 }
 [p choose:[p->gestures itemWithTag:HairTuck]];
 assert(track.scene.frame.id==Scene::Hair);
 [p choose:[p->scenarios itemWithTag:SceneStart+int(Scene::Reply)]];
 assert(track.scene.frame.id==Scene::Reply&&!track.scene.frame.desk);
 for(int i=0;i<3;++i){
   p->speed.selectedSegment=i;[p changeSpeed:nil];
   const int start=p->cursor;
   [p advanceClock:.075];assert(p->cursor==start+(1<<i));
 }
 fprintf(stderr,"PASS AppKit and Metal: 24 clips, seek, rewind, repeat, stop, speed and menus\n");
}
@interface TestReview : ActionReview
@end
@implementation TestReview
-(void)applicationDidFinishLaunching:(NSNotification*)note{
 [super applicationDidFinishLaunching:note];
 window.alphaValue=.03;controls.alphaValue=.03;
 dispatch_after(dispatch_time(DISPATCH_TIME_NOW,700*NSEC_PER_MSEC),dispatch_get_main_queue(),^{
   fprintf(stderr,"Startup: windows %d/%d, paused %d, draws %d, mode %ld, list %ld\n",self->window.isVisible,self->controls.isVisible,self->view.paused,self->drawCount,(long)self->current,(long)self->order.count);
   checkPlayer(self);[NSApp terminate:nil];
 });
}
@end

int main(){
 @autoreleasepool{
   NSApplication *app=NSApplication.sharedApplication;
   [app setActivationPolicy:NSApplicationActivationPolicyAccessory];
   auto pet=[TestReview new];app.delegate=pet;
   [app run];(void)pet;
 }
 return 0;
}
