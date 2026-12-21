import AppKit

// Screen coordinates grow upwards. Grow/shrink the panel under its title,
// reserving enough space for full pages even on a shorter final page.
struct PanelAnchor {
    var top:CGFloat?
    mutating func frame(at origin:NSPoint, size:NSSize, reserve:CGFloat, safe:NSRect,
                        pet:NSRect? = nil) -> NSRect {
        let x = max(safe.minX,min(origin.x,safe.maxX-size.width)).rounded()
        let fullHeight = size.height+reserve
        var floor = safe.minY
        if let pet, x < pet.maxX, x+size.width > pet.minX, origin.y >= pet.maxY {
            floor = max(floor,min(origin.y,pet.maxY+4))
        }
        let wanted = top ?? (origin.y + fullHeight)
        let upper = min(safe.maxY,max(floor+fullHeight,wanted)).rounded()
        top = upper
        return rect(x,upper-size.height,size.width,size.height)
    }
}

enum Hit: Equatable {
    case task(String), header, menu, fold, previous, next, pinPrevious, pinNext, none
    case reminder(BoardNotice,Int), calendar(CalendarReminder)
}

// Hold the desaturated card briefly before fading the group as a single layer.
struct PinExit {
    let start:TimeInterval
    let reduced:Bool
    var age:TimeInterval = 0
    private func ease(_ a:Double,_ b:Double) -> CGFloat {
        let x = max(0,min(1,(age-a)/(b-a)))
        return x*x*(3-2*x)
    }
    var gray:CGFloat { reduced ? 1 : ease(0,0.14) }
    var opacity:CGFloat { 1 - ease(0.43, reduced ? 0.58 : 0.72) }
    var collapse:CGFloat { reduced ? 0 : ease(0.72,0.94) }
    var ended:Bool { age >= (reduced ? 0.58 : 0.94) }
}

