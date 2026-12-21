import AppKit

// A non-modal guide stays available while the user works in System Settings.
// Building the view has no access to system permissions or chat data.
private final class GuideCanvas:NSView {
    override var isFlipped:Bool {true}
    var cards=[NSRect]()
    var requesting=false
    private func ink(_ light:Int,_ dark:Int)->NSColor {
        color(effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? dark : light)
    }
    override func draw(_ dirtyRect:NSRect) {
        ink(0xfffdf8,0x252721).setFill()
        bounds.fill()
        NSGradient(starting:ink(0xeef4dc,0x35452c),ending:ink(0xfff7e6,0x473a2f))?
            .draw(in:rect(0,0,bounds.width,112),angle:12)
        if !requesting {
            for frame in cards {
                let box=NSBezierPath(roundedRect:frame,xRadius:13,yRadius:13)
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
        rect(25,bounds.height-65,478,1).fill()
    }
}

final class AccessGuide:NSObject,NSWindowDelegate {
    private let canvas=GuideCanvas(frame:rect(0,0,528,490))
    let window:NSWindow
    private let available:Set<TaskSource>
    private var initial:Set<TaskSource>
    private var firstLaunch:Bool
    private var offerCalendar:Bool
    private var calendarBox:NSButton?
    private(set) var selection:Set<TaskSource>
    private(set) var requesting=false
    private var boxes=[TaskSource:NSButton]()
    private var badges=[TaskSource:NSTextField]()
    private var action:NSButton?
    private var timer:Timer?
    var apply:((Set<TaskSource>)->Void)?
    var enableCalendar:(()->Void)?
    var onClose:(()->Void)?
    var status:((TaskSource)->DesktopStatus.Connection)?

    init(available:Set<TaskSource>,initial:Set<TaskSource>,suggested:TaskSource?=nil,firstLaunch:Bool,
         offerCalendar:Bool=false) {
        self.available=available.intersection(ChatAccess.clients)
        self.firstLaunch=firstLaunch
        self.offerCalendar=firstLaunch && offerCalendar
        self.initial=initial
        self.selection=initial.intersection(self.available)
        if let suggested,self.available.contains(suggested) {selection.insert(suggested)}
        window=NSWindow(contentRect:canvas.bounds,styleMask:[.titled,.closable],backing:.buffered,defer:false)
        super.init()
        window.contentView=canvas
        window.delegate=self
        window.isReleasedWhenClosed=false
        window.isMovableByWindowBackground=true
        choose()
        window.center()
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
        calendarBox=nil
        canvas.cards.removeAll()
        canvas.requesting=requesting
        window.title=offerCalendar ? "花店桌宠与弹幕机 · 首次设置" : "花店弹幕机 · 聊天窗口权限"
        let height:CGFloat=offerCalendar ? (available.isEmpty ? 342 : 590) : 490
        window.setContentSize(NSSize(width:528,height:height))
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
        let kicker=offerCalendar ? "花店桌宠与弹幕机   ·   首次设置" : "聊天窗口权限   ·   步骤 "+(requesting ? "2 / 2" : "1 / 2")
        label(kicker,rect(111,17,390,18),12,.semibold,.secondaryLabelColor)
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
        b.frame=rect(x,canvas.bounds.height-50,width,36)
        canvas.addSubview(b)
        return b
    }
    @objc private func choose() {
        requesting=false
        if offerCalendar {
            reset("欢迎来到花店","选择想用的功能，稍后也能在「花店设置」中更改。")
            canvas.cards.append(rect(25,129,478,94))
            let box=NSButton(checkboxWithTitle:"每日同步直播日历",target:self,action:#selector(calendarChanged))
            box.identifier=NSUserInterfaceItemIdentifier("liveSchedule")
            box.font = .systemFont(ofSize:15,weight:.semibold)
            box.frame=rect(42,139,300,24)
            box.state = .off
            let detail="从 LAPLACE 获取明前奶绿的直播排期，自动换算为当地时间。\n无需授权访问聊天窗口或系统日历。"
            box.setAccessibilityHelp(detail)
            calendarBox=box
            canvas.addSubview(box)
            label("需联网",rect(390,142,93,22),12.5,.medium,.secondaryLabelColor,.right)
            label(detail,rect(62,169,421,47),13,.regular,.secondaryLabelColor)
        } else {
            reset("选择要接入的聊天","桌宠、日程和本地 Codex、Cowork 任务无需授权。")
        }
        if !available.isEmpty {
            chatChoices(offset:offerCalendar ? 100 : 0)
        } else {
            label("随时可在「花店设置 → 花店日历」中调整同步和提醒。",rect(27,242,474,26),13,.medium,.secondaryLabelColor)
        }
        button(firstLaunch ? "暂时跳过" : "取消",23,113,#selector(finish),"\u{1b}")
        action=button("申请权限",offerCalendar ? 310 : 342,offerCalendar ? 195 : 163,#selector(confirm),"\r")
        update()
    }
    private func chatChoices(offset:CGFloat) {
        let prompt=offerCalendar ? "聊天窗口权限  ·  选择要接入的客户端（可选）" : "需要显示普通聊天或云端任务时，勾选对应的 Mac 客户端。"
        label(prompt,rect(26,135+offset,476,31),14,.medium)
        for (n,provider) in ChatAccess.clients.enumerated() {
            let y=CGFloat(177+71*n)+offset
            canvas.cards.append(rect(25,y,478,61))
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
        label("系统授权允许查看和控制所选 App。弹幕机仅在本机识别标题、会话链接和回复状态，不保存聊天正文，也不会替你发消息。",rect(27,329+offset,474,54),13,.regular)
        let tip=offerCalendar ? "只用桌宠、日历和本地任务，可不选聊天客户端。" :
            (firstLaunch ? "以后可从「… → 聊天窗口权限」重新设置。" : "取消勾选可停止检测。撤销系统权限请前往「系统设置」。")
        label(tip,rect(27,389+offset,474,26),12.5,.medium,.secondaryLabelColor)
    }
    @objc private func calendarChanged() {update()}
    @objc private func check(_ sender:NSButton) {
        guard let item=boxes.first(where:{$0.value===sender})?.key,available.contains(item) else {return}
        if sender.state == .on {selection.insert(item)} else {selection.remove(item)}
        update()
    }
    private func update() {
        if let calendarBox {
            let sync=calendarBox.state == .on
            action?.isEnabled = sync || !selection.isEmpty
            action?.title = selection.isEmpty ? (sync ? "开启同步" : "保存设置") :
                (sync ? "开启同步并申请聊天权限" : "申请聊天权限")
            return
        }
        action?.title = selection.isEmpty && !initial.isEmpty ? "只用本地任务" : "申请权限"
        action?.isEnabled = !selection.isEmpty || !initial.isEmpty
    }
    @objc private func confirm() {
        if offerCalendar {
            if calendarBox?.state == .on {enableCalendar?()}
            // Calendar-only setup ends here. Never invoke the chat callback
            // with an empty selection, which would turn existing monitors off.
            if selection.isEmpty {finish();return}
            offerCalendar=false
        }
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
