import Foundation

// One anchor in local civil time. A series never grows a row for each future date.
struct FlowerRepeat: Codable, Equatable {
    enum Kind:String,Codable,CaseIterable,Identifiable {
        case daily="每天",alternate="隔天",work="周一至周五",weekend="周末",weekly="每周",monthly="每月",monthEnd="每月最后一天"
        var id:Self {self}
    }
    var kind:Kind
    var anchor:GardenDay
    var hour:Int
    var minute:Int
    var weekdays:[Int] = []   // ISO, Monday = 1
    var until:GardenDay?
    static let names=["一","二","三","四","五","六","日"]

    init(_ kind:Kind,start:Date,weekdays:[Int]=[],until:GardenDay?=nil,cal:Calendar = FlowerCalendar.calendar) {
        self.kind=kind
        anchor=GardenDay(start,in:cal)
        self.hour=cal.component(.hour,from:start)
        self.minute=cal.component(.minute,from:start)
        self.weekdays=kind == .weekly ? (weekdays.isEmpty ? [Self.weekday(start,cal)] : Array(Set(weekdays)).sorted()) : []
        self.until=until
    }
    static func weekday(_ date:Date,_ cal:Calendar)->Int { (cal.component(.weekday,from:date)+5)%7+1 }
    var valid:Bool {
        anchor.date() != nil && (0...23).contains(hour) && (0...59).contains(minute)
        && (kind != .weekly || !weekdays.isEmpty) && weekdays.allSatisfy { (1...7).contains($0) }
        && (until.map { $0.date() != nil && $0>=anchor } ?? true)
    }
    var label:String {
        switch kind {
        case .monthly:return "每月 \(anchor.day) 日"
        case .weekly:return "每周"+weekdays.compactMap { (1...7).contains($0) ? Self.names[$0-1] : nil }.joined(separator:"、")
        default:return kind.rawValue
        }
    }
    var summary:String {
        var s=label
        if kind == .monthly && anchor.day>28 {s+="（无该日则跳过）"}
        if let until { s+=" · 至 \(until.year)/\(until.month)/\(until.day)" }
        return s
    }
    func on(_ day:Date,cal:Calendar = FlowerCalendar.calendar)->Date? {
        let d=GardenDay(day,in:cal)
        guard d>=anchor, until.map({d <= $0}) ?? true else {return nil}
        switch kind {
        case .daily: break
        case .alternate:
            guard let first=anchor.date(in:cal), let index=cal.dateComponents([.day],from:cal.startOfDay(for:first),to:cal.startOfDay(for:day)).day,
                  index % 2 == 0 else {return nil}
        case .work: guard Self.weekday(day,cal)<=5 else {return nil}
        case .weekend:guard Self.weekday(day,cal)>5 else {return nil}
        case .weekly:guard weekdays.contains(Self.weekday(day,cal)) else {return nil}
        case .monthly:guard d.day==anchor.day else {return nil}
        case .monthEnd:guard d.day == cal.range(of:.day,in:.month,for:day)?.count else {return nil}
        }
        // Spring-forward shifts a missing time by the gap, autumn fires only once.
        guard let start=cal.date(from:DateComponents(year:d.year,month:d.month,day:d.day,hour:hour,minute:minute)),
              GardenDay(start,in:cal)==d else {return nil}
        return start
    }
    func first(onOrAfter date:Date,cal:Calendar = FlowerCalendar.calendar,skipping:Set<Int> = [])->Date? {
        guard let first=anchor.date(in:cal) else {return nil}
        var day=cal.startOfDay(for:max(date,first))
        // Consecutive monthly occurrences are at most two months apart.
        let maxGap = kind == .monthly ? 64 : (kind == .monthEnd ? 32 : 8)
        for _ in 0..<(maxGap*(skipping.count+1)+2) {
            if let until, GardenDay(day,in:cal)>until {return nil}
            if let instant=on(day,cal:cal), instant>=date, !skipping.contains(Self.key(day,cal)) {return instant}
            guard let next=cal.date(byAdding:.day,value:1,to:day) else {return nil}
            day=next
        }
        return nil
    }
    static func key(_ date:Date,_ cal:Calendar = FlowerCalendar.calendar)->Int {
        let day=GardenDay(date,in:cal)
        return day.year*10000+day.month*100+day.day
    }
}

struct FlowerOccurrence:Codable,Equatable {
    var skipped=false
    var acknowledged=false
    var snooze:Date?
    var waved:Date?
    var weixinFire:Date?
}
