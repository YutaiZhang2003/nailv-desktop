#pragma once
// Keep the scene controls and confirmation bar still as the camera travels.
@interface WalkStop : GalleryButton
@property BOOL current;
@end
@implementation WalkStop
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 CGFloat w=NSWidth(self.bounds),y=NSMidY(self.bounds)+(self.cell.isHighlighted?1:0);
 NSColor *ink=_current?rgb(0xfffdf4):rgb(0x543725);
 if(_current||self.hovered)
   fill(self.bounds,NSMidY(self.bounds),rgb(_current?0x52694f:0xf7e7c9));
 BOOL small=w<96;
 icon(garden::walk::symbol(garden::walk::Place(self.tag)),
      small?15:21,y,small?12:14,ink);
 label(self.title,small?24:32,y,small?12:13,_current?NSFontWeightSemibold:NSFontWeightMedium,
       ink,w-(small?31:42),true);
}
@end

// The far door is in the painting. A doorway behind the viewer is marked
// at the foot of the scene, pointing down. Keep a fixed hit area even as
// the sign opens, so the label can be clicked without chasing the pointer.
@interface WalkMarker : GalleryButton
@property BOOL behind;
-(void)pointTo:(garden::walk::Place)place title:(NSString*)title inScene:(NSSize)size;
@end
@implementation WalkMarker
-(void)pointTo:(garden::walk::Place)place title:(NSString*)title inScene:(NSSize)size{
 using namespace garden::walk;
 self.tag=place;self.title=title;self.hovered=NO;
 self.accessibilityLabel=[NSString stringWithFormat:@"前往%@",name(place)];
 // At small widths the sketchbook and the feet of the dining chair
 // almost reach the bottom edge. Keep the sign below both silhouettes.
 BOOL compact=size.width<720;
 CGFloat x=size.width/2,y=size.height-(compact?17:23),half=compact?17:22;
 if(!_behind){
   if(place==Shop)y=size.height*porch::project(0,porch::gateY).y/garden::height;
   else{x=size.width*.517;y=size.height*.541;}
 }
 self.frame=NSMakeRect(round(x)-56,round(y)-half,112,2*half);
 self.needsDisplay=YES;
}
-(void)drawRect:(NSRect)dirty{
 using namespace gallery;
 BOOL down=self.cell.isHighlighted,open=self.hovered||down||self.window.firstResponder==self;
 CGFloat x=NSMidX(self.bounds),y=NSMidY(self.bounds)+(down?1:0);
 CGFloat w=open?102:54,h=NSHeight(self.bounds)<40?26:open?33:30;
 NSRect box=NSMakeRect(x-w/2,y-h/2,w,h);
 NSColor *cream=rgb(0xfffae9);
 [NSGraphicsContext saveGraphicsState];
 auto shadow=[NSShadow new];shadow.shadowOffset=NSMakeSize(0,-1.5);
 shadow.shadowBlurRadius=4;shadow.shadowColor=[rgb(0x2b1c0c) colorWithAlphaComponent:.46];[shadow set];
 fill(box,h/2,cream);
 [NSGraphicsContext restoreGraphicsState];
 fill(NSInsetRect(box,1.75,1.75),h/2-1.75,rgb(down?0x304835:open?0x3f6045:0x52694f));
 icon(garden::walk::symbol(garden::walk::Place(self.tag)),NSMinX(box)+17,y,14,cream);
 if(open)label(self.title,NSMinX(box)+27,y,13,NSFontWeightSemibold,cream,51,true);
 icon(_behind?@"chevron.down.2":@"chevron.up.2",NSMaxX(box)-15,y,11,rgb(0xffe1a4));
}
@end

// The painted steps extend the entrance button. Neither railings nor the
// flower pots should respond. They share the sign's label and destination.
@interface WalkSteps : GalleryButton
@end
@implementation WalkSteps
-(NSView*)hitTest:(NSPoint)point{
 if(![super hitTest:point])return nil;
 const auto size=self.superview.bounds.size;
 CGPoint p={point.x*garden::walk::canvas/size.width,point.y*garden::height/(size.height-garden::footer)};
 return garden::walk::porch::onSteps(p)?self:nil;
}
-(void)drawRect:(NSRect)dirty{}
-(void)mouseEntered:(NSEvent*)event{
 self.hovered=[self hitTest:[self.superview convertPoint:event.locationInWindow fromView:nil]]!=nil;
}
-(void)setHovered:(BOOL)hovered{
 if(self.hovered==hovered)return;
 [super setHovered:hovered];[self.window invalidateCursorRectsForView:self];
}
-(BOOL)canBecomeKeyView{return NO;}
-(void)resetCursorRects{
 if(self.hovered)[super resetCursorRects];
}
@end

@interface WalkRail : NSView
@end
@implementation WalkRail
-(BOOL)isFlipped{return YES;}
-(void)drawRect:(NSRect)rect{
 using namespace gallery;
 [NSGraphicsContext saveGraphicsState];
 NSShadow *shadow=[NSShadow new];shadow.shadowOffset=NSMakeSize(0,-1);
 shadow.shadowColor=[rgb(0x462615) colorWithAlphaComponent:.32];shadow.shadowBlurRadius=6;[shadow set];
 const auto box=NSInsetRect(self.bounds,7,7);
 fill(box,NSHeight(box)/2,[rgb(0xfffbef)colorWithAlphaComponent:.96]);
 [NSGraphicsContext restoreGraphicsState];
 auto stroke=roundBox(NSInsetRect(box,.5,.5),NSHeight(box)/2);
 [rgb(0xfff7db) setStroke];[stroke stroke];
}
@end

