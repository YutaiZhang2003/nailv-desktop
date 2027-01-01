#include "CharacterModel.hpp"
#import "Characters.hpp"
#include <cassert>

static void writeFrame(NSBitmapImageRep *rep,NSString *dir,NSString *name){
 if(!dir)return;
 auto url=[dir stringByAppendingPathComponent:[name stringByAppendingString:@".png"]];
 assert([[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]writeToFile:url atomically:YES]);
}
int main(int argc,char**argv){
 @autoreleasepool{
   auto dev=MTLCreateSystemDefaultDevice();
   NSString *dir=argc>1?[NSString stringWithUTF8String:argv[1]]:@".";
   NSString *output=argc>2?[NSString stringWithUTF8String:argv[2]]:nil;
   auto index=gallery::catalog([dir stringByAppendingPathComponent:@"Characters"]);
   assert(index&&dev);
   for(NSDictionary *row in index[@"characters"])@autoreleasepool{
    try{
     tea::Greeting preview(dir,row,dev);
     auto still=preview.frame(0);
     assert(preview.model.hit(.5,.75)&&!preview.model.hit(.01,.98));
     writeFrame(still,output,row[@"id"]);
     auto rig=preview.model.stage.get();
     if([row[@"id"]isEqual:@"lulu"]){
       assert(rig&&rig->supportsGlasses&&!rig->glasses);
       auto bare=rig->mesh;
       rig->glasses=true;
       auto wearing=preview.frame(0);
       int changed=0;
       for(size_t i=0;i<bare.size();++i){
         auto a=bare[i],b=rig->mesh[i];
         if(a.alpha==b.alpha)continue;
         assert(a.alpha==0&&b.alpha==1&&b.x==a.x&&b.y==a.y);
         ++changed;
       }
       assert(changed>0);
       writeFrame(wearing,output,@"lulu-glasses");
       rig->glasses=false;
       preview.frame(0);
       for(size_t i=0;i<bare.size();++i)assert(bare[i].alpha==rig->mesh[i].alpha);
     }
     preview.start(row);
     int frames=0;
     while(preview.active())@autoreleasepool{
       auto rep=preview.frame(1./30.);
       if(++frames==38)writeFrame(rep,output,[row[@"id"] stringByAppendingString:@"-select"]);
       assert(frames<400);
     }
     NSLog(@"%@ greeting %d frames",row[@"name"],frames);
     if(!rig)continue;
     int layerCount=0;
     for(NSDictionary *item in rig->items)@autoreleasepool{
       rig->play([item[@"i"] intValue]);
       rig->step([item[@"key"]doubleValue],0,0,0);
       tea::finish(rig->render(preview.canvas));
       if(rig->layers)layerCount++;
       writeFrame(tea::portrait(preview.canvas),output,item[@"id"]);
       if(rig->supportsGlasses){
         const auto t=rig->t;
         rig->glasses=true;rig->step(0,0,0,0);
         assert(rig->t==t&&rig->current==[item[@"i"] intValue]);
         tea::finish(rig->render(preview.canvas));
         writeFrame(tea::portrait(preview.canvas),output,[@"glasses-" stringByAppendingString:item[@"id"]]);
       }
       rig->play(-1);
       rig->step(.24,0,0,0);assert(rig->returning);
       rig->step(.25,0,0,0);assert(!rig->active()&&rig->glasses==rig->supportsGlasses);
       rig->glasses=false;
     }
     assert(layerCount==rig->sceneTotal);
     rig->play(rig->dailyCount,true);
     int count=0;
     while(rig->active())@autoreleasepool{
       rig->step(1./12,0,0,0);
       tea::finish(rig->render(preview.canvas));assert(++count<2000);
     }
     NSLog(@"%d daily, %d scenes, %ld expression(s), %d scene frames, hit and handoff passed",
       rig->dailyCount,layerCount,(long)rig->items.count-rig->dailyCount-layerCount,count);
    }catch(const std::exception &e){NSLog(@"%@ failed: %s",row[@"name"],e.what());return 1;}
   }
 }
}
