// Offline preview. Arguments: Resources, [--times/--walk/--hours/--light/--dining/--tea/--cake] stills folder OR --detail/--piano audio.wav.
// Stream RGBA at 30 fps on stdout. Never activate a window or play audio.
#import "Characters.hpp"
#include <cassert>

// Window-local coordinates. Draw the pointer only into the exported frames.
static NSPoint pointerAt(int frame){
 auto key=[](double x,double depth,double height){
   auto q=garden::piano::rail(x,depth,height);
   auto o=garden::origin(false);
   return NSMakePoint((o.x+.5*q.x)*1000/garden::width,(o.y+.5*q.y)*563/garden::height);
 };
 struct Stop{int at;NSPoint p;};
 const Stop stops[]={{0,{458,337}},{12,{458,337}},{33,{134,319}},{76,{134,319}},
  {96,{470,325}},{104,{470,325}},{124,{810,370}},{158,{810,370}},
  {171,{685,371}},{178,{685,371}},{199,key(17,.7,-4)},{213,key(17,.7,-4)},
  {224,key(18.5,.24,0)},{240,key(18.5,.24,0)},{261,{816,363}},{305,{816,363}},
  {328,{918,602}}};
 Stop a=stops[0];
 for(auto b:stops){
   if(frame<b.at){
     double t=garden::ease(a.at,b.at,frame);
     return {a.p.x+(b.p.x-a.p.x)*t,a.p.y+(b.p.y-a.p.y)*t};
   }
   a=b;
 }
 return a.p;
}

static void drawPointer(NSGraphicsContext *context,NSPoint p,BOOL over,int clicked){
 [NSGraphicsContext saveGraphicsState];
 NSGraphicsContext.currentContext=context;
 if(clicked>=0&&clicked<12){
   CGFloat r=9+clicked*1.45;
   auto ring=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(p.x-r,p.y-r,2*r,2*r)];
   [[gallery::sun() colorWithAlphaComponent:1-clicked/12.]setStroke];
   ring.lineWidth=3;[ring stroke];
 }
 // NSCursor.image can be empty without an active window server cursor.
 // Paint only the exported pointer, leaving the live cursor to AppKit.
 static const garden::Shape arrow("M0 0 L0 19 L4.6 14.5 L8.4 22.6 L12 20.9 L8.3 13 L15.1 13 Z");
 static const garden::Shape hand(
   "M-2 12 L-2 2 Q-2 0 0 0 Q2 0 2 2 L2 8 Q4 6 6 8.5 Q8 7.5 10 10 "
   "Q14 9 14 13 L14 16 Q14 21 11.5 23 L11.5 24 L1 24 L1 22.5 "
   "L-6.7 14 Q-8 11 -5 11 L-2 13 Z M2 8 L2 12 M6 8.5 L6 12 M10 10 L10 13");
 auto c=context.CGContext;
 CGContextSaveGState(c);
 CGContextTranslateCTM(c,p.x,p.y);
 CGFloat scale=(clicked>=0&&clicked<4)?.92:1.06;
 CGContextScaleCTM(c,scale,-scale);
 CGContextSetLineJoin(c,kCGLineJoinRound);CGContextSetLineCap(c,kCGLineCapRound);
 CGContextSetLineWidth(c,over?1.4:1.8);
 CGContextSetFillColorWithColor(c,(over?NSColor.whiteColor:gallery::rgb(0x201d19)).CGColor);
 CGContextSetStrokeColorWithColor(c,(over?gallery::rgb(0x201d19):NSColor.whiteColor).CGColor);
 CGContextAddPath(c,over?hand.p:arrow.p);
 CGContextDrawPath(c,kCGPathFillStroke);
 CGContextRestoreGState(c);
 [NSGraphicsContext restoreGraphicsState];
}

