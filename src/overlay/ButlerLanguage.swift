import Foundation

/// Clean up the command for a parser, leaving the user's transcript intact.
/// Never use this to rewrite a message on the way to a chat provider.
enum ButlerLanguage {
    static func opening(_ input:String)->String {
        var text=input.precomposedStringWithCompatibilityMapping.butlerTrimmed
        // A pause matters. “那个，…” is a filler, “那个提醒” is a reference.
        _=text.takePhrase(#"^(?:(?:嗯+|呃+|诶|那个|那个啥|唔|哎|欸|对了)(?:[,\s。]+|(?=奶绿|奶姐|小管家|帮我|麻烦|请问)))+"#)
        _=text.takePhrase(#"^(?:明前奶绿|奶绿小管家|小管家|奶绿|奶姐)(?:啊|呀|哎|诶)?[,\s。]*"#)
        _=text.takePhrase(#"^(?:(?:嗯+|呃+|那个|那个啥|对了)[,\s。]+)+"#)
        return text.butlerTrimmed
    }

    static func agenda(_ input:String)->String? {
        guard input.count<=60,input.range(of:"安排|日程|待办|有啥|有哪些|什么事|要做什么|要干嘛|做什么|有会|会议|有事|要做的|忙不忙|开会",options:.regularExpression) != nil else {return nil}
        var text=opening(input).filter{!$0.isWhitespace}
        stripQueryWords(&text)
        if text.range(of:#"^(?:我的)?待办(?:事项)?(?:还有什么|还有哪些|有啥)(?:没做完|没做|没完成|未完成)的?$|^(?:我)?(?:今天)?(?:还)?有(?:什么|哪些|啥)(?:没做完|没做|没完成|未完成)的?待办(?:事项)?$"#,options:.regularExpression) != nil {
            return "待办清单"
        }
        if text.range(of:#"^(?:我|我的)?(?:还|都|还有)?(?:有哪些|有啥|有什么|有多少|哪些)(?:没做完的|没完成的|未完成的)?待办(?:事项)?(?:还没做完|还没完成)?$|^(?:我的)?待办(?:事项)?(?:还有哪些|有哪些|有啥|有什么|清单|列表)$"#,options:.regularExpression) != nil {
            return "待办清单"
        }
        guard let part=text.takePhrase(#"^(?:我)?(今天|今日|今儿个?|明天|明日|明儿个?|后天|大后天|(?:下下?|本|这)?(?:周|星期|礼拜)[一二三四五六日天])(?:的|我)?[,]?"#) else {return nil}
        if isQuestion(input),text.range(of:"^(?:还|都)?(?:有(?:没有|什么|哪些)?(?:会|会议|事|任务)|有什么要做的|忙不忙|要不要开会|要开会)$",options:.regularExpression) != nil {
            return part[1]+"有什么安排"
        }
        guard text.range(of:#"^(?:都|还|都还|一共)?(?:有(?:什么|哪些|啥|没有(?:什么)?)(?:要做的)?(?:安排|日程|事|事情|任务|要做的事)|安排了(?:什么|啥|哪些事)|要做什么|要干嘛|日程|安排)$"#,options:.regularExpression) != nil else {return nil}
        return part[1]+"有什么安排"
    }

    private static func stripQueryWords(_ text:inout String) {
        _=text.takePhrase(#"^(?:(?:请问|麻烦你|麻烦|请|能不能|可以|给我|帮我|让我|我想知道|我想|查一下|查查|看一下|看看|看下|告诉我)[,]*)+"#)
        _=text.takePhrase(#"(?:呀|啊|呢|吧|吗|(?<!什)么|嘛|呗|好不好|可以吗|行吗)+$"#)
    }
    private static func isQuestion(_ input:String)->Bool {
        input.range(of:"有没有|什么|哪些|有啥|要不要|是不是|忙不忙|请问|查查|查看|查一下|帮我查|看看|看下|看一下|我想知道|告诉我|[吗呢嘛么?？]",options:.regularExpression) != nil
    }

    // Recognize a question before the generic “clock + title” rule treats
    // “明天下午三点有会吗” as a new event named “有会吗”.
    static func agendaWindow(_ input:String)->String? {
        guard input.count<=64,isQuestion(input),input.range(of:"有会|开会|会议|安排|日程|有事|忙不忙|有没有事|有空|有时间|有什么事",options:.regularExpression) != nil else {return nil}
        var s=opening(input).filter{!$0.isWhitespace}
        stripQueryWords(&s)
        _=s.takePhrase("^我")
        guard s.takePhrase(#"[,]?(?:我)?(?:都|还|都还)?(?:有(?:没有|什么|哪些|啥)?(?:会|会议|安排|日程|事|事情|时间|空)|忙不忙|是(?:不是)?有会|要不要开会|要开会)$"#) != nil else {return nil}
        if s=="接下来" || s=="今天接下来" {return "接下来"}
        let day="(?:今天|明天|后天|大后天|(?:下下?|本|这)?(?:周|星期|礼拜)[一二三四五六日天])?"
        let period="(?:早上|上午|凌晨|中午|下午|傍晚|晚上|夜里|早晨|清晨)"
        let clock="(?:[0-9一二两三四五六七八九十零〇]{1,3}(?::[0-9]{2}|点钟?(?:半|一刻|三刻|[0-9一二两三四五六七八九十零〇]{1,3}分?)?)(?:左右)?)"
        guard s.range(of:"^(?:(?:"+day+period+"|明早|明晚|今早|今晚)"+clock+"?|"+day+clock+")$",options:.regularExpression) != nil else {return nil}
        return s
    }

    static func weatherCondition(_ input:String)->Bool {
        let s=input.filter{!$0.isWhitespace}
        guard !s.contains("不管"),!s.contains("无论"),
              s.range(of:"提醒|叫我|通知我|喊我",options:.regularExpression) != nil else {return false}
        let weather="(?:下雨|下雪|有雨|有雪|降雨|降雪|降温|刮风|雷雨)"
        return s.range(of:"(?:如果|要是|假如|一旦|只要|一会儿要是).{0,12}"+weather+".*(?:提醒|叫我|通知我|喊我)|"+weather+"(?:的话|的时候|时|了|就|才)[,，。]*(?:再|才|就|记得|请|帮我)*(?:提醒|叫我|通知我|喊我)",options:.regularExpression) != nil
    }

    static func schedule(_ input:String)->String {
        if let canonical=agenda(input) {return canonical}
        var s=opening(input)
        guard s.range(of:"提醒|叫我|待办|代办|带办|闹钟|记个|记一下|记下|记一条|设个|通知我|喊我|提示我",options:.regularExpression) != nil else {return s}
        guard s.range(of:"^(?:把|将)?(?:标题|名字)|^(?:删除|取消|完成|跳过|改名)",options:.regularExpression)==nil else {return s}
        _=s.takePhrase(#"^(?:(?:麻烦(?:你)?|能不能|可不可以|能否|请你|请|可以|别忘了|不要忘了|记得|记着|顺便|帮我|替我|给我)[,，\s。]*)+"#)
        _=s.takePhrase(#"[,，。\s]+(?:谢谢(?:你|啦|啊|哦)?|拜托啦|可以吗|行吗|好不好|麻烦了)$"#)
        s=s.replacingOccurrences(of:#"(?:记得|记着|帮我|请你|麻烦你|麻烦)(?=提醒(?:一下)?(?:我|[,。]|$))"#,with:"",options:.regularExpression)
        s=s.replacingOccurrences(of:#"^(?:加个|加条|加一条|添加一个|记一个|记个|记一条|记一下|新建一个)(?:待办|代办|带办)(?:事项)?[,\s:]*"#,with:"待办 ",options:.regularExpression)
        s=s.replacingOccurrences(of:#"^(?:帮我)?(?:记一下|记下|记一条)[,。\s]+(?=今|明|后天|大后天|周|下周|星期|待办|提醒|每天)"#,with:"",options:.regularExpression)
        s=s.replacingOccurrences(of:#"^(?:设个|定个|设一条|设一个|设置一个|设置一条)(?=.+提醒)"#,with:"",options:.regularExpression)
        s=s.replacingOccurrences(of:#"的提醒(?:事项)?[,。\s]+(?=.)"#,with:"提醒我 ",options:.regularExpression)
        s=s.replacingOccurrences(of:#"^(通知我|喊我|提示我)|(?<=[点时分半刻0-9])(通知我|喊我|提示我)"#,with:"提醒我",options:.regularExpression)
        return correctedClock(s)
    }

    // “明早九点提醒我取花，哦不，九点半” has a single explicit correction.
    // Two independent times or titles are left to the usual ambiguity checks.
    private static func correctedClock(_ value:String)->String {
        guard value.contains("提醒我") || value.contains("叫我"),
              value.range(of:"不对|哦不|啊不|说错了|还是改成|口误",options:.regularExpression) != nil else {return value}
        let n="[0-9零〇一二两三四五六七八九十]{1,3}"
        let clock=n+"(?::[0-9]{2}|点钟?(?:半|一刻|三刻|"+n+"分?)?)"
        let part="(?:早上|上午|凌晨|中午|下午|傍晚|晚上)"
        let change="[,。\\s]*(?:不对|哦不|啊不|说错了|还是改成|口误)[,。\\s]*(?:应该是|是|改成|改到|还是)?"
        var head=value
        guard let tail=head.takePhrase(change+"("+part+"?)("+clock+")(?:吧|好了|就好)?(?=$|[,。\\s]*(?:提醒我|叫我))"),
              let re=try? NSRegularExpression(pattern:clock) else {return value}
        let hits=re.matches(in:head,range:NSRange(head.startIndex...,in:head))
        guard hits.count==1,let hit=hits.first,let span=Range(hit.range,in:head),
              head[..<span.lowerBound].range(of:"提醒我|叫我",options:.regularExpression)==nil ||
              head[..<span.lowerBound].hasSuffix("提醒我") else {return value}
        var prefix=String(head[..<span.lowerBound])
        if !tail[1].isEmpty {
            _=prefix.takePhrase(part+"$")
            prefix=prefix.replacingOccurrences(of:"(今|明)[早晚]$",with:"$1天",options:.regularExpression)
        }
        head=prefix+tail[1]+tail[2]+String(head[span.upperBound...])
        return head
    }
}
