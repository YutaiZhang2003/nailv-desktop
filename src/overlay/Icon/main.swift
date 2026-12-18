import AppKit
let _ = NSApplication.shared
let dir = URL(fileURLWithPath:"Badge.iconset",isDirectory:true)
try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
let face = NSImage(contentsOfFile:"Portrait.png")!
func icon(_ size:Int,_ two:Bool) throws {
    let pixels = size*(two ? 2:1)
    let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:pixels,pixelsHigh:pixels,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep:bmp)!.cgContext
    let k = CGFloat(pixels)/128
    ctx.translateBy(x:0,y:CGFloat(pixels))
    ctx.scaleBy(x:k,y:-k)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx,flipped:true)
    let icon = roundPath(rect(10,10,108,108),25)
    painted(icon,color(0x412a21))
    plaid(icon)
    line(roundPath(rect(12,12,104,104),23),color(0xeac995),1.4)
    let b = balloon(rect(23,25,81,74))
    fill(b,color(0xfff3dc))
    line(b,color(0xffe3a8),1)
    portrait(face,rect(25,24,75,75))
    NSGraphicsContext.restoreGraphicsState()
    let url = dir.appendingPathComponent("icon_\(size)x\(size)"+(two ? "@2x":"")+".png")
    try bmp.representation(using:.png,properties:[:])!.write(to:url)
}
for size in [16,32,128,256,512] { try icon(size,false); try icon(size,true) }
