import Foundation

@MainActor enum MemoryTests {
    static func run() throws {
        let fm=FileManager.default
        let folder=fm.temporaryDirectory.appendingPathComponent("test-memory-"+UUID().uuidString)
        let url=folder.appendingPathComponent("chat-v1.json")
        defer {try? fm.removeItem(at:folder)}
        let domain="memory.tests."+UUID().uuidString
        let p=UserDefaults(suiteName:domain)!
        defer {p.removePersistentDomain(forName:domain)}
        let chat=FlowerChat(prefs:p,memory:FlowerMemory(file:url,keepRecent:true))
        func handle(_ s:String)->String {chat.handleMemory(FlowerMemory.command(s)!)}
        precondition(FlowerMemory.command("明天提醒我吃饭")==nil)
        precondition(FlowerMemory.command("记住明天提醒我吃饭")==nil)
        precondition(FlowerMemory.command("我喜欢冰淇淋")==nil)
        precondition(handle("奶绿，记住：我不吃香菜").contains("#1"))
        precondition(handle("记住 我不吃香菜").contains("#1"))
        precondition(handle("帮我记住我喜欢蓝色").contains("#2"))
        precondition(handle("记住 叫我小叶").contains("#3"))
        precondition(handle("记住 我的验证码是123456").contains("敏感"))
        precondition(handle("记住 API KEY abc").contains("敏感"))
        precondition(handle("我的记忆").contains("不吃香菜") && chat.memory.facts.count==3)
        let current=FlowerMemory(file:url)
        let picked=current.relevant(to:"晚饭吃点什么？")
        precondition(picked.contains("我不吃香菜") && picked.contains("叫我小叶") && !picked.contains("我喜欢蓝色"))
        precondition(!current.relevant(to:"有什么游戏推荐").contains("我不吃香菜"))
        let attrs=try fm.attributesOfItem(atPath:url.path)
        precondition((attrs[.posixPermissions] as? NSNumber)?.intValue==0o600)
        let raw=String(describing:p.persistentDomain(forName:domain))
        precondition(!raw.contains("香菜") && !raw.contains("小叶"))
        print("PASS opt-in memory, relevance, duplicate and secret rejection, stable IDs, local file mode and restart")

        for provider in FlowerProvider.allCases {
            let model=FlowerModel(provider:provider,model:provider.suggested)
            let input=[FlowerTurn(fromMe:true,text:"晚饭吃点什么？")]
            let regular=try model.request(input,key:"fixture",preferences:picked)
            let one=try model.request(input,key:"fixture",organize:true,preferences:picked)
            let plan=try model.request(input,key:"fixture",planning:true,preferences:picked)
            let data=String(decoding:regular.httpBody!,as:UTF8.self)
            precondition(data.contains("我不吃香菜") && data.contains("叫我小叶") && !data.contains("我喜欢蓝色"))
            for req in [one,plan] {precondition(!String(decoding:req.httpBody!,as:UTF8.self).contains("叫我小叶"))}
        }
        print("PASS preferences isolated from both planning APIs on four provider schemas")

        let model=FlowerModel(provider:.gpt,model:"sample")
        var memory=current
        for n in 1...9 {
            try memory.record(.init(question:"第\(n)问",answer:"第\(n)答",phone:n%2==0,model:model))
        }
        let recent=FlowerMemory(file:url).recent(for:model)
        precondition(recent.count==6 && recent[0].question=="第4问" && recent.last!.answer=="第9答")
        precondition(memory.recent(for:.init(provider:.gemini,model:"sample")).isEmpty)
        p.set(["GPT":"sample"],forKey:"flowerChat.providers.v1")
        p.set("GPT",forKey:"flowerChat.enabled.v1")
        let restored=FlowerChat(prefs:p,memory:FlowerMemory(file:url))
        precondition(restored.lines.count==12 && restored.lines[0].provider=="微信 · GPT")
        restored.closeWindow()
        precondition(restored.lines.count==12)
        restored.clear()
        precondition(FlowerMemory(file:url).count==0 && restored.memory.facts.count==3)
        let first=restored.memory.facts[0]
        try restored.storeFact("我不吃茄子",replacing:first)
        precondition((try? restored.storeFact("意外覆盖",replacing:first))==nil)
        precondition(restored.handleMemory(.forget("#2")).contains("忘记 #2"))
        precondition(restored.memory.facts.map(\.id)==[1,3])
        try restored.updateMemory(enabled:false,keepRecent:false)
        precondition(FlowerMemory(file:url).relevant(to:"晚饭吃什么").isEmpty)
        try restored.forgetFact(nil)
        precondition(FlowerMemory(file:url).facts.isEmpty)
        let bad=Data("unreadable".utf8)
        try bad.write(to:url)
        var locked=FlowerMemory(file:url)
        precondition(locked.locked && (try? locked.save("不能覆盖"))==nil)
        let still=try Data(contentsOf:url)
        precondition(still==bad)
        print("PASS six-round cap, model scoping, edits, pause, delete, clear, and unreadable archive preserved")
    }
}
