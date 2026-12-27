import Foundation
import Combine

// Read the schedule maintained by LAPLACE. Only fixed public URLs are requested.
// No event title, local calendar content, cookies or account data leave the app.
struct LaplaceFeed {
    enum Source: String {
        case api, repository
        var url: URL {
            switch self {
            case .api: return URL(string:"https://laplace.live/api/events")!
            case .repository: return URL(string:"https://raw.githubusercontent.com/laplace-live/public/master/data/events.tsx")!
            }
        }
        var request: URLRequest {
            var r = URLRequest(url:url,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:12)
            r.httpShouldHandleCookies = false
            r.setValue("Nailv-Desktop/2.0.17 (+https://github.com/YutaiZhang2003/nailv-desktop)", forHTTPHeaderField:"User-Agent")
            r.setValue(self == .api ? "application/json" : "text/plain",forHTTPHeaderField:"Accept")
            return r
        }
        var label: String { self == .api ? "LAPLACE" : "LAPLACE · GitHub" }
    }
    private struct Entry: Decodable {
        let date: String
        let type: String
        let title: String
        let cancelled: Bool?
    }
    private struct Week: Decodable { let events: [Entry] }
    private struct Response: Decodable { let data: [Week] }
    enum Failure: Error { case format, unavailable, storage }
    static let web = URL(string:"https://laplace.live/schedule")!
    static let room = URL(string:"https://live.bilibili.com/25034104")!
    static var beijing: Calendar {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(identifier:"Asia/Shanghai")!
        return c
    }
    static let liveTypes = Set(["chat","game","watch","sub","sing","fitness","radio","collab","special"])
    let source: Source
    let days: Set<Date>
    let slots: [Date:String]
    let through: Date

