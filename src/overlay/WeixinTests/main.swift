import AppKit
import Foundation

final class Memory:WXStore {
    var account: WXAccount?
    func read()throws -> WXAccount? { account }
    func write(_ account: WXAccount)throws { self.account=account }
    func delete()throws { account=nil }
}
actor Fixture:WXTransport {
    private var queue:[WXObject]=[]
    private var sent=[String]()
    private var failure:Error?
    private var attempts=0
    private var expectedContext="conversation"
    func failOnce(_ error:Error) {failure=error}
    func attemptCount()->Int {attempts}
    func expectContext(_ context:String) {expectedContext=context}
    func qr() async throws -> WXObject { fatalError("test does not use real credentials") }
    func poll(_ code:String,host:String,pin:String?) async throws -> WXObject { fatalError() }
    func receive(_ account:WXAccount) async throws -> WXObject {
        while queue.isEmpty { try await Task.sleep(nanoseconds:30_000_000) }
        let list=queue
        queue.removeAll()
        return ["msgs":list,"get_updates_buf":UUID().uuidString]
    }
    func send(_ text:String,to account:WXAccount)async throws {
        precondition(account.owner=="owner" && account.context==expectedContext && !text.isEmpty)
        attempts += 1
        if let error=failure {failure=nil;throw error}
        sent.append(text)
    }
    func enqueue(_ messages:[WXObject]) {queue+=messages}
    func output()->[String] {sent}
}
@main struct TestWeixin {
    @MainActor static func main() async throws {
        try await SharingTests.run()
        try await DeskPhoneTests.run()
        try await PhoneChatTests.run()
        let domain="io.github.nailv-desktop.tests."+UUID().uuidString
        let prefs=UserDefaults(suiteName:domain)!
        defer {prefs.removePersistentDomain(forName:domain)}
        let t=ReminderSchedule.calendar.date(from:DateComponents(year:2026,month:12,day:18,hour:18))!
        let schedule=ReminderSchedule(prefs:prefs,now:t.addingTimeInterval(-86400))
        assert(!schedule.enabled && schedule.due(at:t)==nil)
        for kind in Activity.allCases {schedule.setEnabled(kind,true,now:t.addingTimeInterval(-86400))}
        let base:WXObject=["ilink_bot_id":"bot","ilink_user_id":"owner","bot_token":"not-real","baseurl":"https://ilinkai.weixin.qq.com/"]
        let clean=try WXAccount(response:base,now:t)
        var a=clean
        var bad=base;bad.removeValue(forKey:"ilink_user_id")
        assert((try? WXAccount(response:bad,now:t))==nil)
        for url in ["https://attacker.invalid","http://ilinkai.weixin.qq.com","https://evil.weixin.qq.com.attacker.invalid","https://u@ilinkai.weixin.qq.com","https://ilinkai.weixin.qq.com:9000","https://ilinkai.weixin.qq.com/private","https://ilinkai.weixin.qq.com?x"] {
            assert((try? WXAPI.host(from:url))==nil)
        }
        let harmless="https://liteapp.weixin.qq.com/nonlogin-test-only"
        assert(WXAPI.qrContent(harmless) && !WXAPI.qrContent("https://attacker.invalid"))
        let image=WXPanel.qrImage(harmless)
        assert(image != nil && image!.size.width <= 222)
        let api=WXAPI()
        let poll=try api.request("get_qrcode_status",query:[.init(name:"qrcode",value:"a+b==/")])
        assert(poll.httpMethod=="GET" && poll.url!.absoluteString.contains("%2B"))
        assert(poll.value(forHTTPHeaderField:"Authorization")==nil)
        assert((try? WXAPI.message("x",to:clean))==nil)
        do { _=try WXAPI.decode(Data("{\"ret\":0,\"errcode\":-14}".utf8),status:200); assertionFailure() }
        catch WXError.expired {}
        func item(_ id:Int,_ text:String) -> WXObject {
            ["from_user_id":"owner","to_user_id":"bot","message_type":1,"message_id":id,
             "create_time_ms":Int64(t.timeIntervalSince1970)*1000,"context_token":"conversation",
             "item_list":[["type":1,"text_item":["text":text]] as WXObject]]
        }
        let hello=item(1,"报到")
        var inputs=[WXObject]()
        for (key,val) in [("group_id","room" as Any),("from_user_id","unknown" as Any),
                          ("message_type",2 as Any),("message_state",1 as Any),
                          ("context_token","" as Any),("create_time_ms",1200 as Any),
                          ("to_user_id","other" as Any)] {
            var row=hello;row[key]=val
            assert(a.accept(row,now:t)==nil && a.context.isEmpty)
            inputs.append(row)
        }
        assert(a.accept(hello,now:t)=="报到" && a.accept(hello,now:t)==nil)
        let msg=try WXAPI.message("下班",to:a)
        let request=try api.request("sendmessage",host:a.host,payload:msg,auth:a.token)
        assert(request.value(forHTTPHeaderField:"Authorization")=="Bearer not-real")
        let envelope=msg["msg"] as! WXObject
        assert(envelope["to_user_id"] as? String=="owner" && envelope["context_token"] as? String=="conversation")
        let f=Fixture(), v=Memory()
        prefs.set(true,forKey:"wxHasBinding")
        v.account=clean
        let bot=WeixinBot(schedule:schedule,prefs:prefs,api:f,store:v,now:{t})
        let notice=schedule.due(at:t)!
        await bot.start()
        bot.notify(notice)
        let output0=await f.output()
        assert(output0.isEmpty)
        await f.enqueue(inputs+[hello,hello])
        try await Task.sleep(nanoseconds:500_000_000)
        let output1=await f.output()
        assert(output1.count==1 && output1[0].contains("奶绿报到"))
        bot.notify(notice)
        try await Task.sleep(nanoseconds:80_000_000)
        let optOut=await f.output()
        assert(optOut.count==1 && !prefs.bool(forKey:"wxSchedulePush"))
        prefs.set(true,forKey:"wxSchedulePush")
        var preview=notice
        preview.preview=true
        bot.notify(preview)
        bot.notify(notice)
        bot.notify(notice)
        try await Task.sleep(nanoseconds:80_000_000)
        let output2=await f.output()
        assert(output2.count==2 && output2.last!.contains("18:00"))
        bot.shutdown()
        let next=WeixinBot(schedule:schedule,prefs:prefs,api:f,store:v,now:{t})
        await next.start()
        next.notify(notice)
        await f.enqueue([hello,item(2,"5 分钟后"),item(2,"5 分钟后")])
        try await Task.sleep(nanoseconds:500_000_000)
        let output3=await f.output()
        assert(output3.count==3 && schedule.due(at:t)==nil && schedule.next(after:t)?.fire==t.addingTimeInterval(300))
        assert(prefs.string(forKey:"wxLinkStatus")=="sent")
        let ack=WXAssistant.reply("知道啦",schedule:schedule,now:t.addingTimeInterval(300))
        assert(ack.contains("下班") && schedule.due(at:t.addingTimeInterval(301))==nil)
        assert(WXAssistant.reply("任意调试命令",schedule:schedule,now:t).contains("日程"))
        assert(WXAssistant.switchRequest("关闭微信提醒")==false)
        assert(WXAssistant.reply("今天几点下班？",schedule:schedule,now:t).contains("周一"))
        next.shutdown()
        let cal=ReminderSchedule.calendar
        func clock(_ day:Int,_ hour:Int,_ minute:Int=0) -> Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:hour,minute:minute))!
        }
        let full=WXAssistant.reply("日程",schedule:schedule,now:clock(18,21))
        for line in schedule.rules {assert(full.contains(line.label))}
        let sat=WXAssistant.reply("今天",schedule:schedule,now:clock(19,6))
        assert(sat.contains("07:30") && sat.contains("22:00") && sat.contains("23:00"))
        assert(!sat.contains("上班") && !sat.contains("下班"))
        let officeTime=clock(21,8,30)
        let office=schedule.due(at:officeTime)!
        let oldReply=WXAssistant.reply("知道啦",schedule:schedule,now:officeTime,sentAt:clock(21,7,59))
        assert(oldReply.contains("上班") && schedule.due(at:officeTime)==office)
        _=WXAssistant.reply("已下班",schedule:schedule,now:officeTime)
        assert(schedule.due(at:officeTime)==office)
        let stub = Fixture()
        let push=WeixinBot(schedule:schedule,prefs:prefs,api:stub,store:v,now:{clock(18,21)})
        await push.start()
        let timeline = [(18,22,0),(18,23,0),(19,7,30),(19,22,0),(19,23,0),(20,7,30),(20,22,0),(20,23,0),
                        (21,7,30),(21,8,30),(21,18,0),(21,22,0),(21,23,0)]
        for (index,components) in timeline.enumerated() {
            let (day,hour,minute) = components
            let time=clock(day,hour,minute)
            let current=schedule.due(at:time)!
            var preview=current
            preview.preview=true
            push.notify(preview)
            push.notify(current)
            push.notify(current)
            try await Task.sleep(nanoseconds:40_000_000)
            let messages=await stub.output()
            assert(messages.count==index+1 && messages.last!.contains(current.activity.spec.title))
            assert(messages.last!.contains(current.clock) && !messages.last!.contains("预览"))
            let reply=WXAssistant.reply("知道啦",schedule:schedule,now:time)
            assert(reply.contains(current.activity.spec.reply) && schedule.due(at:time)==nil)
        }
        prefs.set(false,forKey:"wxSchedulePush")
        let nextWake=schedule.due(at:clock(22,7,30))!
        push.notify(nextWake)
        try await Task.sleep(nanoseconds:70_000_000)
        let suppressed=await stub.output()
        assert(suppressed.count==timeline.count)
        assert(WXAssistant.reply("10 分钟后",schedule:schedule,now:nextWake.fire).contains("07:40"))
        assert(schedule.due(at:clock(22,7,40))?.activity == .wake)
        assert(schedule.due(at:clock(22,8,30))?.activity == .startWork)
        push.shutdown()
        print("PASS   private fixture, 13 timed pushes once each, five activities, daily and full queries, stale acknowledgement, push switch and 10-minute snooze")
        let serialized=try JSONEncoder().encode(v.account!)
        assert(!String(decoding:serialized,as:UTF8.self).contains("报到"))
        print("PASS   Weixin QR, origin checks, self-only binding, private text, replay, no context, preview, 18:00 once, restart, snooze, acknowledgement and isolation")
    }
}
