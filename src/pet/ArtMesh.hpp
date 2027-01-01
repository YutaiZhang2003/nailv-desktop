#pragma once
#import <JavaScriptCore/JavaScriptCore.h>
#include "Render.hpp"
#include "PropCanvas.hpp"

namespace tea {
// The authored solver runs in the system's local JavaScriptCore context. Metal
// handles both character types in the same transparent view and hit testing space.
struct ArtMesh : MetalCanvas {
 JSContext *js;
 JSValue *player,*vertices;
 NSArray<NSDictionary*> *items;
 int dailyCount=0,sceneTotal=0;
 int current=-1,pending=-1;
 double t=0,returnTime=0;
 bool tour=false,returning=false;
 bool supportsGlasses=false,glasses=false;
 vector<Vertex> mesh;
 vector<uint16_t> faces;
 id<MTLTexture> atlas;
 id<MTLBuffer> all;
 NSMutableArray<id<MTLBuffer>> *orders;
 NSArray *layers;

 static NSString *read(NSString *path){
   NSString *value=[NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
   require(value.length>0,"Missing character file");return value;
 }
 static id json(NSString *path,Class type){
   NSData *data=[NSData dataWithContentsOfFile:path];
   id value=data?[NSJSONSerialization JSONObjectWithData:data options:0 error:nil]:nil;
   require([value isKindOfClass:type],"Invalid character file");return value;
 }
 void check(){
   if(js.exception){NSLog(@"Character rig: %@",js.exception);throw std::runtime_error("Rig evaluation failed");}
 }
 template<typename T> static T *array(JSValue *v,size_t& count){
   JSGlobalContextRef ctx=v.context.JSGlobalContextRef;
   auto obj=JSValueToObject(ctx,v.JSValueRef,nullptr);
   require(obj!=nullptr);
   count=JSObjectGetTypedArrayByteLength(ctx,obj,nullptr)/sizeof(T);
   auto offset=JSObjectGetTypedArrayByteOffset(ctx,obj,nullptr);
   auto bytes=(uint8_t*)JSObjectGetTypedArrayBytesPtr(ctx,obj,nullptr);
   require(bytes&&count&&offset%alignof(T)==0);
   return reinterpret_cast<T*>(bytes+offset);
 }
 // JavaScriptCore's interpreter is expensive for hundreds of thousands of
 // multiply-adds per frame. Keep the author's weights, accumulate into the
 // same Float32 vertices, then let the grip and prop solvers read them.
 static BOOL blend(NSData *data,JSValue *batch,JSValue *output){
   size_t n,length;
   const double *list=array<double>(batch,n);
   // A typed array pointer is only guaranteed until the next JSC call.
   const vector<double> plan(list,list+n);
   const float *xy=(const float*)data.bytes;
   const size_t size=data.length/sizeof(float);
   float *v=array<float>(output,length);
   size_t i=0;
   while(i+4<=n){
     size_t start=plan[i++],end=plan[i++],count=plan[i++];
     if(start>=end||end>length||end%5||start%5||count>256||i+count*2>=n)return NO;
     for(size_t j=start;j<end;j+=5)v[j]=v[j+1]=0;
     for(size_t a=0;a<count;a++){
       size_t r=plan[i++];
       if(r>size||2*((end-start)/5)>size-r)return NO;
       double weight=plan[i++];
       for(size_t j=start;j<end;j+=5,r+=2){
         v[j]+=weight*xy[r];v[j+1]+=weight*xy[r+1];
       }
     }
     float alpha=plan[i++];
     for(size_t j=start;j<end;j+=5)v[j+4]=alpha;
   }
   return i==n;
 }
 id<MTLBuffer> elements(JSValue *v,bool whole){
   size_t n;const auto *data=array<uint16_t>(v,n);
   require(n%3==0&&n<=600000&&*std::max_element(data,data+n)<mesh.size());
   if(whole)faces.assign(data,data+n);
   auto b=[device newBufferWithBytes:data length:n*sizeof(uint16_t) options:MTLResourceStorageModeShared];
   require(b!=nil);return b;
 }
 ArtMesh(NSString *folder,NSDictionary *record,id<MTLDevice> dev):MetalCanvas(dev){
   NSString *base=[folder stringByAppendingPathComponent:@"Model"];
   auto path=[&](NSString *name){return [base stringByAppendingPathComponent:name];};
   NSDictionary *ref=json(path([record[@"model"] lastPathComponent]),NSDictionary.class)[@"FileReferences"];
   require([ref isKindOfClass:NSDictionary.class]&&[ref[@"Moc"] isKindOfClass:NSString.class]&&
           [ref[@"Textures"] isKindOfClass:NSArray.class]&&[ref[@"Textures"] count]==1&&[ref[@"Textures"][0] isKindOfClass:NSString.class]);
   atlas=load(path(ref[@"Textures"][0]),true,2048,2048);
   NSMutableArray *entries=[NSMutableArray array],*tracks=[NSMutableArray array];
   for(NSString *name in @[@"daily",@"scenes",@"expressions"]){
     NSArray *clips=json(path([name stringByAppendingString:@".json"]),NSArray.class);
     if([name isEqual:@"daily"])dailyCount=int(clips.count);
     if([name isEqual:@"scenes"])sceneTotal=int(clips.count);
     for(NSDictionary *clip in clips){
       require([clip isKindOfClass:NSDictionary.class]&&[clip[@"file"] isKindOfClass:NSString.class]&&
               [clip[@"name"] isKindOfClass:NSString.class]&&[clip[@"id"] isKindOfClass:NSString.class]&&
               [clip[@"seconds"] doubleValue]>0&&[clip[@"i"] integerValue]==entries.count);
       [entries addObject:clip];[tracks addObject:read(path(clip[@"file"]))];
     }
   }
   require(dailyCount>0&&sceneTotal>0);
   items=entries;
   js=[JSContext new];
   [js evaluateScript:read([folder stringByAppendingPathComponent:@"rig.js"])];check();
   [js evaluateScript:read([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"player.js"])];check();
   NSData *data=[NSData dataWithContentsOfFile:path(ref[@"Moc"]) options:NSDataReadingMappedIfSafe error:nil];
   require(data.length>2048&&data.length<64000000,"Invalid model");
   auto bytes=JSObjectMakeArrayBufferWithBytesNoCopy(js.JSGlobalContextRef,(void*)data.bytes,data.length,
     [](void*,void *owner){CFRelease(owner);},(void*)CFBridgingRetain(data),nullptr);
   require(bytes);
   JSValue *source=[JSValue valueWithJSValueRef:bytes inContext:js];
   js[@"blendPositions"]=^BOOL(JSValue *batch,JSValue *output){return blend(data,batch,output);};
   player=[js[@"mountRig"]callWithArguments:@[source,items,tracks]];check();require(player.isObject);
   supportsGlasses=[player[@"supportsGlasses"]toBool];
   vertices=player[@"vertices"];size_t n;
   array<float>(vertices,n);require(n%5==0&&n/5<65536);mesh.resize(n/5);
   all=elements(player[@"indices"],true);
   orders=[NSMutableArray array];
   JSValue *sets=player[@"orders"];
   for(int i=0;i<[sets[@"length"]toInt32];i++)[orders addObject:elements(sets[i],false)];
   step(0,0,0,0);
   require(hit(.5,.75),"Empty initial pose");
 }
 bool hit(float x,float y)const{return contains(x,y,mesh,faces);}
 int index(NSString *key)const{
   for(int i=0;i<items.count;i++)if([items[i][@"id"]isEqual:key])return i;
   return -1;
 }
 bool active()const{return current>=0;}
 bool scene()const{return current>=dailyCount&&current<dailyCount+sceneTotal;}
 void play(int next,bool series=false){
   if(next< -1||next>=int(items.count))return;
   tour=series;
   pending=next;
   if(returning)return;
   if(active()&&t>.04&&t<[items[current][@"seconds"]doubleValue]-.04){
     [player invokeMethod:@"withdraw" withArguments:@[@(current),@(t)]];check();
     returning=true;returnTime=0;
   }else{current=next;t=0;}
 }
 void step(double dt,double x,double y,double sway,bool allowShift=false){
   if(returning){
     returnTime+=dt;
     if(returnTime>=.48){returning=false;current=pending;t=0;}
   }else if(active()){
     t+=dt;
     if(t>=[items[current][@"seconds"]doubleValue]){
       if(tour&&current+1<dailyCount+sceneTotal)current++;
       else{current=-1;tour=false;}
       t=0;
     }
   }
   JSValue *list=[player invokeMethod:@"frame" withArguments:@[@(dt),@(x),@(y),@(sway),@(current),@(t),@(returning?returnTime/.48:0.),@(glasses),@(allowShift)]];
   check();layers=list.isArray?list.toArray:nil;
   size_t size;auto p=array<float>(vertices,size);
   require(size==mesh.size()*5);
   for(auto &v:mesh){v={p[0],p[1],p[2],p[3],p[4]};p+=5;}
 }
 id<MTLTexture> drawLayer(NSArray *ops,int w,int h){
   vector<uint8_t> pixels(w*h*4);
   auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
   auto ctx=CGBitmapContextCreate(pixels.data(),w,h,8,w*4,space,(uint32_t)kCGImageAlphaPremultipliedLast|(uint32_t)kCGBitmapByteOrder32Big);
   CGColorSpaceRelease(space);require(ctx);
   props::draw(ctx,ops,w,h);CGContextRelease(ctx);
   auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:NO];
   desc.storageMode=MTLStorageModeShared;desc.usage=MTLTextureUsageShaderRead;
   auto texture=[device newTextureWithDescriptor:desc];
   [texture replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:pixels.data() bytesPerRow:w*4];
   return texture;
 }
 id<MTLCommandBuffer> render(id<MTLTexture> target,id<CAMetalDrawable> drawable=nil){
   auto pass=[MTLRenderPassDescriptor renderPassDescriptor];auto c=pass.colorAttachments[0];
   c.texture=target;c.loadAction=MTLLoadActionClear;c.storeAction=MTLStoreActionStore;c.clearColor=MTLClearColorMake(0,0,0,0);
   auto cmd=[queue commandBuffer];auto enc=[cmd renderCommandEncoderWithDescriptor:pass];
   [enc setRenderPipelineState:pipeline];[enc setCullMode:MTLCullModeNone];
   const float zero=0;[enc setFragmentBytes:&zero length:sizeof(zero) atIndex:0];
   auto vb=[device newBufferWithBytes:mesh.data() length:mesh.size()*sizeof(Vertex) options:MTLResourceStorageModeShared];
   auto draw=[&](id<MTLBuffer> indices){
     [enc setVertexBuffer:vb offset:0 atIndex:0];[enc setFragmentTexture:atlas atIndex:0];
     [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:indices.length/2 indexType:MTLIndexTypeUInt16 indexBuffer:indices indexBufferOffset:0];
   };
   if(!layers)draw(all);
   else for(int k=0;k<3;k++){
     if([layers[k+2]isKindOfClass:NSArray.class]){
       constexpr float x=1/3.5f,y=.5f;
       static constexpr Vertex quad[]={{-x,-y,0,0,1},{-x,y,0,1,1},{x,-y,1,0,1},{x,y,1,1,1}};
       int w=std::clamp(int(target.width),320,880);
       auto texture=drawLayer(layers[k+2],w,w*7/4);
       [enc setVertexBytes:quad length:sizeof(quad) atIndex:0];[enc setFragmentTexture:texture atIndex:0];
       [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
     }
     if(k<2)draw(orders[[layers[k]intValue]]);
   }
   [enc endEncoding];if(drawable)[cmd presentDrawable:drawable];[cmd commit];return cmd;
 }
};
}
