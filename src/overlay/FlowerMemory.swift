import Foundation

// Only user-authored notes and completed AI exchanges go here. Neither a
// calendar entry, a failed request nor the assistant's output creates a note.
struct FlowerMemory {
    struct Fact: Codable, Equatable, Identifiable {
        let id:Int
        var text:String
        var phone:Bool
    }
    struct Exchange: Codable, Equatable {
        let question:String
        let answer:String
        let phone:Bool
        let model:FlowerModel
        var turns:[FlowerTurn] {[FlowerTurn(fromMe:true,text:question),FlowerTurn(fromMe:false,text:answer)]}
        var lines:[ButlerLine] {
            let label=(phone ? "微信 · ":"")+model.provider.rawValue
            return turns.map{ButlerLine(fromMe:$0.fromMe,text:$0.text,provider:label)}
        }
    }
    private struct Archive:Codable {
        var version=1
        var nextID=1
        var facts=[Fact]()
        var enabled=true
        var keepRecent=false
        var recent=[Exchange]()
        var valid:Bool {
            version==1 && facts.count<=32 && nextID>0 && nextID<Int.max &&
            Set(facts.map(\.id)).count==facts.count &&
            facts.allSatisfy{$0.id>0 && $0.id<nextID && (1...120).contains($0.text.count)} &&
            recent.count<=6 && (keepRecent || recent.isEmpty) &&
            recent.allSatisfy{$0.model.valid && $0.model==recent.first?.model &&
                (1...2000).contains($0.question.count) && (1...5000).contains($0.answer.count)}
        }
    }
    enum Command:Equatable {
        case add(String),list,forget(String),resetRecent,help,clearFacts
    }
    private let url:URL?
    private var archive=Archive()
    private(set) var locked=false
    var facts:[Fact] {archive.facts}
    var enabled:Bool {archive.enabled && !locked}
    var keepRecent:Bool {archive.keepRecent && !locked}
    var count:Int {archive.recent.count}
    static func local(keepRecent:Bool)->Self {
        let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        let app=Bundle.main.bundleIdentifier ?? "io.github.nailv-desktop.butler"
        return Self(file:base.appendingPathComponent(app+"/Memory.noindex/chat-v1.json"),keepRecent:keepRecent)
    }
    init(file:URL?=nil,keepRecent:Bool=false) {
        url=file
        archive.keepRecent=keepRecent
        guard let file,FileManager.default.fileExists(atPath:file.path) else {return}
        do {
            let info=try file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey,.isSymbolicLinkKey])
            guard info.isRegularFile==true, info.isSymbolicLink != true,(info.fileSize ?? Int.max)<=2_000_000 else {locked=true;return}
            let read=try JSONDecoder().decode(Archive.self,from:Data(contentsOf:file))
            guard read.valid else {locked=true;return}
            archive=read
        } catch {locked=true}
    }
    private mutating func commit(_ copy:Archive) throws {
        guard !locked,copy.valid else {throw ButlerQuestion("记忆文件无法读取，原文件已保留。")}
        if let url {
            do {
                var dir=url.deletingLastPathComponent()
                let fm=FileManager.default
                try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
                guard try dir.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink != true else {throw CocoaError(.fileWriteNoPermission)}
                try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:dir.path)
                var values=URLResourceValues()
                values.isExcludedFromBackup=true
                try? dir.setResourceValues(values)
                let data=try JSONEncoder().encode(copy)
                guard data.count<=2_000_000 else {throw CocoaError(.fileWriteOutOfSpace)}
                try data.write(to:url,options:.atomic)
                try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
            } catch {throw ButlerQuestion("记忆没有保存成功，请检查 Mac 的储存空间和写入权限。")}
        }
        archive=copy
    }

    static func sensitive(_ text:String)->Bool {
        text.range(of:#"(?i)(密码|验证码|密钥|口令|助记词|私钥|身份证号|银行卡号|api[ _-]?key|access[ _-]?token|password|authorization:|bearer\s+\S+|sk-[A-Za-z0-9_-]{10,}|AIza[A-Za-z0-9_-]{20,})"#,options:.regularExpression) != nil
    }
    static func command(_ input:String)->Command? {
        var s=input.butlerTrimmed
        _=s.takePhrase(#"^(?:奶绿小管家|小管家|奶绿|奶姐)[，, ]*"#)
        _=s.takePhrase(#"^(?:请)?(?:帮我|替我)?"#)
        let compact=s.filter{!$0.isWhitespace}
        switch compact {
        case "记忆","我的记忆","查看记忆","查看长期记忆","记忆列表","你记得什么","你记住了什么","你记住了哪些","你记得我什么","你记得我哪些事":return .list
        case "清空对话","清除最近对话","清空最近对话","清空上下文","重新开始聊天":return .resetRecent
        case "清空记忆","清空长期记忆","删除全部记忆","忘记全部","忘记所有记忆":return .clearFacts
        case "记忆帮助","如何记忆","怎么记忆":return .help
        default:break
        }
        if s.takePhrase(#"^(?:请你)?记住(?:一下)?[，,:：\s]*"#) != nil {
            if s.range(of:"提醒我|叫我起床|待办|闹钟|添加日程|日程安排|^(?:今天|明天|明早|明晚|后天|下周|周[一二三四五六日天])",options:.regularExpression) != nil {return nil}
            return s.isEmpty ? .help:.add(s.butlerTrimmed)
        }
        if s.takePhrase(#"^(?:忘记(?:第)?|删除记忆|忘掉)[，,:：\s]*"#) != nil {
            return s.isEmpty ? .help:.forget(s.butlerTrimmed)
        }
        return nil
    }
    static let help="说「记住 我不吃香菜」保存偏好，发「我的记忆」查看，「忘记 #1」按编号删除。「清空对话」只清除最近的 AI 对话。"
    func summary()->String {
        guard !locked else {return "本机记忆暂时无法读取。"}
        if facts.isEmpty {return "还没有记下偏好。"+Self.help}
        return ([enabled ? "奶绿的长期记忆":"长期记忆 · 已暂停引用"]+facts.map{"#\($0.id)  "+$0.text}+["发「忘记 #编号」删除一条。"]).joined(separator:"\n")
    }
    func find(_ token:String)->Fact? {
        var t=token
        if let number=t.takePhrase(#"^#?(\d+)条?$"#),let id=Int(number[1]) {return facts.first{$0.id==id}}
        return facts.first{$0.text==token}
    }
    @discardableResult mutating func save(_ raw:String,phone:Bool=false,replacing old:Fact?=nil)throws->Fact {
        let text=raw.split(whereSeparator:\.isWhitespace).joined(separator:" ")
        guard !text.isEmpty,text.count<=120,text.utf8.count<=2048 else {throw ButlerQuestion("每条偏好请写 1 到 120 个字。")}
        guard !Self.sensitive(text) else {throw ButlerQuestion("请勿在记忆里保存密钥、验证码或其他敏感信息。")}
        var next=archive
        if let same=facts.first(where:{$0.text==text}) {
            if let old,same.id != old.id {throw ButlerQuestion("这条偏好已经记在 #\(same.id) 了。")}
            if old==nil {return same}
        }
        let fact=Fact(id:old?.id ?? next.nextID,text:text,phone:phone)
        if let old {
            guard let i=next.facts.firstIndex(of:old) else {throw ButlerQuestion("这条记忆有变化，请重新选择。")}
            next.facts[i]=fact
            next.recent=[]
        } else {
            guard facts.count<32 else {throw ButlerQuestion("已经记了 32 条偏好，请先整理一下。")}
            next.facts.append(fact);next.nextID+=1
        }
        try commit(next)
        return fact
    }
    mutating func remove(_ item:Fact?) throws {
        var next=archive
        if let item {
            guard let i=next.facts.firstIndex(of:item) else {throw ButlerQuestion("这条记忆已经变化，请重新选择。")}
            next.facts.remove(at:i)
        } else {next.facts=[]}
        // A prior reply may quote a removed note. Do not send it again.
        next.recent=[]
        try commit(next)
    }
    mutating func configure(enabled:Bool,keepRecent:Bool)throws {
        var next=archive
        if !keepRecent || enabled != next.enabled {next.recent=[]}
        next.enabled=enabled;next.keepRecent=keepRecent
        try commit(next)
    }
    mutating func clearRecent()throws {
        guard !archive.recent.isEmpty else {return}
        var next=archive
        next.recent=[]
        try commit(next)
    }
    func recent(for option:FlowerModel?)->[Exchange] {
        guard keepRecent,let option,archive.recent.first?.model==option else {return []}
        return archive.recent
    }
    mutating func record(_ item:Exchange)throws {
        guard keepRecent else {return}
        var next=archive
        next.recent=Array((recent(for:item.model)+[item]).suffix(6))
        try commit(next)
    }

    // Small, deterministic local retrieval. Only topical matches and
    // standing address/style preferences travel with a normal AI question.
    func relevant(to input:String,previous:[FlowerTurn]=[],aboutCharacter:Bool=false)->[String] {
        guard enabled,!facts.isEmpty else {return []}
        func grams(_ text:String)->Set<String> {
            let a=Array(text.lowercased().filter{$0.isLetter || $0.isNumber})
            return Set(zip(a,a.dropFirst()).map{String([$0,$1])})
                .subtracting(["喜欢","我的","可以","什么","一下","今天","我想","觉得","一个","请你","我们","我是","你好","怎么","不要","希望","帮我","我不"])
        }
        let topics=[
            ["吃","饭","菜","香菜","食","餐","口味","外卖","忌口","甜品","辣","早餐","火锅","过敏"],
            ["奶茶","咖啡","喝","饮料","牛奶","冰块","甜度","少糖","无糖","分糖","去冰","果汁","茶饮","乌龙"],
            ["运动","锻炼","健身","跑步","瑜伽","骑车","游泳"],
            ["游戏","玩什么","上分","排位","开黑","打本"],
            ["喜欢什么花","喜欢哪种花","喜欢的花","花束","鲜花","百合","绣球","玫瑰","向日葵","兰花","郁金香","桔梗"],
            ["作息","起床","睡","早安","晚安","熬夜"],
            ["音乐","听歌","唱歌","歌单"],["读书","看书","小说","书单"],
            ["猫","宠物","狗","小动物"],["工作","上班","下班","通勤","办公室"]]
        let q=input.lowercased(),terms=grams(q)
        var matched=topics.filter{$0.contains(where:q.contains)}
        // Elliptical questions such as "那我的呢？" have no topic of
        // their own. Inherit only the previous user's topic, never an
        // assistant suggestion or a pasted document.
        if matched.isEmpty,q.count<=36,FlowerPersona.Cue(input).continuation {
            for turn in previous.reversed().filter(\.fromMe).prefix(3) {
                let before=turn.text
                guard before.count<=160,!before.hasPrefix("参考 LAPLACE 的"),!FlowerMemory.sensitive(before) else {break}
                matched=topics.filter{$0.contains(where:before.contains)}
                if !matched.isEmpty || !FlowerPersona.Cue(before).continuation {break}
            }
        }
        let picks=facts.compactMap{ item -> (Int,Fact)? in
            let note=item.text.lowercased()
            let style=note.range(of:"^我叫|称呼|叫我|昵称|名字是|说话|语气|回复|回答|请用|和我聊|用中文|用英文",options:.regularExpression) != nil
            if aboutCharacter && !style && q.range(of:"我俩|咱俩|我和你|你和我|我呢|我喜欢|我的口味|跟我一样",options:.regularExpression)==nil {return nil}
            let score=terms.intersection(grams(note)).count*4 + (style ? 2:0) +
                (matched.contains{$0.contains(where:note.contains)} ? 3:0)
            return score>0 ? (score,item):nil
        }.sorted{ $0.0 == $1.0 ? $0.1.id > $1.1.id : $0.0 > $1.0 }
        return picks.prefix(5).map{$0.1.text}
    }
}
