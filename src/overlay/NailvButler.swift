import Foundation
import Combine

struct ButlerLine:Identifiable {
    let id = UUID()
    let order = DispatchTime.now().uptimeNanoseconds
    let fromMe:Bool
    let text:String
    var provider:String?
    var draft=false

    // A presentation-only merge. Only FlowerChat's private history can be sent.
    static func transcript(local:[Self],ai:[Self])->[Self] {
        (local+ai).sorted { $0.order < $1.order }
    }
}

enum ButlerPlan:Equatable {
    case undo(GardenChange)
    case carry([GardenTodo],GardenDay)
    case event(FlowerEvent)
    case revise(FlowerEvent,FlowerEvent)
    case removeEvent(FlowerEvent)
    case skip(FlowerEvent)
    case add(GardenTodo)
    case edit(GardenTodo,GardenTodo)
    case removeTask(GardenTodo)
    case routine(Activity,old:String,enabled:Bool,hour:Int,minute:Int)

    var verb:String {
        switch self {
        case .undo:return "撤销上一步"
        case .carry:return "延期到明天"
        case .event:return "添加提醒"
        case .revise:return "修改日程"
        case .removeEvent(let item):return item.recurrence == nil ? "删除日程":"删除整组日程"
        case .skip:return "跳过本次"
        case .removeTask:return "删除待办"
        case .routine:return "修改日常提醒"
        case .add:return "添加待办"
        case .edit(let old,let item):
            if item.completed != nil { return "标记完成" }
            if old.title != item.title { return "修改待办" }
            return old.priority != item.priority ? "调整优先级" : "调整日期"
        }
    }
    var title:String {
        switch self {
        case .undo(let step):return step.title
        case .carry(let items,_):return "\(items.count) 项未完成待办"
        case .event(let item),.revise(_,let item),.removeEvent(let item),.skip(let item):return item.title
        case .add(let item),.edit(_,let item),.removeTask(let item):return item.title
        case .routine(let kind,_,_,_,_):return kind.spec.title
        }
    }
    func subtitle(in cal:Calendar) -> String {
        func display(_ d:GardenDay) -> String { "\(d.year) 年 \(d.month) 月 \(d.day) 日" }
        switch self {
        case .undo(let step):return "撤销「"+step.detail+"」· 已发出的通知无法收回"
        case .carry(let items,_):return items.prefix(3).map(\.title).joined(separator:"、")+(items.count>3 ? " 等":"")
        case .event(let item),.revise(_,let item),.removeEvent(let item),.skip(let item):
            let when=display(GardenDay(item.start,in:cal))+"  "+ReminderSchedule.clock(item.start)+" · "+FlowerEvent.label(item.lead)
            return item.recurrence.map { $0.summary+"\n"+when } ?? when
        case .add(let item),.edit(_,let item),.removeTask(let item):
            return display(item.day)+" · "+item.priority.name+"优先级"
        case .routine(let kind,let old,let enabled,let hour,let minute):
            return kind.frequency+" · "+old+" → "+String(format:"%02d:%02d",hour,minute)+(enabled ? "":" · 保持关闭")
        }
    }
}

private struct ButlerDraft {
    var todo = false
    var title = ""
    var time = ButlerTime()
    var repeating:ButlerRepeat?
    var priority = GardenPriority.normal
}

// Only this session keeps the dialogue. The persistent boundaries are the
// local task list and FlowerCalendar.save, shared with the calendar editor.
@MainActor final class NailvButler:ObservableObject {
    let diary:FlowerCalendar
    let todos:GardenTodos
    let schedule:ReminderSchedule
    private let fromWeixin:Bool
    @Published private(set) var lines:[ButlerLine] = []
    @Published private(set) var proposal:ButlerPlan?
    @Published private var draft:ButlerDraft?
    @Published private(set) var today = GardenDay(Date())
    @Published var focusRequest = 0
    @Published var memoryRequest = 0
    func invalidateDraft() {
        guard inProgress else {return}
        resetDraft()
        say("刚刚恢复了本机备份。请重新核对日程，原草稿没有写入。")
    }
    var hotKeyAvailable = true
    var onRoutineChange:(()->Void)?
    private var zone = FlowerCalendar.calendar.timeZone.identifier
    var inProgress:Bool { draft != nil || proposal != nil }

