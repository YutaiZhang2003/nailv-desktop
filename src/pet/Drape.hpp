#pragma once
#include "Shoulder.hpp"
#include "LeftSleeve.hpp"

namespace tea {
// The torso carries one continuous plaid wrap down to the fringe.
// The knit is behind it. A loose fold rests over each lowered hand.
struct Drape {
 LeftSleeve left;
 struct Side {
   Pt cloth[17*11];
   Pt wrist;
   double length[10];
 };
 Side rest[2]{};
 // The shoulder and upper arm stay under one checked panel. Only
 // the turned edge goes in front of the exposed forearm.
 static constexpr int cols=7,rows=9;
 int shadowStart[2],lipStart[2],ribStart[2];
 static constexpr int acrossFold=12,downFold=22,backRows=10;
 static constexpr int rimCols=7,rimRows=25;
 static constexpr int behind=(2*(acrossFold-1)*(downFold-1)+(rimCols-1)*(rimRows-1))*6;
 static constexpr int indices=(4*(cols-1)*(rows-1)+2*(acrossFold-1)*(backRows-1))*6;
 int overhand[2],underside[2],carried[2];
 // The first side pleat continues the fold under the right arm.
 // The skirt, fringe, two sides of the pleat and the front lapel draw
 // in that order. The two sides share one row of pendant tassels.
 static constexpr int pleatCols=21,pleatRows=33,skirtCols=6,skirtRows=11;
 // The reverse slot in cape-art starts at x=518. Its outline is
 // straight from the sixth row down, 30 texels inside the slot.
 static constexpr int reverseSlot=518,returnEdgeU=reverseSlot+30;
 static constexpr int fringeCount=9,tuftCols=3,tuftRows=7;
 static constexpr int shortCols=10,shortRows=38;
 static constexpr int trimCols=4;
 static constexpr int shortIndices=6*(2*(shortCols-1)+trimCols-1)*(shortRows-1);
 static constexpr int pleatIndices=(2*(pleatCols-1)*(pleatRows-1)+(skirtCols-1)*(skirtRows-1)
                                   +fringeCount*(tuftCols-1)*(tuftRows-1))*6;
 int skirtStart,plainStart,plaidStart,rimStart,tuftStart;
 int shortPlain,shortPlaid,shortTrim,shortIndex;
 bool turning=false;
 static double norm(Pt a){return std::hypot(a.x,a.y);}
 // In the moving torso frame, the cloth is dragged by the change in
 // support, never by the pet's position on the screen.
 struct Spring {
    Pt last{},offset{},velocity{};
    bool live=false;
    Pt lag(Pt target,double dt,double stiffness,double drag){
      if(!live){last=target;live=true;}
      const int n=std::max(1,int(std::ceil(dt*120.)));
      const double h=dt/n;
      const Pt step=(target-last)*(1./n);
      for(int i=0;i<n;i++){
        offset=offset-step;
        velocity=velocity-(offset*stiffness+velocity*drag)*h;
        offset=offset+velocity*h;
      }
      last=target;
      return offset;
    }
 };
 struct Swing {
    Spring hem,seat,tip,turnover,cloth,yarn;
    struct Fall { double lift=0.,sway=0.,tilt=0.; };
    Fall followHem(Pt travel,double elbowHeight,double sign,double release,double weightOnArm,
                   double dt,Pt elbowDelta,double seated){
      // Once the hand slips free, the cloth runs over the elbow. Only
      // a fraction of the wrist travel reaches the lower, weighted edge.
      const double rise=std::max(0.,-travel.y-6.);
      const double reach=std::min(122.,std::abs(travel.x));
      const double caught=std::clamp(elbowHeight,0.,std::min(148.,1.7*rise+.35*reach));
      const double weight=ease(0.,.25,release)*ease(-36.,10.,-travel.y);
      const double lift=std::min(133.,.33*rise+.18*caught+.085*reach)*weight;
      Pt goal{.11*std::clamp(travel.x,-114.,114.)*weight,lift};
      if(seated){
        // When wiping, the hand is free to circle above the cloth.
        // The rolled fold rests at the elbow. The lapel by the belt
        // takes some of the load as the upper arm swings inwards.
        const double take=std::clamp(68.-.75*elbowDelta.y,0.,133.);
        goal=lerp(goal,Pt{.38*elbowDelta.x-5.,take}*weight,seated);
      }
      const Pt offset=cloth.lag(goal,dt,271.,26.);
      const Pt moving=goal+offset;
      const Pt trail=yarn.lag(moving,dt,134.,13.);
      // Keep the return arc alive while the forearm rolls back to rest.
      const double settle=ease(0.,.205,weightOnArm);
      return {std::max(0.,moving.y)*settle,(moving.x+.65*offset.x)*settle,
              .25*std::tanh((trail.x-sign*.28*trail.y)/13.)*settle};
    }
    double turn=0,rate=0;
    // Travel along the forearm after the fingers clear the fold.
    // Gravity acts along the real arm, not its foreshortened projection.
    // The cloth can rest at different points on the way up and down.
    double slide=0,speed=0,slope=0;
    double slideToElbow(double height,double dt){
      const double next=std::clamp(height/160.,-1.,1.);
      const int n=std::max(1,int(std::ceil(dt*120.)));
      const double h=dt/n;
      for(int j=0;j<n;j++){
        const double tilt=blend(slope,next,(j+.5)/n);
        const double drive=tilt-std::clamp(tilt,-.12,.12);
        speed+=(34.*drive-6.*speed)*h;
        slide+=speed*h;
        if(slide<=0.||slide>=1.){
          slide=std::clamp(slide,0.,1.);
          speed=0;
        }
      }
      slope=next;
      // The last bit of travel packs into the inside of the bend.
      return ease(0.,1.,slide);
    }
    Pt follow(Pt target,double roll,double dt){
      if(!hem.live)turn=roll;
      const int n=std::max(1,int(std::ceil(dt*120.)));
      const double h=dt/n;
      for(int k=0;k<n;k++){
        rate+=((roll-turn)*1024.-rate*58.)*h;
        turn+=rate*h;
      }
      const Pt offset=hem.lag(target,dt,225.,22.);
      return {38*std::tanh(offset.x/38),42*std::tanh(offset.y/42)};
    }
 } swing[2];
 std::array<Spring,fringeCount> fringe{};
 // Keep row two exactly on the pivot shared with the painted palm.
 static constexpr double heel(int row){return (row-2)*(row<2?10.:16.);}

 void bind(Rig& r){
   // Cache in the unscaled illustration frame. Project through the
   // current torso again on every frame, including interrupted actions.
   Pose p{};
   p[Breath]=.5;p[LeftOpen]=p[RightOpen]=1;
   r.evaluate(p,true);
   shoulder::pose(r,{});
   require(r.stream.size()+LeftSleeve::vertices+4*cols*rows+70+2*acrossFold*(2*downFold+backRows)
           +skirtCols*skirtRows+2*pleatCols*pleatRows+rimCols*rimRows
           +fringeCount*tuftCols*tuftRows+shortRows*(2*shortCols+trimCols)<65536);
   vector<uint16_t> insert[2],bands,outer,wrap;
   for(int i:{0,1}){
     // Keep the elbow's original draw order. Its back grid carries
     // only a contact shadow, sampled from the dark inside of the binding.
     for(int j:{0,1}){
       (j?lipStart[i]:shadowStart[i])=int(r.stream.size());
       for(int y=0;y<rows;y++)for(int x=0;x<cols;x++){
         uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+cols,d=c+1;
         r.stream.push_back({0,0,float(j?1704+56*x:1854)/shoulder::width,
                             float(j?2370+22*y:2429)/shoulder::height,0});
         if(x+1<cols&&y+1<rows)insert[j].insert(insert[j].end(),{a,b,c,c,b,d});
       }
     }
     rest[i].wrist=Stage::anchor(r,56+i,17);
     const auto& cuff=r.shapes[56+i];
     require(cuff.n==35,"Unexpected wrist grid");
     ribStart[i]=int(r.stream.size());
     for(int k=0;k<cuff.n;k++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+7,d=c+1;
       r.stream.push_back(r.stream[cuff.firstVertex+k]);
       if(k<28&&k%7<6)bands.insert(bands.end(),{a,b,c,c,b,d});
       auto& v=r.stream[cuff.firstVertex+k];
       v.u=(1896.+24.*(k%7))/shoulder::width;
       v.v=(2152.+3.*heel(k/7))/shoulder::height;
     }
     const auto& panel=r.shapes[37+i];
     for(int k=0;k<panel.n;k++)rest[i].cloth[k]=screen(r.stream[panel.firstVertex+k]);
     const auto* edge=rest[i].cloth+3*11;
     for(int k=0;k<10;k++)rest[i].length[k]=norm(edge[k+1]-edge[k]);
     // Keep the cotton sleeve below the thumb, props and fingers.
     const auto& arm=r.shapes[39+i];
     require(arm.n==121,"Unexpected elbow grid");
     for(int k=0;k<arm.n;k++){
       auto& v=r.stream[arm.firstVertex+k];
       v.u=(1416.+280.*(k%11)/10)/shoulder::width;
       v.v=(2080.+420.*(k/11)/10)/shoulder::height;
     }
     // The original artwork has one open diagonal edge above the palm.
     // Its contact with the hand is in front of both the skin and the knit.
     overhand[i]=int(r.stream.size());
     for(int y=0;y<downFold;y++)for(int x=0;x<acrossFold;x++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+acrossFold,d=c+1;
       r.stream.push_back({0,0,float((i?704:32)+20*x)/shoulder::width,
                           float(2072+22*y)/shoulder::height,0});
       if(x+1<acrossFold&&y+1<downFold)outer.insert(outer.end(),{a,b,c,c,b,d});
     }
     // The reverse hangs behind the hand. It ends at the same
     // point as the facing, so no ring closes around the wrist.
     underside[i]=int(r.stream.size());
     for(int y=downFold-backRows;y<downFold;y++)for(int x=0;x<acrossFold;x++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+acrossFold,d=c+1;
       r.stream.push_back({0,0,float((i?960:288)+20*x)/shoulder::width,
                           float(2072+22*y)/shoulder::height,0});
       if(x+1<acrossFold&&y+1<downFold)insert[0].insert(insert[0].end(),{a,b,c,c,b,d});
     }
     // One surface, two draw depths. Under the hand as soon as it
     // emerges, over the hand again when it comes home.
     carried[i]=int(r.stream.size());
     for(int y=0;y<downFold;y++)for(int x=0;x<acrossFold;x++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+acrossFold,d=c+1;
       auto v=r.stream[overhand[i]+y*acrossFold+x];
       r.stream.push_back(v);
       if(x+1<acrossFold&&y+1<downFold)wrap.insert(wrap.end(),{a,b,c,c,b,d});
     }
   }
   const int *at=r.col(45,r.shapes.size());
   // Use the old upper-arm grids for the hanging knit. Swap them
   // behind the body within the same render pass, keeping all IDs.
   std::rotate(r.triangles.begin()+at[2],r.triangles.begin()+at[3],r.triangles.begin()+at[5]);
   r.triangles.insert(r.triangles.end(),bands.begin(),bands.end());
   r.triangles.insert(r.triangles.end(),outer.begin(),outer.end());
   // Insert from the back so both offsets still refer to the moc file.
   for(int j:{1,0})r.triangles.insert(r.triangles.begin()+at[j?41:39],insert[j].begin(),insert[j].end());
   // Same draw depth as the facing. The white elbow, hand and hair
   // pass in front of the returned binding.
   rimStart=int(r.stream.size());
   for(int j=0;j<rimRows;j++)for(int k=0;k<rimCols;k++){
     uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+rimCols,d=c+1;
     r.stream.push_back({0,0,float(536.+592.*j/(rimRows-1))/shoulder::width,
                         float(2676+16*k)/shoulder::height,0});
     if(k+1<rimCols&&j+1<rimRows)wrap.insert(wrap.end(),{a,b,c,c,b,d});
   }
   require(wrap.size()==behind);
   r.triangles.insert(r.triangles.end(),wrap.begin(),wrap.end());
   vector<uint16_t> pleat;
   auto patch=[&](int w,int h,int x,int y,int dx,int dy){
     const int start=int(r.stream.size());
     for(int j=0;j<h;j++)for(int k=0;k<w;k++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+w,d=c+1;
       r.stream.push_back({0,0,float(x+dx*k)/shoulder::width,float(y+dy*j)/shoulder::height,0});
       if(k+1<w&&j+1<h)pleat.insert(pleat.end(),{a,b,c,c,b,d});
     }
     return start;
   };
   skirtStart=patch(skirtCols,skirtRows,1664,2574,24,23);
   tuftStart=int(r.stream.size());
   for(int i=0;i<fringeCount;i++)patch(tuftCols,tuftRows,1808+56*(i%4),2578,24,37);
   plainStart=patch(pleatCols,pleatRows,reverseSlot,2056,10,15);
   plaidStart=patch(pleatCols,pleatRows,1200,2056,10,15);
   require(pleat.size()==pleatIndices);
   const int bodyStart=at[5]-(at[3]-at[2]);
   r.triangles.insert(r.triangles.begin()+bodyStart,pleat.begin(),pleat.end());
   left.bind(r,bodyStart+pleatIndices);

   // The short return draws over the blouse but behind the elbow.
   // Skip both faces and the turned binding in the resting pose.
   shortIndex=int(r.triangles.size());
   pleat.clear();
   shortPlain=patch(shortCols,shortRows,0,0,1,1);
   shortPlaid=patch(shortCols,shortRows,0,0,1,1);
   // Use the same painted selvage as the opposite side. Stay inside
   // its opaque length and include the soft cast edge across its width.
   shortTrim=patch(trimCols,shortRows,0,0,1,1);
   for(int j=0;j<shortRows;j++)for(int k=0;k<trimCols;k++){
     auto& v=r.stream[shortTrim+j*trimCols+k];
     v.u=(550.+510.*j/(shortRows-1))/shoulder::width;
     v.v=(2700.+24.*k)/shoulder::height;
   }
   require(pleat.size()==shortIndices);
   r.triangles.insert(r.triangles.end(),pleat.begin(),pleat.end());
 }

 static Pt body(const Rig& r,Pt p){
   return shoulder::onCape(r,p.x+86,p.y-40);
 }