    // The published repository uses one object literal per line. Extract just
    // the quoted data, never evaluate the file or read commented templates.
    private static func repositoryEntries(_ data:Data) throws -> [Entry] {
        guard let text = String(data:data,encoding:.utf8), text.contains("export const events:"),
              text.trimmingCharacters(in:.whitespacesAndNewlines).hasSuffix("];") else { throw Failure.format }
        let line = try NSRegularExpression(pattern:#"^\{\s*date:\s*"([^"]+)",\s*type:\s*"([^"]*)",\s*title:\s*("(?:[^"\\]|\\.)*")(.*)\},?\s*$"#)
        let cancel = try NSRegularExpression(pattern:#",\s*cancelled:\s*true\b"#)
        var result = [Entry]()
        for raw in text.split(whereSeparator:\.isNewline) {
            let row = raw.trimmingCharacters(in:.whitespaces)
            guard row.hasPrefix("{ date:") else { continue }
            guard let match = line.firstMatch(in:row,range:NSRange(row.startIndex...,in:row)) else { throw Failure.format }
            func field(_ key:Int) -> String { (row as NSString).substring(with:match.range(at:key)) }
            let name = try JSONDecoder().decode(String.self,from:Data(field(3).utf8))
            let cancelled = cancel.firstMatch(in:row,range:match.range(at:4)) != nil
            result.append(Entry(date:field(1),type:field(2),title:name,cancelled:cancelled))
        }
        return result
    }

    static func parse(_ data:Data, source:Source) throws -> LaplaceFeed {
        guard (1...2_000_000).contains(data.count) else { throw Failure.format }
        let all: [Entry]
        switch source {
        case .api:
            let decoder = JSONDecoder()
            let weeks: [Week]
            if let array = try? decoder.decode([Week].self,from:data) { weeks = array }
            else { weeks = try decoder.decode(Response.self,from:data).data }
            all = weeks.flatMap(\.events)
        case .repository:
            all = try repositoryEntries(data)
        }
        let china = beijing
        let fmt = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
        let pattern = try NSRegularExpression(pattern:#"^(\d{4}-\d{2}-\d{2})[ T](\d{2}:\d{2})(:\d{2}(?:\.\d+)?)?(Z|[+-]\d{2}:\d{2})$"#)
        var days = Set<Date>(), slots = [Date:String]()
        for item in all {
            let value = item.date
            // An undated time is not a broadcast at midnight.
            if value.count == 10, let date = fmt.date(from:value+"T00:00:00+08:00") {
                days.insert(china.startOfDay(for:date))
                continue
            }
            guard let match = pattern.firstMatch(in:value,range:NSRange(value.startIndex...,in:value)) else { throw Failure.format }
            func part(_ i:Int) -> String { (value as NSString).substring(with:match.range(at:i)) }
            let seconds = match.range(at:3).location == NSNotFound ? ":00" : part(3)
            let timestamp = part(1)+"T"+part(2)+seconds+part(4)
            guard let when = fmt.date(from:timestamp) ?? fractional.date(from:timestamp) else { throw Failure.format }
            days.insert(china.startOfDay(for:when))
            let title = FlowerEvent.normalized(item.title)
            if liveTypes.contains(item.type), item.cancelled != true, !title.isEmpty {
                slots[when] = title
            }
        }
        guard let last = days.max() else { throw Failure.format }
        return LaplaceFeed(source:source,days:days,slots:slots,through:last)
    }

    static func fetch() async throws -> LaplaceFeed {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        config.urlCache = nil
        config.timeoutIntervalForResource = 18
        let session = URLSession(configuration:config)
        defer { session.finishTasksAndInvalidate() }
        for source in [Source.api,.repository] {
            try Task.checkCancellation()
            do {
                let (data,response) = try await session.data(for:source.request)
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { continue }
                return try parse(data,source:source)
            } catch { continue }
        }
        throw Failure.unavailable
    }
}

@MainActor final class LiveSchedule: ObservableObject {
    private static let automaticKey = "liveSchedule.automatic"
    private static let introKey = "liveSchedule.didOfferV1"
    private let prefs: UserDefaults
    private let diary: FlowerCalendar
    private let fetch: () async throws -> LaplaceFeed
    private var timer: Timer?
    private var job: Task<Void,Never>?
    private var manual = false
    @Published private(set) var automatic: Bool
    @Published private(set) var running = false
    @Published private(set) var message: String?
    @Published private(set) var retryAt: Date = .distantPast
    @Published private(set) var success: Date?
    @Published private(set) var through: Date?
    @Published private(set) var source: LaplaceFeed.Source?

    init(prefs:UserDefaults, diary:FlowerCalendar, fetch:@escaping () async throws -> LaplaceFeed = LaplaceFeed.fetch) {
        self.prefs = prefs
        self.diary = diary
        self.fetch = fetch
        automatic = prefs.bool(forKey:Self.automaticKey)
        success = prefs.object(forKey:"liveSchedule.success") as? Date
        through = prefs.object(forKey:"liveSchedule.through") as? Date
        source = prefs.string(forKey:"liveSchedule.source").flatMap(LaplaceFeed.Source.init(rawValue:))
        message = prefs.string(forKey:"liveSchedule.message")
        if let last = prefs.object(forKey:"liveSchedule.attempt") as? Date, last <= Date() {
            retryAt = last.addingTimeInterval(60)
        }
    }
    // An explicit on OR off from a previous release is already a decision.
    // Skipping the guide records only that it was shown, never an opt-in.
    var needsIntroduction:Bool {
        !diary.readError && prefs.object(forKey:Self.automaticKey) == nil && !prefs.bool(forKey:Self.introKey)
    }
    func markIntroduced() { prefs.set(true,forKey:Self.introKey) }
    func setAutomatic(_ enabled:Bool) {
        guard enabled != automatic else { return }
        automatic = enabled
        prefs.set(enabled,forKey:Self.automaticKey)
        if !enabled && !manual { job?.cancel() }
        schedule()
    }
    // Calendar days, not 24-hour intervals. Recover on wake and after failed
    // connections. An explicit refresh counts for the current day as well.
    func delay(at now:Date, calendar cal:Calendar = FlowerCalendar.calendar) -> TimeInterval? {
        guard automatic, !diary.readError else { return nil }
        if let success, success <= now, cal.isDate(success,inSameDayAs:now),
           let end = cal.dateInterval(of:.day,for:now)?.end {
            return max(0,end.timeIntervalSince(now))
        }
        if let last = prefs.object(forKey:"liveSchedule.attempt") as? Date, last <= now {
            return max(0, (message == nil ? 60 : 7200) - now.timeIntervalSince(last))
        }
        return 0
    }
    func schedule() {
        timer?.invalidate()
        timer = nil
        guard !running, let interval = delay(at:Date()) else { return }
        if interval == 0 { sync(manual:false); return }
        timer = Timer.scheduledTimer(withTimeInterval:interval,repeats:false) { [weak self] _ in
            Task { @MainActor in self?.schedule() }
        }
        timer?.tolerance = 30
    }
    func sync(manual:Bool = true) {
        guard !running, !diary.readError, manual || delay(at:Date()) == 0 else { return }
        let attempt = Date()
        if manual, (0...60).contains(retryAt.timeIntervalSince(attempt)) { return }
        timer?.invalidate()
        self.manual = manual
        running = true
        message = nil
        prefs.set(attempt,forKey:"liveSchedule.attempt")
        retryAt = attempt.addingTimeInterval(60)
        job = Task { [weak self] in
            guard let self else { return }
            defer {
                self.running = false
                self.job = nil
                self.schedule()
            }
            do {
                let feed = try await self.fetch()
                try Task.checkCancellation()
                let now = Date()
                if let until = self.through, feed.through < until { throw LaplaceFeed.Failure.format }
                guard self.diary.merge(feed,now:now) else { throw LaplaceFeed.Failure.storage }
                self.success = now
                self.through = feed.through
                self.source = feed.source
                self.prefs.set(now,forKey:"liveSchedule.success")
                self.prefs.set(feed.through,forKey:"liveSchedule.through")
                self.prefs.set(feed.source.rawValue,forKey:"liveSchedule.source")
            } catch {
                if !Task.isCancelled {
                    self.message = "未能更新，已保留本机日程。"
                }
            }
            self.prefs.set(self.message,forKey:"liveSchedule.message")
        }
    }
    deinit { timer?.invalidate(); job?.cancel() }
}