    init(diary:FlowerCalendar, todos:GardenTodos, schedule:ReminderSchedule, fromWeixin:Bool = false) {
        self.fromWeixin=fromWeixin
        self.diary = diary
        self.todos = todos
        self.schedule = schedule
        todos.history=diary.history
        schedule.history=diary.history
    }

    func refresh(now:Date = Date()) {
        let current = FlowerCalendar.calendar.timeZone.identifier
        today = GardenDay(now)
        if current != zone {
            zone = current
            if inProgress {
                resetDraft()
                say("Mac 时区换了。刚才的草稿没有保存，请按新的本地时间再说一次。")
            }
        }
    }
    private func say(_ text:String, mine:Bool = false) {
        lines.append(ButlerLine(fromMe:mine,text:text))
        if lines.count > 60 { lines.removeFirst(lines.count-60) }
    }
    private func resetDraft() { draft=nil; proposal=nil }
    func clear() { lines=[]; resetDraft() }
    // The phone only keeps its short-lived proposal, not a second transcript.
    func takeReply() -> String {
        defer { lines.removeAll() }
        return lines.last(where:{ !$0.fromMe })?.text ?? ""
    }
    func reportPlanning(_ question:String, result:String) {
        say(question,mine:true)
        say(result)
    }
    func cancel() {
        resetDraft()
        say("好，刚才那项不保存。")
    }

    func confirm(now:Date = Date()) {
        refresh(now:now)
        guard let plan = proposal else { return }
        resetDraft()
        let previous=diary.history.phone
        diary.history.phone=fromWeixin
        defer {diary.history.phone=previous}
        switch plan {
        case .undo(let step):
            guard diary.history.undo(step.id,fromPhone:fromWeixin) else {say("内容已经变动，未撤销。请核对最新日程。");return}
            onRoutineChange?()
            say("已撤销「"+step.detail+"」。")
        case .carry(let rows,let day):
            guard todos.carry(rows,today:day,now:now) else {say("待办已变动、日期已变或明天有同名待办。没有移动，请重新核对。");return}
            say("已把 \(rows.count) 项待办移到明天。说「撤销」可以恢复。")
        case .event(let item), .revise(_,let item):
            let old:FlowerEvent?
            if case .revise(let snapshot,_) = plan { old=snapshot } else { old=nil }
            guard item.start > now, item.lead < 0 || item.planned > now else {
                say("提醒时间已经过了，请重新告诉我时间。");return
            }
            if let old, !diary.isCurrent(old) {
                say("这条日程刚被修改或删除了，请重新查看后再操作。");return
            }
            guard !diary.events(on:item.start).contains(where:{ $0.id != item.id && $0.start == item.start && $0.title == item.title && !$0.isLive }) else {
                say("同一时间已经有「\(item.title)」了，没有重复添加。");return
            }
            guard diary.save(item,now:now,replacing:old,select:!fromWeixin) else {
                say("花店日历暂时无法写入，请在日历里检查一下。");return
            }
            say((old == nil ? "记好啦" : "改好啦")+"，\(GardenDay(item.start).label(now:now)) \(ReminderSchedule.clock(item.start))「\(item.title)」· \(item.recurrenceNote)\(FlowerEvent.label(item.lead))。")
        case .skip(let old):
            guard diary.except(old,now:now) else {say("日程已变动，请重新查看。");return}
            say("已跳过本次「"+old.title+"」，之后仍会照常提醒。")
        case .removeEvent(let old):
            guard diary.remove(old.id,matching:old) else {say("日程已变动或无法保存，请重新查看。");return}
            say("已从花店日历删除「\(old.title)」。")
        case .routine(let kind,let old,let enabled,let hour,let minute):
            guard schedule[kind].timeLabel==old, schedule[kind].enabled==enabled else {
                say("这项日常提醒刚被改过了。请重新查看。");return
            }
            guard schedule.changeTime(kind,hour:hour,minute:minute,now:now) else {
                say("这个时间已有其他日常提醒，请换个时间。");return
            }
            onRoutineChange?()
            say("「"+kind.spec.title+"」已改到"+kind.frequency+" "+schedule[kind].timeLabel+(enabled ? "。":"，仍保持关闭。"))
        case .removeTask(let old):
            guard todos.remove(old) else {say("待办已变动或无法保存，请重新查看。");return}
            say("已从待办清单删除「\(old.title)」。")
        case .add(let item):
            guard todos.save(item) else {say(todos.problem ?? "没有保存成功，请再试一次。");return}
            say("「\(item.title)」已经放进待办，做完记得打个勾。")
        case .edit(let old,let item):
            var change = item
            if item.completed != nil { change.completed=now }
            guard todos.save(change,replacing:old) else {say(todos.problem ?? "待办变动了，请重新选择。");return}
            if item.completed != nil { say("「\(item.title)」完成啦，辛苦了！") }
            else { say("「\(item.title)」已经改好，\(item.day.label(now:now))，\(item.priority.name)优先级。") }
        }
    }