 // The short end of the wrap rides over the left forearm. Pin its
 // diagonal corner and the leading seam to the same contact plane.
 struct FoldContact {
   Pt edge,along,inward;
   double load,turn;
   bool wave;
   double freeArm,hem,spread;
   bool cleaning;
   double seat,onBiceps;
 };
 // The support moves with the back of the hand. The inside of the
 // triangular fold continues down the lapel, sliding only a little
 // as the wrist lifts. Draw in the body's frame, before moving the hem.
 void lay(Rig& r,int i,double zoom,Pt travel,double release,Pt lag,Pt wrist,Pt elbow,
          double slip,Pt axis,double cuff,double dt,bool folding,double gather,double insideBend,const FoldContact& fold){
   const double sign=i?1.:-1.;
   // The hand can turn either towards the viewer or out past the hip.
   // Lift the edge along the forearm, keeping the pattern opaque on
   // both sides of the crossing.
   const bool raisedArm=!folding&&r.depth[i].forearm>0.;
   const double scoop=folding||raisedArm?0.:.44*span(release,.04,.385,.46,.91);
   const double open=std::max(fold.spread,ease(.02,raisedArm?.35:folding?.37:.54,release));
   const double clear=raisedArm?ease(.34,.59,release):folding?ease(.35,.56,release):ease(.43,.87,release);
   const double roll=raisedArm?ease(.05,.245,release):ease(.105,.346,release);
   const double distance=raisedArm?blend(-19.,cuff+6.,roll)+clear*80.:
                           blend(-52.,cuff+16.,roll)+clear*300.;
   const Pt normal=folding?axis.turn(.96*(1.-ease(.20,.39,release))):axis;
   // In the portrait these three material points are the pinned upper
   // fold, the crease over the hand and the loose end at the hip.
   const Pt a{i?678.:402.,639.},b{i?784.:242.,881.},c{i?678.:383.,i?996.:1049.};
   const double inward=fold.load*(1.-fold.turn)*ease(.05,.78,axis.x);
   // When the elbow opens, the outer corner stays on the arm while
   // the inner tuck and the free end settle back towards the ribs.
   const double wrapIn=fold.wave?fold.turn:0.;
   Pt root=shoulder::onCape(r,a.x,a.y)-Pt{(10.*fold.load+25.*inward+14.*wrapIn)*zoom,0.};
   const Pt hip=shoulder::onCape(r,c.x,c.y);
   // The near edge slips off the outside of the elbow. Only the inside
   // of the bend carries the hanging part once the palm faces the head.
   const double carry=folding?ease(.06,.56,release)*(1.-insideBend):0.;
   // Carry the low corner around the wrist while the palm turns in
   // depth. Let the upper arm keep the plaid taut across the far side.
   const Pt rim=Pt{-18.-9.*ease(.04,-.79,axis.x)-8.*ease(.52,.96,axis.y),-8.}
                 +Pt{34.,21.}*span(axis.y,-.94,-.29,-.05,.79);
   // The outer corner follows the wrist around the front of the arm.
   // Let the facing settle onto the shoulder before hiding the join.
   const double wrap=r.depth[i].wrist*span(release,.04,.30,.45,.72);
   const double sweep=raisedArm?ease(.21,.92,sign*axis.x)*ease(.88,.12,axis.y):0.;
   const Pt onArm=raisedArm?wrist+(axis*cuff-Pt{sign*14.,22.}*sweep)*zoom:folding?wrist+(axis*cuff+rim*carry+Pt{48.,-18.}*insideBend+Pt{.19*wrap,0})*zoom
                         :lerp(wrist,elbow,slip);
   const double seated=blend(ease(.055,.29,release),ease(.31,.51,release),ease(0.,55.,r.depth[i].wrist));
   const double peel=folding?.60*span(release,.02,.31,.34,.71):0.;
   const Pt lip=fold.edge+(fold.along*34.-fold.inward*6.)*zoom;
   // The waving elbow opens sideways. Project the point supporting the
   // cloth along the upper arm and in towards the ribs.
   Pt seat{-7.,-34.};
   if(fold.wave){
     const Pt arm=elbow-shoulder::leftJoint(r);
     const Pt upper=arm*(1./std::max(zoom,norm(arm)));
     seat=Pt{-upper.y,upper.x}*11.-upper*42.;
   }
   const Pt bend=elbow+seat*zoom;
   // A wave exposes the inner elbow early. Let the fold start sliding
   // as the palm turns and ease into the catch, instead of carrying
   // the loose corner past the outside of the rising wrist.
   const double seatedWeight=fold.wave?fold.turn:ease(.13,1.,fold.turn);
   Pt corner=lerp(lip,bend,seatedWeight);
   if(fold.wave){
     // Ease into contact from above. Once the elbow takes the weight,
     // rotation of the forearm cannot pull the lip below the crease.
     const double press=(lip.y-bend.y)/zoom;
     const double take=.5*(press+std::hypot(press,9.));
     corner.y-=zoom*take*ease(.035,.34,fold.turn)*(1.-seatedWeight);
   }
   const double minOut=raisedArm?19.:folding?55.-39.*insideBend:65.-19.*scoop;
   const double outwardReach=sign*(onArm.x-root.x)/zoom+blend(40.,26.,slip)-19.*scoop-23.*peel;
   double out=blend(std::clamp(outwardReach,minOut,191.),std::max(16.,(corner.x-root.x)/zoom),fold.load);
   double high=blend(std::clamp((onArm.y-root.y)/zoom+blend(i?-19.:-12.,8.,slip)
                    -43.*scoop-7.*peel,23.-13.*insideBend,284.),std::max(22.,(corner.y-root.y)/zoom),fold.load);
   // On a cross-body reach the elbow turns toward us. The outside
   // corner rides over the last few centimetres of the upper sleeve.
   if(fold.freeArm>0.){
     const Pt upper=elbow-(fold.cleaning?shoulder::leftJoint(r):Stage::socket(r,i));
     const Pt down=upper*(1./std::max(zoom,norm(upper)));
     const double level=ease(.82,.25,axis.y);
     const Pt bent=fold.cleaning?elbow-(down*35.+Pt{down.y,-down.x}*10.)*zoom:
                       elbow+(Pt{down.y,-down.x}*(sign*blend(4.,30.,level))-down*blend(22.,72.,level))*zoom;
     out=blend(out,std::clamp(sign*(bent.x-root.x)/zoom,37.,191.),fold.freeArm);
     high=blend(high,std::clamp((bent.y-root.y)/zoom,31.,284.),fold.freeArm);
   }
   if(fold.cleaning){
     // While the wrist is down the short corner still rests on the
     // outside of the sleeve. Let it settle inward as the hand turns.
     const double load=ease(.09,.45,release)*ease(-43.,-83.,(elbow.y-wrist.y)/zoom);
     out+=load*std::max(0.,(elbow.x-root.x)/zoom+37.-out);
     high+=load*19.;
   }
   if(fold.spread>0.){
     // On the hop the palms stay open. The cloth bears on the upper
     // contour of the outstretched forearm, behind the white cuff.
     const Pt support=lerp(wrist,elbow,.34)+Pt{axis.y,-axis.x}*(-sign*29.*zoom);
     out=sign*(support.x-root.x)/zoom;
     high=(support.y-root.y)/zoom;
   }
   // Friction at the support retards sliding along the arm. The point
   // below is free to swing for longer, in the frame of the torso.
   const Pt shift=swing[i].seat.lag({sign*out,high},dt,2304.,78.);
   const double drag=1.-fold.load-.85*fold.freeArm;
   Pt contact=root+Pt{sign*out+16.*std::tanh(shift.x/16.)*drag,
                            high+15.*std::tanh(shift.y/15.)*drag}*zoom;
   // As the elbow takes the load the cloth is free of the hip.
   // Hang its loose edge from the bend, with just enough clearance
   // for the fabric to return inside the fringe at the bottom.
   const double free=std::max(fold.load,folding||raisedArm?slip*ease(-.58,.69,axis.y):.50*fold.freeArm);
   const double hanging=(contact.x-hip.x)/zoom-sign*(40.-24.*insideBend);
   double drift=std::clamp(lag.x*.26,-9.,9.)+blend(-sign*17.*slip,hanging,free)-sign*24.*sweep*(1.-fold.load)-53.*inward;
   // The lower corner is free to follow the pull outwards instead
   // of stretching a short, straight tube between shoulder and cuff.
   drift+=sign*(i?39.:48.)*fold.spread;
   // Limit lateral travel at the hip while the arm lifts the short end.
   if(fold.wave)drift-=fold.load*(std::max(0.,drift-23.)+29.*wrapIn);
   const double dxTip=(hip.x-contact.x)/zoom+drift;
   const double arc=norm(c-b)+25.*slip+18.*fold.spread;
   const double fall=std::sqrt(std::max(.35*arc*arc,arc*arc-dxTip*dxTip));
   const double raised=std::min(15.,(contact.y-hip.y)/zoom+fall);
   const Pt swingTip=swing[i].tip.lag({drift,raised},dt,folding?234.:529.,folding?25.:31.);
   const double limit=folding?37.:11.;
   Pt tip=hip+Pt{drift+limit*std::tanh(swingTip.x/limit),
                       raised+28.*std::tanh(swingTip.y/28.)}*zoom;
   // The loose diagonal stays above the binding as the hem rises.
   if(fold.hem>0.){
     const double room=(tip.y-hip.y)/zoom+.75*fold.hem;
     tip.y-=std::max(0.,room)*zoom*ease(0.,36.,fold.hem);
   }
   if(fold.freeArm>0.)tip.x+=sign*std::min(0.,sign*(contact.x-tip.x)-zoom*45.)*fold.freeArm;
   if(fold.load>0.){
     tip.x=blend(tip.x,std::min(tip.x,contact.x-17.*zoom),fold.load);
   }
   // On the cross-body lift the wrist carries the painted diagonal
   // with it. Draw the loose point towards the ribs as the elbow turns,
   // then let it hang again once the upper sleeve has taken the weight.
   const double height=(elbow.y-wrist.y)/zoom;
   const double carryFold=fold.cleaning?ease(.03,.41,release)*ease(.51,.36,r.fold[1]):0.;
   if(carryFold){
     const double turn=ease(-99.,-31.,height);
     const Pt bent{std::max(root.x+22.*zoom,elbow.x-20.*zoom),std::max(root.y+35.*zoom,elbow.y-73.*zoom)};
     contact=lerp(contact,bent,turn*carryFold);
     const double hang=ease(-113.,-48.,height);
     const Pt freeTip=contact+Pt{blend(-136.,-64.,turn),blend(93.,80.,hang)}*zoom;
     tip=lerp(tip,freeTip,carryFold);
   }
   const double onBiceps=fold.onBiceps;
   // As the wrist clears, support the facing on the upper sleeve.
   // The bare shoulder is the pivot. Project the round section toward
   // the shoulder using the 195 px upper arm of the standing portrait.
   Pt held{},down{},sideways{};
   double toward=0.;
   if(onBiceps){
     const Pt pivot=shoulder::leftJoint(r),arm=elbow-pivot;
     const double length=std::max(zoom,norm(arm));
     down=arm*(1./length);
     sideways={down.y,-down.x};
     held=lerp(pivot,elbow,.784);
     const double slope=std::min(1.,length/(195.*zoom));
     toward=std::sqrt(1.-slope*slope);
     root=lerp(root,pivot-arm*.065+sideways*(25.*zoom),onBiceps);
     contact=lerp(contact,held+sideways*(38.*zoom),onBiceps);
     const Pt inside=held-sideways*((53.-8.*toward)*zoom);
     tip=lerp(tip,Pt{inside.x-14.*zoom,elbow.y+72.*zoom},onBiceps);
     // Pass outside the projected knit before changing depth. Once
     // clear, the point can descend behind the forearm on either arc.
     const Pt rim{axis.y,-axis.x};
     const Pt d=(tip-elbow)*(1./zoom);
     const double gap=d.x*rim.x+d.y*rim.y;
     tip=tip+rim*(zoom*std::max(0.,35.-gap)*span(height,-93.,-72.,-58.,6.));
   }
   const double arch=(1.-onBiceps)*carryFold*zoom*(6.+11.*ease(.34,.55,release)+1.5*ease(-84.,-56.,height));
   auto cross=[](Pt u,Pt v){return u.x*v.y-u.y*v.x;};
   const double area=cross(b-a,c-a);
   const double limitIn=raisedArm?62.:26.;
   const double dx=std::clamp(travel.x,-limitIn,folding?66.:limitIn),dy=std::clamp(travel.y,-62.,26.);
   for(int row=0;row<downFold;row++){
     const double y=612+22*row;
     const double reach=ease(636.,893.,y);
     const double drop=ease(893.,1050.,y);
     const double hang=span(y,878,986,1016,1095);
     for(int col=0;col<acrossFold;col++){
       auto& v=r.stream[overhand[i]+row*acrossFold+col];
       const double x=(i?604:222)+20*col;
       const double wide=std::clamp(sign*(x-(i?655:420))/114.,0.,1.);
       const double support=wide*reach;
       const Pt p=shoulder::onCape(r,x,y);
       const Pt delta{dx*support*(1.-.85*drop)+sign*18*hang*wide+lag.x*.11*drop,
                       (14.+dy)*support+9*hang*wide+lag.y*.11*drop};
       const Pt local=Pt{x,y}-a;
       const double u=cross(local,c-a)/area,t=cross(b-a,local)/area;
       const double bow=4.*std::clamp(u,0.,1.)*std::clamp(t,0.,1.);
       // Pack a shallow diagonal pleat below the crook. Compress the
       // checks in material space so the shadow travels with the fold.
       const double pinch=gather*ease(.27,.79,u);
       const double crease=t-.34*(1.-u);
       const double ridge=pinch*span(crease,-.09,.02,.04,.14);
       const double valley=pinch*span(crease,.04,.112,.121,.23);
       const Pt carriedPoint=root+(contact-root)*u+(tip-root)*(t+(.026*ridge-.014*valley)*(1.-fold.load))+
                             Pt{sign*blend(i?9.:19.,13.,free),9.}*(bow*slip*zoom*(1.-fold.load)*(1.-carryFold));
       Pt pos=lerp(p+delta*zoom,carriedPoint,std::max(open,carryFold));
       if(onBiceps){
         const double y=(pos.y-elbow.y)/zoom;
         const Pt rel=(pos-held)*(1./zoom);
         const double side=rel.x*sideways.x+rel.y*sideways.y;
         const double near=ease(46.,2.,std::abs(side));
         const double pressure=onBiceps*span(y,-178.,-94.,-36.,75.);
         pos=pos+(sideways*(.08*side)-down*(17.*near))*(pressure*toward*zoom);
         // Let the near fold widen into the crook. As the arm turns
         // toward us the visible inside edge narrows again.
         const double inner=ease(2.,-44.,side);
         pos.x-=zoom*onBiceps*(5.*span(y,-98.,-78.,-58.,-22.)+inner*(13.-10.*toward)*span(y,-95.,-49.,-25.,44.));
       }
       if(arch){
         const double f=std::clamp((contact.x-pos.x)/std::max(58.*zoom,contact.x-tip.x),0.,1.);
         pos.y-=arch*std::sin(M_PI*f);
       }
       if(fold.spread>0.){
         // Keep the join against the shoulder. Only the outer fold
         // leaves the portrait when the arm opens to the side.
         const double stay=ease(823.,669.,y)*ease(1.12,.34,wide);
         pos=lerp(pos,p+delta*zoom,stay*fold.spread);
         const double drape=std::clamp((pos.y-contact.y)/std::max(zoom,tip.y-contact.y),0.,1.);
         pos.x+=sign*12.*zoom*fold.spread*std::sin(M_PI*drape);
       }
       if(folding){
         // Let the checks bow with the weight of the corner. Shear
         // along horizontal sections so the weave stays on the roll.
         const double f=std::clamp((pos.y-contact.y)/std::max(zoom,tip.y-contact.y),0.,1.);
         const double length=ease(15.,80.,(root.x-contact.x)/zoom);
         const double curve=std::sin(3.14159265*f)*ease(.17,.67,release);
         pos.x-=curve*zoom*length*(6.+12.*insideBend+.14*lag.x);
       }
       if(fold.load>0.){
         // Straighten the edge over the original shoulder tuck. Shear
         // along the weave, keeping the diagonal corner in the same place.
         const double pleat=.070*span(y,700.,735.,742.,779.)-.058*span(y,740.,778.,790.,862.);
         pos=pos-((contact-root)-(tip-root)*(242./357.))*(fold.load*pleat);
         const double h=std::clamp((pos.y-contact.y)/std::max(1.,tip.y-contact.y),0.,1.);
         pos.x+=fold.load*zoom*(6.-14.*inward)*sin(M_PI*h);
       }
       place(v,pos);
       const Pt rel=(pos-wrist)*(1./zoom);
       const double side=rel.x*axis.y-rel.y*axis.x;
       const double across=std::clamp(side/37.,-1.,1.);
       v.alpha=(clear<1.||fold.load>.01)?1.:0.;
       // As the hand comes through, the upper part lies against the
       // same plaid on the shoulder. Blend away the old outside outline.
       const double join=folding?seated*ease(.08,-.065,t)*ease(.23,.78,u)*(1.-carry*ease(-.1,.68,axis.y)):0.;
       if(release<=.08)v.edge=1.;
       else if(folding||raisedArm)v.edge=rel.x*normal.x+rel.y*normal.y-distance+6.*across*across;
       else{
         // Clear the hand along the same moving crease as the cotton.
         // Leave the second mesh behind it, with identical checks.
         const Pt d=(pos-fold.edge)*(1./zoom);
         const double away=d.x*fold.along.x+d.y*fold.along.y;
         const double gap=d.x*fold.inward.x+d.y*fold.inward.y;
         const double rolled=span(release,.13,.25,.36,.55);
         v.edge=gap+1.5-6.*rolled-.003*std::min(1024.,away*away)+75.*(1.-ease(.08,.28,release));
       }
       if(fold.load>0.){
         const Pt d=(pos-fold.edge)*(1./zoom);
         const double cut=d.x*fold.inward.x+d.y*fold.inward.y;
         const double peel=fold.wave?0.:62.*ease(.16,.55,fold.turn);
         v.edge=blend(v.edge,cut-8.-peel,ease(.01,.44,fold.load));
       }
       if(folding&&release>.08)v.edge=std::min(v.edge,float(1.-2.*join));
       const double pressed=ease(.41,.95,u)*ease(.43,0.,std::abs(t));
       const double along=rel.x*axis.x+rel.y*axis.y;
       const double cast=folding?ease(47.,9.,std::abs(side-7.))*span(along,-13.,17.,cuff,cuff+23.):
                         fold.freeArm*ease(62.,19.,std::abs(side))*span(along,-9.,17.,cuff+5.,cuff+51.);
       const double contactShadow=fold.load>0.?fold.load*ease(62.,26.,norm((pos-elbow)*(1./zoom)-Pt{-8.,10.})):0.;
       v.shade=std::clamp(.13*drop*wide+open*(.05+.38*pressed+.08*bow+.29*cast+.48*contactShadow+
                         .43*valley-.23*ridge),0.,1.);
       auto& under=r.stream[carried[i]+row*acrossFold+col];
       place(under,pos);
       under.alpha=release>.08?1.:0.;
       const double inset=fold.load>0.?fold.load*ease(.06,.60,axis.x)*ease(.91,.66,u)*ease(.29,.08,t):0.;
       under.edge=1.-2.*std::max(join,inset);
       under.shade=v.shade;
       if(row>=downFold-backRows){
         auto& back=r.stream[underside[i]+(row-downFold+backRows)*acrossFold+col];
         // The end of the shaded return disappears under the lapel.
         const double tuck=fold.spread*ease(904.,1008.,y);
         place(back,pos-Pt{sign*(i?40.:73.)*zoom*tuck,0.});
         // The underside turns into view along the diagonal even on
         // the narrower opposite end, which has no separate side pleat.
         const double reverse=folding?0.:slip*std::max(fold.seat,ease(.18,.80,axis.y));
         back.alpha=blend(1.,reverse,ease(.10,folding?.38:.70,release));
         back.shade=v.shade;
       }
     }
   }
 }

