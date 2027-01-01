#pragma once
#include "Shoulder.hpp"

namespace tea {
// In the front portrait the left deltoid, top of the white sleeve and
// plaid are all painted on mesh 2. Art coordinates refer to the same
// 1066 px drawing as shoulder::onCape. This is the viewer's right.
struct LeftSleeve {
 static constexpr int x0=13,x1=19,y0=2,y1=12;
 static constexpr int cols=9,wrapCols=16,armCols=10,liningCols=3,rows=60;
 static constexpr int indices=6*(cols+wrapCols+armCols+liningCols)*rows;
 static constexpr int original=(x1-x0+1)*(y1-y0+1);
 static constexpr int vertices=original+(cols+wrapCols+armCols+liningCols+4)*(rows+1);
 int source,wrap,arm,chest,lining;
 int blouseIndex,firstIndex;

 // Split the draw indices only. The full blouse grid still drives the
 // clavicle, wrist solver and cloth anchors. Give this rectangle its own
 // boundary vertices so hiding it cannot fade the neck or waist.
 void bind(Rig& r,int startOfBlouse){
   blouseIndex=startOfBlouse;
   firstIndex=int(r.triangles.size());
   const auto& body=r.shapes[2];
   source=int(r.stream.size());
   r.stream.resize(source+original);
   const auto* at=r.col(45,r.shapes.size());
   require(at[3]-at[2]==6*22*35,"Unexpected portrait topology");
   for(int y=y0;y<y1;y++)for(int x=x0;x<x1;x++){
     auto* tri=r.triangles.data()+blouseIndex+6*(22*y+x);
     for(int k=0;k<6;k++){
       const int v=tri[k]-body.firstVertex;
       require(v/23>=y&&v/23<=y+1&&v%23>=x&&v%23<=x+1);
       tri[k]=source+(v/23-y0)*(x1-x0+1)+v%23-x0;
     }
   }
   // Depth from back to front. Keep the inside of the wrap behind
   // the armpit and the edge of the bodice in front of the sleeve.
   auto strip=[&](int n){
     const int start=int(r.stream.size());
     for(int j=0;j<=rows;j++)for(int i=0;i<=n;i++){
       uint16_t a=uint16_t(r.stream.size()),b=a+1,c=a+n+1,d=c+1;
       r.stream.push_back({});
       if(i<n&&j<rows)r.triangles.insert(r.triangles.end(),{a,b,c,c,b,d});
     }
     return start;
   };
   lining=strip(liningCols);
   arm=strip(armCols);
   wrap=strip(wrapCols);
   chest=strip(cols);
   require(int(r.triangles.size())==firstIndex+indices);
 }

 // Painted borders of the exposed strip at four-pixel intervals. The
 // narrow end closes where the belt meets the plaid.
 template<size_t N>
 static double contour(const double (&points)[N],double t){
   t=std::clamp(t,0.,double(N-1));
   const int i=std::min(int(t),int(N)-2);
   return blend(points[i],points[i+1],t-i);
 }
 static double left(double y){
   static constexpr double seam[]={604.,604.,604.,604.,604.,604.,604.,604.,604.,604.,604.,
     606.,609.,612.,615.,618.,620.,622.,624.,626.,627.,628.,629.,630.,630.,630.,630.,629.,628.,
     627.,625.,624.,621.,619.,616.,614.,612.,612.,612.,613.,613.,614.,615.,616.,617.,618.,619.,
     620.,621.,622.,623.};
   return contour(seam,(y-576.)/4.);
 }
 static double right(double y){
   static constexpr double seam[]={650.,650.,650.,651.,651.,653.,656.,656.,656.,657.,658.,659.,
      659.,658.,657.,656.,655.,654.,653.,652.,651.,650.,649.,648.,647.,646.,645.,644.,643.,642.,
      641.,640.,639.,637.,636.,635.,634.,633.,632.,631.,630.,628.,627.,625.,624.};
   return contour(seam,(y-616.)/4.);
 }

 static void map(Vertex& v,Pt p,double x,double y,double shade){
   place(v,p);
   v.u=(x-186.)/shoulder::width;
   v.v=(y-472.)/shoulder::height;
   v.alpha=1.;
   v.shade=shade;
   v.edge=1.;
 }

