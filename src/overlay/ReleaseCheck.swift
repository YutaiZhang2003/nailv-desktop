import Foundation

struct FlowerVersion: Comparable, CustomStringConvertible {
    let parts: [Int]

    init?(_ text: String) {
        let number = text.hasPrefix("v") ? String(text.dropFirst()) : text
        let fields = number.split(separator: ".", omittingEmptySubsequences: false)
        guard fields.count == 3, fields.allSatisfy({
            !$0.isEmpty && $0.count <= 9 && ($0 == "0" || !$0.hasPrefix("0")) &&
            $0.utf8.allSatisfy { (48...57).contains($0) }
        }) else { return nil }
        parts = fields.compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
    }

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
    var description: String { parts.map(String.init).joined(separator: ".") }
}

enum CheckFailure: Error {
    case offline, limited, invalid, server
    var message: String {
        switch self {
        case .offline: return "未能连接 GitHub，请检查网络后重试。"
        case .limited: return "GitHub 暂时限制了请求，请稍后重试。"
        case .invalid: return "没有可识别的正式版本，请到发布页查看。"
        case .server: return "暂时无法获取版本信息，请稍后重试。"
        }
    }
}

struct FlowerRelease: Codable, Equatable {
    static let repo = "YutaiZhang2003/nailv-desktop"
    static let releases = URL(string: "https://github.com/\(repo)/releases")!
    let tag: String
    let title: String
    var version: FlowerVersion? { FlowerVersion(tag) }

    // Never navigate to a URL from the network response or a stored preference.
    var page: URL {
        guard version != nil else { return Self.releases }
        return Self.releases.appendingPathComponent("tag").appendingPathComponent(tag)
    }

    static var request: URLRequest {
        var r = URLRequest(url: URL(string:"https://api.github.com/repos/\(repo)/releases/latest")!,
                           cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:15)
        r.setValue("application/vnd.github+json", forHTTPHeaderField:"Accept")
        r.setValue("Nailv-Desktop", forHTTPHeaderField:"User-Agent")
        r.httpShouldHandleCookies = false
        return r
    }

    static func parse(data: Data, status: Int) throws -> Self {
        struct Response: Decodable {
            let tag_name: String
            let name: String?
            let draft: Bool
            let prerelease: Bool
        }
        if status == 403 || status == 429 { throw CheckFailure.limited }
        if status == 404 { throw CheckFailure.invalid }
        guard status == 200 else { throw CheckFailure.server }
        guard data.count <= 2_000_000,
              let r = try? JSONDecoder().decode(Response.self, from:data),
              !r.draft, !r.prerelease, FlowerVersion(r.tag_name) != nil else { throw CheckFailure.invalid }
        let title = (r.name ?? "").split(whereSeparator: \.isWhitespace).joined(separator:" ")
        return Self(tag:r.tag_name, title:String(title.prefix(100)))
    }

    static func fetch() async throws -> Self {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 25
        let session = URLSession(configuration:config)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for:request)
        guard let http = response as? HTTPURLResponse, http.url == request.url else { throw CheckFailure.invalid }
        return try parse(data:data, status:http.statusCode)
    }
}

// Store only the release metadata and check times, independent of tasks and chat.
@MainActor final class UpdateCheck: ObservableObject {
    let installed: FlowerVersion
    private let prefs: UserDefaults
    private let fetch: () async throws -> FlowerRelease
    private var timer: Timer?
    private var job: Task<Void, Never>?
    private var manual = false
    @Published private(set) var running = false
    @Published private(set) var error: String?
    @Published private(set) var lastSuccess: Date?
    @Published private(set) var release: FlowerRelease?
    @Published private(set) var automatic: Bool
    var onNewVersion: ((FlowerRelease) -> Void)?

    init(installed: FlowerVersion, prefs: UserDefaults, fetch: @escaping () async throws -> FlowerRelease = FlowerRelease.fetch) {
        self.installed = installed
        self.prefs = prefs
        self.fetch = fetch
        automatic = prefs.bool(forKey:"updates.automatic")
        lastSuccess = prefs.object(forKey:"updates.success") as? Date
        if let raw = prefs.data(forKey:"updates.release"),
           let cached = try? JSONDecoder().decode(FlowerRelease.self, from:raw), cached.version != nil {
            release = cached
        }
    }
    var newer: FlowerRelease? {
        guard let release, let v = release.version, installed < v else { return nil }
        return release
    }
    func setAutomatic(_ enabled: Bool) {
        guard enabled != automatic else { return }
        automatic = enabled
        prefs.set(enabled, forKey:"updates.automatic")
        if !enabled && !manual { job?.cancel() }
        schedule()
    }
    // A failed background request also consumes its daily slot. Explicit
    // checks bypass the timer and can retry even when offline at launch.
    func nextCheck(after now: Date) -> TimeInterval? {
        guard automatic else { return nil }
        guard let attempt = prefs.object(forKey:"updates.attempt") as? Date,
              attempt <= now else { return 0 }
        return max(0, 86400 - now.timeIntervalSince(attempt))
    }
    func schedule() {
        timer?.invalidate()
        timer = nil
        guard !running, let delay = nextCheck(after:Date()) else { return }
        if delay <= 0 { check(manual:false); return }
        timer = Timer.scheduledTimer(withTimeInterval:delay, repeats:false) { [weak self] _ in
            Task { @MainActor in self?.schedule() }
        }
        timer?.tolerance = 90
    }
    func check(manual: Bool) {
        if running {
            if manual { self.manual = true }
            return
        }
        if !manual && nextCheck(after:Date()) != 0 { return }
        self.manual = manual
        error = nil
        running = true
        timer?.invalidate()
        prefs.set(Date(), forKey:"updates.attempt")
        job = Task { [weak self] in
            guard let self else { return }
            defer {
                self.running = false
                self.job = nil
                self.schedule()
            }
            do {
                let result = try await self.fetch()
                try Task.checkCancellation()
                self.release = result
                self.lastSuccess = Date()
                self.prefs.set(try JSONEncoder().encode(result), forKey:"updates.release")
                self.prefs.set(self.lastSuccess, forKey:"updates.success")
                if self.automatic, !self.manual, let upgrade = self.newer,
                   self.prefs.string(forKey:"updates.seen") != upgrade.tag, let show = self.onNewVersion {
                    show(upgrade)
                    self.acknowledge()
                }
            } catch {
                if !Task.isCancelled {
                    self.error = ((error as? CheckFailure) ?? (error is URLError ? .offline : .server)).message
                }
            }
        }
    }
    func acknowledge() {
        if let newer { prefs.set(newer.tag, forKey:"updates.seen") }
    }
    deinit { timer?.invalidate(); job?.cancel() }
}
