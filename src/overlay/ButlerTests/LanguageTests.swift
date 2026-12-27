import Foundation

@MainActor enum LanguageTests {
    static func run() async throws {
        let domain="test.language."+UUID().uuidString,p=UserDefaults(suiteName:domain)!
        defer {p.removePersistentDomain(forName:domain)}
        let now=WeatherFixture.now,api=WeatherFixture()
        let sky=FlowerWeather(prefs:p,transport:api,locate:{fatalError("Never locate when a city is specified")})
        func ask(_ s:String) async throws->WeatherReport {
            guard let q=sky.question(s,now:now) else {fatalError(s)}
            return try await sky.query(q,now:now)
        }
        let morning=try await ask("嗯，那个，奶绿，上海明早八点半去上班会不会淋雨？")
        precondition(morning.label.contains("明天 08:30") && morning.range=="08:00–09:00" && morning.place=="上海")
        let noon=try await ask("那下午呢？")
        precondition(noon.label.contains("明天下午") && noon.probability==46)
        let night=try await ask("那晚上呢？")
        let north=try await ask("北京呢？")
        precondition(night.place=="上海" && north.place=="北京" && north.label==night.label && night.label.contains("明天晚上"))
        precondition(north.advice.contains("伞") && north.probability==12)
        let log=await api.requests
        let names=log.compactMap{URLComponents(url:$0,resolvingAgainstBaseURL:false)?.queryItems?.first{$0.name=="name"}?.value}
        precondition(log.count==4 && names==["上海","北京"])
        precondition(sky.inConversation(now:now) && !sky.inConversation(now:now.addingTimeInterval(600)))
        precondition(sky.question("那明天呢",now:now.addingTimeInterval(600))==nil)
        for s in ["那你呢","我的项目呢","我喜欢上海","今天天气好，帮我写首诗","我想你了","待办 查天气","今天开会的时间呢","明早八点提醒我带伞","给我讲个下雨的故事","天气预报员"] {
            precondition(sky.question(s,now:now)==nil,s)
        }
        print("PASS spoken weather, follow-up place, period, topic expiry and no chat text in search")

        sky.endTopic()
        let before=await api.requests
        let unclear=sky.question("上海明天七点半会下雨吗",now:now)!
        do {_=try await sky.query(unclear,now:now);fatalError("must clarify")} catch is WeatherIssue {}
        let after=await api.requests
        precondition(unclear.needsPeriod && before==after)
        precondition(sky.question("晚上七点半",now:now)?.hour==19)
        precondition(sky.question("晚上",now:now.addingTimeInterval(601))==nil)
        let clarified=try await ask("我是说晚上")
        precondition(clarified.place=="上海" && clarified.label.contains("明天 19:30"))
        let half=try await ask("明天下午三点半会下雨吗？")
        precondition(half.probability==46 && half.range=="15:00–16:00" && half.hourly)
        let last=try await ask("后天晚上十一点会下雨吗")
        precondition(last.range=="23:00–00:00" && last.probability==12)
        print("PASS ambiguous clock resolved before request, end-of-hour rain including midnight")

        let chance=try await ask("明天几点最容易下雨？")
        let amount=try await ask("那几点雨最大？")
        let outfit=try await ask("后天出门穿什么？")
        let change=try await ask("明天比今天冷吗？")
        precondition(chance.advice.contains("15:00–16:00") && chance.advice.contains("46%"))
        precondition(amount.advice.contains("17:00–18:00") && amount.advice.contains("3.7"))
        precondition(outfit.advice.contains("厚外套") && change.advice.contains("最高温低1°C"))
        for s in ["我明早上班的时候要不要带把伞呀","查一下明天会不会下雨，我需要带伞吗","今天适合穿什么","今天天气咋样，冷不冷呀","我想问一下，明儿个早上出门，要不要带把伞呀？"] {
            guard let q=WeatherQuestion.parse(s) else {fatalError(s)}
            precondition(q.problem==nil && q.city==nil,s)
        }
        print("PASS rain amount vs probability, clothes and temperature comparisons")

        let book=FlowerCalendar(prefs:p,now:now),tasks=GardenTodos(prefs:p)
        let chat=NailvButler(diary:book,todos:tasks,schedule:ReminderSchedule(prefs:p,now:now),weather:sky)
        func say(_ s:String) {chat.send(s,now:now)}
        let cal=FlowerCalendar.calendar
        func expect(_ title:String,_ hour:Int,_ minute:Int,_ lead:Int=0) {
            guard case .event(let e)?=chat.proposal else {fatalError(chat.lines.last?.text ?? "no draft")}
            let day=cal.date(byAdding:.day,value:1,to:now)!
            precondition(cal.isDate(e.start,inSameDayAs:day) && cal.component(.hour,from:e.start)==hour && cal.component(.minute,from:e.start)==minute && e.lead==lead && e.title==title,"\(e)")
        }
        let original="嗯，那个，奶绿，帮我记一下，明早九点提醒我拿快递。"
        say(original)
        precondition(chat.lines.contains{$0.text==original && $0.fromMe})
        expect("拿快递",9,0)
        say("要不往后挪个半小时吧？")
        say("提前个十分钟叫我就好")
        expect("拿快递",9,30,10)
        say("取消")
        say("明早九点提醒我取花，哦不，九点半吧")
        expect("取花",9,30)
        say("取消")
        say("明早九点，不对，九点半提醒我取花")
        expect("取花",9,30)
        say("取消")
        say("明早九点提醒我取花，啊不，下午三点")
        expect("取花",15,0)
        say("取消")
        say("麻烦帮我明儿早上九点提醒我取花，谢谢。")
        expect("取花",9,0)
        say("取消")
        say("奶绿，帮我记个带办，买牛奶")
        precondition(chat.proposal?.title=="买牛奶")
        say("取消")
        precondition(tasks.pending.isEmpty && book.events.isEmpty)
        print("PASS pauses, explicit self-correction, relative shifts, ASR homophone in command and intact transcript")

        say("我明天都有什么安排啊？")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("明天"))
        say("明早八点如果下雨提醒我带伞")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("天气变化"))
        say("明早八点提醒我带伞")
        expect("带伞",8,0)
        precondition(!sky.inConversation(now:now) && book.events.isEmpty)
        print("PASS query and conditional request cannot create reminders, unconditional reminder still drafts locally")
        say("取消")
        say("明天下午三点要开会")
        precondition(chat.proposal?.title.contains("开会")==true)
        say("确认")
        let saved=book.events
        precondition(saved.count==1)
        for q in ["我明天下午三点有会吗？","明天下午三点要开会吗","我明天有会吗","奶绿，帮我看看明天 15:30 有安排吗","明天下午我有什么安排","帮我看一下我明天有没有什么事情"] {
            precondition(ButlerFollowUp.isLocalRequest(q,pending:false),q)
            say(q)
            precondition(!chat.inProgress && chat.lines.last!.text.contains("开会"),q+" "+chat.lines.last!.text)
        }
        say("明天下午四点有空吗")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("没有占用"))
        say("那三点一刻呢？")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("15:15") && chat.lines.last!.text.contains("开会"))
        say("那后天呢？")
        precondition(chat.lines.last!.text.contains("15:15") && !chat.lines.last!.text.contains("开会"))
        precondition(chat.agendaFollowUp("那我呢",now:now)==nil && chat.agendaFollowUp("那三点呢",now:now.addingTimeInterval(601))==nil)
        say("我明天三点有会吗")
        precondition(!chat.inProgress && chat.lines.last!.text.contains("上午还是下午"))
        say("下午")
        precondition(chat.lines.last!.text.contains("开会"))
        say("待办还有什么没做的")
        precondition(chat.agendaFollowUp("那三点呢",now:now)==nil)
        precondition(!chat.inProgress && chat.lines.last!.text.contains("清单") && saved==book.events)
        print("PASS agenda read-only queries, follow-up time and day, ambiguity, expiry and boundary")
    }
}
