import Foundation
import Combine

// A day is a civil date, not midnight in the time zone where a task was created.
struct GardenDay: Codable, Comparable, Hashable {
    let year, month, day: Int
    init(_ date: Date, in cal: Calendar = FlowerCalendar.calendar) {
        let parts = cal.dateComponents([.year,.month,.day], from:date)
        year = parts.year!
        month = parts.month!
        day = parts.day!
    }
    static func <(a:Self,b:Self) -> Bool {
        (a.year,a.month,a.day) < (b.year,b.month,b.day)
    }
    func date(in cal:Calendar = FlowerCalendar.calendar) -> Date? {
        guard (1...9999).contains(year), (1...12).contains(month), (1...31).contains(day),
              let noon = cal.date(from:DateComponents(year:year,month:month,day:day,hour:12)),
              GardenDay(noon,in:cal) == self else { return nil }
        return noon
    }
    func label(now:Date, in cal:Calendar = FlowerCalendar.calendar) -> String {
        let today = GardenDay(now,in:cal)
        if self == today { return "今天" }
        if let tomorrow = cal.date(byAdding:.day,value:1,to:now), self == GardenDay(tomorrow,in:cal) { return "明天" }
        return (year == today.year ? "" : "\(year) 年 ") + "\(month) 月 \(day) 日"
    }
}

enum GardenPriority: Int, Codable, CaseIterable {
    case high, normal, low
    var name:String {
        switch self { case .high: return "高"; case .normal: return "普通"; case .low: return "低" }
    }
}
struct GardenTodo: Codable, Identifiable, Equatable {
    let id: UUID
    var title: String
    var day: GardenDay
    var priority: GardenPriority
    var completed: Date?
    init(title:String, day:GardenDay, priority:GardenPriority = .normal) {
        id = UUID()
        self.title = title
        self.day = day
        self.priority = priority
    }
}

@MainActor final class GardenTodos: ObservableObject {
    static let key = "flowerTodosV1"
    private let prefs: UserDefaults
    @Published private(set) var items: [GardenTodo] = []
    @Published private(set) var problem: String?
    private(set) var locked = false
    var history=GardenHistory()

    init(prefs:UserDefaults) {
        self.prefs = prefs
        guard prefs.object(forKey:Self.key) != nil else { return }
        guard let data = prefs.data(forKey:Self.key),
              let saved = try? JSONDecoder().decode([GardenTodo].self,from:data),
              Set(saved.map(\.id)).count == saved.count,
              saved.allSatisfy({ !$0.title.isEmpty && $0.day.date() != nil }) else {
            locked = true
            problem = "暂时读不到待办，原数据已保留。"
            return
        }
        items = saved
    }
    var pending:[GardenTodo] {
        items.filter { $0.completed == nil }.sorted {
            ($0.day,$0.priority.rawValue) < ($1.day,$1.priority.rawValue)
        }
    }
    var finished:[GardenTodo] {
        items.filter { $0.completed != nil }.sorted { ($0.completed ?? .distantPast) > ($1.completed ?? .distantPast) }
    }