// Two close-ups of the same animated layers, without the picker chrome.
// The soundtrack and the key poses share exactly the same score clock.
static int details(NSString *dir,NSString *track,bool pianoOnly){
 auto scene=gallery::art(dir,@"seaside.png"),clean=gallery::art(dir,@"seaside-clean.png");
 if(!scene.valid||!clean.valid||![garden::piano::wave() writeToFile:track atomically:YES])return 1;
 constexpr int w=1440,h=864,split=618;
 auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
     bytesPerRow:w*4 bitsPerPixel:32];
 for(int j=0;j<round(garden::piano::period*30);j++)@autoreleasepool{
   double t=j/30.;
   auto gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
   auto ctx=gc.CGContext;
   CGContextTranslateCTM(ctx,0,h);CGContextScaleCTM(ctx,1,-1);
   [NSGraphicsContext saveGraphicsState];
   NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:ctx flipped:YES];
   NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
   for(bool tea:{true,false}){
     if(tea&&pianoOnly)continue;
     CGContextSaveGState(ctx);
     if(pianoOnly){
       // Redraw the curves at 4x without magnifying a recording of the UI.
       CGContextScaleCTM(ctx,4,4);
       CGContextTranslateCTM(ctx,-320,-397);
     }else{
       CGContextClipToRect(ctx,CGRectMake(tea?0:split,0,tea?split:w-split,h));
       CGContextTranslateCTM(ctx,tea?-13:split-21,tea?8:-17);
       CGFloat scale=tea?.895:1.185;
       CGContextScaleCTM(ctx,scale,scale);
     }
     garden::picture(scene,tea);
     garden::render(ctx,scene,clean,tea,tea?fmod(t,garden::cycle):t,false,false,false,0,0,0);
     CGContextRestoreGState(ctx);
   }
   if(!pianoOnly){
     garden::color(ctx,0xfff8e8);CGContextFillRect(ctx,CGRectMake(split-3,0,6,h));
   }
   [NSGraphicsContext restoreGraphicsState];
   if(fwrite(rep.bitmapData,1,w*h*4,stdout)!=(size_t)w*h*4)return 1;
 }
 return 0;
}

static int preview(NSString *dir,NSString *out,garden::Daypart part,bool tour){
   auto panel=[[CharacterPicker alloc]initWithIndex:gallery::catalog(dir) folder:dir
         active:tour?@"nailv":nil room:NSMakeSize(1200,800) daylight:part];
   assert(panel.seaside&&panel.selected<0);
   // This close-up tour follows the watering can and the piano keys.
   [panel visit:garden::walk::Shop animated:NO];
   panel.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
   auto page=panel.contentView;
   [page layoutSubtreeIfNeeded];
   const NSRect rect=page.bounds;
   int w=NSWidth(rect)*2,h=NSHeight(rect)*2;
   fprintf(stderr,"Video %dx%d RGBA, 30 fps\n",w,h);
   NSBitmapImageRep *rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
     bytesPerRow:w*4 bitsPerPixel:32];
   rep.size=rect.size;
   int began[2]={-1,-1},click=-30;
   for(int j=0;j<(tour?154:355);j++)@autoreleasepool{
     ((GalleryPage*)page).seaTime=j/30.;
     NSPoint pos=pointerAt(j);
     if(tour&&(part==garden::Daypart::Afternoon||part==garden::Daypart::Night))
       pos.x=NSWidth(rect)-pos.x;
     [panel sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved
        location:[page convertPoint:pos toView:nil] modifierFlags:0 timestamp:j/30.
        windowNumber:panel.windowNumber context:nil eventNumber:j clickCount:0 pressure:0]];
     auto hit=[page hitTest:[page convertPoint:pos toView:page.superview]];
     if(j==64||j==293){
       assert([hit isKindOfClass:GardenCard.class]&&((GardenCard*)hit).hovered);
       [(GardenCard*)hit performClick:nil];click=j;
     }
     // Scrub the visual part of the two taps only. The offline exporter
     // does not submit any audio to an output device.
     if(j==204||j==229){
       assert(hit==panel.pianist&&panel.pianist.litKey&&panel.selected==0);
       panel.pianist.struck=panel.pianist.litKey;click=j;
     }
     if(panel.pianist.struck){
       panel.pianist.pressure=garden::ease(9,4,j-click);
       if(j-click>=9)panel.pianist.struck=0;
     }
     panel.confirm.hovered=hit==panel.confirm;
     for(GardenCard *tile in panel.cards){
       int &start=began[tile.tag];
       if(!tile.previewing){start=-1;continue;}
       if(start<0)start=j;
       tile.elapsed=fmod((j-start)/30.,tile.tea?garden::cycle:garden::piano::period);
     }
     NSGraphicsContext *gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
     // The page is flipped. Restore the bitmap's bottom-left origin before
     // drawing the native cursor image with its top-left hotspot.
     CGContextSaveGState(gc.CGContext);
     [page displayRectIgnoringOpacity:rect inContext:gc];
     CGContextRestoreGState(gc.CGContext);
     drawPointer(gc,{pos.x,NSHeight(rect)-pos.y},[hit isKindOfClass:NSButton.class],j-click);
     if(tour?j==0:(j==0||j==54||j==67||j==96||j==148||j==207||j==232||j==295||j==333)){
       NSString *name=tour?[NSString stringWithFormat:@"海边花店-%@.png",garden::periodName(part)]:
                            [NSString stringWithFormat:@"preview-%03d.png",j];
       if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
           writeToFile:[out stringByAppendingPathComponent:name] atomically:YES])return 1;
     }
     if(fwrite(rep.bitmapData,1,w*h*4,stdout)!=(size_t)w*h*4)return 1;
   }
   [panel close];
   return 0;
}

