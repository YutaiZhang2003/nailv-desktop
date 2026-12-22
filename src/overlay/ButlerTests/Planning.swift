import Foundation

@MainActor enum PlanningTests {
    static func run() throws {
        let domain="nailv.planner."+UUID().uuidString
        let prefs=UserDefaults(suiteName:domain)!
        defer {prefs.removePersistentDomain(forName:domain)}
        let cal=FlowerCalendar.calendar
        func date(_ d:Int,_ h:Int=0,_ m:Int=0)->Date {
            cal.date(from:DateComponents(year:2026,month:12,day:d,hour:h,minute:m))!
        }
        let now=date(21,10,21)
        let book=FlowerCalendar(prefs:prefs,now:now)
        let schedule=ReminderSchedule(prefs:prefs,now:now)
        for rule in schedule.rules {schedule.setEnabled(rule.activity,false,now:now)}
        let planner=FlowerPlanner(diary:book,schedule:schedule)
        func parse(_ q:String)->FlowerPlanRequest {
            do {return try FlowerPlanRequest.local(q,now:now)} catch {fatalError("failed to parse \(q): \(error)")}
        }
        func plan(_ q:String)->FlowerSuggestions {
            do {return try planner.resolve(parse(q),now:now)} catch {fatalError("failed to plan \(q): \(error)")}
        }
        func add(_ name:String,_ d:Date,_ duration:Int?=nil,repeat kind:FlowerRepeat.Kind?=nil)->FlowerEvent {
            var item=FlowerEvent(title:name,start:d)
            item.durationMinutes=duration
            if let kind {item.recurrence=FlowerRepeat(kind,start:d)}
            precondition(book.save(item,now:now))
            return item
        }
        let typical="帮我看看这周哪天下午比较空，找两个小时去健身，尽量不要和奶绿直播撞车。"
        let r=parse(typical)
        precondition(FlowerPlanRequest.detects(typical))
        precondition(r.first=="2026-12-21" && r.last=="2026-12-27" && r.duration==120 && r.name=="健身" && r.begin==780 && r.end==1080,"\(r)")
        let w=parse("下周工作日上午找一个半小时读书")
        precondition(w.duration==90 && w.weekdays==Array(1...5) && w.first=="2026-12-28" && w.last=="2027-01-03" && w.name=="读书","\(w)")
        precondition(parse("明天下午找两小时去健身").name=="健身")
        precondition(parse("周末留出半个小时散步").weekdays==[6,7])
        precondition(parse("下周三晚上找1.5小时写作，提前15分钟提醒").lead==15)
        precondition(parse("明天下午三点安排一小时健身").begin==900)
        let spoken=parse("明天上午9:30点左右，继续work on the draft")
        precondition(spoken.first=="2026-12-22" && spoken.fixed==true && spoken.begin==570 && spoken.name=="继续 work on the draft")
        precondition(parse("明天14:00到17:00找90分钟做瑜伽").end==1020)
        let hours=parse("明天下午两点到五点之间找90分钟做瑜伽")
        precondition(hours.begin==840 && hours.end==1020 && hours.name=="做瑜伽" && hours.fixed==false)
        precondition(parse("明天下午找1小时30分钟做瑜伽").duration==90)
        precondition(parse("明天的日程").action == .agenda)
        precondition(!FlowerPlanRequest.detects("待办 给朋友找个时间见面") && !FlowerPlanRequest.detects("明天下午三点提醒我看牙"))
        precondition(!FlowerPlanRequest.detects("每周三下午安排1小时跑步"))
        precondition(!FlowerPlanRequest.detects("把取快递推迟到明天") && !FlowerPlanRequest.detects("把待办 散步改到明天"))
        precondition(FlowerPlanRequest.detects("请帮我排期，明天能不能去骑车",aiMode:true))
        precondition(FlowerPlanRequest.detects("明天有什么安排",aiMode:true))
        precondition(!FlowerPlanRequest.detects("奶绿，周末有什么好玩的？",aiMode:true))
        precondition(!FlowerPlanRequest.detects("今天能不能陪我聊会儿",aiMode:true))
        precondition((try? FlowerPlanRequest.local("明天下午找两个小时或者晚上三小时",now:now))==nil)
        precondition((try? FlowerPlanRequest.local("明天下午找0分钟散步",now:now))==nil)
        for bad in ["{}", #"{"action":"delete","name":"删除","first":"2026-12-26","last":"2026-12-26","begin":540,"end":1080}"#,
                    #"{"action":"find","name":"散步","first":"2026-12-26","last":"2026-12-26","begin":540,"end":1080,"duration":-1}"#,
                    #"{"action":"find","name":"散步","first":"2026-12-26","last":"2026-12-26","begin":540,"end":1080,"weekdays":[0]}"#] {
            precondition((try? FlowerPlanRequest.decode(bad,now:now))==nil)
        }
        precondition(book.events.isEmpty)
        print("PASS local planning grammar, title extraction, date bounds, malformed output and safe routing")

        let live=date(22,13)
        precondition(book.merge(LaplaceFeed(source:.api,days:[],slots:[live:"直播测试"],through:live),now:now))
        let old=add("旧个人日程",date(22,15))
        let copy=FlowerCalendar(prefs:prefs,now:now)
        precondition(copy.events.first(where:{$0.id==old.id})?.minutes==60 && copy.events.first(where:\.isLive)?.minutes==0)
        let free=plan("明天下午找两个小时去健身")
        precondition(free.slots.map(\.start)==[date(22,13),date(22,16)] && free.slots[0].free==240)
        precondition(plan("明天有什么安排").agenda.joined().contains("旧个人日程") && !plan("明天有什么安排").agenda.joined().contains("直播测试"))
        precondition(plan("明天下午三点安排30分钟散步").slots.isEmpty)
        let ranked=plan(typical)
        precondition(ranked.slots.first?.start==date(21,13) && ranked.slots[6].start==date(22,13))
        precondition(book.events.count==2)
        let saved=try planner.confirm(free,slot:free.slots[0],title:"健身",now:now)
        precondition(saved.start==live && saved.end==date(22,15) && book.events.count==3)
        precondition((try? planner.confirm(free,slot:free.slots[0],title:"健身",now:now))==nil)
        precondition(book.events.first(where:\.isLive)?.lead==0)
        let reloaded=FlowerCalendar(prefs:prefs,now:now)
        precondition(reloaded.events.first(where:{$0.id==saved.id})?.minutes==120)
        print("PASS live remains visible and nonblocking, legacy 60 minutes, ranked gaps, confirmation and persistence")

        let move=plan("把日程 健身改到后天下午")
        precondition(move.minutes==120 && move.original?.id==saved.id && book.events.count==3)
        let shifted=try planner.confirm(move,slot:move.slots[0],title:"健身",now:now)
        precondition(shifted.id==saved.id && shifted.start==date(23,13) && shifted.minutes==120 && book.events.count==3)
        let stale=plan("把健身改到周五下午")
        var renamed=shifted
        renamed.title="慢跑"
        precondition(book.save(renamed,now:now,replacing:shifted))
        precondition((try? planner.confirm(stale,slot:stale.slots[0],title:"健身",now:now))==nil)
        let pending=plan("明天下午找两个小时去健身")
        _=add("另一台设备刚刚同步",date(22,14,45),10)
        precondition((try? planner.confirm(pending,slot:pending.slots[0],title:"健身",now:now))==nil)
        var longer=old
        longer.durationMinutes=180
        precondition(book.save(longer,now:now,replacing:old))
        precondition(plan("明天下午找两个小时去健身").slots.isEmpty)
        precondition((try? planner.resolve(parse("把健身改到周四下午"),now:now))==nil)
        print("PASS reschedule retains identity and duration, no duplicate, stale edits and new conflicts blocked")

        let series=add("读报",date(21,23,30),120,repeat:.daily)
        let dawn="后天00:00到02:00找半小时"
        precondition(plan(dawn).slots.first?.start==date(23,1,30))
        let skipped=series.instance(on:date(22))!
        precondition(book.except(skipped,now:now))
        precondition(plan(dawn).slots.first?.start==date(23,0))
        precondition((try? planner.resolve(parse("把读报改到明天晚上"),now:now))==nil)
        let current=book.events(on:date(23)).first(where:{$0.id==series.id})!
        var changed=current
        changed.durationMinutes=45
        precondition(book.except(current,replacement:changed,now:now))
        precondition(plan("周四00:00到02:00找半小时").slots.first?.start==date(24,0,15))
        precondition(plan("今天上午找半小时").slots.first?.start==date(21,10,30))
        precondition(plan("今天上午找半小时，提前1小时提醒").slots.first?.start==date(21,11,30))
        precondition(plan("今天上午十点安排半小时").slots.isEmpty)
        let routine=schedule.rules[0]
        schedule.setEnabled(routine.activity,true,now:now)
        let alarm=FlowerPlanRequest(action:.find,name:"日常",first:"2026-12-22",last:"2026-12-22",begin:routine.hour*60+routine.minute,end:1440,duration:1,fixed:true)
        let blocked=try planner.resolve(alarm,now:now)
        precondition(blocked.slots.isEmpty)
        print("PASS adjacent days, skipped and individually edited repeats, existing daily alarms and advance notice")

        let early=add("临时的占用",date(26,13),60)
        let other=plan("周六下午找两小时去健身")
        precondition(other.slots.first?.start==date(26,14))
        precondition(book.remove(early.id))
        let settled=try planner.confirm(other,slot:other.slots[0],title:"健身",now:now)
        precondition(settled.start==date(26,14) && settled.end==date(26,16))
        let zone=FlowerCalendar.calendar.timeZone.identifier
        let staleZone=FlowerSuggestions(request:other.request,original:nil,minutes:120,lead:0,zone:zone+".changed",slots:other.slots,agenda:[])
        precondition((try? planner.confirm(staleZone,slot:other.slots.last!,title:"错误时区",now:now))==nil)
        let count=book.events.count
        let future=plan("周日晚上找1小时散步，提前30分钟提醒")
        precondition((try? planner.confirm(future,slot:future.slots[0],title:"散步",now:date(27,17,30)))==nil)
        precondition(book.events.count==count)
        print("PASS exact recheck when a gap expands, changed time zone and expired advance reminder")
    }
}
