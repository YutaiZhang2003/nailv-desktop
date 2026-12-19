import AppKit

enum Launcher {
    static let bundleID = TaskSource.codex.bundleID
    static func bundle(for url:URL) -> String? {
        switch (url.scheme,url.host) {
        case ("codex","threads"): return TaskSource.codex.bundleID
        case ("claude","claude.ai"): return TaskSource.chat.bundleID
        default: return nil
        }
    }
    static func application(for url:URL) -> URL? {
        let workspace = NSWorkspace.shared
        guard let bundleID = bundle(for:url) else {return nil}
        // Avoid handing local conversation IDs to an unrelated URL handler.
        if let handler = workspace.urlForApplication(toOpen:url),
           Bundle(url:handler)?.bundleIdentifier == bundleID { return handler }
        return workspace.urlForApplication(withBundleIdentifier:bundleID)
    }
    static func open(_ task: TaskRow, completion:@escaping (Bool) -> Void) {
        // The combined desktop client doesn't register a separate chat URL
        // scheme. A normal conversation must never be sent to Codex's local
        // thread handler. Prefer the open client on a user click.
        if task.source == .gpt || (task.source == .chat && task.id.hasPrefix("window-")) {
            if let running=NSRunningApplication.runningApplications(withBundleIdentifier:task.source.bundleID)
                .first(where:{!$0.isTerminated && $0.isFinishedLaunching}) {
                completion(running.isActive || running.activate(options:[]))
            } else if let url=task.url {
                completion(NSWorkspace.shared.open(url))
            } else {completion(false)}
            return
        }
        guard let url = task.url, let app = application(for:url),
              Bundle(url:app)?.bundleIdentifier == task.source.bundleID else { completion(false); return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open([url], withApplicationAt:app, configuration:config) { target, error in
            let ok = target?.bundleIdentifier == task.source.bundleID && error == nil
            DispatchQueue.main.async { completion(ok) }
        }
    }
}
