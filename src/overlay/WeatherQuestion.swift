import Foundation
import NaturalLanguage

/// Recognize a short place name on the Mac before treating “北京呢” as a
/// search. An arbitrary fragment of chat must never become a geocoding query.
private enum CityName {
    static func recognized(_ name:String)->Bool {
        guard WeatherQuestion.validCity(name) else {return false}
        let latin=name.first?.isASCII==true
        let site=latin ? name.capitalized:name
        let phrase=latin ? "The weather in \(site) today.":"我想知道\(site)的天气。"
        let tagger=NLTagger(tagSchemes:[.nameType])
        tagger.string=phrase
        var matched=false
        tagger.enumerateTags(in:phrase.startIndex..<phrase.endIndex,unit:.word,scheme:.nameType,
                             options:[.joinNames,.omitWhitespace]) { tag,range in
            if tag == .placeName && phrase[range]==site {matched=true;return false}
            return true
        }
        return matched
    }
}

struct WeatherQuestion:Identifiable {
    enum Period:String {
        case day="", morning="早上", afternoon="下午", evening="晚上"
        var hours:Range<Int> {
            switch self {
            case .day:return 0..<24
            case .morning:return 6..<12
            case .afternoon:return 12..<18
            case .evening:return 18..<24
            }
        }
    }
    enum Focus {case forecast, rain, rainTime, rainAmount, clothes, comparison}
    let id=UUID()
    var city:String?
    var day=0
    var period=Period.day
    var focus=Focus.forecast
    var hour:Int?
    var minute=0
    var needsPeriod=false
    var local=false
    var problem:String?
    var label:String {
        let time=hour.map{String(format:" %02d:%02d",$0,minute)} ?? period.rawValue
        return ["今天","明天","后天"][day]+time
    }

