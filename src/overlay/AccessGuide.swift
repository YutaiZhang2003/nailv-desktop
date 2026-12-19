import AppKit

// A non-modal guide stays available while the user works in System Settings.
// Building the view has no access to system permissions or chat data.
private final class GuideCanvas:NSView {
    override var isFlipped:Bool {true}
    var choosing=true
    private func ink(_ light:Int,_ dark:Int)->NSColor {
        color(effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? dark : light)
    }
    override func draw(_ dirtyRect:NSRect) {
        ink(0xfffdf8,0x252721).setFill()
        bounds.fill()
        NSGradient(starting:ink(0xeef4dc,0x35452c),ending:ink(0xfff7e6,0x473a2f))?
            .draw(in:rect(0,0,bounds.width,112),angle:12)
        if choosing {
            for y:CGFloat in [177,248] {
                let box=NSBezierPath(roundedRect:rect(25,y,478,61),xRadius:13,yRadius:13)
                ink(0xf3f5e9,0x33372e).setFill();box.fill()
                ink(0xe0e6d4,0x474d40).setStroke();box.stroke()
            }
        } else {
            for y:CGFloat in [138,212,286] {
                ink(0xe1edcd,0x425632).setFill()
                NSBezierPath(ovalIn:rect(26,y,26,26)).fill()
            }
            ink(0xf3f5e9,0x33372e).setFill()
            NSBezierPath(roundedRect:rect(25,360,478,49),xRadius:12,yRadius:12).fill()
        }
        NSColor.separatorColor.setFill()
        rect(25,425,478,1).fill()
    }
}

final class AccessGuide:NSObject,NSWindowDelegate {
    private let canvas=GuideCanvas(frame:rect(0,0,528,490))
    let window:NSWindow
    private let available:Set<TaskSource>
    private var initial:Set<TaskSource>
    private var firstLaunch:Bool
    private(set) var selection:Set<TaskSource>
    private(set) var requesting=false
    private var boxes=[TaskSource:NSButton]()
    private var badges=[TaskSource:NSTextField]()
    private var action:NSButton?
    private var timer:Timer?
    var apply:((Set<TaskSource>)->Void)?
    var onClose:(()->Void)?
    var status:((TaskSource)->DesktopStatus.Connection)?

