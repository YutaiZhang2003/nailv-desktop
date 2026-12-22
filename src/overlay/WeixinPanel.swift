import AppKit
import CoreImage

// All sensitive views are created on this Mac. No remote QR rendering,
// pasteboard access, URL opening or persistent image files.
@MainActor final class WXPanel:NSObject, NSWindowDelegate {
    let window:NSPanel
    private let title=NSTextField(labelWithString:"微信小管家")
    private let body=NSTextField(wrappingLabelWithString:"")
    private let tip=NSTextField(wrappingLabelWithString:"")
    private let code=NSImageView()
    private let pin=NSSecureTextField()
    private let primary=NSButton()
    private let cancel=NSButton()
    var onRefresh:(()->Void)?
    var onClose:(()->Void)?
    var onPin:((String)->Void)?
    private var mode = ""
    private var content = ""
    private var cache:NSImage?
    init(avatar:NSImage?) {
        window=NSPanel(contentRect:rect(0,0,382,510),styleMask:[.titled,.closable,.fullSizeContentView],
                       backing:.buffered,defer:false)
        super.init()
        window.title="花店弹幕机 · 微信小管家"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed=false
        window.hidesOnDeactivate=false
        window.isMovableByWindowBackground=true
        window.delegate=self
        window.backgroundColor=color(0xfffaf0)
        window.level = .floating
        window.sharingType = .none
        guard let v=window.contentView else {return}
        let badge=NSView(frame:rect(20,421,342,58))
        badge.wantsLayer=true
        badge.layer?.backgroundColor=color(0x50362c).cgColor
        badge.layer?.cornerRadius=20
        v.addSubview(badge)
        let face=NSImageView(frame:rect(30,429,42,42))
        if let image=avatar {
            let box=rect(0,0,42,42)
            face.image=NSImage(size:box.size,flipped:true) { _ in portrait(image,box.insetBy(dx:1,dy:1));return true }
        }
        v.addSubview(face)
        func labelStyle(_ t:NSTextField,_ r:NSRect,_ size:CGFloat,_ ink:Int,_ bold:Bool=false) {
            t.frame=r;t.font=NSFont.systemFont(ofSize:size,weight:bold ? .semibold:.regular)
            t.textColor=color(ink);t.alignment = .center
            t.maximumNumberOfLines=3
            v.addSubview(t)
        }
        labelStyle(title,rect(82,435,200,30),20,0xfffaed,true)
        title.alignment = .left
        let shop=NSTextField(labelWithString:"花店弹幕机")
        labelStyle(shop,rect(260,439,88,22),13,0xdff3a4,true)
        labelStyle(body,rect(18,360,346,45),15,0x493329,true)
        let back=NSView(frame:rect(65,109,252,252))
        back.wantsLayer=true
        back.layer?.cornerRadius=18
        back.layer?.borderColor=color(0xe3d8c2).cgColor
        back.layer?.borderWidth=1
        back.layer?.backgroundColor=NSColor.white.cgColor
        v.addSubview(back)
        code.frame=rect(80,124,222,222)
        code.imageScaling = .scaleNone
        code.setAccessibilityLabel("微信 ClawBot 绑定二维码")
        v.addSubview(code)
        pin.frame=rect(101,209,180,38)
        pin.font=NSFont.monospacedDigitSystemFont(ofSize:20,weight:.medium)
        pin.alignment = .center; pin.placeholderString="手机验证码"
        pin.target=self;pin.action=#selector(tapped);pin.isHidden=true
        v.addSubview(pin)
        labelStyle(tip,rect(16,55,350,46),12.5,0x765c46)
        for (button,x) in [(cancel,47.0),(primary,196.0)] {
            button.bezelStyle = .rounded
            button.frame=rect(x,14,140,34)
            button.target=self
            v.addSubview(button)
        }
        cancel.title="取消"
        cancel.action=#selector(close)
        primary.bezelColor=color(0x5a7136)
        primary.action=#selector(tapped)
        window.center()
    }
    static func qrImage(_ content:String)->NSImage? {
        guard let f=CIFilter(name:"CIQRCodeGenerator") else {return nil}
        f.setValue(Data(content.utf8),forKey:"inputMessage")
        f.setValue("M",forKey:"inputCorrectionLevel")
        guard let source=f.outputImage else {return nil}
        let k=floor(222/source.extent.width)
        guard k>=1 else {return nil}
        let result=source.transformed(by:CGAffineTransform(scaleX:k,y:k))
        guard let image=CIContext().createCGImage(result,from:result.extent) else {return nil}
        return NSImage(cgImage:image,size:result.extent.size)
    }
    func show() {
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    func display(_ key:String, status:String, qr:String = "") {
        mode=key
        body.stringValue=status
        let ready = key == "online" || key == "sent" || key == "bound"
        let needsPin=key=="pin"
        let canRefresh = ["qr","expired","failure"].contains(key)
        pin.isHidden = !needsPin
        pin.stringValue=""
        if qr != content {
            content=qr
            cache=qr.isEmpty ? nil : Self.qrImage(qr)
        }
        code.image=cache
        code.isHidden=needsPin
        if cache==nil && !needsPin {
            let symbol=ready ? "checkmark.circle.fill" : key=="failure" || key=="expired" ? "exclamationmark.circle" : "qrcode.viewfinder"
            code.image=NSImage(systemSymbolName:symbol,accessibilityDescription:status)?
                .withSymbolConfiguration(.init(pointSize:74,weight:.medium))
            code.contentTintColor=color(ready ? 0x648837:0x977150)
        } else {code.contentTintColor=nil}
        cancel.title=ready ? "完成" : "取消"
        primary.title=needsPin ? "确认验证码" : "刷新二维码"
        primary.isHidden = !canRefresh && !needsPin
        cancel.frame.origin.x = primary.isHidden ? 121 : 47
        if ready {
            tip.stringValue="只接收绑定账号的私聊。请保持弹幕机运行。\n在「…」的「微信小管家」中可关闭提醒或断开。"
        } else if needsPin {
            tip.stringValue="只输入这次微信绑定页显示的数字。\n不用把验证码发给任何人。"
            window.makeFirstResponder(pin)
        } else {
            tip.stringValue="仅供本人扫码，请勿转发。扫码后给机器人发「报到」。\n仅回复本人私聊。日历、待办同步和推送默认关闭。"
        }
    }
    @objc private func tapped() {
        if mode=="pin" {
            let digits=pin.stringValue
            guard (1...12).contains(digits.utf8.count),digits.utf8.allSatisfy({(48...57).contains($0)}) else {
                body.stringValue="请填写微信绑定页上的数字验证码";return
            }
            pin.stringValue=""
            onPin?(digits)
        } else { onRefresh?() }
    }
    @objc private func close() { window.close() }
    func windowWillClose(_ notification:Notification) {
        pin.stringValue="";content="";cache=nil;code.image=nil
        onClose?()
    }
}
