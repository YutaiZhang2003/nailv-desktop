#pragma once
#include "Model.hpp"
#include "Sway.hpp"
#include "Ambient.hpp"
namespace tea {
inline double ease(double a,double b,double x){double t=std::clamp((x-a)/(b-a),0.,1.);return t*t*t*(10.+t*(-15.+t*6.));}
inline double wave(double t,double hz,double phase=0){return std::sin(t*hz*6.283185307179586+phase);}
struct Spring{
 double y=0,d=0;
 // Exact damped response to the current aim point. No frame-size-dependent
 // gain or substep snapping when the display changes refresh rate.
 void drive(double x,double dt,double k,double damping=1){
  if(dt<=0)return;
  const double a=damping*k,w=k*std::sqrt(std::max(0.,1.-damping*damping));
  const double decay=std::exp(-a*dt),c=std::cos(w*dt),s=w<1.e-8?dt:std::sin(w*dt)/w;
  const double offset=y-x;
  y=x+decay*(c*offset+s*(d+a*offset));
  d=decay*(c*d-s*(k*k*offset+a*d));
 }
};
// The pearl hangs off a moving attachment. Damping acts on relative speed,
// so constant sideways velocity alone cannot hold it at a permanent angle.
struct PendantSwing {
 double pivot=0,weight=0,speed=0;
 bool ready=false;
 double drive(double x,double dt){
  if(!ready){weight=pivot=x;ready=true;}
  if(dt>0){
   const int n=1+int(dt*360);
   const double h=dt/n,v=(x-pivot)/dt,omega=13.2;
   for(int i=0;i<n;i++){
    const double a=omega*omega*(pivot-weight)+2*.41*omega*(v-speed);
    weight+=h*(speed+.5*h*a);speed+=h*a;pivot+=h*v;
   }
   pivot=x;
  }
  return std::tanh((x-weight)/10.3);
 }
};
struct Animator{
 double time=0,lastTap=-20,smileAt=-20,phase=0,blend=0,activity=0;
 double stationary=3.,referenceX=0,referenceY=0;
 bool constant=false,follow=true,calm=false,paused=false;
 Spring gazeX,gazeY,turnX,turnY,lock,tail,scarf,interest;
 PendantSwing pearl;
 Pose pose{0,0,0,.5,0,0,0,1,1,0,0,0,0,0,0};
 void sway(){lastTap=time;}
 void wink(){smileAt=time;}
 void step(double dt,double mx,double my,bool reserved=false){
  if(paused||dt<=0)return;
  dt=std::clamp(dt,0.,.075);time+=dt;
  const double t=time,elapsed=t-lastTap,cycle=std::fmod(t+2.2,27.3);
  const bool request=constant||(elapsed>=0&&elapsed<tapTime-fallTime)||
              (!reserved&&!calm&&cycle>=23.55&&cycle<23.55+tapTime-fallTime);
  if(request&&blend==0)phase=0;
  phase=std::fmod(phase+dt,period);
  blend=std::clamp(blend+dt*(request?1./riseTime:-1./fallTime),0.,1.);
  activity=ease(0.,1.,blend);
  auto mix=[this](double rest,int channel){return rest+(swayCurve(phase,channel)-rest)*activity;};
  const auto idle=quietPose(t);
  const double reaction=t-smileAt;
  const double winkValue=ease(.03,.13,reaction)*ease(1.02,.736,reaction);
  const double happy=ease(.038,.34,reaction)*ease(1.47,.82,reaction);
  const double tilt=ease(.052,.438,reaction)*ease(1.55,.79,reaction);
  const double smile=ease(.062,.387,reaction)*ease(1.35,.72,reaction);
  // The eyes acquire the target first. A small corrective movement offsets
  // some of the slow head turn. When the pointer rests, allow quiet glances.
  const double aim=follow?1.:0.;
  mx*=aim;my*=aim;
  if(std::hypot(mx-referenceX,my-referenceY)>.038){
   stationary=0;referenceX=mx;referenceY=my;
  }else stationary+=dt;
  interest.drive(aim*(1-ease(.55,2.3,stationary)),dt,8.8);
  const double engaged=std::clamp(interest.y,0.,1.);
  const double free=(1-.87*engaged)*(calm?.57:1.);
  gazeX.drive(mx,dt,36);gazeY.drive(my,dt,33);
  turnX.drive(mx,dt,7.8,.935);turnY.drive(my,dt,7.05,.951);
  const double lean=idle.z*(.64+.36*free)-turnX.y*1.34+3.34*tilt;
  const double z=mix(lean,2);
  const double x=mix((12.7+2.35*engaged)*turnX.y+free*idle.x,0);
  const double y=mix((10.6+1.25*engaged)*turnY.y+idle.y*(.59+.41*free)+2.55*happy,1);
  // Blend the amount of lean, so a cursor on the opposite side cannot
  // pull the shoulders past centre before the head changes sign.
  const double body=-z*mix(.8,9);
  const double breathing=mix(idle.b,3);
  const double drop=(1-activity)*(idle.drop-.033*tilt);
  // The near lock is stiffer than the hanging ribbon. Let the ends lag
  // behind a change of direction, then settle at separate rates.
  const double drive=z-.124*x;
  lock.drive(drive,dt,12.1,.74);tail.drive(drive,dt,8.75,.67);scarf.drive(body,dt,8.3,.77);
  const double pendulum=pearl.drive(body*2.42+.54*x-.802*z,dt);
  auto limit=[](double v){return std::clamp(v,-1.,1.);};
  // At the edge of her field of view there is less room for an idle glance.
  const double room=free*(1.-.72*ease(.24,.98,std::hypot(turnX.y,turnY.y)));
  const double eyeX=limit(.989*gazeX.y-.312*turnX.y+room*idle.gx);
  const double eyeY=limit(.943*gazeY.y-.245*turnY.y+room*idle.gy);
  // Lower the upper lid as the gaze dips. Keep the unblinking eye awake
  // through a deliberate wink even when it overlaps the ambient blink track.
  const double alert=ease(0,.1,reaction)*ease(1.24,.99,reaction);
  const double lid=1.-.108*std::max(0.,-eyeY)-.047*happy;
  const double shut=ease(.145,.78,activity);
  const double right=(1.-winkValue)*idle.r*lid;
  const double left=(idle.l+(1.-idle.l)*alert)*lid;
  auto& a=pose;
  std::fill(a.begin()+Lift,a.end(),0.f);
  a[AngleX]=x;a[AngleY]=y;a[AngleZ]=z;a[Breath]=breathing;a[BodyX]=body;a[HeadDrop]=drop;
  a[LookX]=(1-activity)*eyeX;a[LookY]=(1-activity)*eyeY;
  a[RightOpen]=right*(1-shut);a[LeftOpen]=left*(1-shut);
  a[Mouth]=mix(smile*.58,5);a[Cheek]=mix(idle.cheek+(1.-idle.cheek)*happy*.93,6);
  a[Lock]=limit(-z*.083+(lock.y-drive)*.087+(breathing-.5)*.052);
  a[Tail]=limit(-z*.057+(tail.y-drive)*.075+(breathing-.5)*.074);
  a[Pearl]=limit(pendulum+.026*(breathing-.5));
  a[Cape]=limit((scarf.y-body)*.048+scarf.y*.016+(1-activity)*idle.cloth);
  a[SleeveR]=mix(idle.sr,7);a[SleeveL]=mix(idle.sl,8);
 }
};
}
