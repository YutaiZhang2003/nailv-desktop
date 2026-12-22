import Foundation

@MainActor enum GardenTests {
    static func run() throws {
        let name="garden.desk.tests."+UUID().uuidString
        let p=UserDefaults(suiteName:name)!
        let root=FileManager.default.temporaryDirectory.appendingPathComponent(name)
        defer {p.removePersistentDomain(forName:name);try? FileManager.default.removeItem(at:root)}
        let cal=FlowerCalendar.calendar
        func d(_ day:Int,_ h:Int,_ m:Int=0)->Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:h,minute:m))!
        }
        let now=d(22,8)
        let diary=FlowerCalendar(prefs:p,now:now)
        let schedule=ReminderSchedule(prefs:p,now:now)
        let todos=GardenTodos(prefs:p)
        let chat=NailvButler(diary:diary,todos:todos,schedule:schedule)
        var cues=[GardenReaction]()
        diary.history.react={cues.append($0)}
        func send(_ s:String){chat.send(s,now:now)}
        func check(_ hour:Int,_ minute:Int,_ title:String) {
            guard case .event(let item)?=chat.proposal else {fatalError(chat.lines.last?.text ?? "no draft")}
            precondition(item.title==title && item.start==d(23,hour,minute),"unexpected \(item)")
        }
        send("麻烦你帮我在明儿个上午九点三十左右提醒我「取快递」")
        check(9,30,"取快递")
        send("不对，改到下午三点半")
        check(15,30,"取快递")
        send("不是三点半，是下午四点一刻")
        check(16,15,"取快递")
        send("标题改成下周三九点的提醒文案")
        check(16,15,"下周三九点的提醒文案")
        send("时间改到下午四点半")
        check(16,30,"下周三九点的提醒文案")
        send("标题改成去花店")
        check(16,30,"去花店")
        precondition(cues.isEmpty && diary.events.isEmpty)
        send("确认")
        precondition(cues == [.note] && diary.events.count==1)
        send("撤销")
        precondition(chat.proposal != nil && diary.events.count==1)
        send("取消")
        precondition(diary.events.count==1)
        send("撤销上一步")
        send("确认")
        precondition(diary.events.isEmpty && diary.history.latest==nil)
        send("今天好累啊");send("晚安呀")
        precondition(cues.suffix(2)==[.tea,.sleep])
        send("明天上午九点提醒我3D打印")
        check(9,0,"3D打印")
        send("时间改到一会儿")
        precondition(chat.proposal==nil)
        send("改到明天 15:30")
        check(15,30,"3D打印")
        send("取消")
        print("PASS spoken corrections keep titles, social reactions, reviewed undo, cancellation and no premature gesture")

        let delivery=BriefDelivery(p)
        let morningDefault=BriefSchedule(enabled:false,minute:8*60)
        let eveningDefault=BriefSchedule(enabled:false,minute:21*60)
        precondition(delivery.schedule(.morning)==morningDefault && delivery.schedule(.evening)==eveningDefault)
        precondition(BriefEdition.morning.defaultTime=="08:00" && BriefEdition.evening.defaultTime=="21:00")
        var draft=delivery.schedule(.morning)
        draft.enabled=true
        draft.minute=7*60+15
        precondition(delivery.schedule(.morning)==morningDefault)
        delivery.save(draft,for:.morning)
        let reopened=BriefDelivery(UserDefaults(suiteName:name)!)
        precondition(reopened.schedule(.morning)==draft && reopened.schedule(.evening)==eveningDefault)
        precondition(reopened.claim(now:d(19,7,14),phone:false)==nil)
        precondition(reopened.claim(now:d(19,7,15),phone:false) == .morning)
        precondition(reopened.claim(now:d(19,23),phone:false)==nil)
        let late=BriefSchedule(enabled:true,minute:22*60+35)
        delivery.save(late,for:.evening)
        precondition(reopened.claim(now:d(20,22,34),phone:false)==nil)
        precondition(reopened.claim(now:d(20,22,35),phone:false) == .evening)
        precondition(reopened.claim(now:d(20,22,35),phone:true)==nil)
        draft.enabled=false
        delivery.save(draft,for:.morning)
        precondition(reopened.schedule(.morning)==draft && reopened.schedule(.evening)==late)
        precondition(reopened.claim(now:d(20,8),phone:false)==nil)
        for e in BriefEdition.allCases {
            let key=BriefDelivery.key(e)+".minute"
            for minute in [e.minutes.lowerBound,e.minutes.upperBound-1] {
                delivery.save(BriefSchedule(enabled:true,minute:minute),for:e)
                precondition(reopened.minute(e)==minute)
            }
            for invalid in [e.minutes.lowerBound-1,e.minutes.upperBound] {
                p.set(invalid,forKey:key)
                precondition(reopened.minute(e)==e.defaultMinute)
            }
            delivery.save(BriefSchedule(enabled:true,minute:e.defaultMinute),for:e)
            precondition(p.object(forKey:key)==nil && reopened.enabled(e))
        }
        precondition(reopened.claim(now:d(19,9),phone:false)==nil)
        precondition(reopened.claim(now:d(20,23),phone:false)==nil)
        delivery.save(morningDefault,for:.morning)
        delivery.save(eveningDefault,for:.evening)
        print("PASS first-run defaults, independent schedules, minute precision, boundaries and reset without redelivery")
        precondition(delivery.claim(now:now,phone:false)==nil)
        for e in BriefEdition.allCases {delivery.save(BriefSchedule(enabled:true,minute:e.defaultMinute),for:e)}
        precondition(delivery.claim(now:d(22,7,59),phone:false)==nil)
        precondition(delivery.claim(now:d(22,10),phone:false) == .morning)
        precondition(BriefDelivery(p).claim(now:d(22,10),phone:false)==nil)
        precondition(delivery.claim(now:d(22,10),phone:true)==nil)
        p.set(true,forKey:BriefDelivery.phoneKey)
        precondition(delivery.claim(now:d(22,10),phone:true) == .morning)
        precondition(delivery.claim(now:d(22,22),phone:false) == .evening)
        precondition(delivery.claim(now:d(23,12),phone:false)==nil)
        precondition(delivery.claim(now:d(23,21),phone:false) == .evening)
        precondition(delivery.claim(now:d(22,22),phone:false)==nil)
        var west=cal,east=cal
        east.timeZone=TimeZone(identifier:"Asia/Shanghai")!
        west.timeZone=TimeZone(identifier:"America/New_York")!
        let instant=west.date(from:DateComponents(year:2026,month:12,day:24,hour:9))!
        precondition(delivery.claim(now:instant,phone:false,cal:west) == .morning)
        precondition(delivery.claim(now:instant,phone:false,cal:east) == .evening)
        print("PASS editions opt-in, wake-up windows, phone isolation, restart, local dates and travel")

        var walk=FlowerEvent(title:"散步",start:d(22,12))
        walk.recurrence=FlowerRepeat(.daily,start:walk.start)
        precondition(diary.save(walk,now:now))
        let item=diary.events(on:now).first!
        let prior=diary.events
        precondition(diary.except(item,replacement:FlowerEvent(title:"去书店",start:d(22,13)),now:now))
        let undo=diary.history.latest!
        let concert=d(22,19)
        precondition(diary.merge(LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:concert)],slots:[concert:"歌回测试"],through:concert),now:now))
        precondition(diary.history.undo(undo.id))
        precondition(diary.events.filter{!$0.isLive}==prior && diary.events.contains(where:\.isLive))
        let task=GardenTodo(title:"还书",day:GardenDay(d(21,9)))
        let later=GardenTodo(title:"寄包裹",day:GardenDay(d(23,9)))
        let done=GardenTodo(title:"买菜",day:GardenDay(now))
        precondition(todos.save(task) && todos.save(later) && todos.save(done))
        todos.toggle(done,now:now)
        precondition(cues.last == .done)
        send("早报")
        let report=chat.lines.last!.text
        precondition(report.contains("歌回测试") && report.contains("还书") && !report.contains("寄包裹"))
        let phone=GardenBrief(.morning,diary:diary,todos:todos,schedule:schedule,now:now,phone:true)
        precondition(!phone.text.contains("歌回测试"))
        let evening=GardenBrief(.evening,diary:diary,todos:todos,schedule:schedule,now:now,hidden:true)
        precondition(!evening.text.contains("买菜"))
        send("帮我看一下今天的花店晚报")
        precondition(chat.lines.last!.text.contains("已完成 · 买菜"))
        precondition(evening.completed==1 && evening.tasks==[task] && !evening.text.contains("还书") && !evening.text.contains("散步"))
        send("待办移到明天");send("确认")
        precondition(todos.pending.allSatisfy{$0.day==later.day} && todos.finished.count==1)
        send("撤销");send("确认")
        precondition(todos.pending.contains(task))
        send("待办移到明天");todos.change(task,priority:.high);send("确认")
        precondition(todos.pending.first?.day==task.day)
        let old=diary.history.latest!
        precondition(!diary.history.undo(old.id,fromPhone:true))
        schedule.changeTime(.wake,hour:7,minute:11,now:now)
        precondition(!diary.history.undo(old.id))
        precondition(diary.history.undo(diary.history.latest!.id) && schedule[.wake].minute != 11)
        print("PASS morning/next-day agenda, live privacy, completion totals, bulk carry, stale results, repeat exception and daily undo")

        let vault=GardenArchive(prefs:p,root:root)
        let original=diary.events.filter{!$0.isLive}
        p.set("example-only-secret-never-export",forKey:"flowerChat.enabled.v1")
        vault.prepare()
        precondition(vault.files.count==1 && p.integer(forKey:GardenArchive.schema)==2)
        vault.prepare();precondition(vault.files.count==1)
        let file=vault.files[0].id
        let bytes=try Data(contentsOf:file)
        precondition(bytes.range(of:Data("example-only-secret-never-export".utf8))==nil)
        let originalTasks=todos.items
        precondition(diary.remove(walk.id))
        _=try vault.review(file)
        todos.toggle(later,now:now)
        do {try vault.restore(file,diary:diary,todos:todos,schedule:schedule,now:now);fatalError("stale restore")}
        catch GardenArchive.Failure.stale {}
        _=try vault.review(file)
        try vault.restore(file,diary:diary,todos:todos,schedule:schedule,now:now)
        precondition(vault.files.count==2 && diary.events.filter{!$0.isLive}==original && todos.items==originalTasks)
        precondition(diary.history.latest==nil && diary.events.contains(where:\.isLive))
        precondition(FlowerCalendar(prefs:p,now:now).events==diary.events)
        let corrupt=root.appendingPathComponent("bad.garden")
        try Data("bad data".utf8).write(to:corrupt)
        precondition((try? vault.review(corrupt))==nil)
        precondition(diary.events.filter{!$0.isLive}==original)
        let raw=Data("[{\"id\":\"00000000-0000-0000-0000-000000000001\",\"title\":\"早期日程\",\"lead\":0,\"start\":760000000,\"acknowledged\":true}]".utf8)
        p.removeObject(forKey:GardenArchive.schema)
        p.set(raw,forKey:FlowerCalendar.key)
        vault.prepare()
        precondition(p.data(forKey:FlowerCalendar.key)==raw && FlowerCalendar(prefs:p,now:now).events.first?.recurrence==nil)
        p.removeObject(forKey:GardenArchive.schema)
        p.set("corrupt",forKey:FlowerCalendar.key);vault.prepare()
        precondition(vault.problem && p.string(forKey:FlowerCalendar.key)=="corrupt" && !FlowerCalendar(prefs:p).save(walk))
        p.set("newer format",forKey:ReminderSchedule.key)
        let protected=ReminderSchedule(prefs:p,now:now)
        protected.setEnabled(.wake,true,now:now)
        precondition(protected.readOnly && !protected.enabled && p.string(forKey:ReminderSchedule.key)=="newer format")
        print("PASS pre-upgrade snapshot, old v1.7 rows preserved, excluded credentials, rollback copy, stale/corrupt restore refusal")
    }
}
