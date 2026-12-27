import Foundation

// Independent phone draft. These commands must stay on-device even if
// automatic replies for casual conversations are enabled.
@MainActor final class WeixinButler {
    private let chat:NailvButler
    private let schedule:ReminderSchedule
    var diary:FlowerCalendar { chat.diary }
    var weather:FlowerWeather {chat.weather}
    func report(_ edition:BriefEdition,now:Date)->String {
        GardenBrief(edition,diary:diary,todos:chat.todos,schedule:schedule,now:now,phone:true,hidden:diary.hidesTitles).text
    }
    private var pendingSince:Date?
    private var lastInput:Date?
    private var choices:[BoardNotice]=[]
    private var offeredAt:Date?
    private let lifetime:TimeInterval=600

    init(diary:FlowerCalendar,todos:GardenTodos,schedule:ReminderSchedule,prefs:UserDefaults = .standard,weatherAPI:FlowerTransport=FlowerHTTPS()) {
        let sky=FlowerWeather(prefs:prefs,phone:true,transport:weatherAPI)
        chat=NailvButler(diary:diary,todos:todos,schedule:schedule,fromWeixin:true,weather:sky)
        self.schedule=schedule
    }

    func reset() {
        chat.clear()
        pendingSince=nil
        lastInput=nil
        choices=[]
        offeredAt=nil
    }

    func endFollowUp() {chat.endFollowUp()}

    func needsLocal(_ input:String,now:Date)->Bool {
        if weather.question(input,now:now) != nil || chat.lifeIntent(input,now:now) != nil {return true}
        if chat.inProgress {
            if let since=pendingSince,now.timeIntervalSince(since)>lifetime {
                chat.clear();pendingSince=nil
            } else {return true}
        }
        let word=WXAssistant.command(input)
        if chat.agendaFollowUp(input,now:now) != nil || ButlerFollowUp.isLocalRequest(input,pending:false) {return true}
        if BriefEdition.deskCommand(word) || word.hasPrefix("撤销") {return true}
        if WXAssistant.switchRequest(input) != nil || WXAssistant.delay(word.components(separatedBy:"#")[0]) != nil {return true}
        switch word {
        case "","帮助","使用说明","你能做什么","同步状态","状态","报到","签到","连接","测试","开启微信ai","关闭微信ai",
             "今天","今日","明天","明日","后天","未来七天","还有多久","下一项","还有什么没做","下班","收工","几点收工",
             "好","好的","是的","没错","可以","确定","保存","确认添加","算了","不要了","放弃","不保存","不对":
            return true
        default:break
        }
        let privateIntents=[
            "日程|日历|安排|提醒|待办|代办|todo|清单|优先级|闹钟|叫我|确认|取消|微信推送|^(?:记忆|记住|忘记|清空对话)",
            "延期|延后|推迟|删除|移除|跳过|重命名|改名|改到|改成|改为|改在|设为|调整到|移到|挪到|修改为|标为",
            "几点下班|下班时间|多久下班|什么时候下班|有什么事|有什么计划|还有什么事|有什么要做|未完成",
            "(?:^|把|将|请|帮我)(?:做完|完成|记下|记录|添加|设置|新建)|(?:已完成|完成了|做完了)$",
            "每(?:个|天|周|月|日|晚|早|隔)|隔天|(?:小时|分钟|分|天)后|[0-9零〇一二两三四五六七八九十]+(?:点|时|:|月|号)",
            "(?:明天|后天|周末|下周|今早|明早|明晚|今晚|下午|上午|早上|晚上|中午|周[一二三四五六日天1-7]|星期[一二三四五六日天1-7]).*(?:去|帮我|记下|要做|开会|取|买|工作|上班|提交|交费|缴费|见面)"
        ]
        // In casual speech 一点也不怕 is an intensifier. Ignore only that
        // adverb in the clock checks. Keep dated times and other commands
        // local, and leave the actual message unchanged.
        var raw=input
        if input.contains("一点"),word.range(of:"今天|明天|后天|星期|周|午|早|晚|夜|凌晨|[0-9一二三四五六七八九十]一点",options:.regularExpression)==nil {
            raw=raw.replacingOccurrences(of:"一点儿?(?:也|都)(?=不|没)",with:"完全",options:.regularExpression)
        }
        let routingWord=WXAssistant.command(raw)
        if privateIntents.contains(where:{routingWord.range(of:$0,options:.regularExpression) != nil}) {return true}
        if FlowerPlanRequest.detects(raw,aiMode:true) {return true}
        var clock=ButlerTime()
        do {try clock.read(&raw,now:now,cal:FlowerCalendar.calendar)}
        catch {return true}
        // A time of day alone is common in casual chat ("今晚吃什么").
        // A clock, an explicit command, or a bare date stays local.
        return clock.hour != nil || (clock.day != nil && raw.butlerTrimmed.isEmpty)
    }

