import AppKit
import ServiceManagement
import SwiftUI

// Keep login registration in the outer bundle. The only allowed executable
// is the launcher enclosing this copy of the board, even with two installs.
struct FlowerBundle {
    static let prefix = "io.github.nailv-desktop"
    let launcher: URL
    let version: FlowerVersion
    let canRegister: Bool

    init?(helper: URL = Bundle.main.bundleURL) {
        let root = helper.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        guard helper.deletingLastPathComponent().path == root.appendingPathComponent("Contents/Helpers").path,
              let bundle = Bundle(url:root), bundle.bundleIdentifier == Self.prefix + ".together",
              let exe = bundle.executableURL, exe.lastPathComponent == "NailvTogether",
              let raw = bundle.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String,
              let version = FlowerVersion(raw) else { return nil }
        self.launcher = exe
        self.version = version
        let path = root.resolvingSymlinksInPath().path
        canRegister = !path.hasPrefix("/Volumes/") && !path.contains("/AppTranslocation/")
    }

    func login(_ op: LoginOperation) async -> LoginState {
        if !canRegister { return .install }
        let url = launcher
        return await Task.detached(priority:.userInitiated) {
            let task = Process(), pipe = Pipe()
            task.executableURL = url
            task.arguments = ["--login-item", op.rawValue]
            task.standardOutput = pipe
            do { try task.run() } catch { return .failed }
            task.waitUntilExit()
            guard task.terminationStatus == 0 else { return .failed }
            let raw = pipe.fileHandleForReading.readDataToEndOfFile()
            return LoginState(rawValue:String(decoding:raw, as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)) ?? .failed
        }.value
    }
}

enum LoginOperation: String { case status, enable, disable }
enum LoginState: String {
    case pending, off, enabled, approval, missing, install, failed
    var registered: Bool { self == .enabled || self == .approval }
    var label: String {
        switch self {
        case .pending: return "正在读取系统登录项…"
        case .off: return "开启后，奶绿和弹幕机会在登录时一起启动。"
        case .enabled: return "已开启，登录时会一起启动奶绿和弹幕机。"
        case .approval: return "已登记，等待你在系统设置中允许。"
        case .install: return "请先将组合应用拖到「应用程序」并从那里启动。"
        case .missing: return "系统尚未找到登录项，开启时将尝试登记。"
        case .failed: return "暂时无法读取登录项，可在系统设置中查看。"
        }
    }
}

enum FlowerPage: Int, CaseIterable, Identifiable {
    case general, pet, board, schedule, connections, calendar
    static let allCases: [FlowerPage] = [.general,.pet,.board,.calendar,.schedule,.connections]
    var id: Int { rawValue }
    var title: String { ["通用", "桌宠", "弹幕机", "日常提醒", "连接与授权", "花店日历"][rawValue] }
    var symbol: String { ["gearshape", "leaf", "bubble.left.and.bubble.right", "alarm", "link", "calendar"][rawValue] }
}

enum PetOption: String {
    case petSize, idleMode, randomActions, mixScenes, keepOnTop, clickThrough, followPointer
    var defaultOn: Bool { self == .keepOnTop || self == .followPointer || self == .randomActions }
}
enum BoardOption: String { case pinCompleted, privacy, idleHidden, fold }
enum FlowerAction {
    case source(Int), retention(Int), alpha(Int), flag(BoardOption,Bool), position
    case changedSchedule, preview(Activity), access, weixin, showPet, previewEvent(FlowerEvent)
}

@MainActor final class FlowerSettings: NSObject, ObservableObject, NSWindowDelegate {
    let prefs: UserDefaults
    let pet: UserDefaults
    let schedule: ReminderSchedule
    let calendar: FlowerCalendar
    let live: LiveSchedule
    let updates: UpdateCheck?
    let avatar: NSImage?
    private let loginRequest: (LoginOperation) async -> LoginState
    @Published var page = FlowerPage.general
    @Published private(set) var login = LoginState.pending
    @Published private(set) var changing = false
    @Published private(set) var loginError: String?
    @Published var timeConflict = false
    var handle: (FlowerAction) -> Void = { _ in }
    var clientStatus: (TaskSource) -> String = { _ in "已关闭" }
    var weixinStatus: () -> String = { "未连接" }
    private var panel: NSWindow?
    private var hint: NSPanel?
    private var dismiss: Timer?

    init(prefs: UserDefaults, pet: UserDefaults, schedule: ReminderSchedule, avatar: NSImage?,
         updates: UpdateCheck?, loginRequest: @escaping (LoginOperation) async -> LoginState) {
        self.prefs = prefs
        self.pet = pet
        self.schedule = schedule
        let book = FlowerCalendar(prefs:prefs)
        self.calendar = book
        self.live = LiveSchedule(prefs:prefs,diary:book)
        self.updates = updates
        self.loginRequest = loginRequest
        self.avatar = avatar
        super.init()
    }

    func start() {
        let id = FlowerBundle.prefix + ".teatime"
        DistributedNotificationCenter.default().addObserver(self, selector:#selector(petChanged(_:)),
            name:Notification.Name(id + ".changed"), object:id, suspensionBehavior:.deliverImmediately)
        updates?.onNewVersion = { [weak self] info in self?.announce(info) }
        updates?.schedule()
        live.schedule()
    }

