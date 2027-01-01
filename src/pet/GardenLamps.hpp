#pragma once

// Coordinates match the painted flower shop. The same anchors drive the
// fixtures, the light on nearby materials and the shadows on the floor.
namespace garden::light::lamps {
constexpr CGPoint wall{545,248}, reading{1157,301}, keys{1515,350}, lantern{523,648};

// The unlit pigment supplies the local colour. Light falls from a shade
// onto the nearest surface and then spreads sideways across the boards.
inline RGB bounce(RGB pigment,RGB ambient,float x,float y,float bright,bool night,float visibility){
 // The lampshades limit spill above the bulbs. The beams spread onto
 // the gramophone, chair and piano as they reach the floor.
 float shelves=zone(x-83,y-432,224,396);
 auto cone=[&](CGPoint lamp,float aim,float drop,float spread){
   float dy=y-lamp.y;
   return zone(x-lamp.x-aim,dy-drop,spread+.31f*std::max(0.f,dy),drop+156)*
          fade(-78,45,dy);
 };
 float music=cone(wall,-38,116,168);
 float chair=cone(reading,16,148,180);
 float piano=cone(keys,39,154,183);
 float near=zone(x-lantern.x,y-lantern.y-17,244,189);
 float direct=sat(shelves+music+chair+piano+near);

 // Grazing light reflected in the floor. Keep a cooler path between
 // the doorposts and let the two pools meet on the woven mat.
 float boards=zone(x-461,y-562,319,125)+zone(x-1194,y-615,341,135);
 float mat=zone(x-813,y-824,638,242);
 float beam=zone(x-853,y-101,801,112);
 float spill=sat(.58f*boards+.79f*mat+.41f*beam);
 float light=sat(direct+spill);

 // Draw the local colour from the paint. The original colour is still
 // visible in the wells of the basket weave and under the piano bench.
 RGB lamp=night?RGB{1.09,.88,.605}:RGB{1.04,.952,.799};
 float power=night?.86f+.14f*bright:.85f+.12f*bright;
 RGB lit=pigment*lamp*power;
 // Daylight still reaches the two walls in the evening. Keep the
 // reflected colour on the plaster and curtains, clear of the seascape.
 float warm=night?0:sat(zone(x-368,y-318,510,550)+zone(x-1448,y-336,474,577)+
                         .63f*zone(x-832,y-142,758,179));
 float weight=(light*(night?.96f:.84f)+.42f*warm*(1-light))*(.82f+.18f*visibility);
 RGB result=mix(ambient,lit,weight)*(.92f+.08f*visibility);
 float reflected=zone(x-lantern.x-6,y-lantern.y-78,161,38)+
    zone(x-reading.x-35,y-reading.y+5,148,125)*.30f+
    zone(x-wall.x,y-wall.y+10,108,144)*.51f;
 // The floor lantern grazes the boards. Preserve contact shadows under
 // the flower stool, piano feet and the shoes of both actors.
 float contact=zone(x-376,y-845,92,17)+zone(x-266,y-833,77,15)+
      zone(x-1492,y-853,93,20)+zone(x-1598,y-893,107,20);
 float energy=(.47f*direct+.24f*spill+.68f*reflected+.23f*warm)*(1-.88f*sat(contact));
 return expose(result,{1,.71,.42},energy*visibility*(.29f+.71f*midtone(result)));
}

// Each quadrant of the 1254 px transparent painting contains one fixture.
// Anchor it by the bulb (or by the foot on the piano), in room coordinates.
// The page and the empty plate share the same painting and placement.
constexpr size_t cell=627;
inline bool valid(CGImageRef sheet){
 return sheet&&CGImageGetWidth(sheet)==2*cell&&CGImageGetHeight(sheet)==2*cell;
}
inline void paint(CGContextRef c,CGImageRef sheet,CGPoint pivot,CGPoint at,double scale,double tilt=0){
 const CGFloat x=pivot.x<cell?0:cell,y=pivot.y<cell?0:cell;
 auto tile=CGImageCreateWithImageInRect(sheet,CGRectMake(x,y,cell,cell));
 if(!tile)return;
 CGContextSaveGState(c);
 // Keep a hint of the cool brown ink in the room painting, even on
 // thin fittings that are barely a pixel wide at the smallest scale.
 CGContextSetShadowWithColor(c,{.35,-.6},1.15,[NSColor colorWithSRGBRed:.24 green:.09 blue:.16 alpha:.47].CGColor);
 CGContextTranslateCTM(c,at.x,at.y);
 CGContextRotateCTM(c,tilt);
 CGContextScaleCTM(c,scale,-scale);
 CGContextDrawImage(c,CGRectMake(x-pivot.x,pivot.y-y-cell,cell,cell),tile);
 CGContextRestoreGState(c);
 CGImageRelease(tile);
}

inline void pool(CGContextRef c,CGPoint p,double rx,double ry,unsigned tint,double power,
                 CGBlendMode mode=kCGBlendModeScreen){
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,mode);
 CGContextTranslateCTM(c,p.x,p.y);CGContextScaleCTM(c,rx,ry);
 glow(c,0,0,1,tint,power);
 CGContextRestoreGState(c);
}

