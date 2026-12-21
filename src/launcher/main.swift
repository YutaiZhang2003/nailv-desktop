import AppKit
import ServiceManagement

// SMAppService.mainApp must be invoked by this bundle, never by the
// task monitor in Contents/Helpers. Do not open either UI on this path.
if CommandLine.arguments.dropFirst().first == "--login-item" {
    guard CommandLine.arguments.count == 3 else { exit(64) }
    let operation = CommandLine.arguments[2]
    let service = SMAppService.mainApp
    do {
        switch operation {
        case "status": break
        case "enable":
            let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
            guard !path.hasPrefix("/Volumes/"), !path.contains("/AppTranslocation/") else { exit(65) }
            if service.status != .enabled && service.status != .requiresApproval { try service.register() }
        case "disable":
            if service.status == .enabled || service.status == .requiresApproval { try service.unregister() }
        default: exit(64)
        }
    } catch {
        if service.status != .requiresApproval || operation != "enable" { exit(66) }
    }
    switch service.status {
    case .enabled: print("enabled")
    case .requiresApproval: print("approval")
    case .notRegistered: print("off")
    case .notFound: print("missing")
    @unknown default: exit(67)
    }
    exit(0)
}

// One short-lived launcher, one existing menu bar item for each companion.
struct Component {
    let name: String
    let id: String
    let executable: String
    let arguments: [String]
}

final class LaunchPair: NSObject, NSApplicationDelegate {
    private let groupID = "io.github.nailv-desktop.together"
    private var problems = [String]()
    private var items = [Component]()
    private var index = 0

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The installer can supply an existing on-screen placement once.
        let argv = CommandLine.arguments
        var placement = [String]()
        if let i = argv.firstIndex(of:"--restore-placement"), i+3 < argv.count,
           argv[(i+1)...(i+3)].allSatisfy({Double($0)?.isFinite == true}) {
            placement = Array(argv[i...(i+3)])
        }
        items = [
            Component(name:"明前奶绿",id:"io.github.nailv-desktop.teatime",executable:"NailvApp",arguments:placement),
            Component(name:"花店弹幕机",id:"io.github.nailv-desktop.taskbubbles",executable:"NailvTasks",arguments:["--show-companions"])
        ]
        advance()
    }

    // Wait for the character to finish launching so the task window can
    // choose its initial display without relying on an arbitrary sleep.
    private func advance() {
        guard index < items.count else {
            if !problems.isEmpty {
                NSApp.activate(ignoringOtherApps:true)
                let a = NSAlert()
                a.messageText = "无法打开" + problems.joined(separator:"和")
                a.informativeText = "请重新解压完整的「花店桌宠与弹幕机」应用后再试。"
                a.addButton(withTitle:"知道了")
                a.runModal()
            }
            NSApp.terminate(nil)
            return
        }
        let n = index
        let item = items[n]
        if let existing = NSRunningApplication.runningApplications(withBundleIdentifier:item.id).first(where:{!$0.isTerminated}) {
            awaitLaunch(existing, n, reveal:true, remaining:100)
            return
        }
        let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers",isDirectory:true)
            .appendingPathComponent(item.name + ".app",isDirectory:true)
        guard let bundle = Bundle(url:url), bundle.bundleIdentifier == item.id,
              bundle.executableURL?.lastPathComponent == item.executable else {
            complete(n,ok:false)
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = false
        config.activates = false
        config.addsToRecentItems = false
        config.arguments = item.arguments
        NSWorkspace.shared.openApplication(at:url,configuration:config) { app,error in
            DispatchQueue.main.async {
                guard let app, app.bundleIdentifier == item.id, error == nil else {
                    self.complete(n,ok:false)
                    return
                }
                self.awaitLaunch(app,n,reveal:false,remaining:100)
            }
        }
    }

    private func awaitLaunch(_ running:NSRunningApplication,_ n:Int,reveal:Bool,remaining:Int) {
        guard index == n else { return }
        guard !running.isTerminated, remaining > 0 else { complete(n,ok:false); return }
        if running.isFinishedLaunching {
            if reveal {
                DistributedNotificationCenter.default().postNotificationName(
                    Notification.Name(items[n].id+".show"), object:groupID, userInfo:nil, deliverImmediately:true)
            }
            complete(n,ok:true)
        } else {
            DispatchQueue.main.asyncAfter(deadline:.now()+0.1) {
                self.awaitLaunch(running,n,reveal:reveal,remaining:remaining-1)
            }
        }
    }
    private func complete(_ n:Int,ok:Bool) {
        guard index == n else { return }
        if !ok { problems.append(items[n].name) }
        index += 1
        advance()
    }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = LaunchPair()
app.delegate = delegate
app.run()
