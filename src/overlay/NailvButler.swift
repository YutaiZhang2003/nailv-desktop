import Foundation
import Combine

struct ButlerLine:Identifiable {
    let id = UUID()
    let order = DispatchTime.now().uptimeNanoseconds
    let fromMe:Bool
    let text:String
    var provider:String?
    var draft=false
    var weather:WeatherReport?
    var offersWeather=false
    var recall:FlowerRecall?

    // A presentation-only merge. Only FlowerChat's private history can be sent.
    static func transcript(local:[Self],ai:[Self])->[Self] {
        (local+ai).sorted { $0.order < $1.order }
    }
}

enum ButlerPlan:Equatable {
    case undo(GardenChange)
    case carry([GardenTodo],GardenDay)
    case shopping([GardenTodo])
    case rest([ReminderRule],GardenDay)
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
        case .shopping:return "加入待办"
        case .rest:return "仅今天暂停"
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
        case .shopping(let rows):return rows.map{String($0.title.dropFirst())}.joined(separator:"、")
        case .rest(let rows,_):return rows.map{$0.timeLabel+" "+$0.activity.spec.title}.joined(separator:"、")
        case .event(let item),.revise(_,let item),.removeEvent(let item),.skip(let item):return item.title
        case .add(let item),.edit(_,let item),.removeTask(let item):return item.title
        case .routine(let kind,_,_,_,_):return kind.spec.title
        }
    }
    func subtitle(in cal:Calendar) -> String {
        func display(_ d:GardenDay) -> String { "\(d.year) 年 \(d.month) 月 \(d.day) 日" }
        switch self {
        case .rest(_,let day):return display(day)+" · 下次工作日照常提醒"
        case .undo(let step):return "撤销「"+step.detail+"」· 已发出的通知无法收回"
        case .carry(let items,_):return items.prefix(3).map(\.title).joined(separator:"、")+(items.count>3 ? " 等":"")
        case .shopping(let rows):
            guard let first=rows.first else {return ""}
            return display(first.day)+" · \(rows.count) 项，可分别勾选"
        case .event(let item),.revise(_,let item),.removeEvent(let item),.skip(let item):
            let time=ReminderSchedule.clock(item.start)
            let date=display(GardenDay(item.start,in:cal))
            var when=date+"  "+time
            var lead=FlowerEvent.label(item.lead)
            var leadChanged=false
            if case .revise(let old,_) = self {
                if old.start != item.start {
                    let oldTime=ReminderSchedule.clock(old.start)
                    if cal.isDate(old.start,inSameDayAs:item.start) {
                        when=date+"  "+oldTime+" → "+time
                    } else {
                        when="原定 "+display(GardenDay(old.start,in:cal))+"  "+oldTime+"\n改为 "+when
                    }
                }
                if old.lead != item.lead {leadChanged=true;lead=FlowerEvent.label(old.lead)+" → "+lead}
                if old.title != item.title {when="原日程「"+old.title+"」\n"+when}
            }
            when+=(item.lead>0 || leadChanged ? "\n":" · ")+lead
            if item.lead>0 {
                let day=cal.isDate(item.planned,inSameDayAs:item.start) ? "":"前一天 "
                when+=" · "+day+ReminderSchedule.clock(item.planned)+" 提醒"
            }
            if let trip=item.trip {when+="\n"+trip.note}
            return item.recurrence.map { $0.summary+"\n"+when } ?? when
        case .add(let item),.edit(_,let item),.removeTask(let item):
            return display(item.day)+" · "+item.priority.name+"优先级"
        case .routine(let kind,let old,let enabled,let hour,let minute):
            return kind.frequency+" · "+old+" → "+String(format:"%02d:%02d",hour,minute)+(enabled ? "":" · 保持关闭")
        }
    }
}

private struct ButlerDraft {
    var original:FlowerEvent?
    var pendingDirection:Int?
    var pendingOrigin:Int?
    var pendingAlert=false
    var approximate=false
    var waitingMeal=false
    var waitingTravel=false
    var trip:FlowerTrip?
    var todo = false
    var title = ""
    var time = ButlerTime()
    var repeating:ButlerRepeat?
    var priority = GardenPriority.normal
    init() {}
    init(editing old:FlowerEvent, proposed:FlowerEvent,cal:Calendar) {
        original=old
        title=proposed.title
        time=ButlerTime(event:proposed,cal:cal)
        trip=proposed.trip
    }
}

// Only this session keeps the dialogue. The persistent boundaries are the
// local task list and FlowerCalendar.save, shared with the calendar editor.
@MainActor final class NailvButler:ObservableObject {
    let diary:FlowerCalendar
    let todos:GardenTodos
    let schedule:ReminderSchedule
    private let fromWeixin:Bool
    let weather:FlowerWeather
    @Published var weatherSetup:WeatherQuestion?
    @Published private(set) var weatherBusy=false
    private var weatherTask:Task<Void,Never>?
    @Published private(set) var lines:[ButlerLine] = []
    @Published private(set) var proposal:ButlerPlan?
    @Published private var draft:ButlerDraft?
    // A single acknowledged local write, scoped to this UI or this phone.
    // It is never recovered from a transcript or inferred from calendar order.
    private var recent:(event:FlowerEvent,savedAt:Date)?
    // Keep only the time being inspected, never a list of event titles.
    private var lastCheck:(time:ButlerTime,at:Date)?
    private var lastShopping:(day:GardenDay,at:Date)?
    private var lifeTurn:Date?
    func endFollowUp() {recent=nil;lastCheck=nil;lastShopping=nil;lifeTurn=nil}
    @Published private(set) var today = GardenDay(Date())
    @Published var focusRequest = 0
    @Published var memoryRequest = 0
    func invalidateDraft() {
        endFollowUp()
        guard inProgress else {return}
        resetDraft()
        say("刚刚恢复了本机备份。请重新核对日程，原草稿没有写入。")
    }
    var hotKeyAvailable = true
    var onRoutineChange:(()->Void)?
    private var zone = FlowerCalendar.calendar.timeZone.identifier
    var inProgress:Bool { draft != nil || proposal != nil }
    var waitingForInterval:Bool {draft?.pendingDirection != nil || draft?.pendingAlert == true}

