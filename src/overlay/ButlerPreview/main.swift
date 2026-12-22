import SwiftUI
import AppKit

// A separate, local-only test host. It never starts the real overlay delegate,
// companion launchers, client monitors, account pairing or live sync.
@MainActor final class PreviewDelegate:NSObject, NSApplicationDelegate {
    private let prefs=UserDefaults.standard
    private var settings:FlowerSettings!
    private var assistant:ButlerPanel!
    private var calendarWindow:NSWindow?
    private var panel:NSPanel!
    private let positionKey="previewHeaderTopLeft"
    private var topLeft:NSPoint?
    private var board:Board!
    private var timer:Timer?
    private var quickChat:ButlerShortcut?
    private var sample:(FlowerEvent,Date)?
    private var day=GardenDay(Date())
    private var zone=TimeZone.current.identifier
    private let menu=NSMenu()

    func applicationDidFinishLaunching(_ notification:Notification) {
        let avatar=Bundle.main.url(forResource:"Portrait",withExtension:"png").flatMap{ NSImage(contentsOf:$0) }
        let schedule=ReminderSchedule(prefs:prefs)
        settings=FlowerSettings(prefs:prefs,pet:prefs,schedule:schedule,avatar:avatar,updates:nil) { _ in .install }
        let model=NailvButler(diary:settings.calendar,todos:GardenTodos(prefs:prefs),schedule:schedule)
        quickChat=ButlerShortcut(registerGlobal:false) { [weak self] in self?.openButler() }
        model.hotKeyAvailable = quickChat?.registered == true
        assistant=ButlerPanel(model:model,avatar:avatar) { [weak self] in self?.openCalendar() }
        settings.calendar.didEdit = { [weak self] in self?.sample=nil;self?.tick() }
        settings.handle = { [weak self] action in
            guard case .previewEvent(let event)=action else {return}
            self?.sample=(event, Date().addingTimeInterval(12))
            self?.tick()
        }
        FlowerEditing.shared.install(applicationMenu:menu)
        func option(_ name:String,_ selector:Selector,_ key:String) {
            menu.addItem(withTitle:name,action:selector,keyEquivalent:key).target=self
        }
        option("奶绿小管家",#selector(openButler),"1")
        quickChat?.addLocalShortcut(to:menu)
        option("试用日历",#selector(openCalendar),"2")
        option("重置试用栏位置",#selector(resetPosition),"")
        menu.addItem(.separator())
        option("关闭窗口",#selector(closeWindow),"w")
        menu.addItem(.separator())
        menu.addItem(withTitle:"退出奶绿小管家",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        board=Board(avatar:avatar,opened:OpenedPins(prefs:prefs))
        board.issue="试用"
        board.onFold={ [weak self] in
            guard let self else {return}
            self.board.folded.toggle()
            self.layoutBoard()
        }
        board.onCalendar={ [weak self] e in
            self?.settings.calendar.selected=FlowerCalendar.calendar.startOfDay(for:e.start)
            self?.openCalendar()
        }
        board.onMenu={ [weak self] event in
            guard let self else {return}
            NSMenu.popUpContextMenu(self.menu,with:event,for:self.board)
        }
        board.onMoved={ [weak self] in self?.savePosition() }
        board.onReflow={ [weak self] in self?.layoutBoard() }
        board.onReminder={ [weak self] notice,delay in
            guard let self, case .event(let alarm)=notice else {return}
            if alarm.preview {self.sample=nil}
            else {self.settings.calendar.respond(alarm,delay:delay,now:Date())}
            self.tick()
        }
        panel=NSPanel(contentRect:board.bounds,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isReleasedWhenClosed=false
        panel.title="花店弹幕机 · 独立试用"
        panel.contentView=board
        panel.backgroundColor = .clear
        panel.isOpaque=false
        panel.hasShadow=false
        panel.hidesOnDeactivate=false
        panel.isFloatingPanel=true
        panel.becomesKeyOnlyIfNeeded=true
        panel.animationBehavior = .none
        panel.level = .floating
        panel.collectionBehavior=[.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.acceptsMouseMovedEvents=true
        panel.isMovableByWindowBackground=false
        if let saved=prefs.string(forKey:positionKey) {topLeft=NSPointFromString(saved)}
        layoutBoard()
        board.rebuildTargets()
        panel.orderFrontRegardless()
        let clock=Timer(timeInterval:1,repeats:true){ [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        clock.tolerance=0.15
        RunLoop.main.add(clock,forMode:.common)
        timer=clock
        openButler()
        tick()
    }
    func applicationWillTerminate(_ notification:Notification) {
        quickChat?.stop()
        timer?.invalidate()
    }

    // One window owns the header, its controls and any active reminder.
    // Persist the top edge so changing the height never moves a user's grip.
    private func layoutBoard() {
        guard let panel,let board else {return}
        let size=board.requiredSize
        let preferred=topLeft
        let screen=preferred.flatMap { p -> NSScreen? in
            let title=NSRect(x:p.x,y:p.y-Board.bar.maxY,width:size.width,height:Board.bar.height)
            // Keep a partially visible bar on the display the user dragged it to.
            return NSScreen.screens.filter { $0.frame.intersects(title) }.max {
                $0.frame.intersection(title).width < $1.frame.intersection(title).width
            }
        }
        guard let safe=(screen ?? NSScreen.main)?.visibleFrame else {return}
        let corner=NSPoint(x:safe.minX+10,y:safe.maxY-10)
        let point=screen == nil ? corner : (preferred ?? corner)
        var anchor=PanelAnchor(top:point.y)
        let frame=anchor.frame(at:NSPoint(x:point.x,y:point.y-size.height),size:size,reserve:0,safe:safe)
        if panel.frame != frame {panel.setFrame(frame,display:true)}
        board.setFrameSize(size)
        if topLeft == nil {topLeft=NSPoint(x:frame.minX,y:frame.maxY)}
    }
    private func savePosition() {
        topLeft=NSPoint(x:panel.frame.minX,y:panel.frame.maxY)
        layoutBoard()
        let saved=NSPoint(x:panel.frame.minX,y:panel.frame.maxY)
        topLeft=saved
        prefs.set(NSStringFromPoint(saved),forKey:positionKey)
        board.rebuildTargets()
    }
    @objc private func resetPosition() {
        prefs.removeObject(forKey:positionKey)
        topLeft=nil
        layoutBoard()
        panel.orderFrontRegardless()
    }
    func applicationDidChangeScreenParameters(_ notification:Notification) {
        layoutBoard()
    }
    @objc func openButler() { assistant.show(on:panel?.screen) }
    @objc func closeWindow() { NSApp.keyWindow?.performClose(nil) }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        panel.orderFrontRegardless()
        openButler()
        return false
    }
    @objc func openCalendar() {
        if calendarWindow == nil {
            let content = VStack(alignment:.leading,spacing:14) {
                HStack {
                    Text("试用日历").font(.system(size:18,weight:.bold))
                    Spacer()
                    CalendarZoneLabel(diary:settings.calendar)
                }
                FlowerCalendarView(model:settings,diary:settings.calendar,allowLiveSync:false)
                Text("这里只显示试用版日程。保持小管家运行，提醒会在试用栏下方弹出。")
                    .font(.system(size:12)).foregroundColor(.muted)
            }.padding(20).frame(width:594,height:514).background(Color.paper)
                .foregroundColor(.ink).tint(.tintLeaf).environment(\.locale,Locale(identifier:"zh_CN"))
            let window=NSWindow(contentViewController:NSHostingController(rootView:content))
            window.styleMask=[.titled,.closable,.miniaturizable]
            window.isReleasedWhenClosed=false
            window.title="花店日历 · 独立试用版"
            window.center()
            calendarWindow=window
        }
        NSApp.activate(ignoringOtherApps:true)
        calendarWindow?.deminiaturize(nil)
        calendarWindow?.makeKeyAndOrderFront(nil)
    }
    private func tick() {
        let now=Date()
        if day != GardenDay(now) || zone != TimeZone.autoupdatingCurrent.identifier {
            day=GardenDay(now)
            zone=TimeZone.autoupdatingCurrent.identifier
            settings.calendar.refreshLocalTime(now:now)
            assistant.model.refresh(now:now)
        }
        let due=settings.calendar.due(at:now)
        board.otherReminders=max(0,due.count-1)
        var next=due.first.map(BoardNotice.event)
        if let (event,until)=sample {
            if until<=now || next != nil {sample=nil}
            else {next = .event(CalendarReminder(event,preview:true))}
        }
        guard board.notice != next else {return}
        board.setNotice(next)
        if next != nil {panel.orderFrontRegardless()}
    }
}
let app=NSApplication.shared
app.setActivationPolicy(.regular)
let delegate=MainActor.assumeIsolated { PreviewDelegate() }
app.delegate=delegate
app.run()
