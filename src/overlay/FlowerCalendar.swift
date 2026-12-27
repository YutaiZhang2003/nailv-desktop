import Foundation
import Combine

// Editable suggestions only. Picking one keeps the chosen day and reminder lead.
struct DayPreset: Identifiable {
    let title: String
    let symbol: String
    let hour: Int
    let minute: Int
    var id: String { title }
    var clock: String { String(format:"%02d:%02d",hour,minute) }
    var tomorrow: String { "明天 \(clock) 提醒我\(title)" }

    static let startWork = DayPreset(title:"上班",symbol:"briefcase",hour:8,minute:30)
    static let finishWork = DayPreset(title:"下班",symbol:"house",hour:18,minute:0)
    static let suggestions = [
        startWork, DayPreset(title:"午饭",symbol:"fork.knife",hour:12,minute:0),
        finishWork, DayPreset(title:"散步",symbol:"figure.walk",hour:19,minute:30)
    ]

    func apply(to draft: inout FlowerEvent) {
        let cal = FlowerCalendar.calendar
        guard !draft.isLive,
              let start = cal.date(bySettingHour:hour,minute:minute,second:0,of:draft.start),
              cal.isDate(start,inSameDayAs:draft.start) else { return }
        draft.title = title
        draft.start = start
    }
}

// A departure is a reminder on one appointment, never a second calendar entry.
struct FlowerTrip:Equatable,Codable {
    var travel:Int
    var extra:Int
    var valid:Bool {(1...1440).contains(travel) && (0...1440).contains(extra) && travel+extra<=1440}
    var total:Int {valid ? travel+extra:0}
    var note:String {"路程 "+FlowerEvent.length(travel)+(extra>0 ? " · 余量 "+FlowerEvent.length(extra):"")}
}

// The desktop and the paired WeChat session share one local calendar.
// One-off events and imported broadcasts never enter the fixed daily schedule.
struct FlowerEvent: Identifiable, Equatable, Codable {
    let id: UUID
    var title: String
    var start: Date
    // Keep "lead" a compatible preset for older clients. An older version can
    // still read the whole calendar and fall back to an on-time alert.
    private var presetLead: Int
    var trip:FlowerTrip?
    private enum CodingKeys:String,CodingKey {
        case id,title,start,presetLead="lead",trip,durationMinutes,laplace,acknowledged,snooze,waved,weixinFire,recurrence,records
    }
    var lead:Int {
        get {trip?.total ?? presetLead}
        set {if trip?.total != newValue {trip=nil;presetLead=newValue}}
    }
    var validLead:Bool {Self.choices.contains(presetLead) && (trip?.valid ?? true) && (trip==nil || !isLive && recurrence==nil)}
    var leadChoices:[Int] { Self.choices.contains(lead) ? Self.choices:[lead]+Self.choices }
    mutating func departure(_ value:FlowerTrip) {
        presetLead=Self.choices.contains(value.total) ? value.total:0
        trip=value
    }
    // Nil preserves the original on-disk representation. A missing duration
    // reserves one hour for a personal appointment, never for a broadcast.
    var durationMinutes: Int?
    var minutes: Int { isLive ? 0 : durationMinutes ?? 60 }
    var validDuration: Bool { durationMinutes.map { (1...1440).contains($0) } ?? true }
    var end: Date { start.addingTimeInterval(TimeInterval(minutes) * 60) }
    static func length(_ minutes:Int) -> String {
        if minutes < 60 { return "\(minutes) 分钟" }
        let rest=minutes % 60
        return "\(minutes/60) 小时" + (rest == 0 ? "" : " \(rest) 分钟")
    }
    var timeRange: String {
        let first = ReminderSchedule.clock(start)
        if isLive { return first }
        let nextDay = FlowerCalendar.calendar.isDate(start,inSameDayAs:end) ? "" : "次日 "
        return first + "–" + nextDay + ReminderSchedule.clock(end)
    }
    // Optional so older local appointments decode without migration.
    fileprivate var laplace: Bool?
    var isLive: Bool { laplace == true }
    fileprivate var acknowledged = false
    fileprivate var snooze: Date?
    fileprivate var waved: Date?
    // Optional for events saved before WeChat sync. Independent from the pet wave.
    fileprivate var weixinFire: Date?

