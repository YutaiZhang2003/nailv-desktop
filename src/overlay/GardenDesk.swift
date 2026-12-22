import Foundation
import Combine

// An opaque, finite vocabulary is the only data passed to the Live2D process.
enum GardenReaction:String, CaseIterable {
    case think, note, done, tea, sleep, pout, hello, message, smile, paper
    static func social(_ text:String) -> Self? {
        let s=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if s.contains("晚安") || s.contains("睡觉啦") || s.contains("去睡了") {return .sleep}
        if ["好累","累了","累死","辛苦","没精神","好困","不开心","难过","心情不好"].contains(where:s.contains) {return .tea}
        if ["你好","早上好","早安","嗨","在吗"].contains(where:s.hasPrefix) {return .hello}
        if ["谢谢","太棒","好耶","开心"].contains(where:s.contains) {return .smile}
        return nil
    }
}

struct GardenChange:Equatable {
    let id=UUID()
    let title:String
    let detail:String
    let phone:Bool
}

// Undo steps stay in RAM. A step belongs to the actual successful write,
// including a whole repeat exception, not to a proposal or an AI response.
final class GardenHistory:ObservableObject {
    private struct Step {
        let change:GardenChange
        let reverse:()->Bool
    }
    private var steps:[Step]=[]
    @Published private(set) var latest:GardenChange?
    var react:(GardenReaction)->Void = {_ in}
    var phone=false
    private var rollingBack=false
    func record(_ title:String,_ detail:String,cue:GardenReaction = .note,reverse:@escaping ()->Bool) {
        guard !rollingBack else {return}
        let change=GardenChange(title:title,detail:detail,phone:phone)
        steps.append(Step(change:change,reverse:reverse))
        if steps.count>12 {steps.removeFirst()}
        latest=change
        react(cue)
    }
    @discardableResult func undo(_ id:UUID,fromPhone:Bool=false)->Bool {
        guard !rollingBack,let last=steps.last,last.change.id==id,!fromPhone || last.change.phone else {return false}
        rollingBack=true
        defer {rollingBack=false}
        guard last.reverse() else {clear();return false}
        steps.removeLast()
        latest=steps.last?.change
        react(.smile)
        return true
    }
    func clear(){steps=[];latest=nil}
    func forgetPhone(){
        steps.removeAll{$0.change.phone}
        latest=steps.last?.change
    }
}

enum BriefEdition:String,Codable,CaseIterable,Identifiable {
    case morning, evening
    var id:String {rawValue}
    var title:String {self == .morning ? "花店早报":"花店晚报"}
    var symbol:String {self == .morning ? "sun.max.fill":"moon.stars.fill"}
    var hours:Range<Int> {self == .morning ? 0..<12 : 12..<24}
    var defaultMinute:Int {self == .morning ? 8*60:21*60}
    var minutes:Range<Int> {hours.lowerBound*60..<hours.upperBound*60}
    var defaultTime:String {String(format:"%02d:%02d",defaultMinute/60,defaultMinute%60)}
    static func request(_ word:String)->Self? {
        guard word.contains("早报") || word.contains("晚报") else {return nil}
        let query=word.replacingOccurrences(of:"^(?:请|麻烦)?(?:奶绿)?(?:帮我|给我|我想)?(?:看一下|看看|看下|看|来一份|打开|生成|读一下)?(?:今天的?|今日)?(?:花店)?([早晚]报)(?:呀|吧|呢|吗)?[。？！!?]?$",with:"$1",options:.regularExpression)
        switch query {
        case "早报","花店早报","今日早报","今天的早报","看看早报","给我早报":return .morning
        case "晚报","花店晚报","今日晚报","今天的晚报","看看晚报","给我晚报":return .evening
        default:return nil
        }
    }
    static func deskCommand(_ word:String)->Bool {
        request(word) != nil || ["撤销","撤回上一步","撤销上一步","撤销上次操作","待办移到明天","把未完成的待办移到明天","未完成的移到明天"].contains(word)
    }
}

