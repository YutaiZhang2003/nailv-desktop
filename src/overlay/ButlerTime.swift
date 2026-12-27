import Foundation

// All grammar is evaluated against the Mac's current civil calendar. Matches
// are removed one at a time so the remainder can be used as the title.
extension String {
    mutating func takePhrase(_ pattern:String, replacingWith replacement:String = "") -> [String]? {
        guard let re = try? NSRegularExpression(pattern:pattern),
              let hit = re.firstMatch(in:self,range:NSRange(startIndex...,in:self)),
              let range = Range(hit.range,in:self) else { return nil }
        let parts = (0..<hit.numberOfRanges).map { i -> String in
            guard let r = Range(hit.range(at:i),in:self) else { return "" }
            return String(self[r])
        }
        replaceSubrange(range,with:replacement)
        return parts
    }
    var butlerTrimmed:String {
        trimmingCharacters(in:CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:"，,。!！?？：:～~、")))
    }
    // Only space a new reminder's leading Chinese phrase from English prose.
    // Leave single words, identifiers and existing titles used for lookups alone.
    var butlerEventTitle:String {
        butlerTrimmed.replacingOccurrences(of:#"^(\p{Han}+)(?=[a-z]{2,}\s+[a-zA-Z])"#,
                                           with:"$1 ",options:.regularExpression)
    }
}

struct ButlerQuestion: Error {
    let message:String
    init(_ message:String) { self.message = message }
}

struct ButlerTime {
    var day:GardenDay?
    var hour:Int?
    var minute = 0
    var period = ""
    var lead = 0
    var hasTime:Bool { hour != nil || !period.isEmpty }
    private static let digit = "[0-9零〇一二两三四五六七八九十]"
    static func number(_ text:String) -> Int? {
        if let n = Int(text) { return n }
        guard !text.isEmpty else { return nil }
        let chars = Array(text.replacingOccurrences(of:"两",with:"二").replacingOccurrences(of:"〇",with:"零"))
        func value(_ c:Character) -> Int? { Array("零一二三四五六七八九").firstIndex(of:c) }
        if let i = chars.firstIndex(of:"十") {
            guard i <= 1, chars.count-i <= 2 else { return nil }
            let a = i == 0 ? 1 : value(chars[0])
            let b = chars.count == i+1 ? 0 : value(chars[i+1])
            guard let a, let b else { return nil }
            return a*10+b
        }
        var n = 0
        for c in chars {
            guard let d = value(c), n < 10000 else { return nil }
            n = n*10+d
        }
        return n
    }

    private static func date(_ s:inout String, now:Date, cal:Calendar) throws -> GardenDay? {
        let digits = digit
        func shifted(_ offset:Int) -> GardenDay {
            GardenDay(cal.date(byAdding:.day,value:offset,to:now)!,in:cal)
        }
        let today = GardenDay(now,in:cal)
        let pattern = #"(?:([0-9]{4})[-年/])?(\#(digits){1,3})[月/-](\#(digits){1,3})[日号]?"#
        if let m = s.takePhrase(pattern) {
            guard let month = number(m[2]), let day = number(m[3]), (1...12).contains(month), (1...31).contains(day) else {
                throw ButlerQuestion("这个日期不太对，请再告诉我几月几日。")
            }
            let nextYear = (month,day) < (today.month,today.day)
            let year = Int(m[1]) ?? today.year + (nextYear ? 1:0)
            guard let date = cal.date(from:DateComponents(year:year,month:month,day:day,hour:12)) else {
                throw ButlerQuestion("我没认出这个日期，请换一个。")
            }
            let result = GardenDay(date,in:cal)
            guard result.day == day && result.month == month && result.year == year else {
                throw ButlerQuestion("日历里没有这一天。请检查月份和日期。")
            }
            return result
        }
        if let m = s.takePhrase("大后天|后天|明天|明日|今天|今日|今晚|明晚|明早|今早|今儿个?|明儿个?") {
            switch m[0] {
            case "大后天":return shifted(3)
            case "后天":return shifted(2)
            case "明晚","今晚","明早","今早":
                s = (m[0].hasSuffix("晚") ? "晚上":"早上") + s
                return shifted(m[0].hasPrefix("明") ? 1:0)
            default:return shifted(m[0].hasPrefix("明") ? 1:0)
            }
        }
        if let m = s.takePhrase("(下下|下|这|本)?(?:周|星期|礼拜)([一二三四五六日天1-7])") {
            let nowIndex = (cal.component(.weekday,from:now)+5)%7
            let target = (number(m[2]) ?? 7)-1
            let delta = target-nowIndex
            let offset = m[1] == "下下" ? 14 : m[1] == "下" ? 7 : (m[1].isEmpty && delta < 0 ? 7 : 0)
            return shifted(offset+delta)
        }
        return nil
    }