    static let help="""
    花店早报 / 晚报 · 待办移到明天 · 撤销上一步
    奶绿和 Mac 共用花店日历、待办。时间跟随 Mac。
    查安排 · 今天 / 明天 / 日程 / 待办 / 下一项
    查天气 · 上海天气 / 那明天呢 / 明天下午要带伞吗
    日常 · 早安 / 我要出门了 / 今天就到这里吧 / 晚安
    连续添加 · 明天记得买牛奶 / 还有鸡蛋和面包
    估时间 · 晚饭后提醒我洗衣服 / 再晚一点
    倒推出门 · 明早十点开会 / 路上四十分钟 / 再留十分钟
    记提醒 · 明晚七点提醒我散步
    重复 · 每周三晚上七点提醒我散步 / 跳过下次 散步
    改时间 · 把日程 散步改到明天 19:30
    接着改 · 晚半小时 / 提前十分钟叫我
    改日常 · 把日常提醒 起床改到 07:45
    写待办 · 待办 取快递
    改待办 · 把取快递推迟到明天 / 完成取快递
    删除 · 删除日程 散步 / 删除待办 取快递
    核对后回「确认」或「取消」。到点后回「知道啦」或「5分钟后」。
    开启微信提醒 / 关闭微信提醒 · 只控制手机推送。
    """

    func reply(_ input:String,now:Date,sentAt:Date?,push:Bool,calendarPush:Bool) -> String {
        let word=WXAssistant.command(input)
        let sent=sentAt ?? now
        let stale=lastInput.map { sent < $0 } ?? false
        if !stale { lastInput=sent }
        let expired=pendingSince.map { now.timeIntervalSince($0) > lifetime || now < $0 } ?? false
        if expired { chat.clear(); pendingSince=nil }
        chat.refresh(now:now)
        let correction=ButlerFollowUp.parse(input,now:now) != nil
        let life=chat.lifeIntent(input,now:now)
        if !stale && !correction && life==nil && chat.agendaFollowUp(input,now:now)==nil {chat.endFollowUp()}
        let status = "日历和待办已同步 · "+diary.zoneLabel+"\n日常提醒"
            + (push ? "已开启":"已关闭")+" · 个人日历推送"+(calendarPush ? "已开启":"已关闭")
        if WXAssistant.switchRequest(input) != nil || word=="同步状态" {return status}
        switch word {
        case "帮助","你能做什么","使用说明":return Self.help
        case "报到","签到","在吗","在不在","你好","哈喽","hi","hello","连接","测试","":
            return "我在呀，奶绿报到！\n"+status+"\n发「今天」看安排，发「帮助」看用法。"
        case "日历","日程","日程表","查日程","查看日历","查看日程","安排","本周日程","未来七天":
            return calendarSummary(now)
        case "状态","提醒","还有多久","下一项","下次提醒","待确认提醒":
            let due=pending(now)
            if !due.isEmpty {return offer(due,now:now)}
            return next(now)
        case "下班","几点下班","下班时间","还有多久下班","什么时候下班","今天几点下班","收工","几点收工","已下班":
            return WXAssistant.reply(input,schedule:schedule,now:now,sentAt:sentAt)
        case "下班了","我下班了":
            if let due=schedule.due(at:now),["finish","research"].contains(due.activity.rawValue) {
                return WXAssistant.reply(input,schedule:schedule,now:now,sentAt:sentAt)
            }
        default:break
        }

        // Explicit confirmation belongs only to the phone draft. It cannot
        // acknowledge a reminder or confirm a Mac conversation, even on restart.
        let clarifying=chat.inProgress && chat.proposal==nil
        let editingTime=correction && (chat.inProgress || pending(now).isEmpty)
        let answeringTime=(clarifying && word.hasSuffix("分钟后") && pending(now).isEmpty)
            || (chat.waitingForInterval && ButlerFollowUp.intervalAnswer(word) != nil)
        if word != "确认",life==nil,!editingTime, !answeringTime,
           let text=respondToReminder(word,now:now,sentAt:sentAt) {return text}
        guard !stale else { return "这条消息比上一条更早，没有操作。请重新发一次。" }
        let normalized=ButlerLanguage.schedule(input).filter{!$0.isWhitespace}
        let approvals=["好","好的","是的","没错","可以","确定","保存","确认添加","确认"]
        if word != "确认" && (approvals.contains(word) || approvals.contains(normalized)) {
            return chat.proposal == nil ? "没有待确认的草稿。" : "请回复「确认」保存，或回复「取消」。"
        }
        if expired && word=="确认" {return "草稿已超过 10 分钟，没有保存。请再说一次。"}
        let prompt:String
        switch word {
        case "今天","今日":prompt=clarifying || life != nil ? input:"今天有什么安排"
        case "明天","明日":prompt=clarifying || life != nil ? input:"明天有什么安排"
        case "后天":prompt=clarifying ? input:"后天有什么安排"
        case "待办","待办事项","代办","清单","查待办":prompt="待办清单"
        default:prompt=input
        }
        let previous=chat.proposal
        chat.send(prompt,now:now)
        let answer=chat.takeReply()
        if let plan=chat.proposal {
            if plan != previous {pendingSince=now}
            var lines=[plan.verb+"「"+plan.title+"」",plan.subtitle(in:FlowerCalendar.calendar)]
            if case .edit(let original,let updated)=plan, original.title != updated.title {lines.insert("原待办「"+original.title+"」",at:0)}
            lines.append("按 Mac 时间，10 分钟内回复「确认」或「取消」。")
            let question=lines.joined(separator:"\n")
            return plan != previous ? question : String(answer.prefix(700))+"\n\n仍待确认 · "+question
        }
        pendingSince=chat.inProgress ? pendingSince ?? now : nil
        return answer.count>1000 ? String(answer.prefix(960))+"\n更多安排请在 Mac 上查看。" : answer
    }