 // Read the actual fold at an illustrated point. Walking the same mesh
 // as the renderer keeps the cast shadow aligned with the checked border.
 Pt foldPoint(const Rig& r,int i,double x,double y)const{
   const double a=(x-(i?604:222))/20.,b=(y-612.)/22.;
   const int col=int(a),row=int(b);
   const Vertex* v=r.stream.data()+carried[i]+row*acrossFold+col;
   const double u=a-col,t=b-row;
   if(u+t<1.)return screen(v[0])*(1.-u-t)+screen(v[1])*u+screen(v[acrossFold])*t;
   return screen(v[acrossFold+1])*(u+t-1.)+screen(v[1])*(1.-t)+screen(v[acrossFold])*(1.-u);
 }

 // Between the turn of the elbow and the hanging plaid, expose just
 // the short return of the white sleeve. Join it under the forearm.
 void returnKnit(Rig& r,int i,double z,Pt seam,Pt elbow,double weight){
   const double sign=i?1.:-1.;
   const Pt arm=elbow-seam,down=arm*(1./std::max(z,norm(arm)));
   const Pt across{down.y,-down.x};
   const Pt b=foldPoint(r,i,i?784:242,881);
   const Pt c=foldPoint(r,i,i?714:307,i?942:926);
   const Pt edge=(c-b)*(1./std::max(z,norm(c-b)));
   const auto& m=r.shapes[37+i];
   const double height=std::max(1.,(elbow.y-b.y)/z);
   const double reach=sign*(elbow.x-b.x)/z+30.;
   for(int k=0;k<m.n;k++){
     auto& v=r.stream[m.firstVertex+k];
     const double x=(k%11-5)*10.,y=(k/11-12)*6.;
     const Pt p=elbow+(down*y-across*(sign*x*.76))*z;
     const Pt d=(p-b)*(1./z);
     const double gap=sign*(edge.y*d.x-edge.x*d.y);
     place(v,p);
     v.u=(1210.+2.*(151.+y*1.65))/shoulder::width;
     v.v=(2688.-1.7*x)/shoulder::height;
     v.alpha=weight>0.?1.:0.;
     // Open the return out from the joint. A rectangular cut can
     // leave its far corner above the rounded, foreshortened elbow.
     const double t=std::clamp(d.y/height,0.,1.);
     const double outer=t*(reach+15.*(1.-t))-sign*d.x;
     const double approach=70.*weight-.011*x*x;
     v.edge=std::min({gap+2.,d.y+2.,y+approach,7.-y-.011*x*x,outer+1.,weight*47.-std::abs(x)-1.});
     v.shade=.20+.42*ease(26.,4.,gap)+.25*ease(3.,23.,x);
   }
 }

 // Fit the existing shoulder panel over the upper arm independently
 // of the moving contact on the forearm. At each height the outside
 // must clear the line of the humerus by the radius of the wrapped arm.
 static void coverArm(Rig& r,Pt shoulder,Pt elbow,double z,double release,const double* contour){
   const double weight=ease(.03,.49,release);
   if(!weight)return;
   const Pt arm=(elbow-shoulder)*(1./z);
   const double radius=33.,rise=radius*arm.x/std::max(1.,norm(arm));
   const auto& blouse=r.shapes[2];
   for(int j=0;j<13;j++){
     const int row=j+5;
     const Pt edge=shoulder::onCape(r,contour[j],480.+998.*row/35.);
     const double h=(edge.y-shoulder.y)/z;
     const double t=std::clamp((h-rise)/std::max(1.,arm.y),0.,1.);
     const double dy=std::min(0.,h-arm.y*t);
     const double reach=std::sqrt(std::max(0.,radius*radius-dy*dy))-t*arm.x;
     const double excess=std::max(0.,(edge.x-shoulder.x)/z+reach);
     const double push=weight*excess*ease(116.,0.,h-arm.y);
     for(int col=0;col<10;col++){
       auto& v=r.stream[blouse.firstVertex+23*row+col];
       const double x=194.+652.*col/22.-contour[j];
       const double amount=ease(107.,17.,x);
       place(v,screen(v)-Pt{push*amount*z,0});
     }
   }
 }

 // The upper section of the knit sits behind the plaid, between
 // the shoulder and the part of the sleeve carried by the forearm.
 void knit(Rig& r,int i,double z,Pt wrist,Pt elbow,Pt bent,double slip,double turned,
           double lift,Pt lag,const double *contour,double tuck,bool hanging,double spread){
   const double sign=i?1.:-1.;
   const double hang=blend(slip,turned,.12);
   const Pt top=lerp(elbow,bent,.83+.17*turned);
   Pt edge[16];
   for(int j=0;j<16;j++)
     edge[j]=shoulder::onCape(r,contour[j],480.+998.*(j+5)/35.);
   const Pt edgeOfFold[]={foldPoint(r,i,i?784:242,881),foldPoint(r,i,i?750:278,898),
                          foldPoint(r,i,i?714:307,i?942:928),foldPoint(r,i,i?691:350,i?973:988),
                          foldPoint(r,i,i?678:383,i?996:1049)};
   auto outside=[&](Pt p){
     int j=0;
     while(j<14&&edge[j+1].y<p.y)++j;
     const double t=std::clamp((p.y-edge[j].y)/std::max(z,edge[j+1].y-edge[j].y),0.,1.);
     double d=sign*(p.x-blend(edge[j].x,edge[j+1].x,t))/z;
     if(!hang)return d;
     const double base=d;
     for(int k=0;k<4;k++){
       Pt a=edgeOfFold[k],b=edgeOfFold[k+1];
       if(p.y<a.y||p.y>=b.y)continue;
       const double x=blend(a.x,b.x,(p.y-a.y)/(b.y-a.y));
       d=std::min(d,sign*(p.x-x)/z);
     }
     return blend(base,d,hang);
   };
   // Project the raised, curved edge onto the sleeve. A greater gap
   // widens the penumbra. The narrow contact shadow stays by the edge.
   auto shade=[&](Pt p){
     const double fall=(p.y-top.y)/z;
     const double gap=8.+lift*11.+7.*hang*ease(12.,87.,fall);
     const double near=ease(10.,-4.,outside(p));
     const double cast=ease(gap*1.55,-gap*.25,outside(p-Pt{0,gap*z}));
     const double fold=ease(56.+lift*22.,-5.,fall)*hang;
     return std::clamp(.045+.30*near+.46*cast+.59*fold,0.,1.);
   };
   // At takeoff the sleeve is carried by both joints. Align it
   // before the corner rises so the elbow stays under the cloth.
   const Pt fore=wrist-elbow;
   const Pt normal=Pt{fore.y,-fore.x}*(1./std::max(z,norm(fore)));
   const double follow=1.-(1.-spread)*(1.-spread)*(1.-spread)*(1.-spread);
   const auto& cloth=r.shapes[3+i];
   for(int k=0;k<cloth.n;k++){
     auto& v=r.stream[cloth.firstVertex+k];
     // During a left-hand reach the portrait itself extends to the
     // elbow. Do not draw a second upper sleeve behind the shawl.
     v.alpha=hanging?1.:0.;
     if(!hanging)continue;
     const double u=(k%11-5)*.1,t=(k/11)/13.;
     const double width=blend(49.-8.*t,53.,hang);
     const double inward=(1.-t)*(1.-t)*std::clamp(sign*(wrist.x-elbow.x)/z,58.,108.)+
                         (1.-hang)*16.*span(t,0.,.28,.63,1.);
     const double loose=110*ease(.58,.98,t)-9.+(22.-21.*turned)*ease(.4,.0,t);
     Pt low=wrist+Pt{-sign*inward,-173.*(1.-t)+11.}*z;
     Pt high=top+Pt{-sign*loose,-9.+(169.+42.*lift)*t-12.*turned*ease(.43,0.,t)}*z+lag*(.50*t);
     // Pull the loose section in behind the wrap as the elbow rises.
     const double give=std::clamp(-5.-outside(high),0.,32.);
     const double show=span(t,.0,.18,.48,.79)*ease(.06,.77,lift);
     high.x-=sign*(32.+21.*t-give*show*.17)*z;
     const Pt center=lerp(low,high,hang);
     // The inside half continues behind the plaid, even at the widest
     // sweep. Keep the visible outside contour and its folds unchanged.
     const double overlap=std::clamp(outside(center)+27.-width*.48,0.,50.);
     Pt p=center+Pt{-sign*(width*u+overlap*ease(-.20,.58,u)),0}*z;
     if(spread>0.){
       const Pt sleeve=lerp(elbow,wrist,t)+normal*(-sign*u*(62.-6.*t)*z);
       p=lerp(p,sleeve,follow);
     }
     place(v,p);
     v.shade=shade(p);
     if(spread>0.){
       const Pt corner=edgeOfFold[0];
       const double exposed=sign*(p.x-corner.x)/z;
       v.shade=blend(v.shade,.08+.46*ease(34.,-4.,exposed),spread);
     }
   }
   const auto& rib=r.shapes[56+i];
   const Pt bend=Stage::anchor(r,39+i,8*11+5);
   const Pt heelward=Stage::anchor(r,56+i,3)-wrist;
   const Pt axis=(elbow-wrist)*(1./std::max(1.,norm(elbow-wrist)));
   const Pt across{axis.y,-axis.x};
   for(int k=0;k<rib.n;k++){
     auto& v=r.stream[ribStart[i]+k];
     const auto& orig=r.stream[rib.firstVertex+k];
     // Roll the rib up the arm, then tuck it under the plaid at the
     // very same row where the forearm disappears into the fold.
     const double width=8.4+4.1*slip,depth=8.6;
     const Pt rolled=bend+(across*(-sign*width*(k%7-3))+axis*(depth*(k/7-2)-2.))*z;
     // Cover the cut at the heel of the open palm. Keep the centre row
     // on the wrist so a rolling hand doesn't pull the band off-axis.
     const Pt atRest=screen(orig)+heelward*((i?.25:.42)*(1.-spread)*std::max(0,2-k/7));
     const Pt p=lerp(atRest,rolled,ease(.00,.12,slip));
     place(v,p);
     v.alpha=orig.alpha*(1.-tuck);
     v.shade=.46*shade(p)+.32*(1.-ease(.06,.50,slip))*ease(-12.,10.,heel(k/7));
   }
 }