    var recurrence:FlowerRepeat?
    fileprivate var records:[Int:FlowerOccurrence]?
    var recurrenceNote:String { recurrence.map { $0.label+" · " } ?? "" }
    func instance(on day:Date,cal:Calendar = FlowerCalendar.calendar)->Self? {
        guard let rule=recurrence else {return cal.isDate(start,inSameDayAs:day) ? self:nil}
        guard let date=rule.on(day,cal:cal) else {return nil}
        let state=records?[FlowerRepeat.key(date,cal)] ?? FlowerOccurrence()
        guard !state.skipped else {return nil}
        var copy=self
        copy.start=date
        copy.acknowledged=state.acknowledged
        copy.snooze=state.snooze
        copy.waved=state.waved
        copy.weixinFire=state.weixinFire
        return copy
    }
    var skippedDays:Set<Int> {
        Set((records ?? [:]).compactMap{$0.value.skipped ? $0.key:nil})
    }
    func firstInstance(from lower:Date)->Self? {
        guard let rule=recurrence else {return start>=lower ? self:nil}
        guard let next=rule.first(onOrAfter:lower,skipping:skippedDays) else {return nil}
        return instance(on:next)
    }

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
        self.presetLead = lead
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
    let history=GardenHistory()
    var hidesTitles:Bool { prefs.bool(forKey:"privacy") }