// A brief defocus hides the cut between two different poses. Compute the
// small, filtered images once per trip, never on the animation timer.
inline NSImage *softFocus(NSImage *still){
 constexpr int w=192,h=108;
 auto bitmap=[still CGImageForProposedRect:nullptr context:nil hints:nil];
 if(!bitmap)return still;
 auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 auto c=CGBitmapContextCreate(nullptr,w,h,8,4*w,space,kCGImageAlphaPremultipliedLast);
 CGColorSpaceRelease(space);
 if(!c)return still;
 CGContextSetInterpolationQuality(c,kCGInterpolationHigh);
 CGContextDrawImage(c,CGRectMake(0,0,w,h),bitmap);
 // A separable tent filter at intermediate resolution keeps the defocused
 // frame smooth when magnified across the whole window.
 auto pixels=static_cast<uint8_t*>(CGBitmapContextGetData(c));
 std::vector<uint8_t> tmp(w*h*4);
 for(bool vertical:{false,true}){
   auto in=vertical?tmp.data():pixels,out=vertical?pixels:tmp.data();
   for(int y=0;y<h;y++)for(int x=0;x<w;x++){
     int sum[4]={};
     for(int k=-6;k<=6;k++){
       const int i=vertical?std::clamp(y+k,0,h-1)*w+x:y*w+std::clamp(x+k,0,w-1);
       for(int ch=0;ch<4;ch++)sum[ch]+=in[i*4+ch]*(7-std::abs(k));
     }
     for(int ch=0;ch<4;ch++)out[(y*w+x)*4+ch]=(sum[ch]+24)/49;
   }
 }
 auto sample=CGBitmapContextCreateImage(c);CGContextRelease(c);
 if(!sample)return still;
 auto soft=[[NSImage alloc]initWithCGImage:sample size:still.size];CGImageRelease(sample);
 return soft;
}
// An idle time change may fade over the live stage. It must never
// intercept the pointer while the new scene is already interactive.
@interface WalkLightFade : NSImageView
@end
@implementation WalkLightFade
-(NSView*)hitTest:(NSPoint)point{return nil;}
@end

@interface WalkSceneChange : NSView
@property(strong) NSImage *previous,*next,*departing,*arriving;
@property BOOL inward,turn;
@property double phase;
@end
@implementation WalkSceneChange
-(BOOL)isFlipped{return YES;}
-(BOOL)isOpaque{return YES;}
-(void)drawRect:(NSRect)dirty{
 // Full-size content views may draw outside their bounds on recent macOS.
 // The dolly must never paint over the confirmation controls.
 CGContextClipToRect(NSGraphicsContext.currentContext.CGContext,self.bounds);
 NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
 const double u=garden::ease(0,1,_phase);
 const CGFloat w=NSWidth(self.bounds),h=NSHeight(self.bounds);
 // Push through the front door or pull back out along the same line.
 // The shop and dining room face opposite ways, so turn between them.
 auto show=[&](NSImage *image,double amount,bool towards,CGFloat alpha){
   if(alpha<=0)return;
   double zoom=amount*(_turn?.132:towards?.54:.13);
   double x=_turn?(towards?-.92:-.08):-.5;
   NSRect box=NSMakeRect(w*x*zoom,-h*(_turn?.47:towards?.54:.5)*zoom,w*(1+zoom),h*(1+zoom));
   [image drawInRect:box fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
     fraction:alpha respectFlipped:YES hints:nil];
 };
 if(u<.64){
   show(_previous,u,_inward,1);
   show(_departing,u,_inward,garden::ease(.175,.488,u));
 }
 show(_arriving,1-u,!_inward,garden::ease(.36,.64,u));
 show(_next,1-u,!_inward,garden::ease(.512,.825,u));
}
@end

// Arrange the outgoing and incoming photos in the same flipped coordinate
// system as the live stage. No footer, selector, name tags or cursor baked in.
inline NSImage *walkStill(GalleryPage *page,NSArray *figures){
 const CGFloat w=NSWidth(page.bounds),h=NSHeight(page.bounds)-garden::footer;
 auto rep=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:nil pixelsWide:2*w pixelsHigh:2*h
   bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
   colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
 if(!rep)return nil;
 auto gc=[NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
 [NSGraphicsContext saveGraphicsState];
 auto c=gc.CGContext;CGContextTranslateCTM(c,0,2*h);CGContextScaleCTM(c,2,-2);
 NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
 NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
 [page drawShop:NSMakeRect(0,0,w,h)];
 for(GardenCard *card in figures){
   CGContextSaveGState(c);
   CGContextTranslateCTM(c,NSMinX(card.frame),NSMinY(card.frame));
   CGContextClipToRect(c,card.bounds);
   [card drawRect:card.bounds];CGContextRestoreGState(c);
 }
 [NSGraphicsContext restoreGraphicsState];
 return [[NSImage alloc]initWithCGImage:rep.CGImage size:NSMakeSize(w,h)];
}