    private func calendarSummary(_ now:Date) -> String {
        let cal=FlowerCalendar.calendar
        let first=cal.startOfDay(for:now)
        let events=diary.upcoming(from:first,days:7).filter { !$0.isLive }
        var rows=["花店日历 · Mac "+diary.zoneLabel]
        rows += schedule.rules.filter(\.enabled).map(\.label)
        rows.append("从今天起七天内的个人日程")
        rows += events.prefix(10).map { CalendarReminder($0).timeLabel+"  "+$0.recurrenceNote+$0.title }
        if diary.readError {rows.append("花店日历暂时无法读取。")}
        else if events.isEmpty {rows.append("暂无安排。")}
        if events.count>10 {rows.append("另有 \(events.count-10) 项，请在 Mac 上查看。")}
        rows.append(chat.todos.locked ? "待办暂时无法读取。" : "未完成待办 \(chat.todos.pending.count) 项，发「待办」查看。")
        return rows.joined(separator:"\n")
    }

    private func next(_ now:Date) -> String {
        let daily=schedule.next(after:now)
        if let event=diary.nextPersonal(after:now),daily.map({event.fire <= $0.fire}) ?? true {
            return "下一项 · "+GardenDay(event.fire).label(now:now)+" "+ReminderSchedule.clock(event.fire)+" "+event.title+"（Mac 本地时间）"
        }
        return daily == nil ? "暂时没有下一项提醒。" : schedule.nextLabel(at:now)+"（Mac 本地时间）"
    }

    private func pending(_ now:Date) -> [BoardNotice] {
        let events=diary.due(at:now).filter{!$0.isLive}.map(BoardNotice.event)
        return events + (schedule.due(at:now).map{[.daily($0)]} ?? [])
    }
    private func offer(_ due:[BoardNotice], now:Date) -> String {
        choices=Array(due.prefix(10))
        offeredAt=now
        let header=due.count>1 ? "有 \(due.count) 条待确认提醒，请选一条。" : "待确认提醒"
        let list=choices.enumerated().map { index,item in
            let clock:String
            switch item {
            case .event(let e): clock=ReminderSchedule.clock(e.fire)
            case .daily(let n): clock=n.clock
            }
            return "#\(index+1)  \(clock)  "+item.title(privateMode:false)
        }
        return ([header]+list+["回复「知道啦 #1」或「5分钟后 #1」，也可以延后 10 分钟。"]).joined(separator:"\n")
    }
    private func respondToReminder(_ word:String,now:Date,sentAt:Date?) -> String? {
        let parts=word.components(separatedBy:"#")
        guard let action=parts.first, action != "确认", let delay=WXAssistant.delay(action) else {return nil}
        let due=pending(now)
        guard !due.isEmpty else { return "现在没有待确认的提醒。" }
        let notice:BoardNotice
        if parts.count==1 && due.count==1 && (choices.isEmpty || choices==due) { notice=due[0] }
        else if parts.count==2, let index=Int(parts[1]), index>0, index<=choices.count,
                let at=offeredAt, now.timeIntervalSince(at)<=lifetime,
                due.contains(choices[index-1]), (sentAt ?? now).timeIntervalSince(at) >= -1 {
            notice=choices[index-1]
        } else { return offer(due,now:now) }
        choices=[]
        offeredAt=nil
        switch notice {
        case .daily:
            return WXAssistant.reply(action,schedule:schedule,now:now,sentAt:sentAt)
        case .event(let event):
            guard (sentAt ?? now).timeIntervalSince1970.rounded(.down)>=event.fire.timeIntervalSince1970.rounded(.down),
                  diary.respond(event,delay:delay,now:now) else {return "提醒已变化，没有操作。\n"+offer(due,now:now)}
            if delay==0 {return "已收起「\(event.title)」，Mac 上也同步了。"}
            let clock=ReminderSchedule.clock(now.addingTimeInterval(Double(delay)*60))
            return "「\(event.title)」已延后 \(delay) 分钟，Mac 本地时间 \(clock) 再提醒你。"
        }
    }
}
