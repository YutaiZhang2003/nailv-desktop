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
        for cmd in ["你好","晚饭吃什么","今晚吃什么好","晚上吃点什么比较好呢","我好累啊","还记得上一句吗","聊点什么吧","奶绿，你好呀","早安","我今天很高兴"] {
            precondition(!router.needsLocal(cmd,now:now),"casual routing: \(cmd)")
        }
        let keys=FakeSecrets(),model=ModelFixture()
        let chat=FlowerChat(prefs:p,keys:keys,transport:model,memory:.init(keepRecent:true))
        try await chat.apply(FlowerModel(provider:.gpt,model:"demo"),key:"offline-secret",remember:true)
        let vault=Memory(),api=Fixture()
        var account=try WXAccount(response:["ilink_bot_id":"bot","ilink_user_id":"owner","bot_token":"fixture"],now:now.addingTimeInterval(-600))
        account.context="conversation"
        vault.account=account;p.set(true,forKey:"wxHasBinding")
        let bot=WeixinBot(schedule:schedule,prefs:p,api:api,store:vault,now:{now})
        bot.share(diary:diary,todos:todo,cloud:chat)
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
        bot.setSync(false)
        precondition(!chat.phoneEnabled && !chat.phoneReady)
        bot.setSync(true)
        chat.setWeixin(true,now:now)
        chat.weixinConnection(now.timeIntervalSince1970+2,sync:true)
        precondition(!chat.phoneEnabled)
        print("PASS local commands while AI waits, cancel, send failure with no retry, forgetting and rebinding revokes access")
    }
}
