#include "Hop.hpp"
#include <cassert>
using namespace tea;

int main(){
 const Pose idle=Animator().pose;
 int count=0;
 for(int hz:{30,60,120})for(int size:{196,280,392,518})for(double clearance:{0.,4.,200.}){
   HopPlayer hop;
   double base=-731.5,high=0,dt=1./hz;
   hop.start(base,clearance,size);
   Pose p=idle;
   for(int i=0;hop.active;i++){
     assert(i<2*hz);
     p=hop.tick(dt,idle);
     assert(hop.y>=base&&hop.y<=base+clearance+1e-6);
     high=std::max(high,hop.y-base);
     for(auto x:p)assert(std::isfinite(x));
     assert(hop.tick(0,idle)==p);
   }
   assert(hop.y==base&&p==idle&&std::abs(hop.t-hopTime)<dt+1e-6);
   assert(high>=.98*std::min(clearance,.122*size));
   hop.start(base,clearance,size);hop.tick(.43,idle);hop.stop();
   assert(!hop.active&&hop.y==base&&hop.tick(60,idle)==idle);
   count++;
 }
 std::cout<<count<<" hops passed, including pause, cancel, landing and height limits\n";
}
