import Foundation

/// Only whole requests handled by the local helper. Never infer an action
/// from a word inside a quoted title, an account instruction or a negation.
enum ButlerLife {
    enum Scene {case morning, leave, work, home, finish, night}
    enum Anchor:String {
        case breakfast="早饭后",lunch="午饭后",dinner="晚饭后",bed="睡前",soon="一会儿",meal="饭后"
    }
    enum Intent {
        case scene(Scene),carry,rest,lunch
        case shopping(Int,[String]), append([String]), remove([String]), shopDay(Int)
        case fuzzy(Int?,Anchor,String), mealAnswer(Anchor), nudge(Int)
        case route(Int,Int?), reserve(Int), departure, arrive(String,Int?,Int?)
        case clarify(String)
    }
    private static let days="今天|明天|后天|今晚|明晚|今早|明早"
    private static let whenToLeave="(?:那)?(?:我)?(?:需要|应该|得|要|该|最晚)?(?:几点|什么时候)(?:走|出门|出发)(?:合适|比较好)?(?:呢)?$"
    private static func offset(_ s:String)->Int {
        s.hasPrefix("明") ? 1:s=="后天" ? 2:0
    }
    private static func food(_ s:String)->Anchor? {
        switch s {
        case "早饭","早餐":return .breakfast
        case "中饭","午饭","午餐":return .lunch
        case "晚饭","晚餐":return .dinner
        default:return nil
        }
    }
    private static func goods(_ input:String)->[String]? {
        var text=input.butlerTrimmed
        _=text.takePhrase(#"^(?:再|顺便)?(?:买点|买些|买一下|买|加上|加个|加点|加)?\s*"#)
        _=text.takePhrase(#"(?:就好|吧|呀|啦|谢谢)$"#)
        guard text.count<=100,text.range(of:"提醒|叫我|几点|[0-9一二三四五六七八九十]点|[0-9]:|改到|明天|后天|今天|取消|确认|删除|待办|完成|日历|日程|开会|下雨|天气|早上|下午|晚上|不买|不要|不用|没有|如果|要是|为什么|怎么样|什么|哪些|还有吗|吗$|呢$|如何|[?？]",options:.regularExpression)==nil else {return nil}
        let pieces=text.replacingOccurrences(of:#"[,、，]+|以及|还有|和|跟"#,with:"、",options:.regularExpression)
            .split(separator:"、").map{String($0).butlerTrimmed}
        guard !pieces.isEmpty,pieces.allSatisfy({(1...24).contains($0.count) && !$0.contains(where:\.isNewline)}) else {return nil}
        var seen=Set<String>()
        return pieces.compactMap { s in
            let item=FlowerEvent.normalized(s)
            return seen.insert(item).inserted ? item:nil
        }
    }

    static func parse(_ raw:String,shopping:Bool=false,meal:Bool=false,approximate:Bool=false,travelling:Bool=false)->Intent? {
        guard !raw.isEmpty,raw.count<=180,!FlowerMemory.sensitive(raw) else {return nil}
        var words=ButlerLanguage.opening(raw)
        var s=words.filter{!$0.isWhitespace}
        _=s.takePhrase(#"[,。]*(?:奶绿小管家|奶绿|奶姐)$"#)
        _=s.takePhrase(#"(?:呀|啦|哦|啊|哈|吧|哟)+$"#)
        switch s {
        case "今天休息","我今天休息","今天我休息","我今天不上班","今天不上班","今天不想上班","今天请假了","今天放假","今天别提醒我上下班","今天暂停上下班提醒":return .rest
        case "中午吃什么好","中午吃啥","中午吃什么","中午吃点什么","今天中午吃什么","午饭吃什么","午饭吃什么好":return .lunch
        case "早","早呀","早安","早上好","我醒了","醒了","我起床了","起床了","新的一天":return .scene(.morning)
        case "我要出门了","我出门了","准备出门","准备出门了","我要出门","出门了","出门前看看","我要去上班了","我准备出门了","要出门了","我准备出门":return .scene(.leave)
        case "到办公室了","我到办公室了","我到公司了","到公司了","开工了","我上班了","开始工作","我要工作了","开始上班了","我到工位了":return .scene(.work)
        case "我回来了","回来了","我回来","我到家了","到家了","刚到家":return .scene(.home)
        case "下班了","我下班了","收工了","今天就到这里","今天就到这","今天先到这里","今天先这样","我收工了","今天收工了":return .scene(.finish)
        case "晚安","我去睡了","我要睡觉了","睡觉了","我准备睡了","去睡了","我睡了":return .scene(.night)
        case "剩下的明天再说","剩下的事情明天再说","剩下的明天做","全部移到明天","剩下的都推到明天","都挪到明天","剩下的都挪到明天":return .carry
        case "不用留余量","不要余量","不留余量","不用留时间","不用预留时间":return .reserve(0)
        default:break
        }
        if s.range(of:"^"+whenToLeave,options:.regularExpression) != nil {return .departure}
        if s.range(of:#"^(?:(?:今天)?(?:太忙了|忙不过来|太累了|好累了?|先到这里|就到这里|做不完了)[,。]*)?(?:把)?(?:今天)?(?:剩下|没做完|未完成|没完成)(?:的)?(?:事|事情|待办|任务)?(?:都|全部)?(?:挪到|移到|放到|推到|推迟到|留到|留给)?明天(?:再)?(?:说|做|处理|完成)?$"#,options:.regularExpression) != nil {return .carry}
        if meal,let part=food(s) {return .mealAnswer(part)}
        if approximate {
            if s.range(of:"^(?:那就|那|还要)?再?(?:晚|迟|往后挪|推迟)(?:一?点儿?|一些)$",options:.regularExpression) != nil {return .nudge(30)}
            if s.range(of:"^(?:那就|那|还要)?再?(?:早|往前挪|提前)(?:一?点儿?|一些)$",options:.regularExpression) != nil {return .nudge(-30)}
        }
        if let trip=trip(s,travelling:travelling) {
            if case .arrive(let prefix,let n,let margin)=trip {
                // Match a compact route suffix without collapsing spaces in the event title.
                var count=0
                let phrase=words.prefix { c in
                    if !c.isWhitespace {count+=1}
                    return count<=prefix.count
                }
                return .arrive(String(phrase).butlerTrimmed,n,margin)
            }
            return trip
        }
        _=words.takePhrase(#"^(?:(?:麻烦你|麻烦|请|帮我|给我|记得|别忘了|能不能|能否|替我)[,\s]*)+"#)
        let alarm="(?:提醒(?:一下)?我|叫我|喊我|通知我)"
        let when="(?:吃(?:完|过)(?:早饭|早餐|午饭|午餐|中饭|晚饭|晚餐|饭)(?:(?:之|以)?后)?|(?:早饭|早餐|午饭|午餐|中饭|晚饭|晚餐|饭)(?:之|以)?后|睡觉前|睡前|临睡前|等一会儿?|一会儿?|待会儿?|过一会儿?|过会儿?)"
        var body=words
        if let m=body.takePhrase("^(?:我)?(?:在)?("+days+")?[, ]*(?:在)?("+when+")(?:的时候)?[, ]*(?:再|记得|帮我|请)?"+alarm+"[, ]*")
            ?? body.takePhrase("^"+alarm+"[, ]*(?:在)?("+days+")?[, ]*("+when+")[, ]*") {
            let time=m[2]
            let anchor:Anchor
            if time.contains("睡") {anchor = .bed}
            else if time.contains("会") {anchor = .soon}
            else if time.contains("晚") || m[1].hasSuffix("晚") {anchor = .dinner}
            else if time.contains("早") || m[1].hasSuffix("早") {anchor = .breakfast}
            else if time.contains("中") || time.contains("午") {anchor = .lunch}
            else {anchor = .meal}
            return .fuzzy(m[1].isEmpty ? nil:offset(m[1]),anchor,body.butlerTrimmed)
        }
        guard raw.range(of:"[?？]|吗[呀啊]?[。!！]?$",options:.regularExpression)==nil else {return nil}
        if shopping {
            if let day=s.takePhrase("^(?:都|全部|日期)?(?:改到|换到|改成|挪到|放到|那就)?(今天|明天|后天)$") {return .shopDay(offset(day[1]))}
            if (words.takePhrase(#"^(?:还有|再加上|还要买|还要|再买|顺便再买|也买|加上|再加|顺便买)[, ]*"#) != nil),
               let items=goods(words) {return .append(items)}
            if let m=words.takePhrase(#"^(?:去掉|不买|不要|删掉|拿掉)(.+?)(?:了|吧)?$"#) ?? words.takePhrase(#"^(.+?)(?:不买了|不要了)$"#),let items=goods(m[1]) {return .remove(items)}
        }
        if let m=words.takePhrase(#"^(?:家里(?:的)?|冰箱里(?:的)?)?([\p{Han}A-Za-z0-9]{1,12}?)(?:也)?(?:快没了|快用完了|吃完了|喝完了|用完了)$"#),
           ["牛奶","面包","咖啡","咖啡豆","鸡蛋","大米","洗发水","牙膏","卫生纸","纸巾","洗衣液","酸奶","水果","猫粮","狗粮","盐","酱油","洗洁精"].contains(m[1]) {
            return shopping ? .append([m[1]]):.shopping(0,[m[1]])
        }
        if let m=words.takePhrase(#"^(今天|明天|后天)?[, ]*(?:请|帮我|记得|记着|别忘了|我要|我想|要|得|记一下|提醒我)?(?:去超市|去商店)?(?:买点|买些|买一下|买|购物清单|采购清单)[, :]*"#),
           (!m[1].isEmpty || !m[0].hasPrefix("买") || raw.contains("记得") || raw.contains("别忘了") || raw.contains("帮我")),
           !raw.contains("提醒我"),let list=goods(words) {return .shopping(offset(m[1]),list)}
        return nil
    }

    private static func trip(_ input:String,travelling:Bool)->Intent? {
        let modes="路上|在路上|路程|通勤|车程|坐车|开车|打车|步行|坐?地铁|坐?公交|骑车|走路|赶路"
        var s=input
        let asked=s.takePhrase("[,。]*"+whenToLeave) != nil
        if s.range(of:modes+"|余量|缓冲|留|提前.+到$",options:.regularExpression)==nil {
            if asked,s.range(of:"[0-9零一二两三四五六七八九十](?:点|时|:[0-9])",options:.regularExpression) != nil {
                return .arrive(s.butlerTrimmed,nil,nil)
            }
            return nil
        }
        let duration="("+ButlerFollowUp.span+")"
        let extra="(?:再|多|另外|还要|要|顺便|给我|帮我){0,4}(?:预留|留出|留|算上|加上|加)(?:个)?"+duration+"(?:的)?(?:余量|缓冲|缓冲时间|时间|准备时间|富余时间)?(?:就好)?$"
        var margin:Int?
        if let hit=s.takePhrase(extra) ?? s.takePhrase("提前"+duration+"到(?:达)?$"),let m=ButlerFollowUp.minutes(hit[1]) {
            if m>1440 {return .clarify("最多能往前算一天。路程和余量各要多久？")}
            if s.isEmpty {
                if travelling || input.contains("余量") || input.contains("缓冲") {return .reserve(m)}
                return nil
            }
            margin=m
            s=s.butlerTrimmed
        }
        let route="(?:我)?(?:来的)?(?:"+modes+")(?:大概|大约|差不多|一般|得|要|需要|花|用时|用|改成|改为|是|上){0,5}"
        _=s.takePhrase("[,。]*"+whenToLeave)
        if let hit=s.takePhrase(route+duration+"(?:左右|就到|能到|就够了)?$"),let n=ButlerFollowUp.minutes(hit[1]) {
            guard (1...1440).contains(n) else {return .clarify("路程要在 1 分钟到 24 小时之间。")}
            s=s.butlerTrimmed
            if s.isEmpty || ["还有","另外","对了","那","算上","其实","不对","改成"].contains(s) {return .route(n,margin)}
            if s.range(of:"提醒|叫我|[点时:]|明早|明晚|今天|明天|后天|上午|下午|早上|晚上",options:.regularExpression) != nil {return .arrive(s,n,margin)}
        }
        if asked {return .clarify("路程还不太清楚。可以说「明早十点开会，坐车四十分钟」。")}
        return nil
    }
}