// Scrub the actual panel offscreen at 30 fps. Only the cursor is overlaid.
// Keep the locked pet across both doors, the return walk and a direct jump.
static int walkFilm(NSString *dir,NSString *out){
 auto panel=[[CharacterPicker alloc]initWithIndex:gallery::catalog(dir) folder:dir active:nil
                      room:NSMakeSize(1200,800) daylight:garden::Daypart::Afternoon];
 assert(panel.rail&&panel.selected<0&&panel.pianist.place==garden::walk::Entrance);
 panel.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
 auto page=(GalleryPage*)panel.contentView;
 [page layoutSubtreeIfNeeded];
 const auto rect=page.bounds;
 const int w=2*NSWidth(rect),h=2*NSHeight(rect);
 fprintf(stderr,"Walk %dx%d RGBA, 30 fps\n",w,h);
 auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
     bytesPerRow:w*4 bitsPerPixel:32];
 rep.size=rect.size;
 struct Stop{int at;NSPoint p;};
 const CGFloat flower=garden::walk::deckX(true)*NSWidth(rect)/garden::walk::canvas;
 const CGFloat cameraX=NSWidth(rect)-flower;
 // Hover each sign long enough to read it before clicking. End with a
 // direct jump from the porch to the dining room using the rail.
 const Stop path[]={{0,{432,264}},{12,{432,264}},{28,{flower,234}},{98,{flower,234}},
    {119,{cameraX,242}},{150,{cameraX,242}},{164,{527,361}},{205,{527,361}},
    {244,{498,272}},{268,{156,300}},{400,{156,300}},{423,{527,545}},{466,{527,545}},
    {486,{313,322}},{533,{313,322}},{553,{686,443}},{599,{686,443}},
    {617,{527,545}},{660,{527,545}},{682,{544,310}},{726,{544,310}},
    {748,{607,36}},{830,{607,36}},{864,{893,604}}};
 auto pointer=[](const auto &stops,int j){
   auto last=stops[0];
   for(auto s:stops){
     if(j<s.at){
       double k=garden::ease(last.at,s.at,j);
       return NSMakePoint(last.p.x+(s.p.x-last.p.x)*k,last.p.y+(s.p.y-last.p.y)*k);
     }
     last=s;
   }
   return last.p;
 };
 // Read a new take only on selection or arrival. The bundled recordings
 // and the piano render share the same mono PCM16 layout.
 NSData *phrase=nil;
 constexpr int rate=garden::piano::sampleRate,frames=900;
 auto track=[NSMutableData dataWithLength:2*(frames*rate/30)];
 int click=-100,cameraFrame=-100,began[2]={-1,-1};
 for(int j=0;j<frames;++j)@autoreleasepool{
   page.seaTime=j/30.;
   if(panel.travel){
     panel.travel.phase=(j-cameraFrame)/16.5;panel.travel.needsDisplay=YES;
     if(panel.travel.phase>=1)[panel endTravel];
   }
   NSPoint pos=pointer(path,j);
   [panel sendEvent:[NSEvent mouseEventWithType:NSEventTypeMouseMoved
       location:[page convertPoint:pos toView:nil] modifierFlags:0 timestamp:j/30.
       windowNumber:panel.windowNumber context:nil eventNumber:j clickCount:0 pressure:0]];
   auto hit=[page hitTest:[page convertPoint:pos toView:page.superview]];
   for(WalkStop *stop in panel.rail.subviews)stop.hovered=hit==stop;
   if(j==174||j==448||j==640||j==707||j==775){
     using namespace garden::walk;
     Place to=j==174||j==640?Shop:j==707?Entrance:Dining;
     if(j==775)assert(hit==panel.rail.subviews[Dining]);
     else assert(hit==(j==174||j==707?panel.threshold:panel.nearDoor));
     assert(((GalleryButton*)hit).hovered&&((GalleryButton*)hit).tag==to);
     [(GalleryButton*)hit performClick:nil];
     assert(page.place==to&&panel.selected==(j==448?0:1)&&panel.confirm.enabled);
     [panel.camera invalidate];phrase=nil;cameraFrame=click=j;began[0]=began[1]=-1;
   }
   if(j==35||j==126||j==274||j==560){
     assert([hit isKindOfClass:GardenCard.class]&&((GardenCard*)hit).hovered);
     [(GardenCard*)hit performClick:nil];click=j;
     auto card=(GardenCard*)hit;
     double cue=garden::walk::selectionCue(page.place,card.tea,card.elapsed);
     began[panel.selected]=j-int(round(30*cue));
     phrase=nil;
   }
   if(j==122)assert(panel.selected==0&&panel.pianist.hovered&&page.place==garden::walk::Entrance);
   if(j==274)assert(hit==panel.cards[0]&&panel.selected==0&&page.place==garden::walk::Shop);
   if(j==560)assert(hit==panel.pianist&&panel.selected==1&&page.place==garden::walk::Dining);
   if(j==889)assert(hit==panel.confirm&&panel.selected==1&&page.place==garden::walk::Dining);
   panel.confirm.hovered=hit==panel.confirm;
   for(GardenCard *tile in panel.cards){
     int &start=began[tile.tag];
     if(!tile.previewing||panel.travel){start=-1;continue;}
     if(start<0)start=j;
     tile.elapsed=fmod((j-start)/30.,tile.tea||page.place!=garden::walk::Shop?garden::cycle:garden::piano::period);
   }
   if(!panel.travel&&panel.selected>=0){
     if(!phrase){
       auto card=(GardenCard*)panel.cards[panel.selected];
       phrase=[panel recordingFor:card];
       if(phrase.length<=44||memcmp((const char*)phrase.bytes+36,"data",4))return 1;
       fprintf(stderr,"frame %d, %s, cue %.3fs\n",j,
               garden::walk::activity(page.place,card.tea).UTF8String,(j-began[panel.selected])/30.);
     }
     int at=j*rate/30,n=(j+1)*rate/30-at;
     NSUInteger offset=44+2*(at-began[panel.selected]*rate/30);
     if(offset<phrase.length)memcpy((uint8_t*)track.mutableBytes+2*at,
         (const uint8_t*)phrase.bytes+offset,std::min<NSUInteger>(2*n,phrase.length-offset));
   }
   auto gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
   CGContextSaveGState(gc.CGContext);
   [page displayRectIgnoringOpacity:rect inContext:gc];CGContextRestoreGState(gc.CGContext);
   if(j==0||j==122||j==311||j==520||j==587||j==170||j==440||j==630||j==700){
     NSString *f=j==0?@"花店门口":j==122?@"理花与拍照":j==311?@"海边花店":j==520?@"一起喝下午茶":
       j==587?@"餐桌下的双脚":((WalkMarker*)hit).title;
     if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
       writeToFile:[out stringByAppendingPathComponent:[f stringByAppendingPathExtension:@"png"]] atomically:YES])return 1;
   }
   drawPointer(gc,{pos.x,NSHeight(rect)-pos.y},[hit isKindOfClass:NSButton.class],j-click);
   if(fwrite(rep.bitmapData,1,w*h*4,stdout)!=(size_t)w*h*4)return 1;
 }
 [panel close];
 return [track writeToFile:[out stringByAppendingPathComponent:@"walk.s16le"] atomically:YES]?0:1;
}
// Compare all cameras at rest with exactly the same selection and appearance.
static int hours(NSString *dir,NSString *out,bool artOnly){
 using garden::Daypart;
 using namespace garden::walk;
 for(auto time:{Daypart::Morning,Daypart::Afternoon,Daypart::Evening,Daypart::Night})@autoreleasepool{
   auto panel=[[CharacterPicker alloc]initWithIndex:gallery::catalog(dir) folder:dir active:nil
         room:NSMakeSize(1200,800) daylight:time];
   if(!panel.rail)return 1;
   panel.appearance=[NSAppearance appearanceNamed:NSAppearanceNameAqua];
   auto page=panel.contentView;
   const NSRect rect=page.bounds;
   for(auto place:{Entrance,Shop,Dining})@autoreleasepool{
     [panel visit:place animated:NO];
     [page layoutSubtreeIfNeeded];
     NSBitmapImageRep *rep=nil;
     if(artOnly){
       for(GardenCard *card in panel.cards)card.traveling=YES;
       auto still=walkStill((GalleryPage*)page,panel.cards);
       for(GardenCard *card in panel.cards)card.traveling=NO;
       auto bitmap=[still CGImageForProposedRect:nullptr context:nil hints:nil];
       if(!bitmap)return 1;
       rep=[[NSBitmapImageRep alloc]initWithCGImage:bitmap];
     }else{
       rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:NSWidth(rect)*2
           pixelsHigh:NSHeight(rect)*2 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
           colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
       rep.size=rect.size;
       [page displayRectIgnoringOpacity:rect inContext:[NSGraphicsContext graphicsContextWithBitmapImageRep:rep]];
     }
     auto file=[NSString stringWithFormat:@"%@-%@.png",name(place),garden::periodName(time)];
     if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
           writeToFile:[out stringByAppendingPathComponent:file] atomically:YES])return 1;
   }
   [panel close];
 }
 return 0;
}
// One bit per additional source. Export actual dining renders, the lamp
// positions and the same light field sampled on a horizontal plane at
// table height. No clock overrides, menus or diagnostic controls in-app.
static int diningStudy(NSString *dir,NSString *out){
 using namespace garden::diningLight;
 using garden::Daypart;
 auto original=gallery::art(dir,@"teatime.png");
 if(!original.valid)return 1;
 NSMutableArray *sources=[NSMutableArray array];
 for(auto &lamp:lamps){
   auto p=lamp.position;
   NSMutableArray *field=[NSMutableArray array];
   for(int j=0;j<96;++j)for(int i=0;i<96;++i){
     garden::diningLight::Point sample={-7.2f+(i+.5f)*.1f,(j+.5f)*.1f,top};
     [field addObject:@(lround(10000*strength(lamp,{sample})))];
   }
   [sources addObject:@{@"id":@(lamp.id),@"xyz":@[@(p.x),@(p.y),@(p.z)],@"field":field}];
 }
 auto positions=@{@"sources":sources,@"height":@(top),@"camera":@[@(camera.x),@(camera.y),@(camera.z)],
                  @"pendant":@[@(pendant.x),@(pendant.y),@(pendant.z)]};
 auto data=[NSJSONSerialization dataWithJSONObject:positions options:0 error:nil];
 if(![data writeToFile:[out stringByAppendingPathComponent:@"lights.json"] atomically:YES])return 1;
 for(auto time:{Daypart::Evening,Daypart::Night})for(unsigned mask=0;mask<=All;mask++)@autoreleasepool{
   auto plate=garden::walk::lightRoom(original,garden::walk::Dining,time,false,nil,mask);
   auto bitmap=[plate CGImageForProposedRect:nullptr context:nil hints:nil];
   if(!bitmap)return 1;
   auto rep=[[NSBitmapImageRep alloc]initWithCGImage:bitmap];
   auto file=[NSString stringWithFormat:@"%@-%02u.png",garden::periodName(time),mask];
   if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
         writeToFile:[out stringByAppendingPathComponent:file] atomically:YES])return 1;
 }
 return 0;
}

