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
        for word in ["花店早报","看看晚报","撤销上一步","待办移到明天","给我看看今天的早报"] {
            precondition(router.needsLocal(word,now:now),word)
        }
        func say(_ word:String)->String { router.reply(word,now:now,sentAt:now,push:true,calendarPush:true) }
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
