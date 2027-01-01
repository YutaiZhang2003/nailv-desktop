#pragma once

// v7 open plan. Metres from the street wall, +y towards the greenhouse.
// Supply the existing illustration with light from outside its framing.
// Coordinates are shared with the floor-plan study in PickerFilm.
namespace garden::diningLight {
using light::RGB;
using light::sat;
using light::zone;
using light::fade;
struct Point {
 float x,y,z;
 Point operator+(Point b)const{return {x+b.x,y+b.y,z+b.z};}
 Point operator-(Point b)const{return {x-b.x,y-b.y,z-b.z};}
 Point operator*(float s)const{return {x*s,y*s,z*s};}
};
inline Point lerp(Point a,Point b,float t){return a+(b-a)*t;}
constexpr Point camera{1.05,6.90,1.52},pendant{-.60,3.02,1.87};
constexpr float top=.76f,left=-1.85f,right=.65f,farEdge=2.485f,nearEdge=3.555f;
constexpr float ceiling=3.12f,partition=1.834f;
constexpr float focal=978.83024f,cos29=.8746197f,sin29=.4848096f;
enum Source:unsigned { Island=1, Passage=2, Side=4, Sofa=8, All=15 };
struct Lamp {Source id;Point position;RGB tint;};
// A strip on the far lip of the y=3.24 beam, the v7 living room area
// source, the ledge inside the partition and the existing sofa lamp.
constexpr Lamp lamps[]={
 {Island,{-4.025,3.145,3.075},{1,.74,.47}},
 {Passage,{.35,4.20,2.93},{1,.845,.655}},
 {Side,{1.74,2.80,3.04},{1,.65,.32}},
 {Sofa,{-2.12,8.84,1.306},{1,.60,.27}}
};
inline float band(float x,float lo,float hi,float feather){
 return fade(-feather,feather,std::min(x-lo,hi-x));
}
// Inverse of the 81 degree dining camera. Hit the front/side walls,
// ceiling or floor first. The foreground furniture is registered below.
inline Point room(float u,float v){
 float dx=(u-836)/focal;
 Point ray{cos29*dx-sin29,-cos29-sin29*dx,(.40f*941-v)/focal};
 float t=-camera.y/ray.y;
 if(ray.x<0)t=std::min(t,(-7.2f-camera.x)/ray.x);
 if(ray.x>0)t=std::min(t,(partition-camera.x)/ray.x);
 if(ray.z<0)t=std::min(t,-camera.z/ray.z);
 if(ray.z>0)t=std::min(t,(ceiling-camera.z)/ray.z);
 return camera+ray*t;
}
// Visibility only attenuates extra light. The underlying paint, including
// the contact shadows already drawn under the china, stays intact.
struct Surface {Point p;float table=0,floor=0,visibility=1,rim=0;};
inline float tableContact(float x,float y){
 if(y<524||y>620||x<613||x>1235)return 0;
 // Feet of the saucer, cake stands, teapot, flowerpot and cup.
 return sat(zone(x-671,y-545,46,9)+zone(x-732,y-538,48,10)+
            zone(x-835,y-557,50,10)+zone(x-942,y-563,38,10)+
            zone(x-1046,y-588,51,10)+zone(x-1149,y-602,79,14));
}
inline Surface surface(float x,float y){
 Point p=room(x,y);
 if(y<268)return {p};
 float floor=fade(.09f,.0f,p.z);
 auto cover=[&](Point obj,float weight){
   p=lerp(p,obj,weight);floor*=1-weight;
 };
 // The island, cooktop, fridge and window seat sit in front of the walls.
 float run=band(y,449,610,24)*fade(320,215,x);
 cover({-6.64f,2.0f+(128-x)*.012f,.91f-sat((y-469)/136)*.83f},run);
 cover({-3.56f,.78f,std::max(0.f,2.06f-(y-306)*.009f)},band(x,659,791,9)*band(y,310,551,10));
 cover({-4.8f+sat((x-306)/275)*1.55f,2.92f,.91f-sat((y-498)/138)*.85f},
       band(x,318,638,16)*band(y,487,635,16));
 cover({-1.54f+sat((x-972)/503)*3.10f,.58f,.60f},band(x,970,1484,11)*band(y,472,565,17));
 // The painted tabletop is wider than the projection of the plan. Anchor
 // its four corners to the same 2.50 x 1.07 m rectangle, including the
 // foreground edge. Don't let the seated figures inherit the back wall.
 float back=508+.069f*(x-690),front=561+.115f*(x-544);
 float q=sat((y-back)/(front-back));
 float u0=691-147*q,u1=1302-76*q;
 float desk=band(y,back,front+10,7)*band(x,u0,u1,11);
 cover({left+(right-left)*sat((x-u0)/(u1-u0)),farEdge+(nearEdge-farEdge)*q,top},desk);
 auto sitter=[&](float cx,float cy,float seat,float feet,float w){
   float head=zone(x-cx,y-cy,w,160);
   float body=band(x,cx-w*.60f,cx+w*.60f,35)*band(y,cy+25,feet,40);
   float weight=std::max(fade(.04f,.40f,head),body)*(1-.92f*desk);
   cover({seat,3.02f+.26f*sat((y-cy)/250),1.25f*sat((feet-y)/(feet-cy))},weight);
 };
 sitter(546,431,-2.16,758,140);sitter(1350,461,.95,817,151);
 // The near chair and sofa receive light on their backs. Keep the
 // spaces under the seat and between the chair legs in the floor plane.
 float rail=band(x,755,889,5)*band(y,567+.09f*(x-755),592+.09f*(x-755),5);
 float seat=band(x,769,926,12)*band(y,682,727,9);
 cover({-.61,4.04,.89},rail);
 cover({-.61,3.82,.44},seat);
 float rim=std::max(576.f,616-.214f*x);
 float seam=std::max(584.f,646-.214f*x);
 float couch=fade(357,338,x)*band(y,rim,947-.353f*x,13);
 float depth=sat((y-seam-30)/230);
 cover({-1.78f,5.12f+(350-x)*.0027f,.94f-.78f*depth},couch);
 // The floor lamp skims the sofa piping. The back turns away below it.
 float crest=1-fade(23,118,y-seam);
 float visibility=1-.84f*couch*(1-crest);
 visibility*=1-.96f*desk*tableContact(x,y);
 return {p,desk*(1-rail),floor,visibility,couch*crest};
}

// In the porch camera the 2.5 m table is about 119 pixels wide. Register
// the same table and street wall inside the rear opening, never the deck.
inline Surface distant(float x,float y){
 Point p={(x-836)/40.5f,0,std::clamp((468-y)/40.5f,0.f,ceiling)};
 float desk=band(x,746,865,4)*band(y,433,442,3);
 p=lerp(p,{(x-836)/47.4f,3.02,top},desk);
 float seats=band(x,740,873,5)*band(y,425,458,6)*(1-desk);
 p=lerp(p,{(x-836)/48.f,3.82,std::max(.05f,(461-y)/37)},seats);
 return {p,desk};
}

// A ray from a shaded object to a source above the table crosses the plane
// z=.76. The penumbra widens as the receiver gets farther from the wood.
inline float tableShade(Point p,Point source){
 if(p.z>=top||source.z<=top)return 0;
 float k=(top-p.z)/(source.z-p.z);
 Point hit=lerp(p,source,k);
 float blur=.055f+.69f*k;
 return band(hit.x,left,right,blur)*band(hit.y,farEdge,nearEdge,blur);
}
// Soft area-source falloff in metres. The strip at the partition first
// lights the plaster; its virtual source is the patch of reflected light.
// Weights are relative illustration intensities, not measured illuminance.
inline float strength(const Lamp &lamp,Surface s){
 Point p=s.p,source=lamp.position;
 float power,radius;
 switch(lamp.id){
   case Island:
     power=1.39f;radius=2.61f;break;
   case Passage:
     power=.74f;radius=2.63f;break;
   case Side:
     source.x=partition;source.z=2.12f;
     power=.64f;radius=1.70f;break;
   case Sofa:
     power=1.72f;radius=2.63f;break;
   default:return 0;
 }
 Point d=source-p;
 float dz=d.z;
 if(lamp.id==Side)d.y*=.68f;
 if(lamp.id==Island)d.x*=.83f;
 float dist2=d.x*d.x+d.y*d.y+d.z*d.z;
 float denom=1+dist2/(radius*radius);
 float w=power/(denom*denom);
 // Aim the two overhead fixtures down their respective beams. The beam
 // broadens as it descends. Keep only a little spill above the fixtures.
 if(lamp.id==Island||lamp.id==Passage){
   bool island=lamp.id==Island;
   float spread=.63f+.42f*std::max(dz,0.f);
   float cross=(d.y-(island?0.f:.33f*dz))/spread;
   float cone=fade(-.03f,.86f,dz)/(1+1.6f*cross*cross);
   w*=.035f+.965f*cone;
 }else if(lamp.id==Side){
   // A confined patch high on the partition acts as the secondary lamp.
   float patch=zone(p.y-2.80f,p.z-2.12f,2.03f,2.07f);
   float wall=fade(1.51f,partition,p.x);
   w=w*(.11f+.89f*fade(-.58f,.65f,dz))*(1-.87f*wall)+.86f*wall*patch;
 }else{
   // The shade and seat back screen most of the light above and beyond
   // the sofa. The small spill reaching the table still comes from behind.
   w*=.23f+.77f*fade(3.22f,5.55f,p.y)*fade(1.96f,1.12f,p.z);
 }
 w*=1-.68f*s.floor;
 // At a blended silhouette the registered point can lie a fraction of a
 // millimetre below the top. Do not cast the tabletop onto its own edge.
 if(p.z<top){
   float under=(1-s.table)*fade(top,top-.055f,p.z);
   w*=1-.94f*under*tableShade(p,source);
 }
 return w*s.visibility;
}
inline RGB incident(Surface s,unsigned lights){
 RGB sum{};
 for(const auto &lamp:lamps)if(lights&lamp.id)sum=sum+lamp.tint*strength(lamp,s);
 return sum;
}
// Increase exposure on the lit pigment, preserving black ink. The soft
// shoulder bounds every channel even when several lights overlap.
inline RGB fill(RGB base,Daypart time,Surface s,unsigned lights){
 if(!lights||(time!=Daypart::Night&&time!=Daypart::Evening))return base;
 RGB energy=incident(s,lights);
 float midtones=light::midtone(base);
 // At night the sky makes pale plaster and linen blue. Recover the warm
 // reflection only on the wall facing the strip and the upper sofa edge.
 float grazing=std::max(s.rim,fade(1.51f,partition,s.p.x));
 float amber=grazing*(time==Daypart::Night?1.f:.28f);
 float amount=(time==Daypart::Night?1.42f:1.02f)*(midtones+amber*(1.34f-midtones));
 energy=energy*RGB{1+.87f*amber,1.f,1-.55f*amber};
 return light::expose(base,energy,amount);
}
} // namespace garden::diningLight
