#pragma once
#import <AppKit/AppKit.h>

// The buttons and the Metal view share the pet's non-activating panel.
// Only a button's own frame is interactive over transparent pixels.
@interface PetShortcut : NSButton
@property(nonatomic) BOOL hovered;
-(instancetype)initWithSymbol:(NSString*)symbol label:(NSString*)label target:(id)target action:(SEL)action;
@end

@implementation PetShortcut
-(instancetype)initWithSymbol:(NSString*)symbol label:(NSString*)label target:(id)target action:(SEL)action {
 if((self=[super initWithFrame:NSZeroRect])){
   self.title=@"";
   self.image=[NSImage imageWithSystemSymbolName:symbol accessibilityDescription:label];
   self.bordered=NO;self.imagePosition=NSImageOnly;
   self.target=target;self.action=action;self.toolTip=label;
   self.accessibilityLabel=label;
   self.wantsLayer=YES;self.hidden=YES;
 }
 return self;
}
-(BOOL)acceptsFirstMouse:(NSEvent*)event{return YES;}
-(BOOL)mouseDownCanMoveWindow{return NO;}
-(void)resetCursorRects{[self addCursorRect:self.bounds cursor:NSCursor.pointingHandCursor];}
-(void)setHovered:(BOOL)value {
 if(value!=_hovered){_hovered=value;self.needsDisplay=YES;}
}
-(void)drawRect:(NSRect)dirty {
 const BOOL pressed=self.cell.isHighlighted;
 CGFloat inset=pressed?3:(_hovered?1:2);
 NSRect circle=NSInsetRect(self.bounds,inset,inset);
 NSBezierPath *disc=[NSBezierPath bezierPathWithOvalInRect:circle];
 NSColor *cream=[NSColor colorWithSRGBRed:1 green:.97 blue:.89 alpha:1];
 NSColor *leaf=[NSColor colorWithSRGBRed:.89 green:.96 blue:.64 alpha:1];
 NSColor *ink=[NSColor colorWithSRGBRed:.23 green:.15 blue:.13 alpha:1];
 NSColor *accent=_hovered?leaf:cream;
 [[ink colorWithAlphaComponent:(_hovered?.91:.70)] setFill];
 [disc fill];
 [[accent colorWithAlphaComponent:(_hovered?.91:.58)] setStroke];
 disc.lineWidth=1;[disc stroke];
 auto cfg=[NSImageSymbolConfiguration configurationWithPointSize:round(circle.size.width*.48) weight:NSFontWeightSemibold];
 cfg=[cfg configurationByApplyingConfiguration:[NSImageSymbolConfiguration configurationWithPaletteColors:@[accent]]];
 NSImage *icon=[self.image imageWithSymbolConfiguration:cfg];
 NSSize size=icon.size;
 NSRect box=NSMakeRect(NSMidX(circle)-size.width/2,NSMidY(circle)-size.height/2,size.width,size.height);
 [icon drawInRect:box fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
}
@end

@interface PetSurface : NSView {
 NSRect corner;
 double holdUntil,lastSample,progress;
}
@property(readonly) PetShortcut *chat, *calendar;
-(instancetype)initWithCharacter:(NSView*)character chat:(PetShortcut*)chat calendar:(PetShortcut*)calendar;
-(BOOL)updatePointer:(NSPoint)point time:(double)now enabled:(BOOL)enabled;
@end

@implementation PetSurface
-(instancetype)initWithCharacter:(NSView*)character chat:(PetShortcut*)chat calendar:(PetShortcut*)calendar {
 if((self=[super initWithFrame:character.frame])){
   self.wantsLayer=YES;
   _chat=chat;_calendar=calendar;
   [self addSubview:character];[self addSubview:chat];[self addSubview:calendar];
   [self placeButtons];
 }
 return self;
}
-(void)resizeSubviewsWithOldSize:(NSSize)oldSize {
 [super resizeSubviewsWithOldSize:oldSize];
 [self placeButtons];
}
-(void)placeButtons {
 NSSize s=self.bounds.size;
 CGFloat side=MIN(38,MAX(28,round(s.width*.16)));
 CGFloat x=s.width-side-round(s.width*.025);
 CGFloat top=s.height-round(MAX(3.,MIN(s.height*.055,(s.height-160)*.1)));
 _chat.frame=NSMakeRect(x,top-side,side,side);
 _calendar.frame=NSMakeRect(x,top-2*side-3,side,side);
 // The hat, the space between buttons and the clear top corner all reveal them.
 CGFloat left=MIN(floor(s.width*.63),x-10);
 CGFloat bottom=MIN(floor(s.height*.68),NSMinY(_calendar.frame)-6);
 corner=NSMakeRect(left,bottom,s.width-left,s.height-bottom);
}
-(BOOL)updatePointer:(NSPoint)p time:(double)now enabled:(BOOL)enabled {
 // Reuse the existing silhouette timer, including when the window passes clicks through.
 BOOL inside=enabled && NSPointInRect(p,corner);
 if(inside)holdUntil=now+.16;
 if(!enabled)holdUntil=0;
 BOOL reveal=inside || now<holdUntil;
 if(!reveal && progress==0)return NO;
 double dt=lastSample>0?MIN(.045,MAX(0.,now-lastSample)):1./45;
 lastSample=now;
 double goal=reveal?1.:0.;
 if(progress!=goal){
   if(!enabled || NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)progress=goal;
   else progress=reveal?MIN(1.,progress+dt/.12):MAX(0.,progress-dt/.16);
   _chat.hidden=_calendar.hidden=progress==0;
   _chat.alphaValue=_calendar.alphaValue=progress*progress*(3.-2.*progress);
 }
 _chat.hovered=inside && NSPointInRect(p,_chat.frame);
 _calendar.hovered=inside && NSPointInRect(p,_calendar.frame);
 return _chat.hovered||_calendar.hovered;
}
@end
