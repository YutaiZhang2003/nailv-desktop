import Foundation

@MainActor enum FollowUpTests {
    static func run() throws {
        let name="test.dialogue."+UUID().uuidString
        let prefs=UserDefaults(suiteName:name)!
        defer{prefs.removePersistentDomain(forName:name)}
        let cal=FlowerCalendar.calendar
        func d(_ day:Int,_ hour:Int,_ minute:Int=0)->Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:hour,minute:minute))!
        }
        let now=d(22,14,30)
        let book=FlowerCalendar(prefs:prefs,now:now)
        let schedule=ReminderSchedule(prefs:prefs,now:now)
        let chat=NailvButler(diary:book,todos:GardenTodos(prefs:prefs),schedule:schedule)
        func send(_ s:String) {chat.send(s,now:now)}
        func expect(_ title:String,_ date:Date,_ lead:Int=0,old:FlowerEvent?=nil) {
            let item:FlowerEvent
            switch chat.proposal {
            case .event(let e)?: precondition(old==nil);item=e
            case .revise(let source,let e)?:
                precondition(old==source && e.id==source.id && e.durationMinutes==source.durationMinutes)
                item=e
            default:fatalError("No correct preview: "+(chat.lines.last?.text ?? ""))
            }
            precondition(item.title==title && item.start==date && item.lead==lead,"unexpected \(item)")
        }
        send("明早九点提醒我取花")
        send("算了，晚半小时吧。")
        send("顺便提前十分钟叫我。")
        expect("取花",d(23,9,30),10)
        precondition(book.events.isEmpty && chat.lines.last!.text.contains("09:20"))
        send("确认")
        let first=book.events[0]
        precondition(first.planned==d(23,9,20))
        send("改到九点半")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("已经是") && book.events==[first])
        send("刚刚保存的那条改到十点一刻")
        expect("取花",d(23,10,15),10,old:first)
        precondition(chat.proposal!.subtitle(in:cal).contains("09:30 → 10:15"))
        send("把它往后推半小时")
        send("标题改成去花市")
        expect("去花市",d(23,10,45),10,old:first)
        precondition(chat.proposal!.subtitle(in:cal).contains("原日程「取花」"))
        precondition(book.events == [first])
        send("确认")
        precondition(book.events.count==1 && book.events[0].id==first.id && book.events[0].planned==d(23,10,35))
        send("撤销");send("确认")
        precondition(book.events==[first])
        send("改到九点半")
        precondition(chat.proposal==nil && !chat.inProgress)
        send("把日程 取花改到下午三点");send("改到四点")
        expect("取花",d(23,16),10,old:first)
        send("取消")
        precondition(book.events==[first])
        print("PASS multi-turn time, lead, identity, confirmation, cancellation and undo")

        send("明晚十一点五十提醒我出门")
        send("晚一刻钟，提前十分钟提醒我")
        expect("出门",d(24,0,5),10)
        precondition(chat.proposal!.subtitle(in:cal).contains("前一天 23:55"))
        send("别提前了，准时就好")
        expect("出门",d(24,0,5))
        send("提前十五分钟")
        expect("出门",d(23,23,50))
        send("晚一点")
        precondition(chat.inProgress && chat.proposal==nil)
        send("半个小时")
        expect("出门",d(24,0,20))
        send("改到半小时后")
        precondition(chat.proposal==nil)
        send("从原来算")
        expect("出门",d(24,0,50))
        send("改到半小时后");send("从现在算")
        expect("出门",d(22,15))
        send("提前七分钟叫我")
        precondition(chat.proposal==nil)
        send("确认");precondition(book.events==[first])
        send("那就十分钟吧")
        expect("出门",d(22,15),10)
        send("把提醒改成提前一刻钟")
        expect("出门",d(22,15),15)
        chat.clear()
        send("明早九点提醒我取花，提前半小时叫我")
        expect("取花",d(23,9),30)
        chat.clear()
        send("明天下午三点提醒我开会，提前 15 分钟")
        expect("开会",d(23,15),15)
        chat.clear()
        send("请帮我明天下午三点开会")
        expect("开会",d(23,15))
        send("改到四点")
        expect("开会",d(23,16))
        send("改到 09:30")
        expect("开会",d(23,9,30))
        chat.clear()
        print("PASS midnight, reminder vs event, resolving ambiguous offsets and spoken period inheritance")

        send("明天上班前提醒我带伞")
        precondition(chat.proposal==nil && chat.lines.last!.text.contains("没有启用"))
        send("明早八点")
        expect("带伞",d(23,8));chat.clear()
        precondition(schedule.changeTime(.startWork,hour:8,minute:15,now:now))
        schedule.setEnabled(.startWork,true,now:now)
        send("明天上班前提醒我带伞")
        precondition(chat.proposal==nil && chat.lines.last!.text.contains("08:15"))
        send("十分钟");expect("带伞",d(23,8,5));chat.clear()
        send("明天上班后半小时提醒我查邮件");expect("查邮件",d(23,8,45));chat.clear()
        print("PASS enabled routine as a time anchor, disabled defaults never silently used")

        var x=FlowerEvent(title:"散步",start:d(23,18))
        x.durationMinutes=45
        precondition(book.save(x,now:now))
        chat.reportPlanning("空档",result:"已排好",event:x,now:now)
        send("晚半小时")
        expect("散步",d(23,18,30),old:x)
        var changed=x
        changed.title="已改"
        precondition(book.save(changed,now:now,replacing:x))
        send("确认")
        precondition(book.events.contains(changed) && !chat.inProgress)
        chat.reportPlanning("空档",result:"已排好",event:changed,now:now)
        chat.send("改到七点",now:now.addingTimeInterval(601))
        precondition(!chat.inProgress)
        send("明早九点提醒我寄信");send("确认");chat.clear();send("改到九点半")
        precondition(!chat.inProgress)
        send("每周三下午三点提醒我浇花");send("确认");send("改到四点")
        precondition(!chat.inProgress)
        send("明早九点提醒我上课");send("确认");send("明天有什么安排");send("改到九点半")
        precondition(!chat.inProgress)
        send("明早九点提醒我打电话");send("确认");send("改到九点半")
        let snapshot=book.events.last(where:{$0.title=="打电话"})!
        expect("打电话",d(23,9,30),old:snapshot)
        send("取消");precondition(book.events.contains(snapshot))
        for hour in [10,16] {
            precondition(book.save(FlowerEvent(title:"买花",start:d(23,hour)),now:now))
        }
        let unchanged=book.events
        send("把买花往后推半小时")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("唯一"))
        send("确认")
        precondition(book.events==unchanged)
        print("PASS stale edits, duration, topic change, expiry, series, reset and after-save shorthand")

        for q in ["不对，改到九点半","明早九点提醒我取花","刚才那条往后挪半个小时","顺便提前十分钟叫我","再晚一刻钟","把取花往后推半小时"] {
            precondition(ButlerFollowUp.isLocalRequest(q,pending:false),q)
        }
        for q in ["早","今天好累","晚饭吃什么","那明天吃什么好？","怎么写提醒应用","那杯还是去冰","换个话题","给我推荐点好玩的","帮我挑一杯奶茶","好"] {
            precondition(!ButlerFollowUp.isLocalRequest(q,pending:false),q)
        }
        try language()
    }

    private static func language() throws {
        let turns=[FlowerTurn(fromMe:true,text:"我的奶茶要什么甜度？"),FlowerTurn(fromMe:false,text:"有两杯可选。")]
        var memory=FlowerMemory(keepRecent:false)
        try memory.save("奶茶通常三分糖")
        try memory.save("跑步选公园")
        let pref=memory.relevant(to:"那我的呢？",previous:turns)
        precondition(pref==["奶茶通常三分糖"])
        precondition(memory.relevant(to:"换个话题，刚才说什么来着？",previous:turns).isEmpty)
        try memory.configure(enabled:false,keepRecent:false)
        precondition(memory.relevant(to:"那我的呢？",previous:turns).isEmpty)
        let text="说反了，第二杯改成正常冰，其他照旧。只说第二杯。"
        let chat=turns+[FlowerTurn(fromMe:true,text:text)]
        let prompt=FlowerPersona.prompt(for:chat,tone:.nailv)
        precondition(prompt.contains("只替换") && prompt.contains("省略主语") && !prompt.contains(text) && !prompt.contains("→"))
        let tired=turns+[FlowerTurn(fromMe:true,text:"换个话题。别劝我，陪我坐会儿。")]
        let quiet=FlowerPersona.prompt(for:tired,tone:.nailv)
        precondition(quiet.contains("短短应一声") && !quiet.contains("承接紧邻"))
        for provider in FlowerProvider.allCases {
            let model=FlowerModel(provider:provider,model:provider.suggested)
            let wire=try model.request(chat,key:"fixture",preferences:pref)
            let packet=String(decoding:wire.httpBody!,as:UTF8.self)
            precondition(packet.contains("只替换") && packet.contains(text) && packet.contains("奶茶通常三分糖"))
            let plan=try model.request(chat,key:"fixture",planning:true,preferences:pref)
            let privatePacket=String(decoding:plan.httpBody!,as:UTF8.self)
            precondition(!privatePacket.contains("奶茶") && !privatePacket.contains("只替换"))
        }
        print("PASS anaphora, topic change, corrections, listening and isolation for all four model request formats")
    }
}
