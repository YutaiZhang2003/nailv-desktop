import Foundation

private actor DemoVault:FlowerCredentialStore {
    var secrets=[FlowerProvider:String]()
    func key(_ provider:FlowerProvider)throws->String {
        guard let v=secrets[provider] else {throw FlowerAIError("no key")}
        return v
    }
    func save(_ value:String,for provider:FlowerProvider) {secrets[provider]=value}
    func remove(_ provider:FlowerProvider){ secrets.removeValue(forKey:provider) }
}

private actor DemoHTTP:FlowerTransport {
    var requests=[URLRequest]()
    var slow=false
    func delay() {slow=true}
    func send(_ r:URLRequest)async throws->FlowerResponse {
        requests.append(r)
        if slow {try await Task.sleep(nanoseconds:3_000_000_000)}
        if r.url?.host=="api.openai.com",let body=r.httpBody,String(decoding:body,as:UTF8.self).contains("解析成一个纯 JSON") {
            let json = #"{"action":"find","first":"2026-12-22","last":"2026-12-22","begin":780,"end":1080,"duration":90,"name":"散步"}"#
            let data=try JSONSerialization.data(withJSONObject:["output":[["type":"message","content":[["type":"output_text","text":json]]]]])
            return FlowerResponse(data:data)
        }
        let answer:String
        switch r.url?.host {
        case "api.openai.com":answer = #"{"output":[{"type":"reasoning"},{"type":"message","content":[{"type":"output_text","text":"你好"}]}]}"#
        case "api.anthropic.com":answer = #"{"content":[{"type":"thinking","thinking":"skip"},{"type":"text","text":"你好"}]}"#
        case "api.deepseek.com":answer = #"{"choices":[{"message":{"reasoning_content":"skip","content":"你好"}}]}"#
        case "generativelanguage.googleapis.com":answer = #"{"candidates":[{"content":{"parts":[{"thought":true,"text":"skip"},{"text":"你好"}]}}]}"#
        case "eidolon.vrp.moe":
            precondition(r.value(forHTTPHeaderField:"Authorization")==nil && r.value(forHTTPHeaderField:"x-api-key")==nil)
            let body=String(decoding:r.httpBody!,as:UTF8.self)
            if body.contains("notifications/initialized") {return FlowerResponse(data:Data())}
            if body.contains("initialize") {return FlowerResponse(data:Data(#"{"id":1,"result":{"protocolVersion":"2025-06-18"}}"#.utf8),session:"mock")}
            precondition(r.value(forHTTPHeaderField:"Mcp-Session-Id")=="mock" && body.contains("search_persona_facts"))
            answer = #"data: {"id":2,"result":{"content":[{"text":"{\"results\":[{\"text\":\"示例\",\"date\":\"2026-01-02\"}]}"}]}}"#
        default:fatalError("unexpected destination")
        }
        return FlowerResponse(data:Data(answer.utf8))
    }
}
@MainActor enum ConversationTests {
    static func run()async throws {
        let domain="garden.tests."+UUID().uuidString
        let prefs=UserDefaults(suiteName:domain)!
        defer {prefs.removePersistentDomain(forName:domain)}
        let transport=DemoHTTP(),keys=DemoVault()
        let chat=FlowerChat(prefs:prefs,keys:keys,transport:transport)
        try PersonaTests.run()
        precondition(chat.active==nil && chat.tone == .nailv)
        chat.send("不能联网")
        let initial=await transport.requests
        precondition(initial.isEmpty)
        func settle()async throws {
            for _ in 0..<100 where chat.working {try await Task.sleep(nanoseconds:5_000_000)}
            precondition(!chat.working && chat.problem==nil)
        }
        let secret="dummy-test-secret"
        for provider in FlowerProvider.allCases {
            let model=FlowerModel(provider:provider,model:provider.suggested)
            try await chat.apply(model,key:secret,remember:true)
            precondition(chat.lines.isEmpty)
            chat.send("你好")
            try await settle()
            precondition(chat.lines.last?.text=="你好" && chat.lines.first?.provider==provider.rawValue)
            let req=await transport.requests.last!
            precondition(req.httpMethod=="POST" && req.url?.host==provider.host && req.url?.query==nil)
            let body=String(decoding:req.httpBody!,as:UTF8.self)
            precondition(!body.contains(secret) && !body.contains("不能联网"))
            switch provider {
            case .gemini:precondition(req.value(forHTTPHeaderField:"x-goog-api-key")==secret && body.contains("systemInstruction"))
            case .claude:precondition(req.value(forHTTPHeaderField:"x-api-key")==secret && req.value(forHTTPHeaderField:"anthropic-version") != nil)
            case .gpt:precondition(req.value(forHTTPHeaderField:"Authorization")=="Bearer "+secret && body.contains("\"store\":false"))
            case .deepseek:precondition(req.value(forHTTPHeaderField:"Authorization")=="Bearer "+secret && body.contains("messages"))
            }
            let r=try model.request([FlowerTurn(fromMe:true,text:"先前的消息"),FlowerTurn(fromMe:true,text:"整理")],key:secret,organize:true)
            precondition(!String(decoding:r.httpBody!,as:UTF8.self).contains("先前的消息"))
            let now=FlowerCalendar.calendar.date(from:DateComponents(year:2026,month:12,day:21,hour:11,minute:5))!
            let question="明天下午帮我挑九十分钟散步"
            let parse=try model.request([FlowerTurn(fromMe:true,text:"隐私消息"),FlowerTurn(fromMe:true,text:question)],key:secret,now:now,planning:true)
            let payload=String(decoding:parse.httpBody!,as:UTF8.self)
            precondition(payload.contains("2026-12-21") && payload.contains("11:05") && payload.contains(question))
            precondition(!payload.contains("隐私消息") && !payload.contains("花店") && !payload.contains(secret))
            if provider == .gpt {
                let count=await transport.requests.count
                let parsed=try await chat.interpretPlan(question,now:now)
                let requests=await transport.requests
                precondition(requests.count==count+1 && parsed.duration==90 && parsed.name=="散步")
                let actual=String(decoding:requests.last!.httpBody!,as:UTF8.self)
                precondition(actual.contains(question) && !actual.contains("你好") && chat.lines.count==2)
                chat.send("聊点别的")
                try await settle()
                let later=await transport.requests.last!
                precondition(!String(decoding:later.httpBody!,as:UTF8.self).contains("散步"))
            }
            precondition((try? model.decode(Data(#"{"error":{"message":"secret"}}"#.utf8)))==nil)
            precondition((try? model.request([],key:"BAD\nHEADER"))==nil)
            precondition(!FlowerModel(provider:provider,model:"../secret?key=X").valid)
        }
        print("PASS planning with all four provider payloads, isolated chat, opt-in mock interpretation")
        // A local prompt can appear between two AI turns in the very same
        // transcript. It and the local confirmation must remain off the wire.
        let local=NailvButler(diary:FlowerCalendar(prefs:prefs),todos:GardenTodos(prefs:prefs),schedule:ReminderSchedule(prefs:prefs))
        local.send("每周三晚上七点提醒我只留在本机的事情")
        let pending=local.proposal
        precondition(pending != nil)
        let priorLines=chat.lines.map(\.id)
        let priorCount=await transport.requests.count
        chat.chooseTone(.simple)
        let afterCount=await transport.requests.count
        precondition(priorCount==afterCount && chat.lines.map(\.id)==priorLines && chat.active?.provider == .claude)
        precondition(FlowerChat(prefs:prefs,keys:keys,transport:transport).tone == .simple)
        chat.send("接着聊")
        try await settle()
        let merged=ButlerLine.transcript(local:local.lines,ai:chat.lines)
        precondition(merged.map(\.id)==(Array(chat.lines.prefix(2))+local.lines+Array(chat.lines.suffix(2))).map(\.id))
        let sent=await transport.requests.last!
        let data=String(decoding:sent.httpBody!,as:UTF8.self)
        precondition(data.contains("接着聊") && data.contains("你好") && !data.contains("只留在本机"))
        precondition(!data.contains("奶糖花"))
        chat.chooseTone(.nailv)
        precondition(FlowerChat(prefs:prefs,keys:keys,transport:transport).tone == .nailv)
        print("PASS changing tone persists, preserves history, and sends no network requests")
        chat.send("只整理本条",organize:true)
        try await settle()
        let organized=await transport.requests.last!
        let taskBody=String(decoding:organized.httpBody!,as:UTF8.self)
        precondition(taskBody.contains("只整理本条") && !taskBody.contains("接着聊") && !taskBody.contains("只留在本机"))
        precondition(local.proposal==pending && local.diary.events.isEmpty)
        print("PASS unified transcript order and isolation of local drafts, proposals and AI context")
        let saved=FlowerChat(prefs:prefs,keys:keys,transport:transport)
        precondition(saved.active==chat.active && saved.lines.isEmpty)
        let raw=String(describing:prefs.persistentDomain(forName:domain))
        precondition(!raw.contains(secret) && !raw.contains("你好"))
        try await chat.forget(.claude)
        precondition(chat.active==nil)
        let results=try await FlowerKnowledge(transport:transport).search("模拟",in:.character)
        precondition(results.count==1 && results[0].text=="示例")
        try await chat.apply(FlowerModel(provider:.gemini,model:"demo"),key:"fixture",remember:false)
        await transport.delay()
        chat.send("这次不发送")
        chat.clear()
        precondition(!chat.working && chat.lines.isEmpty && chat.problem==nil)
        chat.disable()
        precondition(FlowerChat(prefs:prefs,keys:keys,transport:transport).active==nil)
        print("PASS four mock provider requests, isolated credentials and history, no private context, manual lookup, cancellation, disable")
    }
}
