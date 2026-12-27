import Foundation

@MainActor enum WeatherTests {
    static func run()async throws {
        for (text,place,day) in [("奶绿，上海今天天气怎么样？","上海",0),("明天波士顿会不会下雨","波士顿",1),
            ("请帮我查一下 New York 的天气","New York",0),("后天伦敦有没有雨","伦敦",2),
            ("明天出门要带伞吗","",1),("今天天气如何","",0),("后天早上冷吗","",2),
            ("我这里的天气","",0),("现在外面几度","",0),("帮我看看明天的降水概率","",1),
            ("今天气温多少度","",0),("本机天气","",0),("能帮我查一下天气吗？","",0),
            ("今天上海天气怎么样，我要带伞吗？","上海",0),("我明天出门要带伞吗？","",1),("我现在的位置天气怎么样","",0),("今天的天气怎么样？","",0)] {
            guard let q=WeatherQuestion.parse(text) else {fatalError("Weather not recognized: "+text)}
            precondition(q.problem==nil && (q.city ?? "")==place && q.day==day,text)
        }
        for text in ["明早九点提醒我带伞","待办 查天气","明天提醒我看看上海天气","记住我喜欢下雨",
                     "这是谁的伞","我忘带伞了","下雨了，淋雨回来的","天气真好","怎么做天气预报",
                     "我的密码是秘密天气","我今天心情像天气","聊聊天气","下雨了","我有点热","你呢","你好","改到明天","查日程","明天有什么安排"] {
            precondition(WeatherQuestion.parse(text,following:true)==nil,text)
        }
        precondition(WeatherQuestion.parse("那明天呢")==nil)
        precondition(WeatherQuestion.parse("那明天呢",following:true)?.day==1)
        precondition(WeatherQuestion.parse("下周天气")?.problem != nil)
        print("PASS weather language, city slot, relative days and calendar/chat separation")
        let domain="weather.test."+UUID().uuidString
        let p=UserDefaults(suiteName:domain)!
        defer {p.removePersistentDomain(forName:domain)}
        let now=WeatherFixture.now
        let api=WeatherFixture()
        let place=WeatherPlace(name:"Mac 附近",lat:31.22222,lon:121.45806)!
        var hits=0
        let service=FlowerWeather(prefs:p,transport:api,locate:{hits+=1;return place})
        let diary=FlowerCalendar(prefs:p,now:now)
        let model=NailvButler(diary:diary,todos:GardenTodos(prefs:p),schedule:ReminderSchedule(prefs:p,now:now),weather:service)
        func send(_ input:String) {model.send(input,now:now)}
        func settle()async throws {
            for _ in 0..<100 {
                if !model.weatherBusy {return}
                try await Task.sleep(nanoseconds:10_000_000)
            }
            fatalError("Weather task did not finish")
        }
        send("明早九点提醒我带伞")
        let draft=model.proposal
        precondition(draft?.title=="带伞")
        send("今天要带伞吗")
        let before=await api.requests
        precondition(before.isEmpty && hits==0 && model.weatherSetup != nil && model.proposal==draft)
        model.selectWeather(.device,question:model.weatherSetup!,now:now)
        try await settle()
        let reply=model.lines.last!.weather!
        precondition(reply.temperature=="9°C" && reply.label.contains("12/23") && reply.probability==98 && hits==1)
        let first=await api.requests
        let raw=first[0].absoluteString
        precondition(first.count==1 && raw.contains("latitude=31.2&longitude=121.5&") && !raw.contains("22222") && raw.contains("timezone=auto"))
        let saved=String(describing:p.persistentDomain(forName:domain))
        precondition(!saved.contains("121.5") && !saved.contains("31.22222"))
        send("那明天呢？")
        try await settle()
        precondition(model.lines.last?.weather?.temperature=="5–11°C")
        send("明天下午需要带伞吗")
        try await settle()
        precondition(model.lines.last?.weather?.probability==46 && model.lines.last!.text.contains("16:00"))
        let same=await api.requests
        precondition(same.count==1 && hits==1 && draft==model.proposal)
        send("确认")
        precondition(diary.events.count==1 && diary.events[0].title=="带伞")
        model.clear()
        precondition(service.question("那明天呢",now:now)==nil)
        print("PASS opt-in location, coarse request, no device location persisted, local day, hourly cache and preserved reminder")
        let phone=FlowerWeather(prefs:p,phone:true,transport:api,locate:{fatalError("phone requested position")})
        precondition(phone.source==nil)
        let named=try await phone.query(WeatherQuestion.parse("上海天气")!,now:now)
        precondition(named.place=="上海" && hits==1 && phone.source==nil)
        let calls=await api.requests
        let items=URLComponents(url:calls[1],resolvingAgainstBaseURL:false)!.queryItems!
        precondition(items.first(where:{$0.name=="name"})?.value=="上海")
        precondition(phone.question("明天呢",now:now.addingTimeInterval(601))==nil)
        let city=try await service.search("上海市")
        precondition(city.count==1)
        service.select(.city(city[0]))
        precondition(phone.source == .city(city[0]))
        let local=try await service.query(.init(),now:now)
        precondition(local.place=="上海" && hits==1)
        service.select(nil)
        precondition(service.source==nil && phone.source==nil)
        print("PASS manual city search, saved choice, isolated phone fallback, source removal and ten-minute topic expiry")
        let denied=FlowerWeather(prefs:p,transport:api,locate:{throw WeatherIssue.denied})
        denied.select(.device)
        do {_=try await denied.query(.init(),now:now);fatalError("permission bypassed")}
        catch let e as WeatherIssue {precondition(e.message.contains("没有定位权限"))}
        service.select(.city(city[0]))
        for mode in [WeatherFixture.Mode.offline,.broken,.unknown] {
            await api.change(mode)
            let text=mode == .unknown ? "上海天气":"天气"
            send(text)
            try await settle()
            precondition(model.lines.last?.weather==nil && model.lines.last?.fromMe==false)
        }
        await api.change(.slow)
        send("天气");model.clear()
        try await Task.sleep(nanoseconds:40_000_000)
        precondition(model.lines.isEmpty && !model.weatherBusy)
        print("PASS permission denial, unavailable network, malformed forecast, unknown city and cancellation")
    }
}
