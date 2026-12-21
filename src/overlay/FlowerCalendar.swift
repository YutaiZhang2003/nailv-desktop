import Foundation
import Combine

// One-off appointments are local to this installation. They never enter the
// recurring reminder model, which is also the source for the WeChat bot.
struct FlowerEvent: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var start: Date
    var lead: Int
    // Optional so older local appointments decode without migration.
    fileprivate var laplace: Bool?
    var isLive: Bool { laplace == true }
    fileprivate var acknowledged = false
    fileprivate var snooze: Date?
    fileprivate var waved: Date?

    static let choices = [0,5,10,15,30,60,120,1440,-1]
    static func label(_ minutes: Int) -> String {
        switch minutes {
        case -1: return "不提醒"
        case 0: return "准时提醒"
        case 60,120: return "提前 \(minutes/60) 小时"
        case 1440: return "提前 24 小时"
        default: return "提前 \(minutes) 分钟"
        }
    }
    init(id:UUID = UUID(), title:String = "", start:Date, lead:Int = 0) {
        self.id = id
        self.title = title
        self.start = start
        self.lead = lead
    }
    static func normalized(_ name:String) -> String {
        String(name.split(whereSeparator:\.isWhitespace).joined(separator:" ").prefix(60))
    }
    var planned:Date { start.addingTimeInterval(-60 * Double(max(0,lead))) }
    var fire:Date { snooze ?? planned }
    var status:String {
        if isLive && lead == -1 && start <= Date() { return "已过开播时间" }
        if lead == -1 { return "不提醒" }
        if acknowledged { return "已确认" }
        if Date() >= max(start,fire).addingTimeInterval(3600) { return "已结束" }
        if let snooze { return "延后到 " + ReminderSchedule.clock(snooze) }
        return Self.label(lead)
    }
    func isDue(_ now: Date) -> Bool {
        lead >= 0 && !acknowledged && fire <= now && now < max(start,fire).addingTimeInterval(3600)
    }
}

struct CalendarReminder: Equatable {
    let id: UUID
    let title: String
    let start: Date
    let fire: Date
    let preview: Bool
    let snoozed: Bool
    let isLive: Bool
    init(_ event:FlowerEvent, preview:Bool = false) {
        id = event.id
        title = event.title
        start = event.start
        fire = event.fire
        self.preview = preview
        snoozed = event.snooze != nil
        isLive = event.isLive
    }
    var timeLabel: String {
        let t = ReminderSchedule.calendar.dateComponents([.month,.day],from:start)
        return "\(t.month!)/\(t.day!)  " + ReminderSchedule.clock(start)
    }
}

enum BoardNotice: Equatable {
    case daily(ReminderNotice)
    case event(CalendarReminder)
    var preview:Bool {
        switch self { case .daily(let n):return n.preview;case .event(let e):return e.preview }
    }
    var daily: ReminderNotice? { if case .daily(let n) = self { return n }; return nil }
    func title(privateMode: Bool) -> String {
        switch self {
        case .daily(let n): return n.activity.spec.title
        case .event(let e): return privateMode ? "日历事件" : e.title
        }
    }
    // New arrivals may interrupt an older unacknowledged card. Completing
    // one card leaves the rest pending, including simultaneous events.
    static func pick(daily:ReminderNotice?, events:[CalendarReminder]) -> BoardNotice? {
        if let event = events.first, daily.map({event.fire >= $0.fire}) ?? true { return .event(event) }
        return daily.map(Self.daily)
    }
}

final class FlowerCalendar: ObservableObject {
    static let key = "flowerEventsV1"
    static var calendar: Calendar {
        var cal = ReminderSchedule.calendar
        cal.firstWeekday = 2
        return cal
    }
    private let prefs: UserDefaults
    @Published private(set) var events: [FlowerEvent]
    @Published private(set) var readError = false
    @Published var selected: Date
    @Published private(set) var zoneLabel: String
    private var zoneID: String
    private var localDay: Date
    var didEdit:(()->Void)?