final class Board: NSView, NSViewToolTipOwner {
    static let width: CGFloat = 342
    static let capacity = 4
    static let step: CGFloat = 68
    static let pinLimit = 2
    static let pinStep: CGFloat = 98
    static var maximumHeight: CGFloat {
        70 + CGFloat(pinLimit)*pinStep + CGFloat(capacity-pinLimit)*step + 32
    }
    static let bar = rect(10,10,width-20,48)
    static let faceBox = rect(16,15,38,38)
    static let fold = rect(width-83,17,32,34)
    static let menu = rect(width-51,17,32,34)
    let avatar: NSImage?
    private(set) var tasks: [TaskRow] = []
    var finishedCount: Int { tasks.filter(\.finished).count }
    var runningCount: Int { tasks.count - finishedCount }
    var status: String {
        if let issue { return issue }
        if runningCount > 0 && finishedCount > 0 { return "\(runningCount) 运行 · \(finishedCount) 完成" }
        if finishedCount > 0 { return "\(finishedCount) 个已完成" }
        return runningCount > 0 ? "\(runningCount) 个运行中" : "空闲"
    }
    private(set) var page = 0
    private(set) var pinPage = 0
    private(set) var pinned = [TaskRow]()
    private(set) var regular = [TaskRow]()
    var pinning = true {
        didSet {
            guard pinning != oldValue else { return }
            partition()
            page = 0
            pinPage = 0
            onReflow?()
            rebuildTargets()
        }
    }
    var retention: Retention = .five
    private func partition() {
        pinned = pinning ? tasks.filter(\.finished).sorted { ($0.finishedAt ?? 0) > ($1.finishedAt ?? 0) } : []
        regular = pinning ? tasks.filter { !$0.finished } : tasks
    }
    private var pinSlots: Int { min(pinned.count,Self.pinLimit) }
    private var pageSize: Int { Self.capacity-pinSlots-(notice == nil ? 0:1) }
    var pages: Int { max(1,(regular.count + pageSize-1)/pageSize) }
    var pinPages: Int { max(1,(pinned.count + Self.pinLimit-1)/Self.pinLimit) }
    private var shownPins: Int { folded ? 0 : min(Self.pinLimit,max(0,pinned.count-pinPage*Self.pinLimit)) }
    private var shownRegular: Int { folded ? 0 : min(pageSize,max(0,regular.count-page*pageSize)) }
    var visible: [TaskRow] {
        guard !folded else { return [] }
        return Array(pinned.dropFirst(pinPage * Self.pinLimit).prefix(shownPins)) +
               Array(regular.dropFirst(page * pageSize).prefix(shownRegular))
    }
    var folded = false
    var privacy = false
    var filter:SourceFilter = .both
    var issue: String? = "连接中"
    var now: Int64 = Int64(Date().timeIntervalSince1970)
    var onClick: ((TaskRow,@escaping (Bool)->Void)->Void)?
    var onDismissed: (()->Void)?
    var onFold: (()->Void)?
    var onReflow: (()->Void)?
    var onMenu: ((NSEvent)->Void)?
    var onMoved: (()->Void)?
    var onReminder: ((BoardNotice,Int)->Void)?
    var onCalendar: ((CalendarReminder)->Void)?
    private(set) var notice: BoardNotice?
    var otherReminders = 0 {
        didSet { if oldValue != otherReminders { needsDisplay = true } }
    }
    var maximumDelay = 10 {
        didSet { if oldValue != maximumDelay { rebuildTargets() } }
    }
    private var noticeHeight: CGFloat { notice == nil ? 0 : 116 }
    private var noticeBox: NSRect { rect(14,66,Self.width-28,109) }
    private var taskTop: CGFloat { 66 + noticeHeight }
    func setNotice(_ next:BoardNotice?) {
        guard notice != next else { return }
        let first = page*pageSize
        notice = next
        page = min(first/pageSize,pages-1)
        onReflow?()
        rebuildTargets()
    }
    var reminderButtons: [(delay:Int,frame:NSRect,title:String)] {
        guard let notice else { return [] }
        let r = noticeBox, y = r.minY+71
        if notice.preview { return [(0,rect(r.minX+12,y,r.width-24,28),"结束预览")] }
        if maximumDelay < 5 { return [(0,rect(r.minX+12,y,r.width-24,28),"知道啦")] }
        if maximumDelay < 10 {
            return [(0,rect(r.minX+12,y,142,28),"知道啦"),
                    (5,rect(r.minX+160,y,142,28),"5 分钟后")]
        }
        return [(0,rect(r.minX+12,y,94,28),"知道啦"),
                (5,rect(r.minX+112,y,91,28),"5 分钟后"),
                (10,rect(r.minX+209,y,93,28),"10 分钟后")]
    }
    private var hovered = Hit.none
    private var pressed = Hit.none
    private var pressedPin: String?
    private var origin = NSPoint.zero
    private var start = NSPoint.zero
    private var tracking: NSTrackingArea?
    private var scrolling: CGFloat = 0
    private var lastScroll: TimeInterval = 0
    private var newIDs = Set<String>()
    private var animationStart: TimeInterval = 0
    private var ticker: Timer?
    private let opened: OpenedPins
    private var opening = Set<String>()
    private var exits = [String:PinExit]()
    private var exitTicker:Timer?
    private func removedHeight(before i:Int) -> CGFloat {
        guard !exits.isEmpty, !folded, pinPages == 1 else { return 0 }
        return pinned.prefix(i).reduce(CGFloat(0)) { total, row in
            let progress = row.completionID.flatMap { exits[$0]?.collapse } ?? 0
            return total + (progress*Self.pinStep).rounded()
        }
    }
    var requiredSize: NSSize {
        let contentHeight = CGFloat(shownPins)*Self.pinStep + CGFloat(shownRegular)*Self.step - removedHeight(before:shownPins)
        return NSSize(width:Self.width,height:70 + noticeHeight + contentHeight + (pages > 1 && !folded ? 32 : 0))
    }
    // Keep the top edge fixed when a partially filled last page is selected.
    var pageOffset: CGFloat {
        guard !folded, !pinned.isEmpty else { return 0 }
        return CGFloat(pinSlots-shownPins)*Self.pinStep + CGFloat(min(pageSize,regular.count)-shownRegular)*Self.step
    }
    override var isFlipped: Bool { true }
    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    init(avatar: NSImage?,opened:OpenedPins = OpenedPins()) {
        self.avatar = avatar
        self.opened = opened
        super.init(frame: rect(0,0,Self.width,70))
        setAccessibilityElement(false)
        setAccessibilityLabel("花店弹幕机")
    }
    required init?(coder: NSCoder) { fatalError() }
    func name(for t: TaskRow) -> String { privacy || t.name.isEmpty ? t.anonymous : t.name }

