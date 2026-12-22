import Foundation

// Fixed daily reminders also work when personal calendar sync is disabled.
enum WXAssistant {
    static func prompt(_ notice:ReminderNotice) -> String {
        "奶绿 · Mac 本地时间 "+notice.clock+" · "+notice.activity.spec.title+"\n"+notice.message +
        "\n回复「知道啦」「5 分钟后」或「10 分钟后」。"
    }
    static func command(_ input:String) -> String {
        var text = input.precomposedStringWithCompatibilityMapping.lowercased()
            .filter{ !$0.isWhitespace && !"，。！？、~!?,.".contains($0) }
        for prefix in ["奶绿小管家","小管家","奶绿","奶姐"] where text.hasPrefix(prefix) {
            text=String(text.dropFirst(prefix.count))
            break
        }
        return text
    }
    static func delay(_ command:String) -> Int? {
        switch command {
        case "知道啦","知道了","收到","下班了","已下班","我下班了","确认","好啦","我走啦": return 0
        case "5","5分钟","5分钟后","五分钟后","五分钟","再等5分钟","延后5分钟","5分钟后提醒我": return 5
        case "10","10分钟","10分钟后","十分钟后","十分钟","再等10分钟","延后10分钟","10分钟后提醒我": return 10
        default: return nil
        }
    }
    static func reply(_ input:String,schedule:ReminderSchedule,now:Date, sentAt:Date? = nil) -> String {
        let command = Self.command(input)
        let current = schedule.due(at:now)
        let off = "日程尚未启用。请在 Mac 的「花店弹幕机 → 日程表」中选择一项，勾选「启用提醒」。"
        func next(_ kind:Activity? = nil, countdown:Bool = false) -> String {
            var line = schedule.nextLabel(at:now,only:kind).replacingOccurrences(of:"　",with:" ")
            if countdown, let t = schedule.next(after:now,only:kind)?.fire,
               ReminderSchedule.calendar.isDate(now,inSameDayAs:t) {
                let mins = max(1,Int(ceil(t.timeIntervalSince(now)/60)))
                line += mins >= 60 ? "，还有 \(mins/60) 小时 \(mins%60) 分钟" : "，还有 \(mins) 分钟"
            }
            return line
        }
        func status() -> String {
            if let current { return prompt(current) }
            return schedule.enabled ? next(countdown:true)+"（Mac 本地时间）。" : off
        }
        if let on = switchRequest(input) {
            return on ? "微信提醒已开启。\n"+status() : "已关闭微信日程提醒。Mac 上的弹幕提醒照常保留。"
        }
        if let delay = delay(command) {
            guard let current else { return schedule.enabled ? "现在没有待确认的提醒。"+status() : off }
            // A reply queued before a new reminder must never dismiss it.
            if let sentAt, sentAt.timeIntervalSince1970.rounded(.down) < current.fire.timeIntervalSince1970.rounded(.down) {
                return "已经到下一项啦。\n"+prompt(current)
            }
            if command.contains("下班") && current.activity != .finish {
                return "收到，当前这项还给你留着。\n"+prompt(current)
            }
            if let conflict = schedule.respond(current,delay:delay,now:now) {
                return "下一项快到啦，已收起本次提醒。\(conflict.clock) 照常提醒你\(conflict.activity.spec.title)。"
            }
            if delay == 0 { return current.activity.spec.reply+"\n"+next()+"（Mac 本地时间）。" }
            let when = ReminderSchedule.clock(now.addingTimeInterval(Double(delay)*60))
            return "好呀，按 Mac 本地时间 \(when) 再提醒你\(current.activity.spec.title)。电脑上也延后了 \(delay) 分钟。"
        }
        if ["日程","日程表","查日程","安排","今天","今天的日程","今日日程","今天的安排"].contains(command) {
            guard schedule.enabled else { return off }
            let todayOnly = command.hasPrefix("今")
            let rows = schedule.rules.filter { todayOnly ? $0.runs(on:now) : $0.enabled }
            var lines = [todayOnly ? "今天的安排 · Mac 本地时间" : "奶绿的日程表 · Mac 本地时间"]
            lines += rows.map { todayOnly ? $0.timeLabel+"　"+$0.activity.spec.title : $0.label }
            if rows.isEmpty { lines.append("今天没有安排。") }
            if let current { lines.append("待确认 · "+current.clock+" "+current.activity.spec.title) }
            lines.append(next())
            return lines.joined(separator:"\n")
        }
        if ["下班","几点下班","下班时间","还有多久下班","什么时候下班","今天几点下班","收工","几点收工"].contains(command) {
            guard schedule[.finish].enabled else { return "下班提醒已关闭。" }
            if let current, current.activity == .finish { return prompt(current) }
            return "周一至周五，按 Mac 本地时间 "+schedule[.finish].timeLabel+" 下班。\n"+next(.finish,countdown:true)+"。"
        }
        if ["状态","提醒","还有多久","下一项","下次提醒"].contains(command) { return status() }
        if ["","在吗","在不在","你好","哈喽","报到","签到","早安","hi","hello","连接","测试"].contains(command) {
            return "我在呀，奶绿报到！\n"+status()+"\n发「日程」看全部，发「今天」看当天安排。需要推送时请发「开启微信提醒」。"
        }
        return "我是奶绿，帮你记着每天的安排。\n「日程」看全部，「今天」看当天\n「下一项」查提醒，「几点下班」查下班时间\n「知道啦」收起本次提醒\n「5 分钟后」「10 分钟后」晚点再叫你\n「关闭微信提醒」「开启微信提醒」只调整微信推送。"
    }
    static func switchRequest(_ input:String) -> Bool? {
        let v=command(input)
        if ["开启微信提醒","打开微信提醒"].contains(v) {return true}
        if ["关闭微信提醒","停止微信提醒","取消微信提醒"].contains(v) {return false}
        return nil
    }
}
