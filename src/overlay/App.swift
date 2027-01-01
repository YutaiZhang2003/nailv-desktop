import AppKit
import SwiftUI

@MainActor final class Overlay: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let prefs = UserDefaults.standard
    private lazy var schedule = ReminderSchedule(prefs:.standard)
    private lazy var archive=GardenArchive.local(prefs)
    private lazy var delivery=BriefDelivery(prefs)
    private let paper=BriefPanel()
    private var welcome:NSWindow?
    private lazy var todos=GardenTodos(prefs:prefs)
    @MainActor private lazy var weixin = WeixinBot(schedule:schedule)
    private lazy var cloud=FlowerChat(prefs:prefs,memory:.local(keepRecent:prefs.bool(forKey:"flowerChat.initialContinuity.v1")))
    private var settings: FlowerSettings!
    private var butler: ButlerPanel?
    private var quickChat: ButlerShortcut?
    private var preview: (notice:BoardNotice, until:Date)?
    private var currentRoutine:ReminderNotice?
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
        archive.prepare()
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
        board.onCalendar = { [weak self] event in
            self?.settings.calendar.selected = FlowerCalendar.calendar.startOfDay(for:event.start)
            self?.settings.show(.calendar)
        }
        let edit=FlowerEditing.shared.install()
        quickChat = ButlerShortcut { [weak self] in self?.openButler() }
        quickChat?.addLocalShortcut(to:edit)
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
        configureSettings(avatar)
        weixin.share(diary:settings.calendar,todos:todos,cloud:cloud)
        weixin.onScheduleChange = { [weak self] in
            self?.checkSchedule()
            self?.settings.refresh()
        }
        Task { [weak self] in await self?.weixin.start() }
        checkSchedule()
        resize()
        board.rebuildTargets()
        updateUI()
        windows.onChange = { [weak self] in self?.renderTasks() }
        chatGPT.onChange = { [weak self] in self?.renderTasks() }
        windows.start()
        chatGPT.start()
        if let destination = PetDestination.allCases.first(where:{ CommandLine.arguments.contains("--" + $0.rawValue) }) {
            openFromPet(destination)
        } else {
          DispatchQueue.main.asyncAfter(deadline:.now()+0.9) { [weak self] in
            guard let self else {return}
            guard !self.prefs.bool(forKey:GardenWelcome.key) else { return }
            // Keep the two first-run windows from fighting for focus. A selector
            // only writes the character ID after a successful, visible swap.
            self.settings.pet.synchronize()
            let paired = NSRunningApplication.runningApplications(withBundleIdentifier:FlowerBundle.prefix+".teatime")
            if self.settings.characters.count > 1, self.settings.selectedPet == nil,
               paired.contains(where:{ !$0.isTerminated }) {
                self.settings.onPetChange = { [weak self] in
                    guard let self, self.settings.selectedPet != nil else { return }
                    self.settings.onPetChange = {}
                    self.companion = Self.petFrame()
                    if self.position == nil { self.resize() }
                    if !self.prefs.bool(forKey:GardenWelcome.key) { self.showWelcome() }
                }
            } else { self.showWelcome() }
          }
        }
        sample()
        refresher = Timer.scheduledTimer(withTimeInterval:1.6,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.sample() }
        }
        refresher?.tolerance = 0.18
        let timer = Timer(timeInterval:1,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer,forMode:.common)
        clock = timer
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        for name in [Notification.Name.NSSystemTimeZoneDidChange,.NSSystemClockDidChange,.NSCalendarDayChanged] {
            NotificationCenter.default.addObserver(self,selector:#selector(clockChanged(_:)),name:name,object:nil)
        }
        DistributedNotificationCenter.default().addObserver(self,selector:#selector(revealPanel(_:)),
            name:Notification.Name("io.github.nailv-desktop.taskbubbles.show"),object:"io.github.nailv-desktop.together",suspensionBehavior:.deliverImmediately)
        if CommandLine.arguments.contains("--connect-weixin") {
            DispatchQueue.main.async { [weak self] in self?.weixin.openPairing() }
        }
    }
    func applicationWillTerminate(_ notification:Notification) {
        paper.close()
        quickChat?.stop()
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
    @objc nonisolated private func clockChanged(_ note:Notification) {
        Task { @MainActor [weak self] in self?.refreshClock() }
    }
    private func refreshClock() {
        paper.close()
        let now = Date()
        settings.calendar.refreshLocalTime(now:now)
        butler?.model.refresh(now:now)
        // Timers use absolute fire dates. Recompute midnight even if the
        // last successful fetch still counts as today in the new zone.
        settings.live.schedule()
        checkSchedule(now:now)
        settings.refresh()
        board.needsDisplay = true
    }
    @objc private func wake() {
        settings.updates?.schedule()
        companion = Self.petFrame()
        refreshClock()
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
        // All reads of the mutable feed stay on the serial reader queue.
        queue.async(execute: DispatchWorkItem { [weak self] in
            let result = source.read(filter:mode,retention:keep)
            DispatchQueue.main.async { self?.receive(result,readWith:keep,mode:mode) }
        })
    }
    private func receive(_ result:FeedSnapshot,readWith keep:Retention,mode:SourceFilter) {
        loading = false
        guard keep == retention && mode == filter else { sample(); return }
        disk=result
        renderTasks()
    }
    private func renderTasks() {
        if settings?.page == .connections { settings.refresh() }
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
        let now=Date()
        if paper.canPresent,let edition=delivery.claim(now:now,phone:false) {
            openPaper(edition,automatic:true)
        }
        weixin.checkBrief(now:now)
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
        item.button?.toolTip = "花店弹幕机 · " + tip + split + (board.notice.map { "\n花店提醒 · " + $0.title(privateMode:board.privacy) } ?? "")
        let mark = board.notice == nil ? "bubble.left.and.bubble.right.fill" : "bell.badge.fill"
        if item.button?.image?.accessibilityDescription != mark {
            let image = NSImage(systemSymbolName:mark,accessibilityDescription:mark)
            item.button?.image = image
        }
        item.button?.setAccessibilityLabel(board.notice.map { "花店提醒 · " + $0.title(privateMode:board.privacy) } ?? "花店弹幕机")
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
        let daily = schedule.due(at:now)
        // Neither previews nor the board's current page determine phone delivery.
        if daily != currentRoutine {
            currentRoutine = daily
            if let daily { weixin.notify(daily) }
        }
        let events = settings.calendar.due(at:now)
        if events.contains(where:{ !$0.isLive }) { weixin.notifyCalendar() }
        var next = BoardNotice.pick(daily:daily,events:events)
        board.otherReminders = max(0,events.count + (daily == nil ? 0 : 1) - 1)
        if let p = preview {
            if next == nil && now < p.until { next = p.notice } else { preview = nil }
        }
        if let daily = next?.daily, !daily.preview, let upcoming = schedule.next(after:now) {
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
        board.setNotice(next)
        updateUI()
        if let notice = next {
            panel.orderFrontRegardless()
            let wave: Bool
            switch notice {
            case .daily(let n): wave = schedule.claimWave(n)
            case .event(let event): wave = schedule.wave && settings.calendar.claimWave(event)
            }
            if wave && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name("io.github.nailv-desktop.taskbubbles.clockOut"),
                    object:"io.github.nailv-desktop.taskbubbles",userInfo:nil,deliverImmediately:true)
            }
        }
    }
    private func answer(_ notice:BoardNotice,delay:Int) {
        guard board.notice == notice else { return }
        let now = Date()
        if notice.preview { preview = nil }
        else {
            switch notice {
            case .daily(let n): schedule.respond(n,delay:delay,now:now)
            case .event(let e): settings.calendar.respond(e,delay:delay,now:now)
            }
        }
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
            option(notice.preview ? "结束预览" : "知道啦 · " + String(notice.title(privateMode:board.privacy).prefix(22)),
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
        option("桌宠挥手",#selector(toggleWave),checked:schedule.wave)
    }
    @objc private func acknowledgeFromMenu(_ sender:NSMenuItem) {
        if let notice = sender.representedObject as? BoardNotice { answer(notice,delay:sender.tag) }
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
        applySetting(.preview(kind))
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
    @objc private func openPet() { openCompanion(choose:false) }
    private func openCompanion(choose:Bool) {
        let id = "io.github.nailv-desktop.teatime"
        if NSRunningApplication.runningApplications(withBundleIdentifier:id).contains(where:{ !$0.isTerminated }) {
            DistributedNotificationCenter.default().postNotificationName(
                Notification.Name(id+(choose ? ".choose" : ".show")),
                object:FlowerBundle.prefix+(choose ? ".taskbubbles" : ".together"),userInfo:nil,deliverImmediately:true)
            return
        }
        let sibling = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("明前奶绿.app")
        let installed = URL(fileURLWithPath:"/Applications/花店桌宠与弹幕机.app/Contents/Helpers/明前奶绿.app")
        func unavailable() {
            let alert = NSAlert()
            alert.messageText = "无法打开桌宠"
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
        if choose { config.arguments = ["--choose-character"] }
        NSWorkspace.shared.openApplication(at:url,configuration:config) { target,error in
            DispatchQueue.main.async { [weak self] in
                guard target != nil, error == nil else { unavailable();return }
                self?.companion = Self.petFrame()
                if self?.position == nil { self?.resize() }
            }
        }
    }
    @objc private func openButler() { showButler(on:panel.isVisible ? panel.screen : nil) }
    @objc private func openMorning(){openPaper(.morning)}
    @objc private func openEvening(){openPaper(.evening)}
    private func openPaper(_ edition:BriefEdition,automatic:Bool=false){
        paper.show(edition,diary:settings.calendar,todos:todos,schedule:schedule,
            anchor:panel.isVisible ? panel.frame:nil,avatar:board.avatar,automatic:automatic,
            calendar:{[weak self] in self?.openCalendar()},butler:{[weak self] in self?.openButler()})
        reaction(.paper)
    }
    private func reaction(_ cue:GardenReaction){
        guard prefs.object(forKey:BriefDelivery.reactionKey) as? Bool != false,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {return}
        let owner=FlowerBundle.prefix+".taskbubbles"
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(owner+".reaction"),
            object:owner,userInfo:["cue":cue.rawValue],deliverImmediately:true)
    }
    private func showWelcome(){
        if let welcome {welcome.makeKeyAndOrderFront(nil);return}
        let guide=GardenWelcome(model:settings){[weak self] request in
            guard let self else {return}
            self.prefs.set(true,forKey:GardenWelcome.key)
            self.settings.live.markIntroduced()
            self.welcome?.close();self.welcome=nil
            if request {self.authorizeWindows()}
        }
        let w=NSWindow(contentRect:NSRect(origin:.zero,size:GardenWelcome.size),styleMask:[.titled],backing:.buffered,defer:false)
        w.title="欢迎来到花店";w.isReleasedWhenClosed=false;w.contentView=NSHostingView(rootView:guide)
        w.center();welcome=w
        NSApp.activate(ignoringOtherApps:true);w.makeKeyAndOrderFront(nil)
    }
    private func showButler(on screen:NSScreen?) {
        if butler == nil {
            let model = NailvButler(diary:settings.calendar,todos:todos,schedule:schedule)
            model.hotKeyAvailable = quickChat?.registered == true
            model.onRoutineChange = { [weak self] in self?.settings.refresh(); self?.checkSchedule() }
            butler = ButlerPanel(model:model,avatar:board.avatar,cloud:cloud) { [weak self] in self?.settings.show(.calendar) }
        }
        butler?.show(on:screen)
    }
    func menuNeedsUpdate(_ menu:NSMenu) {
        menu.removeAllItems()
        _ = add("花店弹幕机 · " + statusText)
        add("奶绿小管家…",#selector(openButler)).image = NSImage(systemSymbolName:"bubble.left.and.text.bubble.right",accessibilityDescription:nil)
        let preferences = add("花店设置…", #selector(openSettings))
        preferences.image = NSImage(systemSymbolName:"gearshape",accessibilityDescription:nil)
        preferences.keyEquivalent = ","
        if let update = settings.updates?.newer {
            add("新版本 " + update.tag + " · 查看更新…", #selector(openUpdates)).image =
                NSImage(systemSymbolName:"arrow.down.circle",accessibilityDescription:nil)
        }
        add("打开桌宠",#selector(openPet)).image = NSImage(systemSymbolName:"leaf.fill",accessibilityDescription:"打开桌宠")
        add("花店日历…",#selector(openCalendar)).image = NSImage(systemSymbolName:"calendar",accessibilityDescription:nil)
        add("花店早报",#selector(openMorning)).image=NSImage(systemSymbolName:"sun.max",accessibilityDescription:nil)
        add("花店晚报",#selector(openEvening)).image=NSImage(systemSymbolName:"moon.stars",accessibilityDescription:nil)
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
        _ = add("隐藏会话和日历标题",#selector(togglePrivacy),check:board.privacy)
        _ = add("移到桌宠旁边",#selector(resetPosition))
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
        setSource(sender.tag)
    }
    private func setSource(_ value:Int) {
        guard let mode=SourceFilter(rawValue:value),mode != filter else {return}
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
        setRetention(entry.tag)
    }
    private func setRetention(_ value:Int) {
        guard let setting = Retention(rawValue:value) else { return }
        prefs.set(setting.rawValue,forKey:"retentionMinutes")
        board.retention = setting
        sample()
    }
    @objc private func togglePinning() {
        board.pinning.toggle()
        prefs.set(board.pinning,forKey:"pinCompleted")
    }
    @objc private func togglePrivacy() {
        paper.close()
        board.privacy.toggle()
        prefs.set(board.privacy,forKey:"privacy")
        board.rebuildTargets()
        updateUI()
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
        setOpacity(entry.tag)
    }
    private func setOpacity(_ percent:Int) {
        guard [70,85,100].contains(percent) else { return }
        panel.alphaValue = CGFloat(percent)/100
        prefs.set(percent,forKey:"alpha")
    }
    @objc private func refreshNow() { sample() }
    @objc private func quit() { NSApp.terminate(nil) }
}

extension Overlay {
    private func configureSettings(_ avatar: NSImage?) {
        let pair = FlowerBundle()
        let updates = pair.map { UpdateCheck(installed:$0.version,prefs:prefs) }
        let pet = UserDefaults(suiteName:FlowerBundle.prefix + ".teatime")!
        settings = FlowerSettings(prefs:prefs,pet:pet,schedule:schedule,avatar:avatar,updates:updates) { op in
            guard let pair else { return .install }
            return await pair.login(op)
        }
        settings.handle = { [weak self] action in self?.applySetting(action) }
        let history=settings.calendar.history
        todos.history=history;schedule.history=history
        history.react={ [weak self] cue in self?.reaction(cue) }
        cloud.react=history.react
        settings.archive=archive
        settings.diagnostic={ [weak self] in self?.weixin.diagnosis ?? GardenDiagnostic(title:"连接未就绪",hint:"请重新打开设置。",action:.none) }
        settings.repair={ [weak self] in self?.weixin.repair() }
        settings.allowBriefPush={ [weak self] in self?.weixin.canSendBriefs ?? false }
        settings.briefPush={ [weak self] on in self?.weixin.setBriefPush(on) }
        settings.startGuide={ [weak self] in self?.showWelcome() }
        settings.seePaper={ [weak self] edition in self?.openPaper(edition) }
        settings.testReaction={ [weak self] in self?.reaction(.note) }
        settings.privacyCenter={ [weak self] in
            self?.openButler()
            DispatchQueue.main.async { self?.butler?.model.memoryRequest+=1 }
        }
        settings.restoreBackup={ [weak self] url in
            guard let self else {throw GardenArchive.Failure.failed}
            try self.archive.restore(url,diary:self.settings.calendar,todos:self.todos,schedule:self.schedule)
            self.butler?.model.invalidateDraft()
            self.weixin.resetDraft()
            self.settings.calendar.didEdit?()
            self.paper.close();self.settings.refresh()
        }
        settings.calendar.didEdit = { [weak self] in
            self?.preview = nil
            self?.checkSchedule()
        }
        settings.clientStatus = { [weak self] source in
            guard let self else { return "" }
            let monitor = source == .gpt ? self.chatGPT : self.windows
            if !ChatAccess.scoped { return "需 macOS 27.3" }
            if monitor.enabled && monitor.status == .off { return "来源已过滤" }
            return monitor.status.rawValue
        }
        settings.weixinStatus = { [weak self] in self?.weixin.settingsSummary ?? "" }
        settings.weixinOptions = { [weak self] in
            guard let bot=self?.weixin else {return (false,false,false,false)}
            return (bot.bound,bot.syncEnabled,bot.calendarEnabled,bot.usePush)
        }
        weixin.onStatusChange = { [weak self] in self?.settings.refresh() }
        for destination in PetDestination.allCases {
            DistributedNotificationCenter.default().addObserver(self,selector:#selector(petRequest(_:)),
                name:destination.notification,object:FlowerBundle.prefix + ".together",suspensionBehavior:.deliverImmediately)
        }
        settings.start()
    }
    // The pet can only ask to show one of these windows. No message data is exchanged.
    private enum PetDestination:String, CaseIterable {
        case settings, butler, calendar
        var notification:Notification.Name { Notification.Name(FlowerBundle.prefix + ".taskbubbles." + rawValue) }
    }
    @objc private func petRequest(_ note:Notification) {
        guard let destination=PetDestination.allCases.first(where:{ $0.notification == note.name }) else {return}
        openFromPet(destination)
    }
    private func openFromPet(_ destination:PetDestination) {
        let screen=NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) }
        switch destination {
        case .settings: openSettings()
        case .butler: showButler(on:screen)
        case .calendar: showCalendar(on:screen)
        }
    }
    @objc private func openSettings() { settings.show() }
    @objc private func openCalendar() { showCalendar(on:nil) }
    private func showCalendar(on screen:NSScreen?) {
        settings.calendar.selected = FlowerCalendar.calendar.startOfDay(for:Date())
        settings.show(.calendar,on:screen)
    }
    @objc private func openUpdates() { settings.show(.general) }
    func menuDidClose(_ menu:NSMenu) {
        DispatchQueue.main.async { [weak self] in self?.settings.refresh() }
    }
    private func applySetting(_ action:FlowerAction) {
        switch action {
        case .source(let value): setSource(value)
        case .retention(let value): setRetention(value)
        case .alpha(let value): setOpacity(value)
        case .flag(let key,let on):
            guard prefs.bool(forKey:key.rawValue) != on else { return }
            switch key {
            case .privacy: togglePrivacy()
            case .pinCompleted: togglePinning()
            case .idleHidden: toggleIdle()
            case .fold:
                if reminderOnly {
                    prefs.set(on,forKey:"fold")
                } else { toggleFold() }
            }
        case .position: resetPosition()
        case .showPet: openPet()
        case .choosePet: openCompanion(choose:true)
        case .changedSchedule: preview = nil; checkSchedule()
        case .preview(let activity):
            guard board.notice?.preview != false else { NSSound.beep(); return }
            let start = schedule[activity].scheduled(on:Date())
            let item = ReminderNotice(activity:activity,scheduled:start,fire:start,preview:true)
            preview = (.daily(item),Date().addingTimeInterval(12))
            checkSchedule()
        case .previewEvent(let event):
            guard board.notice?.preview != false else { NSSound.beep(); return }
            preview = (.event(CalendarReminder(event,preview:true)),Date().addingTimeInterval(12))
            checkSchedule()
        case .access: authorizeWindows()
        case .shareWithWeixin(let enabled): weixin.setSync(enabled)
        case .pushCalendar(let enabled): weixin.setCalendarPush(enabled)
        case .weixin:
            let holder = NSMenu()
            weixin.addMenu(to:holder)
            if let submenu = holder.items.first?.submenu {
                submenu.popUp(positioning:nil,at:NSEvent.mouseLocation,in:nil)
                settings.refresh()
            }
        }
    }
}