    func setTasks(_ snapshot: [TaskRow], animate: Bool) {
        opened.prune(now)
        let list = snapshot.filter { row in
            guard let id = row.completionID else { return true }
            return exits[id] != nil || !opened.contains(id)
        }
        guard list != tasks else { return }
        let old = Set(tasks.map(\.key))
        let added = Set(list.map(\.key)).subtracting(old)
        let done = Set(tasks.filter(\.finished).map(\.key))
        let newlyDone = Set(list.filter(\.finished).map(\.key)).subtracting(done)
        let entering = pinning ? added.union(newlyDone) : added
        let previousIds = tasks.map(\.key)
        let oldNames = tasks.map(\.name)
        let oldPage = page
        let oldPinPage = pinPage
        let oldPins = pinned.map(\.key)
        tasks = list
        partition()
        page = min(page,pages-1)
        pinPage = min(pinPage,pinPages-1)
        if !newlyDone.isEmpty { pinPage = 0 }
        if !old.isEmpty && hovered == .none && pressed == .none {
            let justFinished = regular.firstIndex { newlyDone.contains($0.key) }
            let justStarted = regular.lastIndex { !$0.finished && (added.contains($0.key) || done.contains($0.key)) }
            if let focus = justFinished ?? justStarted { page = focus / pageSize }
        }
        if previousIds != list.map(\.key) || oldNames != list.map(\.name) || oldPage != page ||
           oldPinPage != pinPage || oldPins != pinned.map(\.key) {
            onReflow?()
            rebuildTargets()
        }
        needsDisplay = true
        guard animate, !entering.isEmpty, !folded, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        newIDs = entering
        animationStart = ProcessInfo.processInfo.systemUptime
        ticker?.invalidate()
        let timer = Timer(timeInterval:1.0/60, repeats:true) { [weak self] t in
            guard let self else { t.invalidate(); return }
            if self.progress >= 1 {
                self.newIDs.removeAll()
                t.invalidate()
                self.ticker = nil
            }
            self.needsDisplay = true
        }
        timer.tolerance = 0.003
        RunLoop.main.add(timer,forMode:.common)
        ticker = timer
    }
    private var progress: CGFloat {
        min(1,max(0,(ProcessInfo.processInfo.systemUptime-animationStart)/0.27))
    }

