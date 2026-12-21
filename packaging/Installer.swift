import AppKit

// Finder supplies real, draggable icons and titles. Leave both hit areas clear.
func color(_ rgb:Int,_ a:CGFloat=1) -> NSColor {
    NSColor(srgbRed:CGFloat(rgb>>16&255)/255,green:CGFloat(rgb>>8&255)/255,blue:CGFloat(rgb&255)/255,alpha:a)
}
func label(_ string:String,_ y:CGFloat,_ size:CGFloat,_ weight:NSFont.Weight,_ ink:Int) {
    let text=NSAttributedString(string:string,attributes:[.font:NSFont.systemFont(ofSize:size,weight:weight),.foregroundColor:color(ink)])
    text.draw(at:NSPoint(x:round(340-text.size().width/2),y:round(y-text.size().height/2)))
}
func leaf(x:CGFloat,y:CGFloat,s:CGFloat,angle:CGFloat,tint:Int,alpha:CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let t=NSAffineTransform()
    t.translateX(by:x,yBy:y);t.rotate(byDegrees:angle);t.scale(by:s);t.concat()
    let p=NSBezierPath()
    p.move(to:.zero)
    p.curve(to:NSPoint(x:0,y:40),controlPoint1:NSPoint(x:-14,y:15),controlPoint2:NSPoint(x:-8,y:31))
    p.curve(to:.zero,controlPoint1:NSPoint(x:9,y:31),controlPoint2:NSPoint(x:14,y:15))
    color(tint,alpha).setFill();p.fill()
    NSGraphicsContext.restoreGraphicsState()
}
let w=680,h=500
for scale in [1,2] {
    let pic=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w*scale,pixelsHigh:h*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    pic.size=NSSize(width:w,height:h)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:pic)!
    NSGradient(starting:color(0xf2f4dc),ending:color(0xfffaf1))!.draw(in:NSRect(x:0,y:0,width:w,height:h),angle:54)
    // Keep the app and Applications above the guide, at their Finder coordinates.
    NSGraphicsContext.saveGraphicsState()
    let header=NSAffineTransform()
    header.translateX(by:0,yBy:CGFloat(h-408))
    header.concat()
    leaf(x:-55,y:267,s:5.1,angle:-48,tint:0xb3cc8d,alpha:0.30)
    leaf(x:-44,y:309,s:5.2,angle:-78,tint:0x7cac89,alpha:0.16)
    leaf(x:700,y:457,s:5.1,angle:129,tint:0xc1d980,alpha:0.23)
    leaf(x:709,y:426,s:4.8,angle:163,tint:0x739d78,alpha:0.13)
    leaf(x:339,y:361,s:0.44,angle:37,tint:0x83a540,alpha:1)
    leaf(x:342,y:361,s:0.62,angle:-37,tint:0x39795b,alpha:1)
    label("花店桌宠与弹幕机",332,27,.semibold,0x302a21)
    label("将左侧图标拖到右侧的「应用程序」",293,15,.medium,0x59614c)
    for x in [169,511] {
        let r=NSRect(x:x-73,y:117,width:146,height:146)
        color(0xfffef8,0.74).setFill()
        NSBezierPath(roundedRect:r,xRadius:36,yRadius:36).fill()
        color(0x789350,0.16).setStroke()
        NSBezierPath(roundedRect:r.insetBy(dx:0.5,dy:0.5),xRadius:36,yRadius:36).stroke()
    }
    let arrow=NSBezierPath()
    arrow.move(to:NSPoint(x:303,y:190));arrow.line(to:NSPoint(x:376,y:190))
    arrow.move(to:NSPoint(x:360,y:206));arrow.line(to:NSPoint(x:376,y:190));arrow.line(to:NSPoint(x:360,y:174))
    arrow.lineWidth=4.5;arrow.lineCapStyle = .round;arrow.lineJoinStyle = .round
    color(0x56824b).setStroke();arrow.stroke()
    for x in [278,288,296] {
        color(0x56824b,CGFloat(x-268)/50).setFill()
        NSBezierPath(ovalIn:NSRect(x:x-2,y:188,width:4,height:4)).fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    label("从「应用程序」启动，首次设置可选「每日同步直播日历」。",51,14,.semibold,0x365636)
    label("同步需联网，无需聊天授权。右键奶绿，在「花店设置 → 花店日历」随时更改。",26,12.5,.medium,0x56634a)
    NSGraphicsContext.restoreGraphicsState()
    let url=URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(scale==1 ? "install.png":"install@2x.png")
    try pic.representation(using:.png,properties:[:])!.write(to:url)
}
