import Foundation

@MainActor enum DeskPhoneTests {
    static func run() async throws {
        let name="garden.desk.wx."+UUID().uuidString,p=UserDefaults(suiteName:name)!
        defer {p.removePersistentDomain(forName:name)}
        func date(_ hour:Int)->Date {
            FlowerCalendar.calendar.date(from:DateComponents(year:2026,month:12,day:22,hour:hour))!
        }
        var now=date(9)
        let diary=FlowerCalendar(prefs:p,now:now),todos=GardenTodos(prefs:p)
        let schedule=ReminderSchedule(prefs:p,now:now)
        let router=WeixinButler(diary:diary,todos:todos,schedule:schedule)
        for word in ["花店早报","看看晚报","撤销上一步","待办移到明天","给我看看今天的早报","明早八点半去上班会不会淋雨","我明天都有什么安排啊","奶绿，帮我记个带办，买牛奶"] {
            precondition(router.needsLocal(word,now:now),word)
        }
        func say(_ word:String)->String { router.reply(word,now:now,sentAt:now,push:true,calendarPush:true) }
        for word in ["把它往后推半小时","算了，晚半小时吧","再早一刻钟","刚才那条改到九点半","顺便提前十分钟叫我"] {
            precondition(router.needsLocal(word,now:now),word)
        }
        let mac=NailvButler(diary:diary,todos:todos,schedule:schedule)
        precondition(say("明早九点提醒我取花").contains("09:00"))
        precondition(say("确认").contains("取花"))
        let before=diary.events[0]
        let reader=WeixinButler(diary:diary,todos:todos,schedule:schedule,prefs:p)
        func ask(_ word:String)->String {reader.reply(word,now:now,sentAt:now,push:true,calendarPush:true)}
        precondition(ask("明天上午九点有安排吗").contains("取花"))
        precondition(reader.needsLocal("那十点呢",now:now))
        precondition(ask("那十点呢").contains("没有占用") && diary.events==[before])
        mac.send("晚半小时",now:now)
        precondition(mac.proposal==nil)
        precondition(say("改到九点半").contains("09:30"))
        precondition(say("顺便提前十分钟叫我").contains("09:20"))
        precondition(diary.events == [before])
        precondition(say("好的").contains("确认") && diary.events == [before])
        precondition(say("嗯，好的").contains("确认") && diary.events == [before])
        precondition(say("嗯，确认").contains("确认") && diary.events == [before])
        precondition(say("确认").contains("09:30") && diary.events.count==1 && diary.events[0].id==before.id)
        precondition(say("往后挪一刻钟").contains("09:45"))
        precondition(say("取消").contains("不保存"))
        precondition(say("把取花往后推半小时").contains("10:00"))
        precondition(say("确认").contains("10:00"))
        _=say("日程")
        precondition(!say("往后推半小时").contains("修改日程"))
        precondition(say("把取花往后推半小时").contains("10:30"))
        precondition(say("晚一点").contains("多久"))
        precondition(say("十分钟").contains("10:40"))
        precondition(say("提前七分钟提醒我").contains("多久"))
        precondition(say("五分钟").contains("10:35"))
        precondition(say("确认").contains("10:40"))
        now=now.addingTimeInterval(601)
        precondition(!say("改到十一点").contains("修改日程"))
        router.reset()
        precondition(diary.remove(before.id))
        diary.history.clear()
        now=date(9)
        print("PASS phone-only context, explicit confirmation, named offsets, expiry and local routing")
        precondition(say("待办 寄信").contains("确认"))
        precondition(say("确认").contains("放进待办") && todos.items.count==1)
        precondition(say("撤销").contains("确认") && todos.items.count==1)
        precondition(say("确认").contains("已撤销") && todos.items.isEmpty)
        let concert=date(20)
        precondition(diary.save(FlowerEvent(title:"洗花瓶",start:date(15)),now:now))
        precondition(diary.merge(LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:concert)],slots:[concert:"私有直播测试"],through:concert),now:now))
        precondition(say("撤销").contains("没有可撤销"))
        let memory=Memory(),api=Fixture()
        var a=try WXAccount(response:["ilink_bot_id":"bot","ilink_user_id":"owner","bot_token":"fixture"],now:now.addingTimeInterval(-100))
        a.context="conversation";memory.account=a
        p.set(true,forKey:"wxHasBinding");p.set(true,forKey:"wxSchedulePush")
        for e in BriefEdition.allCases {p.set(true,forKey:BriefDelivery.key(e))}
        var cues=[GardenReaction]()
        diary.history.react={cues.append($0)}
        let bot=WeixinBot(schedule:schedule,prefs:p,api:api,store:memory,now:{now})
        bot.share(diary:diary,todos:todos)
        await bot.start()
        defer {bot.shutdown()}
        bot.setBriefPush(true)
        precondition(!p.bool(forKey:BriefDelivery.phoneKey))
        bot.setSync(true);bot.setCalendarPush(true)
        let hello:WXObject=["from_user_id":"owner","to_user_id":"bot","message_type":1,"message_id":1,
            "create_time_ms":Int64(now.timeIntervalSince1970)*1000,"context_token":"conversation",
            "item_list":[["type":1,"text_item":["text":"同步状态"]] as WXObject]]
        await api.enqueue([hello])
        func wait(_ count:Int)async throws->[String] {
            for _ in 0..<120 {
                let replies=await api.output()
                if replies.count>=count {return replies}
                try await Task.sleep(nanoseconds:15_000_000)
            }
            fatalError("offline phone response missing \(count) \(bot.diagnosis.title)")
        }
        _=try await wait(1)
        precondition(cues.contains(.message))
        bot.checkBrief(now:now)
        try await Task.sleep(nanoseconds:50_000_000)
        let silent=await api.output()
        precondition(silent.count==1 && bot.diagnosis.healthy)
        bot.setBriefPush(true)
        bot.checkBrief(now:now);bot.checkBrief(now:now)
        let messages=try await wait(2)
        precondition(messages[1].contains("洗花瓶") && !messages[1].contains("私有直播测试"))
        bot.checkBrief(now:now)
        now=date(21);bot.resetDraft()
        precondition(p.object(forKey:"wxCalendarSince") as? Date==now)
        let row=GardenTodo(title:"保密的标题",day:GardenDay(now))
        precondition(todos.save(row))
        p.set(true,forKey:"privacy")
        bot.checkBrief(now:now)
        let evening=try await wait(3)
        precondition(evening[2].contains("花店晚报") && !evening[2].contains("保密的标题"))
        bot.setSync(false)
        precondition(!bot.canSendBriefs && !p.bool(forKey:BriefDelivery.phoneKey))
        for (state,action) in [("unlocking",GardenDiagnostic.Action.none),("locked",.unlock),("expired",.rebind),("retry",.retry),("unsent",.manage)] {
            let d=GardenDiagnostic.explain(state:state,bound:false,saved:true,temporary:false,context:false,sync:false,push:false,calendar:false,details:[])
            precondition(d.action==action && !d.healthy)
        }
        print("PASS phone-only undo, local report routing, private message cue, separate consent, deduplication, expiry, privacy and diagnostic actions")
    }
}