    init(diary:FlowerCalendar, todos:GardenTodos, schedule:ReminderSchedule, fromWeixin:Bool = false,weather:FlowerWeather?=nil) {
        self.fromWeixin=fromWeixin
        self.weather=weather ?? FlowerWeather(phone:fromWeixin)
        self.diary = diary
        self.todos = todos
        self.schedule = schedule
        todos.history=diary.history
        schedule.history=diary.history
    }

    func refresh(now:Date = Date()) {
        let current = FlowerCalendar.calendar.timeZone.identifier
        today = GardenDay(now)
        if let recent, !(0...600).contains(now.timeIntervalSince(recent.savedAt)) {endFollowUp()}
        if current != zone {
            zone = current
            endFollowUp()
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
    private func resetDraft() { draft=nil; proposal=nil; endFollowUp() }
    func clear() {
        stopWeather()
        weatherSetup=nil
        weather.clear()
        lines=[]
        resetDraft()
    }
    func stopWeather() {
        weatherTask?.cancel()
        weatherTask=nil
        weatherBusy=false
    }
    func endWeatherTopic() {
        stopWeather()
        weather.endTopic()
    }
    func selectWeather(_ choice:FlowerWeather.Source?,question:WeatherQuestion,now:Date=Date()) {
        guard !fromWeixin else {return}
        stopWeather()
        weather.select(choice)
        weatherSetup=nil
        endFollowUp()
        if choice != nil {lookupWeather(question,now:now)}
        else {say("已经清除常用地点。下次查天气时可以重新选。")}
    }
    private func lookupWeather(_ question:WeatherQuestion,now:Date) {
        stopWeather()
        if weather.needsSelection(question,now:now) {weatherSetup=question;return}
        weatherBusy=true
        weatherTask=Task { [weak self,weather] in
            defer {
                if !Task.isCancelled {self?.weatherBusy=false;self?.weatherTask=nil}
            }
            do {
                let result=try await weather.query(question,now:now)
                guard !Task.isCancelled,let self else {return}
                self.say(result.text)
                self.lines[self.lines.count-1].weather=result
            } catch {
                guard !Task.isCancelled else {return}
                self?.say((error as? WeatherIssue)?.message ?? WeatherIssue.unavailable.message)
            }
        }
    }
    // The phone only keeps its short-lived proposal, not a second transcript.
    func takeReply() -> String {
        defer { lines.removeAll() }
        return lines.last(where:{ !$0.fromMe })?.text ?? ""
    }
    func reportPlanning(_ question:String, result:String,event:FlowerEvent?=nil,now:Date=Date()) {
        endFollowUp()
        if !inProgress,let event {remember(event,now:now)}
        say(question,mine:true)
        say(result)
    }
    private func remember(_ event:FlowerEvent,now:Date) {
        guard !event.isLive,event.recurrence==nil,
              let saved=diary.events.first(where:{$0.id==event.id}) else {return}
        recent=(saved,now)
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
        case .rest(let alerts,let day):
            guard day==today,schedule.quietWorkday(alerts,now:now) else {say("提醒或日期已经变了，没有暂停。");return}
            onRoutineChange?()
            say("今天的工作提醒已暂停，其他提醒照常。说「撤销」可以恢复。")
        case .shopping(let rows):
            guard let first=rows.first,todos.buy(rows,now:now) else {
                say("日期已过、清单有重名或暂时无法保存。这一批都没添加，请核对后再试。");return
            }
            lastShopping=(first.day,now)
            say(rows.count==1 ? "已把「\(first.title)」放进待办。":"\(rows.count) 项都放进待办啦，可以分别勾选。说「撤销」能一起撤回。")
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
            remember(item,now:now)
            if item.recurrence==nil {
                let notice=item.lead>0 ? "，"+callTime(item,now:now)+" 叫你":item.lead<0 ? "，不弹提醒":""
                say((old == nil ? "记好啦" : "改好啦")+"，\(GardenDay(item.start).label(now:now)) \(ReminderSchedule.clock(item.start)) \(item.title)\(notice)。")
            } else {
                say((old == nil ? "记好啦" : "改好啦")+"，\(GardenDay(item.start).label(now:now)) \(ReminderSchedule.clock(item.start))「\(item.title)」· \(item.recurrenceNote)\(FlowerEvent.label(item.lead))。")
            }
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
        if !inProgress {lastCheck=(ButlerTime(day:GardenDay(day)),now)}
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

    // Only short, explicit questions can inherit an availability check.
    // A new reminder, a change of subject, or an open draft takes precedence.
    func agendaFollowUp(_ input:String,now:Date=Date())->ButlerTime? {
        let cal=FlowerCalendar.calendar
        guard !inProgress,input.count<=36,let prior=lastCheck,(0..<600).contains(now.timeIntervalSince(prior.at)),
              cal.isDate(prior.at,inSameDayAs:now),zone==cal.timeZone.identifier else {return nil}
        var s=ButlerLanguage.opening(input).filter{!$0.isWhitespace}
        let connected=s.takePhrase("^那(?:么)?[,]?") != nil || s.hasSuffix("呢")
        _=s.takePhrase("呢$")
        let clarifying=(1...11).contains(prior.time.hour ?? 0) && prior.time.period.isEmpty
        guard connected || clarifying else {return nil}
        if let question=ButlerLanguage.agendaWindow(s) {s=question}
        guard !s.isEmpty,s.range(of:"提前|推迟|改|提醒|叫我|以后|分钟|小时|日程|待办|记住",options:.regularExpression)==nil else {return nil}
        var when=ButlerTime()
        guard (try? when.read(&s,now:now,cal:cal)) != nil,s.isEmpty,when.lead==0,when.day != nil || when.hasTime else {return nil}
        when.day=when.day ?? prior.time.day
        if !when.hasTime || (clarifying && when.hour==nil) {
            when.hour=prior.time.hour
            when.minute=prior.time.minute
            if when.period.isEmpty {when.period=prior.time.period}
        } else if let h=when.hour,(1...11).contains(h),when.period.isEmpty {
            if let earlier=try? prior.time.clockHour() {when.period=earlier>=12 ? "下午":"上午"}
            else if prior.time.hour==nil {when.period=prior.time.period}
        }
        return when
    }

    // Read-only, sharing the planner's rules for duration, cross-midnight
    // events, routine alerts, and broadcasts which do not block availability.
    private func showWindow(_ words:String,now:Date,continuation:ButlerTime?=nil) {
        guard !diary.readError else {say("花店日历暂时无法读取，还不能判断这个时段。");return}
        let cal=FlowerCalendar.calendar
        do {
            var rest=words,time=continuation ?? ButlerTime()
            if continuation==nil && words != "接下来" {try time.read(&rest,now:now,cal:cal)}
            let day=cal.startOfDay(for:time.day?.date(in:cal) ?? now)
            time.day=GardenDay(day)
            if !time.hasTime && words != "接下来" {agenda(day,now:now);return}
            if !inProgress && words != "接下来" {lastCheck=(time,now)}
            func boundary(_ h:Int,_ m:Int=0)throws->Date {
                if h==24,let next=cal.date(byAdding:.day,value:1,to:day) {return next}
                guard let date=cal.date(bySettingHour:h,minute:m,second:0,of:day),
                      cal.component(.hour,from:date)==h,cal.component(.minute,from:date)==m,
                      cal.isDate(date,inSameDayAs:day) else {throw ButlerQuestion("本地时区没有这个时间，换个时间再查吧。")}
                return date
            }
            let start:Date,end:Date,label:String
            if words=="接下来" {
                start=now;end=try boundary(24);label="今天接下来"
            } else if time.hour != nil {
                start=try boundary(time.clockHour(),time.minute)
                end=start.addingTimeInterval(60)
                label=GardenDay(day).label(now:now)+" "+ReminderSchedule.clock(start)
            } else {
                let span:(Int,Int)
                switch time.period {
                case "凌晨":span=(0,6)
                case "早上","上午","清晨","早晨":span=(6,12)
                case "中午":span=(11,14)
                case "下午":span=(12,18)
                case "晚上","夜里","傍晚":span=(18,24)
                default:throw ButlerQuestion("想查哪个时段？可以说「明天下午有什么安排」。")
                }
                start=try boundary(span.0);end=try boundary(span.1);label=GardenDay(day).label(now:now)+time.period
            }
            let items=FlowerPlanner(diary:diary,schedule:schedule).occupied(day,excluding:nil,cal:cal)
                .filter{$0.0<end && $0.1>start}.map{$0.2}
            say(items.isEmpty ? label+"，花店日历里没有占用这段时间的安排。":label+" 的安排\n"+items.joined(separator:"\n"))
        } catch let q as ButlerQuestion {say(q.message)}
        catch {say("这个时段我没听清，可以说「明天 15:00 有会吗」。")}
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
            case .move(let text):
                let when=ButlerFollowUp(target:nil,change:.clock(text))
                var work=ButlerDraft(editing:old,proposed:old,cal:cal)
                draft=work
                try work.time.adjust(when,now:now,cal:cal)
                draft=work
                try reviewEvent(work,now:now,cal:cal)
                return true
            case .finish,.rank:return false
            }
        }
        if case .revise(let old,let next)?=proposal,old.recurrence==nil {
            draft=ButlerDraft(editing:old,proposed:next,cal:cal)
        } else { draft=nil }
        say("请核对「\(name)」的变更。")
        return true
    }

    private func callTime(_ item:FlowerEvent,now:Date) -> String {
        let cal=FlowerCalendar.calendar
        let day=cal.isDate(item.planned,inSameDayAs:item.start) ? "" : GardenDay(item.planned,in:cal).label(now:now)+" "
        return day+ReminderSchedule.clock(item.planned)
    }

    // Both new drafts and edits use the same review step. Keep the original
    // snapshot through any number of corrections, even if the title changes.
    private func reviewEvent(_ work:ButlerDraft,now:Date,cal:Calendar,change:ButlerFollowUp.Change?=nil) throws {
        lifeTurn=now
        if let rule=work.repeating {
            let event=try rule.event(work.time,title:work.title,now:now,cal:cal)
            proposal = .event(event)
            say("从下方日期开始，按 Mac 当地时间重复。要记到日历里吗？")
            return
        }
        let start=try work.time.resolve(now:now,cal:cal)
        if work.time.day==nil {draft?.time.day=GardenDay(start,in:cal)}
        var item=work.original ?? FlowerEvent(start:start)
        item.start=start
        item.title=work.title
        item.trip=nil
        item.lead=work.time.lead
        if let trip=work.trip {item.departure(trip)}
        let when=GardenDay(start,in:cal).label(now:now)+" "+ReminderSchedule.clock(start)
        let detail=when+" "+item.title
        if let old=work.original {
            guard diary.isCurrent(old) else {
                resetDraft()
                throw ButlerQuestion("原来那条日程已经变了。先看看日历，再告诉我要改哪一条吧。")
            }
            if old==item {
                resetDraft()
                remember(old,now:now)
                say("「\(item.title)」已经是\(when)啦，\(FlowerEvent.label(item.lead))。")
                return
            }
            proposal = .revise(old,item)
        } else {
            proposal = .event(item)
        }
        let notice=item.lead>0 ? "，"+callTime(item,now:now)+" 叫你":item.lead<0 ? "，不弹提醒":""
        if let trip=item.trip {
            let leave=callTime(item,now:now)
            let margin=trip.extra==0 ? "想宽松点，可以说「再留十分钟」。":"已多留 \(FlowerEvent.length(trip.extra))。"
            say("\(detail)，路上要 \(FlowerEvent.length(trip.travel))。\(margin)\(leave) 叫你出门，行吗？")
            return
        }
        if work.approximate,change==nil {
            say("我先估在\(when)，提醒你\(item.title)。合适吗？可以说「再晚一点」或直接告诉我几点。")
            return
        }
        switch change {
        case .alert:
            if item.lead==0 {say("那就准时叫你。\(detail)，对吧？")}
            else {
                let day=GardenDay(item.planned,in:cal).label(now:now)
                let event=cal.isDate(item.planned,inSameDayAs:start) ? ReminderSchedule.clock(start)+" "+item.title:detail
                say("\(day) \(ReminderSchedule.clock(item.planned)) 叫你，\(event)。这样行吗？")
            }
        case .title:
            say("标题换成「\(item.title)」，时间还是\(when)\(notice)。")
        case .shift,.fromNow:
            say("那就\(detail)\(notice)，好不好？")
        case .clock:
            say("\(detail)\(notice)。这样改可以吗？")
        default:
            if work.original != nil {say("\(detail)\(notice)。要这样改吗？")}
            else {say(detail+(item.lead==0 ? "，要我准时叫你吗？":notice+"。这样记可以吗？"))}
        }
    }

    private func correct(_ command:String,previous:FlowerEvent?,now:Date,cal:Calendar)throws->Bool {
        guard draft?.todo != true else {return false}
        let edit:ButlerFollowUp
        var text=command
        if let name=draft?.title,!name.isEmpty {
            let escaped=NSRegularExpression.escapedPattern(for:name)
            _=text.takePhrase("^(?:把|将)?(?:日程|提醒)?[ ]*"+escaped+"[ ]*(?=改到|推迟到|移到|挪到|调整到|提前到|换到)")
        }
        if let n=draft?.pendingOrigin,ButlerFollowUp.fromNow.contains(text) {
            edit=ButlerFollowUp(target:nil,change:.fromNow(n))
        } else if let n=draft?.pendingOrigin,ButlerFollowUp.fromEvent.contains(text) {
            edit=ButlerFollowUp(target:nil,change:.shift(n))
        } else if waitingForInterval,let n=ButlerFollowUp.intervalAnswer(text) {
            if let direction=draft?.pendingDirection {
                guard (1...44640).contains(n) else {throw ButlerQuestion("想挪多久呢？也可以直接说改到哪天几点。")}
                edit=ButlerFollowUp(target:nil,change:.shift(n*direction))
            } else {
                edit=ButlerFollowUp(target:nil,change:FlowerEvent.choices.contains(n) ? .alert(n):.askAlert)
            }
        } else if let change=ButlerFollowUp.parse(text,allowBareTime:draft?.time.hour != nil,now:now) {
            edit=change
        } else {return false}
        var work:ButlerDraft
        if let current=draft {
            if let name=edit.target,name != current.title {
                throw ButlerQuestion("还在改「\(current.title)」呢。要换一条的话，先取消这份草稿吧。")
            }
            work=current
        } else {
            guard proposal==nil else {
                throw ButlerQuestion("先核对刚才的操作吧。想放弃可以说「取消」。")
            }
            let original:FlowerEvent
            if let name=edit.target {
                let matches=diary.personalMatches(name,from:now)
                guard !name.isEmpty,matches.count==1,!todos.pending.contains(where:{$0.title==name}) else {
                    throw ButlerQuestion("没法唯一确定「\(name)」。请在日历里按日期选中要改的那一条。")
                }
                original=matches[0]
            } else {
                guard let previous else {
                    throw ButlerQuestion("想改哪一条？可以说「把取花改到明天上午九点半」。")
                }
                original=previous
            }
            guard !original.isLive,original.recurrence==nil else {
                throw ButlerQuestion("这是重复日程。请到日历里选「仅这次」或「整组」。")
            }
            guard original.start>now,diary.isCurrent(original) else {
                throw ButlerQuestion("刚才的日程已经变动或过期了。请重新查看，没有改动日历。")
            }
            work=ButlerDraft(editing:original,proposed:original,cal:cal)
        }
        proposal=nil
        work.pendingDirection=nil
        work.pendingOrigin=nil
        work.pendingAlert=false
        draft=work
        if case .askAlert=edit.change {
            draft?.pendingAlert=true
            say("可以提前 5、10、15、30 分钟，或 1、2、24 小时提醒。想提前多久？")
            return true
        }
        if case .askOrigin(let n)=edit.change {
            draft?.pendingOrigin=n
            say("这 \(FlowerEvent.length(n)) 从现在算，还是从原定时间算？")
            return true
        }
        if case .askOffset(let direction)=edit.change {
            draft?.pendingDirection=direction
            say(direction>0 ? "往后挪多久呢？说「半小时」就行。":"想提早多久？也可以直接告诉我几点。")
            return true
        }
        if case .title(let name)=edit.change {
            guard !name.isEmpty,name.count<=60 else {throw ButlerQuestion("新标题请写 1 至 60 个字。")}
            work.title=FlowerEvent.normalized(name)
        } else {
            if case .shift=edit.change,work.repeating != nil {
                throw ButlerQuestion("重复日程请直接指定钟点，比如「改到下午四点」。")
            }
            if case .alert=edit.change {work.trip=nil}
            if edit.additionalAlert != nil {work.trip=nil}
            if case .clock=edit.change {work.waitingMeal=false;work.approximate=false}
            try work.time.adjust(edit,now:now,cal:cal)
            if let trip=work.trip,work.time.lead != trip.total {work.trip=nil}
        }
        draft=work
        guard !work.title.isEmpty else {say("要提醒你做什么呢？");return true}
        try reviewEvent(work,now:now,cal:cal,change:edit.change)
        return true
    }

    // Resolve "明天上班前十分钟" only against an enabled routine on that day.
    // A missing offset needs a follow-up. Never use an inactive default time.
    private func relativeToRoutine(_ command:String,now:Date,cal:Calendar)throws->Bool {
        var text=command
        _=text.takePhrase(#"^(?:(?:请|帮我|麻烦你|在|提醒我|给我)[ ,]*)+"#)
        let pattern = #"^(今天|明天|后天|大后天)?\s*(?:我)?(上班|下班|起床|睡觉)(前|后)\s*(\#(ButlerFollowUp.span))?\s*(?:的时候)?[ ,]*(?:提醒(?:一下)?(?:我)?|叫我|喊我|通知我)[ ,]*"#
        guard let m=text.takePhrase(pattern),
              let rule=schedule.rules.first(where:{$0.activity.spec.title==m[2] ||
                  (m[2]=="下班" && $0.activity.rawValue=="research") ||
                  (m[2]=="上班" && $0.activity.rawValue=="office")}) else {return false}
        let title=text.butlerTrimmed
        guard title.count<=60,!title.isEmpty else {throw ButlerQuestion("要提醒你做什么呢？可以说「明天上班前十分钟提醒我带伞」。")}
        var when=ButlerTime()
        var day=m[1].isEmpty ? "今天":m[1]
        try when.read(&day,now:now,cal:cal)
        guard let date=when.day?.date(in:cal) else {throw ButlerQuestion("想安排在哪一天呢？")}
        var check=title, extra=ButlerTime()
        try extra.read(&check,now:now,cal:cal)
        guard extra.day==nil,!extra.hasTime,extra.lead==0 else {throw ButlerQuestion("我看到了几个时间，请每次只安排一件事。")}
        var work=ButlerDraft()
        work.time=when
        work.title=FlowerEvent.normalized(title.butlerEventTitle)
        proposal=nil
        let sign=m[3]=="前" ? -1:1
        guard rule.runs(on:date) else {
            draft=work
            say("那天没有启用「\(m[2])」提醒。几点叫你\(work.title)呢？")
            return true
        }
        let start=rule.scheduled(on:date)
        work.time.assign(start,cal:cal)
        if m[4].isEmpty {
            work.pendingDirection=sign
            draft=work
            let question=sign<0 ? "想提前多久提醒你":"过多久再提醒你"
            say("\(GardenDay(date,in:cal).label(now:now)) \(rule.timeLabel) \(m[2])，\(question)\(work.title)？")
        } else {
            guard let n=ButlerFollowUp.minutes(m[4]),(1...1440).contains(n) else {throw ButlerQuestion("请给我一天以内的间隔，或直接说几点。")}
            try work.time.adjust(ButlerFollowUp(target:nil,change:.shift(n*sign)),now:now,cal:cal)
            draft=work
            try reviewEvent(work,now:now,cal:cal)
        }
        return true
    }

    func send(_ input:String, now:Date = Date()) {
        let source = input.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !source.isEmpty else { return }
        if source.count > 180 {say("一句话请控制在 180 字以内。");return}
        refresh(now:now)
        let previous=recent?.event
        let queryTime=agendaFollowUp(source,now:now)
        let intent=lifeIntent(source,now:now)
        let previousList=lastShopping?.day
        endFollowUp()
        say(source,mine:true)
        if !fromWeixin,let query=weather.question(source,now:now) {
            lookupWeather(query,now:now)
            return
        }
        endWeatherTopic()
        if ButlerLanguage.weatherCondition(source) {
            say("还不能按天气变化触发提醒。这条没有保存。可以先问「明早八点会下雨吗」，或说「明早八点提醒我带伞」。")
            return
        }
        if let queryTime {showWindow("",now:now,continuation:queryTime);return}
        if let intent {handleLife(intent,previous:previous,listDay:previousList,now:now);return}
        if let window=ButlerLanguage.agendaWindow(source) {showWindow(window,now:now);return}
        var command=ButlerLanguage.schedule(source)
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
        case "取消","算了","不要了","不想去了","不去了","放弃","不保存","取消添加","不对","取消这条","取消刚才的修改","算了不改了","还是不改了":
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
            if try relativeToRoutine(command,now:now,cal:cal) {return}
            if try correct(command,previous:previous,now:now,cal:cal) {return}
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
                if !work.todo {
                    s=s.butlerEventTitle
                    if literalTitle==nil {s=Self.spokenTitle(s)}
                }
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
                try reviewEvent(work,now:now,cal:cal)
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

// Life intents are shared between the window and each bound phone. No
// transcript or model prompt is needed to continue the current task.
extension NailvButler {
    private static func spokenTitle(_ raw:String)->String {
        var s=raw.butlerEventTitle
        if s.range(of:"^我?(?:有个会|有一个会|有个会议|有会|要开会|要开个会|开会)$",options:.regularExpression) != nil {return "开会"}
        _=s.takePhrase("^(?:我(?:要|得|需要)?|要|得|需要)(?=到公司|到机场|到车站|去机场|去公司|到办公室|去办公室)")
        return s
    }

    func lifeIntent(_ input:String,now:Date)->ButlerLife.Intent? {
        let cal=FlowerCalendar.calendar
        func active(_ stamp:Date?)->Bool {
            guard let stamp else {return false}
            return (0..<600).contains(now.timeIntervalSince(stamp)) && zone==cal.timeZone.identifier && cal.isDate(stamp,inSameDayAs:now)
        }
        let current=active(lifeTurn)
        let shopping:Bool
        if case .shopping?=proposal {shopping=current}
        else {shopping = !inProgress && active(lastShopping?.at)}
        if current && draft?.waitingTravel==true,let m=ButlerFollowUp.intervalAnswer(input.butlerTrimmed) {return .route(m,nil)}
        let intent=ButlerLife.parse(input,shopping:shopping,meal:current && draft?.waitingMeal==true,
                                    approximate:current && draft?.approximate==true,travelling:current && draft?.trip != nil || active(recent?.savedAt) && recent?.event.trip != nil)
        if case .shopDay?=intent,proposal==nil {return nil}
        return intent
    }

    private func greeting(_ scene:ButlerLife.Scene,now:Date) {
        let cal=FlowerCalendar.calendar
        let day=scene == .night ? cal.date(byAdding:.day,value:1,to:now)!:now
        let hidden=diary.hidesTitles
        let open=todos.pending.filter{$0.day<=today}
        var appointments=diary.events(on:day).filter{!$0.isLive && $0.start>=now}.map {
            ($0.start,hidden ? "个人日程":$0.title)
        }
        for rule in schedule.rules where rule.runs(on:day) && rule.scheduled(on:day)>=now {
            if scene == .morning && rule.activity == .wake {continue}
            appointments.append((rule.scheduled(on:day),hidden ? "日常提醒":rule.activity.spec.title))
        }
        appointments.sort{$0.0<$1.0}
        let next=appointments.first.map{ReminderSchedule.clock($0.0)+" "+$0.1}
        var lines=[String]()
        let count="还有 \(open.count) 项待办"
        switch scene {
        case .morning:
            lines.append("早安呀，睡得好吗？")
            diary.history.react(.hello)
        case .leave:
            lines.append("钥匙、手机都带好了吗？路上小心呀。")
        case .work:
            lines.append("到工位啦。先挑一件重要的做吧。")
        case .home:
            lines.append("回来啦，先喝口水歇一歇。")
        case .finish:
            let done=todos.finished.filter{$0.completed.map{GardenDay($0)==today} ?? false}.count
            lines.append(done>0 ? "今天做完了 \(done) 项待办，辛苦啦！":"今天辛苦啦，收工！")
            if !open.isEmpty {lines.append(count+"，要顺延就说「剩下的明天再说」。")}
        case .night:
            lines.append("晚安呀，好好睡一觉。")
            if let wake=schedule.rules.first(where:{$0.activity == .wake && $0.runs(on:day)}) {
                lines.append("明早 \(wake.timeLabel) 叫你起床。")
                appointments.removeAll{$0.0==wake.scheduled(on:day) && $0.1==(hidden ? "日常提醒":wake.activity.spec.title)}
            }
            if let first=appointments.first {lines.append("明天 \(ReminderSchedule.clock(first.0)) "+first.1+"。")}
            diary.history.react(.sleep)
        }
        var offersWeather=false
        if scene == .leave || scene == .morning {
            if let forecast=weather.outing(now:now) {lines.append(forecast)}
            else if fromWeixin {lines.append("发「天气」可以看看要不要带伞。")}
            else {offersWeather=true}
        }
        if scene != .night && scene != .finish {
            if let next {lines.append("接下来 "+next+"。")}
            if !open.isEmpty {
                let ranks=open.sorted{($0.priority.rawValue,$0.day)<($1.priority.rawValue,$1.day)}
                let items=ranks.prefix(2).map(\.title).joined(separator:"、")
                lines.append(count+(hidden ? "。":"，比如"+items+"。"))
            } else if next==nil && !diary.readError && !schedule.readOnly && !todos.locked {
                lines.append("今天接下来没有要赶的安排。")
            }
        }
        if diary.readError || schedule.readOnly || todos.locked {lines.append("有些本机记录暂时读不到，安排可能不全。")}
        if !inProgress {lastCheck=(ButlerTime(day:GardenDay(day)),now)}
        say(lines.joined(separator:"\n"))
        self.lines[self.lines.count-1].offersWeather=offersWeather
    }

    private func handleLife(_ intent:ButlerLife.Intent,previous:FlowerEvent?,listDay:GardenDay?,now:Date) {
        let cal=FlowerCalendar.calendar
        func date(_ days:Int)->GardenDay {GardenDay(cal.date(byAdding:.day,value:days,to:now)!,in:cal)}
        func issue(_ text:String) {say(text)}
        func shopping(_ names:[String],day:GardenDay) {
            var unique=Set<String>()
            let list=names.filter{unique.insert($0).inserted}
            guard !todos.locked else {issue("暂时读不到待办，稍后再试吧。");return}
            guard list.count<=12 else {issue("一次最多核对 12 样，分两次加吧。");return}
            if list.isEmpty {cancel();return}
            let present=Set(todos.pending.filter{$0.day==day}.map(\.title))
            let rows=list.filter{!present.contains("买"+$0)}.map{GardenTodo(title:"买"+$0,day:day)}
            guard !rows.isEmpty else {say("这些已经在当天的待办里了，没有重复添加。");return}
            draft=nil;proposal = .shopping(rows);lifeTurn=now
            let skip=rows.count<list.count ? "已跳过清单里有的。":""
            say(skip+day.label(now:now)+"买"+rows.map{String($0.title.dropFirst())}.joined(separator:"、")+"，一共 \(rows.count) 样。一起加到待办里吗？")
        }
        func meal(_ anchor:ButlerLife.Anchor,_ original:ButlerDraft,explicit:Bool)throws {
            var work=original
            work.waitingMeal=false
            work.approximate=true
            let chosen=work.time.day ?? today
            guard let base=chosen.date(in:cal) else {throw ButlerQuestion("想安排在哪天？")}
            work.time.day=chosen
            work.time.period="24"
            switch anchor {
            case .soon:
                guard !explicit || chosen==today else {throw ButlerQuestion("「一会儿」是从现在算的。未来那天几点提醒你呢？")}
                work.time.assign(Date(timeIntervalSince1970:ceil(now.timeIntervalSince1970/60+15)*60),cal:cal)
            case .bed:
                guard let sleep=schedule.rules.first(where:{$0.activity == .sleep && $0.runs(on:base)}) else {
                    work.approximate=false;draft=work;say("还没有启用睡觉提醒。睡前这件事，几点叫你呀？");return
                }
                work.time.assign(sleep.scheduled(on:base).addingTimeInterval(-30*60),cal:cal)
            case .meal:
                work.time.day=original.time.day
                work.waitingMeal=true;draft=work;say("哪顿饭后呀？可以说「早饭」「午饭」或「晚饭」。");return
            case .breakfast,.lunch,.dinner:
                work.time.hour=anchor == .breakfast ? 8:anchor == .lunch ? 12:19
                work.time.minute=30
            }
            if !explicit && anchor != .soon,try work.time.resolveStart(now:now,cal:cal)<=now {
                work.time.day=date(1)
            }
            draft=work
            try reviewEvent(work,now:now,cal:cal)
        }
        func journey(_ input:ButlerDraft,_ travel:Int,_ extra:Int)throws {
            var work=input
            let trip=FlowerTrip(travel:travel,extra:extra)
            guard trip.valid else {throw ButlerQuestion("路程至少一分钟，含余量最多一天。想留多久？")}
            work.waitingTravel=false
            work.trip=trip
            work.time.lead=trip.total
            draft=work;proposal=nil
            try reviewEvent(work,now:now,cal:cal)
        }
        func event()throws->ButlerDraft {
            if let draft,!draft.todo,draft.repeating==nil,!draft.title.isEmpty {return draft}
            guard !inProgress,let previous,previous.start>now,diary.isCurrent(previous) else {
                throw ButlerQuestion("要赶哪件事呢？可以说「明早十点开会，路上四十分钟」。")
            }
            return ButlerDraft(editing:previous,proposed:previous,cal:cal)
        }
        lifeTurn=now
        do {
            switch intent {
            case .lunch:
                let rain=weather.outing(now:now)?.contains("伞")==true
                let menus=["番茄鸡蛋面配一份青菜","香菇豆腐饭配一碗汤","三明治配一小份沙拉","蔬菜炒饭配紫菜汤"]
                let n=cal.ordinality(of:.day,in:.year,for:now) ?? 0
                say(rain ? "今天可能要带伞，就近吃碗热汤面怎么样？":"中午试试"+menus[n%menus.count]+"，怎么样？")
            case .rest:
                guard !inProgress else {say("先确认或取消上一份草稿吧。");return}
                guard !schedule.readOnly else {say("暂时读不到日常提醒，没有做改动。");return}
                let alerts=schedule.workAlerts(now)
                guard !alerts.isEmpty else {say("今天没有待响的上下班提醒，可以安心休息啦。");return}
                proposal = .rest(alerts,today)
                say("只暂停今天剩下的工作提醒吗？起床、睡觉和花店日历都照常。")
            case .scene(let scene):lifeTurn=nil;greeting(scene,now:now)
            case .clarify(let reason):say(reason)
            case .carry:
                guard !inProgress else {say("先确认或取消上一份草稿吧。");return}
                let due=todos.pending.filter{$0.day<=today}
                guard !due.isEmpty,!todos.locked else {say("没有可顺延的待办。");return}
                proposal = .carry(due,today)
                say("把今天和之前未完成的 \(due.count) 项待办放到明天吗？已定时间的日程照旧。")
            case .shopping(let days,let names):
                guard !inProgress else {say("先核对上一份草稿。想继续加东西可以说「还有鸡蛋」。");return}
                shopping(names,day:date(days))
            case .append(let names):
                if case .shopping(let items)?=proposal,let first=items.first {
                    shopping(items.map{String($0.title.dropFirst())}+names,day:first.day)
                } else if let listDay {shopping(names,day:listDay)}
                else {say("想加在哪一天的清单里呀？")}
            case .remove(let names):
                guard case .shopping(let items)?=proposal,let first=items.first else {say("已经保存的待办，请说「删除待办 买牛奶」。");return}
                let list=items.map{String($0.title.dropFirst())}
                guard Set(names).isSubset(of:Set(list)) else {say("草稿里没找到这些东西，原清单保留。");return}
                shopping(list.filter{!names.contains($0)},day:first.day)
            case .shopDay(let days):
                guard case .shopping(let items)?=proposal else {say("请在待办里选择要延期的项目。");return}
                shopping(items.map{String($0.title.dropFirst())},day:date(days))
            case .fuzzy(let day,let anchor,let title):
                guard !inProgress else {say("先核对上一份草稿吧。");return}
                guard (1...60).contains(title.count),title.range(of:"提醒|[0-9一二三四五六七八九十]点|[0-9]:|每周|明天|后天|分钟后",options:.regularExpression)==nil else {say("请给一件要提醒的事和一个时间，比如「晚饭后提醒我洗衣服」。");return}
                var work=ButlerDraft()
                work.title=FlowerEvent.normalized(title)
                work.time.day=day.map(date)
                try meal(anchor,work,explicit:day != nil)
            case .mealAnswer(let anchor):
                guard let work=draft,work.waitingMeal else {return}
                try meal(anchor,work,explicit:work.time.day != nil)
            case .nudge(let minutes):
                guard var work=draft,work.approximate,!work.waitingMeal else {say("先告诉我是哪一顿饭吧。");return}
                try work.time.adjust(.init(target:nil,change:.shift(minutes)),now:now,cal:cal)
                draft=work;proposal=nil
                try reviewEvent(work,now:now,cal:cal,change:.shift(minutes))
            case .arrive(let phrase,let n,let extra):
                guard !inProgress else {say("还有上一份草稿。修改路程可以说「路上四十分钟」。");return}
                var words=ButlerLanguage.schedule(phrase),work=ButlerDraft()
                guard words.range(of:"每周|每天|每月|取消|删除|不想|不去|不用|不要|别提醒|不需要|待办|提前|改到|如果|假如|要是",options:.regularExpression)==nil else {say("请先说一个单次安排，再告诉我路程。");return}
                _=words.takePhrase("提醒我|叫我")
                try work.time.read(&words,now:now,cal:cal)
                guard (work.time.day != nil || work.time.hasTime),(1...60).contains(words.count) else {say("什么时候、去做什么呀？可以说「明早十点开会，路上四十分钟」。");return}
                work.title=FlowerEvent.normalized(Self.spokenTitle(words))
                guard let n else {
                    work.waitingTravel=true;draft=work
                    say("去「"+work.title+"」路上要多久？可以说「四十分钟」。")
                    return
                }
                try journey(work,n,extra ?? 0)
            case .route(let n,let extra):
                let work=try event()
                try journey(work,n,extra ?? work.trip?.extra ?? 0)
            case .reserve(let extra):
                let work=try event()
                guard let trip=work.trip else {say("路上要多久？可以说「路上四十分钟，再留十分钟」。");return}
                try journey(work,trip.travel,extra)
            case .departure:
                var work=try event()
                if let trip=work.trip {
                    let start=try work.time.resolveStart(now:now,cal:cal)
                    let leave=start.addingTimeInterval(Double(-trip.total)*60)
                    say(GardenDay(leave).label(now:now)+" "+ReminderSchedule.clock(leave)+" 出门，"+trip.note+"。")
                    if let previous {remember(previous,now:now)}
                } else {
                    work.waitingTravel=true;draft=work;proposal=nil
                    say("去「"+work.title+"」路上要多久？可以说「四十分钟」。")
                }
            }
        } catch let issue as ButlerQuestion {say(issue.message)}
        catch {say("时间没有算清楚，再告诉我一次吧。")}
    }
}
