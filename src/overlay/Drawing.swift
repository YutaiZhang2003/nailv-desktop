import AppKit

func color(_ h: Int, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat(h >> 16 & 255)/255, green: CGFloat(h >> 8 & 255)/255,
            blue: CGFloat(h & 255)/255, alpha: a)
}
func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> NSRect {
    NSRect(x: x, y: y, width: w, height: h)
}
func roundPath(_ box: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius)
}
func glint(_ x:CGFloat,_ y:CGFloat,_ r:CGFloat,_ alpha:CGFloat) {
    let p = NSBezierPath()
    let pts = [NSPoint(x:x,y:y-r),NSPoint(x:x+0.82*r,y:y),
               NSPoint(x:x,y:y+r),NSPoint(x:x-0.82*r,y:y)]
    p.move(to:pts[0])
    let center = NSPoint(x:x,y:y)
    for i in 1...4 {
        let prev = pts[i-1], next = pts[i%4]
        p.curve(to:next,controlPoint1:NSPoint(x:center.x+(prev.x-x)*0.24,y:center.y+(prev.y-y)*0.24),
                controlPoint2:NSPoint(x:center.x+(next.x-x)*0.24,y:center.y+(next.y-y)*0.24))
    }
    p.close()
    fill(p,color(0xffffff,alpha))
}
func fill(_ path: NSBezierPath, _ c: NSColor) { c.setFill(); path.fill() }
func line(_ path: NSBezierPath, _ c: NSColor, _ weight: CGFloat = 1) {
    c.setStroke(); path.lineWidth = weight; path.stroke()
}
func painted(_ path: NSBezierPath, _ c: NSColor) {
    NSGraphicsContext.saveGraphicsState()
    let sh = NSShadow()
    sh.shadowColor = color(0x27160f,0.21)
    sh.shadowOffset = NSSize(width: 0, height: -2)
    sh.shadowBlurRadius = 6
    sh.set()
    fill(path, c)
    NSGraphicsContext.restoreGraphicsState()
}
func label(_ text: String, _ r: NSRect, _ size: CGFloat, _ weight: NSFont.Weight, _ ink: NSColor,
           align: NSTextAlignment = .left, time: Bool = false, rounded: Bool = false) {
    var font = time ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) :
                      NSFont.systemFont(ofSize: size, weight: weight)
    if rounded, let descriptor = font.fontDescriptor.withDesign(.rounded) {
        font = NSFont(descriptor: descriptor, size: size) ?? font
    }
    let p = NSMutableParagraphStyle()
    p.lineBreakMode = .byTruncatingTail
    p.alignment = align
    let attrs: [NSAttributedString.Key: Any] = [.font:font,.paragraphStyle:p,.foregroundColor:ink]
    let s = text as NSString
    let lineHeight = ceil(s.size(withAttributes: attrs).height)
    s.draw(in: rect(r.minX, (r.midY - lineHeight/2).rounded(), r.width, lineHeight+2), withAttributes: attrs)
}
func glyph(_ name: String, _ box: NSRect, _ size: CGFloat, _ ink: NSColor, _ weight: NSFont.Weight = .medium) {
    let cfg = NSImage.SymbolConfiguration(pointSize: size, weight: weight)
                .applying(.init(paletteColors: [ink]))
    guard let img = (NSImage(systemSymbolName: name, accessibilityDescription:nil) ??
                     NSImage(systemSymbolName:"circle.dotted",accessibilityDescription:nil))?.withSymbolConfiguration(cfg) else { return }
    let w = img.size.width, h = img.size.height
    img.draw(in: rect((box.midX-w/2).rounded(), (box.midY-h/2).rounded(),w,h), from: .zero,
             operation: .sourceOver, fraction: 1, respectFlipped: true, hints:nil)
}
func completionMark(in box:NSRect, radius:CGFloat, fillColor:NSColor, checkColor:NSColor) {
    let x = box.midX, y = box.midY, r = radius
    fill(NSBezierPath(ovalIn:rect(x-r,y-r,2*r,2*r)),fillColor)
    let p = NSBezierPath()
    p.move(to:NSPoint(x:x-r*0.47,y:y))
    p.line(to:NSPoint(x:x-r*0.12,y:y+r*0.34))
    p.line(to:NSPoint(x:x+r*0.49,y:y-r*0.36))
    p.lineCapStyle = .round
    p.lineJoinStyle = .round
    line(p,checkColor,r*0.22)
}
func portrait(_ image: NSImage?, _ r: NSRect) {
    let path = NSBezierPath(ovalIn:r)
    fill(path,color(0xf8e9c9))
    if let image {
        NSGraphicsContext.saveGraphicsState()
        path.addClip()
        let size = image.size
        let crop = rect(size.width*0.144, size.height*0.582, size.width*0.718, size.height*0.41)
        image.draw(in:r, from:crop, operation:.sourceOver, fraction:1,
                   respectFlipped:true, hints:[.interpolation: NSImageInterpolation.high])
        NSGraphicsContext.restoreGraphicsState()
    } else { glyph("leaf.fill",r,r.width*0.54,color(0x70803b)) }
    line(path, color(0xffedc5),1.2)
}

// A rounded chat balloon with a gentle flick at the lower right edge.
func balloon(_ box: NSRect) -> NSBezierPath {
    let x = box.minX, y = box.minY, u = box.maxX, v = box.maxY
    let p = NSBezierPath()
    p.move(to:.init(x:x+17,y:y))
    p.line(to:.init(x:u-17,y:y))
    p.curve(to:.init(x:u,y:y+17),controlPoint1:.init(x:u-6,y:y),controlPoint2:.init(x:u,y:y+6))
    p.line(to:.init(x:u,y:v-17))
    p.curve(to:.init(x:u+4,y:v-3),controlPoint1:.init(x:u,y:v-11),controlPoint2:.init(x:u+1,y:v-7))
    p.curve(to:.init(x:u+2,y:v),controlPoint1:.init(x:u+5.5,y:v-1),controlPoint2:.init(x:u+5,y:v))
    p.curve(to:.init(x:u-10,y:v-1),controlPoint1:.init(x:u-4,y:v),controlPoint2:.init(x:u-5,y:v-3))
    p.curve(to:.init(x:u-17,y:v),controlPoint1:.init(x:u-12,y:v),controlPoint2:.init(x:u-15,y:v))
    p.line(to:.init(x:x+17,y:v))
    p.curve(to:.init(x:x,y:v-17),controlPoint1:.init(x:x+6,y:v),controlPoint2:.init(x:x,y:v-6))
    p.line(to:.init(x:x,y:y+17))
    p.curve(to:.init(x:x+17,y:y),controlPoint1:.init(x:x,y:y+6),controlPoint2:.init(x:x+6,y:y))
    p.close()
    return p
}
func plaid(_ path: NSBezierPath) {
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    let r = path.bounds
    NSGradient(starting:color(0x654639),ending:color(0x402c28))?.draw(in:r,angle:0)
    for x in stride(from:r.minX-50,through:r.maxX+50,by:52) {
        for dir:CGFloat in [-1,1] {
            for (offset, w, a) in [(0.0,11.0,0.045),(10.0,1.5,0.072)] {
                let p = NSBezierPath()
                p.move(to:.init(x:x+offset,y:r.minY))
                p.line(to:.init(x:x+offset+dir*r.height*0.8,y:r.maxY))
                line(p,color(0xffdaab,a), w)
            }
        }
    }
    NSGraphicsContext.restoreGraphicsState()
}
