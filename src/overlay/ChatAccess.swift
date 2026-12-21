import AppKit
import ApplicationServices

// Access is granted by macOS, separately for each client. Never fall back
// to a system-wide trust request. A successful preflight can be temporary.
enum ChatAccess {
    static let scoped = ProcessInfo.processInfo.isOperatingSystemAtLeast(
        OperatingSystemVersion(majorVersion:27,minorVersion:3,patchVersion:0))
    static let menuName="系统与 App 保护覆盖"
    static let clients:[TaskSource]=[.gpt,.chat]
    static func options(for target:TaskSource,prompt:Bool,scoped useScope:Bool) -> [String:Any] {
        guard useScope,clients.contains(target) else {return [:]}
        // SDKs before 27.3 lack kAXTrustedCheckOptionTargetBundleIdentifier.
        return [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:prompt,
                "AXTrustedCheckOptionTargetBundleIdentifier":target.bundleID]
    }
    static func allowed(_ target:TaskSource,prompt:Bool=false) -> Bool {
        let opts=options(for:target,prompt:prompt,scoped:scoped)
        guard !opts.isEmpty else {return false}
        return AXIsProcessTrustedWithOptions(opts as CFDictionary)
    }
    static func installed(_ target:TaskSource) -> Bool {
        guard clients.contains(target),
              let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:target.bundleID),
              let app=Bundle(url:url),app.bundleIdentifier==target.bundleID else {return false}
        return true
    }

    static let introKey="didOfferChatAccessV1"
    private static var guide:AccessGuide?

    static func shouldOffer(supported:Bool,installed:Set<TaskSource>,prefs:UserDefaults) -> Bool {
        supported && !installed.isDisjoint(with:clients) && !prefs.bool(forKey:introKey)
    }

    static func openSettings() {
        guard scoped, let url=URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") else {return}
        NSWorkspace.shared.open(url)
    }

    // The calendar works on every supported Mac, including machines without
    // either chat client. Keep the two one-time offers independent.
    @MainActor static func firstGuide(supported:Bool,installed:Set<TaskSource>,initial:Set<TaskSource>,
                                      prefs:UserDefaults,live:LiveSchedule) -> AccessGuide? {
        let chats=shouldOffer(supported:supported,installed:installed,prefs:prefs)
        let calendar=live.needsIntroduction
        guard chats || calendar else {return nil}
        let controller=AccessGuide(available:chats ? installed : [],initial:chats ? initial : [],
                                   firstLaunch:true,offerCalendar:calendar)
        if calendar {
            controller.enableCalendar={live.setAutomatic(true)}
            live.markIntroduced()
        }
        if chats {prefs.set(true,forKey:introKey)}
        return controller
    }

    // Opening a guide or checking the installed apps never asks macOS for access.
    // Only a deliberate selection followed by the request button can do that.
    @MainActor static func present(_ monitors:[DesktopStatus],onLaunch live:LiveSchedule?=nil,suggested:TaskSource?=nil) {
        if let guide {guide.raise();return}
        let prefs=UserDefaults.standard
        let present=Set(clients.filter{installed($0)})
        let initial=Set(monitors.filter{$0.enabled}.map(\.provider))
        let controller:AccessGuide
        if let live {
            guard let first=firstGuide(supported:scoped,installed:present,initial:initial,prefs:prefs,live:live) else {return}
            controller=first
        } else if scoped && !present.isEmpty {
            controller=AccessGuide(available:present,initial:initial,suggested:suggested,firstLaunch:false)
            prefs.set(true,forKey:introKey)
        } else {
            let alert=NSAlert()
            alert.messageText=scoped ? "没有找到聊天客户端" : "当前使用本地任务"
            alert.informativeText=scoped
                ? "安装 ChatGPT 或 Claude 的 Mac 客户端后，重新打开「聊天窗口权限」。桌宠和本地任务仍可使用。"
                : "弹幕机的聊天窗口功能需要 macOS 27.3 或以上提供的分应用授权。桌宠、日程和本地 Codex、Cowork 任务仍可使用。"
            alert.addButton(withTitle:"知道了")
            NSApp.activate(ignoringOtherApps:true)
            alert.runModal()
            return
        }
        controller.status={ app in
            guard let observer=monitors.first(where:{$0.provider==app}) else {return .off}
            return observer.status
        }
        controller.apply={ selected in
            for m in monitors {
                guard clients.contains(m.provider) else {continue}
                let active=selected.contains(m.provider) && installed(m.provider)
                if m.enabled != active {m.setEnabled(active)}
            }
            // Ask only for the explicitly selected clients. macOS controls the
            // actual grant and its duration, including any temporary allowance.
            for m in monitors where m.enabled && selected.contains(m.provider) && clients.contains(m.provider) {
                _=allowed(m.provider,prompt:true)
                m.refresh()
            }
            if !selected.isEmpty {openSettings()}
        }
        controller.onClose={ guide=nil }
        guide=controller
        controller.raise()
    }
}