struct GardenBrief {
    struct Row:Identifiable {
        let id=UUID()
        let time:String
        let text:String
        let symbol:String
    }
    let edition:BriefEdition
    let now:Date
    let day:GardenDay
    let rows:[Row]
    let tasks:[GardenTodo]
    let finished:[GardenTodo]
    var completed:Int {finished.count}
    let hidden:Bool
    let issue:Bool
    var dateLabel:String {
        let week=FlowerRepeat.names[FlowerRepeat.weekday(now,FlowerCalendar.calendar)-1]
        return "\(day.month) 月 \(day.day) 日 · 周"+week
    }
    var heading:String {
        if issue {return "部分记录暂时读不到，请先检查本机数据。"}
        if edition == .evening {
            return completed==0 ? "今天也辛苦啦，给自己留一点时间。":"今天完成了 \(completed) 项待办，辛苦啦！"
        }
        return rows.isEmpty && tasks.isEmpty ? "早安，今天可以慢慢来。":"早安，今天从哪件小事开始呢？"
    }
    @MainActor init(_ edition:BriefEdition,diary:FlowerCalendar,todos:GardenTodos,schedule:ReminderSchedule,
                    now:Date=Date(),phone:Bool=false,hidden:Bool=false) {
        self.edition=edition;self.now=now;self.hidden=hidden
        let today=GardenDay(now)
        day=today
        issue=diary.readError || todos.locked || schedule.readOnly
        let cal=FlowerCalendar.calendar
        let target = edition == .morning ? now:cal.date(byAdding:.day,value:1,to:now)!
        var agenda=diary.events(on:target).filter{!phone || !$0.isLive}.map {
            ($0.start,hidden ? ($0.isLive ? "直播":"个人日程"):$0.title,$0.isLive ? "play.rectangle":"calendar")
        }
        for r in schedule.rules where r.runs(on:target) {
            agenda.append((r.scheduled(on:target),hidden ? "日常提醒":r.activity.spec.title,"alarm"))
        }
        rows=agenda.sorted{$0.0<$1.0}.map{Row(time:ReminderSchedule.clock($0.0),text:$0.1,symbol:$0.2)}
        tasks=todos.pending.filter{$0.day<=today}
        finished=todos.finished.filter{$0.completed.map{GardenDay($0)==today} ?? false}
    }
    var agendaLabel:String {edition == .morning ? "今天的安排":"明天的安排"}
    func taskName(_ item:GardenTodo)->String {hidden ? "个人待办":item.title}
    var text:String {
        var lines=[edition.title+" · "+dateLabel,heading,agendaLabel+" · "+String(rows.count)+" 项"]
        if edition == .evening && !hidden && !finished.isEmpty {
            let summary=finished.prefix(3).map{taskName($0)}.joined(separator:"、")
            lines.insert("已完成 · "+summary+(completed>3 ? " 等":""),at:2)
        }
        lines += rows.prefix(6).map{$0.time+"  "+($0.symbol=="play.rectangle" ? "直播 · ":"")+$0.text}
        if rows.count>6 {lines.append("另有 \(rows.count-6) 项安排")}
        lines.append("待办未完成 · \(tasks.count) 项")
        lines += tasks.prefix(4).map{($0.priority == .high ? "★ ":"· ")+taskName($0)}
        if tasks.count>4 {lines.append("另有 \(tasks.count-4) 项待办")}
        if !tasks.isEmpty && edition == .evening && !issue && !hidden {lines.append("要把未完成的待办移到明天吗？可以说「待办移到明天」。")}
        return lines.joined(separator:"\n")
    }
}

// The welcome window edits a copy until the user finishes the guide.
struct BriefSchedule:Equatable {
    var enabled:Bool
    var minute:Int
}