    mutating func read(_ text:inout String, now:Date, cal:Calendar) throws {
        let digits = Self.digit
        // Keep the second verb out of the title in "提醒我取花，提前十分钟叫我".
        if let early = text.takePhrase(#"(?:提前|提早)\s*(\#(digits){1,4}\s+(?:分钟|小时)|\#(ButlerFollowUp.span))\s*(?:(?:提醒(?:一下)?(?:我)?|叫我|通知我)(?:吧|哦)?)?"#) {
            guard let n=ButlerFollowUp.minutes(early[1].filter{!$0.isWhitespace}),n>=0,FlowerEvent.choices.contains(n) else {
                throw ButlerQuestion("可以提前 5、10、15、30 分钟，或 1、2、24 小时提醒。")
            }
            lead = n
        }
        text = text.replacingOccurrences(of:"一个半小时",with:"90分钟")
                   .replacingOccurrences(of:"1个半小时",with:"90分钟")
                   .replacingOccurrences(of:"一小时半",with:"90分钟")
                   .replacingOccurrences(of:"两个半小时",with:"150分钟")
        if let span = text.takePhrase(#"(半|\#(digits){1,4})\s*(?:个)?(小时|分钟|分|天)(半)?(?:以|之)?后"#) {
            let amount = Self.number(span[1])
            guard span[1] == "半" ? span[2] == "小时" : (amount ?? 0) > 0 else {
                throw ButlerQuestion("请告诉我多久以后，比如「半小时后」。")
            }
            if span[2] == "天", let n = amount, let date = cal.date(byAdding:.day,value:n,to:now) {
                day = GardenDay(date,in:cal)
            } else {
                let minutes = (amount ?? 0)*(span[2] == "小时" ? 60 : 1) + (span[1] == "半" || span[3] == "半" ? 30:0)
                let target = Date(timeIntervalSince1970:ceil(now.timeIntervalSince1970/60 + Double(minutes))*60)
                day = GardenDay(target,in:cal)
                hour = cal.component(.hour,from:target)
                minute = cal.component(.minute,from:target)
                period = "24"
            }
        }
        if let d = try Self.date(&text,now:now,cal:cal) { day = d }
        let part = text.takePhrase("凌晨|早上|上午|中午|下午|晚上|傍晚|夜里|早晨|清晨|晚间")?.first
        // Consume spoken qualifiers at the clock, never by searching the title.
        // A redundant unit after HH:mm needs a boundary or qualifier (点外卖, 分发资料).
        let about = #"(?:大约|大概|差不多|约莫|(?<!\p{L})约)(?:在)?\s*"#
        let boundary = #"(?=$|[\s,，。!！?？、：:~～])"#
        // With a gap before 左右/前后, require a word boundary after it as well.
        let around = #"(?:\s+(?:左右|前后)\#(boundary)|左右(?!手|眼|脚|脑|键|侧|声道|对称|布局)|前后(?!台|端|顺序|对比))"#
        let unit = #"(?:点钟?|分)(?=\#(boundary)|\#(around))"#
        let digital = #":\s*([0-9]{1,3})(?:\s*\#(unit))?"#
        // A number immediately attached to a product name (3D, 4K) starts the title.
        let spoken = #"(?:点钟?|时)(?:\s*(半|一刻|三刻|\#(digits){1,3}\s*分|[0-9]{1,3}(?![0-9A-Za-z])|[一二三四五]?十[一二三四五六七八九]?|零[一二三四五六七八九]))?"#
        let clock = #"(?:\#(about))?(\#(digits){1,3})\s*(?:\#(digital)|\#(spoken))\#(around)?"#
        if let match = text.takePhrase(clock) {
            let tail = match[2].isEmpty ? match[3] : match[2]
            let m:Int
            switch tail {
            case "半":m=30
            case "一刻":m=15
            case "三刻":m=45
            case "":m=0
            default:m=Self.number(tail.filter{!$0.isWhitespace && $0 != "分"}) ?? -1
            }
            guard let h = Self.number(match[1]), (0...23).contains(h), (0...59).contains(m) else {
                throw ButlerQuestion("这个时间不太对，请用 24 小时制再说一次，比如「明天 18:00 提醒我下班」。")
            }
            // A bare answer to "明天早上有会" inherits the stated part of day.
            let inherited = hour == nil && period != "24" ? period : ""
            hour = h
            minute = m
            period = part ?? (match[2].isEmpty ? inherited : "24")
        } else if let part { period = part }
        var check = text
        let secondDate = try Self.date(&check,now:now,cal:cal)
        if check.takePhrase(clock) != nil || secondDate != nil {
            throw ButlerQuestion("我看到了几个时间，请每次只安排一件事。")
        }
        text = text.butlerTrimmed
    }

