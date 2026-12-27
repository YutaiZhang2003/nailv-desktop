import Foundation

enum Activity: String, CaseIterable {
    case wake, startWork, finish, care, sleep

    // Keep the full activity names in the schedule and in WeChat. The card has
    // a shorter heading and a full sentence so it fits the small desktop panel.
    var spec: (hour:Int, minute:Int, weekdaysOnly:Bool, title:String, heading:String, message:String, reply:String) {
        switch self {
        case .wake:
            return (7,30,false,"起床","起床","早安，该起床啦！","早安，祝你今天顺顺利利！")
        case .startWork:
            return (8,30,true,"上班","上班","该上班啦，祝你今天顺顺利利！","好，祝你上班顺利！")
        case .finish:
            return (18,0,true,"下班","下班","到下班时间啦，今天也辛苦了！","好，下班啦，路上小心！")
        case .care:
            return (22,0,false,"放松","放松","早点放下屏幕，休息一下吧！","给自己留一点空闲吧！")
        case .sleep:
            return (23,0,false,"睡觉","睡觉","该睡觉啦，晚安，做个好梦！","晚安，明天见！")
        }
    }
    var frequency: String { spec.weekdaysOnly ? "周一至周五" : "每天" }
    var weekdays: [Int] { spec.weekdaysOnly ? [2,3,4,5,6] : [1,2,3,4,5,6,7] }
}

struct ReminderNotice: Equatable {
    let activity: Activity
    let scheduled: Date
    let fire: Date
    var preview = false
    var clock: String { ReminderSchedule.clock(fire) }
    var message: String {
        fire == scheduled ? activity.spec.message : "再提醒一下，该" + activity.spec.title + "啦！"
    }
}

struct ReminderRule:Equatable {
    let activity: Activity
    fileprivate(set) var enabled: Bool
    fileprivate(set) var hour: Int
    fileprivate(set) var minute: Int
    fileprivate var acknowledged: Date?
    fileprivate var delayedFrom: Date?
    fileprivate var delayedUntil: Date?
    fileprivate var wavedFor: Date?
    // A single local day, separate from the weekly enable/disable switch.
    fileprivate var quietDay:Int?

    fileprivate init(_ activity:Activity, saved:[String:Any], now:Date) {
        self.activity = activity
        enabled = saved["enabled"] as? Bool ?? false
        hour = min(23,max(0,saved["hour"] as? Int ?? activity.spec.hour))
        minute = min(59,max(0,saved["minute"] as? Int ?? activity.spec.minute))
        acknowledged = saved["acknowledged"] as? Date
        delayedFrom = saved["delayedFrom"] as? Date
        delayedUntil = saved["delayedUntil"] as? Date
        wavedFor = saved["wavedFor"] as? Date
        quietDay = saved["quietDay"] as? Int
        // Installing during the day must not send earlier, newly added reminders.
        if saved.isEmpty && scheduled(on:now).addingTimeInterval(60) <= now {
            acknowledged = scheduled(on:now)
        }
    }
    fileprivate var record: [String:Any] {
        var d: [String:Any] = ["id":activity.rawValue,"title":activity.spec.title,
            "enabled":enabled,"hour":hour,"minute":minute,"weekdays":activity.weekdays]
        d["acknowledged"] = acknowledged
        d["delayedFrom"] = delayedFrom
        d["delayedUntil"] = delayedUntil
        d["wavedFor"] = wavedFor
        d["quietDay"] = quietDay
        return d
    }
    var timeLabel: String { String(format:"%02d:%02d",hour,minute) }
    var label: String { timeLabel+"　"+activity.spec.title+" · "+activity.frequency }
    fileprivate static func localDay(_ day:Date)->Int {
        let p=ReminderSchedule.calendar.dateComponents([.year,.month,.day],from:day)
        return (p.year ?? 0)*10000+(p.month ?? 0)*100+(p.day ?? 0)
    }
    func runs(on day:Date) -> Bool {
        enabled && quietDay != Self.localDay(day) && activity.weekdays.contains(ReminderSchedule.calendar.component(.weekday,from:day))
    }
    func scheduled(on day:Date) -> Date {
        ReminderSchedule.calendar.date(bySettingHour:hour,minute:minute,second:0,of:day)!
    }
    fileprivate func occurrence(on day:Date) -> ReminderNotice {
        let start = scheduled(on:day)
        let fire = delayedFrom == start ? (delayedUntil ?? start) : start
        return ReminderNotice(activity:activity,scheduled:start,fire:fire)
    }
    fileprivate mutating func reset(now:Date) {
        delayedFrom = nil
        delayedUntil = nil
        wavedFor = nil
        let today = scheduled(on:now)
        acknowledged = today < now ? today : nil
    }
}

