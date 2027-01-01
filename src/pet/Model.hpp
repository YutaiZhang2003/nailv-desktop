#pragma once
// Runtime for the specific, statically ordered, single atlas ArtMesh subset emitted by moc.mjs.
// Only resources compiled into this bundle are accepted.
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <cstring>
#include <fstream>
#include <iostream>
#include <numeric>
#include <stdexcept>
#include <string>
#include <vector>
namespace tea {
using std::vector;
using std::string;
constexpr unsigned nParam=42;
enum Channel { AngleX,AngleY,AngleZ,Breath,BodyX,LookX,LookY,RightOpen,LeftOpen,Mouth,Cheek,Lock,Tail,Pearl,Cape,Lift,FootSpread,KneeR,KneeL,SleeveR,SleeveL,FoldR,FoldL,Adjust,FrameRise,Gleam,Think,Question,Tea,Sip,Flower,StemTilt,Wave,WaveArc,Puff,Fume,Doze,Startle,FingerFollow,ArmPathR,ArmPathL,HeadDrop };
using Pose=std::array<float,nParam>;
static const std::array<string,nParam> ids{"ParamAngleX","ParamAngleY","ParamAngleZ","ParamBreath","ParamBodyAngleX","ParamEyeBallX","ParamEyeBallY","ParamEyeROpen","ParamEyeLOpen","ParamMouthOpenY","ParamCheek","ParamHairFront","ParamHairSide","ParamPendant","ParamScarf","ParamLift","ParamFootSpread","ParamKneeR","ParamKneeL","ParamSleeveR","ParamSleeveL","ParamFoldR","ParamFoldL","ParamAdjust","ParamFrameRise","ParamGleam","ParamThink","ParamQuestion","ParamTea","ParamSip","ParamFlower","ParamStemTilt","ParamWave","ParamWaveArc","ParamPuff","ParamFume","ParamDoze","ParamStartle","ParamFingerFollow","ParamArmPathR","ParamArmPathL","ParamHeadDrop"};
inline void require(bool good,const char* message="Unexpected rig data"){if(!good)throw std::runtime_error(message);}
// Signed coverage at the moving edge of the shawl, in illustration pixels.
// Ordinary surfaces are entirely on the visible side of the edge.
struct Vertex{float x,y,u,v,alpha,shade=0,edge=1;};
struct Axis{int channel,stride;vector<float> keys;};
struct Surface{
 int begin,n,firstVertex;
 vector<Axis> axis;
 vector<int> offsets;
 vector<float> alpha;
};
struct Rig {
 std::array<double,2> fold{};
 // Depth in illustration pixels, positive towards the viewer. The hand
 // and the two layers of the cuff share the solved wrist each frame.
 struct ArmDepth {double forearm=0,wrist=0;};
 std::array<ArmDepth,2> depth{};
 vector<Surface> shapes;
 vector<Vertex> stream;
 vector<uint16_t> triangles;
 vector<uint8_t> bytes;
 const float* xy=nullptr;
 float py=2.f,px=3.5f;
 template<typename T> const T* section(unsigned i,size_t length) const {
   require(i<160);uint32_t off;std::memcpy(&off,bytes.data()+64+i*4,4);
   require(off%alignof(T)==0&&off<=bytes.size()&&length<=(bytes.size()-off)/sizeof(T));
   return reinterpret_cast<const T*>(bytes.data()+off);
 }
 const int* col(int i,size_t n){return section<int>(i,n);}
 explicit Rig(const char* file){
  std::ifstream reader(file,std::ios::binary|std::ios::ate);require(bool(reader),"Nailv.moc3 not found");
  auto size=reader.tellg();require(size>2048&&size<64000000);
  bytes.resize(size);reader.seekg(0);reader.read((char*)bytes.data(),size);
  require(reader.good()&&std::memcmp(bytes.data(),"MOC3",4)==0&&bytes[4]==3);
  auto c=col(0,23);
  require(c[1]==0&&c[5]==nParam&&0<c[4]&&c[4]<128);
  for(int j=0;j<23;j++)require(c[j]>=0&&c[j]<16000000);
  int n=c[4];
  const float *cv=section<float>(1,5);
  require(cv[0]==1540&&cv[3]==880&&cv[4]==1540);
  const char *names=section<char>(50,nParam*64);
  vector<int> owners(c[13],-1);
  for(int j=0;j<nParam;j++){
    require(std::strncmp(names+64*j,ids[j].c_str(),64)==0,"Incompatible parameter set");
    auto first=col(56,nParam)[j],count=col(57,nParam)[j];
    require(first>=0&&count>=0&&first<=c[13]-count);
    for(int t=first;t<first+count;t++)owners[t]=j;
  }
  xy=section<float>(71,c[10]);
  const auto *uv=section<float>(78,c[15]),*alpha=section<float>(68,c[9]),*keys=section<float>(77,c[14]);
  const auto *ix=section<uint16_t>(79,c[16]);
  for(int j=0;j<n;j++){
    Surface s;
    s.n=col(43,n)[j]; s.firstVertex=int(stream.size());
    const int start=col(44,n)[j],firstIdx=col(45,n)[j],count=col(46,n)[j];
    require(s.n>0&&s.n<65536-s.firstVertex&&start>=0&&start<=c[15]-s.n*2);
    require(firstIdx>=0&&count>=3&&count%3==0&&firstIdx<=c[16]-count);
    for(int i=0;i<s.n;i++)stream.push_back({0,0,uv[start+2*i],uv[start+2*i+1],1});
    for(int i=0;i<count;i++){auto x=ix[firstIdx+i];require(x<s.n);triangles.push_back(x+s.firstVertex);}
    const int band=col(34,n)[j];require(band>=0&&band<c[12]);
    int cursor=col(73,c[12])[band],na=col(74,c[12])[band],stride=1;
    require(na>0&&na<=8&&cursor>=0&&cursor<=c[11]-na);
    for(int a=0;a<na;a++){
      const int b=col(72,c[11])[cursor+a];require(b>=0&&b<c[13]&&owners[b]>=0);
      auto pos=col(75,c[13])[b],nk=col(76,c[13])[b];
      require(pos>=0&&nk>=2&&nk<=32&&pos<=c[14]-nk);
      s.axis.push_back({owners[b],stride,{keys+pos,keys+pos+nk}});stride*=nk;
    }
    s.begin=col(35,n)[j];require(stride==col(36,n)[j]&&s.begin>=0&&s.begin<=c[9]-stride);
    for(int a=0;a<stride;a++){
      int o=col(70,c[9])[s.begin+a];require(o>=0&&o<=c[10]-2*s.n);
      s.offsets.push_back(o);s.alpha.push_back(alpha[s.begin+a]);
    }
    shapes.emplace_back(std::move(s));
  }
 }
 // The reference path follows Cubism Core's key snapping. Live playback
 // keeps sub-key motion, and rounds changes of tangent along the single
 // reach axis of each mesh. Visibility stays piecewise linear.
 void evaluate(const Pose& values,bool live=false){
   fold={values[FoldR]*.01,values[FoldL]*.01};
   depth={};
   struct Sample{int frame;float weight;};
   Sample items[512];
   for(auto& s:shapes){
     items[0]={0,1};int n=1;
     int rolling=-1;float above=0,below=0;int dk=0;
     for(auto& ax:s.axis){
       const float v=values[ax.channel];const auto& k=ax.keys;
       size_t left=0;while(left+2<k.size()&&k[left+1]<v)left++;
       float f=std::clamp((v-k[left])/(k[left+1]-k[left]),0.f,1.f);
       if(!live){
         if(std::abs(v-k[left])<.01f) f=0; else if(std::abs(v-k[left+1])<.01f) f=1;
       }
       // Nonuniform Hermite tangents written as a correction to linear
       // interpolation. The two neighboring secants share the same slope
       // at the join. Do not ever interpolate categorical ArmPath keys.
       const int ch=ax.channel;
       if(live && f>0 && f<1 && (ch==FoldR||ch==FoldL||ch==Tea||
          ch==Think||ch==Flower||ch==Wave||ch==Adjust)){
         const float h=k[left+1]-k[left];
         auto t0=left? h/(k[left+1]-k[left-1]):0.f;
         auto t1=left+2<k.size()? h/(k[left+2]-k[left]):0.f;
         const float u=f*(1-f)*(1-f),v2=f*f*(1-f);
         below=-u*t0;
         above=-v2*t1;
         dk=ax.stride;
         // Store the axis, apply the four-point stencil only after
         // opacity has been evaluated on the original linear weights.
         rolling=int(&ax-s.axis.data());
       }
       const int m=n;
       for(int i=0;i<m;i++){
         auto& q=items[i];q.frame+=left*ax.stride;
         if(f>=1)q.frame+=ax.stride;
         else if(f>0){items[n++]={q.frame+ax.stride,q.weight*f};q.weight*=1-f;}
       }
     }
     float a=0;
     for(int i=0;i<n;i++)a+=s.alpha[items[i].frame]*items[i].weight;
     if(rolling>=0&&(below||above)){
       const auto &ax=s.axis[rolling];
       const auto &k=ax.keys;
       size_t lo=0;const float val=values[ax.channel];
       while(lo+2<k.size()&&k[lo+1]<val)lo++;
       const float f=(val-k[lo])/(k[lo+1]-k[lo]);
       const float u=below?f*(1-f)*(1-f):0, v=above?f*f*(1-f):0;
       const float c0=(1-f)+u-v-above,c1=f-u+v-below;
       int m=n;
       for(int i=0;i<m;i++){
         Sample &q=items[i];
         const bool high=(size_t(q.frame/dk)%k.size())>lo;
         float w=q.weight/(high?f:1-f);
         q.weight=w*(high?c1:c0);
         if(high&&above)items[n++]={q.frame+dk,w*above};
         if(!high&&below)items[n++]={q.frame-dk,w*below};
       }
     }
     auto vs=stream.data()+s.firstVertex;
   for(int j=0;j<s.n;j++){vs[j].x=vs[j].y=vs[j].shade=0;vs[j].alpha=a;}
     for(int i=0;i<n;i++){
       auto ptr=xy+s.offsets[items[i].frame];const float w=items[i].weight;
       for(int j=0;j<s.n;j++){vs[j].x+=ptr[2*j]*w;vs[j].y+=ptr[2*j+1]*w;}
     }
   }
 }
};
}