    private func activate(_ row:TaskRow, pin:String?) {
        guard let onClick else { return }
        guard let id = pin else { onClick(row) { _ in }; return }
        guard row.completionID == id, !opened.contains(id), opening.insert(id).inserted else { return }
        onClick(row) { [weak self] success in
            guard let self, self.opening.remove(id) != nil, success else { return }
            self.opened.mark(row)
            guard self.pinned.contains(where:{ $0.completionID == id }),
                  self.visible.contains(where:{ $0.completionID == id }) else {
                self.setTasks(self.tasks,animate:false)
                self.onDismissed?()
                return
            }
            self.exits[id] = PinExit(start:ProcessInfo.processInfo.systemUptime,
                                     reduced:NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
            self.needsDisplay = true
            guard self.exitTicker == nil else { return }
            let timer = Timer(timeInterval:1.0/60,repeats:true) { [weak self] t in
                guard let self else { t.invalidate(); return }
                self.advanceExits(at:ProcessInfo.processInfo.systemUptime)
            }
            timer.tolerance = 0.002
            self.exitTicker = timer
            RunLoop.main.add(timer,forMode:.common)
        }
    }
    func advanceExits(at time:TimeInterval) {
        let previous = requiredSize
        var finished = false
        for (key,var exit) in exits {
            exit.age = max(0,time-exit.start)
            if exit.ended { exits.removeValue(forKey:key); finished = true }
            else { exits[key] = exit }
        }
        if exits.isEmpty { exitTicker?.invalidate(); exitTicker = nil }
        if finished {
            setTasks(tasks,animate:false)
            onDismissed?()
        } else if previous != requiredSize { onReflow?() }
        needsDisplay = true
    }

    func rowBox(_ i: Int) -> NSRect {
        let y = taskTop + CGFloat(min(i,shownPins))*Self.pinStep + CGFloat(max(0,i-shownPins))*Self.step
        let offset = removedHeight(before:i)
        let height = (i < shownPins ? Self.pinStep : Self.step)-7
        return rect(14,y-offset,Self.width-32,max(0,height-removedHeight(before:i+1)+offset))
    }
    var pager: NSRect { rect(Self.width/2-58,bounds.height-38,116,26) }
    var pinPager: NSRect { rect(rowBox(0).minX+115,rowBox(0).minY+2,80,26) }

    func rebuildTargets() {
        removeAllToolTips()
        for i in visible.indices {
            addToolTip(rowBox(i), owner:self, userData:nil)
        }
        for button in reminderButtons { addToolTip(button.frame,owner:self,userData:nil) }
        if case .event = notice { addToolTip(eventBody,owner:self,userData:nil) }
        addToolTip(Self.bar,owner:self,userData:nil)
        window?.invalidateCursorRects(for:self)
        if let window { hover(at: convert(window.mouseLocationOutsideOfEventStream,from:nil)) }
        needsDisplay = true
    }
    @objc func view(_ view: NSView, stringForToolTip tag: NSView.ToolTipTag, point pointInView: NSPoint, userData data: UnsafeMutableRawPointer?) -> String {
        switch target(pointInView) {
        case .calendar(let event): return privacy ? "查看花店日历" : event.title + " · 打开花店日历"
        case .reminder(let n,let delay):
            if n.preview { return "关闭示例，不影响正式提醒" }
            return delay == 0 ? "收起本次提醒" : "\(delay) 分钟后再提醒一次"
        case .task(let id):
            guard let t = tasks.first(where:{$0.key == id}) else { return "" }
            if t.source == .gpt {return name(for:t)+"\n切换到 ChatGPT 窗口"}
            return name(for:t) + "\n在 " + t.source.rawValue + " 中打开会话"
        case .pinPrevious: return "上一页置顶任务"
        case .pinNext: return "下一页置顶任务"
        case .fold: return folded ? "展开任务" : "收起任务"
        case .menu: return "显示选项与退出"
        default: return "花店弹幕机 · " + filter.label + "\n拖动移动位置，右键打开菜单"
        }
    }
    override func resetCursorRects() {
        addCursorRect(Self.bar, cursor:.openHand)
        addCursorRect(Self.fold, cursor:.pointingHand)
        addCursorRect(Self.menu, cursor:.pointingHand)
        for button in reminderButtons { addCursorRect(button.frame,cursor:.pointingHand) }
        if case .event = notice { addCursorRect(eventBody,cursor:.pointingHand) }
        for i in visible.indices { addCursorRect(rowBox(i),cursor:.pointingHand) }
        if pages > 1 && !folded { addCursorRect(pager,cursor:.pointingHand) }
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let t = NSTrackingArea(rect:.zero, options:[.inVisibleRect,.mouseMoved,.mouseEnteredAndExited,.activeAlways], owner:self, userInfo:nil)
        addTrackingArea(t)
        tracking = t
    }

    func target(_ p: NSPoint) -> Hit {
        if Self.fold.contains(p) { return .fold }
        if Self.menu.contains(p) { return .menu }
        if Self.bar.contains(p) { return .header }
        if let notice, let button = reminderButtons.first(where:{ $0.frame.contains(p) }) {
            return .reminder(notice,button.delay)
        }
        if case .event(let event) = notice, eventBody.contains(p) { return .calendar(event) }
        if pinPages > 1 && !folded && pinPager.contains(p) { return p.x < pinPager.midX ? .pinPrevious : .pinNext }
        if pages > 1 && !folded && pager.contains(p) { return p.x < pager.midX ? .previous : .next }
        for (i,task) in visible.enumerated() where rowBox(i).contains(p) { return .task(task.key) }
        return .none
    }
    private func hover(at p: NSPoint) {
        let next = target(p)
        if hovered != next { hovered = next; needsDisplay = true }
    }
    override func mouseEntered(with e:NSEvent) { hover(at:convert(e.locationInWindow,from:nil)) }
    override func mouseMoved(with e:NSEvent) { hover(at:convert(e.locationInWindow,from:nil)) }
    override func mouseExited(with e:NSEvent) { hovered = .none; needsDisplay = true }
    override func rightMouseDown(with e:NSEvent) { onMenu?(e) }
    override func mouseDown(with e:NSEvent) {
        if e.modifierFlags.contains(.control) { onMenu?(e); return }
        pressed = target(convert(e.locationInWindow,from:nil))
        pressedPin = nil
        if case let .task(id) = pressed { pressedPin = pinned.first(where:{$0.key == id})?.completionID }
        start = NSEvent.mouseLocation
        origin = window?.frame.origin ?? .zero
        needsDisplay = true
    }
    override func mouseDragged(with e:NSEvent) {
        let screen = NSEvent.mouseLocation
        let dx = screen.x-start.x, dy = screen.y-start.y
        if pressed == .header { window?.setFrameOrigin(.init(x:origin.x+dx,y:origin.y+dy)) }
        else if hypot(dx,dy) > 5 { pressed = .none; needsDisplay = true }
    }
    override func mouseUp(with e:NSEvent) {
        let old = pressed
        let pin = pressedPin
        pressedPin = nil
        pressed = .none
        needsDisplay = true
        if old == .header { onMoved?(); return }
        guard old == target(convert(e.locationInWindow,from:nil)) else { return }
        switch old {
        case .reminder(let n,let delay): onReminder?(n,delay)
        case .calendar(let event): onCalendar?(event)
        case .task(let id):
            if let thread = tasks.first(where:{$0.key==id}) { activate(thread,pin:pin) }
        case .menu: onMenu?(e)
        case .fold: onFold?()
        case .previous: turnPage(-1)
        case .next: turnPage(1)
        case .pinPrevious: turnPinPage(-1)
        case .pinNext: turnPinPage(1)
        default: break
        }
    }
    func turnPage(_ delta:Int) {
        guard pages > 1 && !folded else { return }
        page = (page + delta + pages) % pages
        onReflow?()
        rebuildTargets()
    }
    func turnPinPage(_ delta:Int) {
        guard pinPages > 1 && !folded else { return }
        pinPage = (pinPage + delta + pinPages) % pinPages
        onReflow?()
        rebuildTargets()
    }
    override func scrollWheel(with e:NSEvent) {
        guard !folded, e.momentumPhase.isEmpty else { return }
        let point = convert(e.locationInWindow,from:nil)
        let overPin = (0..<shownPins).contains { rowBox($0).contains(point) }
        guard overPin ? pinPages > 1 : pages > 1 else { return }
        if e.timestamp-lastScroll < 0.32 { return }
        scrolling += e.scrollingDeltaY
        if abs(scrolling) >= (e.hasPreciseScrollingDeltas ? 12 : 1) {
            let delta = scrolling < 0 ? 1 : -1
            if overPin { turnPinPage(delta) } else { turnPage(delta) }
            scrolling = 0
            lastScroll = e.timestamp
        }
    }

    override func draw(_ dirtyRect:NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using:.copy)
        drawHeader()
        if let notice { drawReminder(notice) }
        for (i,task) in visible.enumerated() {
            var r = rowBox(i)
            let pin = i < shownPins
            let exit = pin ? task.completionID.flatMap { exits[$0] } : nil
            if exit?.opacity == 0 { continue }
            let arriving = exit == nil && newIDs.contains(task.key)
            var opacity = exit?.opacity ?? 1
            if arriving {
                let remaining = pow(1-progress,3)
                r.origin.x -= pin ? 0 : 6*remaining
                r.origin.y += (pin ? -8:7)*remaining
                opacity = 1-remaining
            }
            let context = NSGraphicsContext.current?.cgContext
            if opacity < 1 {
                NSGraphicsContext.saveGraphicsState()
                context?.setAlpha(opacity)
                context?.beginTransparencyLayer(auxiliaryInfo:nil)
            }
            if pin { drawSuperChat(task,r,slot:i,gray:exit?.gray ?? 0) }
            else { drawRow(task,r) }
            if opacity < 1 {
                context?.endTransparencyLayer()
                NSGraphicsContext.restoreGraphicsState()
            }
        }
        if pages > 1 && !folded {
            let p = pager
            painted(roundPath(p,13),color(0x4b342a,0.97))
            glyph("chevron.left",rect(p.minX+5,p.minY,22,26),11,color(0xffefda),.bold)
            glyph("chevron.right",rect(p.maxX-27,p.minY,22,26),11,color(0xffefda),.bold)
            label("\(page+1) / \(pages)",p,12,.semibold,color(0xfff8ea),align:.center,time:true)
        }
    }
    var eventBody: NSRect { rect(noticeBox.minX,noticeBox.minY,noticeBox.width,69) }
    private func drawReminder(_ n:BoardNotice) {
        let r = noticeBox
        let card = roundPath(r,16)
        let calendar = n.daily == nil
        let ink = color(calendar ? 0x293f30 : 0x453359), primaryInk = color(calendar ? 0x3e7053 : 0x704f95)
        painted(card,color(calendar ? 0xf0f8e8 : 0xf7f1ff))
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        let strip = rect(r.minX,r.minY,r.width,30)
        NSGradient(starting:color(calendar ? 0x365d48 : 0x7752a6),ending:color(calendar ? 0x739655 : 0x9a71b6))?.draw(in:strip,angle:0)
        if otherReminders > 0 {
            label("+\(otherReminders)",rect(r.minX+157,r.minY,39,30),11,.bold,.white,align:.center)
        } else {
            glint(r.minX+178,r.minY+16,5,0.68)
            glint(r.minX+190,r.minY+10,2.4,0.9)
        }
        NSGraphicsContext.restoreGraphicsState()
        line(card,color(calendar ? 0x7b9b64 : 0x9f7cba),1.1)
        glyph(calendar ? "calendar" : "bell.fill",rect(r.minX+11,r.minY,18,30),12,.white,.semibold)
        let time = rect(r.maxX-115,r.minY+5,104,20)
        fill(roundPath(time,10),color(calendar ? 0x203d28 : 0x3f245f,0.32))
        let heading = rect(r.minX+34,r.minY,otherReminders > 0 ? 123 : 143,30)
        switch n {
        case .daily(let daily):
            label((daily.preview ? "预览 · " : "奶绿提醒 · ") + daily.activity.spec.heading,heading,13.5,.bold,.white)
            label("本地  " + daily.clock,time,11.5,.semibold,.white,align:.center,time:true)
            label(daily.message,rect(r.minX+14,r.minY+32,r.width-28,36),15.4,.semibold,ink)
        case .event(let event):
            let kind = event.isLive && !privacy ? "奶绿直播" : "花店日历"
            let prefix = event.preview ? "日历预览" : event.snoozed ? "日历 · 再次提醒" : kind
            label(prefix,heading,13.5,.bold,.white)
            label(event.timeLabel,time,11.5,.semibold,.white,align:.center,time:true)
            label(n.title(privateMode:privacy),rect(r.minX+14,r.minY+32,r.width-49,36),15.4,.semibold,ink)
            glyph("chevron.right",rect(r.maxX-29,r.minY+32,17,36),11,primaryInk,.semibold)
        }
        for button in reminderButtons {
            let hit = Hit.reminder(n,button.delay)
            let primary = button.delay == 0
            let shape = roundPath(button.frame,12)
            fill(shape,primary ? primaryInk : color(calendar ? 0xdeedd5 : 0xe9dcf7))
            if pressed == hit { fill(shape,color(0x36214b,0.16)) }
            else if hovered == hit { fill(shape,primary ? color(0xffffff,0.13) : primaryInk.withAlphaComponent(0.10)) }
            label(button.title,button.frame,12.5,.bold,primary ? .white : ink,align:.center)
        }
    }
    private func drawHeader() {
        let path = roundPath(Self.bar,24)
        painted(path,color(0x53392e))
        plaid(path)
        line(path,color(0xf8d699,0.94),1)
        portrait(avatar,Self.faceBox)
        label("花店",rect(64,20,36,27),17.5,.bold,color(0xdff3a4),align:.center)
        label("弹幕机",rect(100,20,54,27),17.5,.bold,color(0xfff9ed),align:.center)
        let active = runningCount > 0
        let done = finishedCount > 0
        let badge = rect(164,22,91,24)
        let fg = color(issue != nil ? 0xffde9f : active ? 0xe2f5a2 : done ? 0xb7f2d1 : 0xf1e5d7)
        fill(roundPath(badge,12),color(issue != nil ? 0x7e4b24 : active ? 0x354127 : done ? 0x214936 : 0x402e28,0.94))
        line(roundPath(badge,12),fg.withAlphaComponent(0.22),0.8)
        if issue != nil || (active && done) {
            label(status,badge,status.count > 11 ? 10.5:11.5,.semibold,fg,align:.center)
        } else if done {
            completionMark(in:rect(badge.minX+6,22,16,24),radius:6,fillColor:fg,checkColor:color(0x214936))
            label(status,rect(badge.minX+22,22,64,24),12,.semibold,fg,align:.center)
        } else {
            if active {
                for j in 0...2 {
                    let h:CGFloat = [6,12,8][j]
                    fill(roundPath(rect(badge.minX+11+CGFloat(j)*4,badge.midY-h/2,2.2,h),1.1),fg)
                }
            } else { glyph("moon.fill",rect(badge.minX+15,23,20,22),11,fg) }
            label(status,rect(badge.minX+(active ? 23:33),22,active ? 62:42,24),12,.semibold,fg,align:.center)
        }
        for (h,r,s) in [(Hit.fold,Self.fold,folded ? "chevron.down":"chevron.up"),(.menu,Self.menu,"ellipsis")] {
            if hovered == h { fill(roundPath(r.insetBy(dx:1,dy:2),15),color(0xfff7df,0.14)) }
            glyph(s,r,h == .fold ? 12:15,color(0xfff7e8),.bold)
        }
    }
    // Pair a visible name with color. The same badge stays on the card
    // before and after a task moves to the Super Chat section.
    private func sourceBadge(_ source:TaskSource,x:CGFloat,y:CGFloat,pin:Bool=false,gray:CGFloat=0)->CGFloat {
        let width:CGFloat = source == .codex ? 49 : source == .cowork ? 62 : source == .chat ? 54 : source == .gpt ? 66 : 82
        let r=rect(x,y,width,18)
        let bg=color(pin ? (source.isOpenAI ? 0xffcfce:0xffe688) : (source.isOpenAI ? 0xf4e6ce:0xc8eaba))
        let fg=color(pin ? (source.isOpenAI ? 0x8d2030:0x684007) : (source.isOpenAI ? 0x654229:0x285631))
        fill(roundPath(r,7),bg.blended(withFraction:gray,of:color(0xd7d7d7)) ?? bg)
        label(source.shortName,r,11.2,.bold,fg.blended(withFraction:gray,of:color(0x545454)) ?? fg,align:.center,rounded:true)
        return r.maxX
    }
    private func drawSuperChat(_ task:TaskRow, _ r:NSRect, slot:Int, gray:CGFloat) {
        // Color is a property of the source, independent of completion
        // time, page, display slot and other cards disappearing.
        let golden = !task.source.isOpenAI
        let hot = gray == 0 && hovered == .task(task.key)
        let down = gray == 0 && pressed == .task(task.key)
        func tint(_ base:Int, _ muted:Int) -> NSColor {
            if gray == 0 { return color(base) }
            if gray == 1 { return color(muted) }
            return color(base).blended(withFraction:gray,of:color(muted)) ?? color(muted)
        }
        let ink = tint(golden ? 0x593107 : 0x871f31,0x505050)
        let heading = tint(golden ? 0x573505 : 0xffffff,0x505050)
        let shade = tint(golden ? 0x795018 : 0x893947,0x676767)
        let edge = tint(golden ? 0xe4af26 : 0xe45a5e,0xaaaaaa)
        let track = tint(golden ? 0xb97003 : 0xb51e35,0x828282)
        let card = roundPath(r,15)
        let cream = tint(golden ? 0xfff6cb : 0xffe6e4,0xefefef)
        painted(card,cream)
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        let strip = rect(r.minX,r.minY,r.width,30)
        let left = tint(golden ? 0xffe578 : 0xd83642,0xdcdcdc)
        let right = tint(golden ? 0xffcb36 : 0xb61d35,0xc2c2c2)
        NSGradient(starting:left,ending:right)?.draw(in:strip,angle:0)
        if down { fill(card,ink.withAlphaComponent(0.06)) }
        else if hot { fill(card,color(0xffffff,golden ? 0.18:0.065)) }
        let remaining = task.secondsRemaining(now,retention:retention)
        let fraction = CGFloat(remaining)/CGFloat(max(1,retention.seconds))
        fill(roundPath(rect(r.minX,strip.maxY-2.5,r.width,2.5),0),ink.withAlphaComponent(0.09))
        if fraction > 0 {
            fill(roundPath(rect(r.minX,strip.maxY-2.5,r.width*fraction,2.5),1.25),golden ? track:tint(0x83162c,0x828282))
        }
        let hasControls = slot == 0 && pinPages > 1
        if !hasControls {
            glint(r.minX+133,r.minY+15,5.5,0.66)
            glint(r.minX+144,r.minY+8,2.8,0.82)
            glint(r.minX+185,r.minY+13,8.5,0.42)
            glint(r.minX+196,r.minY+19,3.5,0.7)
        }
        NSGraphicsContext.restoreGraphicsState()
        line(card, hot ? track : edge, hot ? 1.6:1)
        glyph("pin.fill",rect(r.minX+10,r.minY+1,20,26),12,heading,.semibold)
        label("Super Chat",rect(r.minX+32,r.minY,82,28),13.5,.heavy,heading,rounded:true)
        if hasControls {
            let controls = pinPager.offsetBy(dx:r.minX-14,dy:r.minY-taskTop)
            let over = hovered == .pinPrevious || hovered == .pinNext
            fill(roundPath(controls.insetBy(dx:0,dy:2),11),golden ? color(0xffffff,over ? 0.65:0.36) : tint(0x76091f,0xffffff).withAlphaComponent(over ? 0.47:0.28))
            glyph("chevron.left",rect(controls.minX+1,controls.minY,19,26),10,heading,.bold)
            glyph("chevron.right",rect(controls.maxX-20,controls.minY,19,26),10,heading,.bold)
            label("\(pinPage+1) / \(pinPages)",controls,11,.bold,heading,align:.center,time:true)
        }
        let timer = rect(r.maxX-91,r.minY+4,80,20)
        fill(roundPath(timer,10),ink.withAlphaComponent(golden ? 0.10:0.32))
        if gray >= 0.5 {
            glyph("checkmark",rect(timer.minX+11,timer.minY,16,20),10,ink,.bold)
            label("已查看",rect(timer.minX+29,timer.minY,42,20),11.5,.semibold,ink,align:.center)
        } else {
            label("置顶",rect(timer.minX+7,timer.minY,26,20),11,.semibold,heading,align:.center)
            label(TaskRow.clock(remaining),rect(timer.minX+33,timer.minY,41,20),12,.bold,heading,align:.center,time:true)
        }
        label(name(for:task),rect(r.minX+14,r.minY+36,r.width-55,22),15,.bold,tint(0x34261e,0x525252))
        let arrow = rect(r.maxX-37,r.minY+34,26,26)
        if hot { fill(roundPath(arrow,13),edge.withAlphaComponent(0.26)) }
        if gray < 0.5 { glyph("arrow.up.right",arrow,13,ink,.bold) }
        let meta = r.minY+60
        let x=sourceBadge(task.source,x:r.minX+14,y:meta+1,pin:true,gray:gray)+8
        completionMark(in:rect(x,meta,14,20),radius:6.6,fillColor:track,checkColor:.white)
        label("已完成",rect(x+18,meta,40,20),12,.semibold,ink)
        label(task.elapsed(now),rect(x+64,meta,74,20),12,.medium,shade,time:true)
        label(task.finishedAgo(now),rect(r.maxX-80,meta,66,20),11.5,.medium,shade,align:.right)
    }
    private func drawRow(_ task: TaskRow, _ r: NSRect) {
        let a = task.activity(now)
        let highlight = hovered == .task(task.key), down = pressed == .task(task.key)
        let claude = !task.source.isOpenAI
        let ink = color(claude ? 0x275736 : [0x506821,0x296654,0x934e29][a.theme])
        let base = color(claude ? 0xc3e6b4 : [0xe6efc7,0xd8eee1,0xffe5c7][a.theme])
        let path = balloon(r)
        let paper = claude ? (down ? 0xc7edbd : highlight ? 0xe7fbdb : 0xdcf5d0) :
                             (down ? 0xeff4d6 : highlight ? 0xfffef6 : 0xfffaf0)
        painted(path,color(paper,0.985))
        line(path,color(claude ? (highlight ? 0x61954f:0x9bc78d) : (highlight ? 0x9ca954:0xe3ccaa)),highlight ? 1.5:0.85)
        let tile = rect(r.minX+12,r.minY+12,37,37)
        fill(roundPath(tile,12),base)
        if task.finished {
            completionMark(in:tile,radius:11,fillColor:ink,checkColor:color(0xf6fff7))
        } else { glyph(a.icon,tile,17,ink,.semibold) }
        let x = r.minX+61
        label(name(for:task),rect(x,r.minY+7,r.width-97,23),14,.semibold,color(claude ? 0x203e28:0x39271f))
        let start=sourceBadge(task.source,x:x,y:r.minY+32)+7
        label(a.label,rect(start,r.minY+31,55,21),12,.medium,ink)
        let dot=start+(a.label.count > 3 ? 55:43)
        fill(NSBezierPath(ovalIn:rect(dot,r.minY+40,3,3)),color(claude ? 0x7eaa76:0xc3b19c))
        label(task.elapsed(now),rect(dot+9,r.minY+31,r.maxX-dot-28,21),12,.medium,color(claude ? 0x416646:0x735f50),time:true)
        let arrow = rect(r.maxX-34,r.midY-13,26,26)
        if highlight { fill(roundPath(arrow,13),base) }
        glyph("arrow.up.right",arrow,13,highlight || task.finished ? ink : color(claude ? 0x507e48:0x90775e),.semibold)
    }
}