    init(available:Set<TaskSource>,initial:Set<TaskSource>,suggested:TaskSource?=nil,firstLaunch:Bool) {
        self.available=available.intersection(ChatAccess.clients)
        self.firstLaunch=firstLaunch
        self.initial=initial
        self.selection=initial.intersection(self.available)
        if let suggested,self.available.contains(suggested) {selection.insert(suggested)}
        window=NSWindow(contentRect:canvas.bounds,styleMask:[.titled,.closable],backing:.buffered,defer:false)
        super.init()
        window.title="花店弹幕机 · 聊天窗口权限"
        window.contentView=canvas
        window.delegate=self
        window.isReleasedWhenClosed=false
        window.isMovableByWindowBackground=true
        window.center()
        choose()
    }
    func raise() {
        NSApp.activate(ignoringOtherApps:true)
        window.makeKeyAndOrderFront(nil)
    }
    func windowWillClose(_ notification:Notification) {
        timer?.invalidate()
        timer=nil
        onClose?()
    }
    private func reset(_ heading:String,_ caption:String) {
        timer?.invalidate()
        canvas.subviews.forEach{$0.removeFromSuperview()}
        boxes.removeAll()
        badges.removeAll()
        action=nil
        canvas.choosing = !requesting
        canvas.needsDisplay=true
        let portrait=NSImageView(frame:rect(25,21,70,70))
        if let file=Bundle.main.url(forResource:"Portrait",withExtension:"png") {
            portrait.image=NSImage(contentsOf:file)
        } else {
            portrait.image=NSImage(contentsOfFile:"Portrait.png") ?? NSApp.applicationIconImage
        }
        portrait.imageScaling = .scaleProportionallyUpOrDown
        portrait.setAccessibilityElement(false)
        canvas.addSubview(portrait)
        label("花店弹幕机   ·   步骤 "+(requesting ? "2 / 2" : "1 / 2"),rect(111,17,390,18),12,.semibold,.secondaryLabelColor)
        label(heading,rect(110,39,408,32),23,.bold)
        label(caption,rect(111,76,405,22),13,.medium,.secondaryLabelColor)
    }
    @discardableResult private func label(_ text:String,_ frame:NSRect,_ size:CGFloat,_ weight:NSFont.Weight,
            _ ink:NSColor = .labelColor,_ alignment:NSTextAlignment = .left)->NSTextField {
        let view=NSTextField(wrappingLabelWithString:text)
        view.frame=frame
        view.font = .systemFont(ofSize:size,weight:weight)
        view.textColor=ink
        view.alignment=alignment
        view.isSelectable=false
        canvas.addSubview(view)
        return view
    }
    @discardableResult private func button(_ title:String,_ x:CGFloat,_ width:CGFloat,_ selector:Selector,_ key:String="")->NSButton {
        let b=NSButton(title:title,target:self,action:selector)
        b.bezelStyle = .rounded
        b.controlSize = .large
        b.font = .systemFont(ofSize:14,weight:.medium)
        b.keyEquivalent=key
        b.frame=rect(x,440,width,36)
        canvas.addSubview(b)
        return b
    }
    @objc private func choose() {
        requesting=false
        reset("选择要接入的聊天","桌宠、日程和本地 Codex、Cowork 任务无需授权。")
        label("需要显示普通聊天或云端任务时，勾选对应的 Mac 客户端。",rect(26,135,476,31),14,.medium)
        for (n,provider) in ChatAccess.clients.enumerated() {
            let y=CGFloat(177+71*n)
            let installed=available.contains(provider)
            let box=NSButton(checkboxWithTitle:provider.appName,target:self,action:#selector(check(_:)))
            box.identifier=NSUserInterfaceItemIdentifier(provider.rawValue)
            box.font = .systemFont(ofSize:15,weight:.semibold)
            box.frame=rect(42,y+8,302,24)
            box.controlSize = .regular
            box.isEnabled=installed
            box.state=selection.contains(provider) ? .on : .off
            boxes[provider]=box
            canvas.addSubview(box)
            let hint=provider == .gpt ? "普通聊天 · 米白气泡和红色完成卡" : "普通聊天和 Cowork · 浅绿气泡和黄色完成卡"
            label(hint,rect(62,y+33,357,22),12.5,.regular,.secondaryLabelColor)
            let state = !installed ? "未安装" : initial.contains(provider) ? "已启用" : "可选"
            label(state,rect(388,y+21,95,22),12.5,.medium,.secondaryLabelColor,.right)
        }
        label("系统授权允许查看和控制所选 App。弹幕机仅在本机识别标题、会话链接和回复状态，不保存聊天正文，也不会替你发消息。",rect(27,329,474,54),13,.regular)
        let tip=firstLaunch ? "以后可从「… → 聊天窗口权限」重新设置。" : "取消勾选可停止检测。撤销系统权限请前往「系统设置」。"
        label(tip,rect(27,389,474,26),12.5,.medium,.secondaryLabelColor)
        button(firstLaunch ? "暂时跳过" : "取消",23,113,#selector(finish),"\u{1b}")
        action=button("申请权限",342,163,#selector(confirm),"\r")
        update()
    }
    @objc private func check(_ sender:NSButton) {
        guard let item=boxes.first(where:{$0.value===sender})?.key,available.contains(item) else {return}
        if sender.state == .on {selection.insert(item)} else {selection.remove(item)}
        update()
    }
    private func update() {
        action?.title = selection.isEmpty && !initial.isEmpty ? "只用本地任务" : "申请权限"
        action?.isEnabled = !selection.isEmpty || !initial.isEmpty
    }
    @objc private func confirm() {
        guard !selection.isEmpty else {
            if !initial.isEmpty {apply?([]);finish()}
            return
        }
        requesting=true
        initial=selection
        firstLaunch=false
        reset("在系统设置中确认","隐私与安全性 → 系统与 App 保护覆盖")
        let names=ChatAccess.clients.filter{selection.contains($0)}.map(\.appName).joined(separator:" 和 ")
        let steps=[
            ("找到「花店弹幕机」","列表中没有时，点下方的「＋」，从「最近请求」中添加。"),
            ("点「选择 App」，仅选 "+names,"如果已经添加过，点弹幕机右边的 ⓘ 查看。无需控制整台 Mac。"),
            ("按需选择访问时长","长期使用可选「随时」（At Any Time），也可保留「先询问」。若只看到临时许可，可先确认，再回到 ⓘ 查看。")
        ]
        for (i,step) in steps.enumerated() {
            let y=CGFloat(138+i*74)
            label(String(i+1),rect(26,y+3,26,22),14,.bold,.labelColor,.center)
            label(step.0,rect(65,y,441,23),15,.semibold)
            label(step.1,rect(65,y+25,437,42),13,.regular,.secondaryLabelColor)
        }
        let selected=ChatAccess.clients.filter{selection.contains($0)}
        let cell=CGFloat(462/selected.count)
        for (i,client) in selected.enumerated() {
            badges[client]=label("",rect(33+cell*CGFloat(i),374,cell,23),13,.medium,.labelColor,.center)
        }
        button("上一步",23,98,#selector(choose))
        button("重新申请",268,122,#selector(retry))
        button("完成",395,110,#selector(finish),"\r")
        retry()
        let pulse=Timer(timeInterval:0.8,repeats:true) { [weak self] _ in self?.refresh() }
        RunLoop.main.add(pulse,forMode:.common)
        timer=pulse
    }
    @objc private func retry() {
        guard requesting,!selection.isEmpty else {return}
        apply?(selection)
        refresh()
    }
    func refresh() {
        for (client,badge) in badges {
            let current=status?(client) ?? .permission
            let caption=current == .off ? "来源已过滤" : current.rawValue
            let message=client.appName+"  ·  "+caption
            guard badge.stringValue != message else {continue}
            badge.stringValue=message
            let green=NSColor(name:nil) { look in
                look.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? color(0xa1dc85) : color(0x2d6738)
            }
            badge.textColor=current == .online ? green : .labelColor
        }
    }
    @objc private func finish() {window.close()}
}