    private func agenda(_ day:Date,now:Date) {
        var rows = diary.events(on:day).filter{ !fromWeixin || !$0.isLive }.map { ($0.start, ($0.isLive ? "直播 · " : $0.recurrenceNote)+$0.title) }
        for rule in schedule.rules where rule.runs(on:day) {
            rows.append((rule.scheduled(on:day),rule.activity.spec.title))
        }
        var text = rows.sorted{$0.0<$1.0}.map{ReminderSchedule.clock($0.0)+"  "+$0.1}
        let when = GardenDay(day)
        let tasks = todos.pending.filter{ $0.day == when || (when == today && $0.day < today) }
        text += tasks.map{($0.day < when ? "未完成 · " : "待办 · ")+$0.title}
        if diary.readError { text.append("花店日历暂时无法读取。") }
        if todos.locked { text.append("待办暂时无法读取。") }
        let word = when.label(now:now)
        say(text.isEmpty ? word+"还没有安排。":word+"的安排\n"+text.joined(separator:"\n"))
    }

    private func list(now:Date) {
        if todos.locked { say("暂时读不到待办，原数据已保留。");return }
        let rows = todos.pending
        guard !rows.isEmpty else {say("清单空空的，试试「待办 买菜」。");return}
        let labels = rows.prefix(12).map { item in
            (item.priority == .high ? "★ " : "· ")+item.title+"  ·  "+item.day.label(now:now)
        }
        say("还有 \(rows.count) 项待办\n"+labels.joined(separator:"\n")+(rows.count > 12 ? "\n其余的在「待办」里查看。":""))
    }

    private func priority(_ s:inout String) -> GardenPriority? {
        guard let rank = s.takePhrase("高优先级|优先级高|紧急|低优先级|优先级低|普通优先级|中优先级")?.first else {return nil}
        if rank.contains("低") { return .low }
        if rank.contains("高") || rank == "紧急" { return .high }
        return .normal
    }