    init(prefs:UserDefaults, now:Date = Date(), calendar cal:Calendar = FlowerCalendar.calendar) {
        self.prefs = prefs
        zoneID = cal.timeZone.identifier
        zoneLabel = Self.zoneDescription(cal.timeZone,at:now)
        localDay = cal.startOfDay(for:now)
        selected = localDay
        events = []
        if prefs.object(forKey:Self.key) != nil {
            guard let data = prefs.data(forKey:Self.key),let saved = try? JSONDecoder().decode([FlowerEvent].self,from:data),
                  Set(saved.map(\.id)).count == saved.count,
                  saved.allSatisfy({$0.validDuration && $0.validLead && !$0.title.isEmpty && ($0.recurrence == nil || (!$0.isLive && $0.recurrence?.valid == true))}) else {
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
    // local day instead. One-off events keep their instant. Repeating
    // events are resolved at the same local wall time in the new zone.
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
        events.compactMap { $0.instance(on:day) }.sorted { $0.start<$1.start }
    }
    func upcoming(from first:Date,days:Int)->[FlowerEvent] {
        (0..<days).flatMap { delta in
            events(on:Self.calendar.date(byAdding:.day,value:delta,to:first)!)
        }.filter { $0.start>=first }
    }
    func personalMatches(_ name:String,from date:Date)->[FlowerEvent] {
        events.filter { !$0.isLive && $0.title==name }.compactMap {
            $0.firstInstance(from: $0.recurrence == nil ? Self.calendar.startOfDay(for:date) : date)
        }
    }
    @discardableResult
    private func commit(_ list:[FlowerEvent], edited:Bool = true) -> Bool {
        guard !readError, let data = try? JSONEncoder().encode(list) else { return false }
        let previous=events
        prefs.set(data,forKey:Self.key)
        events = list
        if edited {
            let before=Dictionary(uniqueKeysWithValues:previous.map{($0.id,$0)})
            let after=Dictionary(uniqueKeysWithValues:list.map{($0.id,$0)})
            let changed=Set(before.keys).union(after.keys).filter{before[$0] != after[$0]}
            if let first=previous.first(where:{changed.contains($0.id)}) ?? list.first(where:{changed.contains($0.id)}) {
                let old=previous.filter{changed.contains($0.id)}
                let new=list.filter{changed.contains($0.id)}
                let action=old.isEmpty ? "添加日程":new.isEmpty ? "删除日程":first.isLive ? "调整直播提醒":"修改日程"
                history.record(first.title,action) { [weak self] in
                    guard let self, self.events.filter({changed.contains($0.id)})==new else {return false}
                    // Only revert affected IDs. Never roll back a feed refresh or a sent reminder.
                    var restored=self.events.filter{!changed.contains($0.id)}
                    restored.append(contentsOf:old)
                    restored.sort{$0.start<$1.start}
                    return self.commit(restored)
                }
            }
            didEdit?()
        }
        return true
    }
    func restorePersonal(_ items:[FlowerEvent])->Bool {
        let live=events.filter(\.isLive)
        guard !items.contains(where:\.isLive),Set((items+live).map(\.id)).count==items.count+live.count else {return false}
        return commit((items+live).sorted{$0.start<$1.start},edited:false)
    }
    @discardableResult
    func save(_ draft:FlowerEvent, now:Date = Date(), replacing original:FlowerEvent? = nil, select:Bool = true) -> Bool {
        if let original, (draft.id != original.id || !isCurrent(original)) { return false }
        var item = draft
        item.title = FlowerEvent.normalized(item.title)
        guard !item.title.isEmpty, item.validDuration, item.validLead,
              let minute = Self.calendar.dateInterval(of:.minute,for:item.start)?.start else { return false }
        item.start = minute
        var list = events
        let existing = list.firstIndex { $0.id == item.id }
        if let rule=item.recurrence {
            guard rule.valid,!item.isLive,let day=rule.anchor.date(),
                  let first=rule.first(onOrAfter:Self.calendar.startOfDay(for:day)) else {return false}
            item.start=first
        }
        if item.isLive {
            // A sync can cancel or move the broadcast while its sheet is open.
            guard let i = existing, list[i].isLive, list[i].start == minute else { return false }
            item.title = list[i].title
        }
        if let i = existing, list[i].start == item.start, list[i].lead == item.lead, list[i].recurrence == item.recurrence {
            // Editing a title must not reset a snooze or revive a dismissed card.
            list[i].title = item.title
            list[i].durationMinutes = item.durationMinutes
            if let trip=item.trip {list[i].departure(trip)} else {list[i].trip=nil;list[i].lead=item.lead}
        } else {
            // Past events are records, not acknowledged reminders.
            if item.recurrence == nil && minute.addingTimeInterval(60) <= now { item.lead = -1 }
            if let i=existing,let old=list[i].recurrence,let rule=item.recurrence {
                // Editing the whole series must not resurrect skipped dates or
                // duplicate an occurrence detached by an earlier single edit.
                let sameTime=old.hour==rule.hour && old.minute==rule.minute
                let today=FlowerRepeat.key(now)
                item.records=list[i].records?.filter { sameTime || $0.key<today || $0.value.skipped }
            } else {item.records=nil}
            item.acknowledged = false
            item.snooze = nil
            item.waved = nil
            item.weixinFire = nil
            if let i = existing { list[i] = item } else { list.append(item) }
        }
        list.sort { $0.start < $1.start }
        guard commit(list) else { return false }
        if select { selected = Self.calendar.startOfDay(for:item.recurrence == nil ? minute : item.start) }
        return true
    }
    // Ignore delivery bookkeeping, but never let a stale sheet or confirmation
    // undo a rename, reschedule, snooze, acknowledgement or deletion.
    func isCurrent(_ original:FlowerEvent) -> Bool {
        guard let stored=events.first(where:{ $0.id == original.id }),
              var current = stored.instance(on:original.start) else { return false }
        current.records=original.records
        current.waved = original.waved
        current.weixinFire = original.weixinFire
        return current == original
    }
    @discardableResult
    func remove(_ id:UUID, matching original:FlowerEvent? = nil) -> Bool {
        if let original, (original.id != id || !isCurrent(original)) { return false }
        guard events.contains(where:{ $0.id == id && !$0.isLive }) else { return false }
        return commit(events.filter { $0.id != id })
    }

    // A one-date edit detaches that date as a single event. Commit both changes
    // together, so a partial edit never drops an occurrence or sends it twice.
    func except(_ original:FlowerEvent,replacement:FlowerEvent? = nil,now:Date = Date())->Bool {
        guard original.recurrence != nil,isCurrent(original),
              let i=events.firstIndex(where:{$0.id==original.id}) else {return false}
        var list=events
        let key=FlowerRepeat.key(original.start)
        if list[i].records == nil {list[i].records=[:]}
        list[i].records?[key]=FlowerOccurrence(skipped:true)
        if let replacement {
            guard !replacement.isLive,replacement.validDuration,let minute=Self.calendar.dateInterval(of:.minute,for:replacement.start)?.start,
                  FlowerEvent.choices.contains(replacement.lead),!FlowerEvent.normalized(replacement.title).isEmpty else {return false}
            var one=FlowerEvent(title:FlowerEvent.normalized(replacement.title),start:minute,lead:replacement.lead)
            one.durationMinutes=replacement.durationMinutes
            if minute==original.start && one.lead==original.lead {
                one.acknowledged=original.acknowledged;one.snooze=original.snooze
                one.waved=original.waved;one.weixinFire=original.weixinFire
            } else if minute.addingTimeInterval(60)<=now {one.lead = -1}
            list.append(one)
            list.sort{$0.start<$1.start}
        }
        return commit(list)
    }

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
        guard !readError else {return false}
        if list==events {return true}
        guard commit(list,edited:false) else {return false}
        didEdit?()
        return true
    }
    // The largest supported advance is 24 hours. Check neighbouring civil
    // dates too, including overnight snoozes and the short day in spring.
    private func nearby(_ now:Date)->[FlowerEvent] {
        let cal=Self.calendar
        let days=(-1...2).compactMap{ cal.date(byAdding:.day,value:$0,to:now) }
        return events.flatMap { row -> [FlowerEvent] in
            guard row.recurrence != nil else { return [row] }
            return days.compactMap { row.instance(on:$0,cal:cal) }
        }
    }
    func nextPersonal(after now:Date) -> FlowerEvent? {
        var candidates=nearby(now)
        for row in events where !row.isLive && row.recurrence != nil && row.lead>=0 {
            if let next=row.firstInstance(from:now.addingTimeInterval(Double(row.lead)*60+1)) {
                candidates.append(next)
            }
        }
        return candidates.filter { !$0.isLive && $0.lead>=0 && !$0.acknowledged && $0.fire>now }.min { $0.fire<$1.fire }
    }
    func pendingWeixin(at now:Date,since:Date) -> [CalendarReminder] {
        nearby(now).filter { !$0.isLive && $0.fire>=since && $0.weixinFire != $0.fire && $0.isDue(now) }
            .map { CalendarReminder($0) }
    }
    func due(at now:Date) -> [CalendarReminder] {
        nearby(now).filter { $0.isDue(now) }.sorted { $0.fire > $1.fire }.map { CalendarReminder($0) }
    }
    private func update(_ alarm:CalendarReminder,now:Date?,_ change:(inout FlowerEvent)->Bool)->Bool {
        guard !alarm.preview,let i=events.firstIndex(where:{$0.id==alarm.id}),
              var row=events[i].instance(on:alarm.start),
              now.map({row.isDue($0)}) ?? true, CalendarReminder(row)==alarm,change(&row) else {return false}
        var list=events
        if row.recurrence != nil {
            let key=FlowerRepeat.key(row.start)
            var states=row.records ?? [:]
            states[key]=FlowerOccurrence(acknowledged:row.acknowledged,snooze:row.snooze,waved:row.waved,weixinFire:row.weixinFire)
            list[i].records=states
        } else { list[i]=row }
        return commit(list,edited:false)
    }
    @discardableResult
    func respond(_ alarm:CalendarReminder, delay:Int, now:Date) -> Bool {
        guard [0,5,10].contains(delay) else {return false}
        return update(alarm,now:now) { row in
            row.acknowledged=delay==0
            row.snooze=delay==0 ? nil:now.addingTimeInterval(Double(delay)*60)
            return true
        }
    }
    func claimWeixin(_ alarm:CalendarReminder, now:Date) -> Bool {
        guard !alarm.isLive else {return false}
        return update(alarm,now:now) { row in
            guard row.weixinFire != alarm.fire else {return false}
            row.weixinFire=alarm.fire
            return true
        }
    }
    func claimWave(_ alarm: CalendarReminder) -> Bool {
        if alarm.preview {return true}
        return update(alarm,now:nil) { row in
            guard row.waved != alarm.fire else {return false}
            row.waved=alarm.fire
            return true
        }
    }
}