 // Follow the painted diagonal, including the curve around the back
 // of the hand. Keep the dark edge sewn to the returned hem even as
 // the projecting arm shortens and the checks turn edge-on.
 struct Selvage {
   Pt path[rimRows];
   double at(double y)const{
     int k=0;
     while(k<rimRows-2&&path[k+1].y<y)++k;
     const Pt a=path[k],b=path[k+1];
     return blend(a.x,b.x,std::clamp((y-a.y)/std::max(.01,b.y-a.y),0.,1.));
   }
 };
 Selvage binding(Rig& r,Pt end,double z,double weight,double roll){
   Selvage line;
   // Both cubics in cape-art are in the coordinate system of the
   // original illustration. Read them after the arm solver.
   auto point=[&](double t){
     if(t<.5){
       const double p=2.*t;
       return foldPoint(r,0,242.+p*(54.+p*(12.-3.*p)),881.+p*(-6.+p*(72.-21.*p)));
     }
     const double p=2.*t-1.;
     return foldPoint(r,0,305.+p*(90.+p*(9.-21.*p)),926.+p*(108.+p*(42.-27.*p)));
   };
   const Pt a=point(0.),b=point(1.);
   for(int j=0;j<rimRows;j++){
     const double t=double(j)/(rimRows-1);
     const double u=.36*t+.64*t*t;
     const Pt raw=point(t);
     const Pt soft=lerp(a,b,u)-Pt{4.*z*u*(1.-u)*18.,0.};
     line.path[j]=lerp(raw,soft,.26*roll)+(end-b)*ease(.51,1.,t);
     line.path[j].y=blend(line.path[j].y,blend(a.y,end.y,t),.19);
   }
   for(int j=0;j<rimRows;j++){
     const double t=double(j)/(rimRows-1);
     const Pt p=line.path[j];
     const double width=(1.02-.21*roll)*(.47+.53*std::sin(t*3.14159265));
     for(int k=0;k<rimCols;k++){
       auto& v=r.stream[rimStart+j*rimCols+k];
       const double x=8.*k-18.;
       place(v,p+Pt{(x-2.)*width*z,0.});
       v.alpha=weight*ease(-.03,.12,t);
       v.shade=.29*ease(.35,.0,t)+.12*ease(.77,1.,t);
     }
   }
   return line;
 }

 // The first hem has its own length to the moving support. Keep the
 // following pleats on the torso while the outer one folds back.
 void sidePleat(Rig& r,double z,double release,double turn,Pt lag,Pt bend,Pt corner,double rise,
                double dt,bool folding,double slide){
   const bool raised=release>.035;
   const auto& blouse=r.shapes[2];
   // Edge of the second panel in the front portrait, rows 6..25.
   constexpr double seam[]={388,397,411,424,425,424,420,416,412,407,402,397,392,387,381,377,373,374,374,326};
   // The skirt fans sideways when seated. Keep an overlap under
   // the inside edge of the rising fold as the next panel shortens.
   const double hanging=raised?(shoulder::onCape(r,390.,1050.).y-shoulder::onCape(r,390.,900.).y)/z:150.;
   const double overlap=ease(111.,51.,hanging);
   for(int row=5;row<=26;row++)for(int col=0;col<=9;col++){
     auto& v=r.stream[blouse.firstVertex+row*23+col];
     // evaluate() keeps the signed edge from the previous frame.
     // Restore the uncut body on release, including a cancelled reach.
     if(!raised)v.edge=1.;
     else if(row==5||row==26)v.edge=380.;
     else{
       const double join=std::min(seam[row-6],369.);
       const double keep=overlap*span(row,10.,14.,18.,21.);
       v.edge=194.+652.*col/22.-blend(seam[row-6],join,keep)+1.8;
     }
   }
   if(!raised){
     for(int k=skirtStart;k<plaidStart+pleatRows*pleatCols;k++)r.stream[k].alpha=0;
     for(int k=0;k<rimRows*rimCols;k++)r.stream[rimStart+k].alpha=0;
     swing[0].turnover={};
     fringe={};
     return;
   }
   auto art=[&](double x,double y){return shoulder::onCape(r,x,y);};
   const double pull=ease(.055,.52,release);
   const double lift=folding?pull*(std::clamp(rise,0.,187.)-.33*lag.y):rise;
   // Torque at the wrist reaches the lower corner later. Retain this
   // angular displacement when the wrist reverses direction.
   const Pt target{folding?(.40+.60*slide)*turn:turn,(corner.x-art(383,1049).x)/z};
   const Pt settled=target+swing[0].turnover.lag(target,dt,208.,24.);
   const double open=pull*std::clamp(settled.x,0.,1.);
   const double sway=pull*std::clamp(.30*settled.y,-23.,8.);
   const double twist=pull*std::tanh((target.y-settled.y)/36.);
   const double loosen=ease(.14,.56,release);
   for(int j=0;j<skirtRows;j++)for(int i=0;i<skirtCols;i++){
     auto& v=r.stream[skirtStart+j*skirtCols+i];
     const double x=316.+24.*i,y=987.+23.*j;
     place(v,art(x,y));
     v.alpha=ease(1217.,1190.,y);
     v.shade=.34*ease(65.,0.,y-1160.+lift*.8);
   }
   // Outer edge of the bunched facing in the original illustration.
   constexpr double outline[]={372,363,350,337,331,325,319,314,309,303,299,300,299,298,295,291,
                               295,300,301,299,295,290,286,284,285,288,289};
   for(int j=0;j<pleatRows;j++)for(int i=0;i<pleatCols;i++){
     auto& plain=r.stream[plainStart+j*pleatCols+i];
     // The top twelve rows use the compressed shoulder slot in cape-art.
     const double x=260.+10.*i,y=j<12?630.+22.5*j:720.+15.*j;
     const double across=std::clamp((x-292.)/91.,0.,1.);
     const double down=std::clamp((y-740.)/323.,0.,1.);
     const double load=lift*(1.-.31*across-.28*across*(1.-across));
     const double dx=blend(-9.*open+.24*pull*lag.x+.77*sway,.17*lift+11.*pull,across);
     const double bow=4.*across*(1.-across)*pull;
     const double dip=bow*7.-across*5.*open+(across-.45)*22.*twist;
     const Pt pos=art(x,y)+Pt{dx*down,(dip-load)*down}*z;
     place(plain,pos);
     plain.alpha=1.;
     // Only the binding is part of this surface. The material seam
     // is fixed, independent of the arm angle or the side in view.
     plain.edge=1112.-.47*(x-290.)-y;
   }
   // Find the join on the actual moving hem, just above the tassel
   // roots. The material cannot hang a second loose point above them.
   auto plainAt=[&](int j,int i){return screen(r.stream[plainStart+j*pleatCols+i]);};
   auto onBorder=[&](int i){
     const double row=(1103.-.46*(260.+10.*i-290.)-720.)/15.;
     return lerp(plainAt(int(row),i),plainAt(int(row)+1,i),row-int(row));
   };
   // Anchor each bunch to the deformed hem in material coordinates.
   // Integrate in the torso frame so a hop or camera zoom cannot
   // stretch the fringe. The free tips trail the roots on both arcs.
   const Pt hip=art(383.,1049.);
   // Root columns, lengths and lean of the bunched fringe in the
   // front portrait. The innermost two start behind the next pleat.
   constexpr double curled[]={3.95,5.27,6.28,7.66,9.17,10.39,11.38,12.32,13.18};
   constexpr double drop[]={77.,78.,78.,80.,81.,80.,79.,77.,78.};
   constexpr double lean[]={-.062,-.025,-.016,-.017,.014,.014,-.02,-.03,-.03};
   double prior=0.;
   for(int i=0;i<fringeCount;i++){
     // Allow half a knot inside the border, even at full extension.
     const double col=blend(curled[i],3.78+i*.935,loosen);
     const Pt root=lerp(onBorder(int(col)),onBorder(int(col)+1),col-int(col))+Pt{0.,6.*z};
     const double stiffness=143.+3.*i+12.*std::sin(2.7*i);
     const Pt offset=fringe[i].lag((root-hip)*(1./z),dt,stiffness,15.);
     double angle=.26*std::tanh((offset.x+(folding?.04:-.28)*offset.y)/15.)*loosen;
     if(i)angle=std::clamp(angle,prior-.064,prior+.064);
     prior=angle;
     for(int j=0;j<tuftRows;j++)for(int k=0;k<tuftCols;k++){
       auto& v=r.stream[tuftStart+(i*tuftRows+j)*tuftCols+k];
       const double h=(37.*j-18.)/2.5;
       const double a=blend(lean[i],angle,loosen)*(.42+.58*ease(0.,74.,h));
       const double breadth=11.95+loosen*(1.5-.90*ease(11.,64.,h));
       const double len=h*blend(drop[i]/72.,1.00+.026*std::sin(1.8*i),loosen);
       place(v,root+Pt{(k-1)*breadth+std::sin(a)*len,std::cos(a)*len}*z);
       v.alpha=1.;
       v.shade=.034+.18*ease(24.,0.,h);
     }
   }
   Pt end=onBorder(3);
   for(int i=4;i<=11;i++){
     const Pt next=onBorder(i);
     if(next.x>=corner.x){
       end=lerp(end,next,std::clamp((corner.x-end.x)/std::max(.1,next.x-end.x),0.,1.));
       break;
     }
     end=next;
   }
   const double roll=folding?ease(.13,.65,release):pull*turn;
   const auto edge=binding(r,end,z,roll,open);
   // Keep the edge under tension between the covered upper arm and
   // the first tassel. Work in projected height so a compressed part
   // of the cloth cannot kink when the hand turns toward the camera.
   const Pt top=lerp(plainAt(5,6),plainAt(5,7),.5),bottom=plainAt(26,3);
   auto hang=[&](double y){
     const double t=std::clamp((y-top.y)/std::max(z,bottom.y-top.y),0.,1.);
     return blend(top.x,bottom.x,t+.64*t*(1.-t))-4.*z*t*(1.-t);
   };
   // Project the checks along each row of the plain ground. The
   // material columns turn into the binding, narrowing as they roll.
   // No moving opacity threshold passes across the weave.
   for(int j=0;j<pleatRows;j++){
     const double x0=outline[std::min(j,26)];
     const int col=int((x0-260.)*.1);
     const Pt outer=lerp(plainAt(j,col),plainAt(j,col+1),(x0-260.)*.1-col);
     const double width=std::max(1.,(plainAt(j,16).x-outer.x)/z);
     const double straighten=pull*ease(4.,8.,j);
     const double freeEdge=blend(outer.x,hang(outer.y),straighten);
     const double along=(outer.y-bend.y)/z;
     const double load=(folding?ease(.02,.34,release):open)*ease(-34.,41.,along);
     const double tuck=std::clamp(std::max(load*((edge.at(outer.y)-outer.x)/z+3.),
                                 (freeEdge-outer.x)/z+straighten*4.)/width,0.,.82);
     for(int i=0;i<pleatCols;i++){
       auto& plain=r.stream[plainStart+j*pleatCols+i];
       auto& plaid=r.stream[plaidStart+j*pleatCols+i];
       const double x=260.+10.*i;
       // Both the ink line and its narrow highlight use the same
       // transverse distance. Blend back into the interior of the
       // atlas and keep samples within the transparent margin.
       if(j>=6){
         const Pt p=screen(plain);
         const double d=(p.x-blend(outer.x,hang(p.y),straighten))/z;
         const double u=blend(returnEdgeU+d,reverseSlot+10.*i,ease(12.,64.,d));
         plain.u=std::max(reverseSlot+4.,u)/shoulder::width;
       }
       const double across=std::clamp((x-x0)/(420.-x0),0.,1.);
       const double distance=(screen(plain).x-edge.at(screen(plain).y))/z;
       const double offset=tuck*(16.-std::max(double(i),(x0-260.)*.1));
       const double u=i+std::max(0.,offset);
       const int k=std::min(int(u),pleatCols-2);
       place(plaid,lerp(plainAt(j,k),plainAt(j,k+1),u-k));
       plaid.alpha=1.;
       const double light=load*ease(1101.,1053.,j*15.+720.);
       plain.shade=light*(.64*ease(27.,0.,std::abs(distance))+.25*ease(154.,1.,along));
       plaid.shade=.60*tuck*ease(.55,.0,across);
     }
   }
 }

 // Screen right has a narrow return above the painted
 // fringe. Walk its two contours on the original front illustration.
 // The long lapel next to the belt stays face out.
 static Pt shortMaterial(double u,double t){
   const double y=762.+t*(327.-21.*u);
   // Inner crease and outside ink at ten-pixel intervals.
   constexpr double inner[]={689,687,685,683,681,679,677,676,675,674,673,672,671,670,670,669,669,669,
                             669,670,672,674,676,678,681,684,688,691,694,697,701,704,707,710};
   constexpr double outline[]={702,705,708,711,713,715,717,719,720,721,721,721,721,722,721,721,720,718,
                               715,714,715,717,719,721,724,728,731,735,739,742,745,743,743,743};
   const double v=(y-762.)*.1;
   return {blend(LeftSleeve::contour(inner,v)+.45,LeftSleeve::contour(outline,v),u),y};
 }

