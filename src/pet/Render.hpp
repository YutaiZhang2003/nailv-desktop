#pragma once
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <ImageIO/ImageIO.h>
#include "Shoulder.hpp"
namespace tea {
const char* shader=R"METAL(
#include <metal_stdlib>
using namespace metal;
struct Point { float x,y,u,v,alpha; };
struct Fragment { float4 p [[position]]; float2 st; float a; };
vertex Fragment shape(uint i [[vertex_id]],const device Point *points [[buffer(0)]]) {
  Point v=points[i]; return {float4(v.x*3.5f,-2.0f*v.y,0,1),float2(v.u,v.v),v.alpha};
}
fragment float4 colorize(Fragment in [[stage_in]],texture2d<float> atlas [[texture(0)]], constant float &stone [[buffer(0)]]) {
  constexpr sampler s(coord::normalized, address::clamp_to_edge, mag_filter::linear,min_filter::linear,mip_filter::linear,max_anisotropy(4));
  float4 rgba=atlas.sample(s,in.st);
  float luma=dot(rgba.rgb,float3(.30,.59,.11));
  rgba.rgb=mix(rgba.rgb,luma*float3(.86,.93,1.),stone);
  return rgba*clamp(in.a,0.f,1.f);
}
)METAL";
struct Renderer {
 Rig rig;
 vector<unsigned char> silhouette;
 id<MTLDevice> device;
 id<MTLCommandQueue> queue;
 id<MTLRenderPipelineState> pipeline;
 id<MTLTexture> atlas, scenery;
 Stage stage;
 std::array<int,Stage::Count> starts;
 int eyewearFirst,eyewearEnd;
 id<MTLBuffer> indices;
 Renderer(NSString *folder,id<MTLDevice> dev):rig([[folder stringByAppendingPathComponent:@"Nailv.moc3"] fileSystemRepresentation]),device(dev){
  require(device!=nil,"Metal unavailable");
  queue=[device newCommandQueue];
  NSError *error=nil;
  id<MTLLibrary> lib=[dev newLibraryWithSource:[NSString stringWithUTF8String:shader] options:nil error:&error];
  if(!lib){NSLog(@"%@",error);require(false,"Metal shaders could not be compiled");}
  auto cfg=[MTLRenderPipelineDescriptor new];
  cfg.vertexFunction=[lib newFunctionWithName:@"shape"];
  cfg.fragmentFunction=[lib newFunctionWithName:@"colorize"];
  auto c=cfg.colorAttachments[0];c.pixelFormat=MTLPixelFormatBGRA8Unorm;
  c.blendingEnabled=YES;
  c.sourceRGBBlendFactor=MTLBlendFactorOne;c.sourceAlphaBlendFactor=MTLBlendFactorOne;
  c.destinationRGBBlendFactor=MTLBlendFactorOneMinusSourceAlpha;c.destinationAlphaBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
  pipeline=[dev newRenderPipelineStateWithDescriptor:cfg error:&error];
  if(!pipeline){NSLog(@"%@",error);require(false,"Metal render pipeline unavailable");}
  require(rig.shapes.size()==Stage::split[Stage::Front],"Incompatible scene rig");
  shoulder::bind(rig);
  const int *offset=rig.col(45,rig.shapes.size());
  eyewearFirst=offset[22];eyewearEnd=offset[24];
  for(int k=0;k<Stage::Front;k++)starts[k]=offset[Stage::split[k]];
  starts[Stage::Front]=int(rig.triangles.size());
  // A source build uses the new material next to Stage.png. Packaged
  // builds store it in the model's regular texture slot.
  NSString *material=[folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Costume.png"];
  if(![NSFileManager.defaultManager fileExistsAtPath:material])
    material=[folder stringByAppendingPathComponent:@"textures/texture_00.png"];
  atlas=load(material,true);
  scenery=load([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Stage.png"],false);
  indices=[dev newBufferWithBytes:rig.triangles.data() length:sizeof(uint16_t)*rig.triangles.size() options:MTLResourceStorageModeShared];
 }
 id<MTLTexture> load(NSString *tex,bool character){
  CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:tex],nullptr);
  require(src,"Missing atlas");
  CGImageRef im=CGImageSourceCreateImageAtIndex(src,0,nullptr);CFRelease(src);require(im,"PNG could not be loaded");
  size_t w=CGImageGetWidth(im),h=CGImageGetHeight(im);
  require(character?(w==shoulder::width&&h==shoulder::height):(w==stageWidth&&h==stageHeight));
  vector<uint8_t> pixels(w*h*4);
  auto cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  auto ctx=CGBitmapContextCreate(pixels.data(),w,h,8,4*w,cs,(uint32_t)kCGImageAlphaPremultipliedLast|(uint32_t)kCGBitmapByteOrder32Big);
  CGContextSetBlendMode(ctx,kCGBlendModeCopy);
  CGContextDrawImage(ctx,CGRectMake(0,0,w,h),im);
  CGImageRelease(im);CGContextRelease(ctx);CGColorSpaceRelease(cs);
  if(character){
    silhouette.resize(w*h);for(size_t i=0;i<w*h;++i)silhouette[i]=pixels[4*i+3];}
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:YES];
  desc.storageMode=MTLStorageModeShared;desc.usage=MTLTextureUsageShaderRead;
  auto texture=[device newTextureWithDescriptor:desc];
  [texture replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:pixels.data() bytesPerRow:w*4];
  auto cmd=[queue commandBuffer];auto blit=[cmd blitCommandEncoder];[blit generateMipmapsForTexture:texture];[blit endEncoding];[cmd commit];[cmd waitUntilCompleted];
  require(!cmd.error,"Cannot create mipmaps");
  return texture;
 }
 bool hit(float nx,float ny) const{
  if(nx<0||nx>1||ny<0||ny>1)return false;
  float x=(nx*2-1)/3.5f,y=.5f-ny;
  const auto &t=rig.triangles;
  for(size_t i=0;i<t.size();i+=3){
    const auto &a=rig.stream[t[i]],&b=rig.stream[t[i+1]],&c=rig.stream[t[i+2]];
    if(x<std::min({a.x,b.x,c.x})||x>std::max({a.x,b.x,c.x})||y<std::min({a.y,b.y,c.y})||y>std::max({a.y,b.y,c.y}))continue;
    float det=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
    if(std::abs(det)<1e-10f)continue;
    float u=((x-a.x)*(c.y-a.y)-(y-a.y)*(c.x-a.x))/det,v=((y-a.y)*(b.x-a.x)-(x-a.x)*(b.y-a.y))/det;
    float w=1-u-v;if(u<0||v<0||w<0)continue;
    int sx=std::clamp(int((a.u*w+b.u*u+c.u*v)*shoulder::width),0,shoulder::width-1),sy=std::clamp(int((a.v*w+b.v*u+c.v*v)*shoulder::height),0,shoulder::height-1);
    if((a.alpha*w+b.alpha*u+c.alpha*v)*silhouette[sy*shoulder::width+sx]>55)return true;
  }
  return false;
 }
 id<MTLCommandBuffer> render(id<MTLTexture> target,const Pose& pose,id<CAMetalDrawable> drawable=nil,bool paper=false,const SceneFrame& scene={}){
  rig.evaluate(pose,true);
  if(scene.visible())stage.prepare(rig,scene,pose);
  return renderPrepared(target,drawable,paper,scene);
 }
 // The guide exporter poses the same mesh with a different hand cue.
 id<MTLCommandBuffer> renderPrepared(id<MTLTexture> target,id<CAMetalDrawable> drawable,bool paper,const SceneFrame& scene){
  shoulder::pose(rig,scene);
  const auto &v=rig.stream;
  auto vb=[device newBufferWithBytes:v.data() length:sizeof(Vertex)*v.size() options:MTLResourceStorageModeShared];
  auto pass=[MTLRenderPassDescriptor renderPassDescriptor];auto c=pass.colorAttachments[0];
  c.texture=target;c.loadAction=MTLLoadActionClear;c.storeAction=MTLStoreActionStore;
  c.clearColor=paper?MTLClearColorMake(.983,.966,.931,1):MTLClearColorMake(0,0,0,0);
  auto cmd=[queue commandBuffer];auto enc=[cmd renderCommandEncoderWithDescriptor:pass];
  [enc setRenderPipelineState:pipeline];[enc setCullMode:MTLCullModeNone];
  const float gray=scene.id==Scene::Football?scene.alpha*act::stone(scene.t):0.f, clear=0;
  auto character=[&](int begin,int end){
    [enc setFragmentBytes:&gray length:sizeof(gray) atIndex:0];
    [enc setVertexBuffer:vb offset:0 atIndex:0];[enc setFragmentTexture:atlas atIndex:0];
    [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:end-begin indexType:MTLIndexTypeUInt16 indexBuffer:indices indexBufferOffset:sizeof(uint16_t)*begin];
  };
  if(!scene.visible())character(0,int(rig.triangles.size()));
  else for(int i=0;i<Stage::Count;i++){
    auto &fx=stage.fx[i];
    if(!fx.empty()){
      auto layer=[device newBufferWithBytes:fx.data() length:sizeof(Vertex)*fx.size() options:MTLResourceStorageModeShared];
      [enc setFragmentBytes:(i==Stage::Held?&gray:&clear) length:sizeof(clear) atIndex:0];
      [enc setVertexBuffer:layer offset:0 atIndex:0];[enc setFragmentTexture:scenery atIndex:0];
      [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:fx.size()];
    }
    // While wiping, the actual glasses travel in front of the collar
    // and thumbs but under the cloth. Never draw a second pair.
    const bool cleaning=scene.id==Scene::Polish;
    if(cleaning&&i==Stage::Back){
      character(starts[i],eyewearFirst);
      character(eyewearEnd,starts[i+1]);
    }else if(i<Stage::Front)character(starts[i],starts[i+1]);
    if(cleaning&&i==Stage::Table)character(eyewearFirst,eyewearEnd);
  }
  [enc endEncoding];if(drawable)[cmd presentDrawable:drawable];[cmd commit];return cmd;
 }
};
}