    func show(_ section: FlowerPage? = nil) {
        if let section { page = section }
        if panel == nil {
            // Accessory applications have no default Edit menu. Let Cocoa
            // route the standard key equivalents to the active field editor.
            if NSApp.mainMenu == nil {
                let bar = NSMenu()
                let edit = NSMenu(title:"编辑")
                for (name,command,key) in [("撤销","undo:","z"),("重做","redo:","Z"),
                                          ("剪切","cut:","x"),("拷贝","copy:","c"),
                                          ("粘贴","paste:","v"),("全选","selectAll:","a")] {
                    edit.addItem(withTitle:name,action:NSSelectorFromString(command),keyEquivalent:key)
                }
                bar.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu = edit
                NSApp.mainMenu = bar
            }
            let view = SettingsView(model:self)
            let host = NSHostingView(rootView:view)
            host.sizingOptions = []
            if #available(macOS 13.3, *) { host.safeAreaRegions = [] }
            let window = NSWindow(contentRect:NSRect(origin:.zero,size:SettingsView.size),
                                  styleMask:[.titled,.closable,.miniaturizable,.fullSizeContentView],
                                  backing:.buffered,defer:false)
            window.title = "花店设置"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isReleasedWhenClosed = false
            window.isMovableByWindowBackground = true
            window.contentView = host
            window.setContentSize(SettingsView.size)
            window.delegate = self
            window.center()
            panel = window
        }
        if page == .general { updates?.acknowledge(); dismissHint() }
        NSApp.activate(ignoringOtherApps:true)
        panel?.deminiaturize(nil)
        panel?.makeKeyAndOrderFront(nil)
        refresh()
    }
    func windowDidBecomeKey(_ notification: Notification) {
        refresh()
        readLogin(.status)
    }
    func windowWillClose(_ notification: Notification) { panel = nil }
    func refresh() {
        guard panel?.isVisible == true else { return }
        objectWillChange.send()
    }
    @objc private func petChanged(_ note: Notification) {
        pet.synchronize()
        refresh()
    }

    func readLogin(_ op: LoginOperation) {
        guard !changing else { return }
        changing = true
        loginError = nil
        Task {
            let result = await loginRequest(op)
            if op != .status && (result == .failed || result.registered != (op == .enable)) {
                login = await loginRequest(.status)
                loginError = "更改未生效，请检查系统登录项后重试。"
            } else {
                login = result
            }
            changing = false
        }
    }

    // The pet already knows the size of a migrated, saved frame.
    func petIndex(_ option: PetOption) -> Int {
        if option == .petSize && pet.object(forKey:option.rawValue) == nil {
            if let frame = pet.string(forKey:"desktopFrame"),
               let index = [196,280,392,518].firstIndex(of:Int(NSRectFromString(frame).height)) { return index }
            return 1
        }
        return max(0, min(option == .petSize ? 3 : 2, pet.integer(forKey:option.rawValue)))
    }
    func petFlag(_ option: PetOption) -> Bool {
        pet.object(forKey:option.rawValue) as? Bool ?? option.defaultOn
    }
    func setPet(_ option: PetOption, _ value: Any) {
        pet.set(value, forKey:option.rawValue)
        pet.synchronize()
        DistributedNotificationCenter.default().postNotificationName(Notification.Name(FlowerBundle.prefix + ".teatime.reload"),
            object:FlowerBundle.prefix + ".taskbubbles", userInfo:nil, deliverImmediately:true)
        objectWillChange.send()
    }
    func change(_ command: FlowerAction) {
        handle(command)
        objectWillChange.send()
    }
    func setTime(_ activity: Activity, to date: Date) {
        let parts = ReminderSchedule.calendar.dateComponents([.hour, .minute], from:date)
        guard let h = parts.hour, let m = parts.minute,
              schedule.changeTime(activity,hour:h,minute:m,now:Date()) else {
            timeConflict = true
            return
        }
        change(.changedSchedule)
    }
    func setReminder(_ activity: Activity, on: Bool) {
        schedule.setEnabled(activity,on,now:Date())
        change(.changedSchedule)
    }

    private func announce(_ release: FlowerRelease) {
        if panel?.isKeyWindow == true && page == .general { return }
        guard let safe = (panel?.screen ?? NSScreen.main)?.visibleFrame else { return }
        dismissHint()
        let box = NSPanel(contentRect:NSRect(x:safe.maxX-356,y:safe.maxY-112,width:340,height:96),
                          styleMask:[.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
        box.contentView = NSHostingView(rootView:ReleaseHint(release:release, avatar:avatar, show:{ [weak self] in
            self?.show(.general)
        }, close:{ [weak self] in self?.dismissHint() }))
        box.isReleasedWhenClosed = false
        box.hidesOnDeactivate = false
        box.isOpaque = false
        box.backgroundColor = .clear
        box.hasShadow = true
        box.level = .floating
        box.orderFrontRegardless()
        hint = box
        dismiss = Timer.scheduledTimer(withTimeInterval:18,repeats:false) { [weak self] _ in
            Task { @MainActor in self?.dismissHint() }
        }
    }
    func dismissHint() {
        dismiss?.invalidate()
        dismiss = nil
        hint?.orderOut(nil)
        hint = nil
    }
}
