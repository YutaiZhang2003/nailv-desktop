// Offline export only. The onboarding window needs no second copy of the rig
// or GPU textures at runtime. Rebuild with ./welcome.sh path/to/Nailv output.mov.
#import <AVFoundation/AVFoundation.h>
#include "Render.hpp"
using namespace tea;

namespace {
constexpr int width=528, height=576, fps=36, frames=9*fps;

void point(Renderer& r, Animator& a, double t) {
    const double look=span(t,.34,.86,6.96,7.74), lower=ease(4.44,5.03,t);
    const double tap=beat(t-2.11,.14)+beat(t-4.99,.16);
    a.step(1./fps,look*(.86+.05*lower),look*(.72-.50*lower),true);
    Pose p=a.pose;
    const double lift=span(t,.49,1.59,7.10,8.30);
    const double settle=span(t,1.39,1.94,6.95,7.41);
    const double travel=std::clamp((t-.49)/1.1,0.,1.)*std::clamp((8.30-t)/1.20,0.,1.);
    const auto sleeve=ActionPlayer::sample(clips[int(Action::Wave)],.86*travel);
    p[Wave]=sleeve[Wave]*(1.-.046*settle+.038*tap-.032*lower-.022*beat(t-4.62,.16));
    p[WaveArc]=lift*(-.31+.2*wave(t,.55)+.54*lower);
    p[SleeveL]=blend(p[SleeveL],sleeve[SleeveL],ease(0,.21,travel));
    ActionPlayer::syncHands(p);
    // Gaze anticipates the finger. Blinks and the final smile are deliberate.
    const double blink=beat(t-.265,.061)+beat(t-4.47,.063)+beat(t-7.62,.074);
    p[RightOpen]=(1.-blink)*(1.-span(t,7.94,8.1,8.38,8.63));
    p[LeftOpen]=1.-blink;
    p[Cheek]=.055+.10*beat(t-8.18,.42);
    p[Mouth]=.12*look+.30*beat(t-2.43,.22)+.31*beat(t-5.25,.25)+.47*beat(t-8.18,.36);
    p[HeadDrop]+=.066*tap-.028*look;
    r.rig.evaluate(p,true);
    for(auto& layer:r.stage.fx)layer.clear();
    // The original knuckle edge rolls into the pointing hand at the cuff.
    // Keep the same hand throughout the lift. Straighten the index last.
    const Pt cuff=Stage::anchor(r.rig,57,17);
    const double fold=p[Wave], turn=ease(10,57,fold), extend=ease(35,71,fold);
    for(int i:{36,51}){
        const auto& m=r.rig.shapes[i];
        for(int j=0;j<m.n;j++)r.rig.stream[m.firstVertex+j].alpha=0;
    }
    // Both targets are in the 220 x 240 point guide stage.
    const double angle=.16+atan2(212*4-cuff.x,cuff.y-4*(43+49*lower));
    const double roll=blend(2.44,1.06,turn)+(angle-1.06)*ease(46,94,fold)+.034*wave(t,.64)-.054*tap;
    r.stage.surface(Stage::Held,Tile::Point1,10,24,ease(13,19,fold),[&](double x,double y){
        double z=blend(.66,.91,ease(9,56,fold));
        const double digit=std::max(0.,-y-95.);
        return cuff+Pt{x*(.58+.42*turn),y+.73*(1.-extend)*digit}.turn(roll)*z;
    });
}
}

int main(int argc,char**argv) {
  @autoreleasepool {
    try {
        require(argc==3,"Expected a model directory and a new .mov file");
        auto device=MTLCreateSystemDefaultDevice();
        Renderer r([NSString stringWithUTF8String:argv[1]],device);
        auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm
            width:width height:width*7/4 mipmapped:NO];
        desc.storageMode=MTLStorageModeShared;
        desc.usage=MTLTextureUsageRenderTarget;
        auto target=[device newTextureWithDescriptor:desc];
        auto url=[NSURL fileURLWithPath:[NSString stringWithUTF8String:argv[2]]];
        NSError *error=nil;
        auto writer=[[AVAssetWriter alloc] initWithURL:url fileType:AVFileTypeQuickTimeMovie error:&error];
        require(writer!=nil,"Cannot create movie");
        NSDictionary *settings=@{AVVideoCodecKey:AVVideoCodecTypeHEVCWithAlpha,
            AVVideoWidthKey:@(width),AVVideoHeightKey:@(height),
            AVVideoCompressionPropertiesKey:@{AVVideoAverageBitRateKey:@1450000,AVVideoMaxKeyFrameIntervalKey:@36}};
        auto input=[AVAssetWriterInput assetWriterInputWithMediaType:AVMediaTypeVideo outputSettings:settings];
        auto pixels=[AVAssetWriterInputPixelBufferAdaptor assetWriterInputPixelBufferAdaptorWithAssetWriterInput:input
            sourcePixelBufferAttributes:@{(id)kCVPixelBufferPixelFormatTypeKey:@(kCVPixelFormatType_32BGRA),
            (id)kCVPixelBufferWidthKey:@(width),(id)kCVPixelBufferHeightKey:@(height)}];
        [writer addInput:input];
        require([writer startWriting],"Cannot start encoder");
        [writer startSessionAtSourceTime:kCMTimeZero];
        Animator a;
        SceneFrame layer;layer.id=Scene::Echo;layer.alpha=1;
        for(int i=0;i<frames;i++) @autoreleasepool {
            point(r,a,double(i)/fps);
            auto cmd=r.renderPrepared(target,nil,false,layer);
            [cmd waitUntilCompleted];require(!cmd.error,"GPU render failed");
            while(!input.readyForMoreMediaData && writer.status==AVAssetWriterStatusWriting)
                [NSThread sleepForTimeInterval:.003];
            if(writer.error){NSLog(@"%@",writer.error);return 1;}
            CVPixelBufferRef frame=nullptr;
            require(CVPixelBufferPoolCreatePixelBuffer(nullptr,pixels.pixelBufferPool,&frame)==kCVReturnSuccess);
            CVPixelBufferLockBaseAddress(frame,0);
            [target getBytes:CVPixelBufferGetBaseAddress(frame) bytesPerRow:CVPixelBufferGetBytesPerRow(frame)
                fromRegion:MTLRegionMake2D(0,0,width,height) mipmapLevel:0];
            CVPixelBufferUnlockBaseAddress(frame,0);
            const bool ok=[pixels appendPixelBuffer:frame withPresentationTime:CMTimeMake(i,fps)];
            CVPixelBufferRelease(frame);
            if(!ok){NSLog(@"%@",writer.error);return 1;}
        }
        [input markAsFinished];
        [writer endSessionAtSourceTime:CMTimeMake(frames,fps)];
        auto done=dispatch_semaphore_create(0);
        [writer finishWritingWithCompletionHandler:^{dispatch_semaphore_signal(done);}];
        dispatch_semaphore_wait(done,DISPATCH_TIME_FOREVER);
        if(writer.error){NSLog(@"%@",writer.error);return 1;}
        std::cout<<"Exported "<<frames<<" frames, "<<width<<"x"<<height<<" with alpha.\n";
    }catch(const std::exception& e){std::cerr<<e.what()<<std::endl;return 1;}
  }
}
