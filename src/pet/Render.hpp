#pragma once
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <Metal/Metal.h>
#import <MetalKit/MetalKit.h>
#import <ImageIO/ImageIO.h>
#include "Drape.hpp"
namespace tea {
const char* shader=R"METAL(
#include <metal_stdlib>
using namespace metal;
struct Point { float x,y,u,v,alpha,shade,edge; };
struct Fragment { float4 p [[position]]; float2 st; float a,shade; };
vertex Fragment shape(uint i [[vertex_id]],const device Point *points [[buffer(0)]]) {
  Point v=points[i];
  // Interpolate the signed distance through the triangle. Only clamp
  // after interpolation so the cloth edge keeps a two-pixel soft rim.
  return {float4(v.x*3.5f,-2.0f*v.y,0,1),float2(v.u,v.v),v.alpha*(.5f+.5f*v.edge),v.shade};
}
fragment float4 colorize(Fragment in [[stage_in]],texture2d<float> atlas [[texture(0)]], constant float &stone [[buffer(0)]]) {
  constexpr sampler s(coord::normalized, address::clamp_to_edge, mag_filter::linear,min_filter::linear,mip_filter::linear,max_anisotropy(4));
  float4 rgba=atlas.sample(s,in.st);
  // Cast on the knit itself. Preserve the alpha at the drawn contour.
  rgba.rgb*=1.f-clamp(in.shade,0.f,1.f)*float3(.48,.50,.43);
  float luma=dot(rgba.rgb,float3(.30,.59,.11));
  rgba.rgb=mix(rgba.rgb,luma*float3(.86,.93,1.),stone);
  return rgba*clamp(in.a,0.f,1.f);
}
)METAL";
struct MetalCanvas {
 vector<unsigned char> silhouette;
 id<MTLDevice> device;
 id<MTLCommandQueue> queue;
 id<MTLRenderPipelineState> pipeline;
 int atlasWidth=0,atlasHeight=0;
 explicit MetalCanvas(id<MTLDevice> dev):device(dev){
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
 }
 id<MTLTexture> load(NSString *tex,bool character,int width,int height){
  CGImageSourceRef src=CGImageSourceCreateWithURL((__bridge CFURLRef)[NSURL fileURLWithPath:tex],nullptr);
  require(src,"Missing atlas");
  CGImageRef im=CGImageSourceCreateImageAtIndex(src,0,nullptr);CFRelease(src);require(im,"PNG could not be loaded");
  size_t w=CGImageGetWidth(im),h=CGImageGetHeight(im);
  if(w!=width||h!=height){CGImageRelease(im);require(false,"Incompatible atlas");}
  vector<uint8_t> pixels(w*h*4);
  auto cs=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
  auto ctx=CGBitmapContextCreate(pixels.data(),w,h,8,4*w,cs,(uint32_t)kCGImageAlphaPremultipliedLast|(uint32_t)kCGBitmapByteOrder32Big);
  CGContextSetBlendMode(ctx,kCGBlendModeCopy);
  CGContextDrawImage(ctx,CGRectMake(0,0,w,h),im);
  CGImageRelease(im);CGContextRelease(ctx);CGColorSpaceRelease(cs);
  if(character){
    atlasWidth=width;atlasHeight=height;
    silhouette.resize(w*h);for(size_t i=0;i<w*h;++i)silhouette[i]=pixels[4*i+3];}
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:w height:h mipmapped:YES];
  desc.storageMode=MTLStorageModeShared;desc.usage=MTLTextureUsageShaderRead;
  auto texture=[device newTextureWithDescriptor:desc];
  require(texture!=nil,"Cannot allocate texture");
  [texture replaceRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0 withBytes:pixels.data() bytesPerRow:w*4];
  auto cmd=[queue commandBuffer];auto blit=[cmd blitCommandEncoder];[blit generateMipmapsForTexture:texture];[blit endEncoding];[cmd commit];[cmd waitUntilCompleted];
  require(!cmd.error,"Cannot create mipmaps");
  return texture;
 }
 bool contains(float nx,float ny,const vector<Vertex>& stream,const vector<uint16_t>& t) const{
  if(nx<0||nx>1||ny<0||ny>1)return false;
  float x=(nx*2-1)/3.5f,y=.5f-ny;
  for(size_t i=0;i<t.size();i+=3){
    const auto &a=stream[t[i]],&b=stream[t[i+1]],&c=stream[t[i+2]];
    if(x<std::min({a.x,b.x,c.x})||x>std::max({a.x,b.x,c.x})||y<std::min({a.y,b.y,c.y})||y>std::max({a.y,b.y,c.y}))continue;
    float det=(b.x-a.x)*(c.y-a.y)-(b.y-a.y)*(c.x-a.x);
    if(std::abs(det)<1e-10f)continue;
    float u=((x-a.x)*(c.y-a.y)-(y-a.y)*(c.x-a.x))/det,v=((y-a.y)*(b.x-a.x)-(x-a.x)*(b.y-a.y))/det;
    float w=1-u-v;if(u<0||v<0||w<0)continue;
    int sx=std::clamp(int((a.u*w+b.u*u+c.u*v)*atlasWidth),0,atlasWidth-1),sy=std::clamp(int((a.v*w+b.v*u+c.v*v)*atlasHeight),0,atlasHeight-1);
    auto coverage=[](const Vertex& p){return p.alpha*(.5f+.5f*p.edge);};
    float alpha=std::clamp(coverage(a)*w+coverage(b)*u+coverage(c)*v,0.f,1.f);
    if(alpha*silhouette[sy*atlasWidth+sx]>55)return true;
  }
  return false;
 }
};
struct Renderer : MetalCanvas {
 Rig rig;
 Drape drape;
 id<MTLTexture> atlas, scenery;
 Stage stage;
 std::array<int,Stage::Count> starts;
 int neckline,eyewearFirst,eyewearEnd;
 id<MTLBuffer> indices;
 Renderer(NSString *folder,id<MTLDevice> dev):MetalCanvas(dev),rig([[folder stringByAppendingPathComponent:@"Nailv.moc3"] fileSystemRepresentation]){
  require(rig.shapes.size()==Stage::split[Stage::Front],"Incompatible scene rig");
  shoulder::bind(rig);
  drape.bind(rig);
  const int *offset=rig.col(45,rig.shapes.size());
  // The independent hem and its lining sit immediately behind the body.
  auto afterPleat=[&](int mesh){return offset[mesh]+(mesh>=5?Drape::pleatIndices:0);};
  neckline=afterPleat(5);eyewearFirst=afterPleat(22);eyewearEnd=afterPleat(24);
  for(int k=0;k<Stage::Front;k++)starts[k]=afterPleat(Stage::split[k]);
  starts[Stage::Held]+=Drape::indices;
  starts[Stage::Front]=drape.left.firstIndex-Drape::behind;
  // A source build uses the new material next to Stage.png. Packaged
  // builds store it in the model's regular texture slot.
  NSString *material=[folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Costume.png"];
  if(![NSFileManager.defaultManager fileExistsAtPath:material])
    material=[folder stringByAppendingPathComponent:@"textures/texture_00.png"];
  atlas=load(material,true,shoulder::width,shoulder::height);
  scenery=load([folder.stringByDeletingLastPathComponent stringByAppendingPathComponent:@"Stage.png"],false,stageWidth,stageHeight);
  indices=[dev newBufferWithBytes:rig.triangles.data() length:sizeof(uint16_t)*rig.triangles.size() options:MTLResourceStorageModeShared];
 }
 bool hit(float nx,float ny)const{return contains(nx,ny,rig.stream,rig.triangles);}
 id<MTLCommandBuffer> render(id<MTLTexture> target,const Pose& pose,id<CAMetalDrawable> drawable=nil,bool paper=false,const SceneFrame& scene={},double dt=1./60){
  rig.evaluate(pose,true);
  stage.prepare(rig,scene,pose);
  return renderPrepared(target,drawable,paper,scene,dt);
 }
 // The guide exporter poses the same mesh with a different hand cue.
 id<MTLCommandBuffer> renderPrepared(id<MTLTexture> target,id<CAMetalDrawable> drawable,bool paper,const SceneFrame& scene,double dt=1./60){
  shoulder::pose(rig,scene);
  drape.pose(rig,scene,dt);
  // While seeking, advance the cloth and fringe through skipped frames
  // without allocating GPU buffers or presenting intermediate pictures.
  if(!target)return nil;
  const auto &v=rig.stream;
  // Upload only the grids used by this pose.
  const auto& left=drape.left;
  const bool reaching=v[left.arm].alpha>0;
  const size_t count=drape.turning?v.size():reaching?drape.shortPlain:left.lining;
  auto vb=[device newBufferWithBytes:v.data() length:sizeof(Vertex)*count options:MTLResourceStorageModeShared];
  auto pass=[MTLRenderPassDescriptor renderPassDescriptor];auto c=pass.colorAttachments[0];
  c.texture=target;c.loadAction=MTLLoadActionClear;c.storeAction=MTLStoreActionStore;
  c.clearColor=paper?MTLClearColorMake(.983,.966,.931,1):MTLClearColorMake(0,0,0,0);
  auto cmd=[queue commandBuffer];auto enc=[cmd renderCommandEncoderWithDescriptor:pass];
  [enc setRenderPipelineState:pipeline];[enc setCullMode:MTLCullModeNone];
  const float gray=scene.id==Scene::Football?scene.alpha*act::stone(scene.t):0.f, clear=0;
  auto character=[&](int begin,int end){
    [enc setFragmentBytes:&gray length:sizeof(gray) atIndex:0];
    [enc setVertexBuffer:vb offset:0 atIndex:0];[enc setFragmentTexture:atlas atIndex:0];
    auto draw=[&](int first,int last){
      [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:last-first indexType:MTLIndexTypeUInt16 indexBuffer:indices indexBufferOffset:sizeof(uint16_t)*first];
    };
    if(reaching&&begin<left.blouseIndex&&end>left.blouseIndex){
      draw(begin,left.blouseIndex);
      draw(left.firstIndex,drape.shortIndex);
      begin=left.blouseIndex;
    }
    // Only a moving arm needs the extra layer between the blouse and
    // hair. The standing pose keeps its original single draw call.
    const bool carried=v[drape.carried[0]].alpha||v[drape.carried[1]].alpha;
    if(begin<neckline&&end>neckline&&(carried||drape.turning)){
      draw(begin,neckline);
      if(drape.turning)draw(drape.shortIndex,int(rig.triangles.size()));
      if(carried)draw(starts[Stage::Front],left.firstIndex);
      begin=neckline;
    }
    draw(begin,end);
  };
  if(!scene.visible()&&stage.fx[Stage::Held].empty())character(0,starts[Stage::Front]);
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
