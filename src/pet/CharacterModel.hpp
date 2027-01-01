#pragma once
#include "ArtMesh.hpp"
#include "Actions.hpp"
#include <memory>

namespace tea {
struct CharacterModel {
 std::unique_ptr<Renderer> teaShop;
 std::unique_ptr<ArtMesh> stage;
 CharacterModel(NSString *resources,NSDictionary *record,id<MTLDevice> device){
   if([record[@"runtime"] isEqual:@"nailv"])
     teaShop=std::make_unique<Renderer>([resources stringByAppendingPathComponent:@"Nailv"],device);
   else{
     NSString *gallery=[resources stringByAppendingPathComponent:@"Characters"];
     stage=std::make_unique<ArtMesh>([gallery stringByAppendingPathComponent:record[@"id"]],record,device);
   }
 }
 bool hit(float x,float y)const{return stage?stage->hit(x,y):teaShop->hit(x,y);}
 id<MTLCommandBuffer> render(id<MTLTexture> target,const Pose& p,id<CAMetalDrawable> display=nil,const SceneFrame& scene={},double dt=0){
   return stage?stage->render(target,display):teaShop->render(target,p,display,false,scene,dt);
 }
};
inline id<MTLTexture> offscreen(id<MTLDevice> device,int width){
 auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:width height:width*7/4 mipmapped:NO];
 desc.storageMode=MTLStorageModeShared;desc.usage=MTLTextureUsageRenderTarget;
 auto result=[device newTextureWithDescriptor:desc];require(result!=nil);
 return result;
}
inline void finish(id<MTLCommandBuffer> command){
 [command waitUntilCompleted];require(command!=nil&&!command.error,"Character render failed");
}
// Transaction boundary for initial load and switching. The current renderer
// stays alive until the candidate has drawn a valid frame on this GPU.
inline std::shared_ptr<CharacterModel> prepare(NSString *resources,NSDictionary *record,id<MTLDevice> device){
 try{
   auto candidate=std::make_shared<CharacterModel>(resources,record,device);
   finish(candidate->render(offscreen(device,160),Animator{}.pose));
   require(candidate->hit(.5,.75),"Empty model");
   return candidate;
 }catch(const std::exception &error){NSLog(@"%@ unavailable: %s",record[@"name"],error.what());return {};}
}
inline NSBitmapImageRep *portrait(id<MTLTexture> canvas){
 const NSUInteger w=canvas.width,h=canvas.height;
 auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h bitsPerSample:8
   samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
   bitmapFormat:0 bytesPerRow:w*4 bitsPerPixel:32];
 [canvas getBytes:rep.bitmapData bytesPerRow:w*4 fromRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0];
 auto *px=rep.bitmapData;
 for(NSUInteger j=0;j<w*h*4;j+=4)std::swap(px[j],px[j+2]);
 return rep;
}
// Short independent previews. Never advance, reset or retarget the pet on the desktop.
struct Greeting {
 CharacterModel model;
 id<MTLTexture> canvas;
 Animator idle;
 ActionPlayer gesture;
 Greeting(NSString *resources,NSDictionary *record,id<MTLDevice> dev,int width=400)
   :model(resources,record,dev),canvas(offscreen(dev,width)){}
 void start(NSDictionary *record){
   if(model.stage){
     int choice=model.stage->index(record[@"greeting"]);
     model.stage->play(choice>=0?choice:0);
   }else gesture.play(Action::Wave);
 }
 bool active()const{return model.stage?model.stage->active():gesture.active();}
 NSBitmapImageRep *frame(double dt){
   if(model.stage)model.stage->step(dt,0,0,0);
   auto pose=gesture.tick(dt,idle.pose);
   finish(model.render(canvas,pose,nil,{},dt));
   return portrait(canvas);
 }
};
}
