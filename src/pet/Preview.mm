#include "Render.hpp"
#include "Actions.hpp"
using namespace tea;
int main(int argc,char**argv){
 @autoreleasepool {
  try {
   require(argc>=5,"usage: preview model-folder width frames output");
   int w=atoi(argv[2]),h=w*7/4,n=atoi(argv[3]);require(w>=160&&w<=1664&&w%4==0&&n>0);
   auto start=CACurrentMediaTime();
   auto dev=MTLCreateSystemDefaultDevice();
   Renderer r([NSString stringWithUTF8String:argv[1]],dev);
   auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:NO];
   desc.storageMode=MTLStorageModeShared;desc.usage=MTLTextureUsageRenderTarget;
   id<MTLTexture> target=[dev newTextureWithDescriptor:desc];
   Animator a;vector<unsigned char> bytes(w*h*4);
   bool loop=argc>5&&!strcmp(argv[5],"loop"),cut=argc>5&&!strcmp(argv[5],"cut");
   bool jump=argc>5&&!strcmp(argv[5],"jump");
   bool daily=argc>5&&!strcmp(argv[5],"daily");
   bool studio=argc>5&&!strcmp(argv[5],"studio");
   constexpr const char* modes[]={"rain","garden","game","song","fireworks","ring","football","book","reply","polish","echo","hair","rest","scroll"};
   static_assert(sizeof(modes)/sizeof(*modes)==int(Scene::None));
   Scene single=Scene::None;
   if(argc>5)for(int k=0;k<int(Scene::None);k++)if(!strcmp(argv[5],modes[k]))single=Scene(k);
   bool desk=argc>5&&(!strcmp(argv[5],"notebook")||!strcmp(argv[5],"phone"));
   if(desk)single=!strcmp(argv[5],"phone")?Scene::Reply:Scene::Book;
   bool routines=argc>5&&!strcmp(argv[5],"routines");
   bool tour=routines||single!=Scene::None||(argc>5&&(!strcmp(argv[5],"scenes")||!strcmp(argv[5],"scenes-alpha")));
   int stride=argc>6?std::max(1,atoi(argv[6])):1;
   ScenePlayer scenes;
   int routine=int(Scene::Hair);
   if(routines)scenes.begin(Scene(routine++));
   else if(desk)scenes.deskCue(single);
   else if(tour)scenes.begin(single==Scene::None?Scene::Rain:single,single==Scene::None);
   int sequence=0,startFrame=0;
   ActionPlayer actions;
   HopPlayer hop;
   int margin=jump?w/4:0;
   vector<unsigned char> paper(margin*w*4);
   std::ofstream out(argv[4],std::ios::binary);
   require(out.good(),"Could not create preview");
   double seconds=0;
   for(int i=0;i<n;i++) @autoreleasepool {
     double t=i/60.;
     if(!loop&&!jump&&!daily&&!studio&&!tour){if(i==201)a.wink();if(i==301)a.sway();}
     if(loop) {a.constant=true;if(i==0)for(int z=0;z<2*sampleCount-1;z++)a.step(1./60,0,0);}
     double gaze=ease(.16,.63,t)-2*ease(1.34,2.,t)+ease(2.72,3.19,t);
     double up=.58*ease(.18,.83,t)-1.06*ease(1.36,2.16,t)+.48*ease(2.68,3.,t);
     if(studio){
       // A reproducible input trace for checking timing across builds.
       double l=ease(3.05,3.29,t),r=ease(3.93,4.36,t),home=ease(4.88,5.14,t);
       gaze=-.84*l+1.59*r-.75*home;
       up=-.34*l+.74*r-.40*home;
       if(i==323)a.wink();
       if(i==432)a.sway();
       if(i==636)actions.play(Action::MilkTea);
       if(i==894)actions.play(Action::Wave);
     }
     if(!tour)a.step(1./60.,(jump||daily)?0:gaze,(jump||daily)?0:up,daily||studio);
     if(studio&&actions.active())a.pose=actions.tick(1./60.,a.pose);
     if(daily){
       if(i==startFrame&&sequence<ActionPlayer::count){
         actions.play(Action(sequence));
         startFrame+=clips[sequence++].intervals;
       }
       const int k=sequence-ActionPlayer::count+int(Scene::Polish);
       if(i==startFrame&&k>=int(Scene::Polish)&&k<int(Scene::None)){
         scenes.begin(Scene(k));sequence++;startFrame+=int(round(60*durations[k]));
       }
       a.pose=scenes.active()?scenes.tick(1./60.,a.pose):actions.tick(1./60.,a.pose);
     }
     if(jump&&i==18)hop.start(0,margin,h);
     if(cut){
       a.pose={0,0,0,.5,0,0,0,1,1,0,0,0,0,0,0};
       if(i==1)a.pose={5,1,6.4,.75,-5.12,0,0,0,0,.46,.65,.35,.35,-.25,.48};
       if(i==2)a.pose={-11,-6,-6.35,.3,5.08,-.82,-.33,1,1,0,0,-.5,-.4,.24,-.43};
     }
     Pose pose=hop.tick(1./60,a.pose);
     if(tour)for(int sub=0;sub<stride;sub++){
       if(routines&&!scenes.active()&&routine<int(Scene::None))scenes.begin(Scene(routine++));
       a.step(1./60,0,0,true);pose=scenes.tick(1./60,a.pose);
     }
     auto cmd=r.render(target,pose,nil,!cut&&(!tour||routines||single!=Scene::None||!strcmp(argv[5],"scenes")),scenes.frame,(tour?stride:1)/60.);[cmd waitUntilCompleted];require(!cmd.error,"GPU render failed");seconds+=cmd.GPUEndTime-cmd.GPUStartTime;
     [target getBytes:bytes.data() bytesPerRow:w*4 fromRegion:MTLRegionMake2D(0,0,w,h) mipmapLevel:0];
     if(jump){
       if(!i)for(size_t k=0;k<paper.size();k+=4)std::memcpy(paper.data()+k,bytes.data(),4);
       const auto bottom=size_t(std::round(hop.y))*w*4;
       require(bottom<=paper.size(),"Hop outside frame");
       out.write((const char*)paper.data(),paper.size()-bottom);
       out.write((const char*)bytes.data(),bytes.size());
       out.write((const char*)paper.data(),bottom);
     }else out.write((const char*)bytes.data(),bytes.size());
     require(out.good(),"Preview write failed");
   }
   std::cerr<<"Metal: "<<[dev.name UTF8String]<<", "<<n<<" frames at "<<w<<"x"<<(h+margin)<<", "<<(CACurrentMediaTime()-start)<<" sec, avg GPU ms "<<seconds/n*1000<<std::endl;
  }catch(const std::exception& e){std::cerr<<e.what()<<std::endl;return 1;}
 }
 return 0;
}
