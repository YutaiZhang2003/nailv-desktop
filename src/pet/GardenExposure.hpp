#pragma once
#include <vector>

// Shared by the two shop plates, the porch and actors, and the dining room.
// PaintGuide reads the renderer's premultiplied RGBA pixels. Exposure
// operates on straight sRGB pigment values in the range 0..255.
namespace garden::light {
inline float fade(float lo,float hi,float x){
 float k=sat((x-lo)/(hi-lo));return k*k*(3-2*k);
}

// Use local shading in the original illustration as a proxy for small
// occluders (folds, dark seams, chair rails). Build an immutable summed
// area table before the workers start writing to the colour buffer.
struct PaintGuide {
 size_t w,h,r;
 std::vector<uint32_t> sums,coverage;
 PaintGuide(const uint8_t *pixels,size_t width,size_t height,bool transparent=false)
   :w(width),h(height),r(std::max<size_t>(1,(width*7+836)/1672)){
   if(!pixels)return;
   sums.resize((w+1)*(h+1));
   // Normalise neighbourhoods on cutouts by painted area so a transparent
   // margin cannot act like black ink around a face or a lock of hair.
   if(transparent)coverage.resize(sums.size());
   for(size_t y=0;y<h;y++){
     uint32_t row=0,alpha=0;
     for(size_t x=0;x<w;x++){
       auto px=pixels+4*(y*w+x);
       row+=(54*px[0]+183*px[1]+19*px[2]+128)>>8;
       size_t at=(y+1)*(w+1)+x+1;
       sums[at]=sums[at-(w+1)]+row;
       if(transparent){
         alpha+=px[3];
         coverage[at]=coverage[at-(w+1)]+alpha;
       }
     }
   }
 }
 float average(size_t x,size_t y,size_t radius)const{
   size_t l=x>radius?x-radius:0,t=y>radius?y-radius:0;
   size_t b=std::min(h,y+radius+1),right=std::min(w,x+radius+1);
   auto sum=[&](const std::vector<uint32_t> &a){
     auto strip=[&](size_t j){return a[j*(w+1)+right]-a[j*(w+1)+l];};
     return strip(b)-strip(t);
   };
   if(!coverage.empty())return 255.f*sum(sums)/std::max(1u,sum(coverage));
   return float(sum(sums))/((right-l)*(b-t));
 }
 float visibility(size_t x,size_t y,RGB paint,float alpha=1)const{
   if(sums.empty()||alpha<=0)return 1;
   // Taper the neighbourhood so a dark line leaving the outermost
   // sample cannot print a second edge into the illumination.
   float mean=.38f*average(x,y,r/2)+.42f*average(x,y,r)+.20f*average(x,y,2*r);
   float value=(54*paint.r+183*paint.g+19*paint.b)/(256*alpha);
   return 1-.96f*fade(2,9+.21f*mean,mean-value);
 }
};

inline float midtone(RGB base){
 float value=.2126f*base.r+.7152f*base.g+.0722f*base.b;
 return .12f+.88f*fade(43,148,value);
}

// Bound the energy added to each channel by its remaining headroom.
// The same colour temperature and response apply across all three views.
inline RGB expose(RGB base,RGB energy,float amount){
 auto channel=[&](float old,float e){
   float gain=amount*e*sat(old/255);
   return old+std::max(0.f,255-old)*gain/(1+gain);
 };
 return {channel(base.r,energy.r*1.2f),channel(base.g,energy.g),
         channel(base.b,energy.b*.77f)};
}
} // namespace garden::light
