import Foundation

@MainActor enum LifeTests {
    static func run()async throws {
        let suite="test.butler.life."+UUID().uuidString,p=UserDefaults(suiteName:suite)!
        defer {p.removePersistentDomain(forName:suite)}
        let cal=FlowerCalendar.calendar
        func d(_ day:Int,_ hour:Int,_ minute:Int=0)->Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:hour,minute:minute))!
        }
        let now=d(22,9),book=FlowerCalendar(prefs:p,now:now)
        let todos=GardenTodos(prefs:p),schedule=ReminderSchedule(prefs:p,now:now)
        let api=WeatherFixture()
        let sky=FlowerWeather(prefs:p,transport:api,locate:{fatalError("No background location")})
        let chat=NailvButler(diary:book,todos:todos,schedule:schedule,weather:sky)
        func say(_ phrase:String) {chat.send(phrase,now:now)}
        func final()->String {chat.lines.last!.text}
        func expect(_ start:Date,_ lead:Int,_ name:String) {
            let e:FlowerEvent
            switch chat.proposal {
            case .event(let item)?,.revise(_,let item)?:e=item
            default:fatalError("Missing preview "+final())
            }
            precondition(e.title==name && e.start==start && e.lead==lead && e.validLead,"\(e)")
        }
        for rule in schedule.rules {schedule.setEnabled(rule.activity,false,now:now)}
        precondition(schedule.changeTime(.wake,hour:7,minute:42,now:now))
        schedule.setEnabled(.wake,true,now:now)
        schedule.setEnabled(.sleep,true,now:now)
        precondition(book.save(FlowerEvent(title:"取花",start:d(22,13,30)),now:now))
        precondition(todos.save(GardenTodo(title:"买水果",day:GardenDay(now))))
        for word in ["早安，奶绿","我要出门了","我到办公室了","我回来了","我要工作了"] {
            say(word)
            precondition(final().contains("取花") && final().contains("买水果") && !chat.inProgress,word+final())
        }
        say("奶绿晚安")
        precondition(final().contains("07:42"))
        p.set(true,forKey:"privacy")
        say("我出门了")
        precondition(!final().contains("取花") && !final().contains("买水果") && chat.lines.last!.offersWeather)
        p.set(false,forKey:"privacy")
        let none=await api.requests
        precondition(none.isEmpty && !chat.weatherBusy)
        say("中午吃什么好")
        precondition(!chat.inProgress && final().contains("中午"))
        let work=schedule.rules.filter{$0.activity.spec.weekdaysOnly}
        for r in work {schedule.setEnabled(r.activity,true,now:now)}
        let baseline=schedule.rules
        say("我今天不上班")
        guard case .rest(let alerts,_)?=chat.proposal else {fatalError(final())}
        precondition(!alerts.isEmpty && schedule.rules==baseline)
        say("取消");precondition(schedule.rules==baseline)
        say("今天不想上班");say("确认")
        let other=ReminderSchedule(prefs:p,now:now)
        for r in alerts {
            precondition(other[r.activity].enabled && !other[r.activity].runs(on:now) && other[r.activity].runs(on:d(23,12)))
        }
        precondition(other[.sleep].runs(on:now) && book.events.count==1)
        say("撤销");say("确认")
        precondition(schedule.rules==baseline)
        for r in work {schedule.setEnabled(r.activity,false,now:now)}
        print("PASS one-day work pause, review, cancel, persistence, automatic next-day return and undo")
        print("PASS local greetings, waking, work, leaving, return, night, privacy and no implicit networking")

        let anchor=WeatherFixture.now
        sky.select(.city(WeatherPlace(name:"上海",lat:31.2,lon:121.5)!))
        _=try await sky.query(.init(),now:anchor)
        chat.send("我要出门了",now:anchor)
        let one=await api.requests
        precondition(final().contains("上海") && final().contains("9°C") && !chat.lines.last!.offersWeather && one.count==1)
        chat.send("早安",now:anchor.addingTimeInterval(601))
        precondition(!final().contains("上海") && chat.lines.last!.offersWeather)
        chat.clear()
        print("PASS recent selected local weather reused only within cache lifetime")

        say("明天记得买牛奶")
        say("还有鸡蛋和面包")
        say("再加鸡蛋")
        precondition(chat.proposal?.title=="牛奶、鸡蛋、面包" && todos.items.count==1)
        say("去掉面包")
        precondition(chat.proposal?.title=="牛奶、鸡蛋")
        say("还有面包")
        say("确认")
        precondition(todos.pending.filter{$0.day==GardenDay(d(23,12))}.map(\.title).sorted()==["买牛奶","买鸡蛋","买面包"].sorted())
        say("还有苹果")
        precondition(chat.proposal?.title=="苹果")
        say("取消");say("撤销");say("确认")
        precondition(todos.pending.map(\.title)==["买水果"])
        say("家里的牛奶快没了")
        say("还有鸡蛋和面包")
        precondition(todos.save(GardenTodo(title:"买鸡蛋",day:GardenDay(now))))
        say("确认")
        precondition(todos.items.count==2 && final().contains("都没添加"))
        say("今天就到这里吧")
        precondition(final().contains("2 项") && !chat.inProgress)
        say("还有哪些没做的待办")
        precondition(chat.proposal==nil && final().contains("买鸡蛋"))
        say("今天太忙了，剩下的事情明天再说吧")
        precondition(chat.proposal != nil && todos.pending.first?.day==GardenDay(now))
        say("确认")
        precondition(todos.pending.allSatisfy{$0.day==GardenDay(d(23,12))} && book.events.count==1)
        say("撤销");say("确认")
        precondition(todos.pending.first?.day==GardenDay(now))
        print("PASS shopping list expansion, removal, deduplication, atomic conflict rejection and carry undo")
        say("家里牛奶快没了");say("还要面包");say("咖啡豆也快没了");say("明天吧")
        guard case .shopping(let rows)?=chat.proposal else {fatalError(final())}
        precondition(rows.count==3 && rows.allSatisfy{$0.day==GardenDay(d(23,12))});say("取消")

        say("吃完晚饭提醒我洗衣服")
        expect(d(22,19,30),0,"洗衣服")
        say("再晚一点吧")
        expect(d(22,20),0,"洗衣服")
        say("再早一刻钟")
        expect(d(22,19,45),0,"洗衣服");say("取消")
        say("明天吃过晚饭后提醒我洗衣服")
        expect(d(23,19,30),0,"洗衣服");say("取消")
        say("饭后提醒我散步")
        precondition(chat.proposal==nil && final().contains("哪顿"))
        say("午饭");expect(d(22,12,30),0,"散步");say("取消")
        say("饭后提醒我散步");say("早饭");expect(d(23,8,30),0,"散步");say("取消")
        say("今天饭后提醒我散步");say("早饭")
        precondition(chat.proposal==nil && final().contains("过"));say("取消")
        say("一会儿提醒我喝水");expect(d(22,9,15),0,"喝水");say("取消")
        say("睡前提醒我刷牙")
        expect(schedule[.sleep].scheduled(on:now).addingTimeInterval(-1800),0,"刷牙")
        say("取消")
        precondition(book.events.count==1)
        print("PASS meal clarification, editable half-hour nudges, sleep routine and relative short wait")

        say("明天早上十点有个会")
        say("我路上要花四十分钟。")
        expect(d(23,10),40,"开会")
        precondition(final().contains("09:20"))
        say("再留十分钟吧")
        expect(d(23,10),50,"开会")
        precondition(final().contains("09:10") && book.events.count==1)
        say("确认")
        let saved=book.events.first{$0.title=="开会"}!
        precondition(saved.planned==d(23,9,10) && saved.trip?.travel==40 && saved.trip?.extra==10)
        let restored=FlowerCalendar(prefs:p,now:now)
        precondition(!restored.readError && restored.events.contains(saved))
        precondition(restored.due(at:d(23,9,9)).isEmpty && restored.due(at:d(23,9,10)).contains{$0.id==saved.id})
        struct LegacyEvent:Decodable {let lead:Int}
        let old=try JSONDecoder().decode(LegacyEvent.self,from:JSONEncoder().encode(saved))
        precondition(FlowerEvent.choices.contains(old.lead))
        say("改到十一点");expect(d(23,11),50,"开会");say("确认")
        precondition(book.events.first{$0.id==saved.id}?.planned==d(23,10,10))
        say("那我应该几点出门")
        precondition(final().contains("10:10") && !chat.inProgress)
        say("不用留余量")
        expect(d(23,11),40,"开会");say("取消")
        print("PASS journey arithmetic, extra time, reload, prior-client reading, exact firing and reschedule")

        say("明天凌晨零点十分开会，路上四十分钟，再留十分钟")
        expect(d(23,0,10),50,"开会")
        precondition(final().contains("今天 23:20"));say("取消")
        say("明早十点开会");say("我得几点出门")
        precondition(chat.proposal==nil && final().contains("多久"))
        say("四十分钟");expect(d(23,10),40,"开会")
        say("提前十分钟叫我");expect(d(23,10),10,"开会");say("取消")
        say("今天上午九点半开会，路上四十分钟")
        precondition(chat.proposal==nil && final().contains("过"))
        chat.clear()
        say("明天十点开会");say("路上四十分钟")
        precondition(chat.proposal==nil)
        say("上午");expect(d(23,10),40,"开会");say("取消")
        print("PASS midnight, ambiguous clock, commute clarification, explicit override and past departure")
        say("明天早上有个会，路上40分钟")
        precondition(chat.proposal==nil && final().contains("几点"))
        say("十点");expect(d(23,10),40,"开会");say("取消")
        say("明天上午十点开会，路上四十分钟，留十分钟缓冲，我几点出发？")
        expect(d(23,10),50,"开会");say("取消")
        say("明早九点到机场，打车一个小时，提前半小时到")
        expect(d(23,9),90,"到机场");say("不去了");precondition(!chat.inProgress)
        say("明早十点 work on the draft，地铁半小时，几点出门")
        expect(d(23,10),30,"work on the draft");say("取消")
        say("明早十点要到公司，那我应该几点出门？")
        precondition(chat.proposal==nil && final().contains("多久"))
        say("四十分钟");expect(d(23,10),40,"到公司");say("取消")
        print("PASS optional travel question, mixed-language titles, transport, arrival margin and time slot filling")

        say("明天记得买牛奶")
        precondition(chat.lifeIntent("还有苹果",now:now.addingTimeInterval(601))==nil)
        say("早安")
        precondition(chat.lifeIntent("还有苹果",now:now)==nil)
        chat.clear()
        for s in ["还有鸡蛋","我不想出门","把晚安翻译成英文","提醒我下班","明天早上八点提醒我买牛奶","不要提醒我睡前刷牙","记住我早上不喝牛奶","我想买什么呢","今天不下班","奶绿说早安是什么意思"] {
            precondition(chat.lifeIntent(s,now:now)==nil,s)
        }
        print("PASS expiry, topic reset, negatives, quoted commands and explicit reminder precedence")
    }
}