    // Resolve by exact title. Both channels review the same snapshot and ID.
    private func editIfRequested(_ command:String,now:Date) throws -> Bool {
        enum Change {
            case finish, remove, rename(String), move(String), rank(GardenPriority)
        }
        let cal = FlowerCalendar.calendar
        var s=command
        _ = s.takePhrase("^(?:请)?(?:帮我)?(?:把|将)?[ ]*")
        // Only an explicit fixed-rule request may change a recurring time.
        if let edit=s.takePhrase("^日常提醒[ :]*(.+?)(?:改到|改成|改为|调整到) *([0-9]{1,2}):([0-9]{2})$") {
            let name=edit[1].butlerTrimmed
            guard let rule=schedule.rules.first(where:{ $0.activity.spec.title==name }),
                  let hour=Int(edit[2]),let minute=Int(edit[3]),hour<24,minute<60 else {
                throw ButlerQuestion("请用日常提醒的完整名称和 24 小时制时间，比如「把日常提醒 起床改到 07:45」。")
            }
            proposal = .routine(rule.activity,old:rule.timeLabel,enabled:rule.enabled,hour:hour,minute:minute)
            say("这会修改重复日程，请核对新的提醒时间。")
            return true
        }
        if s.hasPrefix("日常提醒") {throw ButlerQuestion("只改固定时间时，请说「把日常提醒 起床改到 07:45」。")}
        if s.takePhrase("^(?:跳过下次|跳过这次|跳过本次|跳过)(?:日程|提醒)?[ :]*") != nil {
            let matches=diary.personalMatches(s.butlerTrimmed,from:now).filter{$0.recurrence != nil}
            guard matches.count==1 else {throw ButlerQuestion("请用完整的重复日程名称，或在日历里选择要跳过的那一天。")}
            proposal = .skip(matches[0])
            draft=nil
            say("只跳过接下来这一次，其他日期不变。")
            return true
        }
        let change:Change
        if s.takePhrase("^(?:删除|移除|取消)(?:这条|这个|一个)?[ ]*") != nil {
            change = .remove
        } else if s.takePhrase("^(?:标记完成|完成了?|做完了?)|(?:标记为已?完成|标为已?完成|做完了|已完成|完成了)$") != nil {
            change = .finish
        } else if let edit=s.takePhrase("^(.+?)(?:设为|改成|改为)(高优先级|普通优先级|中优先级|低优先级)$") {
            s=edit[1]
            var word=edit[2]
            change = .rank(priority(&word) ?? .normal)
        } else if let edit=s.takePhrase("^(.+?)(?:改名为|重命名为|改名叫)(.+)$") {
            s=edit[1]
            let title=edit[2].butlerTrimmed
            guard !title.isEmpty, title.count<=60 else { throw ButlerQuestion("新标题请写 1 至 60 个字。") }
            change = .rename(FlowerEvent.normalized(title))
        } else if let edit=s.takePhrase("^(.+?)(?:推迟|挪|延期|延后|移|改|调整)到(.+)$") {
            s=edit[1]
            change = .move(edit[2].butlerTrimmed)
        } else { return false }

        let whole=s.takePhrase("^(?:整组日程|重复日程|整组提醒)[ :]*") != nil
        var taskOnly=false, eventOnly=whole
        switch change {
        case .finish,.rank: taskOnly=true
        default: break
        }
        if s.takePhrase("^(?:待办事项|待办)[ :]*") != nil { taskOnly=true }
        else if s.takePhrase("^(?:日历事件|日程|提醒)[ :]*") != nil { eventOnly=true }
        let name=s.butlerTrimmed.trimmingCharacters(in:CharacterSet(charactersIn:"「」“”"))
        guard !name.isEmpty else { throw ButlerQuestion("请告诉我完整名称，比如「删除待办 买菜」。") }
        let tasks = eventOnly ? [] : todos.pending.filter { $0.title == name }
        let events = taskOnly ? [] : diary.personalMatches(name,from:now).filter { !whole || $0.recurrence != nil }
        guard tasks.count + events.count == 1 else {
            if events.isEmpty && tasks.isEmpty {
                throw ButlerQuestion("没有找到「\(name)」。请用完整标题，或先查「日程」「待办」。")
            }
            if tasks.count==1 && events.count==1 {
                throw ButlerQuestion("日程和待办都有「\(name)」，请在名称前加上「日程」或「待办」。")
            }
            throw ButlerQuestion("同名记录有好几条，请在 Mac 上按日期选择。")
        }
        if let old=tasks.first {
            var item=old
            switch change {
            case .remove:break
            case .finish:item.completed=now
            case .rename(let title):item.title=title
            case .rank(let rank):item.priority=rank
            case .move(var text):
                var when=ButlerTime()
                try when.read(&text,now:now,cal:cal)
                guard let day=when.day, day>=today, !when.hasTime, when.lead==0, text.isEmpty else {
                    throw ButlerQuestion("待办按天安排，可以说「把取快递推迟到明天」。")
                }
                item.day=day
            }
            if case .remove=change { proposal = .removeTask(old) } else { proposal = .edit(old,item) }
        } else if let old=events.first {
            if old.recurrence != nil {
                guard whole else {throw ButlerQuestion("这是重复日程。可说「跳过下次 "+name+"」或「删除重复日程 "+name+"」，调整时间请在日历里选择范围。")}
                if case .move=change {throw ButlerQuestion("修改重复时间请在花店日历里选「仅这次」或「整组」。")}
            }
            switch change {
            case .remove:proposal = .removeEvent(old)
            case .rename(let title):
                var item=old
                item.title=title
                proposal = .revise(old,item)
            case .move(var text):
                var when=ButlerTime()
                when.day=GardenDay(old.start,in:cal)
                when.lead=old.lead
                try when.read(&text,now:now,cal:cal)
                guard text.isEmpty else { throw ButlerQuestion("请指定新的时间，比如「把日程 散步改到明天 19:30」。") }
                if !when.hasTime {
                    when.hour=cal.component(.hour,from:old.start)
                    when.minute=cal.component(.minute,from:old.start)
                    when.period="24"
                }
                var item=old
                item.start=try when.resolve(now:now,cal:cal)
                item.lead=when.lead
                proposal = .revise(old,item)
            case .finish,.rank:return false
            }
        }
        draft=nil
        say("请核对「\(name)」的变更。")
        return true
    }