 // The same two points on the free end of the wrap drive the rolling
 // binding, the supported upper panel and the shadow in the crook.
 struct Support {
   bool waving;
   Pt top,corner;
   double caught;
   bool polishing;
 };
 Pt outerEdge[rows+1]{},innerEdge[rows+1]{};

 // Intersect a screen-space scanline with the posed edge, in row order.
 static double edgeX(const Pt* line,double y){
   auto end=std::lower_bound(line+1,line+rows,y,
                             [](Pt p,double h){return p.y<h;});
   const auto a=end[-1],b=*end;
   return blend(a.x,b.x,std::clamp((y-a.y)/std::max(.001,b.y-a.y),0.,1.));
 }
 double outsideX(double y)const{return edgeX(outerEdge,y);}

 // Bring just the part of the upper sleeve that has cleared the
 // fold forward. Mesh 38 sits between the plaid and forearm. Follow
 // the shoulder strip down to the solved elbow in its original row.
 template<class Distance>
 void elbowKnit(Rig& r,Pt elbow,double z,Distance exposed)const{
   static_assert(armCols==10&&rows==60);
   constexpr int stride=armCols+1,jointRow=55; // q = 772 on the upper strip
   const auto* sleeve=r.stream.data()+arm;
   auto* out=r.stream.data()+r.shapes[38].firstVertex;
   const Pt delta=elbow-screen(sleeve[jointRow*stride+armCols/2]);
   Pt seam[rows+1];
   for(int j=0;j<=rows;j++)seam[j]=screen(r.stream[chest+j*(cols+1)+cols]);
   const double clearance=exposed(elbow);
   for(int j=0;j<17;j++){
     // The cropped upper strip is still turning during takeoff. Pin
     // its top and absorb the residual offset before the elbow pivot.
     const int row=jointRow+(j-12)*(j<12?2:1);
     const double t=ease(0.,12.,j);
     for(int k=0;k<=armCols;k++){
       auto& v=out[j*stride+k];
       const double u=k/double(armCols);
       const Pt p=screen(sleeve[row*stride+armCols-k])+delta*t;
       place(v,p);
       // Stay under the bodice and the outer shoulder fold. Open
       // from the inside of the bend, keeping the tip under the cuff.
       const double outside=(edgeX(innerEdge,p.y)-p.x)/z;
       const double inside=(p.x-edgeX(seam,p.y))/z;
       const double open=blend(outside-2.,(u-.30+.20*t)*55.,ease(.5,6.,j));
       const double seat=clearance-14.*(1.-t);
       const double gap=std::min({open,blend(inside-1.,17.,t),exposed(p),seat});
       v.edge=std::min({gap,1.25*(j-2.55-.52*(u-.5)),5.-4.*(j-12)-12.*(u-.5)*(u-.5)});
       // Keep the original band. Continue its ribs into the cotton
       // at the elbow, shaded by the binding and the nearer forearm.
       v.u=(1210.+2.*(52.+8.*j))/shoulder::width;
       v.v=(2688.-1.7*(u-.5)*61.)/shoulder::height;
       v.shade=std::min(1.,.30+.12*t+.55*ease(9.,0.,gap)+.53*ease(.84,1.,u)+.39*ease(4.5,2.9,j));
       v.alpha=1.;
     }
   }
 }

 // Visible outer silhouette in the original painting. A strip of
 // transparent padding continues past this contour in the atlas.
 static double silhouette(double y){
   static constexpr double outline[]={648,651,658,663,668,671,673,675,677,678,679,679,680,680,681,681,
     682,682,683,683,684,684,685,686,687,687,689,690,691,692,693,695,696,698,699,701,702};
   return contour(outline,(y-612.)/4.)+.24*std::max(0.,y-756.);
 }

