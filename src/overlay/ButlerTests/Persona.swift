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

        // Use made-up scenes. A later turn can narrow the excuse, let her
        // off the hook or change what the last button press would have done.
        typealias Act=FlowerPersona.Improv
        func thread(_ lines:[String])->[FlowerTurn] {
            var turns=[FlowerTurn]()
            for line in lines {
                if !turns.isEmpty {turns.append(FlowerTurn(fromMe:false,text:"zz-assistant-fixture"))}
                turns.append(FlowerTurn(fromMe:true,text:line))
            }
            return turns
        }
        let boast="你不是说不喝饮料吗？那这是什么？"
        let proof="你那根吸管还挂在上面。"
        let admit="我没怪你，专门给你买的呀。"
        let caught="我还没说少了什么，你怎么先把袋子藏起来了？"
        let fall="这关的小怪刚才把你撞到山下了，要不读档？"
        let twist="好消息是自动存档了，坏消息是已经掉下去了。"
        let scenes:[([String],Act)]=[
            (["奶姐，你说你什么都敢吃，那我上菜了哦？"],.dare),
            (["这游戏可真公平，我方刚复活就死了。"],.irony),
            ([boast],.bluff),([boast,proof],.cornered),([boast,proof,admit],.relief),
            ([caught],.slip),([caught,admit],.relief),([fall],.mishap),([fall,twist],.setback),
            (["我被小怪一巴掌打回城了，笑死。"],.spectating),
            (["我又被小怪拍回城了。","一加载，又回到原地了。"],.spectating),
            (["那个BOSS只剩一丝血了，居然还回血！"],.mishap)]
        for (lines,action) in scenes {
            let turns=thread(lines)
            for phone in [true,false] {
                let prompt=FlowerPersona.prompt(for:turns,tone:.nailv,phone:phone)
                precondition(prompt.contains(action.style) && !prompt.contains("→"),"missed beat \(action) for \(lines)")
                precondition(!prompt.contains("zz-assistant") && !prompt.contains(lines.last!))
                precondition(!FlowerPersona.prompt(for:turns,tone:.simple,phone:phone).contains(action.style))
            }
        }
        for lines in [[boast,"你能看到我桌面上还开着什么吗？"],[boast,"换个话题，门还开着。"],
                      [boast,"吃饭去了。",admit],[fall,"我最近很难过，不想说话。"],[fall,"明天十点提醒我读档。"],
                      [fall,"怎么恢复自动存档？"],["你觉得这游戏好玩吗？"],["你能查到我的浏览记录吗？"],
                      ["你怎么知道我的名字？"],["我没说过我住哪，你怎么知道？"],["我不是说存档，我说的是备份。"],["认真讲，关底那个BOSS怎么打？"],
                      ["我刚才读档失败了，能不能教我怎么恢复？"],["你不是说你看不到我吗？现在又看得到了？"],
                      ["你说你不记得我了，那你还记得我的生日吗？"],["你不是说不会自己发微信吗？怎么又发了？"],
                      ["这游戏刚才又崩溃了，我很沮丧。"],["我上次面试老板说BOSS直聘上的职位已招满。"]] {
            let prompt=FlowerPersona.prompt(for:thread(lines),tone:.nailv)
            precondition(!prompt.contains("他递过来的小剧场"),"inappropriate banter: \(lines)")
        }
        for provider in FlowerProvider.allCases {
            let model=FlowerModel(provider:provider,model:provider.suggested)
            for phone in [true,false] {
                let request=try model.request(thread([fall,twist]),key:"fixture",phone:phone)
                let inSystem=instructions(provider,try body(request))
                precondition(inSystem.contains(Act.setback.style) && !inSystem.contains(twist) && !inSystem.contains("zz-assistant"))
                precondition(!inSystem.contains("替对方高兴"))
                precondition(inSystem.contains("微信私聊")==phone)
            }
        }
        let hushed=FlowerPersona.prompt(for:thread(["我没说是谁拿的，你怎么连吃了几口都知道？"]),tone:.nailv)
        precondition(hushed.contains("不能编一个记忆"))
        let repeated=FlowerPersona.prompt(for:[.init(fromMe:true,text:fall),.init(fromMe:false,text:"等、等一下！"),.init(fromMe:true,text:twist)],tone:.nailv)
        precondition(repeated.contains("别再喊停"))
        print("PASS improvised banter, third-turn relief, game perspectives, setbacks and task boundaries")
    }
}
