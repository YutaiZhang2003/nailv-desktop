import AppKit
import ApplicationServices

// Read-only status adapter for the two desktop clients. No input, transcript, screen
// capture, history database, credential, clipboard, Apple events or network.
final class DesktopStatus {
    enum Connection:String {
        case off="已关闭", permission="等待系统授权", closed="等待应用启动"
        case noWindow="等待会话窗口", online="已连接", noPage="等待页面就绪", unavailable="窗口暂不可读"
    }
    let provider:TaskSource
    private var key:String {provider == .gpt ? "gptWindowStatus":"claudeWindowStatus"}
    init(_ provider:TaskSource) {self.provider=provider}
    private let work=DispatchQueue(label:"nailv.desktop.windows",qos:.utility)
    private var reading=false
    private var tracker=SessionWindowTracker()
    private var next:TimeInterval=0
    private var nextSidebar:TimeInterval=0
    private var revision=0
    private(set) var status=Connection.off
    private(set) var rows=[TaskRow]()
    private var timer:Timer?
    private let prefs=UserDefaults.standard
    var enabled:Bool { prefs.bool(forKey:key) }
    var onChange:(()->Void)?
    func start() {
        let t=Timer(timeInterval:0.36,repeats:true){[weak self] _ in self?.tick()}
        t.tolerance=0.05
        timer=t
        RunLoop.main.add(t,forMode:.common)
        tick()
    }
    func setEnabled(_ flag:Bool) {
        prefs.set(flag,forKey:key)
        revision+=1
        next=0
        tick()
    }
    func refresh() {revision+=1; next=0; tick()}
    private func publish(_ state:Connection,_ updated:[TaskRow]) {
        guard rows != updated || status != state else {return}
        rows=updated;status=state;onChange?()
    }
    private func tick() {
        let clock=ProcessInfo.processInfo.systemUptime
        guard clock>=next else {return}
        let skip=provider == .gpt ? SourceFilter.claude : .codex
        guard enabled, prefs.integer(forKey:"taskSources") != skip.rawValue else {
            next=clock+2;tracker=SessionWindowTracker();publish(.off,[]);return
        }
        guard !reading else {return}
        guard ChatAccess.allowed(provider) else {
            next=clock+1;tracker=SessionWindowTracker();publish(.permission,[]);return
        }
        let keep=Retention(rawValue:prefs.integer(forKey:"retentionMinutes")) ?? .five
        guard let app=NSRunningApplication.runningApplications(withBundleIdentifier:provider.bundleID)
            .first(where:{$0.isFinishedLaunching && !$0.isTerminated}) else {
            next=clock+1.5
            publish(.closed,tracker.ingest([],now:Date().timeIntervalSince1970,retention:keep,open:false))
            return
        }
        let pid=app.processIdentifier, epoch=revision, inspectSidebar=clock>=nextSidebar, gpt=provider == .gpt
        if inspectSidebar {nextSidebar=clock+2.3}
        next=clock + (app.isActive || rows.contains(where:{!$0.finished}) ? 0.25 : 0.86)
        reading=true
        work.async { [weak self] in
            let snapshot=Self.read(pid,sidebar:inspectSidebar,gpt:gpt)
            DispatchQueue.main.async { [weak self] in
                guard let self else {return}
                self.reading=false
                guard epoch==self.revision else {self.tick();return}
                if snapshot.state == .permission {
                    self.tracker=SessionWindowTracker()
                    self.publish(.permission,[])
                    return
                }
                let updated=self.tracker.ingest(snapshot.samples,now:Date().timeIntervalSince1970,retention:keep)
                self.publish(snapshot.state,updated)
            }
        }
    }

