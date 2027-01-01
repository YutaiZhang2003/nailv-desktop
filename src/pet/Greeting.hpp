#pragma once
#include "CharacterModel.hpp"
#import "Characters.hpp"

// A single worker per selector. Dropping or changing a selection cancels both
// its pending work and any frames already queued for the main thread.
@interface CardReaction : NSOperation
@property(weak) CharacterCard *tile;
@property(copy) NSString *resources;
@property(copy) NSDictionary *record;
@property(strong) id<MTLDevice> device;
@property BOOL glasses;
@end
@implementation CardReaction
-(void)main{
 @autoreleasepool{
   try{
     if(self.cancelled)return;
     tea::Greeting preview(_resources,_record,_device);
     if(auto rig=preview.model.stage.get())rig->glasses=_glasses&&rig->supportsGlasses;
     preview.start(_record);
     double last=CACurrentMediaTime();
     while(!self.cancelled&&preview.active())@autoreleasepool{
       const double now=CACurrentMediaTime();
       auto bitmap=preview.frame(std::clamp(now-last,0.,.085));last=now;
       dispatch_async(dispatch_get_main_queue(),^{
         CharacterCard *target=self.tile;
         if(self.cancelled||!target.chosen||!target.window.isVisible)return;
         auto frame=[[NSImage alloc]initWithSize:bitmap.size];[frame addRepresentation:bitmap];
         target.animation=frame;target.needsDisplay=YES;
       });
       double wait=last+1./30-CACurrentMediaTime();
       if(wait>0)[NSThread sleepForTimeInterval:wait];
     }
   }catch(const std::exception &error){NSLog(@"Preview unavailable: %s",error.what());}
 }
}
@end

namespace gallery {
inline void connectReactions(CharacterPicker *picker,NSString *resources,id<MTLDevice> device,NSOperationQueue *worker,BOOL luluGlasses=NO){
 if(picker.seaside){
   for(CharacterCard *tile in picker.cards)if([tile.record[@"id"]isEqual:@"lulu"])
     ((GardenCard*)tile).glasses=luluGlasses;
   return;
 }
 if(luluGlasses)for(CharacterCard *tile in picker.cards)if([tile.record[@"id"]isEqual:@"lulu"]){
   auto base=[resources stringByAppendingPathComponent:@"Characters/lulu"];
   tile.portrait=art(base,@"portrait-glasses.png")?:tile.portrait;
 }
 __weak CharacterPicker *owner=picker;
 picker.react=^(CharacterCard *tile){
   [worker cancelAllOperations];
   for(CharacterCard *other in owner.cards){other.animation=nil;other.needsDisplay=YES;}
   if(NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)return;
   CardReaction *play=[CardReaction new];
   play.glasses=luluGlasses&&[tile.record[@"id"]isEqual:@"lulu"];
   play.tile=tile;play.resources=resources;play.device=device;play.record=tile.record;
   [worker addOperation:play];
 };
}
}