    static func validCity(_ name:String)->Bool {
        guard !FlowerMemory.sensitive(name) else {return false}
        return name.range(of:#"^(?:\p{Han}{2,12}|[A-Za-zÀ-ž][A-Za-zÀ-ž .'’-]{1,35})$"#,options:.regularExpression) != nil
    }

    private static let dayPattern="今天|今日|明天|明日|后天|明早|明晚|今早|今晚|现在|此刻|当前(?!位置)"
    private static let periodPattern="一大早|一早|清晨|早上|早晨|上午|中午|下午|傍晚|晚上|夜里|全天|一整天|整天|凌晨"
    private static let clockPattern=#"(?<![0-9])([0-9零〇一二两三四五六七八九十]{1,3})(?::([0-9]{1,2})|点钟?(半|一刻|三刻|[0-9零〇一二两三四五六七八九十]{1,3}分?)?)(?:左右|前后|的时候|时许)?"#
    private static let localWords:Set<String>=["本地","本机","我的城市","本市","当地","我这","这里","这边","我这里","外面","我这边","我这儿","这儿","这","我所在城市","我所在位置","我所在的城市","当前位置","附近","所在地","我附近","我的位置","我所在的地方","所在城市","我所在的地区","本地这边"]
    private static let forecast="天气(?:预报|情况|咋样|怎么样|如何|怎样|好不好|好坏)?|气温|温度|体感(?:温度)?|有多冷|有多热|冷不冷|热不热|冷|热|几度|多少度|最高温|最低温"
    private static let rain="降[雨水]概率|下雨的?概率|有没有[雨雪]|有[雨雪]|下(?:不下)?[雨雪]|淋雨|带(?:上)?(?:把|一把)?雨?伞|打伞|拿(?:把|一把)?雨?伞|带雨具"
    private static let clothes="穿(?:点)?(?:什么|啥)(?:衣服)?(?:比较好|合适|好)?|(?:带|穿|加|披)(?:件|一件|个)?(?:外套|大衣|短袖|长袖|毛衣|羽绒服|薄外套)"
    private static let heaviest="(?:几点|什么时候|哪个时段)(?:的)?雨(?:量)?最大|雨(?:量)?最大(?:是|在)?(?:几点|什么时候)"
    private static let peak="(?:几点|什么时候|啥时候|哪个时段)(?:最容易下雨|下雨概率最高|可能下雨|开始下雨|会下雨|下雨|最容易淋雨)|雨什么时候下|降水概率什么时候最高"
    private static let calendarOrOther="提醒|叫我|喊我|通知我|提示我|待办|代办|带办|日程|日历|记住|记下|记得|取消|删除|改到|标题|写一|翻译|代码|开发|原理|是什么梗|为什么|怎么做|天气预报员|聊聊|聊一下|讨论|我喜欢|我讨厌|想念|新闻|教我|^(?:下雨|下雪|带伞)了[呢呀啊吧]?$"

    private static func period(for word:String)->Period {
        switch word {
        case "一大早","一早","早上","早晨","上午","凌晨","清晨","明早","今早":return .morning
        case "中午","下午":return .afternoon
        case "傍晚","晚上","夜里","今晚","明晚":return .evening
        default:return .day
        }
    }
    private mutating func setClock(_ spoken:Int,_ m:Int,explicit:Bool) {
        guard (0...23).contains(spoken),(0...59).contains(m) else {
            problem="这个钟点我没听清。试试「明天下午三点的天气」。";return
        }
        if spoken>12 && period == .morning || spoken==12 && period == .evening {
            problem="这个时段和钟点对不上。用 24 小时制再说一次吧。";return
        }
        minute=m
        needsPeriod = !explicit && period == .day && (1...11).contains(spoken)
        let pm=period == .afternoon || period == .evening
        hour=pm && (1...11).contains(spoken) ? spoken+12:spoken
        if needsPeriod {
            let clock=m==0 ? "\(spoken) 点":String(format:"%d:%02d",spoken,m)
            let options=spoken<6 ? "凌晨还是下午":spoken==6 ? "早上还是傍晚":"上午还是晚上"
            problem="你说的 \(clock) 是\(options)？"
        }
    }
    func answering(_ input:String)->Self? {
        guard needsPeriod,let hour else {return nil}
        var answer=ButlerLanguage.opening(input)
        _=answer.takePhrase("^(?:我说的?是|我是说|查|看|就|是|要)[, ]*")
        _=answer.takePhrase("(?:的|吧|呀|啦|啊|那个|就好)+$")
        guard let part=answer.takePhrase("^(?:"+Self.periodPattern+")")?.first else {return nil}
        var copy=self
        copy.period=Self.period(for:part)
        guard copy.period != .day else {return nil}
        if !answer.isEmpty {
            guard answer.range(of:"^"+Self.clockPattern+"$",options:.regularExpression) != nil,
                  let time=Self.parse(part+answer+"的天气"),time.problem==nil,let newHour=time.hour else {return nil}
            copy.hour=newHour
            copy.minute=time.minute
            copy.needsPeriod=false
            copy.problem=nil
            return copy
        }
        copy.problem=nil
        copy.setClock(hour,minute,explicit:true)
        return copy
    }

    static func parse(_ input:String,following:Bool=false,previous:Self?=nil)->Self? {
        guard (1...100).contains(input.count),!FlowerMemory.sensitive(input) else {return nil}
        var s=ButlerLanguage.opening(input)
        func has(_ pattern:String)->Bool {s.range(of:pattern,options:.regularExpression) != nil}
        guard !has(calendarOrOther) else {return nil}
        let prior=previous ?? (following ? Self():nil)
        let cue=has("天气|气温|温度|体感|冷|热|度|温|雨|雪|伞|降水|穿|外套|大衣|毛衣|短袖|长袖")
        guard cue || prior != nil else {return nil}
        s=s.replacingOccurrences(of:#"(?i)(?<![a-z])\s+|\s+(?![a-z])"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:"明儿个?",with:"明天",options:.regularExpression)
            .replacingOccurrences(of:"今儿个?",with:"今天",options:.regularExpression)
            .replacingOccurrences(of:"明早上(?!班|学|课|车)",with:"明早",options:.regularExpression)
            .replacingOccurrences(of:"今早上(?!班|学|课|车)",with:"今早",options:.regularExpression)
        let connected=has("^(?:那|再看|再查|换成|换到|改看|改成|我是说|我说的是|不对|不是|还是查)|呢$|的话呢$")
        let switchPlace=has("^(?:那|换成|换到|改看|我是说|我说的是|还是查)|呢$")
        _=s.takePhrase(#"^(?:(?:那如果是|那换成|那|不对|我是说|我说的是|改看|换成|换到|还是查|请问一下|请问|请|你能不能|能不能|能否|能(?=帮我)|可不可以|可以|帮忙|帮我|给我|替我|我想知道|我想问一下|我想问问|我想|麻烦你|麻烦|告诉我|查(?:询)?(?:一下|一查|查|下)?|看(?:一下|一看|看|下)|再看|再查|播报一下|播报|获取|顺便|能告诉我)[,。]*)+"#)
        _=s.takePhrase(#"[,。]*(?:谢谢你|谢谢|谢啦|拜托了|可以吗|好吗|行吗)$"#)
        s=s.butlerTrimmed
        var q=Self()
        if has("大后天|昨天|上周|下周|星期|周[一二三四五六日末]|[0-9一二三四五六七八九十]+[号日]|未来|这几天|本周|小时后|最近几天") && (cue || prior != nil && has("^(?:周末|下周[一二三四五六日天]?|大后天)呢$")) {
            q.problem="现在可以查今天、明天和后天。你想看哪天？"
            return q
        }
        let comparing=s.takePhrase(#"(?:明天(?:的气温)?(?:和|跟|比)今天|今天(?:和|跟)明天)(?:的)?(?:天气|气温|温度)?(?:相比)?[,]?(?:会不会|会|是不是|哪天|哪一天|哪个|有多)?(?:更|要|还)?(?:冷|热|暖和|凉快|低|高|差几度|差多少度|怎么样)(?:些|一点|一点儿|多少|几度|多少度|吗|不|呢|呀)*$"#) != nil
        let day=s.takePhrase(dayPattern)?.first
        let part=s.takePhrase(periodPattern)?.first
        let periodWord=part ?? day ?? ""
        q.period=period(for:periodWord)
        let clock=s.takePhrase(clockPattern)
        let shortTime=day != nil || part != nil || clock != nil
        if has(dayPattern) || has(periodPattern) || has(clockPattern) {
            guard cue else {return nil}
            q.problem="这里有两个时间。可以分开问，或者说「明天比今天冷吗」。"
            return q
        }
        switch day {
        case "明天","明日","明早","明晚":q.day=1
        case "后天":q.day=2
        default:break
        }

        // Consume the question and its spoken qualifiers from right to left.
        // Keep all leftover text in a separate candidate location slot.
        _=s.takePhrase(#"(?:的话|如何|怎么样|咋样|怎样|好不好|是什么样的|是什么样|是什么|是多少|大概是多少|大不大|有多高|高不高|比较好|合适|可以吗|行不行|可以不|可以嘛|能行吗|了没|吗|(?<!什)么|呢|呀|啊|吧|嘛|呗|啦|不|哦|,)+$"#)
        var subject=true
        if comparing {q.focus = .comparison;q.day=1}
        else if prior?.focus == .rain && s.takePhrase("^(?:几点|什么时候|哪个时段)$") != nil {q.focus = .rainTime}
        else if s.takePhrase("(?:"+heaviest+")$") != nil {q.focus = .rainAmount}
        else if s.takePhrase("(?:"+peak+")$") != nil {q.focus = .rainTime}
        else if s.takePhrase("(?:"+rain+")(?:了|多少|多高|有多大|大概多少)?$") != nil {q.focus = .rain}
        else if s.takePhrase("(?:"+clothes+")$") != nil {q.focus = .clothes}
        else if s.takePhrase("(?:"+forecast+")(?:了|多少度|多少|多高|多低|预报|比较合适)?$") != nil {q.focus = .forecast}
        else {subject=false}
        if subject {
            _=s.takePhrase(#"(?:需不需要|用不用|要不要|该不该|得不得|能不能|是不是要|要不要再|应该|适不适合|是否需要|是否会|是不是会|是不是|会不会|有没有必要|还会不会|可能会|还会|正在|还在|会|是否|适合|应该要|需要|得|该|用|在|要|能|可以|有点儿|有多|大概|该穿|穿啥|还需要|是)$"#)
            s=s.butlerTrimmed
            _=s.takePhrase(#"(?:我)?(?:准备|打算|想要|得|要)?(?:出门去上班|出门上班|去公司|去上班|去上学|上班路上|下班路上|下班回家|出门|外出|出门的话|通勤|上班|下班|回家|出去|出门的时候|出门时|走路回家)(?:的话|的时候|时|以后|后|之前|前)?$"#)
            s=s.butlerTrimmed
            _=s.takePhrase(#"(?:天气(?:如何|怎么样|怎样|咋样)?|会不会下雨|会下雨吗|下不下雨|有雨吗)[,。?]*我?$"#)
        }
        s=s.butlerTrimmed
        _=s.takePhrase(#"(?:那边|这边|附近|那儿|市区|这儿)?(?:的)?$"#)
        _=s.takePhrase(#"^(?:我在|我去|在|位于|我这边是|到)(?=.{2})"#)
        s=s.butlerTrimmed
        if localWords.contains(s) || s=="我" && subject {
            q.local=true
        } else if !s.isEmpty {
            guard subject || prior != nil && switchPlace else {return nil}
            guard !has("我|你|她|他|怎么|说|感觉|喜欢|想|好像|有点|电脑|公司|地址|学校|会议|名字|手机|房间|家里|工作|项目|暖气|空调|体温|发烧|咖啡|聊聊|还是|今天|为什么|故事|时候|真的|出去|衣服|带伞|忘带|帮忙|希望|特别|总是|好热|好冷|喝|吃|身体|心情|穿搭|觉得|好看") else {return nil}
            let city=s.hasSuffix("市") && s.count>2 ? String(s.dropLast()):s
            guard CityName.recognized(city) else {
                // Do not send unresolved fragments to the geocoder.
                if subject,has("^[a-zA-Z .'-]{2,35}$|^\\p{Han}{2,8}$"),input.contains("天气") {
                    q.problem="我没认准这个地名。可以在「天气」里搜索城市，或换成完整城市名。"
                    return q
                }
                return nil
            }
            q.city=s
        }
        guard subject || prior != nil && (connected || shortTime && input.contains("？")) else {return nil}
        guard subject || shortTime || q.city != nil || q.local else {return nil}
        if let prior,!comparing {
            if !subject {q.focus=prior.focus == .comparison ? .forecast:prior.focus}
            if day==nil && (q.city==nil || connected) {q.day=prior.day}
            if part==nil && period(for:day ?? "") == .day && day != "现在" && day != "当前" &&
                (day==nil && (q.city==nil || connected) || !subject) {
                q.period=prior.period
                if clock==nil && q.focus != .rainTime && q.focus != .rainAmount {q.hour=prior.hour;q.minute=prior.minute}
            }
        }
        if let clock {
            let m:Int
            let tail=clock[2]+clock[3]
            switch tail {
            case "半":m=30
            case "一刻":m=15
            case "三刻":m=45
            case "":m=0
            default:m=ButlerTime.number(tail.replacingOccurrences(of:"分",with:"")) ?? -1
            }
            let h=ButlerTime.number(clock[1]) ?? -1
            q.setClock(h==12 && part=="凌晨" ? 0:h,m,explicit:!clock[2].isEmpty)
        }
        return q
    }
}
