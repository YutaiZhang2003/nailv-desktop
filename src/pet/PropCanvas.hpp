#pragma once
#import <AppKit/AppKit.h>

namespace tea::props {
inline NSColor *color(NSString *hex){
 unsigned rgba=(unsigned)strtoul(hex.UTF8String+1,nullptr,16);
 if(hex.length==5){
   unsigned n=rgba;rgba=0;
   for(int i=0;i<4;i++)rgba|=((n>>(4*i))&15)*17<<(8*i);
 }else if(hex.length==7)rgba=(rgba<<8)|255;
 return [NSColor colorWithSRGBRed:(rgba>>24)/255. green:((rgba>>16)&255)/255.
     blue:((rgba>>8)&255)/255. alpha:(rgba&255)/255.];
}
inline void gradient(CGContextRef c,NSDictionary *paint){
 NSArray *axis=paint[@"axis"];
 NSMutableArray *colors=[NSMutableArray array];
 std::vector<CGFloat> locations;
 for(NSArray *stop in paint[@"stops"]){
   locations.push_back([stop[0] doubleValue]);[colors addObject:(__bridge id)color(stop[1]).CGColor];
 }
 auto space=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
 auto g=CGGradientCreateWithColors(space,(__bridge CFArrayRef)colors,locations.data());
 CGContextSaveGState(c);CGContextClip(c);
 auto v=[&](int i){return [axis[i] doubleValue];};
 auto flags=kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation;
 if(axis.count==4)CGContextDrawLinearGradient(c,g,{v(0),v(1)},{v(2),v(3)},flags);
 else CGContextDrawRadialGradient(c,g,{v(0),v(1)},v(2),{v(3),v(4)},v(5),flags);
 CGContextRestoreGState(c);CGGradientRelease(g);CGColorSpaceRelease(space);
}
inline void path(CGContextRef c,NSArray *segments){
 CGMutablePathRef p=CGPathCreateMutable();
 for(NSArray *s in segments){
   auto v=[&](int i){return [s[i] doubleValue];};
   switch([s[0] characterAtIndex:0]){
    case 'M':CGPathMoveToPoint(p,nullptr,v(1),v(2));break;
    case 'L':CGPathAddLineToPoint(p,nullptr,v(1),v(2));break;
    case 'Q':CGPathAddQuadCurveToPoint(p,nullptr,v(1),v(2),v(3),v(4));break;
    case 'C':CGPathAddCurveToPoint(p,nullptr,v(1),v(2),v(3),v(4),v(5),v(6));break;
    case 'R':CGPathAddRoundedRect(p,nullptr,CGRectMake(v(1),v(2),v(3),v(4)),v(5),v(5));break;
    case 'E':{
      auto tr=CGAffineTransformMake(v(3),0,0,v(4),v(1),v(2));
      CGPathAddArc(p,&tr,0,0,1,v(5),v(6),[s[7] boolValue]);break;
    }
    case 'Z':CGPathCloseSubpath(p);break;
   }
 }
 CGContextBeginPath(c);CGContextAddPath(c,p);CGPathRelease(p);
}
// The coordinate system matches the artist's 880 × 1540 canvas, positive Y down.
inline void draw(CGContextRef c,NSArray *commands,int w,int h){
 CGContextTranslateCTM(c,0,h);CGContextScaleCTM(c,w/880.,-h/1540.);
 CGContextSetLineCap(c,kCGLineCapRound);CGContextSetLineJoin(c,kCGLineJoinRound);
 for(NSArray *args in commands){
   auto v=[&](int i){return [args[i] doubleValue];};
   NSString *op=args.firstObject;
   if([op isEqual:@"translate"])CGContextTranslateCTM(c,v(1),v(2));
   else if([op isEqual:@"rotate"])CGContextRotateCTM(c,v(1));
   else if([op isEqual:@"scale"])CGContextScaleCTM(c,v(1),v(2));
   else if([op isEqual:@"save"])CGContextSaveGState(c);
   else if([op isEqual:@"restore"])CGContextRestoreGState(c);
   else if([op isEqual:@"path"]){
     CGContextSetAlpha(c,v(1));path(c,args[4]);
     if(v(3)>0){
       CGContextSetLineWidth(c,v(3));CGContextSetStrokeColorWithColor(c,color(args[2]).CGColor);CGContextStrokePath(c);
     }else if([args[2]isKindOfClass:NSDictionary.class])gradient(c,args[2]);
     else{CGContextSetFillColorWithColor(c,color(args[2]).CGColor);CGContextFillPath(c);}
   }else if([op isEqual:@"label"]){
     CGContextSaveGState(c);CGContextSetAlpha(c,v(1));
     auto attrs=@{NSFontAttributeName:[NSFont systemFontOfSize:v(6) weight:NSFontWeightSemibold],NSForegroundColorAttributeName:color(args[2])};
     NSString *s=args[3];NSSize size=[s sizeWithAttributes:attrs];
     CGContextTranslateCTM(c,v(4),v(5));CGContextScaleCTM(c,MIN(1.,v(7)/MAX(1.,size.width)),1.);
     [NSGraphicsContext saveGraphicsState];
     NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithCGContext:c flipped:YES];
     [s drawAtPoint:NSMakePoint(-size.width*.5,-size.height*.5) withAttributes:attrs];
     [NSGraphicsContext restoreGraphicsState];CGContextRestoreGState(c);
   }
 }
}
}