final class ReminderSchedule {
    var history=GardenHistory()
    static let key = "dailySchedule"
    static var calendar: Calendar {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = .autoupdatingCurrent
        return cal
    }
    private var timeZoneID = TimeZone.autoupdatingCurrent.identifier
    private let prefs: UserDefaults
    let readOnly:Bool
    static func validRecord(_ dict:[String:Any])->Bool {
        guard let rows=dict["entries"] as? [[String:Any]],
              rows.count==Set(rows.compactMap{$0["id"] as? String}).count else {return false}
        return rows.allSatisfy { entry in
            guard let name=entry["id"] as? String,Activity(rawValue:name) != nil,
                  let h=entry["hour"] as? Int,(0...23).contains(h),
                  let m=entry["minute"] as? Int,(0...59).contains(m),
                  entry["enabled"] is Bool else {return false}
            return true
        }
    }
    private(set) var wave: Bool
    private(set) var rules: [ReminderRule]

    init(prefs:UserDefaults, now:Date = Date()) {
        self.prefs = prefs
        let saved = prefs.dictionary(forKey:Self.key) ?? [:]
        let invalid=prefs.object(forKey:Self.key) != nil && !Self.validRecord(saved)
        readOnly=invalid
        let rows = invalid ? []:(saved["entries"] as? [[String:Any]] ?? [])
        wave = saved["wave"] as? Bool ?? true
        rules = Activity.allCases.map { kind in
            let values = rows.first { ($0["id"] as? String) == kind.rawValue }
            return ReminderRule(kind,saved:values ?? [:],now:now)
        }.sorted { ($0.hour,$0.minute) < ($1.hour,$1.minute) }
        if let previous = saved["timeZone"] as? String { timeZoneID = previous }
        refreshTimeZone(now:now)
        if rows.count != rules.count { save() }
    }
    // Keep local wall-clock choices when travelling, and discard a stale snooze.
    func refreshTimeZone(now:Date) {
        let updated = Self.calendar.timeZone.identifier
        guard updated != timeZoneID else { return }
        timeZoneID = updated
        for i in rules.indices {
            rules[i].reset(now:now)
            rules[i].wavedFor = nil
        }
        save()
    }
    private func save() {
        guard !readOnly else {return}
        rules.sort { ($0.hour,$0.minute) < ($1.hour,$1.minute) }
        prefs.set(["wave":wave,"timeZone":timeZoneID,
                   "entries":rules.map(\.record)] as [String:Any], forKey:Self.key)
    }
    private func index(_ kind:Activity) -> Int { rules.firstIndex { $0.activity == kind }! }
    subscript(kind:Activity) -> ReminderRule { rules[index(kind)] }
    var enabled: Bool { rules.contains { $0.enabled } }
    static func clock(_ date:Date) -> String {
        let c = calendar.dateComponents([.hour,.minute],from:date)
        return String(format:"%02d:%02d",c.hour!,c.minute!)
    }
    @discardableResult
    func changeTime(_ kind:Activity, hour:Int, minute:Int, now:Date) -> Bool {
        guard !readOnly,(0...23).contains(hour), (0...59).contains(minute),
              !rules.contains(where:{ $0.activity != kind && $0.hour == hour && $0.minute == minute }) else { return false }
        let i = index(kind)
        if hour == rules[i].hour && minute == rules[i].minute { return true }
        let before=rules[i]
        rules[i].hour = hour
        rules[i].minute = minute
        rules[i].reset(now:now)
        save()
        recordChange(before)
        return true
    }
    func setEnabled(_ kind:Activity, _ on:Bool, now:Date) {
        let i = index(kind)
        guard !readOnly,rules[i].enabled != on else { return }
        let before=rules[i]
        rules[i].enabled = on
        rules[i].reset(now:now)
        save()
        recordChange(before)
    }
    private func recordChange(_ old:ReminderRule) {
        let after=self[old.activity]
        history.record(old.activity.spec.title,"修改日常提醒") { [weak self] in
            guard let self,self[old.activity]==after,
                  !self.rules.contains(where:{$0.activity != old.activity && $0.timeLabel==old.timeLabel}) else {return false}
            self.rules[self.index(old.activity)]=old
            self.save()
            return true
        }
    }
    func restore(_ data:[String:Any],now:Date) {
        guard !readOnly,Self.validRecord(data) else {return}
        let saved=data["entries"] as? [[String:Any]] ?? []
        wave=data["wave"] as? Bool ?? true
        rules=Activity.allCases.map { kind in
            ReminderRule(kind,saved:saved.first{($0["id"] as? String)==kind.rawValue} ?? [:],now:now)
        }
        timeZoneID=data["timeZone"] as? String ?? Self.calendar.timeZone.identifier
        refreshTimeZone(now:now)
        save()
    }
    func toggleWave() { if !readOnly {wave.toggle(); save()} }