// The close-up uses the live dining layers and the same timing as a lock
// from rest. One cycle includes the pause after the rim moves away.
static int teatimeStudy(NSString *dir,NSString *out,bool tea){
 using namespace garden::walk;
 auto art=gallery::art(dir,@"teatime.png");
 if(!art.valid)return 1;
 const int w=tea?1008:1152,h=tea?864:960;
 auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:w pixelsHigh:h
     bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
     bytesPerRow:4*w bitsPerPixel:32];
 for(int j=0;j<lround(30*garden::cycle);j++)@autoreleasepool{
   auto gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
   auto c=gc.CGContext;
   CGContextTranslateCTM(c,0,h);CGContextScaleCTM(c,3,-3);CGContextTranslateCTM(c,tea?-440:-1088,tea?-310:-324);
   [NSGraphicsContext saveGraphicsState];
   NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
   NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
   gallery::draw(art,NSMakeRect(0,0,canvas,garden::height));
   dining(c,art,tea,true,true,j/30.,false);
   [NSGraphicsContext restoreGraphicsState];
   NSString *still=nil;
   if(tea)still=j==29?@"低头吹茶.png":j==50?@"轻啜.png":nil;
   else still=j==24?@"探身张嘴.png":j==35?@"咬下草莓.png":j==55?@"眯眼品尝.png":j==102?@"再来一口.png":nil;
   if(still){
     auto file=[out stringByAppendingPathComponent:still];
     if(![[rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES])return 1;
   }
   if(fwrite(rep.bitmapData,1,w*h*4,stdout)!=(size_t)w*h*4)return 1;
 }
 return 0;
}

