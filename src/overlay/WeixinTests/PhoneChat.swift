import Foundation

private actor FakeSecrets:FlowerCredentialStore {
    func key(_ provider:FlowerProvider)throws->String {"offline-secret"}
    func save(_ value:String,for provider:FlowerProvider) {}
    func remove(_ provider:FlowerProvider) {}
}
private actor ModelFixture:FlowerTransport {
    var bodies=[String]()
    private var slow=false
    func slowNext() {slow=true}
    func send(_ req:URLRequest)async throws ->FlowerResponse {
        let body=String(decoding:req.httpBody!,as:UTF8.self)
        precondition(req.url?.host=="api.openai.com" && !body.contains("offline-secret") && !body.contains("WX-private"))
        bodies.append(body)
        if slow {slow=false;try await Task.sleep(nanoseconds:1_300_000_000)}
        let output="离线回答\(bodies.count)"
        let data=try JSONSerialization.data(withJSONObject:["output":[["type":"message","content":[["type":"output_text","text":output]]]]])
        return FlowerResponse(data:data)
    }
}
@MainActor enum PhoneChatTests {
    static func run()async throws {
        let domain="wx.chats."+UUID().uuidString
        let p=UserDefaults(suiteName:domain)!
        defer {p.removePersistentDomain(forName:domain)}
        let now=FlowerCalendar.calendar.date(from:DateComponents(year:2026,month:12,day:22,hour:12))!
        let schedule=ReminderSchedule(prefs:p,now:now)
        for rule in schedule.rules {schedule.setEnabled(rule.activity,false,now:now)}
        let diary=FlowerCalendar(prefs:p,now:now)
        let todo=GardenTodos(prefs:p)
        let router=WeixinButler(diary:diary,todos:todo,schedule:schedule)
        for cmd in ["明晚8点提醒我吃药","下周三开会","明天 13:00 看牙","提醒","取消","确认","完成取快递","高优先级待办 买菜","发一条日程","周五下午找空档","明天有什么安排","下一项","知道啦 #1","5分钟后","发个提醒","报到","同步状态","关闭微信提醒","把买菜推迟到明天","下班","日历","日程","今天","还有什么没做"] {
            precondition(router.needsLocal(cmd,now:now),"private routing: \(cmd)")
        }
        precondition(router.needsLocal("今天还有什么事",now:now))
        precondition(router.needsLocal("明天上午9:30点左右，继续work on the draft",now:now))
        precondition(router.needsLocal("记住明天三点开会",now:now))
        for cmd in ["早安","我要出门了","我到办公室了","今天就到这里吧","晚安","晚饭后提醒我洗衣服","路上要四十分钟","明天记得买牛奶"] {
            precondition(router.needsLocal(cmd,now:now),"life scene must stay local: \(cmd)")
        }
        for cmd in ["你好","晚饭吃什么","今晚吃什么好","晚上吃点什么比较好呢","我好累啊","还记得上一句吗","聊点什么吧","奶绿，你好呀","把晚安翻译成英文","我今天很高兴"] {
            precondition(!router.needsLocal(cmd,now:now),"casual routing: \(cmd)")
        }
        for local in ["一点提醒我吃饭","下午一点也不行","明天一点也不行","十一点都没空","我一点都不怕，晚上八点提醒我看电影","一点也不怕，九点开会"] {
            precondition(router.needsLocal(local,now:now),"clock stays local: "+local)
        }
        precondition(!router.needsLocal("我一点都不紧张。",now:now))
        for line in ["奶姐，你说你一点也不怕，那我把走廊的灯关了哦？","我可没说丢的是布丁啊，你怎么连什么口味都知道？",
                     "奶姐，这游戏真体贴，复活点就在毒池里。","奶姐，你不是说全程不看攻略吗？刚才切出去看什么了？","浏览器标签还挂着呢，《全流程保姆级图文攻略》。",
                     "奶姐，我就问桌上的曲奇少了几块，你捂嘴干嘛？","哎，我是想问好不好吃，那盒本来就留给你的。",
                     "奶姐，刚才那只怪把你打下悬崖了，要不读档吧。","好消息，自动存档了。坏消息，存的是你已经在半空的时候。"] {
            precondition(!router.needsLocal(line,now:now),"improvised chats stay in AI chat: "+line)
        }
        for phrase in ["奶姐，你在便利店丢了伞那回，后来是怎么回去的？","那你说下次路过要怎么补来着？",
                       "奶姐，健身环第六天，铺瑜伽垫的时候你吐槽了什么来着？","腿带上粘满猫毛也是同一天吧？",
                       "奶姐，我给花店接了个大单，一百束花，客人就一个要求。","得能下锅炒，他说西兰花也算花。",
                       "奶姐，明前奶绿这个名字是怎么来的？换个叫法差点叫什么？",
                       "奶姐，我把你说的最后一把剪成短视频了，四倍速还剩俩小时。",
                       "奶姐，新宿刮台风那回，你的透明伞到底撑了多久？","我就看了八遍。","就你吐槽寂静岭那一段。","就花边袜子那个。","她说你中文也一般。","挺好的。",
                       "你还认识雫lulu吗","奶姐，星瞳是谁","七海nanami呢","七海Nana7mi和海子姐是同一个人吗",
                       "奶姐，雫lulu又夸你中文标准了！","奶姐，首页又在推你和星瞳的剪辑了",
                       "奶姐，星瞳来你直播间啦！","她说下次想跟你一起打游戏，你去不去？",
                       "奶姐，首页又在推你和星瞳的剪辑了，绿瞳好甜！","所以你俩是已经和好了吗？",
                       "星瞳刚才夸你跳舞特别可爱。","奶姐，你当时不是对星瞳说《绝不认输》吗？",
                       "星瞳那边的梗我再给你发十条SC复读一下。","奶姐，你是不是特别讨厌星瞳啊？",
                       "奶姐，海子姐刚才在直播里提到你了！","她刷到你玩寂静岭的切片了哈哈哈",
                       "奶姐，莉莉丝说挺好的","发卡约你去KTV了","莉莉丝给你回了三个字","挺好的","卡绿是真的","你们俩真吵架了吗"] {
            precondition(!router.needsLocal(phrase,now:now),"AI creator question: "+phrase)
        }
        precondition(router.needsLocal("提醒我晚上九点看雫lulu直播",now:now))
        let keys=FakeSecrets(),model=ModelFixture()
        let chat=FlowerChat(prefs:p,keys:keys,transport:model,memory:.init(keepRecent:true))
        try await chat.apply(FlowerModel(provider:.gpt,model:"demo"),key:"offline-secret",remember:true)
        let vault=Memory(),api=Fixture()
        var account=try WXAccount(response:["ilink_bot_id":"bot","ilink_user_id":"owner","bot_token":"fixture"],now:now.addingTimeInterval(-600))
        account.context="conversation"
        vault.account=account;p.set(true,forKey:"wxHasBinding")
        let bot=WeixinBot(schedule:schedule,prefs:p,api:api,store:vault,now:{now})
        let sky=WeatherFixture()
        bot.share(diary:diary,todos:todo,cloud:chat,weatherAPI:sky)
        await bot.start()
        bot.setSync(true)
        defer {bot.shutdown()}
        func msg(_ n:Int,_ s:String,offset:Double=0)->WXObject {
            ["from_user_id":"owner","to_user_id":"bot","message_type":1,"message_id":n,
             "create_time_ms":Int64((now.timeIntervalSince1970+offset)*1000),"context_token":"conversation",
             "item_list":[["type":1,"text_item":["text":s]] as WXObject]]
        }
        func wait(_ count:Int,settled:Bool=true)async throws {
            for _ in 0..<250 {
                if await api.output().count>=count && (!settled || (!chat.working && !chat.phoneBusy)) {return}
                try await Task.sleep(nanoseconds:20_000_000)
            }
            fatalError("missing simulated phone reply \(count)")
        }
        await api.enqueue([msg(1,"你好")])
        try await wait(1)
        let before=await model.bodies
        precondition(before.isEmpty && !chat.phoneReady)
        chat.setWeixin(true,now:now.addingTimeInterval(-1))
        precondition(chat.phoneReady)
        var group=msg(2,"群聊")
        group["group_id"]="group"
        var stranger=msg(3,"别人的私聊")
        stranger["from_user_id"]="other"
        await api.enqueue([group,stranger,msg(4,"之前的消息",offset:-5),msg(5,"记住 我不吃香菜"),msg(5,"记住 我不吃香菜"),msg(6,"我的记忆"),msg(7,"验证码 123456")])
        try await wait(5)
        let welcome=await api.output()
        let after=await model.bodies
        precondition(after.isEmpty && chat.memory.facts.count==1 && welcome.count==5)
        precondition(welcome[2].contains("#1") && welcome[3].contains("我不吃香菜") && welcome[4].contains("敏感"))
        print("PASS auto opt-in, owner-only, group/stale/replay rejection, local memory and credential filtering")

        await api.enqueue([msg(8,"明天 14:00 提醒我 WX-private"),msg(9,"确认"),msg(10,"今天"),msg(11,"待办 WX-private 取快递"),msg(12,"取消"),msg(13,"同步状态")])
        try await wait(11)
        let local=await model.bodies
        precondition(local.isEmpty && diary.events.count==1 && todo.pending.isEmpty)
        chat.send("Mac第一句，午饭吃什么？")
        try await wait(11)
        chat.closeWindow()
        await api.enqueue([msg(14,"今晚吃什么好"),msg(14,"今晚吃什么好"),msg(15,"我刚才说了什么")])
        try await wait(13)
        let calls=await model.bodies
        precondition(calls.count==3 && calls[0].contains("我不吃香菜"))
        precondition(calls[1].contains("Mac第一句") && calls[1].contains("我不吃香菜") && calls[1].contains("离线回答1"))
        precondition(calls[2].contains("今晚吃什么好") && calls[2].contains("离线回答2"))
        precondition(!calls[0].contains("现在是微信私聊") && calls[1].contains("现在是微信私聊") && calls[2].contains("现在是微信私聊"))
        precondition(chat.lines.count==6 && chat.lines.last?.provider=="微信 · GPT" && chat.memory.count==3)
        chat.chooseTone(.simple)
        chat.send("换到电脑继续")
        try await wait(13)
        let mac=await model.bodies.last!
        precondition(mac.contains("我刚才说了什么") && mac.contains("离线回答3") && mac.contains("直接简短"))
        print("PASS calendar and todo isolation, two-way context across window close, one model request per delivered phone message")

        await model.slowNext()
        await api.enqueue([msg(16,"我想听个故事"),msg(17,"下一项")])
        try await wait(14,settled:false)
        let prompt=await api.output().last!
        precondition(chat.phoneBusy && !prompt.contains("离线回答"))
        chat.setWeixin(false)
        try await Task.sleep(nanoseconds:130_000_000)
        let cancelled=await api.output()
        precondition(!chat.phoneBusy && cancelled.count==14 && chat.memory.count==4)
        chat.setWeixin(true,now:now)
        await api.failOnce(WXError.transport)
        await api.enqueue([msg(18,"我想听故事")])
        for _ in 0..<120 {
            if await api.attemptCount()>=15 && !chat.phoneBusy {break}
            try await Task.sleep(nanoseconds:20_000_000)
        }
        let failures=await api.attemptCount()
        precondition(failures==15 && chat.memory.count==4)
        await api.enqueue([msg(19,"忘记 #1"),msg(20,"晚饭吃什么")])
        try await wait(16)
        let clean=await model.bodies.last!
        precondition(!clean.contains("香菜") && !clean.contains("Mac第一句") && !clean.contains("我想听故事") && clean.contains("直接简短"))
        precondition(chat.memory.facts.isEmpty && chat.memory.count==1)
        let native=FlowerWeather(prefs:p,transport:sky)
        native.select(.device)
        let beforeWeather=await model.bodies.count
        await api.enqueue([msg(21,"今天天气怎么样")])
        try await wait(17)
        let promptCity=await api.output().last!
        let beforeCity=await sky.requests
        precondition(promptCity.contains("上海天气") && beforeCity.isEmpty)
        await sky.anchor(now)
        await api.enqueue([msg(22,"上海今天天气怎么样")])
        try await wait(18)
        let named=await api.output().last!
        precondition(named.contains("上海") && named.contains("Open-Meteo") && named.contains("9°C"))
        await api.enqueue([msg(23,"那明天呢")])
        try await wait(19)
        let forecast=await api.output().last!
        let requests=await sky.requests
        let afterWeather=await model.bodies.count
        precondition(forecast.contains("明天") && requests.count==2 && beforeWeather==afterWeather)
        let liveScenes=["早安","我出门了","明天记得买牛奶","还有鸡蛋和面包","取消","明早十点开会","我路上要花四十分钟","再留十分钟","好的","取消","晚饭后提醒我洗衣服","再晚一点","取消"]
        let priorEvents=diary.events,priorTodos=todo.items
        for (idx,phrase) in liveScenes.enumerated() {
            await api.enqueue([msg(24+idx,phrase)])
            try await wait(20+idx)
        }
        let replies=Array(await api.output().suffix(liveScenes.count))
        let afterScenes=await model.bodies.count
        precondition(replies[0].contains("早安") && replies[3].contains("牛奶、鸡蛋、面包"))
        precondition(replies[6].contains("09:20") && replies[7].contains("09:10") && replies[8].contains("确认"))
        precondition(replies[10].contains("19:30") && replies[11].contains("20:00"))
        precondition(afterScenes==afterWeather && diary.events==priorEvents && todo.items==priorTodos)
        print("PASS bound phone life scenes, trip offsets, groceries and fuzzy follow-ups bypass AI and require confirmation")
        await sky.change(.slow)
        await api.enqueue([msg(24+liveScenes.count,"上海天气")])
        for _ in 0..<80 {
            if await sky.requests.count>2 {break}
            try await Task.sleep(nanoseconds:15_000_000)
        }
        let inFlight=await sky.requests.count
        precondition(inFlight==3)
        bot.setSync(false)
        try await Task.sleep(nanoseconds:70_000_000)
        let noLeak=await api.output().count
        precondition(noLeak==19+liveScenes.count)
        print("PASS owner weather, no AI requests or device coordinates, follow-up and revocation during city lookup")
        precondition(!chat.phoneEnabled && !chat.phoneReady)
        bot.setSync(true)
        chat.setWeixin(true,now:now)
        chat.weixinConnection(now.timeIntervalSince1970+2,sync:true)
        precondition(!chat.phoneEnabled)
        print("PASS local commands while AI waits, cancel, send failure with no retry, forgetting and rebinding revokes access")
    }
}
