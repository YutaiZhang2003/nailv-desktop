#pragma once
#include "Actions.hpp"

namespace tea {
enum class Scene { Rain, Garden, Game, Song, Fireworks, Ring, Football, Book, Reply, Polish, Echo, Hair, Rest, Scroll, None };
// All entries from Polish onwards are daily gestures, outside the scene tour.
inline bool paired(Scene s){return s>=Scene::Ring&&s<Scene::None;}
inline bool everyday(Scene s){return s>=Scene::Hair&&s<Scene::None;}
inline bool oneHand(Scene s){return s==Scene::Hair||s==Scene::Rest;}
inline double releaseTime(Scene id){
 if((id>=Scene::Ring&&id<=Scene::Reply)||everyday(id))return 1.36;
 return id==Scene::Echo||id==Scene::Rain||id==Scene::Game?1.21:.795;
}
constexpr int sceneCount=int(Scene::Polish);
constexpr const char* sceneNames[]={"便利店 · 拿透明伞","花店 · 给百合浇水","电脑前 · 打游戏","歌回 · 唱歌","花火 · 卡绿",
 "健身环大冒险","花店足球解说员","奶典公开处刑","卡绿 · 挺好的"};
constexpr double durations[]={7.8,7.6,8.,8.6,7.2,8.8,7.6,8.2,7.2,6.8,6.4,4.8,6.6,6.8};
static_assert(sizeof(sceneNames)/sizeof(*sceneNames)==sceneCount);
static_assert(sizeof(durations)/sizeof(*durations)==int(Scene::None));
constexpr double tourSeconds=[](){double d=0;for(int i=0;i<sceneCount;i++)d+=durations[i];return d;}();
inline double span(double t,double a,double b,double c,double d){return std::clamp(ease(a,b,t)*ease(d,c,t),0.,1.);}
inline double blend(double x,double y,double f){return x+(y-x)*f;}
inline double beat(double x,double width){x/=width;return std::exp(-x*x);}
struct Pt {
 double x=0,y=0;
 Pt operator+(Pt b)const{return {x+b.x,y+b.y};}
 Pt operator-(Pt b)const{return {x-b.x,y-b.y};}
 Pt operator*(double f)const{return {x*f,y*f};}
 Pt turn(double a)const{return {x*cos(a)-y*sin(a),x*sin(a)+y*cos(a)};}
};
inline Pt lerp(Pt a,Pt b,double q){return a+(b-a)*q;}
inline Pt screen(const Vertex& v){return {440+v.x*1540.,770+v.y*1540.};}
inline void place(Vertex& v,Pt x){v.x=(x.x-440)/1540.;v.y=(x.y-770)/1540.;}
inline double drip(double t){return span(t,1.93,2.85,4.67,5.5);}
inline Pt watering(double t){
 // Lift before rotation and settle the weight after levelling the pot.
 const double q=drip(t+.065),settle=beat(t-1.78,.16)+.74*beat(t-5.59,.21);
 return {333+57*q+6*wave(t,.48),902-62*q+8*settle+4*wave(t,.54)};
}
inline double tip(double t){return -.08+drip(t)*(.584+.042*wave(t,.67));}
// Keep both contact points and the rose in the watering can's own frame.
// The fingers wrap the grip at (17,-9) and cup the lower corner at (116,204).
struct WateringCan {
 static constexpr double scale=.94;
 Pt handle;
 double angle;
 Pt at(Pt local)const{return handle+(local-Pt{17,-9}).turn(angle)*scale;}
 Pt support()const{return at({116,204});}
 Pt nozzle(int lane)const{return at(Pt{256,5}+Pt{23.*lane,-17}.turn(.46));}
};
// Key centres use the same desk camera and cap height as stage-art.mjs.
// Fingers are indexed from the index finger (0) to the little finger (3).
struct Keystroke {
 double time;
 int finger,column;
 Pt key()const{
   const double depth=finger?42.5:80.5;
   const double f=2150./(2150.+depth);
   return {440+(-278.5+24*column)*f,155+924*f};
 }
 Pt rest()const{
   constexpr Pt offset[]={{15,10},{6,18},{-8,20},{-24,18}};
   return key()-offset[finger];
 }
};
inline constexpr Keystroke keys[]={
 {1.56,0,5},{1.90,1,6},{2.12,2,7},{2.57,3,5},
 {2.80,0,6},{3.37,1,5},{3.64,2,5},{4.04,0,8},
 {4.29,1,7},{4.81,3,4},{5.03,0,6},{5.32,2,5}
};
inline double press(double t,int side){
 double z=0;
 for(auto& k:keys)z+=beat(t-k.time-side*.108,side?.061:.073);
 return z;
}
inline double victory(double t){return span(t,5.38,5.75,6.24,6.86);}
inline Pt keyboard(double t){
 Pt rest=lerp({300,1047},keys[0].rest(),ease(.94,1.50,t));
 for(size_t n=1;n<std::size(keys);n++)
   rest=lerp(rest,keys[n].rest(),ease(keys[n-1].time+.03,keys[n].time-.04,t));
 return rest+Pt{0.,2.*(press(t-.01,0)-1.)-23.*victory(t)};
}
// Short strokes between clicks. A click depresses a finger, never
// the mouse body. The last target stays put throughout the celebration.
inline Pt mousePath(double t){
 Pt p{499,1055};
 auto to=[&](double a,double b,Pt v){p=lerp(p,v,ease(a,b,t));};
 to(1.77,1.98,{481,1060});
 to(2.30,2.62,{511,1048});
 to(2.98,3.39,{490,1059});
 to(3.83,4.08,{477,1051});
 to(4.47,4.83,{509,1057});
 to(5.20,5.37,{497,1051});
 return p;
}
inline double opening(double t){return span(t,2.94,3.57,5.80,6.36);}
inline double liftUmbrella(double t){return span(t,1.87,2.25,2.34,2.87);}
inline Pt parasol(double t){
 const double take=ease(2.08,3.28,t),lift=beat(t-2.62,.369)*ease(1.9,2.3,t);
 return {239+take*(102+3*wave(t,.44)),955-26*liftUmbrella(t)-27*take-30*lift+
          4*wave(t,.65)*take+18*ease(6.09,6.61,t)};
}
// The upright handle and the steel tip sit in the rightmost open bay.
// Lift before turning outward. The wrist rolls a little, the long pole
// swings through the camera axis and only extends once it clears the rack.
struct Umbrella {
 static constexpr Pt wrist{-25,49},rack{155,1443};
 static constexpr double rackScale=1.2;
 Pt grip,hub;
 double angle,shaft,open,width,height;
 double handAngle,foldLength,foldWidth,handle;
 bool inRack;
 Umbrella(double t,Pt palm):grip(palm){
   const double upright=blend(-.256,.079+.006*wave(t,.47),span(t,2.71,3.38,5.96,6.66));
   const double pull=ease(2.18,2.56,t);
   const double turn=M_PI*.5*(1.-cos(M_PI*std::clamp((t-1.90)/1.18,0.,1.)));
   const double extend=ease(2.48,2.88,t);
   const double length=blend(446.,824*.682,extend)+824*.353*span(t,2.73,3.12,6.08,6.76);
   const double slot=rack.x+60.*rackScale;
   // The side component stays in the bay until the ferrule is above
   // the tray. Rotate the remaining length from down through depth to up.
   const double x=blend((slot-grip.x)/length,sin(upright),pull)-.16*span(t,2.18,2.46,2.51,2.81);
   const double y=std::sqrt(std::max(0.,1.-x*x))*cos(turn);
   const double projection=std::hypot(x,y);
   // Both clips are open when the pole comes through the front.
   inRack=t<2.22;
   angle=atan2(x,-y);
   shaft=length*projection/824.;
   hub=grip+Pt{x,y}*length;
   handAngle=upright-.43*sin(turn);
   handle=.81*std::sqrt(blend(.34,1.,projection*projection));
   foldLength=projection*blend(.766,1.,extend)-.045*sin(turn);
   foldWidth=blend(.60,1.,extend)+.22*sin(turn);
   open=opening(t);
   width=.108+.793*open+.014*beat(t-3.57,.082);
   // Hold the length of the outer ribs as their tips swing outwards.
   const double radius=397*width;
   height=std::sqrt(502*502-radius*radius)/340;
 }
 Pt tip(int i)const{
   const double x=(i<2?397:218)*(i%2?1:-1);
   return hub+Pt{x*width,(i<2?340:355)*height}.turn(angle);
 }
};
// Short open vowels in two phrases, with separate inhalation and held notes.
inline double voice(double t){
 double amp=0;
 for(auto a:std::array<std::array<double,3>,10>{{
  {1.42,.20,.47},{1.83,.21,.68},{2.25,.32,.91},{2.88,.17,.48},{3.32,.35,.76},
  {4.21,.18,.48},{4.58,.21,.63},{5.05,.26,.77},{5.56,.17,.50},{6.12,.51,.96}}}){
   amp+=a[2]*beat(t-a[0],a[1]);
 }
 return std::min(1.,amp*(.965+.035*wave(t,4.8)));
}
// A full turn of the cloth is one revolution of the wrist, not two
// unrelated back-and-forth sweeps. Change lenses once, across the bridge.
struct Cleaning {
 double lift,wipe,across,phase,closing;
 Cleaning(double t,double left){
   closing=ease(.76,1.38,left);
   lift=span(t,1.435,2.155,4.64,5.365)*closing;
   wipe=span(t,1.82,2.27,4.14,4.76)*ease(1.,1.38,left);
   across=ease(2.94,3.655,t);
   phase=6.283185307179586*(t-2.12)*1.89;
 }
};
namespace show {
 constexpr Pt base{165,1175},fuse{227,1240},sky{440,301};
 constexpr double ignition=2.14,launch=2.71,burst=3.84;
 inline Pt rocket(double q){
   q=std::clamp(q,0.,1.);
   return lerp(base,sky,q*(1.56-.56*q))+Pt{-83*std::sin(M_PI*q),0};
 }
 inline double bow(double t){return span(t,burst-.42,burst+.35,5.99,6.54);}
 inline double pullBack(double t){return ease(.965,1.78,t);}
 inline double crouch(double t){return span(t,.66,1.87,2.22,2.87);}
}
// The motion and the drawings share these cues so the wrist, gaze,
// prop and reaction all agree even when frames are skipped.
namespace act {
inline double squeeze(double t){
 const double load=.55*span(t,1.58,2.02,2.17,2.5)
      +.78*span(t,2.68,3.22,3.35,3.77)
      +.96*span(t,3.98,4.78,5.09,5.47);
 return load-.057*beat(t-2.52,.10)-.069*beat(t-3.80,.11)-.105*beat(t-5.53,.128)
            +.028*wave(t,6.7)*span(t,4.43,4.82,5.07,5.29);
}
inline double sit(double t){return span(t,5.46,6.26,7.32,8.31);}
inline double pant(double t){return sit(t)*wave(t-6.,1.11);}
inline double pressDown(double t){
 return 29*squeeze(t)+14*beat(t-4.95,.29)-17*beat(t-5.47,.19)
       +16*beat(t-6.28,.112)+6*beat(t-6.51,.12);
}
// Solve Ramanujan's perimeter approximation instead of scaling a flat
// sprite. The spring bows vertically under load without gaining length.
inline double longRadius(double rx){
 double ry=336.-rx;
 for(int i=0;i<4;i++){
   const double h=(rx-ry)*(rx-ry)/((rx+ry)*(rx+ry));
   ry=336./(1.+3*h/(10.+sqrt(4.-3*h)))-rx;
 }
 return ry;
}

constexpr double woodwork=3.94;
inline double jump(double t){
 // A compact ballistic arc, eased over takeoff and foot contact.
 const double u=std::clamp((t-3.36)/.87,0.,1.);
 const double a=std::min(u,1.-u),soft=.188;
 const double v=(a<soft?.5*a*a/soft:a-.5*soft)/(1.-soft);
 return 4*v*(1.-v);
}
inline double stone(double t){return span(t,4.29,4.65,6.25,6.98);}
inline double listen(double t){return span(t,.61,1.39,1.89,2.54);}
inline double lift(double t,int side){return span(t-.069*side,2.82,3.57,4.09,4.81);}
struct Shot {
 Pt pos;
 double turn,shadow,smear;
 explicit Shot(double t){
   const double x=std::clamp((t-2.64)/(woodwork-2.64),0.,1.);
   const double y=std::clamp((t-woodwork)/.73,0.,1.);
   const double hop=std::clamp((t-woodwork-.73)/.51,0.,1.);
   const double roll=ease(woodwork+.73,5.96,t);
   const double pass=ease(.81,2.53,t);
   pos.x=-297+97*pass+247*(x*.69+.31*x*x)-149*y-136*roll;
   pos.y=88-109*x-186*x*(1.-x)+109*y-157*y*(1.-y)-94*hop*(1.-hop);
   turn=2.5*pass+8*x-5.5*y-4*roll;
   shadow=std::clamp((88-pos.y)/140.,0.,1.);
   smear=span(t,2.59,3.01,3.89,3.96)+.7*span(t,3.96,4.11,4.37,4.58);
 }
};

inline double shut(double t){return 1.-span(t,1.16,1.97,4.08,4.61);}
inline double notice(double t){return span(t,3.25,3.88,4.25,4.62);}
inline double hide(double t){return span(t,4.65,5.39,6.52,7.33);}
inline double leaf(double t,int i){return i?ease(2.77,3.27,t):ease(1.95,2.56,t);}
inline double leafLift(double t){
 return sin(M_PI*leaf(t,0))+sin(M_PI*leaf(t,1));
}
inline double peek(double t){return span(t,5.74,6.14,6.33,6.7);}

inline double stunned(double t){return span(t,3.14,3.56,6.02,6.93);}
constexpr double pops[]={2.03,3.24,4.52};
inline double poke(double t,int i){
 const double u=t-pops[i];
 return span(u,-.57,-.018,.04,.57);
}
}

// Keep the accents shared by the face, cloth and the point of contact.
namespace daily {
// Share the normal idle timer. A None result leaves the rig clip chosen
// by ActionPlayer in place. Never queue another full scene here.
inline Scene alternate(ActionPlayer& player,Scene previous,bool reduced){
 constexpr int count=int(Scene::None)-int(Scene::Hair);
 // Six relaxed clips plus the two earlier gestures and the new ones.
 if(!reduced&&int(player.next()%(8+count))<count){
   int i=player.next()%count;
   if(int(Scene::Hair)+i==int(previous))i=(i+1+player.next()%(count-1))%count;
   return Scene(int(Scene::Hair)+i);
 }
 if(player.current==int(Action::AdjustGlasses)&&player.next()%2)return Scene::Polish;
 if(player.current==int(Action::Ponder)&&player.next()%2)return Scene::Echo;
 return Scene::None;
}
// A single pass across the short fringe, then down along the temple.
// Use the same timing in the hand, the facing of the head and the hair.
struct Brush {
 double reach, sweep, tuck, away;
 explicit Brush(double t):reach(ease(1.05,1.69,t)),sweep(ease(1.57,2.32,t)),
                           tuck(ease(1.96,2.78,t)),away(ease(2.41,3.41,t)){}
 // Keep the fingertips outside the glasses until they clear the rim.
 // When interrupted, the same clearance goes to zero with the elbow.
 double approach(double bend)const{return ease(.326,.769,bend)*(1.-reach);}
 // In the frame of the glasses, the middle finger first lands just
 // above the left lens. Lift through the arc before rounding the ear.
 Pt fingertip()const{
   return {-84-64*(1-reach)-73*sweep-21*tuck-41*away,
           -67-9*sweep-40*sweep*(1-sweep)+80*tuck+90*away};
 }
 double angle()const{return .34+.29*reach-.32*sweep-.20*tuck+.18*away;}
};
inline double lean(double t){return span(t,1.48,2.26,4.61,5.23);}
inline double load(double t){return span(t,1.66,2.29,4.69,5.36);}
inline double swipe(double t,int side){
 // Read a line, flick quickly, then linger on the last one.
 if(side)return .86*span(t,2.74,2.91,2.98,3.29);
 return span(t,1.79,2.08,2.18,2.53)+.72*span(t,4.41,4.78,4.94,5.24);
}
}
struct SceneFrame {
 Scene id=Scene::None;
 double t=0,duration=0,alpha=0,remainingTime=100,zoom=1,dx=0,dy=0,contact=0,canOpacity=0;
 Pt mouse=mousePath(0.);
 bool desk=false;
 Pt mouseHand()const{return mouse+Pt{-6,-6-18*victory(t)};}
 bool visible()const{return id!=Scene::None&&alpha>0;}
 // The approach and release reuse the rig's eased wrist-roll interval. Only
 // the final few centimetres depend on the position of the stage prop.
 Pose pose(const Pose& live,double remaining=100){
  if(id==Scene::None)return live;
  const double left=duration-t;
  remainingTime=remaining;
  alpha=ease(0,id==Scene::Fireworks?.96:.83,t)*ease(0,id==Scene::Fireworks?1.:.87,left)*ease(0,(id>=Scene::Ring&&id<=Scene::Reply)?.96:.77,remaining);
  const double a=alpha;
  Pose p=live;
  const double w=wave(t,.36);
  double tilt=0,yaw=0,pitch=0,gx=0,gy=0,eyes=1,mouth=0,drop=0,smile=0,hand=1,start=.29;
  double z=1,shift=0,bob=0,kick=0;
  auto blink=[&](double at){eyes*=1-span(t,at-.09,at+.014,at+.052,at+.184);};
  switch(id){
   case Scene::Rain:{
    const double near=ease(.43,1.81,t),take=ease(1.84,3.28,t),up=ease(2.37,3.44,t);
    const double steps=span(t,.35,.72,1.5,1.99)+span(t,2.05,2.41,3.07,3.58);
    double stride=wave(t,1.16,.47);
    z=.706;shift=101-199*near+122*take;bob=-15*steps*stride*stride;
    p[KneeR]=a*.33*steps*std::pow(std::max(0.,stride),2);
    p[KneeL]=a*.33*steps*std::pow(std::max(0.,-stride),2);
    p[FootSpread]=a*.108*steps*(1.-stride*stride);
    hand=1.06+.13*take;start=.65;
    tilt=3.9*near-6.4*take+2.8*wave(t,.37)*take+1.25*steps*stride;
    double glance=span(t,.07,.47,1.95,2.68),turn=span(t,2.13,2.86,3.92,4.86);
    yaw=-17*glance+9*turn+6*wave(t,.42)*up;
    gx=-.98*glance+.52*turn+.65*span(t,4.25,4.54,4.82,5.26);
    gy=-.79*glance+.96*turn;
    pitch=-13*glance+15*turn;drop=.17*glance-.09*up;
    blink(.53);blink(3.19);blink(5.72);
    mouth=.53*beat(t-3.41,.32)+.41*beat(t-5.28,.43);
    smile=span(t,4.92,5.20,5.44,5.68);p[Startle]=a*.83*beat(t-3.65,.29);
    break;
   }
   case Scene::Garden:{
    z=.796;shift=-70;const double pour=drip(t),look=span(t,.38,1.04,5.63,6.52);
    const double carry=drip(t+.16),settle=beat(t-1.70,.23)+.65*beat(t-5.66,.23);
    hand=1.075+.13*pour;tilt=-3.6*look-4.4*carry+1.5*settle+.84*wave(t,.55);
    gx=.81*look+.13*w;gy=-.93*look;pitch=-14*look-3*pour;
    drop=.24*look+.13*drip(t-.1)+.097*settle+.04*w;
    yaw=13*look+4*wave(t,.51);
    blink(1.64);blink(3.63);
    smile=span(t,5.08,5.46,5.99,6.38);
    mouth=.44*beat(t-5.66,.34);
    break;
   }
   case Scene::Game:{
    z=.881;shift=-52;double win=victory(t),play=span(t,.21,.91,5.38,5.83),tap=press(t-.075,0);
    hand=.669;
    p[KneeL]=a*(.62+.118*wave(t,.94));p[KneeR]=a*(.66+.11*wave(t,.94,3.14));
    p[FootSpread]=a*(.145+.05*win);
    double scan=wave(t,.48)+.28*wave(t,1.11);
    tilt=-2.8*play+2*scan+5*win;
    pitch=-8*play+11*win-3*tap;drop=.25*play+.06*tap-.17*win;
    gx=.8*play+.16*scan;gy=-.46*play+.18*wave(t,1.24);
    yaw=16*play+4*scan;eyes=1-.16*play;
    blink(1.02);blink(3.28);blink(5.45);
    mouth=.89*win;smile=.87*win;
    p[Puff]=a*.8*span(t,3.48,3.78,4.46,4.96);p[Startle]=a*win;
    p[Gleam]=a*.53*beat(t-2.31,.27);kick=beat(t-5.74,.157);
    break;
   }
   case Scene::Song:{
    z=.91;hand=1.436;
    const double sway=wave(t-.38,.302),breath=beat(t-3.84,.207),high=beat(t-6.17,.67);
    tilt=4.91*sway+1.12*wave(t,.603,.44);
    yaw=-6.23*sway;pitch=5.2*w-9*breath+10*high;
    drop=-.065*w+.094*breath-.097*high+.036*wave(t,1.2);
    gx=.23*w;gy=-.26-.23*w;
    eyes=.97-.32*beat(t-1.75,.62);blink(.79);blink(4.16);
    smile=span(t,2.1,2.54,3.53,4.13)+span(t,5.31,5.87,6.43,7.12);
    mouth=voice(t);p[SleeveL]=a*(.08+.16*wave(t,.605,.6));break;
   }
   case Scene::Polish:{
    start=.04;hand=1.35;
    const Cleaning c(t,remaining);
    const double glance=span(t,.49,1.28,5.34,6.18);
    gx=.086*w+.39*c.wipe*(1-2*c.across);
    gy=-.16*glance-.80*c.lift;
    yaw=3.7*gx;pitch=-4.2*glance-11.5*c.lift;drop=.09*glance+.18*c.lift;
    // Meet the hands halfway while taking off or returning the frame.
    drop+=.43*glance*(1.-c.lift);
    tilt=1.5*w+1.7*c.wipe*(1.-2.*c.across);
    blink(1.51);blink(3.27);blink(5.23);
    eyes=1-.16*c.lift;smile=span(t,5.47,5.79,6.01,6.38);
    mouth=.27*beat(t-5.82,.21);break;
   }
   case Scene::Fireworks:{
    const double bend=show::crouch(t),away=ease(2.16,3.17,t);
    const double watch=ease(2.66,3.54,t);
    const double step=span(t,2.12,2.69,2.71,3.18);
    z=.632;shift=111+48*away-37*bend-96*watch+34*(1.-show::pullBack(t));
    bob=-43*step;
    hand=.615;start=.035;
    gx=-.85+.61*watch;gy=-.92+1.91*watch;
    drop=.52*bend-.23*watch;pitch=-14*bend+15*watch;
    yaw=-13+10*watch;tilt=6.1*bend-3.65*step+1.8*w-3*watch;
    p[KneeR]=p[KneeL]=a*(.79*bend+.37*step);
    p[FootSpread]=a*(.16*bend+.15*step);
    // Track the rocket, then lower the gaze just before closing the
    // eyes. Lift the face again only after the last bright lettering.
    const double bow=show::bow(t),glance=span(t,show::launch+.49,show::burst-.06,6.02,6.58);
    gx*=1.-glance;gy-=1.62*glance;
    yaw*=1.-bow;tilt*=1.-.94*bow;
    drop+=.91*bow;pitch-=34*bow;
    blink(2.35);
    eyes=1-.19*bend;
    smile=span(t,show::burst-.49,show::burst-.08,5.99,6.27);
    mouth=.24*beat(t-3.22,.23);
    break;
   }
   case Scene::Ring:{
    const double effort=std::max(0.,act::squeeze(t)),tired=act::sit(t),breath=act::pant(t);
    const double last=span(t,3.82,4.57,5.19,5.72);
    z=.87;hand=1.24;start=.075;
    tilt=.98*w+1.8*wave(t,.42)*effort+5.3*tired-2.2*breath+2.4*beat(t-5.55,.21);
    drop=.22*effort+.57*tired+.16*breath+.11*last;
    pitch=-5-9*effort-13*tired+11*beat(t-5.55,.217);gy=-.67+.27*w;
    yaw=3*w-5*tired;gx=.39*wave(t,.43);
    eyes=1.-.37*effort-.54*tired+.11*breath;
    smile=span(t,4.43,4.82,5.24,5.61)+span(t,5.91,6.18,6.69,7.07);
    p[Puff]=a*.97*effort;
    mouth=.07+.52*beat(t-2.53,.17)+.59*beat(t-3.84,.19)+.78*beat(t-5.55,.21)+.51*tired+.32*breath;
    blink(1.24);blink(3.03);blink(7.78);break;
   }

   case Scene::Football:{
    const double leap=act::jump(t),ice=act::stone(t),listen=act::listen(t);
    const double tense=span(t,.68,2.72,3.37,3.69);
    const double prep=beat(t-3.31,.146),land=beat(t-4.27,.139);
    const auto shot=act::Shot(t-.084);
    z=.719;hand=1.18;start=.1;
    bob=-104*leap-9*beat(t-4.43,.11);
    pitch=9+6*leap-14*ice-6*listen;gy=.86-.92*ice;
    gx=std::clamp(shot.pos.x/244.+.37,-.88,.93);
    // Lean the listening ear into the hand so the reach stays compact.
    yaw=14*gx;tilt=5*gx+10.8*listen+1.35*wave(t,1.1)*tense-4*ice;
    pitch-=6.8*listen;
    drop=.23*tense-.31*leap+.33*land+.37*ice+.81*listen;
    p[KneeR]=a*(.16*prep+.21*leap+.18*land);
    p[KneeL]=a*(.18*prep+.38*leap+.17*land);
    p[FootSpread]=a*(.21*leap+.044*land);
    smile=span(t,3.51,3.71,3.89,4.15);
    mouth=(.43+.33*wave(t,2.46))*tense+.94*leap+.27*ice;
    p[Sip]=a*.95*ice;blink(1.57);blink(2.59);blink(6.79);break;
   }

   case Scene::Book:{
    if(desk){
     z=.944;hand=1.16;start=.075;
     const double read=span(t,.5,1.18,2.37,2.96);
     const double nod=beat(t-2.82,.165)-.37*beat(t-3.09,.17);
     gx=.65*read*wave(t-.13,.81);gy=-.93*read;
     yaw=5.2*gx;tilt=1.7*w+2.7*gx;pitch=-14*read-8.4*nod;
     drop=.25*read+.28*nod;smile=span(t,2.39,2.87,3.19,3.61);
     eyes=1.-.09*read;mouth=.24*smile;blink(1.61);break;
    }
    const double read=1.-act::shut(t),hide=act::hide(t),peek=act::peek(t);
    const double shock=act::notice(t),slam=beat(t-4.62,.118);
    z=.895;hand=1.16;start=.075;
    // Follow the lines, jump back to the margin, and stop on one word.
    const double scan=2.*ease(1.32,1.97,t)-2.*ease(1.98,2.26,t)
                     +2.*ease(2.32,2.82,t)-2.*ease(2.86,3.14,t)+.93*ease(3.12,3.56,t);
    gx=(.87-scan)*read-.81*peek;gy=-.96+.64*shock+.83*peek;
    tilt=3.6*gx-3.3*act::leafLift(t)+2.4*hide+1.15*w-4*peek;
    yaw=9*gx+3.4*hide;pitch=-16*read+17*shock-14*hide+10*peek;
    drop=.32*read-.41*shock+.27*slam+.50*hide-.27*peek;
    p[Startle]=a*shock;mouth=.13*read+.51*shock;
    eyes=1.-.2*read*(1.-shock);
    smile=span(t,4.28,4.55,6.47,7.1)*(1.-.89*peek);
    blink(1.43);blink(2.78);blink(7.38);break;
   }

   case Scene::Reply:{
    if(desk){
     z=.951;hand=1.105;start=.11;
     const double look=span(t,.41,1.12,2.16,2.93);
     const double happy=span(t,1.72,2.28,2.74,3.28);
     gy=-.94*look;gx=.23*wave(t,.92)*look;yaw=5*gx;
     tilt=-4.1*look+1.17*w;pitch=-12*look+5*happy;drop=.19*look;
     smile=.77*happy;mouth=.29*happy;blink(.96);break;
    }
    const double happy=span(t,1.22,1.73,2.47,2.89),lost=act::stunned(t);
    const double reread=span(t,4.42,4.87,5.27,5.65),flinch=beat(t-3.19,.18);
    z=.796;hand=1.105;start=.11;
    tilt=-4.2*happy+1.4*w*(1.-lost)+4.7*lost-4.3*reread;
    gx=.38*happy-.22*lost+.40*reread;
    gy=-.92+.98*span(t,3.28,3.87,4.4,4.83)+.72*span(t,5.37,5.88,6.29,6.65);
    drop=.17+.38*lost-.25*flinch-.13*reread;
    pitch=-10+6*happy+12*lost-11*reread;yaw=5*happy-4*lost;
    smile=.85*happy;mouth=.48*happy+.23*beat(t-2.94,.21);
    p[Sip]=a*.98*lost;blink(.94);blink(3.19);blink(5.01);blink(6.32);break;
   }

   case Scene::Echo:{
    const double push=act::poke(t,0)-act::poke(t,1)+act::poke(t,2);
    const double pout=span(t,.85,1.44,4.65,5.34);
    z=.866;hand=1.14;
    gx=-.83*push;gy=.72-.87*std::abs(push);
    yaw=-12*push;tilt=-4.8*push+1.47*w;pitch=7-8*std::abs(push);
    drop=.16*push*push;p[Puff]=a*pout;
    mouth=.24*(beat(t-2.12,.11)+beat(t-3.33,.12)+beat(t-4.61,.11));
    smile=span(t,4.99,5.24,5.55,5.93);blink(1.02);blink(3.72);break;
   }

   case Scene::Hair:{
    const daily::Brush brush(t);
    const double look=span(t,.16,.64,1.41,1.83),turn=span(t,.35,1.56,2.32,3.71);
    const double check=span(t,2.35,2.90,3.2,4.08);
    tilt=9.8*turn+1.4*beat(t-1.97,.41)-2.2*check;
    yaw=-6.2*look+7.8*brush.sweep*turn+3.8*check;
    pitch=-12*turn+4.8*check;drop=.78*turn-.095*check;
    gx=-.8*look+.36*check;gy=.56*look-.18*check;
    smile=span(t,1.25,1.46,2.19,2.52);
    mouth=.22*beat(t-2.97,.33);blink(3.84);break;
   }
   case Scene::Rest:{
    const double lean=daily::lean(t),notice=beat(t-5.04,.25);
    const double drift=span(t,2.71,3.52,4.06,4.66);
    const double sink=beat(t-2.24,.28);
    tilt=11.6*lean+.78*w+.96*sink-2.1*notice;yaw=4.2*drift-3*lean;
    pitch=-11*lean+4*drift+6*notice;drop=.81*lean+.13*sink-.22*notice;
    gx=-.51*span(t,.39,1.01,2.43,3.19)+.78*drift;gy=-.43*lean+.91*drift;
    eyes=1.-.26*lean+.14*notice;
    blink(1.14);eyes*=1.-span(t,2.01,2.23,2.44,2.74);blink(4.59);
    mouth=.21*notice;break;
   }
   case Scene::Scroll:{
    const double read=span(t,.52,1.45,5.28,6.2);
    const double left=daily::swipe(t-.10,0),right=daily::swipe(t-.10,1);
    const double flick=left+right;
    const double amused=span(t,3.28,3.7,4.06,4.46);
    const double glance=span(t,5.11,5.48,5.65,6.13);
    tilt=read*(1.54*w-2.35)+5.9*amused+2.1*glance;
    pitch=-16*read+2.5*flick+6.7*amused+9*glance;drop=.43*read+.053*w-.12*amused-.21*glance;
    yaw=2.5*w+3.3*(right-left);gx=read*(.22*wave(t,.78)+.3*(left-right));
    gy=-.95*read+.38*flick+.91*glance;
    eyes=1.-.115*read;smile=.95*amused;mouth=.34*amused+.1*beat(t-4.18,.13);
    blink(1.32);blink(5.16);break;
   }
   default:return live;
  }
  // Keep the instantaneous reach velocity on cancellation. A
  // minimum of two time ramps would snap the wrist at their crossing.
  const double r=std::clamp(remaining/releaseTime(id),0.,1.);
  const bool wishing=id==Scene::Fireworks&&t>=show::launch;
  if(wishing){start=show::launch;hand=1.05;}
  // Let go of the lighter during the fuse burn. Both arm paths pass
  // through the same relaxed pose at launch; the release stays unhurried.
  const bool lighting=id==Scene::Fireworks&&!wishing;
  // Skip the long, nearly still lead-in of the cup gesture. At liftoff
  // the hands are already turning as the rocket clears the launch stand.
  if(everyday(id)){start=.06;hand=1.17;}
  const double travel=everyday(id)?1.6:1.28;
  const double u=std::clamp((t-start)/.30,0.,1.);
  const double up=wishing?(t-start+.27*u*(2.-u))/1.17:(t-start)/travel;
  const double down=lighting?(show::launch-t)/(show::launch-show::ignition):(left-.09)/travel;
  // Keep a gentle wrist speed through the shortest projected forearm
  // pose when the user interrupts either two-handed gesture.
  const double coast=(paired(id)||id==Scene::Rain||wishing)?r*r*r*r*r*r:r*r;
  const double time=std::clamp(std::min(up,down),0.,1.)*(r+coast*(1-r));
  const double x=std::clamp((time-.76)/.24,0.,1.);
  const double pathTime=time+.24*x*x*(1-x);
  double reach=hand*pathTime;
  const bool twoHands=id==Scene::Game||paired(id)||wishing;
  auto wrist=ActionPlayer::sample(clips[int(twoHands?Action::MilkTea:Action::CandyFlower)],reach);
  for(int j:{Tea,Flower,SleeveR})p[j]=wrist[j];
  if(twoHands)p[SleeveL]=wrist[SleeveL];
  else if(id!=Scene::Song)p[SleeveL]=blend(live[SleeveL],.08*wave(t,.62)*(id==Scene::Fireworks?ease(show::launch,show::ignition,t):1.),a);
  if(!twoHands)p[SleeveR]+=(.16*w)*a*ease(.55,1,time);
  p[SleeveR]+=live[SleeveR]*(1-a);if(twoHands||id==Scene::Song)p[SleeveL]+=live[SleeveL]*(1-a);
  ActionPlayer::syncHands(p);
  if(oneHand(id)){p[FoldL]=0;p[SleeveL]=live[SleeveL];}
  if(id==Scene::Garden){
    canOpacity=ease(.76,1,time)*ease(.47,.735,remaining);
    // Roll the supporting palm upwards just before it takes the weight.
    const double lead=pathTime+.154*wave(pathTime,.5);
    auto support=ActionPlayer::sample(clips[int(Action::MilkTea)],.713*lead);
    p[Tea]=p[FoldL]=support[Tea];
    p[ArmPathL]=0;
    p[SleeveL]=support[SleeveL]+(1.-a)*live[SleeveL];
  }
  contact=paired(id)?ease(.29,.99,time):wishing?ease(.42,.87,time):ease(.44,.99,time);
  // Ease the angular travel once. Double easing concentrates all the
  // speed at mid-lift, especially when interrupting a gesture.
  if(oneHand(id)||id==Scene::Echo)contact=time*time*(3-2*time);
  if(id==Scene::Scroll)contact=ease(.27,.99,time);
  if(id==Scene::Rain)contact=ease(.22,.92,time);
  // Only a planted hand can change the last position on the mat.
  // Keep that position when a scene is stopped between two clicks.
  if(id==Scene::Game&&contact==1.&&remaining>releaseTime(id))mouse=mousePath(t);
  auto set=[&](int i,double q){p[i]=blend(live[i],q,a);};
  set(AngleX,yaw);set(AngleY,pitch);set(AngleZ,tilt);set(BodyX,-.81*tilt);
  if(p[AngleZ]*p[BodyX]>0)p[BodyX]=-.81*p[AngleZ];
  set(LookX,std::clamp(gx,-1.,1.));set(LookY,std::clamp(gy,-1.,1.));
  set(HeadDrop,drop);set(Breath,.52+.3*wave(t,.41)+.086*mouth);
  double lid=std::clamp(eyes*(1-smile),0.,1.);set(RightOpen,lid);set(LeftOpen,lid);set(Mouth,mouth);set(Cheek,.10+.25*smile);
  // Leave room for the strand to sway during the deeper cheek lean.
  set(Lock,(id==Scene::Rest?-.069:-.082)*tilt+.101*wave(t-.06,.67));
  set(Tail,-.068*tilt+.192*wave(t-.17,.60));
  set(Cape,-.028*tilt+.15*w);set(Pearl,.35*wave(t-.19,.59)+.17*wave(t,1.18)+.24*kick);
  zoom=blend(1,z,a);dx=shift*a;dy=a*(bob-26*kick-(id==Scene::Song?67:0));
  return p;
 }
};
struct ScenePlayer {
 SceneFrame frame{};
 double left=100;
 double brake=0,withdraw=.795;
 bool tour=false;
 bool active()const{return frame.id!=Scene::None;}
 bool closing()const{return left<=withdraw;}
 void begin(Scene s,bool all=false){
   if(s==Scene::None)return;
   frame={s,0,durations[int(s)]};tour=all&&int(s)<sceneCount;left=100;brake=0;withdraw=.795;
 }
 // Short, quiet versions share the two-handed poses, sleeve deformations
 // and prop anchors. They never enter the gag or the nine-scene tour.
 void deskCue(Scene s){
   if(s!=Scene::Book&&s!=Scene::Reply)return;
   begin(s);
   frame.desk=true;frame.duration=s==Scene::Book?3.98:3.64;
 }
 void cancel(){
   if(!active()||closing())return;
   tour=false;
   withdraw=releaseTime(frame.id);
   // Put the spectacles back before the hands uncurl on interruption.
   if(frame.id==Scene::Polish&&frame.t>1.20&&frame.t<5.43)withdraw=1.38;
   if(frame.duration-frame.t<=withdraw)return;
   left=withdraw;brake=.115;
 }
 Pose tick(double dt,const Pose& base){
   if(!active())return base;
   const double rem=std::min(left,frame.duration-frame.t);
   frame.t+=dt*(closing()?ease(withdraw-brake,withdraw,left):1.);
   if(closing())left-=dt;
   if(dt>=rem){
     if(tour&&int(frame.id)+1<sceneCount){begin(Scene(int(frame.id)+1),true);frame.t=dt-rem;}
     else {frame={};tour=false;return base;}
   }
   return frame.pose(base,left);
 }
};
}
