import AppKit

final class Overlay: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let prefs = UserDefaults.standard
    private let schedule = ReminderSchedule(prefs:.standard)
    @MainActor private lazy var weixin = WeixinBot(schedule:schedule)
    private var preview: (activity:Activity, until:Date)?
    private var reminderOnly = false
    private let store = TaskFeed()
    private let windows = DesktopStatus(.chat)
    private let chatGPT = DesktopStatus(.gpt)
    private var disk = FeedSnapshot()
    private let queue = DispatchQueue(label:"nailv.overlay.read",qos:.utility)
    private var loading = false
    private var initialized = false
    private var filter:SourceFilter {SourceFilter(rawValue:prefs.integer(forKey:"taskSources")) ?? .both}
    private var codexIssue:String?
    private var visibility = true
    private var showUntilNextTask = CommandLine.arguments.contains("--show-companions")
    private var idleHidden: Bool { prefs.bool(forKey:"idleHidden") }
    private var retention: Retention { Retention(rawValue:prefs.integer(forKey:"retentionMinutes")) ?? .five }
    private var errorMessage: String?
    private var jumpErrorUntil: TimeInterval = 0
    private var clock: Timer?
    private var refresher: Timer?
    private var position: NSPoint?
    private var anchor = PanelAnchor()
    private var companion: NSRect?
    private var panel: NSPanel!
    private var board: Board!
    private var item: NSStatusItem!
    private let menu = NSMenu()
    private var statusText = ""
    private var menuTasks: [TaskRow] = []

    func applicationDidFinishLaunching(_ note: Notification) {
        prefs.register(defaults:["alpha":100,"retentionMinutes":Retention.five.rawValue,"pinCompleted":true])
        let avatar = Bundle.main.url(forResource:"Portrait",withExtension:"png").flatMap { NSImage(contentsOf:$0) }
        board = Board(avatar:avatar,opened:OpenedPins(prefs:prefs))
        board.folded = prefs.bool(forKey:"fold")
        board.privacy = prefs.bool(forKey:"privacy")
        board.pinning = prefs.bool(forKey:"pinCompleted")
        board.retention = retention
        board.filter = filter
        panel = NSPanel(contentRect:board.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "花店弹幕机"
        panel.contentView = board
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.animationBehavior = .none
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        panel.isMovableByWindowBackground = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.alphaValue = CGFloat(max(60,min(100,prefs.integer(forKey:"alpha"))))/100
        board.onReflow = { [weak self] in self?.resize() }
        board.onMoved = { [weak self] in self?.moved() }
        board.onFold = { [weak self] in self?.toggleFold() }
        board.onClick = { [weak self] t,complete in self?.jump(t,completion:complete) }
        board.onDismissed = { [weak self] in self?.updateUI() }
        board.onReminder = { [weak self] notice,delay in
            self?.answer(notice,delay:delay)
        }
        board.onMenu = { [weak self] e in
            guard let self else { return }
            NSMenu.popUpContextMenu(self.menu,with:e,for:self.board)
        }
        menu.delegate = self
        item = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        item.button?.image = NSImage(systemSymbolName:"bubble.left.and.bubble.right.fill",accessibilityDescription:"花店弹幕机")
        item.button?.imagePosition = .imageLeading
        item.button?.font = NSFont.monospacedDigitSystemFont(ofSize:12,weight:.medium)
        item.menu = menu
        if let saved = prefs.string(forKey:"origin") {
            position = NSPointFromString(saved)
            if let top = prefs.object(forKey:"panelTop") as? NSNumber { anchor.top = CGFloat(top.doubleValue) }
        }
        companion = Self.petFrame()
        weixin.avatar = avatar
        weixin.onScheduleChange = { [weak self] in self?.checkSchedule() }
        Task { [weak self] in await self?.weixin.start() }
        checkSchedule()
        resize()
        board.rebuildTargets()
        updateUI()
        windows.onChange = { [weak self] in self?.renderTasks() }
        chatGPT.onChange = { [weak self] in self?.renderTasks() }
        windows.start()
        chatGPT.start()
        DispatchQueue.main.asyncAfter(deadline:.now()+0.9) { [weak self] in
            guard let self else {return}
            ChatAccess.present([self.chatGPT,self.windows],firstLaunch:true)
        }
        sample()
        refresher = Timer.scheduledTimer(withTimeInterval:1.6,repeats:true) { [weak self] _ in self?.sample() }
        refresher?.tolerance = 0.18
        let timer = Timer(timeInterval:1,repeats:true) { [weak self] _ in self?.tick() }
        timer.tolerance = 0.1
        RunLoop.main.add(timer,forMode:.common)
        clock = timer
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(revealPanel(_:)),
            name:Notification.Name("io.github.nailv-desktop.taskbubbles.show"),object:"io.github.nailv-desktop.together",suspensionBehavior:.deliverImmediately)
        if CommandLine.arguments.contains("--connect-weixin") {
            DispatchQueue.main.async { [weak self] in self?.weixin.openPairing() }
        }
    }
    func applicationWillTerminate(_ notification:Notification) {
        weixin.shutdown()
        DistributedNotificationCenter.default().removeObserver(self)
    }
    @objc private func revealPanel(_ event:Notification) {
        NSApp.unhideWithoutActivation()
        if !panel.isVisible || reminderOnly {
            visibility = true
            reminderOnly = false
            board.folded = prefs.bool(forKey:"fold")
            showUntilNextTask = board.tasks.isEmpty
            resize()
            board.rebuildTargets()
            updateUI()
        }
        panel.orderFrontRegardless()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication, hasVisibleWindows flag:Bool) -> Bool {
        visibility = true
        reminderOnly = false
        if board.tasks.isEmpty && idleHidden { prefs.set(false,forKey:"idleHidden") }
        board.folded = false
        prefs.set(false,forKey:"fold")
        resize()
        board.rebuildTargets()
        updateUI()
        panel.orderFrontRegardless()
        return false
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        if panel != nil {
            companion = Self.petFrame()
            resize()
        }
    }
    @objc private func wake() {
        companion = Self.petFrame()
        checkSchedule()
        sample()
        resize()
    }

    // Only read the companion panel's geometry when placing the board.
    // WindowServer measures y from the upper edge of the primary display.
    static func petFrame() -> NSRect? {
        guard let pid = NSRunningApplication.runningApplications(withBundleIdentifier:"io.github.nailv-desktop.teatime").first?.processIdentifier,
              let primary = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] else { return nil }
        for entry in windows where (entry[kCGWindowOwnerPID as String] as? Int32)==pid {
            guard let dict = entry[kCGWindowBounds as String] as? [String:Any],
                  let b = CGRect(dictionaryRepresentation:dict as CFDictionary),
                  b.height > 80, b.width > 40, b.height > b.width else { continue }
            return NSRect(x:b.minX,y:primary.frame.maxY-b.maxY,width:b.width,height:b.height)
        }
        return nil
    }
    static func beside(_ pet: NSRect, _ safe: NSRect, _ size: NSSize) -> NSPoint {
        let margin: CGFloat = 4
        let maxHeight = Board.maximumHeight
        let above = NSPoint(x:pet.maxX-size.width+12,y:pet.maxY+margin)
        if above.y+maxHeight <= safe.maxY { return above }
        if pet.minX-size.width-margin >= safe.minX {
            return NSPoint(x:pet.minX-size.width-margin,y:pet.minY+19)
        }
        if pet.maxX+size.width+margin <= safe.maxX {
            return NSPoint(x:pet.maxX+margin,y:pet.minY+19)
        }
        if pet.minY-size.height-margin >= safe.minY {
            return NSPoint(x:pet.maxX-size.width+12,y:pet.minY-size.height-margin)
        }
        return above
    }

    private func resize() {
        let size = board.requiredSize
        let pivot = position.map { NSPoint(x:$0.x+size.width/2,y:$0.y+24) } ?? companion.map { NSPoint(x:$0.midX,y:$0.midY) }
        let display = pivot.flatMap { p in NSScreen.screens.first(where:{ $0.frame.contains(p) }) }
        guard let safe = (display ?? NSScreen.main)?.visibleFrame else { return }
        var p = NSPoint(x:safe.maxX-size.width-12,y:safe.minY+296)
        if display != nil {
            if let position { p = position }
            else if let companion { p = Self.beside(companion,safe,size) }
        }
        var next = anchor
        if let top = next.top, !(safe.minY...safe.maxY).contains(top) { next.top = nil }
        let frame = next.frame(at:p,size:size,reserve:board.pageOffset,safe:safe,pet:companion)
        if initialized {
            if position != nil && display != nil && next.top != anchor.top {
                prefs.set(Double(frame.maxY),forKey:"panelTop")
            }
            anchor = next
        }
        panel.setFrame(frame,display:true)
        board.setFrameSize(size)
    }
    private func moved() {
        position = NSPoint(x:panel.frame.minX,y:panel.frame.minY-board.pageOffset)
        anchor.top = panel.frame.maxY
        resize()
        let origin = NSPoint(x:panel.frame.minX,y:panel.frame.minY-board.pageOffset)
        position = origin
        prefs.set(NSStringFromPoint(origin),forKey:"origin")
        prefs.set(Double(panel.frame.maxY),forKey:"panelTop")
        board.rebuildTargets()
    }
    private func sample() {
        guard !loading else { return }
        loading = true
        let source = store
        let keep = retention, mode = filter
        queue.async { [weak self] in
            let result = source.read(filter:mode,retention:keep)
            DispatchQueue.main.async { self?.receive(result,readWith:keep,mode:mode) }
        }
    }
    private func receive(_ result:FeedSnapshot,readWith keep:Retention,mode:SourceFilter) {
        loading = false
        guard keep == retention && mode == filter else { sample(); return }
        disk=result
        renderTasks()
    }
    private func renderTasks() {
        let extra=(windows.enabled ? windows.rows:[]) + (chatGPT.enabled ? chatGPT.rows:[])
        var result=disk.withWindows(extra,now:Int64(Date().timeIntervalSince1970),retention:retention)
        if chatGPT.status == .online && result.codexIssue == StoreError.missing.description {
            result.codexIssue=nil
        }
        if filter == .codex {result.rows.removeAll{!$0.source.isOpenAI}}
        if filter == .claude {result.rows.removeAll{$0.source.isOpenAI};result.codexIssue=nil}
        codexIssue=result.codexIssue
        errorMessage=result.issue
        board.now = Int64(Date().timeIntervalSince1970)
        let first = !initialized
        initialized = true
        board.setTasks(result.rows,animate:!first && visibility)
        if !board.tasks.isEmpty { showUntilNextTask = false }
        if first { resize() }
        updateUI()
    }
    private func tick() {
        checkSchedule()
        if jumpErrorUntil > 0 && ProcessInfo.processInfo.systemUptime >= jumpErrorUntil {
            jumpErrorUntil = 0
            updateUI()
        }
        guard panel.isVisible, !board.folded, !board.tasks.isEmpty else { return }
        board.now = Int64(Date().timeIntervalSince1970)
        if board.finishedCount > 0 {
            let keep = board.retention
            let current = board.tasks.filter { !$0.finished || $0.secondsRemaining(board.now,retention:keep) > 0 }
            if current.count != board.tasks.count {
                board.setTasks(current,animate:false)
                updateUI()
            }
        }
        board.needsDisplay = true
    }
    private func updateUI() {
        let running = board.runningCount
        let done = board.finishedCount
        let issue = jumpErrorUntil > 0 ? "未能打开" : errorMessage ?? (initialized ? nil : "连接中")
        if board.issue != issue { board.issue = issue; board.needsDisplay = true }
        // Keep the last completed row clickable even with auto-hide enabled.
        let shouldShow = reminderOnly || (visibility && (showUntilNextTask || board.notice != nil || !(idleHidden && board.tasks.isEmpty && issue == nil)))
        if panel.isVisible != shouldShow {
            if shouldShow { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
        }
        let tip = board.status
        let cx=board.tasks.filter{$0.source.isOpenAI && !$0.finished}.count
        let split=filter == .both ? "\nGPT 运行中 \(cx) · Claude 运行中 \(running-cx)" : "\n" + filter.label
        item.button?.toolTip = "花店弹幕机 · " + tip + split + (board.notice.map { "\n奶绿提醒 · " + $0.activity.spec.title } ?? "")
        let mark = board.notice == nil ? "bubble.left.and.bubble.right.fill" : "bell.badge.fill"
        if item.button?.image?.accessibilityDescription != mark {
            let image = NSImage(systemSymbolName:mark,accessibilityDescription:mark)
            item.button?.image = image
        }
        item.button?.setAccessibilityLabel(board.notice.map { "奶绿提醒 · " + $0.activity.spec.title } ?? "花店弹幕机")
        if tip != statusText {
            statusText = tip
            let counts = (running > 0 ? " \(running)" : "") + (done > 0 ? " ✓\(done)" : "")
            item.button?.title = issue != nil ? " !" : counts
        }
    }
    private func jump(_ thread: TaskRow, completion:((Bool)->Void)? = nil) {
        Launcher.open(thread) { [weak self] ok in
            completion?(ok)
            guard let self else { return }
            if !ok {
                self.jumpErrorUntil = ProcessInfo.processInfo.systemUptime + 4
                NSSound.beep()
            } else { self.jumpErrorUntil = 0 }
            self.updateUI()
        }
    }
    private func add(_ text:String, _ action:Selector? = nil, check:Bool? = nil) -> NSMenuItem {
        let entry = NSMenuItem(title:text,action:action,keyEquivalent:"")
        entry.target = self
        if let check { entry.state = check ? .on:.off }
        menu.addItem(entry)
        return entry
    }
    private func addSourceStatus(_ source:TaskSource, issue:String?) {
        let codex=source == .codex
        let app=codex ? "Codex" : (source == .gpt ? "ChatGPT" : windows.enabled ? "Claude 与 Cowork" : "本地 Cowork")
        let enabled=source.isOpenAI ? filter != .claude : filter != .codex
        let rows=board.tasks.filter{source.isOpenAI ? $0.source==source : !$0.source.isOpenAI}
        let active=rows.filter{!$0.finished}.count, done=rows.count-active
        let running=NSRunningApplication.runningApplications(withBundleIdentifier:source.bundleID).contains{$0.isFinishedLaunching}
        let info:String
        if !enabled { info="已关闭" }
        else if let issue { info=issue }
        else if !initialized { info="连接中" }
        else if !rows.isEmpty {
            info=[active>0 ? "\(active) 个进行中" : nil,done>0 ? "\(done) 个已完成" : nil].compactMap{$0}.joined(separator:" · ")
        } else if source == .gpt {
            info=chatGPT.status == .online ? "已连接 · 空闲" : chatGPT.status.rawValue
        } else if !codex {
            info=windows.enabled ? (windows.status == .online ? "已连接 · 空闲" : windows.status.rawValue) : "暂无任务"
        } else {info=running ? "已就绪 · 空闲" : "空闲 · 应用未启动"}
        let e=add(app+" · "+info,#selector(showApplication(_:)))
        e.tag=source.isOpenAI ? 0 : 1
        let symbol = enabled && issue != nil ? "exclamationmark.triangle" :
            !enabled ? "minus.circle" : active>0 ? "waveform" : running ? "checkmark.circle" : "moon"
        e.image=NSImage(systemSymbolName:symbol,accessibilityDescription:info)
        e.toolTip=source.isOpenAI ? "打开 ChatGPT 客户端" : "打开 Claude。可在任务来源中启用普通聊天和云端会话。"
    }
    private func checkSchedule(now:Date = Date()) {
        schedule.refreshTimeZone(now:now)
        var next = schedule.due(at:now)
        if let p = preview {
            if next == nil && now < p.until {
                let start = schedule[p.activity].scheduled(on:now)
                next = ReminderNotice(activity:p.activity,scheduled:start,fire:start,preview:true)
            } else { preview = nil }
        }
        if let next, !next.preview, let upcoming = schedule.next(after:now) {
            let gap = upcoming.fire.timeIntervalSince(now)
            board.maximumDelay = gap > 600 ? 10 : gap > 300 ? 5 : 0
        } else { board.maximumDelay = 10 }
        guard next != board.notice else { return }
        if reminderOnly {
            board.folded = prefs.bool(forKey:"fold")
            reminderOnly = false
        }
        // The task panel may be folded or hidden for privacy. Only bring up
        // the reminder then, and return to the existing preference on dismissal.
        if !visibility && next != nil {
            reminderOnly = true
            board.folded = true
        }
        board.setReminder(next)
        updateUI()
        if let notice = next {
            panel.orderFrontRegardless()
            MainActor.assumeIsolated { weixin.notify(notice) }
            if schedule.claimWave(notice) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name("io.github.nailv-desktop.taskbubbles.clockOut"),
                    object:"io.github.nailv-desktop.taskbubbles",userInfo:nil,deliverImmediately:true)
            }
        }
    }
    private func answer(_ notice:ReminderNotice,delay:Int) {
        guard board.notice == notice else { return }
        let now = Date()
        if notice.preview { preview = nil }
        else { schedule.respond(notice,delay:delay,now:now) }
        checkSchedule(now:now)
    }
    private func addSchedule() {
        let submenu = NSMenu()
        let now = Date()
        let entry = add("日程表")
        entry.image = NSImage(systemSymbolName:"calendar",accessibilityDescription:"日程表")
        entry.submenu = submenu
        @discardableResult
        func option(_ title:String, _ action:Selector? = nil, checked:Bool? = nil,
                    in target:NSMenu? = nil) -> NSMenuItem {
            let e = NSMenuItem(title:title,action:action,keyEquivalent:"")
            e.target = self
            if let checked { e.state = checked ? .on : .off }
            (target ?? submenu).addItem(e)
            return e
        }
        option("Mac 本地时间 · " + schedule.nextLabel(at:now))
        if !schedule.enabled { option("在下方选择一项，勾选「启用提醒」") }
        submenu.addItem(.separator())
        for rule in schedule.rules {
            let kind = rule.activity
            let row = option(rule.label,checked:rule.enabled)
            let choices = NSMenu()
            row.submenu = choices
            option("启用提醒",#selector(toggleReminder(_:)),checked:rule.enabled,in:choices).representedObject = kind.rawValue
            option("修改时间…",#selector(editReminder(_:)),in:choices).representedObject = kind.rawValue
            if board.notice?.preview != false {
                option("预览提醒",#selector(previewReminder(_:)),in:choices).representedObject = kind.rawValue
            }
        }
        submenu.addItem(.separator())
        if let notice = board.notice {
            option(notice.preview ? "结束预览" : "知道啦 · " + notice.activity.spec.title,
                   #selector(acknowledgeFromMenu(_:))).representedObject = notice
            if !notice.preview {
                for delay in [5,10] where delay <= board.maximumDelay {
                    let e = option("\(delay) 分钟后再提醒",#selector(acknowledgeFromMenu(_:)))
                    e.tag = delay
                    e.representedObject = notice
                }
            }
            submenu.addItem(.separator())
        }
        option("奶绿挥手",#selector(toggleWave),checked:schedule.wave)
    }
    @objc private func acknowledgeFromMenu(_ sender:NSMenuItem) {
        if let notice = sender.representedObject as? ReminderNotice { answer(notice,delay:sender.tag) }
    }
    @objc private func toggleReminder(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String, let kind = Activity(rawValue:id) else { return }
        preview = nil
        schedule.setEnabled(kind,!schedule[kind].enabled,now:Date())
        checkSchedule()
    }
    @objc private func toggleWave() { schedule.toggleWave() }
    @objc private func previewReminder(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String, let kind = Activity(rawValue:id) else { return }
        preview = (kind,Date().addingTimeInterval(12))
        checkSchedule()
    }
    @objc private func editReminder(_ sender:NSMenuItem) {
        guard let id = sender.representedObject as? String, let kind = Activity(rawValue:id) else { return }
        let alert = NSAlert()
        alert.messageText = kind.spec.title
        alert.informativeText = kind.frequency + "，按 Mac 本地时间提醒。修改时间后请勾选「启用提醒」。"
        let picker = NSDatePicker(frame:rect(0,0,190,30))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .hourMinute
        picker.locale = Locale(identifier:"zh_CN")
        picker.timeZone = ReminderSchedule.calendar.timeZone
        picker.dateValue = schedule[kind].scheduled(on:Date())
        alert.accessoryView = picker
        alert.addButton(withTitle:"保存")
        alert.addButton(withTitle:"取消")
        NSApp.activate(ignoringOtherApps:true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let parts = ReminderSchedule.calendar.dateComponents([.hour,.minute],from:picker.dateValue)
        preview = nil
        if !schedule.changeTime(kind,hour:parts.hour!,minute:parts.minute!,now:Date()) {
            let warning = NSAlert()
            warning.messageText = "这个时间已有其他提醒"
            warning.informativeText = "已保留原时间。请选择一个不同的时间。"
            warning.runModal()
        }
        checkSchedule()
    }
    @objc private func showApplication(_ sender:NSMenuItem) {
        let source:TaskSource=sender.tag == 0 ? .codex : .chat
        let ws=NSWorkspace.shared
        guard let url=ws.urlForApplication(withBundleIdentifier:source.bundleID),
              Bundle(url:url)?.bundleIdentifier==source.bundleID else {NSSound.beep();return}
        let c=NSWorkspace.OpenConfiguration()
        c.activates=true
        ws.openApplication(at:url,configuration:c) { _,err in
            if err != nil {DispatchQueue.main.async {NSSound.beep()}}
        }
    }
    @objc private func openPet() {
        let id = "io.github.nailv-desktop.teatime"
        if NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{ !$0.isTerminated }) {
            DistributedNotificationCenter.default().postNotificationName(Notification.Name("io.github.nailv-desktop.teatime.show"),
                object:"io.github.nailv-desktop.together",userInfo:nil,deliverImmediately:true)
            return
        }
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("明前奶绿.app")
        let installed = URL(fileURLWithPath:"/Applications/花店桌宠与弹幕机.app/Contents/Helpers/明前奶绿.app")
        func unavailable() {
            let alert = NSAlert()
            alert.messageText = "无法打开奶绿桌宠"
            alert.informativeText = "请打开「花店桌宠与弹幕机」，或把两个独立应用放在同一文件夹。"
            alert.runModal()
        }
        guard let url = [sibling,installed].first(where:{
            let bundle = Bundle(url:$0)
            return bundle?.bundleIdentifier == id && bundle?.executableURL?.lastPathComponent == "NailvApp"
        }) else { unavailable();return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at:url,configuration:config) { target,error in
            DispatchQueue.main.async { [weak self] in
                guard target != nil, error == nil else { unavailable();return }
                self?.companion = Self.petFrame()
                if self?.position == nil { self?.resize() }
            }
        }
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        _ = add("花店弹幕机 · " + statusText)
        add("打开奶绿桌宠",#selector(openPet)).image = NSImage(systemSymbolName:"leaf.fill",accessibilityDescription:"打开奶绿桌宠")
        addSchedule()
        weixin.addMenu(to:menu)
        addSourceStatus(.codex,issue:codexIssue)
        if chatGPT.enabled {addSourceStatus(.gpt,issue:nil)}
        addSourceStatus(.chat,issue:windows.enabled ? nil : disk.localCoworkIssue)
        _ = add("聊天窗口权限…",#selector(authorizeWindows))
        if ChatAccess.scoped && (windows.enabled || chatGPT.enabled) {
            _ = add("打开「"+ChatAccess.menuName+"」…",#selector(openPrivacySettings))
        }
        menuTasks = board.pinned + board.regular
        if !menuTasks.isEmpty { menu.addItem(.separator()) }
        for (i,t) in menuTasks.enumerated() {
            let n = board.name(for:t)
            let e = add(t.source.rawValue+" · "+String(n.prefix(26))+(n.count>26 ? "…" : ""),#selector(openFromMenu(_:)))
            e.tag = i
            e.toolTip = n + "\n" + t.source.rawValue + " · " + t.activity(board.now).label + " · " + t.elapsed(board.now)
            let symbol = t.finished ? (board.pinning ? "pin.fill" : "checkmark.circle.fill") : "arrow.up.right"
            e.image = NSImage(systemSymbolName:symbol,accessibilityDescription:t.finished ? "已完成" : "运行中")
        }
        menu.addItem(.separator())
        let sources=NSMenu()
        for mode in SourceFilter.allCases {
            let entry=NSMenuItem(title:mode.label,action:#selector(selectSource(_:)),keyEquivalent:"")
            entry.target=self
            entry.tag=mode.rawValue
            entry.state=mode == filter ? .on : .off
            sources.addItem(entry)
        }
        sources.addItem(.separator())
        for monitor in [chatGPT,windows] {
            let name=monitor.provider.appName
            let state=ChatAccess.scoped ? (monitor.enabled && monitor.status == .off ? "来源已过滤" : monitor.status.rawValue) : "需 macOS 27.3"
            let entry=NSMenuItem(title:name+" 窗口状态 · "+state,action:#selector(toggleWindows(_:)),keyEquivalent:"")
            entry.state=monitor.enabled ? .on : .off
            entry.tag=monitor.provider == .gpt ? 1 : 0
            entry.target=self
            entry.toolTip="仅在本机读取 "+name+" 窗口的会话标题、链接和运行状态。关闭后只跟踪任务文件。"
            sources.addItem(entry)
        }
        if windows.enabled, filter != .codex, let note=disk.localCoworkIssue {
            sources.addItem(.separator())
            sources.addItem(withTitle:"本地 Cowork · "+note,action:nil,keyEquivalent:"")
        }
        add("任务来源").submenu=sources
        _ = add(panel.isVisible ? "隐藏窗口" : "显示窗口", #selector(toggleVisibility))
        _ = add(board.folded ? "展开任务" : "收起任务",#selector(toggleFold))
        _ = add("Super Chat 置顶",#selector(togglePinning),check:board.pinning)
        let keepMenu = NSMenu()
        for setting in Retention.allCases {
            let entry = NSMenuItem(title:setting.title,action:#selector(retentionChanged(_:)),keyEquivalent:"")
            entry.target = self
            entry.tag = setting.rawValue
            entry.state = setting == retention ? .on : .off
            keepMenu.addItem(entry)
        }
        add("完成后保留").submenu = keepMenu
        _ = add("空闲时自动隐藏",#selector(toggleIdle),check:idleHidden)
        _ = add("隐藏会话标题",#selector(togglePrivacy),check:board.privacy)
        _ = add("移到奶绿旁边",#selector(resetPosition))
        let opacity = NSMenu()
        for percent in [100,85,70] {
            let entry = NSMenuItem(title:"\(percent)%",action:#selector(opacityChanged(_:)),keyEquivalent:"")
            entry.target = self
            entry.tag = percent
            entry.state = percent == prefs.integer(forKey:"alpha") ? .on : .off
            opacity.addItem(entry)
        }
        add("不透明度").submenu = opacity
        menu.addItem(.separator())
        _ = add("立即刷新",#selector(refreshNow))
        _ = add("退出花店弹幕机",#selector(quit))
    }
    @objc private func openFromMenu(_ sender:NSMenuItem) {
        if menuTasks.indices.contains(sender.tag) { jump(menuTasks[sender.tag]) }
    }
    @objc private func selectSource(_ sender:NSMenuItem) {
        guard let mode=SourceFilter(rawValue:sender.tag),mode != filter else {return}
        prefs.set(mode.rawValue,forKey:"taskSources")
        board.filter=mode
        windows.refresh()
        chatGPT.refresh()
        board.needsDisplay=true
        sample()
    }
    @objc private func toggleWindows(_ item:NSMenuItem) {
        let selected=item.tag == 1 ? chatGPT : windows
        if selected.enabled {
            selected.setEnabled(false)
        } else {
            ChatAccess.present([chatGPT,windows],suggested:selected.provider)
        }
        renderTasks()
    }
    @objc private func authorizeWindows() {
        ChatAccess.present([chatGPT,windows])
        renderTasks()
    }
    @objc private func openPrivacySettings() {ChatAccess.openSettings()}
    @objc private func toggleVisibility() {
        if reminderOnly {
            reminderOnly = false
            board.folded = prefs.bool(forKey:"fold")
            resize()
            board.rebuildTargets()
            updateUI()
            return
        }
        visibility = !panel.isVisible
        if visibility && board.tasks.isEmpty && idleHidden { prefs.set(false,forKey:"idleHidden") }
        updateUI()
    }
    @objc private func toggleFold() {
        if reminderOnly { reminderOnly = false; visibility = true }
        board.folded.toggle()
        prefs.set(board.folded,forKey:"fold")
        resize()
        board.rebuildTargets()
    }
    @objc private func toggleIdle() {
        showUntilNextTask = false
        prefs.set(!idleHidden,forKey:"idleHidden")
        visibility = true
        updateUI()
    }
    @objc private func retentionChanged(_ entry:NSMenuItem) {
        guard let setting = Retention(rawValue:entry.tag) else { return }
        prefs.set(setting.rawValue,forKey:"retentionMinutes")
        board.retention = setting
        sample()
    }
    @objc private func togglePinning() {
        board.pinning.toggle()
        prefs.set(board.pinning,forKey:"pinCompleted")
    }
    @objc private func togglePrivacy() {
        board.privacy.toggle()
        prefs.set(board.privacy,forKey:"privacy")
        board.rebuildTargets()
    }
    @objc private func resetPosition() {
        position = nil
        anchor = PanelAnchor()
        companion = Self.petFrame()
        prefs.removeObject(forKey:"origin")
        prefs.removeObject(forKey:"panelTop")
        visibility = true
        resize()
        updateUI()
    }
    @objc private func opacityChanged(_ entry:NSMenuItem) {
        panel.alphaValue = CGFloat(entry.tag)/100
        prefs.set(entry.tag,forKey:"alpha")
    }
    @objc private func refreshNow() { sample() }
    @objc private func quit() { NSApp.terminate(nil) }
}
