#import "PetShortcuts.hpp"
#include <cassert>

@interface ShortcutProbe : NSObject
@property(nonatomic) int chats, calendars;
@end
@implementation ShortcutProbe
-(void)chat:(id)sender{_chats++;}
-(void)calendar:(id)sender{_calendars++;}
@end

int main(){
 @autoreleasepool{
   [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
   auto probe=[ShortcutProbe new];
   auto chat=[[PetShortcut alloc] initWithSymbol:@"ellipsis.bubble" label:@"对话" target:probe action:@selector(chat:)];
   auto calendar=[[PetShortcut alloc] initWithSymbol:@"calendar" label:@"日历" target:probe action:@selector(calendar:)];
   auto body=[[NSView alloc] initWithFrame:NSMakeRect(0,0,160,280)];
   body.autoresizingMask=NSViewWidthSizable|NSViewHeightSizable;
   auto surface=[[PetSurface alloc] initWithCharacter:body chat:chat calendar:calendar];
   auto panel=[[NSPanel alloc] initWithContentRect:surface.frame styleMask:NSWindowStyleMaskBorderless|NSWindowStyleMaskNonactivatingPanel backing:NSBackingStoreBuffered defer:NO];
   panel.contentView=surface;
   double now=1;
   auto move=[&](NSPoint p,double dt=1./45,bool enabled=true){
     now+=dt;
     return [surface updatePointer:p time:now enabled:enabled];
   };
   const int heights[]={196,280,392,518};
   for(int h:heights){
     CGFloat w=round(h*4./7);
     [panel setContentSize:NSMakeSize(w,h)];
     assert(NSEqualRects(surface.bounds,body.frame));
     assert(NSContainsRect(body.bounds,chat.frame)&&NSContainsRect(body.bounds,calendar.frame));
     assert(NSMinX(chat.frame)>w*.65&&NSMinY(chat.frame)>NSMaxY(calendar.frame));
     NSPoint center=NSMakePoint(w*.5,h*.5),hat=NSMakePoint(w*.7,h*.80);
     NSPoint a=NSMakePoint(NSMidX(chat.frame),NSMidY(chat.frame));
     NSPoint b=NSMakePoint(NSMidX(calendar.frame),NSMidY(calendar.frame));
     assert(!move(center)&&chat.hidden&&calendar.hidden&&[surface hitTest:a]==body);
     for(int i=0;i<9;i++)assert(!move(hat));
     assert(chat.alphaValue==1&&calendar.alphaValue==1&&!chat.hidden&&!calendar.hidden);
     assert(move(a)&&chat.hovered&&!calendar.hovered&&[surface hitTest:a]==chat);
     assert([chat acceptsFirstMouse:nil]&&[calendar acceptsFirstMouse:nil]);
     [chat performClick:nil];
     assert(!move(NSMakePoint(a.x,NSMinY(chat.frame)-1)));
     assert(!move(center,.10)&&chat.alphaValue==1);
     assert(move(b)&&!chat.hovered&&calendar.hovered&&[surface hitTest:b]==calendar);
     [calendar performClick:nil];
     for(int i=0;i<18;i++)assert(!move(center));
     assert(chat.hidden&&calendar.hidden&&[surface hitTest:b]==body);
     assert(move(a)&&!chat.hidden);
     assert(!move(a,.01,false)&&chat.hidden&&calendar.hidden);
   }
   assert(probe.chats==4&&probe.calendars==4);
   puts("PASS   pet shortcuts at four sizes, hit areas, inactive first click, distinct actions, gap, grace, leave and click-through");
 }
 return 0;
}
