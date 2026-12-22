import Foundation

@MainActor enum RecurrenceTests {
    static func run() {
        let id="dev.flower.repeat."+UUID().uuidString
        let prefs=UserDefaults(suiteName:id)!
        defer { prefs.removePersistentDomain(forName:id) }
        let cal=FlowerCalendar.calendar
        func date(_ month:Int,_ d:Int,_ h:Int,_ m:Int=0)->Date {
            cal.date(from:DateComponents(year:month==12 ? 2026:2027,month:month,day:d,hour:h,minute:m))!
        }
        let now=date(12,21,10)
        let diary=FlowerCalendar(prefs:prefs,now:now)
        let chat=NailvButler(diary:diary,todos:GardenTodos(prefs:prefs),schedule:ReminderSchedule(prefs:prefs,now:now))
        func send(_ s:String) {chat.send(s,now:now)}
        for (phrase,title,when,kind) in [
            ("每周三16点提醒我泡茶","泡茶",date(12,23,16),"每周三"),
            ("每周三下午两点提醒我开会","开会",date(12,23,14),"每周三"),
            ("每周三上午9:30点左右，提醒我散步","散步",date(12,23,9,30),"每周三"),
            ("每周一、三、五晚上七点提醒我跑步","跑步",date(12,21,19),"每周一、三、五"),
            ("每天早上八点提醒我喝水","喝水",date(12,22,8),"每天"),
            ("工作日 08:15 提醒我出门","出门",date(12,22,8,15),"周一至周五"),
            ("从明天开始隔天晚上八点提醒我浇花","浇花",date(12,22,20),"隔天"),
            ("每月 5 号上午九点提醒我交电费","交电费",date(1,5,9),"每月 5 日"),
            ("每月最后一天 18:00 提醒我记账","记账",date(12,31,18),"每月最后一天"),
            ("每周末下午三点提醒我逛公园","逛公园",date(12,26,15),"周末")
        ] {
            send(phrase)
            guard case .event(let item)?=chat.proposal else {fatalError(phrase+" "+(chat.lines.last?.text ?? ""))}
            precondition(item.title==title && item.start==when && item.recurrence?.label==kind,"\(phrase) \(item)")
            send("取消")
        }
        send("每周三10点提醒我泡茶")
        precondition(chat.proposal==nil && chat.lines.last?.text.contains("上午还是下午")==true)
        send("上午")
        guard case .event(let tea)?=chat.proposal else {fatalError("Clock clarification")}
        precondition(tea.start==date(12,23,10) && tea.recurrence?.label=="每周三")
        send("取消")
        send("每周三提醒我开会")
        precondition(chat.proposal==nil && chat.inProgress)
        send("下午三点，提前十分钟")
        send("确认")
        let first=date(12,23,14,50)
        let second=date(12,30,14,50)
        let third=date(1,6,14,50)
        precondition(diary.events.count==1 && diary.events(on:second).count==1)
        let a=diary.due(at:first).first!
        precondition(diary.claimWeixin(a,now:first) && !diary.claimWeixin(a,now:first))
        precondition(diary.respond(a,delay:5,now:first))
        let delayed=diary.due(at:first.addingTimeInterval(300)).first!
        precondition(diary.claimWeixin(delayed,now:delayed.fire) && diary.respond(delayed,delay:0,now:delayed.fire))
        let restored=FlowerCalendar(prefs:prefs,now:second)
        precondition(restored.due(at:first.addingTimeInterval(380)).isEmpty && restored.due(at:second).count==1)
        precondition(restored.claimWeixin(restored.due(at:second)[0],now:second))
        let item=restored.events(on:third)[0]
        precondition(restored.except(item) && restored.events(on:third).isEmpty)
        precondition(restored.events(on:date(1,13,15)).count==1 && !restored.except(item))
        let jan13=restored.events(on:date(1,13,15))[0]
        var single=jan13
        single.title="只改本周"
        single.start=date(1,13,16)
        precondition(restored.except(jan13,replacement:single,now:second))
        let jan20=restored.events(on:date(1,20,15))[0]
        var group=jan20
        group.recurrence?.hour=17
        precondition(restored.save(group,now:second,replacing:jan20))
        let moved=restored.events(on:date(1,13,12))
        precondition(moved.count==1 && moved.first?.start==date(1,13,16) && moved.first?.recurrence==nil)
        precondition(restored.events(on:third).isEmpty && restored.events(on:date(1,20,12))[0].start==date(1,20,17))
        let month=FlowerRepeat(.monthly,start:date(12,31,16))
        precondition(month.on(date(2,28,12))==nil && month.first(onOrAfter:date(2,1,12))==date(3,31,16))
        var end=FlowerRepeat(.monthEnd,start:date(12,31,16))
        end.until=GardenDay(date(2,28,12))
        precondition(end.on(date(2,28,12))==date(2,28,16) && end.on(date(3,31,12))==nil)
        let alt=FlowerRepeat(.alternate,start:date(3,13,14))
        precondition(alt.on(date(3,14,11))==nil && alt.on(date(3,15,12))==date(3,15,14))
        send("删除日程 开会")
        precondition(chat.proposal==nil)
        send("跳过下次 开会")
        send("确认")
        precondition(diary.events(on:first).isEmpty && diary.events(on:second).count==1)
        send("删除重复日程 开会")
        send("确认")
        precondition(diary.events.isEmpty)
        print("PASS natural recurring reminders, weekdays, month ends, DST, exceptions, acknowledgement, snooze, WeChat claims across restart and series deletion")
    }
}