// The two print runs use local civil dates. Wake-up before noon catches the
// morning edition. A missed morning never arrives alongside the evening one.
final class BriefDelivery {
    let prefs:UserDefaults
    init(_ prefs:UserDefaults){self.prefs=prefs}
    static let phoneKey="flower.briefs.phone"
    static let reactionKey="flower.reactions"
    static func key(_ e:BriefEdition)->String {"flower.briefs."+e.rawValue}
    func enabled(_ e:BriefEdition)->Bool {prefs.bool(forKey:Self.key(e))}
    func minute(_ e:BriefEdition)->Int {
        let m=prefs.object(forKey:Self.key(e)+".minute") as? Int ?? e.defaultMinute
        return e.minutes.contains(m) ? m:e.defaultMinute
    }
    func schedule(_ e:BriefEdition)->BriefSchedule {
        BriefSchedule(enabled:enabled(e),minute:minute(e))
    }
    func save(_ schedule:BriefSchedule,for e:BriefEdition) {
        let key=Self.key(e)
        if schedule.minute == e.defaultMinute || !e.minutes.contains(schedule.minute) {
            prefs.removeObject(forKey:key+".minute")
        } else {
            prefs.set(schedule.minute,forKey:key+".minute")
        }
        prefs.set(schedule.enabled,forKey:key)
    }
    func claim(now:Date,phone:Bool,cal:Calendar=FlowerCalendar.calendar)->BriefEdition? {
        let hour=cal.component(.hour,from:now)
        let e:BriefEdition=hour<12 ? .morning:.evening
        guard enabled(e), !phone || prefs.bool(forKey:Self.phoneKey) else {return nil}
        let key=Self.key(e)+(phone ? ".phoneDays":".deskDays")
        let day=FlowerRepeat.key(now,cal)
        var dates=prefs.array(forKey:key) as? [Int] ?? []
        guard !dates.contains(day),hour*60+cal.component(.minute,from:now)>=minute(e) else {return nil}
        dates.append(day)
        prefs.set(Array(dates.suffix(14)),forKey:key)
        return e
    }
}

// Derived from local transport status only. Checking this never requests a
// key, opens a QR code, sends test traffic or exposes the paired account ID.
struct GardenDiagnostic {
    enum Action:String {
        case pair="扫码连接", unlock="重试钥匙串", rebind="重新授权…", retry="立即重连", manage="管理微信…", none=""
    }
    let title:String
    let hint:String
    let action:Action
    var details:[String]=[]
    var healthy=false
    static func explain(state:String,bound:Bool,saved:Bool,temporary:Bool,context:Bool,sync:Bool,
                        push:Bool,calendar:Bool,details:[String])->Self {
        func result(_ title:String,_ hint:String,_ action:Action = .none,_ ok:Bool=false)->Self {
            Self(title:title,hint:hint,action:action,details:details,healthy:ok)
        }
        switch state {
        case "unlocking":return result("等待钥匙串","请在 Mac 的系统窗口允许 NailvTasks 读取「花店弹幕机 · 微信小管家」。不要在聊天中输入密码。")
        case "locked":return result("钥匙串未授权","请解锁 Mac 的登录钥匙串，点重试，再在系统窗口确认。无需重新扫码。",.unlock)
        case "expired":return result("微信登录已失效","重新授权会先询问是否断开。用本人微信重新扫码，再开启需要的同步选项。",saved ? .rebind:.pair)
        case "retry":return result("网络暂时中断","正在自动重试。请检查 Mac 网络连接，保持弹幕机运行。",.retry)
        case "unsent":return result("最近一次发送未确认","请在原 ClawBot 私聊发「同步状态」刷新通道。未确认的消息不会自动重发。",.manage)
        case "connecting":return result("正在连接微信","等待微信返回连接状态，保持 Mac 联网。")
        case "qr","scanned","pin","loading","failure":return result("正在绑定微信","请在绑定窗口继续，二维码过期后可刷新。",.pair)
        default:break
        }
        if !bound {return saved ? result("尚未恢复连接","请重试读取本机保存的绑定。",.unlock):result("尚未连接","仅绑定本人微信。扫码连接后在 ClawBot 私聊发送「报到」。",.pair)}
        if temporary {return result("绑定仅在本次运行有效","钥匙串写入失败。请解锁钥匙串，在管理微信中断开后重新扫码。",.manage)}
        if !context {return result("等待首次私聊","请用扫码的微信在 ClawBot 私聊发「报到」，建立可回复的会话。",.manage)}
        return result("微信已连接",(sync ? "可查改日历和待办。":"日历和待办同步已关闭。") +
            (!push ? "手机提醒总开关已关闭。":calendar ? "个人日历推送已开启。":"仅开启日常提醒。") +
            "可在本人私聊发「同步状态」核对。",.manage,true)
    }
}