int main(int argc,char **argv){
 @autoreleasepool{
   assert(argc==3||argc==4);
   [NSApplication.sharedApplication setActivationPolicy:NSApplicationActivationPolicyProhibited];
   auto root=[NSString stringWithUTF8String:argv[1]],out=[NSString stringWithUTF8String:argv[2]];
   auto dir=[root stringByAppendingPathComponent:@"Characters"];
   if(argc==3)return preview(dir,out,garden::localDaypart(),false);
   auto file=[NSString stringWithUTF8String:argv[3]];
   if([out isEqual:@"--hours"]||[out isEqual:@"--light"])return hours(dir,file,[out isEqual:@"--light"]);
   if([out isEqual:@"--dining"])return diningStudy(dir,file);
   if([out isEqual:@"--walk"])return walkFilm(dir,file);
   if([out isEqual:@"--tea"]||[out isEqual:@"--cake"])return teatimeStudy(dir,file,[out isEqual:@"--tea"]);
   if([out isEqual:@"--times"]){
     // Four separate openings, never an in-app clock override.
     using garden::Daypart;
     for(auto p:{Daypart::Morning,Daypart::Afternoon,Daypart::Evening,Daypart::Night})
       @autoreleasepool{if(preview(dir,file,p,true))return 1;}
     return 0;
   }
   bool solo=[out isEqual:@"--piano"];
   if(!solo&&![out isEqual:@"--detail"])return 1;
   return details(dir,file,solo);
 }
}