    func clockHour() throws -> Int {
        guard var h = hour else { throw ButlerQuestion(day == nil ? "什么时候提醒你？比如「明天下午三点」。":"几点提醒你呢？可以直接说「下午三点」。") }
        switch period {
        case "下午","晚上","傍晚","夜里","晚间":
            if h < 12 { h += 12 }
            else if h == 12 && period != "下午" { throw ButlerQuestion("午夜跨天了，请直接说日期和 00:00。") }
        case "中午":if (1...4).contains(h) { h += 12 }
        case "凌晨","早上","上午","早晨","清晨":
            if h > 12 { throw ButlerQuestion("上午和钟点对不上，请改用 24 小时制。") }
            if h == 12 && period == "凌晨" { h = 0 }
        case "" where (1...11).contains(h):
            throw ButlerQuestion("你说的是上午还是下午？也可以直接告诉我 24 小时制的时间。")
        default:break
        }
        return h
    }
    func resolveStart(now:Date, cal:Calendar) throws -> Date {
        let h=try clockHour()
        let d = day ?? GardenDay(now,in:cal)
        let parts = DateComponents(year:d.year,month:d.month,day:d.day,hour:h,minute:minute,second:0)
        guard let result = cal.date(from:parts), cal.date(result,matchesComponents:parts) else {
            throw ButlerQuestion("这一天没有这个本地时间，请换个时间。")
        }
        return result
    }

    func resolve(now:Date, cal:Calendar) throws -> Date {
        let result=try resolveStart(now:now,cal:cal)
        guard result > now else { throw ButlerQuestion("这个时间已经过啦，换个日期或时间吧。") }
        guard result.addingTimeInterval(-60*Double(lead)) > now else {
            throw ButlerQuestion("提前提醒的时间已经过了。可以说「改成准时提醒」。")
        }
        return result
    }
}

