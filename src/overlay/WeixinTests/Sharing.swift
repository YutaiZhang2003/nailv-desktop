import Foundation

// All traffic stays inside Fixture. No device, credentials or production defaults.
@MainActor enum SharingTests {
    static func run() async throws {
        let domain="flower.wx-sync."+UUID().uuidString
        let prefs=UserDefaults(suiteName:domain)!
        defer {prefs.removePersistentDomain(forName:domain)}
        let cal=FlowerCalendar.calendar
        let base=cal.date(from:DateComponents(year:2026,month:12,day:21,hour:12))!
        func time(_ min:Int)->Date { base.addingTimeInterval(Double(min*60)) }
        var now=base
        let schedule=ReminderSchedule(prefs:prefs,now:base)
        for entry in schedule.rules { schedule.setEnabled(entry.activity,false,now:base) }
        let book=FlowerCalendar(prefs:prefs,now:base)
        let todos=GardenTodos(prefs:prefs)
        let mac=NailvButler(diary:book,todos:todos,schedule:schedule)
        let phone=WeixinButler(diary:book,todos:todos,schedule:schedule)
        @discardableResult func say(_ input:String,at:Date?=nil)->String {
            phone.reply(input,now:now,sentAt:at ?? now,push:true,calendarPush:true)
        }
        let wake=schedule[.wake].timeLabel
        assert(say("把日常提醒 起床改到 07:45").contains("07:45"))
        assert(schedule[.wake].timeLabel==wake)
        say("确认")
        assert(schedule[.wake].timeLabel=="07:45" && !schedule[.wake].enabled)
        say("把日常提醒 起床改到 07:50")
        assert(schedule.changeTime(.wake,hour:7,minute:55,now:now))
        assert(say("确认").contains("刚被改过") && schedule[.wake].timeLabel=="07:55")
        mac.send("待办 电脑上的草稿",now:now)
        assert(say("确认").contains("没有") && todos.items.isEmpty)
        let preview=say("提醒我明天上午9:30点左右，继续work on the draft")
        precondition(preview.contains("09:30") && preview.contains("继续 work on the draft") && !preview.contains("点左右"),preview)
        say("取消")
        precondition(book.events.isEmpty)
        assert(say("奶绿，明早八点半提醒我上班").contains("08:30"))
        assert(say("改成上午九点").contains("09:00"))
        assert(say("好的").contains("确认") && book.events.isEmpty)
        assert(say("确认").contains("上班") && book.events.count==1)
        assert(mac.proposal?.title=="电脑上的草稿" && cal.isDate(book.selected,inSameDayAs:base))
        mac.confirm(now:now)
        assert(say("待办").contains("电脑上的草稿") && say("明天").contains("上班"))
        assert(say("12月22日的日程").contains("上班") && !say("后天").contains("上班"))
        say("把日程 上班改到明天 10:30")
        say("确认")
        assert(book.events[0].start == time(1350))
        let first=book.events[0]
        say("删除日程 上班")
        var local=first
        local.title="出门"
        assert(book.save(local,now:now,replacing:first))
        assert(say("确认").contains("变动") && book.events[0].title=="出门")
        assert(!book.save(first,now:now,replacing:first) && !book.remove(first.id,matching:first))
        say("把日程 出门改名为出门上班")
        say("确认")
        assert(say("日程").contains("出门上班"))
        say("删除日程 出门上班")
        say("确认")
        assert(book.events.isEmpty)
        assert(say("每周三晚上七点提醒我散步").contains("每周三"))
        say("确认")
        assert(book.events.count==1 && say("后天").contains("散步"))
        say("跳过下次 散步")
        say("确认")
        assert(!say("后天").contains("散步") && book.events(on:time(9*1440)).count==1)
        say("删除重复日程 散步")
        say("确认")
        assert(book.events.isEmpty)
        say("高优先级待办 取快递")
        say("确认")
        assert(todos.pending.first?.title=="取快递")
        say("把取快递推迟到明天")
        say("确认")
        assert(todos.pending.last?.day==GardenDay(time(1440)))
        say("完成取快递")
        todos.change(todos.pending.last!,priority:.low)
        say("确认")
        assert(todos.finished.isEmpty)
        say("完成取快递")
        say("确认")
        assert(todos.finished.first?.title=="取快递")
        say("删除待办 电脑上的草稿")
        say("取消")
        assert(todos.pending.count==1)
        say("待办 不要保存")
        now=time(11)
        assert(say("确认").contains("10 分钟") && todos.items.count==2)
        say("待办 乱序确认")
        assert(say("确认",at:time(10)).contains("更早") && todos.items.count==2)
        phone.reset()
        assert(say("确认").contains("没有") && todos.items.count==2)
        print("PASS   isolated drafts, corrections, agenda, rename, deletion, reschedule, task editing, stale changes and expiry")

        now=time(15)
        let start=time(20)
        let show=LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:start)],
                             slots:[start:"测试直播"],through:start)
        assert(book.merge(show,now:now))
        let event=FlowerEvent(title:"去买菜",start:time(25),lead:5)
        assert(book.save(event,now:now))
        assert(!say("今天").contains("测试直播") && !say("日程").contains("测试直播"))
        assert(say("下一项").contains("去买菜"))
        let memory=Memory(), api=Fixture()
        var account=try WXAccount(response:["ilink_bot_id":"bot","ilink_user_id":"owner","bot_token":"fixture"],now:now)
        account.context="conversation"
        memory.account=account
        prefs.set(true,forKey:"wxHasBinding")
        func startBot(_ calendar:FlowerCalendar)->WeixinBot {
            let bot=WeixinBot(schedule:schedule,prefs:prefs,api:api,store:memory,now:{now})
            bot.share(diary:calendar,todos:todos)
            return bot
        }
        func text(_ id:Int,_ command:String)->WXObject {
            ["from_user_id":"owner","to_user_id":"bot","message_type":1,"message_id":id,
             "create_time_ms":Int64(now.timeIntervalSince1970)*1000,"context_token":"conversation",
             "item_list":[["type":1,"text_item":["text":command]] as WXObject]]
        }
        func wait(_ count:Int) async throws -> [String] {
            for _ in 0..<150 {
                let messages=await api.output()
                if messages.count>=count {return messages}
                try await Task.sleep(nanoseconds:20_000_000)
            }
            fatalError("missing simulated WeChat reply \(count)")
        }
        let bot=startBot(book)
        await bot.start()
        await api.enqueue([text(1,"今天"),text(2,"开启微信提醒")])
        let before=try await wait(2)
        assert(!before[0].contains("去买菜") && !bot.syncEnabled && !bot.calendarEnabled)
        bot.setSync(true)
        bot.setCalendarPush(true)
        var group=text(3,"删除待办 电脑上的草稿")
        group["group_id"]="room"
        var stranger=text(4,"今天")
        stranger["from_user_id"]="other"
        await api.enqueue([group,stranger,text(5,"今天"),text(6,"待办 带雨伞"),text(7,"确认"),text(7,"确认")])
        let replies=try await wait(5)
        assert(replies.count==5 && replies[2].contains("去买菜") && !replies[2].contains("测试直播"))
        assert(replies[3].contains("回复「确认」") && replies[4].contains("放进待办"))
        assert(todos.items.filter{$0.title=="带雨伞"}.count==1)
        now=start
        let due=book.due(at:now)
        assert(due.count==2 && !book.claimWeixin(CalendarReminder(event,preview:true),now:now))
        assert(!book.claimWeixin(due.first(where:\.isLive)!,now:now))
        bot.notifyCalendar()
        bot.notifyCalendar()
        let pushes=try await wait(6)
        assert(pushes[5].contains("去买菜") && pushes[5].contains("12:25"))
        bot.shutdown()
        let fresh=FlowerCalendar(prefs:prefs,now:now)
        let restored=startBot(fresh)
        await restored.start()
        restored.notifyCalendar()
        await api.enqueue([text(8,"5分钟后")])
        let later=try await wait(7)
        assert(later.count==7 && later[6].contains("延后") && fresh.due(at:now).allSatisfy(\.isLive))
        now=time(25)
        restored.notifyCalendar()
        let repeatPush=try await wait(8)
        assert(repeatPush.last!.contains("去买菜"))
        await api.enqueue([text(9,"知道啦")])
        let received=try await wait(9)
        assert(received.last!.contains("收起") && fresh.due(at:now).allSatisfy(\.isLive))
        let overlap=time(26)
        for label in ["收衣服","洗水果"] {assert(fresh.save(FlowerEvent(title:label,start:overlap),now:now))}
        now=overlap
        restored.notifyCalendar()
        let both=try await wait(11)
        assert(Set(both.suffix(2)).count==2 && !both.contains(where:{$0.contains("测试直播")}))
        await api.enqueue([text(10,"知道啦"),text(11,"知道啦 #2")])
        let ack=try await wait(13)
        assert(ack[11].contains("#2") && ack[12].contains("收起"))
        assert(fresh.due(at:now).filter{!$0.isLive}.count==1)
        let remaining=fresh.due(at:now).first{!$0.isLive}!
        assert(fresh.respond(remaining,delay:0,now:now))
        assert(fresh.save(FlowerEvent(title:"静音测试",start:time(28)),now:now))
        restored.setCalendarPush(false)
        now=time(28)
        restored.notifyCalendar()
        await api.enqueue([text(12,"待办 马上取消")])
        _=try await wait(14)
        restored.setSync(false)
        restored.setSync(true)
        await api.enqueue([text(13,"确认")])
        let after=try await wait(15)
        assert(after.count==15 && !after.contains(where:{$0.contains("静音测试")}) && !todos.items.contains(where:{$0.title=="马上取消"}))
        // Reproduce a rejected push followed by a successful owner reply on a
        // fresh context. Neither the next tick nor a query should resend it.
        now=time(29)
        restored.setCalendarPush(true)
        assert(fresh.save(FlowerEvent(title:"模拟提醒甲",start:time(30)),now:now))
        await api.failOnce(WXError.service(-2))
        now=time(30)
        restored.notifyCalendar()
        for _ in 0..<100 {
            if prefs.string(forKey:"wxLinkStatus")=="unsent" {break}
            try await Task.sleep(nanoseconds:10_000_000)
        }
        assert(restored.settingsSummary.contains("微信未接受（-2）"))
        restored.notifyCalendar()
        now=time(31)
        var status=text(14,"同步状态")
        status["context_token"]="fresh-context"
        await api.expectContext("fresh-context")
        await api.enqueue([status,status])
        let recovery=try await wait(16)
        assert(recovery.count==16 && recovery.last!.contains("主动提醒") && recovery.last!.contains("微信未接受（-2）"))
        assert(!recovery.last!.contains("模拟提醒甲"))
        let details=restored.deliveryDetails.joined(separator:"\n")
        assert(details.contains("收到私聊") && details.contains("12:31 · 微信已接受"))
        assert(details.contains("12:30 · 微信未接受（-2）") && !details.contains("fresh-context") && !details.contains("模拟提醒甲"))
        assert(fresh.save(FlowerEvent(title:"模拟提醒乙",start:time(32)),now:now))
        await api.failOnce(URLError(.timedOut))
        now=time(32)
        restored.notifyCalendar()
        for _ in 0..<100 {
            if restored.settingsSummary.contains("发送结果未确认") {break}
            try await Task.sleep(nanoseconds:10_000_000)
        }
        assert(restored.settingsSummary.contains("发送结果未确认"))
        restored.notifyCalendar()
        let attempts=await api.attemptCount()
        let optedIn=prefs.object(forKey:"wxCalendarSince") as! Date
        assert(attempts==18 && optedIn==time(29))
        assert(fresh.pendingWeixin(at:now,since:optedIn).isEmpty)
        assert(fresh.pendingWeixin(at:now,since:base).map(\.title)==["静音测试"])
        restored.shutdown()
        assert(restored.deliveryDetails.isEmpty)
        print("PASS   separate push and reply results, fresh owner context, no retries after refusal or timeout, private diagnostics")
        let encoded=try JSONEncoder().encode(memory.account!)
        assert(!String(decoding:encoded,as:UTF8.self).contains("取快递"))
        print("PASS   paired owner only, calendar opt-in, no broadcasts/previews, no duplicate on restart, concurrent events, snooze, acknowledge and revoke")
    }
}