 void shortPleat(Rig& r,double amount,double onBiceps,double z,bool wiping){
   // Compress the outer checks into the crease. Keep their texture
   // coordinates fixed so the weave travels with the turning edge.
   if(amount<=.04){
     if(!turning)return;
     turning=false;
     for(int k=shortPlain;k<shortTrim+shortRows*trimCols;k++)r.stream[k].alpha=0;
     return;
   }
   turning=true;
   // Open the lining first at the two material points on the upper
   // fold. The spring still drives the hem, including the return trip.
   const Pt top=onBiceps?foldPoint(r,1,772.,868.):Pt{};
   const Pt inner=onBiceps?foldPoint(r,1,700.,904.):Pt{};
   for(int j=0;j<shortRows;j++){
     const double t=double(j)/(shortRows-1);
     // Turn the upper rows first. Interpolate the rolled distance
     // itself so the border rounds the fold before the hem catches up.
     const double lead=onBiceps*ease(.89,.196,t);
     const double roll=.93*blend(ease(.04+.18*t,.85+.14*t,amount),1.,lead)*std::max(onBiceps,ease(0.,.32,t));
     const double drop=onBiceps*(1.-ease(.47,.92,t))*ease(.0,.13,roll);
     const double reveal=wiping?ease(.08,.31,roll):0.;
     const double tuck=onBiceps*span(t,.23,.42,.69,.96)*ease(.11,.56,roll);
     auto hanging=[&](Pt point,double u){
       const Pt natural=shoulder::onCape(r,point.x,point.y);
       if(!drop)return natural;
       const Pt seat=lerp(inner,top,u),bottom=shortMaterial(u,1.);
       const Pt hem=shoulder::onCape(r,bottom.x,bottom.y);
       const double flare=(28.*u-16.)*span(t,.0,.32,.47,.82);
       return lerp(natural,lerp(seat,hem,t)+Pt{flare*z,0.},drop);
     };
     double overlap=0.;
     if(tuck){
       // Follow the underlying crease without inheriting the kink
       // painted into the standing pose. Hide its ink under the trim.
       auto seam=[&](double v){
         const Pt p=shortMaterial(0.,std::clamp(v,0.,1.));
         return shoulder::onCape(r,p.x,p.y).x;
       };
       const double soft=.25*(seam(t-.105)+seam(t-.04)+seam(t+.04)+seam(t+.105));
       const double gap=hanging(shortMaterial(0.,t),0.).x-soft+4.5*z;
       overlap=.5*tuck*(gap+std::hypot(gap,8.*z));
     }
     for(int k=0;k<shortCols;k++){
       const int q=j*shortCols+k;
       auto& inside=r.stream[shortPlain+q];
       auto& face=r.stream[shortPlaid+q];
       const double u=double(k)/(shortCols-1),folded=u*(1.-roll);
       const Pt p=shortMaterial(u,t);
       place(inside,hanging(p,u)-Pt{overlap*(1.-u),0.});
       place(face,hanging(shortMaterial(folded,t),folded)-Pt{overlap*(1.-folded),0.});
       // Use the existing plain reverse, mirrored across the body.
       // Its woven bottom binding ends at the roots on the portrait.
       // At full turn include the two inked texels at the outer edge.
       const double x=blend(374.,292.-2.*reveal,u);
       const double y=blend(796.,1109.-.46*(x-290.),t);
       inside.u=(reverseSlot+x-260.)/shoulder::width;
       inside.v=(2056.+(y<900.?(y-630.)/1.5:y-720.))/shoulder::height;
       face.u=(p.x-186.)/shoulder::width;
       face.v=(p.y-472.)/shoulder::height;
       // Keep an antialiased outline. When the visible checks are
       // thinner than the binding, they tuck under the lapel.
       inside.alpha=face.alpha=ease(.00,.025,roll);
       inside.edge=std::min(4.,std::min(u,1.-u)*42.-.7);
       if(u>.5)inside.edge=blend(inside.edge,std::min(6.,(1.-u)*85.),reveal);
       const double under=(1.-roll)*u*44.-5.2*ease(.48,.88,roll);
       face.edge=std::min({3.,under,(1.-u)*(1.-roll)*46.-.7});
       const double crease=.66*ease(.21,.01,u)+.36*ease(.35,.06,t)+.18*span(u,.39,.62,.68,.96)*span(t,.12,.29,.33,.6);
       const double rim=.30*ease(.25,.01,u+roll-1.)+.22*ease(.62,.12,t)+.19*ease(.91,1.,u);
       inside.shade=std::min(1.,rim+onBiceps*crease);
       face.shade=(.46*ease(.45,1.,u)+.15*ease(.32,.0,u))*ease(.01,.25,roll);
     }
     // Carry the original dark binding and narrow woven highlight
     // from the turned corner down to the band above the tassels.
     auto* trim=r.stream.data()+shortTrim+j*trimCols;
     if(!wiping){
       for(int k=0;k<trimCols;k++)trim[k].alpha=0.;
       continue;
     }
     const auto* row=r.stream.data()+shortPlain+j*shortCols;
     const Pt start=screen(row[0]),across=screen(row[shortCols-1])-start;
     const double width=std::max(1.,norm(across)/z);
     const double taper=.68+.32*span(t,.08,.23,.81,1.);
     const double scale=std::min(.58,width/40.)*taper*blend(.33,1.,ease(.08,.56,roll));
     // Follow the moving check edge until it disappears under the
     // trim. From there the lining and trim share a single crease.
     const Pt rollEdge=screen(r.stream[shortPlaid+(j+1)*shortCols-1]);
     const Pt join=lerp(rollEdge,start,ease(.62,.93,roll));
     for(int k=0;k<trimCols;k++){
       auto& v=trim[k];
       const double x=k*12.-6.;
       place(v,join+across*(((x-2.)*scale)/width));
       v.alpha=reveal*ease(.04,.18,t)*ease(.998,.95,t);
       v.shade=.27*row[0].shade;
     }
   }
 }

 // The binding, white sleeve and front of the short fold share these
 // three points in the original drawing. The two edges form an open
 // corner, leaving the outside of the elbow free as the wrap slides.
 struct WaveEdge {
   Pt top{},corner{},inward{};
   double slope=0.;
   double below(Pt d)const{return d.x*inward.x+d.y*inward.y;}
   double exposed(Pt p,double z)const{
     const Pt d=(p-corner)*(1./z);
     // Extend the knit a few pixels under each opaque edge. The actual
     // plaid silhouette, including its outline, determines the overlap.
     const double above=std::min(7.-below(d),(p.x-top.x)/z-2.);
     const double outside=d.x+11.+slope*std::clamp(d.y,0.,108.);
     return std::max(above,outside);
   }
   Pt trace(double t,double h,double z)const{
     const double f=.5-.5*t*(1.+.6*(1.-t*t));
     return lerp(top,corner,f)+inward*((h-1.2+3.*f*(1.-f))*z);
   }
 };
 WaveEdge waveEdge(Rig& r,double z,double roll)const{
   const Pt a=foldPoint(r,1,724.,778.),b=foldPoint(r,1,784.,881.),c=foldPoint(r,1,678.,996.);
   const Pt along=(b-a)*(1./std::max(z,norm(b-a)));
   const WaveEdge edge{a,b,{-along.y,along.x},(b.x-c.x)/std::max(z,c.y-b.y)};
   // The upper panel needs the support even before the facing rolls.
   if(!roll)return edge;
   // Leave room for the woven strip, tapering the cut to zero at
   // the join with the brown border running down the hanging corner.
   for(int k=0;k<acrossFold*downFold;k++){
     auto& v=r.stream[overhand[1]+k];
     const Pt d=(screen(v)-b)*(1./z);
     const double width=8.*ease(3.,-9.,along.x*d.x+along.y*d.y);
     v.edge=blend(v.edge,edge.below(d)-width,roll);
   }
   return edge;
 }

 // Keep the knit, its shadow and the turned lining against the actual
 // border of the short end as the hand comes up to the glasses.
 void polishCuff(Rig& r,Pt wrist,Pt elbow,double z,double release,double onBiceps)const{
   const Pt corner=foldPoint(r,1,784.,881.);
   const Pt bone=elbow-shoulder::leftJoint(r);
   const Pt outward=Pt{bone.y,-bone.x}*(1./std::max(z,norm(bone)));
   const double height=(elbow.y-wrist.y)/z;
   const double open=ease(.08,.25,release);
   const double roll=ease(-84.,-62.,height)*open;
   // The upper knit stays behind the binding. Only the forearm
   // advances in front of the cloth once the pointed end is clear.
   const Pt edge[]={corner,foldPoint(r,1,768.,884.),foldPoint(r,1,749.,899.),
                    foldPoint(r,1,713.,943.),foldPoint(r,1,691.,975.),foldPoint(r,1,678.,996.)};
   constexpr int last=int(sizeof(edge)/sizeof(edge[0]))-1;
   const Pt line=edge[last]-corner;
   const Pt along=line*(1./std::max(z,norm(line)));
   const Pt normal{along.y,-along.x};
   auto arc=[&](Pt p){return along.x*p.x+along.y*p.y;};
   auto exposed=[&](Pt p){
     const double x=arc(p-corner);
     int j=0;
     while(j+1<last&&arc(edge[j+1]-corner)<x)++j;
     const Pt segment=edge[j+1]-edge[j];
     const Pt on=lerp(edge[j],edge[j+1],std::clamp(arc(p-edge[j])/std::max(z,arc(segment)),0.,1.));
     const Pt d=(p-on)*(1./z);
     return d.x*normal.x+d.y*normal.y;
   };
   for(int k=0;k<acrossFold*downFold;k++){
     auto& v=r.stream[overhand[1]+k];
     auto& back=r.stream[carried[1]+k];
     v.alpha=roll<1.?1.:0.;
     // Keep the upper checks and roll the edge into the existing
     // shoulder fold. Leave the diagonal binding opaque below it.
     const double y=612.+22.*(k/acrossFold);
     const double x=604.+20.*(k%acrossFold);
     const double seat=y-789.5-1.51*(x-724.)-55.*ease(733.,678.,x)+13.*span(x,682.,700.,705.,724.);
     back.edge=blend(1.,.65*seat,onBiceps);
     v.edge=roll>0.&&roll<1.?std::min(double(back.edge),4.-exposed(screen(v))):1.;
     const double across=span(y-.78*(x-710.),750.,782.,793.,832.);
     const double pressure=.69*ease(24.,0.,std::abs(seat))+.21*across;
     v.shade=back.shade=std::min(1.,v.shade+onBiceps*pressure);
     const int j=k-acrossFold*(downFold-backRows);
     if(j>=0)r.stream[underside[1]+j].alpha*=1.-onBiceps;
   }
   if(onBiceps){
     // The binding casts onto the upper sleeve. Below it the depth
     // order reverses, and the forearm casts onto the hanging return.
     auto shadow=[&](int start,int count,Pt a,Pt b,Pt offset,double strength,double blur,double radius){
       const Pt axis=(b-a)*(1./z);
       const double len2=std::max(1.,axis.x*axis.x+axis.y*axis.y);
       for(int k=start;k<start+count;k++){
         auto& v=r.stream[k];
         const Pt d=(screen(v)-a)*(1./z)-offset;
         const double t=std::clamp((axis.x*d.x+axis.y*d.y)/len2,0.,1.);
         const double gap=norm(d-axis*t);
         v.shade=std::min(1.,v.shade+onBiceps*strength*ease(blur,radius,gap));
       }
     };
     if(r.stream[left.arm].alpha)
       shadow(left.arm,(LeftSleeve::armCols+1)*(LeftSleeve::rows+1),
              foldPoint(r,1,682.,764.),foldPoint(r,1,746.,810.),{1.,4.},.66,17.,0.);
     shadow(carried[1],acrossFold*downFold,elbow,wrist,{3.,8.},.65,56.,25.);
     for(int k=0;k<acrossFold*downFold;k++)
       r.stream[overhand[1]+k].shade=r.stream[carried[1]+k].shade;
     if(turning)shadow(shortPlain,(2*shortCols+trimCols)*shortRows,elbow,wrist,{3.,8.},.65,56.,25.);
   }
   if(r.stream[left.arm].alpha)left.elbowKnit(r,elbow,z,exposed);
   const double bend=ease(-108.,-74.,height)*ease(.17,.50,release);
   const auto& sleeve=r.shapes[40];
   for(int k=0;k<sleeve.n;k++){
     auto& v=r.stream[sleeve.firstVertex+k];
     const Pt p=screen(v);
     const double gap=blend(exposed(p),47.,roll);
     v.edge=blend(v.edge,gap+5.*(1.-roll),open);
     v.shade=std::min(1.,v.shade+.45*open*ease(17.,0.,gap));
     // Soften the round forearm outline only within the upper sleeve.
     // Keep the outside of the elbow and the two painted creases.
     const double u=((k%11)-5)*14.,y=-18.+21.*(k/11);
     if(bend&&u<0.&&y>90.){
       const Pt d=(p-elbow)*(1./z);
       const double inward=d.x*outward.y-d.y*outward.x;
       const double side=d.x*outward.x+d.y*outward.y;
       const double tuck=bend*span(inward,7.,24.,41.,57.)*ease(26.,11.,std::abs(side))
                        *ease(-6.,-28.,u)*ease(90.,129.,y);
       if(tuck>0.)v.edge=std::min(double(v.edge),1.2-1.59*tuck);
     }
   }
   // Retire the standing cuff before it can trail the moving sleeve.
   for(int k=0;k<r.shapes[57].n;k++)r.stream[ribStart[1]+k].alpha*=ease(.092,.035,release);
 }

 // The waving elbow stays in the portrait plane. Undo the wrist's
 // perspective projection before measuring flexion, so reaching toward
 // the viewer doesn't pinch the cotton just because the arm looks short.
 struct ElbowFold {
   double bend,wrap,pinch;
   static ElbowFold wave(const Rig& r,Pt wrist,Pt elbow,double caught){
     const Pt upper=shoulder::leftJoint(r)-elbow;
     const Pt fore=wrist-elbow+HandView::eyeRay(wrist,1.)*r.depth[1].wrist;
     const double cosine=(upper.x*fore.x+upper.y*fore.y)/(std::max(1.,norm(upper))*Stage::forearmLength);
     const double bend=ease(-.27,.61,cosine);
     return {bend,bend*ease(.01,.76,caught),ease(.25,.64,cosine)};
   }
   // Work in the sleeve grid, across and then along the forearm.
   // Roll only the inside of the round end back under the plaid.
   // The elbow centre and the taut outer contour remain in place.
   Pt offset(double u,int row)const{
     const double inner=ease(0.,34.,u);
     const double centre=pinch*span(u,-29.,5.,9.,38.);
     // Rows 6 and 7 straddle the two painted folds (y=108 and 129
     // in forearm()). Gather the ribs between them as the hand rises.
     if(row==6)return Pt{-3.,4.}*(bend*inner)+Pt{-2.,4.5}*centre-Pt{0.,5.5}*(pinch*inner);
     if(row==7)return Pt{-4.,-1.}*(wrap*inner)+Pt{2.,-3.5}*centre+Pt{0.,4.*pinch-2.*bend}*inner;
     return Pt{-37.,-16.}*(wrap*inner*ease(6.,9.,row));
   }
   double shadow(double u)const{return (.10*bend+.22*pinch)*ease(-10.,19.,u);}
 };