// Parse repeat phrases before the single-date grammar can consume 周三 or 月末.
struct ButlerRepeat {
    let kind:FlowerRepeat.Kind
    var weekdays:[Int]=[]
    var monthDay:Int?
    static func read(_ text:inout String)throws->Self? {
        var rule:Self?
        let digit="[0-9零〇一二两三四五六七八九十]"
        if text.takePhrase("(?:每个?|每周)?(?:工作日|周一(?:到|至)周?五)") != nil {
            rule=Self(kind:.work)
        } else if text.takePhrase("每(?:个)?周末") != nil {
            rule=Self(kind:.weekend)
        } else if text.takePhrase("每(?:个)?月(?:的)?(?:最后一天|末|底)") != nil {
            rule=Self(kind:.monthEnd)
        } else if let m=text.takePhrase(#"每(?:个)?月(?:的)?\s*(\#(digit){1,3})\s*[号日]"#) {
            guard let day=ButlerTime.number(m[1]), (1...31).contains(day) else {
                throw ButlerQuestion("每月几号呢？可以选 1 至 31 号，或说「每月最后一天」。")
            }
            rule=Self(kind:.monthly,monthDay:day)
        } else if let m=text.takePhrase(#"每(?:个)?(?:周|星期|礼拜)\s*([一二三四五六日天1-7](?:\s*(?:、|,|和|及|与)?\s*(?:周|星期|礼拜)?[一二三四五六日天1-7](?![0-9]?\s*[点时:]))*)"#) {
            let days=m[1].compactMap { $0=="日" || $0=="天" ? 7:ButlerTime.number(String($0)) }
            rule=Self(kind:.weekly,weekdays:Array(Set(days)).sorted())
        } else if text.takePhrase("(?:每)?隔(?:一|1)?天|每(?:两|二|2)天") != nil {
            rule=Self(kind:.alternate)
        } else if let m=text.takePhrase("每天|每日|每晚|每早") {
            if m[0]=="每晚" {text="晚上"+text}
            if m[0]=="每早" {text="早上"+text}
            rule=Self(kind:.daily)
        }
        if text.range(of:"每(?:天|日|周|星期|月|年|晚|早|隔|个|[一二三四五六七八九十两0-9])|重复提醒|隔天",options:.regularExpression) != nil {
            throw ButlerQuestion("请指定一种重复规则，比如「每周三下午两点」「每月 5 号上午九点」或「隔天 18:00」。")
        }
        if rule != nil {
            text=text.replacingOccurrences(of:"从明天开始",with:"明天").replacingOccurrences(of:"从明天起",with:"明天")
                .replacingOccurrences(of:"明天起",with:"明天").replacingOccurrences(of:"从今天开始",with:"今天")
                .replacingOccurrences(of:"从今天起",with:"今天")
            if text.range(of:"(?:至|截至|截止|直到|为止|共[0-9一二三四五六七八九十]+次|[到至]周)",options:.regularExpression) != nil {
                throw ButlerQuestion("请在花店日历的「重复」里选择结束日期或星期。")
            }
        }
        return rule
    }

    func event(_ time:ButlerTime,title:String,now:Date,cal:Calendar)throws->FlowerEvent {
        let hour=try time.clockHour()
        let lower=now.addingTimeInterval(Double(max(time.lead,0))*60+1)
        var day=(time.day?.date(in:cal) ?? now)
        if let explicit=time.day, explicit<GardenDay(now,in:cal) {
            throw ButlerQuestion("重复日程从哪一天开始？请选择今天或将来的一天。")
        }
        if let monthDay {
            for _ in 0..<64 {
                if cal.component(.day,from:day)==monthDay {break}
                day=cal.date(byAdding:.day,value:1,to:day)!
            }
        }
        var rule=FlowerRepeat(kind,start:day,weekdays:weekdays,cal:cal)
        rule.hour=hour;rule.minute=time.minute
        if kind == .alternate && time.day == nil, let today=rule.on(day,cal:cal),today<lower {
            rule.anchor=GardenDay(cal.date(byAdding:.day,value:1,to:day)!,in:cal)
        }
        guard let first=rule.first(onOrAfter:lower,cal:cal) else {throw ButlerQuestion("暂时找不到下次提醒的日期。")}
        rule.anchor=GardenDay(first,in:cal)
        var event=FlowerEvent(title:title,start:first,lead:time.lead)
        event.recurrence=rule
        return event
    }
}