    func send(_ input:String, now:Date = Date()) {
        let source = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !source.isEmpty else { return }
        if source.count > 180 {say("一句话请控制在 180 字以内。");return}
        refresh(now:now)
        say(source,mine:true)
        var command=source.precomposedStringWithCompatibilityMapping.butlerTrimmed
        _ = command.takePhrase("^(?:奶绿小管家|小管家|奶绿|奶姐)[ ,]*")
        command=command.butlerTrimmed
        command = command.replacingOccurrences(of:"代办事项",with:"待办事项")
        let compact=command.filter { !$0.isWhitespace }
        let cal=FlowerCalendar.calendar
        if let edition=BriefEdition.request(compact) {
            let paper=GardenBrief(edition,diary:diary,todos:todos,schedule:schedule,now:now,phone:fromWeixin,hidden:diary.hidesTitles)
            say(paper.text)
            diary.history.react(.paper)
            return
        }
        if BriefEdition.deskCommand(compact) {
            guard !inProgress else {say("请先确认或取消上一份草稿。");return}
            if compact.hasPrefix("撤") {
                guard let step=diary.history.latest,!fromWeixin || step.phone else {say("这次会话里没有可撤销的操作。");return}
                proposal = .undo(step)
                say("请确认要撤销的操作。")
            } else {
                let due=todos.pending.filter{$0.day<=today}
                guard !due.isEmpty,!todos.locked else {say("没有可顺延的待办。");return}
                proposal = .carry(due,today)
                say("只顺延今天和之前还没完成的待办，优先级不变。")
            }
            return
        }
        if !inProgress,let cue=GardenReaction.social(compact),
           compact.range(of:"提醒|待办|日程|[0-9]|明天|明早|今晚|[一二三四五六七八九十]点|每周|每月|每天|下周|删除|改到",options:.regularExpression)==nil {
            diary.history.react(cue)
            say(cue == .sleep ? "晚安呀，明天见。":cue == .tea ? "辛苦啦。喝口水，歇一会儿吧。":cue == .smile ? "嘿嘿，不客气。":"我在呀，今天想安排点什么？")
            return
        }
        switch compact {
        case "好","好的","确认","确定","保存","是的","没错","可以","确认添加":
            if proposal != nil { confirm(now:now) }
            else { say(inProgress ? "还需要补上刚才问你的信息哦。":"还没有要确认的内容。") }
            return
        case "取消","算了","不要了","放弃","不保存","取消添加","不对":
            if inProgress { cancel() } else { say("没有正在编辑的内容。") }
            return
        case "你好","在吗","帮助","你能做什么","":
            say("可以说「早报」「晚报」「明早八点半提醒我上班」或「待办 取快递」。确认前可以补充「改到明早九点」「标题改成寄花」。保存后可以说「撤销」。")
            return
        case "待办清单","查看待办","查待办","我的待办","有哪些待办","还有什么没做","待办有哪些","待办列表":
            list(now:now);return
        case "今天有什么安排","今天的安排","今天的日程","今日日程","今天有什么事","今天有哪些安排","今天有什么日程","今天还有什么事","今天的待办":
            agenda(now,now:now);return
        case "明天有什么安排","明天的安排","明天的日程","明天有什么日程":
            if let next=cal.date(byAdding:.day,value:1,to:now) {agenda(next,now:now)}
            return
        default:break
        }
        if command.range(of:"(?:关掉|关闭)(?:一个|这条|这个)?(?:提醒|日程|待办)|不要提醒|不用提醒|别提醒|不需要提醒", options:.regularExpression) != nil {
            resetDraft()
            say("没有新增记录。要删除已保存的项目，请在日历或待办里选中它。")
            return
        }
        do {
            var query=command
            if query.takePhrase("(?:有什么安排|有哪些安排|的日程|的安排)$") != nil, !query.isEmpty {
                var when=ButlerTime()
                try when.read(&query,now:now,cal:cal)
                if query.isEmpty, !when.hasTime, let date=when.day?.date(in:cal) {
                    agenda(date,now:now)
                    return
                }
            }
            if draft == nil || compact.hasPrefix("删除") || compact.hasPrefix("取消") {
                if try editIfRequested(command,now:now) { return }
            }
            var s=command
            _ = s.takePhrase(#"^(?:麻烦(?:你)?|请你|能不能|能否|可以)(?:帮我|给我)?[,\s]*"#)
            var literalTitle:String?
            var timeOnly=false
            if draft != nil {
                _ = s.takePhrase(#"^(?:不对|说错了|等等|算了)[,\s]+"#)
                s=s.replacingOccurrences(of:#"^不是[^,]{1,18},\s*(?:而)?是"#,with:"改成",options:.regularExpression)
                // Literal edits keep numbers, weekdays and even words like
                // “提醒” inside the title without changing the saved time.
                if s.takePhrase(#"^(?:把)?(?:标题|名字)(?:改成|改为|改到|换成|是)[ ,:]*"#) != nil {
                    guard !s.butlerTrimmed.isEmpty else {throw ButlerQuestion("新标题是什么？可以说「标题改成去花市」。")}
                    literalTitle=s.butlerTrimmed
                    s="改成"
                }
                if s.takePhrase(#"^(?:把)?(?:时间|日期)(?:改成|改为|改到|换成|是)[ ,:]*"#) != nil {
                    guard !s.isEmpty else {throw ButlerQuestion("想改到什么时候？")}
                    timeOnly=true
                    s="改成"+s
                }
            }
            _ = s.takePhrase("^(?:我想|我要)?(?:请)?(?:帮我|给我)?(?:添加|加|设置|新建|建|创建|记录|记下|记住|记|安排)?(?:一个(?!半?小时)|一条|一下|个|条)?[ ,:]*")
            let revision = s.takePhrase("^(?:修改为|改成|改为|换成|改到|改在|改一下|改名为|挪到|推迟到|换到)[ ,:]*") != nil
            let explicitTodo = s.takePhrase("待办事项|待办|^代办|[Tt][Oo][Dd][Oo]") != nil
            // Keep a boundary between the clock and the task in "9:30点提醒我点外卖".
            let onTime = s.takePhrase("准时提醒(?:我)?",replacingWith:" ") != nil
            let explicitEvent = s.takePhrase("提醒(?:一下)?(?:我)?|叫我|(?:添加)?日程|闹钟",replacingWith:" ") != nil
            s=s.butlerTrimmed
            let rank=priority(&s)
            if explicitTodo && explicitEvent {
                throw ButlerQuestion("待办按天记录，提醒会在指定时间弹出。请分开告诉我。")
            }
            let rule=try ButlerRepeat.read(&s)
            let fresh = !revision && (explicitTodo || explicitEvent || rule != nil) && draft?.title.isEmpty != true
            var work = fresh ? ButlerDraft() : (draft ?? ButlerDraft())
            if explicitTodo { work.todo=true }
            if explicitEvent { work.todo=false }
            if let rule {work.repeating=rule}
            if work.todo && work.repeating != nil {throw ButlerQuestion("重复安排请用日程，比如「每周三 18:00 提醒我买菜」。")}
            if let rank {work.priority=rank}
            if onTime { work.time.lead=0 }
            _ = s.takePhrase(#"^(?:在|于)\s*(?=今[天早晚儿日]|明[天早晚儿日]|大?后天|星期|下?周|上午|中午|下午|晚上|[0-9])"#)
            try work.time.read(&s,now:now,cal:cal)
            s = s.butlerTrimmed
            _ = s.takePhrase("^(?:的时候请|的时候再|的时候|时请|到时候|一下)[ ,:]*")
            _ = s.takePhrase("^(?:帮我|给我)?(?:设置|添加|记录一下|记一下|记下)(?:一个|一条|个|条)?[ ,:]*")
            s=s.butlerTrimmed
            if draft == nil && rule == nil && !explicitEvent && !explicitTodo && !onTime && !work.time.hasTime {
                say("你想记待办，还是定时提醒？可以说「待办 买菜」或「明天下午六点提醒我下班」。")
                return
            }
            if work.todo && (work.time.hasTime || work.time.lead != 0) {
                throw ButlerQuestion("待办按天安排。想准时弹出，请说「明天 18:00 提醒我下班」。")
            }
            if let literalTitle {s=literalTitle}
            if timeOnly && !s.isEmpty {throw ButlerQuestion("这个时间没有读懂。请试试「改到明天 15:30」。原来的标题已保留。")}
            if !s.isEmpty {
                let pairs:[Character:Character]=["『":"』","「":"」","“":"”","\"":"\""]
                if let pair=s.first,let end=pairs[pair],
                   s.count>=2,s.last==end,!s.dropFirst().dropLast().contains(end) {
                    s=String(s.dropFirst().dropLast()).butlerTrimmed
                }
                if !work.title.isEmpty && !revision && !fresh {
                    throw ButlerQuestion("我还记着「\(work.title)」。要改标题可以说「改成……」，也可以先取消。")
                }
                if !work.todo { s=s.butlerEventTitle }
                guard s.count <= 60 else { throw ButlerQuestion("标题最多 60 个字，请缩短一点。") }
                work.title=FlowerEvent.normalized(s)
            }
            if work.time.day == nil && work.todo {work.time.day=today}
            proposal=nil
            draft=work
            guard !work.title.isEmpty else {say(work.todo ? "想把什么写进待办？":"需要我提醒你做什么？");return}
            if work.todo {
                guard let day=work.time.day, day >= today else { throw ButlerQuestion("这个日期已经过了。要改到哪一天呢？") }
                proposal = .add(GardenTodo(title:work.title,day:day,priority:work.priority))
                say("这样记可以吗？待办会留在清单里，直到你勾选完成。")
            } else {
                if let rule=work.repeating {
                    let event=try rule.event(work.time,title:work.title,now:now,cal:cal)
                    proposal = .event(event)
                    say("从下方日期开始，按 Mac 当地时间重复。要记到日历里吗？")
                    return
                }
                let start=try work.time.resolve(now:now,cal:cal)
                if work.time.day == nil {work.time.day=GardenDay(start);draft=work}
                proposal = .event(FlowerEvent(title:work.title,start:start,lead:work.time.lead))
                say("按 Mac 本地时间，帮你记到花店日历里吗？")
            }
        } catch let question as ButlerQuestion {
            proposal=nil
            say(question.message)
        } catch {
            resetDraft()
            say("这句我没看懂，试试「明早八点半提醒我上班」。")
        }
    }
}