 void pose(Rig& r,Pt elbow,double z,double lift,const Support& support){
   auto* v=r.stream.data()+source;
   const auto* body=r.stream.data()+r.shapes[2].firstVertex;
   for(int y=y0;y<=y1;y++)for(int x=x0;x<=x1;x++){
     *v=body[23*y+x];
     if(lift)v->alpha=0.;
     ++v;
   }
   if(!lift){
     // Appended grids survive evaluate(), including cancellation.
     if(r.stream[arm].alpha)
       for(int k=original;k<vertices;k++)r.stream[source+k].alpha=0.;
     return;
   }
   const auto art=[&](double x,double y){return shoulder::onCape(r,x,y);};
   const double l=194.+652.*x0/22.,h=194.+652.*x1/22.;
   const Pt root=shoulder::leftJoint(r);
   const Pt bone=elbow-root;
   const double length=std::max(1.,std::hypot(bone.x,bone.y)/z);
   const Pt across=Pt{bone.y,-bone.x}*(1./(z*length));
   const double spread=ease(.28,.72,-across.y);
   const auto [waving,tip,crease,caught,polishing]=support;
   // The inside of the shoulder opens with the humerus. Carry the
   // painted crease, the top of the knit and the adjacent bodice along
   // the same arc. Pin the collar, strap, breast and waist.
   const double open=waving||polishing?lift*std::clamp((-across.y-.27)/.49,0.,1.1):0.;
   // The two pieces of cotton overlap at the bend. Use the posed
   // inner rib of the forearm to stop the upper strip just inside
   // the rounded tip, even when the hand is coming toward us.
   Pt seamNormal{};
   if(waving){
     const auto* sleeve=r.stream.data()+r.shapes[40].firstVertex;
     const Pt seam=elbow-screen(sleeve[8*11+7]);
     seamNormal=Pt{seam.y,-seam.x}*(1./std::max(z,std::hypot(seam.x,seam.y)));
   }
   auto hollow=[&](double x,double y){
     const double pull=span(y,580.,625.,633.,710.)*ease(581.,610.,x)*ease(643.,615.,x);
     return Pt{10.,-11.}*(open*pull*z);
   };
   for(int j=0;j<=rows;j++){
     // One continuous strip from bare shoulder to elbow. Hold its
     // inner edge under the strap, rotate the ribbing across the bone,
     // and absorb foreshortening below the band, away from bare skin.
     const double q=552.+240.*j/rows;
     const double overlap=waving?ease(.0,.22,caught)*ease(680.,720.,q):0.;
     const double ty=q-52.*ease(679.,797.,q)*lift;
     const double inside=blend(605.,632.5,ease(605.,657.,ty))-9.*ease(680.,716.,ty);
     const double lo=blend(left(ty)-1.6,std::max(inside,left(ty)+2.),lift*ease(611.,635.,ty));
     const double hi=right(ty)-lift*.9;
     const double t=blend((q-590.)/length,(q-590.)/182.,ease(633.,772.,q));
     const double width=50.+10.*ease(607.,662.,q)-14.*ease(689.,759.,q);
     // Above the sleeve band, preserve the round shoulder and its
     // motion with the clavicle. The arm takes over below the cap.
     const double rot=lift*(waving?ease(583.,633.,q):ease(563.,621.,q));
     const double shadow=.08*span(q,610.,655.,709.,750.)+
                         lift*(.25*ease(654.,739.,q)+.13*span(q,632.,671.,698.,724.));
     for(int k=0;k<=armCols;k++){
       const double u=double(k)/armCols;
       const double x=blend(lo,hi,u);
       const double sourceX=blend(left(q)-1.6,right(q),u);
       const Pt base=art(sourceX,q)+hollow(sourceX,q);
       const double curve=4.7*span(q,575.,606.,611.,662.)*ease(.33,.95,u);
       const Pt raised=lerp(root,elbow,t)+across*(((u-.5)*width+curve)*z);
       const double pinned=1.-ease(.74,0.,u)*ease(650.-7.*open,611.+open*11.,q);
       auto& out=r.stream[arm+j*(armCols+1)+k];
       // Round the inside of the axilla as the elbow opens away
       // from the ribs. The sleeve casts a narrow moving shadow.
       const double tuck=open*ease(.50,.0,u)*span(q,635.,674.,683.,752.);
       const double underlap=waving?1.6*lift*span(q,573.,597.,628.,642.)*ease(.3,.0,u):0.;
       const Pt p=lerp(base,raised,rot*pinned)-across*((6.*tuck+underlap)*z);
       const double border=lift*(.5*ease(.16,0.,u)*ease(612.,652.,q)+.38*ease(.85,1.,u)*ease(633.,659.,q));
       map(out,p,x,ty,std::min(1.,border+shadow+.20*tuck));
       // A rounded end under the forearm keeps the elbow tip clear.
       const double side=2.*u-1.;
       out.edge=std::min(blend(794.,779.-17.*side*side,lift)-q,
                         1.+(1.-u)*width-.88*lift*ease(608.,648.,q));
       if(overlap){
         const Pt d=(p-elbow)*(1./z);
         const double limit=7.+d.x*seamNormal.x+d.y*seamNormal.y;
         out.edge=std::min(double(out.edge),blend(100.,limit,overlap));
       }
     }
   }
   // Use the outside of the posed cotton, including shoulder rounding
   // and foreshortening. The torso socket alone lies inside this contour.
   auto outer=[&](double q){
     const double row=std::clamp((q-552.)*rows/240.,0.,double(rows-1));
     const auto* v=r.stream.data()+arm+armCols+int(row)*(armCols+1);
     return lerp(screen(*v),screen(v[armCols+1]),row-int(row));
   };
   // The top edge rides on the cotton below the shoulder cap. Follow
   // the cloth along the arm before turning down under its own weight.
   const double seat=616.+13.*open;
   const auto shoulder=outer(seat);
   const auto top=outer(651.+26.*open);
   const auto under=art(633.,741.)-Pt{10.,0.}*z;
   const Pt fold=crease-tip;
   const double foldLength=std::max(z,std::hypot(fold.x,fold.y));
   for(int j=0;j<=rows;j++){
     // The new strips and the coarse torso triangulate the painted
     // hem differently. Tuck the final row under the fixed panel to
     // prevent a bright hairline opening when the torso leans.
     const double y=480.+998.*blend(y0,y1,double(j)/rows)/35.+(waving&&j==rows?1.:0.);
     const double a=left(y)+1.3*span(y,608.,631.,686.,711.)-1.6*span(y,695.,721.,777.,787.);
     const double b=blend(right(y),a,ease(777.,786.,y));
     // The upper lip rides outward with the shoulder. The inside
     // crease moves towards the ribs and dies out above the waist.
     const double pull=lift*span(y,556.,611.,623.,744.);
     const double dx=pull*(8.+18.*spread);
     const double dy=pull*(15.+3.*spread);
     const double cinch=lift*span(y,618.,684.,711.,777.)*(16.+10.*spread);
     const double hem=b-1.-1.6*lift*span(y,619.,645.,747.,779.);
     // When pointing the elbow is lower and closer to the ribs.
     // Bring the short end over the outside of the cotton without
     // pulling the shoulder as far out as an open wave.
     const double follow=waving?1.:polishing?.91:.42+.28*spread;
     const double w=follow*ease(.005,.77,lift)*span(y,556.,611.,704.,772.);
     const double ox=silhouette(y);
     // The near edge rests against the arm above the band. Its weight
     // brings it back towards the ribs below the armpit.
     const double down=y-614.;
     const Pt innerStart=outer(seat+down*1.12);
     const double turn=ease(644.-4.*open,742.+12.*open,y);
     const double corner=(innerStart.x-top.x)/z;
     const double ridge=.5*(top.x+innerStart.x)-(.5*std::hypot(corner,7.)+1.)*z;
     double nearX=blend(ridge,under.x,turn)+3.8*z*open*span(y,579.,609.,628.,665.);
     if(polishing){
       // The outer fold bears on the moving biceps. Carry its lip
       // down the sleeve until the cotton turns into the crook.
       const double arm=.66*span(y,617.,671.,691.,767.);
       nearX=blend(nearX,innerStart.x-(7.+6.*spread)*z,arm);
     }
     const double level=shoulder.y+down*(.99-.04*open)*z;
     // Lay the other edge over the top of the arm. Only the last
     // section can slide into the inner bend as the elbow takes over.
     const double rolled=ease(653.,721.,y)*caught;
     const Pt track=outer(seat+std::max(0.,down)*(1.30-.08*open));
     const double cap=span(y,613.,646.,663.,711.);
     const double farX=blend(track.x+(10.*cap+6.)*z,std::min(crease.x+z,track.x+20.*z),rolled);
     const double scale=std::clamp((farX-nearX)/std::max(.5,ox-hem),.86*z,2.61*z);
     const double width=blend((.87+.14*open)*z,scale,ease(620.-6.*open,646.,y));
     auto resting=[&](double x){
       const double inner=ease(700.,b,x);
       const Pt original=art(x,y)+Pt{dx-cinch*inner,dy}*z;
       return lerp(original,Pt{nearX+(x-hem)*width,level},w);
     };
     // The corner still carried by the forearm can pull the checks
     // outward. Do not pull the edge off the shoulder or move the waist.
     const Pt natural=resting(std::max(ox,hem));
     const double contact=waving?span((natural.y-tip.y)/z,-69.,-4.,15.,88.)*ease(.08,.49,lift)*span(y,622.,681.,744.,803.):0.;
     const double pullOut=(tip.x-natural.x)/z+3.;
     const double push=std::min(32.,.5*(pullOut+std::hypot(pullOut,4.)))*contact;
     auto plaid=[&](double x){
       return push?resting(x)+Pt{push*ease(hem,ox,x)*z,0.}:resting(x);
     };
     // The white fringe of the painted sleeve ends against the belt.
     // Sample just inside the two seams once this cotton has lifted.
     const double tuck=polishing?lift*span(y,679.,716.,775.,798.):0.;
     const Pt outsideEdge=plaid(b+3.);
     auto insideEdge=art(a-3.,y)+hollow(a-3.,y)-Pt{4.*open*z,0.};
     insideEdge.x=std::min(insideEdge.x,outsideEdge.x-6.*z);
     insideEdge.y=blend(insideEdge.y,outsideEdge.y,follow*ease(.0,.77,lift));
     for(int k=0;k<=liningCols;k++){
       const double u=double(k)/liningCols;
       auto& in=r.stream[lining+j*(liningCols+1)+k];
       // Sample the unpatterned reverse of the binding in the atlas.
       place(in,lerp(insideEdge,outsideEdge,u));
       in.alpha=1.;
       in.shade=.27+.58*ease(.84,.0,u);
       in.u=(776.+36.*u)/shoulder::width;
       in.v=(2720.+21.*u)/shoulder::height;
       in.edge=std::min(y-629.+12.*open,791.+6.*tuck-y);
     }
     for(int k=0;k<=cols;k++){
       const double x=blend(l,a,double(k)/cols);
       const double shade=.58*lift*span(y,625.,670.,750.,785.)*ease(5.,.5,a-x)
                        +.32*open*span(y,608.,628.,636.,663.)*ease(9.,1.,a-x);
       map(r.stream[chest+j*(cols+1)+k],art(x,y)+hollow(x,y),x-3.*tuck*ease(10.,0.,a-x),y,shade);
     }
     for(int k=0;k<=wrapCols;k++){
       const double u=double(k)/wrapCols;
       const double x=blend(hem,h,blend(u,u*(.68+.32*u),w));
       const Pt p=plaid(x);
       double shade=.15*pull+.36*lift*ease(6.,.5,x-hem)+.67*w*ease(5.,.6,ox-x)*(1.-contact*.8);
       if(w>0.){
         const Pt d=(p-tip)*(1./z);
         const double along=(d.x*fold.x+d.y*fold.y)/foldLength;
         const double normal=(d.x*fold.y-d.y*fold.x)/foldLength;
         shade+=w*span(along,-37.,9.,42.,75.)*.41*span(normal,-18.,-2.,4.,21.);
       }
       auto& v=r.stream[wrap+j*(wrapCols+1)+k];
       map(v,p,x+3.*tuck*ease(10.,0.,x-hem),y,std::min(1.,shade));
       if(!k)v.edge=1.-.54*w;
     }
     {
       // Read back the drawn vertices, including the denser spacing
       // near the top. The short end must join this exact silhouette.
       const auto* row=r.stream.data()+wrap+j*(wrapCols+1);
       int k=0;
       while(k<wrapCols-1&&row[k+1].u*shoulder::width+186.<ox)++k;
       const double t=(ox-186.-row[k].u*shoulder::width)/((row[k+1].u-row[k].u)*shoulder::width);
       outerEdge[j]=lerp(screen(row[k]),screen(row[k+1]),std::clamp(t,0.,1.));
       innerEdge[j]=screen(row[0]);
     }
   }
   {
     // Cast only from the nearer side of the cloth. The bright
     // cotton above the fold and the exposed elbow are on opposite sides.
     for(int k=0;k<(rows+1)*(armCols+1);k++){
       auto& v=r.stream[arm+k];
       const auto p=screen(v);
       const double low=(p.x-outsideX(p.y-6.*z))/z;
       const double high=(edgeX(innerEdge,p.y-3.*z)-p.x)/z;
       const double shadow=low>high?.43*ease(20.,-4.,low)*caught:.31*ease(16.,-1.,high);
       v.shade=std::min(1.,v.shade+lift*ease(14.,45.,(p.y-shoulder.y)/z)*shadow);
     }
   }
 }
};
}