    func workAlerts(_ now:Date)->[ReminderRule] {
        rules.filter{$0.activity.spec.weekdaysOnly && $0.runs(on:now) && $0.acknowledged != $0.scheduled(on:now) &&
            ($0.occurrence(on:now).fire>=now || due(at:now)?.activity==$0.activity)}
    }
    func quietWorkday(_ expected:[ReminderRule],now:Date)->Bool {
        guard !readOnly,!expected.isEmpty,workAlerts(now)==expected else {return false}
        let day=ReminderRule.localDay(now)
        for rule in expected {rules[index(rule.activity)].quietDay=day}
        save()
        let after=expected.map{self[$0.activity]}
        history.record("今天的上班和下班提醒","暂停工作提醒") { [weak self] in
            guard let self,expected.map({self[$0.activity]})==after else {return false}
            for rule in expected {self.rules[self.index(rule.activity)]=rule}
            self.save()
            return true
        }
        return true
    }

    // Select the current time slot BEFORE checking acknowledgement or snooze.
    // Finishing a later item cannot uncover an earlier missed one on wake.
    func due(at now:Date) -> ReminderNotice? {
        for rule in rules.reversed() where rule.runs(on:now) {
            let item = rule.occurrence(on:now)
            if item.scheduled > now { continue }
            let lifetime:TimeInterval = rule.activity == .finish ? 7200 : 3600
            guard item.scheduled != rule.acknowledged, item.fire <= now,
                  now.timeIntervalSince(item.fire) < lifetime else { return nil }
            return item
        }
        // Only an explicit snooze may carry over past midnight.
        for rule in rules where rule.enabled {
            if let item = overnight(rule,now:now), item.fire <= now { return item }
        }
        return nil
    }
    private func overnight(_ rule:ReminderRule, now:Date) -> ReminderNotice? {
        guard let start = rule.delayedFrom, let fire = rule.delayedUntil,
              start != rule.acknowledged, !Self.calendar.isDate(start,inSameDayAs:now),
              Self.calendar.isDate(fire,inSameDayAs:now), now.timeIntervalSince(fire) < 3600 else { return nil }
        return ReminderNotice(activity:rule.activity,scheduled:start,fire:fire)
    }
    func next(after now:Date, only kind:Activity? = nil) -> ReminderNotice? {
        let active = rules.filter { $0.enabled && (kind == nil || $0.activity == kind) }
        guard !active.isEmpty else { return nil }
        var soonest = active.compactMap { overnight($0,now:now) }
            .filter { $0.fire > now }.min { $0.fire < $1.fire }
        for offset in 0...7 {
            let day = Self.calendar.date(byAdding:.day,value:offset,to:now)!
            for rule in active where rule.runs(on:day) {
                let item = rule.occurrence(on:day)
                if item.scheduled != rule.acknowledged, item.fire > now,
                   soonest == nil || item.fire < soonest!.fire { soonest = item }
            }
            if let soonest, Self.calendar.isDate(soonest.fire,inSameDayAs:day) { return soonest }
        }
        return soonest
    }
    func nextLabel(at now:Date, only kind:Activity? = nil) -> String {
        guard let item = next(after:now,only:kind) else { return "提醒已关闭" }
        let c = Self.calendar.dateComponents([.month,.day,.weekday],from:item.fire)
        let names = ["日","一","二","三","四","五","六"]
        let date = Self.calendar.isDate(now,inSameDayAs:item.fire) ? "今天" :
            "\(c.month!) 月 \(c.day!) 日 周\(names[c.weekday!-1])"
        return "下次　\(date) \(item.clock)　\(item.activity.spec.title)"
    }
    // A snooze may not cover the following activity. Return that activity to
    // explain the conflict in chat instead of promising an obsolete reminder.
    @discardableResult
    func respond(_ notice:ReminderNotice, delay:Int, now:Date) -> ReminderNotice? {
        guard !notice.preview, due(at:now) == notice, [0,5,10].contains(delay) else { return nil }
        let i = index(notice.activity)
        let until = now.addingTimeInterval(TimeInterval(delay*60))
        let conflict = delay == 0 ? nil : next(after:now).flatMap { $0.fire <= until ? $0 : nil }
        if delay == 0 || conflict != nil {
            rules[i].acknowledged = notice.scheduled
            rules[i].delayedFrom = nil
            rules[i].delayedUntil = nil
        } else {
            rules[i].delayedFrom = notice.scheduled
            rules[i].delayedUntil = until
        }
        save()
        return conflict
    }
    func claimWave(_ notice:ReminderNotice) -> Bool {
        guard wave else { return false }
        if notice.preview { return true }
        let i = index(notice.activity)
        guard rules[i].wavedFor != notice.fire else { return false }
        rules[i].wavedFor = notice.fire
        save()
        return true
    }
}