// The wall, reading and piano lamps are part of the room at every hour.
// Only the light they emit and the portable lantern depend on the switch.
inline void draw(CGContextRef c,Daypart time,CGImageRef sheet){
 const bool night=time==Daypart::Night,lit=night||time==Daypart::Evening;
 CGContextSaveGState(c);
 CGContextSetBlendMode(c,kCGBlendModeNormal);
 CGContextSetInterpolationQuality(c,kCGInterpolationHigh);

 // Hide the strips under the wooden lips. Only their light spills
 // through the foliage, so the painted edges remain uninterrupted.
 constexpr CGPoint shelves[]={{63,238},{157,246},{151,403},{43,440},{31,527}};
 if(lit)for(CGPoint p:shelves){
   pool(c,p,43,10,0xffd989,night?.54:.38);
   pool(c,{p.x,p.y+24},55,62,0xffad4b,night?.31:.19);
 }
 if(valid(sheet)){
   // The shadow of the round backplate falls on the timber upright.
   CGPoint bulb{wall.x-9,wall.y-3};
   if(lit)pool(c,bulb,74,83,0xff9f3e,night?.36:.24);
   pool(c,{bulb.x+39,bulb.y-20},18,24,0x552f42,lit?.68:.42,kCGBlendModeMultiply);
   paint(c,sheet,{258,417},bulb,.171);
   if(lit){
     pool(c,bulb,30,18,0xffbe6c,.62,kCGBlendModeMultiply);
     glassBulb(c,bulb,.59);
   }else{
     // The source glass has a painted hot spot. In daylight it reflects
     // the window instead, without casting amber light on the wall.
     pool(c,bulb,20,16,0x7897bf,.68,kCGBlendModeMultiply);
   }

   // The chair arm masks the lower part of the standard lamp.
   if(lit)pool(c,{reading.x,reading.y+8},80,74,0xffa040,night?.32:.18);
   CGContextSaveGState(c);
   piano::quad(c,{1080,205},{1230,205},{1230,440},{1080,455});
   CGContextClip(c);
   paint(c,sheet,{940,113},reading,.475);
   CGContextRestoreGState(c);
   if(lit){
     pool(c,reading,54,47,0xffd884,.51,kCGBlendModeMultiply);
     pool(c,{reading.x,reading.y-3},58,49,0xffca6a,.8);
   }

   // Tilt the oval foot with the top of the piano, beside the hydrangeas.
   CGPoint foot{keys.x+8,keys.y+42};
   if(lit)pool(c,{foot.x+1,foot.y-5},66,58,0xffaa42,night?.28:.18);
   pool(c,{foot.x+1,foot.y+3},26,7,0x662a30,lit?.97:.63,kCGBlendModeMultiply);
   paint(c,sheet,{309,1086},foot,.155,.075);
   if(lit)pool(c,{foot.x+2,foot.y-19},51,11,0xffbc44,.56);
 }
 if(lit&&valid(sheet)){
   // A tight contact shadow under the reservoir, a much wider spill
   // across the wood, and a reflection towards the viewer.
   CGPoint light{lantern.x,lantern.y+17};
   pool(c,{light.x,light.y+46},108,23,0xffa83b,.35);
   pool(c,{light.x+3,light.y+63},36,69,0xffc461,.18);
   pool(c,light,86,73,0xff9e32,night?.31:.2);
   pool(c,{light.x+3,light.y+35},51,11,0x57293c,.87,kCGBlendModeMultiply);
   pool(c,{light.x,light.y+34},29,6,0x482337,.91,kCGBlendModeMultiply);
   paint(c,sheet,{943,1018},light,.237);
   pool(c,light,38,33,0xffbe6c,.68,kCGBlendModeMultiply);
   glassBulb(c,light,.73);
 }
 CGContextRestoreGState(c);
}
} // namespace garden::light::lamps
