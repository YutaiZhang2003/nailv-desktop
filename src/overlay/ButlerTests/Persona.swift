import Foundation

enum PersonaTests {
    typealias Scene = FlowerPersona.Scene
    static func run() throws {
        let cases: [(String,Scene?)] = [
            ("刚到家，给我留座了嘛", .home), ("下班路上好累，别给建议", .comfort),
            ("好委屈，本来还想打游戏的", .comfort), ("晚安啦奶姐", .sleep),
            ("奶姐，我想再开一局", .game), ("我把第一版做完了！！", .praise),
            ("咳咳，本质上来说呢？", .tease), ("晚饭点什么", .meal),
            ("二楼到底有什么可以买的梦", .shop), ("好想店长坚果", .manager),
            ("这到底是谁的伞呀", .rain), ("上次直播里到底是谁的伞", .memory),
            ("帮我安排一下明天", .planning), ("明天的提醒我怎么加", .planning),
            ("奶姐，打BOSS好难", .game), ("再打最后一局", .game),
            ("奶绿", nil), ("嗯", nil), ("解释一下 Swift 的字典", nil),
            ("我对坚果过敏", nil), ("今天的天气怎么样？",nil),
            ("参考 LAPLACE 的直播片段 2026-01-01「本质上来说，我很累」\n",nil),
            ("参考 LAPLACE 的直播片段 2026-01-01「坚果」\n我忘带伞了",.rain)
        ]
        for (text,expected) in cases {
            let scene=FlowerPersona.lesson(for:text)?.scene
            precondition(scene==expected, "\(text) expected \(String(describing:expected)), got \(String(describing:scene))")
        }
        precondition(Set(FlowerPersona.lessons.map(\.scene))==Set(Scene.allCases))
        precondition(FlowerPersona.lessons.allSatisfy { !$0.phrases.isEmpty && Set($0.examples).count == 2 })
        for (question,example) in [("好累不想说话","不吵你"),("这是谁的伞呢","便利店"),("下雨了","换衣服"),("提醒我明早起来","本机」发一下")] {
            let selected=FlowerPersona.prompt(for:[FlowerTurn(fromMe:true,text:question)],tone:.nailv)
            precondition(selected.contains(example), "unexpected example for "+question)
        }
        let turn=FlowerTurn(fromMe:true,text:"zz-1234567 今天想再来一把")
        let reply=FlowerTurn(fromMe:false,text:"zz-7654321")
        let first=FlowerPersona.prompt(for:[turn],tone:.nailv)
        let second=FlowerPersona.prompt(for:[turn,reply,turn],tone:.nailv)
        let third=FlowerPersona.prompt(for:[turn,reply,turn,reply,turn],tone:.nailv)
        precondition(first.contains("→") && second.contains("→") && !third.contains("→"))
        precondition(!second.contains("zz-") && !second.contains("输了不算") && first != second)
        let simple=FlowerPersona.prompt(for:[turn],tone:.simple)
        precondition(simple.count<first.count && !simple.contains("→") && !simple.contains("奶糖花"))
        let total=FlowerPersona.lessons.flatMap(\.phrases).count
        print("PASS persona \(cases.count) utterances, \(Scene.allCases.count) scenes, \(total) cues, example rotation and low-confidence fallback")

        // Inspect the actual wire format using synthetic input and no transport.
        typealias Json=[String:Any]
        func body(_ request:URLRequest)throws->Json {
            try JSONSerialization.jsonObject(with:request.httpBody!) as! Json
        }
        func instructions(_ provider:FlowerProvider,_ json:Json)->String {
            switch provider {
            case .gpt:return json["instructions"] as! String
            case .claude:return json["system"] as! String
            case .deepseek:return (json["messages"] as! [Json])[0]["content"] as! String
            case .gemini:return ((json["systemInstruction"] as! Json)["parts"] as! [Json])[0]["text"] as! String
            }
        }
        let now=Date(timeIntervalSince1970:1797843600)
        for provider in FlowerProvider.allCases {
            let model=FlowerModel(provider:provider,model:provider.suggested)
            for tone in FlowerTone.allCases {
                let r=try model.request([turn],key:"fixture",tone:tone)
                let prompt=instructions(provider,try body(r))
                precondition(prompt == (tone == .nailv ? first : simple))
                let task=try model.request([turn,reply,turn],key:"fixture",organize:true,now:now,tone:tone)
                let command=instructions(provider,try body(task))
                precondition(command==FlowerModel.schedulePrompt(now:now))
                precondition(!String(decoding:task.httpBody!,as:UTF8.self).contains(reply.text))
            }
        }
        print("PASS both tones across all four chat providers, no persona or previous messages in scheduling")
    }
}