    private typealias Element=AXUIElement
    private static func attr(_ node:Element,_ key:String) -> CFTypeRef? {
        var value:CFTypeRef?
        guard AXUIElementCopyAttributeValue(node,key as CFString,&value) == .success else {return nil}
        return value
    }
    private static func text(_ node:Element,_ key:String) -> String { attr(node,key) as? String ?? "" }
    private static func role(_ node:Element) -> String {text(node,"AXRole")}
    private static func children(_ node:Element) -> [Element] {
        attr(node,"AXChildren") as? [Element] ?? []
    }
    private static func address(_ node:Element) -> URL? {
        for key in ["AXURL","AXDocument"] {
            let raw=attr(node,key)
            if let url=raw as? URL,url.scheme != nil {return url}
            guard let string=raw as? String,!string.isEmpty else {continue}
            if let url=URL(string:string),url.scheme != nil {return url}
            if string.hasPrefix("claude.ai/") || string.hasPrefix("chatgpt.com/") {
                return URL(string:"https://"+string)
            }
        }
        return nil
    }
    private static let containers:Set<String>=["AXGroup","AXSplitGroup","AXScrollArea","AXGenericElement","AXToolbar","AXLandmarkMain","AXWebArea","AXWindow","AXSplitterGroup","AXContainer","AXTabGroup","AXUnknown","AXLayoutArea","AXPane"]
    // The hierarchy above Electron's document varies by OS/client. Stop at
    // the document and don't walk any transcript, edit controls or links.
    private static func webpage(_ node:Element,remaining:inout Int,depth:Int=0) -> Element? {
        guard depth<12,remaining>0 else {return nil}
        remaining-=1
        let kind=role(node)
        if kind=="AXWebArea" {return node}
        guard !["AXButton","AXStaticText","AXTextArea","AXTextField","AXLink","AXMenuBar","AXMenu","AXImage","AXTable","AXOutline"].contains(kind) else {return nil}
        for item in children(node).prefix(16) {
            if let web=webpage(item,remaining:&remaining,depth:depth+1) {return web}
        }
        return nil
    }
    private struct Scan {
        var samples=[SessionWindowSample]()
        var state=Connection.noWindow
    }
    private static func windowList(_ app:Element) -> ([Element],AXError) {
        var value:CFTypeRef?
        let result=AXUIElementCopyAttributeValue(app,kAXWindowsAttribute as CFString,&value)
        if result == .success,let list=value as? [Element],!list.isEmpty {return (list,result)}
        if result == .apiDisabled {return ([],result)}
        for key in [kAXFocusedWindowAttribute,kAXMainWindowAttribute] {
            if let window=attr(app,key), CFGetTypeID(window)==AXUIElementGetTypeID() {
                return ([window as! Element], .success)
            }
        }
        return ([],result)
    }
    private static func read(_ pid:pid_t,sidebar:Bool,gpt:Bool) -> Scan {
        let app=AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app,0.35)
        var result=Scan()
        let (windows,error)=windowList(app)
        guard !windows.isEmpty else {
            if error == .apiDisabled {result.state = .permission}
            else if error != .success && error != .noValue {result.state = .unavailable}
            return result
        }
        var badges=[SessionWindowSample]()
        var pages=0
        result.state = .noPage
        for (index,window) in windows.prefix(6).enumerated() {
            var remaining=52
            guard let web=webpage(window,remaining:&remaining) else {continue}
            pages+=1
            let original=address(web) ?? address(window)
            // Don't turn a normal Codex task, a Code window, a browser or a
            // login page into another task. Never launch an unvalidated URL.
            if let url=original {
                if gpt {
                    guard url.scheme=="app" || (url.scheme=="https" && url.host=="chatgpt.com") else {continue}
                } else {
                    guard ["https","claude"].contains(url.scheme ?? ""),url.host?.lowercased()=="claude.ai" else {continue}
                }
                result.state = .online
            }
            let top=children(web)
            if sidebar && !gpt && original != nil {
                var budget=16
                if let pane=sidebarPane(web,depth:0,budget:&budget) {
                    var remaining=120
                    visitSidebar(pane,depth:0,budget:&remaining,result:&badges)
                }
            }
            let route=original.flatMap {gpt ? SessionRoute(gpt:$0) : SessionRoute($0)}
            if route == nil,let url=original {
                guard gpt && SessionRoute.mayBeChatShell(url) else {continue}
            }

            var live=SessionWindowSample.Phase.unknown
            // Announcements are siblings of the web application's root.
            for child in top.suffix(6) where role(child)=="AXStaticText" {
                let marker=SessionWindowSample.status(text(child,"AXValue"),button:false)
                if marker != .unknown {live=marker}
            }
            var count=gpt ? 132 : 94
            var ordinaryChat=route != nil
            var button=SessionWindowSample.Phase.unknown
            for root in top.prefix(7) where containers.contains(role(root)) {
                let found=controls(root,depth:0,budget:&count,chat:&ordinaryChat,gpt:gpt)
                if found == .running {button=found;break}
                if found == .ready {button=found}
            }
            let phase = button == .running ? button : live == .unknown ? button : live
            guard ordinaryChat else {continue}
            result.state = .online
            let target=route ?? SessionRoute(windowID:String(pid)+"-"+String(index),client:gpt ? .gpt : .chat)
            let name=text(web,"AXTitle")
            let title=name.isEmpty ? text(window,"AXTitle") : name
            guard (address(web) ?? address(window)) == original else {continue}
            result.samples.append(SessionWindowSample(route:target,title:title,phase:phase))
        }
        // Electron sometimes exposes an empty accessibility tree until asked
        // to initialize it. Only after a scoped grant and a successful window
        // read. This client setting neither grants nor changes OS permissions.
        if pages==0 && (attr(app,"AXManualAccessibility") as? Bool) != true {
            _ = AXUIElementSetAttributeValue(app,"AXManualAccessibility" as CFString,kCFBooleanTrue)
        }
        for badge in badges where !result.samples.contains(where:{$0.route == badge.route}) {
            result.samples.append(badge)
        }
        return result
    }
    private static func sidebarPane(_ node:Element,depth:Int,budget:inout Int)->Element? {
        guard budget>0,depth<7 else {return nil}
        budget-=1
        guard containers.contains(role(node)) else {return nil}
        let name=text(node,"AXDescription").lowercased()
        if ["sidebar","侧边栏","側邊欄"].contains(name) {return node}
        if ["main","主窗格","对话消息","chat messages"].contains(name) {return nil}
        for sub in children(node).prefix(6) {
            if let pane=sidebarPane(sub,depth:depth+1,budget:&budget){return pane}
        }
        return nil
    }
    // The mere presence of a link or unread badge does not mean "running".
    // Honor only an explicit state on an individual Claude session link.
    private static func visitSidebar(_ node:Element,depth:Int,budget:inout Int,result:inout [SessionWindowSample]) {
        guard depth<12,budget>0 else {return}
        budget-=1
        switch role(node) {
        case "AXLink":
            guard let url=address(node),let route=SessionRoute(url) else {return}
            var state=SessionWindowSample.status(text(node,"AXHelp"),button:false)
            for symbol in children(node).prefix(4) where role(symbol)=="AXImage" {
                let mark=SessionWindowSample.status(text(symbol,"AXDescription"),button:false)
                if mark != .unknown {state=mark}
            }
            if state != .unknown {
                let title=text(node,"AXTitle")
                result.append(SessionWindowSample(route:route,title:title.isEmpty ? text(node,"AXDescription") : title,phase:state))
            }
        case "AXGroup","AXList","AXScrollArea","AXRow","AXOutline":
            for child in children(node).prefix(36) {
                if budget<=0 {break}
                visitSidebar(child,depth:depth+1,budget:&budget,result:&result)
            }
        default:break
        }
    }
    private static func controls(_ node:Element,depth:Int,budget:inout Int,chat:inout Bool,gpt:Bool) -> SessionWindowSample.Phase {
        guard depth<20,budget>0 else {return .unknown}
        budget-=1
        switch role(node) {
        case "AXTextArea","AXTextField":
            // Only the fixed placeholder/name. Never fetch the input's value.
            for k in ["AXPlaceholderValue","AXDescription"] {
                let label=text(node,k).lowercased()
                if gpt ? SessionRoute.gptComposer(label) : ["输入您发送给 claude 的提示词","enter your prompt to claude","message claude"].contains(label) { chat=true }
            }
        case "AXButton":
            for key in ["AXDescription","AXTitle","AXHelp"] {
                let state=SessionWindowSample.status(text(node,key),button:true)
                if state != .unknown {return state}
            }
        case let kind where containers.contains(kind):
            let name=text(node,"AXDescription").lowercased()
            if ["正在流式传输消息","streaming message","对话消息","對話訊息","chat messages","conversation messages","messages","侧边栏","側邊欄","sidebar","navigation","导航","对话记录","聊天记录","conversation history"].contains(name) || name.hasPrefix("message ") || name.hasPrefix("第 ") {return .unknown}
            let items=children(node)
            if items.count>40 {return .unknown}
            var idle=SessionWindowSample.Phase.unknown
            for child in items.reversed() {
                let state=controls(child,depth:depth+1,budget:&budget,chat:&chat,gpt:gpt)
                if state == .running {idle=state}
                if state == .ready && idle == .unknown {idle=state}
                if budget==0 {break}
                if idle == .running && chat {break}
            }
            return idle
        default:break
        }
        return .unknown
    }
}