 // The short end and the shoulder panel share a fold. Bury its
 // cropped upper corner only where the panel actually covers it.
 // Keep the binding and the free end opaque as they slide clear.
 void joinWrap(Rig& r,double z,double release,double caught)const{
   const double start=blend(696.,721.,ease(.36,.93,caught));
   for(int k=0;k<acrossFold*downFold;k++){
     const double x=604.+20.*(k%acrossFold),y=612.+22.*(k/acrossFold);
     auto& back=r.stream[carried[1]+k];
     auto& front=r.stream[overhand[1]+k];
     const Pt p=screen(back);
     const double inside=(left.outsideX(p.y)-p.x)/z;
     const double merge=ease(.23,.48,release)*ease(-1.,12.,inside)*
                        ease(start+31.,start,x+.1*(y-740.))*ease(880.,805.,y);
     if(merge>0.){
       back.edge=std::min(double(back.edge),1.-2.*merge);
       front.edge=std::min(double(front.edge),1.-3.*merge);
     }
   }
 }

 // Match the point of the diagonal binding to the crease directly
 // beneath it. The lower fold swings later than the elbow, so sample
 // its deformed edge at the height of the point on this frame.
 void joinShortEnd(Rig& r,double z,double load)const{
   const Pt tip=foldPoint(r,1,678.,996.);
   const Vertex* row=r.stream.data()+shortPlain;
   for(int j=1;j<shortRows-1&&screen(row[shortCols]).y<tip.y;j++)row+=shortCols;
   const Pt a=screen(row[0]),b=screen(row[shortCols]);
   const double t=std::clamp((tip.y-a.y)/std::max(.1*z,b.y-a.y),0.,1.);
   const double shift=(blend(a.x,b.x,t)+.7*z-tip.x)*load;
   // Let the last handspan of fabric follow the hem. Fade its pull
   // quadratically to keep the fold over the sleeve stationary.
   for(int k=0;k<acrossFold*downFold;k++){
     auto& v=r.stream[carried[1]+k];
     const Pt p=screen(v);
     const double h=std::clamp(1.+(p.y-tip.y)/(123.*z),0.,1.1);
     place(v,p+Pt{shift*h*h,0.});
     r.stream[overhand[1]+k].x=v.x;
     const int j=k-acrossFold*(downFold-backRows);
     if(j>=0)r.stream[underside[1]+j].x=v.x;
   }
 }

 // Material-space height at the base of the short, painted binding.
 static double shortHem(double x){return 1132.-.50*(x-620.);}

 // Sitting and bending change the projected height of the skirt. The
 // short painted tassels share its mesh, but still hang at full length.
 // Redistribute the compression above and below each strip, keeping
 // the middle of the fringe in place. Use a single gradient per column.
 static void hangFringe(Rig& r,double z,int side){
   const auto& blouse=r.shapes[2];
   for(int col=0;col<23;col++){
     const double x=std::clamp(194.+652.*col/22.,290.,759.);
     if(side?x<590.:x>540.)continue;
     const double hem=x<450.?1108.-.45*(x-293.)+22.*ease(370.,396.,x):
                      x<540.?1023.+.24*(x-450.):shortHem(x);
     auto at=[&](double y){
       const double row=(y-480.)*35./998.;
       const int k=blouse.firstVertex+int(row)*23+col;
       return lerp(screen(r.stream[k]),screen(r.stream[k+23]),row-int(row));
     };
     const Pt strand=at(hem+69.)-at(hem);
     const Pt fix=Pt{-.78*strand.x,69.*z-strand.y}*(1./69.);
     for(int row=13;row<=33;row++){
       const double h=480.+998.*row/35.-hem-34.5;
       const double distance=std::clamp(h,-51.,51.)*std::clamp((267.-std::abs(h))/216.,0.,1.);
       auto& v=r.stream[blouse.firstVertex+row*23+col];
       place(v,screen(v)+fix*distance);
     }
   }
 }

