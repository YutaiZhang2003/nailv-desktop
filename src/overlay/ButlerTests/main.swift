import Foundation

@main struct ButlerTests {
    @MainActor static func main() async throws {
        let domain = "nailv.butler.test."+UUID().uuidString
        let prefs = UserDefaults(suiteName:domain)!
        defer { prefs.removePersistentDomain(forName:domain) }
        let cal = FlowerCalendar.calendar
        func date(_ day:Int, _ hour:Int=0,_ minute:Int=0) -> Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:hour,minute:minute))!
        }
        let now=date(21,10)
        let book=FlowerCalendar(prefs:prefs,now:now)
        let todos=GardenTodos(prefs:prefs)
        let schedule=ReminderSchedule(prefs:prefs,now:now)
        let original=prefs.dictionary(forKey:ReminderSchedule.key)! as NSDictionary
        let chat=NailvButler(diary:book,todos:todos,schedule:schedule)
        func send(_ s:String) { chat.send(s,now:now) }
        func reminder(_ time:Date,_ title:String,lead:Int=0) {
            guard case let .event(e)?=chat.proposal else {
                fatalError("missing event: "+(chat.lines.last?.text ?? "?"))
            }
            precondition(e.title == title && e.start == time && e.lead == lead,"unexpected \(e)")
        }
        for preset in DayPreset.suggestions {
            var draft = FlowerEvent(start:date(23,14),lead:10)
            let id = draft.id
            preset.apply(to:&draft)
            precondition(draft.id == id && draft.title == preset.title && draft.lead == 10)
            precondition(draft.start == date(23,preset.hour,preset.minute))
            send(preset.tomorrow)
            reminder(date(22,preset.hour,preset.minute),preset.title)
            send("取消")
        }
        for title in ["买菜","取快递","交电费","下班顺路取快递"] {
            send("待办 "+title)
            guard case .add(let task)? = chat.proposal else {fatalError("expected a todo")}
            precondition(task.title == title && task.day == GardenDay(now))
            send("取消")
        }
        precondition(todos.items.isEmpty && book.events.isEmpty && !schedule.enabled)
        try await ConversationTests.run()
        try await RecallTests.run()
        try FollowUpTests.run()
        try await WeatherTests.run()
        try await LanguageTests.run()
        try await LifeTests.run()
        try MemoryTests.run()
        try GardenTests.run()
        try PlanningTests.run()
        RecurrenceTests.run()
        print("PASS editable daily suggestions, selected day, lead time and cancel without saving")
        send("奶绿，明天下午三点提醒我开组会")
        reminder(date(22,15),"开组会")
        precondition(book.events.isEmpty)
        send("改成下午四点半")
        reminder(date(22,16,30),"开组会")
        send("确认")
        chat.confirm(now:now)
        precondition(book.events.count==1 && book.events[0].lead==0)
        let restart = FlowerCalendar(prefs:prefs,now:now)
        let delivery=restart.due(at:date(22,16,30))
        precondition(delivery.first?.title=="开组会" && delivery.count==1)
        precondition(restart.respond(delivery[0],delay:5,now:date(22,16,30)))
        precondition(restart.due(at:date(22,16,31)).isEmpty && restart.due(at:date(22,16,35)).count==1)
        send("明天16:30提醒我开组会")
        send("确认")
        precondition(book.events.count==1)
        send("提醒我喝水")
        precondition(chat.inProgress && chat.proposal==nil)
        send("明天三点")
        precondition(chat.proposal==nil)
        send("下午")
        reminder(date(22,15),"喝水")
        send("取消")
        precondition(!chat.inProgress && book.events.count==1)
        for (phrase,title) in [
            ("提醒我明天上午9:30点左右，继续work on the draft","继续 work on the draft"),
            ("明天 09：30 点 左右, 继续 work on the draft","继续 work on the draft"),
            ("明早九点半左右提醒我带伞","带伞"),
            ("明天大约上午九点三十分，去跑步","去跑步"),
            ("明天上午九点30左右，喝水","喝水"),
            ("明天 09:30 分前后，去超市","去超市"),
            ("明天 09:30 点外卖","点外卖"),
            ("明天上午9:30点提醒我点外卖","点外卖"),
            ("明天9:30点左右提醒我手机充电","手机充电"),
            ("明早九点半提醒我左右转体练习","左右转体练习"),
            ("明天 09:30 分发资料","分发资料"),
            ("明天 09:30 左右手协调练习","左右手协调练习"),
            ("明天 09:30 前后端联调","前后端联调"),
            ("明天 09:30左右，调整左右布局","调整左右布局"),
            ("明天 09:30 检查my_project","检查my_project"),
            ("明天 09:30 继续读Swift","继续读Swift")
        ] {
            send(phrase)
            reminder(date(22,9,30),title)
            send("取消")
        }
        send("提醒我明天上午9:30点左右")
        precondition(chat.inProgress && chat.proposal==nil)
        send("去买菜")
        reminder(date(22,9,30),"去买菜")
        send("取消")
        send("明天 09:30点左右或10:00提醒我出门")
        precondition(chat.proposal==nil)
        chat.clear()
        send("明天上午9:30点左右出门，提前十分钟提醒我")
        reminder(date(22,9,30),"出门",lead:10)
        send("取消")
        print("PASS approximate clocks, title boundaries, clarification and conflicting times")
        for (s,time,name) in [
            ("奶绿，明天下午三点钟，提醒我开组会。",date(22,15),"开组会"),
            ("一个半小时后提醒我写周报",date(21,11,30),"写周报"),
            ("帮我记录一下10分钟后检查奶绿运行状况",date(21,10,10),"检查奶绿运行状况"),
            ("奶绿，请帮我记录一下，10 分钟后，检查进度。",date(21,10,10),"检查进度"),
            ("帮我记下明天下午三点提醒我记录实验数据",date(22,15),"记录实验数据"),
            ("半小时后提醒我喝水",date(21,10,30),"喝水"),
            ("请帮我设置一个提醒，十五分钟后去拿快递",date(21,10,15),"去拿快递"),
            ("下周一上午九点半提醒我写论文",date(28,9,30),"写论文"),
            ("周三下午两点一刻提醒我看 live",date(23,14,15),"看 live"),
            ("后天晚上八点提醒我看直播",date(23,20),"看直播"),
            ("12月25日 18：30 提醒我 Christmas Eve",date(25,18,30),"Christmas Eve"),
            ("明早八点叫我出门",date(22,8),"出门"),
            ("明早八点半提醒我上班",date(22,8,30),"上班"),
            ("明天下午六点提醒我下班",date(22,18),"下班"),
            ("2026-12-31 22:45 提醒我洗漱",date(31,22,45),"洗漱")
        ] {
            send(s)
            reminder(time,name)
            send("取消")
        }
        send("明天 15:00 开组会，提前十分钟提醒我")
        reminder(date(22,15),"开组会",lead:10)
        chat.cancel()
        for bad in ["今天早上八点提醒我早饭","25:61 提醒我下班","2月30日 12:00 喝水","每月三十二号下午两点提醒我开会","不要提醒我明天14:00开会","明天下午三点或四点提醒我收工","你好","随便聊聊"] {
            send(bad)
            precondition(chat.proposal==nil,bad)
            chat.clear()
        }
        send("一分钟后提醒我喝茶")
        chat.confirm(now:date(21,10,2))
        precondition(book.events.count==1)
        print("PASS local event, clarifications, correction, relative dates, lead, duplicate, expired, snooze and cancel")
        send("加个待办：改论文")
        precondition(todos.items.isEmpty)
        send("确认")
        send("高优先级待办 整理数据")
        send("好的")
        precondition(todos.pending.count==2 && todos.pending[0].title=="整理数据")
        let reloaded=GardenTodos(prefs:prefs)
        precondition(reloaded.pending==todos.pending)
        chat.refresh(now:date(22))
        precondition(chat.today == GardenDay(date(22)) && todos.pending.allSatisfy{$0.day<chat.today})
        send("把改论文推迟到明天")
        send("确认")
        precondition(todos.pending.last?.day == GardenDay(date(22)))
        send("把改论文设为低优先级")
        send("确认")
        precondition(todos.pending.last?.priority == .low)
        send("明天有什么安排")
        precondition(chat.lines.last!.text.contains("开组会") && chat.lines.last!.text.contains("改论文"))
        send("完成整理数据")
        send("确认")
        precondition(todos.pending.count==1 && todos.finished.count==1)
        todos.toggle(todos.finished[0])
        precondition(todos.pending.count==2)
        send("完成改论文")
        todos.postpone(todos.pending.last!,now:now)
        send("确认")
        precondition(todos.finished.isEmpty && todos.pending.last?.day==GardenDay(date(23)))
        send("待办 改论文")
        send("确认")
        send("完成改论文")
        precondition(chat.proposal==nil && todos.pending.count==3)
        todos.remove(todos.pending.last!)
        precondition(GardenTodos(prefs:prefs).pending.count==2)
        precondition(original.isEqual(prefs.dictionary(forKey:ReminderSchedule.key)!))
        let invalid=Data([99,77,0])
        prefs.set(invalid,forKey:GardenTodos.key)
        let locked=GardenTodos(prefs:prefs)
        precondition(locked.locked && !locked.save(todos.items[0]) && prefs.data(forKey:GardenTodos.key)==invalid)
        print("PASS local tasks, persistence, rollover, postpone, rank, completion, restore, ambiguity, stale confirmation, corrupt data")
    }
}
