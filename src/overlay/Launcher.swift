import AppKit

enum Launcher {
    static let bundleID = TaskSource.codex.bundleID
    static func bundle(for url:URL) -> String? {
        switch (url.scheme,url.host) {
        case ("codex","threads"): return TaskSource.codex.bundleID
        case ("claude","claude.ai"): return TaskSource.cowork.bundleID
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