 void pose(Rig& r,const SceneFrame& s,double dt=1./60){
   for(int i:{0,1}){
     const double sign=i?1.:-1.,z=s.zoom;
     const double intent=Clavicle::beforeHands(s.id)&&(!i||!oneHand(s.id))?s.contact:0.;
     const double weightOnArm=std::max(r.fold[i],intent);
     const double active=ease(0,.11,weightOnArm);
     const auto& sleeve=r.shapes[39+i];

     const Pt wrist=Stage::anchor(r,56+i,17),elbow=Stage::anchor(r,37+i,126);
     const Pt down=elbow-wrist;
     const double length=std::hypot(down.x,down.y);
     const Pt axis=down*(1./std::max(1.,length));
     const Pt across{axis.y, -axis.x};
     const HandView view=(!i||!oneHand(s.id))?HandView::from(s,down,r.depth[i]):HandView{};
     const bool polishing=s.id==Scene::Polish;
     const bool wiping=i&&polishing;
     const bool projected=s.id==Scene::Book||polishing;
     // The wiping cuff points at the viewer before the fingers reach
     // the glasses. Release the extra projection at the fitted grip.
     const double turnOut=wiping?span(down.y/z,-116.,-57.,42.,128.)*ease(.13,.34,r.fold[1])
                                   *ease(.82,.46,s.contact):0.;
     const auto depth=projected?Stage::propDepth(s,wrist,elbow,.61*turnOut):Rig::ArmDepth{};
     const double pitch=projected?depth.forearm/Stage::forearmLength*std::max(ease(.30,.82,s.contact),turnOut):0.;
     const double middleScale=HandView::nearScale(depth.wrist*(1.-66./150.));
     const double frontal=std::sin(view.tilt);
     // The near rim bows toward the hand. Recess the underlayer
     // of the knit so it can't poke through either side of the rim.
     const double cuffTurn=view.portrait?frontal*frontal:0.;
     const Pt travel=(wrist-body(r,rest[i].wrist))*(1./z);
     // In a jump the hands move outwards without curling. Measure
     // that motion in the torso frame so the window's vertical travel
     // and normal breathing cannot start a wrist turn.
     const double spread=!s.visible()&&!weightOnArm?ease(27.,96.,sign*travel.x):0.;
     if(!active&&!spread)swing[i]={};
     const double liftArm=std::clamp((norm(travel)-8.)/182.,0.,1.);
     const double roll=std::clamp((axis.y+.86)/.83,0.,1.);
     const bool folding=!i&&oneHand(s.id);
     const double rise=std::clamp((-travel.y-5.)/183.,0.,1.);
     const bool raisedArm=view.portrait&&!folding;
     // A scene may reuse the cup pose to solve a different prop. Keep
     // its own cuff whenever the daily cup grip is absent.
     const double cup=!s.visible()&&r.stream[r.shapes[48+i].firstVertex].alpha?
          Stage::cupReach(r.fold[i]):0.;
     const bool sliding=folding||raisedArm;
     const double travelLift=raisedArm?std::max(rise,.78*liftArm):rise;
     // A hand reaching forward over a table may barely rise. Once the
     // grip takes the load, carry the plaid back even on that low reach.
     const double reachGrip=std::min(ease(.05,.26,r.fold[i]),s.contact);
     const double extend=std::max(.92*reachGrip,1.-(1.-liftArm)*(1.-roll*roll));
     // Lowering the wrist below the resting hand (lighting the fuse)
     // leaves the load on the wrist, with just the ribbing showing.
     const bool onDesk=s.id==Scene::Game;
     const double lowHand=onDesk?0.:ease(-.72,-.93,axis.y)*ease(-12.,20.,travel.y)
                                    *ease(46.,23.,std::abs(travel.x));
     // While lighting the fuse the hand sweeps across the body below
     // the elbow. Crossing the resting horizontal position cannot lift
     // the entire plaid. Let a short section of knit follow the wrist.
     const bool lighting=!i&&s.id==Scene::Fireworks&&s.t<show::launch;
     const double loadLimit=.29+.081*reachGrip;
     const double release=(sliding?travelLift:lighting?std::min(extend,loadLimit):
                           blend(extend,std::min(extend,.30),lowHand))*active;
     const bool reaching=!sliding&&release>1e-6;
     const bool extended=sliding||reaching;
     const double freeArm=reaching?ease(.17,.85,release):0.;
     const double slip=release*release*(3-2*release);
     const Pt seam=Stage::socket(r,i);
     // Both heights are measured from the wrist at rest in the torso frame.
     const double raised=(wrist.y-elbow.y)/z-travel.y;
     // Support is on the upper arm before the heavier tail has
     // finished sliding. The wrist moves freely across both lenses.
     const double slideToJoint=(sliding||wiping)&&active?swing[i].slideToElbow(down.y/z,dt):0.;
     const double seated=wiping?slideToJoint*ease(-105.,-12.,down.y/z):0.;
     const double onBiceps=wiping?ease(-99.,-22.,down.y/z)*ease(.20,.34,r.fold[1]):0.;
     const double hipPull=seated?.88*seated*std::clamp((elbow.x-shoulder::onCape(r,669.,900.).x)/z-42.,-40.,0.):0.;
     const Pt elbowDelta=seated?(elbow-body(r,rest[i].cloth[126]))*(1./z):Pt{};
     const auto fall=(active||spread)&&!folding?swing[i].followHem(travel,raised,sign,
                     release+.24*spread,weightOnArm+spread,dt,elbowDelta,seated):Swing::Fall{};

     // First carry the shawl on the lower forearm. The elbow only
     // catches it once the wrist is higher and the fabric has slid.
     const double travelOnArm=sliding&&active?slideToJoint:1.;
     const double fraction=blend(.35,1.,travelOnArm);
     const double up=ease(-.45,.82,axis.y)*slip;
     // The wrist carries the cloth up first. Only the component of
     // gravity down the actual forearm can slide it into the elbow.
     const bool shortEnd=raisedArm&&i==1;
     const bool waving=shortEnd&&!s.visible();
     const double supportWeight=shortEnd?ease(-.66,.66,axis.y)*ease(.10,.53,release):0.;
     // The front edge leaves the crease as the forearm levels on
     // the way down. A screen angle alone flips too fast end-on.
     const double slopeWeight=ease(-28.,s.id==Scene::Echo?108.:149.,down.y/z);
     const double slipToJoint=std::min(1.,swing[i].slide/.93);
     const double rollIn=waving?.25*ease(.21,.88,supportWeight):0.;
     const double caught=supportWeight*slopeWeight*blend(slipToJoint,1.,rollIn);
     const double slide=shortEnd?supportWeight*(.42+.58*slopeWeight*ease(.0,.65,swing[i].slide)):
                              ease(-.88,.79,axis.y+.13*travelOnArm)*(.55+.45*release);
     const double emerge=raisedArm?slide:ease(-.31,.77,axis.y)*slip;
     // The elbow turns the outer fold. The binding follows later,
     // and retraces the same path as the hand lowers.
     double showBack=0.;
     if(i&&active){
       const double flip=ease(0.,45.,fall.lift)*(.20+.80*std::max(emerge,seated));
       const Pt trail=swing[i].turnover.lag({flip,0.},dt,212.,24.);
       showBack=std::clamp(flip+trail.x,0.,1.)*ease(0.,.26,weightOnArm);
     }
     const double exposed=raisedArm?blend(6.,length/z,slide):
                          blend(5.,std::max(6.,length/z-8.)*fraction,slip)+up*6.;
     const double seat=blend(.84*exposed,exposed+1,emerge);
     // The fold rides on the outside of the knit. Its projected contact
     // can be farther back than the centre line when viewed end on.
     const double rimDepth=view.cuffScale()*view.nearWall(0.,16.)+2.;
     const double cuff=raisedArm?blend(blend(12.,rimDepth,view.aperture),length/z+(shortEnd?-17.:1.),slide):
                         blend(seat,std::max(seat,rimDepth),ease(.03,.76,view.aperture));
     const double insideBend=folding?slip*ease(-.16,.88,axis.y)*travelOnArm:0.;
     const double armEnd=extended?std::max(1.,length/z-1.):cuff;
     const double beyond=raisedArm?.62:folding?.84:reaching?.73:.32+.64*slip;
     const double rim=blend(.24,1.,slip);
     // Keep the cotton fixed to both joints during a curl. Measure the
     // visible strip and its shadow from the very same curved plaid edge.
     const double edgeAngle=blend(.29,-.35,ease(-.85,.74,axis.y));
     const double liftAngle=shortEnd?blend(-.18,.58*std::asin(std::clamp(axis.x,-1.,1.)),ease(-.35,.72,axis.y)):0.;
     const double tilt=reaching?sign*blend(-.28,.53,ease(-.67,.75,axis.y)):
                       shortEnd?blend(liftAngle,1.54,ease(.06,1.,caught)):
                       raisedArm?-sign*blend(.18,-.42,emerge):blend(edgeAngle,-1.57,insideBend);
     const double c=std::cos(tilt),sn=std::sin(tilt),offset=41.*insideBend+blend(21.,36.,ease(-.5,.18,axis.x))*caught;
     const Pt tangent=across*c+axis*sn;
     const Pt inward=axis*c-across*sn;
     const double crossAt=reaching?blend(cuff,armEnd+42.,ease(.24,.81,release)):cuff;
     const Pt ridge=wrist+(axis*crossAt+inward*offset)*z;
     const double curl=blend(.0025+.004*ease(.75,.1,std::abs(axis.y)),-.009,view.aperture);
     const double crook=view.portrait?span(insideBend,.03,.19,.43,.75):0.;
     auto curve=[&](double side){
       const double outer=std::clamp(-side-7.,0.,40.);
       return curl*std::min(side*side,32.*32.)-.012*crook*outer*outer;
     };
     const Pt opening=wrist+axis*(exposed*.92*z);
     const Pt lag=active?swing[i].follow((opening-seam)*(1./z),ease(-.98,.0,axis.y),dt):Pt{};
     const double settle=slip*ease(-1.,.15,axis.y);
     const double gathered=std::clamp((seam.y+z*173.-opening.y)/(z*150.),0.,1.)*slip;
     const double load=.63*slip+.37*settle;
     const double gather=folding?emerge*travelOnArm:reaching?.54*freeArm:.74*supportWeight;
     lay(r,i,z,travel,release,lag,wrist,elbow,slip,axis,raisedArm?cuff:seat,dt,folding,gather,
         insideBend,{ridge,tangent,inward,supportWeight,caught,waving,freeArm,fall.lift,spread,wiping,seated,onBiceps});
     if(onDesk){
       // The loose underside drops behind the tabletop as the hand
       // comes forward. The checks continue on the carried panel.
       const double behindDesk=ease(.035,.23,release);
       for(int k=0;k<acrossFold*backRows;k++)r.stream[underside[i]+k].alpha*=1.-behindDesk;
     }
     const double rollEdge=waving?ease(.005,.08,caught):0.;
     const WaveEdge wave=shortEnd?waveEdge(r,z,rollEdge):WaveEdge{};
     const ElbowFold crease=waving?ElbowFold::wave(r,wrist,elbow,caught):ElbowFold{};
     const double clear=shortEnd?ease(.22,.63,caught):raisedArm?ease(.28,1.,emerge):0.;
     const double wristBend=Stage::gripBend(r,s,i);
     // Fit both pieces of knit to the same hand. A foreshortened
     // forearm retains its width even when the elbow lines up with
     // the wrist. Leave the unraised side and the idle drape alone.
     const bool phone=s.id==Scene::Scroll||s.id==Scene::Reply;
     const double fit=phone?ease(.05,.40,s.contact):std::max(ease(.0,.22,r.fold[i]),spread);
     const double girth=blend(1.,HandView::sleeveWidth,fit);
     for(int k=0;k<sleeve.n;k++){
       auto& v=r.stream[sleeve.firstVertex+k];
       const double u=((k%11)-5)*14.,y=-18+21*(k/11);
       // Project the cotton from the elbow to the nearer cuff. Each
       // row shares the same depth for its width and rib spacing.
       const double perspective=projected?HandView::nearScale(depth.wrist*std::clamp(1.-y/150.,0.,1.)):1.;
       const double d=y<0?y*(1.-.75*cuffTurn):y<=150?y*armEnd/150*perspective:armEnd+(y-150)*beyond;
       // Active arms use the rounded, rotated profile. The standing
       // portrait still uses its original, cropped sleeve slot.
       v.u=(extended?1210.+2.*y:1556.+2.*u)/shoulder::width;
       v.v=(extended?2688.-1.7*u:2116.+2.*y)/shoulder::height;
       // Pinch the wrist end only. The returning elbow still needs
       // its full width where it catches the hanging cloth.
       const double tuck=raisedArm?.21*view.aperture:
                          view.aperture*ease(.66,.12,insideBend)*(1.-travelOnArm*ease(106.,150.,y));
       const double width=(.89+(-.25+.33*rim)*ease(12,154,y))*view.knitScale(ease(162.,4.,y))*(1.-.21*tuck);
       const double arc=6.*frontal*ease(0.,29.,std::abs(u))*ease(36.,150.,y)
                       +9.*cuffTurn*ease(0.,29.,std::abs(u))*ease(91.,20.,y);
       // A projected short arm folds into the ribbing before the
       // outside of the elbow clears the shawl.
       const double pinch=reaching?.13*span(release,.13,.30,.45,.66)*ease(119.,40.,y):0.;
       // Keep the hand opening and the fitted mid-sleeve width.
       // Let the remaining cotton recede towards the supported elbow.
       const double taper=projected?blend(1.,perspective/middleScale,ease(2.,66.,y))*
                                    (1.-.08*pitch*ease(66.,168.,y)):1.;
       const double lateral=(i?-1.:1.)*u*width*(1.-pinch)*girth*taper*(1.+.08*turnOut*ease(91.,2.,y));
       const double side=lateral*c+(d+arc-crossAt)*sn;
       const double gap=(crossAt-d-arc)*c+lateral*sn+offset+curve(side);
       // The diagonal clears the outside of the elbow first. Reveal
       // the painted round end as the cloth slides behind the elbow.
       v.edge=sliding?gap+3.+clear*(shortEnd?56.:32.)+supportWeight*2.:reaching?gap+2.:1.;
       if(reaching&&!wiping&&!lighting){
         const double turn=ease(.19,.49,release)*ease(7.,81.,y);
         const double hem=std::clamp(185.-1.35*gap,y,192.);
         v.u=(1210.+2.*blend(y,hem,turn))/shoulder::width;
       }
       if(raisedArm&&!waving){
         // Leave a little spacing even when two rows go past the
         // rounded end of the atlas together.
         const double turn=shortEnd?.83*span(caught,.025,.17,.28,.55)*ease(25.,108.,y):
                                    .95*span(emerge,.05,.38,.52,1.)*ease(32.,129.,y);
         const double hem=std::clamp(185.-1.32*(gap+clear*32.),y,192.);
         v.u=(1210.+2.*blend(y,hem,turn))/shoulder::width;
       }
       if(crook>0.){
         // As the outer elbow clears the cloth, bring the painted
         // round end of the sleeve to the fold before uncovering it.
         const double turn=crook*ease(32.,-12.,u);
         const double hem=std::clamp(185.-1.25*gap,y,192.);
         v.u=(1210.+2.*blend(y,hem,turn))/shoulder::width;
       }
       // Bow the cotton and the overlying ribbing together. The edge
       // recedes at the centre while both corners wrap around the hand.
       const double rimBend=cup*ease(55.,-6.,y)*(4.4-6.*std::min(1.,lateral*lateral/576.)-.085*u);
       // When both hands turn towards the handset, carry the cotton
       // under the tilted ribbing. The elbow and shawl stay in place.
       Pt arm=axis*(d+arc+rimBend)+across*lateral;
       if(projected){
         // The near rim bows over the palm. Gather the far ribs
         // towards the crook without moving either joint.
         const double bow=pitch*ease(0.,28.,std::abs(u))*(6.*ease(90.,18.,y)+4.*ease(47.,145.,y));
         const double gather=pitch*ease(0.,33.,u);
         const double back=ease(126.,172.,y);
         const double crease=k/11==6?4.:k/11==7?-2.:0.;
         arm=arm+axis*(bow+gather*(crease-8.*back))+across*((i?-1.:1.)*gather*12.*back);
         arm=arm.turn(.52*wristBend*ease(102.,12.,y));
       }
       if(waving&&k/11>=6){
         const Pt fold=crease.offset(u,k/11);
         arm=arm+across*fold.x+axis*fold.y;
       }
       if((s.id==Scene::Scroll||lighting)&&wristBend){
         const double extent=std::min(81.,armEnd);
         arm=arm.turn(.46*wristBend*ease(extent,.2*extent,norm(arm)));
       }
       const Pt pos=wrist+arm*z;
       place(v,pos);
       if(rollEdge)v.edge=blend(gap+5.,wave.exposed(pos,z),rollEdge);
       v.alpha=extended?ease(.00,.24,release):0.;
       // Warm shadow on the last few centimetres under the turned edge.
       const double contact=rollEdge?blend(gap,-wave.below((pos-wave.corner)*(1./z)),rollEdge):gap;
       v.shade=raisedArm?.48*ease(21.,-1.,contact)*(1.-clear)+.20*clear*ease(-3.,25.,u)*ease(102.,169.,y)
                      :folding?.55*ease(17.,-1.,gap)*(1.-insideBend)+.22*insideBend*ease(0.,29.,u)*ease(116.,157.,y)
                      :reaching?.44*ease(18.,-1.,gap)*(1.-freeArm)+.21*freeArm*ease(85.,163.,y)*ease(-14.,31.,u)
                      :.16*ease(113.,162.,y)*(1.-.60*emerge);
       if(caught>0.){
         const Pt near=(screen(v)-elbow)*(1./z);
         v.shade+=caught*.34*ease(-3.,-25.,near.x)*span(near.y,-64.,-29.,-11.,24.);
       }
       if(projected)v.shade=std::min(1.,v.shade+pitch*(.28*ease(37.,165.,y)+.10*ease(27.,2.,y)));
       if(waving&&k/11==7)v.shade=std::min(1.,v.shade+crease.shadow(u));
     }
     const auto& rib=r.shapes[56+i];
     for(int k=0;k<rib.n;k++){
       auto& v=r.stream[rib.firstVertex+k];
       // The palm patch is drawn after the rolled edge. Keep its
       // far end on the wrist side even in a nearly end-on projection.
       const double depth=raisedArm?heel(k/7)*(1.-.46*frontal):k/7<2?heel(k/7)*(1.-.55*frontal):
                         folding?std::min(16.,.43*cuff)*(k/7-2):heel(k/7);
       const double side=(k%7-3)/3.;
       const double bow=lighting?2.65*ease(.1,.7,s.contact)*ease(32.,0.,depth):0.;
       const double arc=((raisedArm?-6.:10.)*cuffTurn+(6.+4.*turnOut)*pitch+bow)*side*side+
         cup*(.42*std::max(0.,-depth)-5.4*side*side-2.1*side)*ease(32.,0.,depth);
       const double half=(raisedArm?22.:24.)*girth*(1.+.08*turnOut);
       const Pt strip=across*((i?-1.:1.)*side*half*view.knitScale())+axis*(depth+arc);
       v.alpha*=1.-ease(.20,.27,view.aperture);
       if(cuffTurn)v.shade=.25*cuffTurn*(1.-side*side)*ease(17.,-4.,depth);
       Pt point=lerp(screen(v),wrist+(wristBend?strip.turn(wristBend):strip)*z,ease(.0,.4,release));
       if(spread>0.){
         const Pt d=point-wrist;
         point=point-across*(.24*spread*(d.x*across.x+d.y*across.y));
       }
       place(v,point);
     }

     // Short reaches and cupped hands turn less fabric than a palm
     // curling towards the brow. Measure from the moving rib cage.
     const double pleat=i?0.:folding?release:std::min(1.,fall.lift/59.);
     const double transfer=ease(.0,folding?.375:.54,pleat);
     const Pt bend=pleat?foldPoint(r,0,242.,881.):Pt{};
     const Pt corner=pleat?foldPoint(r,0,383.,1049.):Pt{};
     double carry=fall.lift;
     if(folding&&pleat)carry=((shoulder::onCape(r,242,881).y-bend.y)*.56+
                             (shoulder::onCape(r,383,1049).y-corner.y)*.29)/z;

     // The forearm turns through the opening. The lining stays behind
     // the bend and the facing slides from the wrist towards the elbow.
     const double turned=slip*std::clamp(swing[i].turn,0.,1.);
     const Pt bent=wrist+axis*(exposed*z);
     const Pt towards=seam-bent;
     const double spanArm=std::max(norm(towards),1.);
     const Pt bone=towards*(1./spanArm),normal{bone.y*sign,-bone.x*sign};
     const double visible=std::clamp(.99*spanArm/z,34.,144.);
     const double width=.63+.37*slip*fraction;
     const Pt dir=across*(-sign);
     const double inside=ease(-.45,.28,sign*axis.x);
     const double tuckRib=sliding?ease(.065,.238,release):reaching?ease(.03,.21,release):
         std::max(ease(-.84,-.12,axis.y)*ease(.16,.92,slip),inside*ease(.13,.35,release));
     const Pt endOfFold=reaching?foldPoint(r,i,i?784.:242.,881.):Pt{};
     const Pt diagonal=reaching?foldPoint(r,i,i?714.:307.,i?942.:926.)-endOfFold:Pt{};
     for(int k=0;k<cols*rows;k++){
       // Where the forearm bends back over the plaid, the shadow is
       // darkest next to the lip and fades before reaching the shoulder.
       auto& shade=r.stream[shadowStart[i]+k];
       const double x=20*(k%cols)-52,y=24*(k/cols)-60;
       place(shade,bent+(normal*(x*width)+bone*(y>0?y*visible/90:y)+Pt{26.,6.}*insideBend)*z);
       shade.alpha=.24*emerge*ease(42.,5.,std::abs(x))*ease(55.,3.,std::abs(y));
       shade.shade=.72;
       auto& facing=r.stream[lipStart[i]+k];
       if(reaching){
         const double t=(k%cols-3)/3.,h=(k/cols-2)*5.;
         const double along=-sign*t*36.;
         facing.u=(794.+92.*t)/shoulder::width;
         facing.v=(2712.+2.*h)/shoulder::height;
         facing.shade=.15;
         if(wiping){facing.alpha=0.;continue;} // The original binding rides over the sleeve.
         place(facing,ridge+(tangent*along+inward*(curve(along)+h*(.49-.23*t*t)-1.2))*z);
         const Pt off=(screen(facing)-endOfFold)*(1./z);
         const double cut=std::clamp(off.y/std::max(z,diagonal.y),0.,1.);
         const double room=-sign*(off.x-diagonal.x*cut);
         facing.alpha=span(release,.11,.23,.34,.49)*ease(1.,.51,std::abs(t))*ease(4.,20.,room);
         continue;
       }
       if(raisedArm){
         // Both sides of the pointing gesture use the same open
         // binding, with the inside corner mirrored across the arm.
         const double t=(k%cols-3)/3.,h=(k/cols-2)*5.;
         const double width=35.-supportWeight*(1.+8.*ease(.14,.58,caught));
         const double along=-sign*t*(1.+.45*supportWeight*(1.-t*t))*width;
         facing.u=(794.+92.*t)/shoulder::width;
         facing.v=(2712.+2.*h)/shoulder::height;
         const double returnWidth=.56-.20*t*t*supportWeight;
         const double peel=shortEnd&&!waving?clear*41.:0.;
         const Pt onArm=ridge+(tangent*along+inward*(curve(along)+h*returnWidth-1.2+peel))*z;
         // Keep the waving border opaque all the way to the bend.
         // It follows the material as it turns across the forearm.
         place(facing,rollEdge?lerp(onArm,wave.trace(t,h*returnWidth,z),rollEdge):onArm);
         const double uncover=shortEnd?ease(.18+.10*t,.43+.10*t,caught):ease(.16,.51,emerge);
         facing.alpha=ease(.09,.205,release)*(waving?1.:1.-uncover)*ease(1.,(waving?.55:.50)+.26*supportWeight,std::abs(t));
         facing.shade=.18;
         continue;
       }
       if(folding){
         // Follow the leading edge of the cotton with the same woven
         // strip. The far end rolls out of sight behind the forearm.
         const double t=(k%cols-3)/3.,h=(k/cols-2)*5.;
         const double rolled=ease(.10,.62,insideBend);
         const double along=t*blend(38.+8.*emerge,33.,view.aperture)*(1.-.46*rolled*std::max(0.,-t));
         const double width=(.40+.27*emerge)*(1.-.65*t*t);
         const double tuck=emerge*7.*ease(-.31,-1.,t)-3.*ease(.09,1.,t);
         facing.u=(794.+92.*t)/shoulder::width;
         facing.v=(2712.+2.*h)/shoulder::height;
         place(facing,ridge+(tangent*along+inward*(curve(along)+tuck+h*width-1.2))*z);
         // As the forearm turns back towards the viewer the near end
         // slips behind the elbow. Keep its shadow on the cloth.
         const double lifted=ease(0.,55.,r.depth[i].wrist)*ease(.55,.33,release);
         const double margin=blend(63.,5.,std::max(lifted,rolled));
         // The near cuff rides above the plaid. Recede from the free
         // corner as it turns, before the leading strip can overhang.
         const double inset=view.aperture*ease(.78,.45,release);
         const double gap=(screen(facing).x-bend.x)/z+std::min(margin,blend(63.,-10.,ease(0.,.12,inset)));
         facing.alpha=ease(.21,.44,release)*ease(.74,.28,insideBend)*ease(1.,.56,std::abs(t))
                       *ease(0.,12.,gap);
         if(view.aperture>0.){
           const Pt p=(screen(facing)-wrist)*(1./z);
           const double distance=std::abs(p.x*across.x+p.y*across.y);
           facing.alpha*=1.-ease(0.,.18,view.aperture)*ease(25.,36.,distance);
         }
         facing.shade=.09+.22*ease(12.,0.,h);
         continue;
       }
       // The appended grid survives evaluate(). Restore both the UVs
       // and the lighting when the next gesture uses the regular edge.
       facing.shade=0;
       facing.u=(1704.+56.*(k%cols))/shoulder::width;
       facing.v=(2370.+22.*(k/cols))/shoulder::height;
       const double u=(k%cols-3)*(56./3),d=(k/cols-2)*(22./3);
       const double tuck=1.-.23*ease(2.,29.,d);
       const double curl=6.*frontal*ease(0.,29.,std::abs(u));
       place(facing,wrist+(dir*(u*width*tuck)+axis*(cuff+curl+d*(.32+.64*slip)))*z);
       facing.alpha=tuckRib;
     }
     if(s.id==Scene::Ring||s.id==Scene::Fireworks)hangFringe(r,z,i);
     // The outer panel follows the longer path over the elbow. Take
     // that length out of the drop. Keep the lapels fixed at the chest.
     const auto& blouse=r.shapes[2];
     const double reach=sign*(opening.x-seam.x)/z;
     const double lift=slip*ease(236.,12.,(opening.y-seam.y)/z+.15*lag.y);
     const double take=std::clamp(norm(opening-seam)/z-(opening.y-seam.y)/z,0.,95.);
     const double pull=std::max(0.,reach-39.);
     // Painted outer contour in source pixels, from row five down to
     // the hem. Keep the weights constant down each strand of fringe.
     static constexpr double contour[2][16]={
       {376,363,347,334,326,319,313,306,298,300,298,293,298,300,294,286},
       {662,678,682,687,695,705,714,718,723,723,719,718,724,734,743,745}
     };
     for(int k=0;k<blouse.n;k++){
       const double x=194.+652.*(k%23)/22.,y=480.+998.*(k/23)/35.;
       const int row=k/23;
       if(row<5||row>28)continue;
       const double side=contour[i][std::min(15,row-5)];
       const double outer=ease(-85.-lift*50*ease(710.,930.,y),0.,sign*(x-side));
       // The inner edge also throws a shorter shadow on the bodice.
       // The two sides of the neckline have different lapel positions.
       auto& v=r.stream[blouse.firstVertex+k];
       const double edgeX=i?658.-.20*(y-650.):483.+.092*(y-620.);
       const double inside=-sign*(x-edgeX);
       const double band=span(inside,-22.,4.,9.,33.+26.*lift)*span(y,609,655,709,751);
       v.shade+=band*(.09+.31*lift);
       if(supportWeight>0.)v.shade+=.42*supportWeight*ease(74.,24.,norm((screen(v)-elbow)*(1./z)-Pt{-8.,10.}));
       const double w=outer*span(y,i?630:601,711,1195,1305);
       // An interrupted wipe can drop the wrist below the fold
       // while the hem and tassels still have velocity.
       const bool shortEnd=i&&(release>0.||(wiping&&active))&&x>582.;
       if(!w&&!shortEnd)continue;
       const double end=ease(775,1042,y);
       const double level=(screen(v).y-opening.y)/z;
       const double support=span(level,-120.,7.,26.,197.)*turned*(1.-ease(942,1040,y))*(raisedArm?.15:1.);
       const double push=std::max(0.,sign*(opening.x-screen(v).x)/z+sign*(x-side)+27.-45.*insideBend);
       const double restWidth=9.*ease(910.,1064.,y)*(1.-slip);
       const double tension=raisedArm?.13:.27;
       double dx=sign*(restWidth+slip*blend((tension*pull+4)*(.36+.64*end),push,support))+lag.x*.48*end*slip;
       if(caught>0.){
         // The load is on the inner crease. Pull the loose panel in
         // there so that the elbow, not the plaid, forms the silhouette.
         const double height=(screen(v).y-elbow.y)/z;
         const double shoulderDrop=(waving?21.:20.*ease(.20,-.14,axis.x))*span(height,-120.,-60.,12.,124.);
         const double wanted=(elbow.x-screen(v).x)/z+x-side-18.-shoulderDrop;
         dx=blend(dx,std::clamp(wanted,-41.,13.),caught*span(height,-112.,8.,36.,250.));
       }
       const double dy=-(.58*take+7)*(.05+.95*ease(713,987,y))*slip
                       -52*lift*ease(630,960,y)+.38*lag.y*end*slip;
       const double strand=std::clamp(y-1060.,0.,113.);
       const double angle=-lag.x*.00235*slip;
       const Pt sway{strand*std::sin(-angle),strand*(std::cos(angle)-1.)};
       const double shared=1.-transfer*ease(792.,1080.,y);
       const double vertical=1.-.70*transfer*ease(720.,884.,y);
       Pt d=(Pt{dx,dy*vertical}+sway)*(w*shared);
       if(shortEnd){
         // The short end of the shawl is still part of the portrait.
         // Raise the outer fold farther than the panel beside the belt.
         const double turn=ease(750.,1050.,y);
         const double across=ease(582.,633.,x)*(.56+.44*ease(637.,734.,x));
         const double height=turn*across*ease(1270.,1200.,y);
         const double h=std::clamp(y-shortHem(x),0.,75.);
         d.y=blend(d.y,0.,turn)-.90*fall.lift*height;
         if(seated){
           const double support=ease(755.,881.,y);
           d.x=blend(d.x,sway.x*w+.35*elbowDelta.x*across*(1.-turn),seated*support*ease(1260.,1180.,y));
           d.x+=hipPull*span(y,724.,826.,973.,1095.)*ease(586.,664.,x)*ease(785.,675.,x);
         }
         d.x+=height*(fall.sway-sway.x*w+h*std::sin(fall.tilt));
         d.y+=height*h*(std::cos(fall.tilt)-1.);
         // Straighten the outer fold between elbow and fringe.
         const double fallWidth=10.*span(y,825.,964.,1175.,1277.)+7.*span(y,887.,967.,975.,1054.);
         d.x+=showBack*ease(667.,721.,x)*fallWidth;
       }
       place(v,screen(v)+d*z);
     }

     // Carry the high end on the arm. The lower end is free. Walk the
     // binding in material order, preserving each segment's length.
     Pt edge[11];
     const auto& ref=rest[i];
     const Pt start=body(r,ref.cloth[3*11+9]);
     const Pt low=opening+Pt{sign*(29+2*settle),-39+34*settle}*z;
     // Only the inside edge of the forearm supports the free length.
     const Pt seatPoint=wrist+(axis*(seat+11.-19.*insideBend)+dir*blend(-30.*width,23.,insideBend))*z;
     const double acrossBody=ease(.24,.86,sign*axis.x)*ease(-.60,.03,axis.y);
     const double contact=std::max(emerge,acrossBody*slip);
     const Pt support=lerp(low,seatPoint,contact);
     edge[9]=lerp(start,support,ease(.0,.50,release));
     for(int step=0;step<10;step++){
       const int k=step==9?9:8-step;
       const Pt a=ref.cloth[33+k],b=ref.cloth[34+k];
       const Pt d=body(r,a)-body(r,b);
       const double initial=std::atan2(-sign*d.x,d.y);
       const double along=std::clamp((8.-k)/7.,0.,1.);
       const double acrossFold=acrossBody*(1.-emerge);
       const double loose=blend(-.10+.31*emerge,.34,along)+.0012*(reach-65.)-.0029*sign*lag.x-.31*acrossFold;
       const double falling=blend(blend(.12,.72,along)+.1*(1.-gathered)-.003*sign*lag.x,loose,turned);
       const double angle=blend(initial,falling,load);
       const Pt link=Pt{-sign*std::sin(angle),std::cos(angle)}*(ref.length[k]*z);
       if(k==9)edge[10]=edge[9]-link;
       else edge[k]=edge[k+1]+link;
     }
     const Pt neck=seam+Pt{-sign*47,-4}*z;
     const Pt shoulder=seam+Pt{sign*9,-48}*z;
     if(reaching){
       // A partly raised wrist can still point towards the viewer.
       // Reveal the upper knit only when the actual elbow clears the
       // same signed edge as the forearm, in either direction.
       const auto& joint=r.stream[sleeve.firstVertex+8*11+5];
       returnKnit(r,i,z,seam,elbow,std::clamp((joint.edge-2.)/42.,0.,1.));
     }else{
       const auto& m=r.shapes[37+i];
       for(int k=0;k<m.n;k++){
         auto& v=r.stream[m.firstVertex+k];
         const int col=k%11,row=k/11;
         // Restore the binding after a prop gesture or an interruption.
         v.u=(588.+40.*col)/shoulder::width;
         v.v=(2606.+4.*(row-3))/shoulder::height;
         v.edge=1.;
         const double u=col*.1,h=(row-3.)/18.;
         const Pt restEdge=body(r,ref.cloth[33+col]);
         const Pt moved=body(r,ref.cloth[k])+(edge[col]-restEdge)*(1-h);
         const Pt folded=lerp(edge[col],lerp(neck,shoulder,u),h);
         const Pt rolled=edge[col]+Pt{-sign*(41.+17*u),-46.}*(h*z);
         const Pt target=lerp(lerp(moved,folded,slip),rolled,turned);
         place(v,lerp(screen(v),target,active));
         v.alpha=raisedArm?0.:turned*ease(.1,.65,axis.y)*ease(4.,8.,col);
       }
     }
     if(folding){
       const double cleared=ease(.38,.97,insideBend);
       const double covered=slip*ease(-.45,.83,axis.y)*(1.-cleared);
       const Pt support=lerp(elbow,bent+Pt{-16.,10.}*z,covered);
       coverArm(r,seam,support+Pt{38.,-13.}*(cleared*z),z,release,contour[i]);
     }
     if(!i){
       sidePleat(r,z,pleat,emerge,lag,bend,corner,carry,dt,folding,travelOnArm);
       // A two-handed grip also draws gently on the next fold. Move
       // it after detaching the first one to avoid lifting it twice.
       const double tension=ease(.06,.30,r.fold[1]);
       if(tension&&fall.lift)for(int col=5;col<=9;col++){
         const double x=194.+652.*col/22.;
         const double portion=.22*tension*span(x,340.,377.,396.,471.);
         for(int row=12;row<=27;row++){
           const double y=480.+998.*row/35.;
           const double h=std::clamp(y-(1094.-.46*(x-376.)),0.,75.);
           auto& v=r.stream[blouse.firstVertex+row*23+col];
           const Pt delta{fall.sway+h*std::sin(fall.tilt),-fall.lift};
           place(v,screen(v)+delta*(portion*span(y,794.,1050.,1180.,1270.)*z));
         }
       }
     }
     if(projected&&pitch>0.){
       // A tight contact shadow at the elbow fans out under the nearer
       // wrist. Project onto the posed plaid, never onto the held prop.
       auto cast=[&](int start,int count){
         for(int k=start;k<start+count;k++){
           auto& v=r.stream[start+k];
           const Pt p=(screen(v)-wrist)*(1./z);
           const double t=std::clamp((p.x*axis.x+p.y*axis.y)/armEnd,0.,1.);
           const double gap=1.-t;
           const Pt offset=Pt{sign*9.,8.}+Pt{sign*8.,14.}*(gap*pitch);
           const double radius=norm(p-axis*(t*armEnd)-offset);
           const double shadow=pitch*(.50-.18*gap)*ease(55.+18.*gap,18.,radius);
           v.shade=std::min(1.,v.shade+shadow);
         }
       };
       cast(carried[i],acrossFold*downFold);
       cast(overhand[i],acrossFold*downFold);
       cast(blouse.firstVertex,blouse.n);
     }
     if(view.aperture>0.){
       // The hand moves clear of the cloth. Its cast shadow softens
       // and separates from the cuff, clipped by the painted panels.
       const Pt centre=wrist+Pt{.09,.18}*(view.depth*z);
       auto shadow=[&](int start,int count){
         for(int k=start;k<start+count;k++){
           auto& v=r.stream[k];
           const double d=norm(screen(v)-centre)/z;
           v.shade=std::min(1.,v.shade+.38*view.aperture*ease(48.+.26*view.depth,10.,d));
         }
       };
       shadow(carried[i],acrossFold*downFold);
       shadow(overhand[i],acrossFold*downFold);
       shadow(blouse.firstVertex,blouse.n);
     }
     if(view.aperture>0.&&folding){
       // As the corner folds inward, its binding must stay under
       // the same contour as the two faces of the plaid.
       const double tuck=ease(.05,.48,view.aperture)*ease(.04,-.48,axis.y);
       for(int k=0;k<acrossFold*downFold;k++){
         auto& v=r.stream[carried[i]+k];
         const Pt p=(screen(v)-bend)*(1./z);
         v.edge=std::min(double(v.edge),p.x+.18*p.y+blend(120.,-10.,tuck));
       }
       for(int k=0;k<rimRows*rimCols;k++){
         auto& v=r.stream[rimStart+k];
         const Pt p=(screen(v)-bend)*(1./z);
         v.alpha*=1.-tuck*ease(42.,21.,p.y);
       }
     }
     // The concealed section follows the bend as the plaid slides.
     const Pt lining=lerp(elbow,bent,.28+.72*travelOnArm)+Pt{27.,3.}*(insideBend*z);
     const double turn=waving?ease(.055,.92,r.fold[1]):
                       i&&polishing?ease(.055,.37,r.fold[1]):
                       i&&s.id==Scene::Echo?ease(.12,.95,s.contact):0.;
     knit(r,i,z,wrist,elbow,lining,slip,turned,lift,lag,contour[i],tuckRib,!turn,spread);
     if(i){
       shortPleat(r,showBack,onBiceps,z,wiping);
       if(onBiceps&&turning)joinShortEnd(r,z,onBiceps*ease(-52.,5.,down.y/z));
       left.pose(r,elbow,z,turn,{waving,wave.top,wave.corner,caught,polishing});
       if(wiping&&reaching)polishCuff(r,wrist,elbow,z,release,onBiceps);
       if((shortEnd||polishing)&&turn>0.)joinWrap(r,z,release*(1.-onBiceps),caught);
     }
   }
 }
};
}