    // A confirmation from an old conversation must not overwrite a list edit.
    @discardableResult
    func save(_ item:GardenTodo, replacing old:GardenTodo? = nil) -> Bool {
        guard !locked else { return false }
        let title = FlowerEvent.normalized(item.title)
        guard title == item.title, !title.isEmpty, item.day.date() != nil else {
            problem = "请填写 1 至 60 字的待办标题和有效日期。"
            return false
        }
        var copy = items
        if let old {
            guard item.id == old.id, let index = copy.firstIndex(of:old) else {
                problem = "这项待办刚被改过，请在清单里重新选择。"
                return false
            }
            copy[index] = item
        } else {
            guard !items.contains(where: { $0.id == item.id }) else { return false }
            copy.append(item)
        }
        if item.completed == nil && items.contains(where: {
            $0.id != item.id && $0.completed == nil && $0.title == item.title && $0.day == item.day
        }) {
            problem = "这一天已经有同名待办了。"
            return false
        }
        return commit(copy)
    }
    // Validate the complete batch before a single write and one undo step.
    func buy(_ rows:[GardenTodo],now:Date)->Bool {
        guard !locked,(1...12).contains(rows.count),let day=rows.first?.day,day>=GardenDay(now),
              day.date() != nil,Set(rows.map(\.title)).count==rows.count,
              Set((items+rows).map(\.id)).count==items.count+rows.count,
              rows.allSatisfy({$0.completed==nil && $0.day==day && $0.title.hasPrefix("买") &&
                      $0.title.count>1 && FlowerEvent.normalized($0.title)==$0.title}),
              Set(pending.filter{$0.day==day}.map(\.title)).isDisjoint(with:rows.map(\.title)) else {return false}
        return commit(items+rows)
    }
    func toggle(_ old:GardenTodo, now:Date = Date()) {
        var item = old
        item.completed = old.completed == nil ? now : nil
        save(item,replacing:old)
    }
    func postpone(_ old:GardenTodo, now:Date = Date()) {
        let cal = FlowerCalendar.calendar
        guard let base = max(GardenDay(now),old.day).date(),
              let next = cal.date(byAdding:.day,value:1,to:base) else { return }
        var item = old
        item.day = GardenDay(next)
        save(item,replacing:old)
    }
    func change(_ old:GardenTodo, priority:GardenPriority) {
        var item = old
        item.priority = priority
        save(item,replacing:old)
    }
    @discardableResult
    func remove(_ old:GardenTodo) -> Bool {
        guard let index = items.firstIndex(of:old), !locked else { return false }
        var copy = items
        copy.remove(at:index)
        return commit(copy)
    }
    @discardableResult func carry(_ expected:[GardenTodo],today:GardenDay,now:Date)->Bool {
        guard !locked, !expected.isEmpty, GardenDay(now)==today, pending.filter({$0.day<=today})==expected,
              let d=FlowerCalendar.calendar.date(byAdding:.day,value:1,to:now) else {return false}
        let tomorrow=GardenDay(d)
        let titles=expected.map(\.title)
        let other=pending.filter{$0.day==tomorrow}.map(\.title)
        guard Set(titles+other).count==titles.count+other.count else {return false}
        let ids=Set(expected.map(\.id))
        var copy=items
        for i in copy.indices where ids.contains(copy[i].id) {copy[i].day=tomorrow}
        return commit(copy)
    }
    func restore(_ list:[GardenTodo])->Bool { !locked && commit(list,edited:false) }
    private func commit(_ list:[GardenTodo],edited:Bool=true) -> Bool {
        guard let data = try? JSONEncoder().encode(list) else { problem = "待办保存失败，请重试。"; return false }
        prefs.set(data,forKey:Self.key)
        problem = nil
        let old=items
        items = list
        if edited,old != list {
            let prior=Dictionary(uniqueKeysWithValues:old.map{($0.id,$0)})
            let after=Dictionary(uniqueKeysWithValues:list.map{($0.id,$0)})
            let a=old.first{after[$0.id] != $0}
            let changed=list.filter{prior[$0.id] != $0}
            let b=changed.first
            let completed=a?.completed==nil && b?.completed != nil
            let postponed=a.map{old in b.map{$0.day>old.day} ?? false} ?? false
            let count=changed.count
            let detail=a==nil ? "添加待办":b==nil ? "删除待办":completed ? "完成待办":postponed ? "延期待办":"修改待办"
            let title=count>1 ? "\(count) 项待办":(a?.title ?? b?.title ?? "待办")
            history.record(title,detail,cue:completed ? .done:postponed ? .pout:.note) { [weak self] in
                guard let self,self.items==list else {return false}
                return self.commit(old,edited:false)
            }
        }
        return true
    }
}