    init(prefs:UserDefaults, now:Date = Date(), calendar cal:Calendar = FlowerCalendar.calendar) {
        self.prefs = prefs
        zoneID = cal.timeZone.identifier
        zoneLabel = Self.zoneDescription(cal.timeZone,at:now)
        localDay = cal.startOfDay(for:now)
        selected = localDay
        events = []
        if let data = prefs.data(forKey:Self.key) {
            guard let saved = try? JSONDecoder().decode([FlowerEvent].self,from:data),
                  Set(saved.map(\.id)).count == saved.count,
                  saved.allSatisfy({FlowerEvent.choices.contains($0.lead) && !$0.title.isEmpty}) else {
                readError = true
                return
            }
            events = saved
        }
    }
    static func zoneDescription(_ zone:TimeZone, at now:Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier:"zh_CN")
        fmt.timeZone = zone
        fmt.dateFormat = "VVV"
        let city = fmt.string(from:now)
        let offset = zone.secondsFromGMT(for:now)/60
        let utc = String(format:"UTC%@%02d:%02d",offset < 0 ? "−" : "+",abs(offset)/60,abs(offset)%60)
        return city == "未知地点" || city.isEmpty ? utc : city + "  " + utc
    }
    // Preserve a browsed civil date. When viewing today, track the new
    // local day instead. Event instants and pending alerts never move.
    func refreshLocalTime(now:Date, calendar cal:Calendar = FlowerCalendar.calendar) {
        let today = cal.startOfDay(for:now)
        var old = cal
        old.timeZone = TimeZone(identifier:zoneID) ?? cal.timeZone
        let wasToday = old.isDate(selected,inSameDayAs:localDay)
        let day = old.dateComponents([.year,.month,.day],from:selected)
        localDay = today
        zoneID = cal.timeZone.identifier
        zoneLabel = Self.zoneDescription(cal.timeZone,at:now)
        selected = wasToday ? today : (cal.date(from:day) ?? today)
    }
    static func days(containing date:Date) -> [Date] {
        let c = calendar
        guard let month = c.dateInterval(of:.month,for:date) else { return [] }
        let padding = (c.component(.weekday,from:month.start) - c.firstWeekday + 7) % 7
        return (0..<42).compactMap { c.date(byAdding:.day,value:$0-padding,to:month.start) }
    }
    func moveMonth(_ amount:Int) {
        if let date = Self.calendar.date(byAdding:.month,value:amount,to:selected) { selected = date }
    }
    func draft(now:Date = Date()) -> FlowerEvent {
        let cal = Self.calendar
        if cal.isDate(selected,inSameDayAs:now) {
            let rounded = (floor(now.timeIntervalSince1970 / 300) + 1) * 300
            return FlowerEvent(start:Date(timeIntervalSince1970:rounded))
        }
        return FlowerEvent(start:cal.date(bySettingHour:9,minute:0,second:0,of:selected) ?? selected)
    }
    func events(on day:Date) -> [FlowerEvent] {
        let cal = Self.calendar
        return events.filter { cal.isDate($0.start,inSameDayAs:day) }
    }
    @discardableResult
    private func commit(_ list:[FlowerEvent], edited:Bool = true) -> Bool {
        guard !readError, let data = try? JSONEncoder().encode(list) else { return false }
        prefs.set(data,forKey:Self.key)
        events = list
        if edited { didEdit?() }
        return true
    }
    @discardableResult
    func save(_ draft:FlowerEvent, now:Date = Date()) -> Bool {
        var item = draft
        item.title = FlowerEvent.normalized(item.title)
        guard !item.title.isEmpty, FlowerEvent.choices.contains(item.lead),
              let minute = Self.calendar.dateInterval(of:.minute,for:item.start)?.start else { return false }
        item.start = minute
        var list = events
        let existing = list.firstIndex { $0.id == item.id }
        if item.isLive {
            // A sync can cancel or move the broadcast while its sheet is open.
            guard let i = existing, list[i].isLive, list[i].start == minute else { return false }
            item.title = list[i].title
        }
        if let i = existing, list[i].start == minute, list[i].lead == item.lead {
            // Editing a title must not reset a snooze or revive a dismissed card.
            list[i].title = item.title
        } else {
            // Past events are records, not acknowledged reminders.
            if minute.addingTimeInterval(60) <= now { item.lead = -1 }
            item.acknowledged = false
            item.snooze = nil
            item.waved = nil
            if let i = existing { list[i] = item } else { list.append(item) }
        }
        list.sort { $0.start < $1.start }
        guard commit(list) else { return false }
        selected = Self.calendar.startOfDay(for:minute)
        return true
    }
    func remove(_ id:UUID) { commit(events.filter { $0.id != id || $0.isLive }) }

    // Use the source's days for reconciliation and the user's zone for display.
    // Never overwrite a local appointment, even at exactly the same time.
    func merge(_ feed:LaplaceFeed, now:Date) -> Bool {
        let china = LaplaceFeed.beijing
        let oldest = china.date(byAdding:.day,value:-29,to:china.startOfDay(for:now))!
        let prior = Dictionary(grouping:events.filter(\.isLive)) { china.startOfDay(for:$0.start) }
        let current = Dictionary(grouping:feed.slots.keys.filter { $0 >= oldest }) { china.startOfDay(for:$0) }
        var list = events.filter { !$0.isLive || ($0.start >= oldest && !feed.days.contains(china.startOfDay(for:$0.start))) }
        for (day,times) in current {
            let old = prior[day] ?? []
            for start in times {
                guard let title = feed.slots[start] else { continue }
                if var saved = old.first(where:{ $0.start == start }) {
                    saved.title = title
                    list.append(saved)
                    continue
                }
                // A single show moved within its day keeps its reminder preference.
                let moved = old.count == 1 && times.count == 1 ? old.first : nil
                let lead = start <= now ? -1 : moved?.lead ?? 0
                var event = FlowerEvent(id:moved?.id ?? UUID(),title:title,start:start,lead:lead)
                event.laplace = true
                list.append(event)
            }
        }
        list.sort { $0.start == $1.start ? $0.id.uuidString < $1.id.uuidString : $0.start < $1.start }
        return !readError && (list == events || commit(list))
    }
    func due(at now:Date) -> [CalendarReminder] {
        events.filter { $0.isDue(now) }.sorted { $0.fire > $1.fire }.map { CalendarReminder($0) }
    }
    @discardableResult
    func respond(_ alarm:CalendarReminder, delay:Int, now:Date) -> Bool {
        guard !alarm.preview, [0,5,10].contains(delay),
              let i = events.firstIndex(where:{ $0.id == alarm.id }), events[i].isDue(now),
              CalendarReminder(events[i]) == alarm else { return false }
        var list = events
        list[i].acknowledged = delay == 0
        list[i].snooze = delay == 0 ? nil : now.addingTimeInterval(Double(delay)*60)
        return commit(list,edited:false)
    }
    func claimWave(_ alarm: CalendarReminder) -> Bool {
        if alarm.preview { return true }
        guard let i = events.firstIndex(where:{ $0.id == alarm.id }), events[i].waved != alarm.fire else { return false }
        var list = events
        list[i].waved = alarm.fire
        return commit(list,edited:false)
    }
}
