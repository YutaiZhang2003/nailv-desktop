import Foundation

// Only an entire correction can attach to an existing event. "半小时后提醒我喝水"
// is a new reminder relative to now. "再晚半小时" moves the active event.
struct ButlerFollowUp {
    enum Change {
        case clock(String), shift(Int), title(String), alert(Int), askAlert, askOffset(Int), askOrigin(Int), fromNow(Int), clarify(String)
    }
    let target:String?
    let change:Change
    var additionalAlert:Int?

    // The AI tab may be selected while a local confirmation card is visible.
    // Route clear scheduling language locally, never a casual "好" in AI chat.
    static func isLocalRequest(_ input:String,pending:Bool)->Bool {
        guard !input.isEmpty,input.count<=180 else {return false}
        if ButlerLanguage.agenda(input) != nil || ButlerLanguage.agendaWindow(input) != nil || ButlerLanguage.weatherCondition(input) {return true}
        let s=ButlerLanguage.schedule(input).filter{!$0.isWhitespace}
        if s.range(of:#"(?:[0-9零〇一二两三四五六七八九十](?:点|时|:[0-9]{2})).*(?:开会|有个会|有一个会|有会|到公司|见客户|出发|赶车|去机场|坐飞机)$"#,options:.regularExpression) != nil {return true}
        if pending && (intervalAnswer(s) != nil || fromNow.contains(s) || fromEvent.contains(s)) {return true}
        if pending && ["确认","取消","不想去了","不去了","不保存","放弃","上午","下午","晚上","早上","中午"].contains(s) {return true}
        if parse(input,allowBareTime:pending) != nil {return true}
        return s.range(of:#"^(?:奶绿小管家|奶绿|奶姐)?[,]?(?:请|可以|麻烦|帮我|给我|能不能|我想|添加|新增|加个|记个|设个)*(?:提醒我|提醒一下我|叫我|待办|查待办|删除日程|取消日程|完成待办)|(?:明[早天晚]|今[天晚]|后天|每周|每月|每天|隔天|星期|周[一二三四五六日]|[0-9零一两二三四五六七八九十]+[点时:]|小时后|分钟后).*(?:提醒我|提醒一下我|叫我)"#,options:.regularExpression) != nil
    }

    private static let digits="[零〇一二两三四五六七八九十0-9]{1,4}"
    static let span="(?:半个?小时|一刻钟|三刻钟|"+digits+"(?:个?半?小时(?:半|(?:"+digits+"分(?:钟)?)?)?|分钟?|天))"
    static let fromNow:Set<String>=["从现在算","从现在","现在","按现在算","现在开始","从现在开始","现在算"]
    static let fromEvent:Set<String>=["原定时间","从原定时间算","从原来算","原来的时间","从原来的时间算","原来","按原定时间算","原定时间算"]
    static func intervalAnswer(_ input:String)->Int? {
        var text=input.filter{!$0.isWhitespace}
        _=text.takePhrase("^(?:那就|就|那),?")
        _=text.takePhrase("(?:就好|就行|吧|呀)$")
        return minutes(text)
    }
    private static let earlier="提前|早|提早|前移|前挪|调早|往前(?:移|挪|调|推)?|向前(?:移|挪|调|推)?"
    private static let later="推迟|推后|延后|顺延|推晚|晚|推延|后移|后挪|调晚|延迟|迟|往后(?:移|挪|调|推)?|向后(?:移|挪|调|推)?"
    private static let clockWords="(?:上|下)午|早上|早晨|中午|晚间|晚上|傍晚|凌晨|明早|明晚|今早|今晚|今[天日]|明[天日]|大?后天|(?:下下?|本|这)?(?:周|星期|礼拜)|"+digits+"(?:点|时|:|年|月|/|-)"
    static func minutes(_ raw:String)->Int? {
        switch raw {
        case "半小时","半个小时":return 30
        case "一刻钟":return 15
        case "三刻钟":return 45
        default:break
        }
        var s=raw
        guard let first=s.takePhrase("^("+digits+")"),let n=ButlerTime.number(first[1]),n<=1440 else {return nil}
        if s=="分钟" || s=="分" {return n}
        if s=="天" {return n*1440}
        if s=="个半小时" || s=="半小时" || s=="小时半" {return n*60+30}
        if s.takePhrase("^个?小时") != nil {
            if s.isEmpty {return n*60}
            if let tail=s.takePhrase("^("+digits+")分钟?$"),let m=ButlerTime.number(tail[1]),m<60 {return 60*n+m}
        }
        return nil
    }

    static func parse(_ input:String,allowBareTime:Bool=false,now:Date=Date())->Self? {
        guard input.count<=180 else {return nil}
        var s=ButlerLanguage.opening(input)
        _=s.takePhrase(#"^(?:要不然|要不|不然|能不能|能否|可不可以|可以不可以|请问)[,\s]*"#)
        let correction=s.takePhrase(#"^(?:不是这个|不对|说错了|等等|等一下|算了|还是|那就|那(?!个|条|件))[,\s]*"#) != nil
        _=s.takePhrase(#"^(?:(?:麻烦你|麻烦|请|顺便|帮我|给我|能不能|可以|就)[,\s]*)+"#)
        let referred=s.takePhrase(#"^(?:把|将)?(?:(?:(?:刚才|刚刚|刚|之前|上面)(?:记下|记|加|存|保存|添加)?的?)?(?:这|那|上)(?:一)?(?:条|个|件)(?:日程|提醒|事)?|它|刚才的日程|刚才的提醒)[,\s]*"#) != nil
        s=s.replacingOccurrences(of:#"^不是[^,]{1,18},\s*(?:而)?是"#,with:"改成",options:.regularExpression)
        if s.takePhrase(#"^(?:把)?(?:标题|名字)(?:改成|改为|改到|换成|是)[ ,:]*"#) != nil {
            return Self(target:nil,change:.title(s.butlerTrimmed))
        }
        let namedPrefix="^(?:把|将)(?:日程|提醒)?[ ]*(.+?)(?:的时间)?[ ]*(?=("+earlier+"|"+later+")(?:了)?[ ]*"+span+")"
        var target:String?
        if s.range(of:"^(?:把)?提醒(?:我)?(?:时间)?(?:改成|改为|改到)?(?:提前|提早|早)",options:.regularExpression)==nil,
           let m=s.takePhrase(namedPrefix) {
            target=m[1].butlerTrimmed.trimmingCharacters(in:CharacterSet(charactersIn:"「」“”"))
        }
        s=s.filter{!$0.isWhitespace}
        _=s.takePhrase("(?:就好|就行|好不好|可以吗|行吗|吧|呀|啦|哦|呢|可以嘛|呗|吗|嘛)+$")
        s=s.replacingOccurrences(of:"^((?:再|顺便)?(?:"+earlier+"|"+later+"))个(?="+span+")",with:"$1",options:.regularExpression)
        _=s.takePhrase("^(?:把)?(?:时间|日期)(?=改|换|挪|调|推|提|延)")
        let moving=s.takePhrase("^(?:改到|改成|改为|改在|换成|换到|调整到|挪到|移到|推迟到|提前到|延后到|改一下|改下|定在|定到|放到|挪去|还是)[,:]*") != nil
        _=s.takePhrase("^(?:改成|改到|再|比原来|比刚才|帮我|给我|顺便)[,]*")
        let wake="(?:提醒(?:一下)?(?:我)?|叫我|喊我|通知我|叫醒我)"
        let leadCue="(?:提前|提早|早)"
        let leadPattern="^(?:"+leadCue+"("+span+")"+wake+"|(?:把)?"+wake+"(?:时间)?(?:改成|改为|改到)?"+leadCue+"("+span+"))$"
        func parseAlert(_ clause:String)->Change? {
            var part=clause
            _=part.takePhrase("^(?:再|顺便|记得|然后|并且|并|帮我|给我|也|要)[,]*")
            if part.range(of:"^(?:(?:(?:不用|不要|别|不)提前了?|取消提前提醒)[,]?)?(?:准时|到点|按时)(?:"+wake+")?$|^(?:(?:不用|不要|别|不)提前了?|取消提前提醒)$",options:.regularExpression) != nil {
                return .alert(0)
            }
            guard let hit=part.takePhrase(leadPattern) else {return nil}
            guard let n=minutes(hit[1]+hit[2]),n>0,FlowerEvent.choices.contains(n) else {
                return .askAlert
            }
            return .alert(n)
        }
        if let lead=parseAlert(s) {return Self(target:target,change:lead)}
        var alert:Int?
        if let index=s.lastIndex(of:","),let hint=parseAlert(String(s[s.index(after:index)...])) {
            if case .alert(let n)=hint {alert=n} else {return Self(target:target,change:hint)}
            s=String(s[..<index])
        }
        let relative="^("+earlier+"|"+later+")(?:了)?("+span+")$"
        if let m=s.takePhrase(relative) {
            guard let n=minutes(m[2]),n>0,n<=31*1440 else {
                return Self(target:target,change:.clarify("要挪多久呢？可以说「晚半小时」，或者直接给我日期和时间。"))
            }
            let sign=m[1].range(of:"^("+earlier+")$",options:.regularExpression)==nil ? 1:-1
            return Self(target:target,change:.shift(n*sign),additionalAlert:alert)
        }
        guard target==nil else {return Self(target:target,change:.clarify("想把它改到什么时候？请给我一个时间。"))}
        if s != "早",s != "晚",let m=s.takePhrase("^("+earlier+"|"+later+")(?:一?点儿?|一些|一?会儿?)?$") {
            let sign=m[1].range(of:"^("+earlier+")$",options:.regularExpression)==nil ? 1:-1
            return Self(target:nil,change:.askOffset(sign))
        }
        if moving || allowBareTime,let targetSpan=s.takePhrase("^("+span+")(?:之|以)?后$"),let n=minutes(targetSpan[1]),(1...44640).contains(n) {
            return Self(target:nil,change:.askOrigin(n))
        }
        if (moving || allowBareTime || correction || referred) && s.range(of:"^(?:"+clockWords+")",options:.regularExpression) != nil {
            // A fresh command with a title must go through the normal grammar.
            if !moving {
                if s.range(of:"提醒|叫我|待办|日程|闹钟|分钟后|小时后",options:.regularExpression) != nil {return nil}
                // “那明天吃什么” changes the subject. Only treat a whole
                // spoken time as an implicit correction.
                var rest=s,clock=ButlerTime()
                if (try? clock.read(&rest,now:now,cal:FlowerCalendar.calendar)) != nil && !rest.isEmpty {return nil}
            }
            return Self(target:nil,change:.clock(s),additionalAlert:alert)
        }
        if moving && (s.isEmpty || s.range(of:"^(?:等会|稍后|一会|晚点|早一点|晚一点|过会|有空)",options:.regularExpression) != nil) {
            return Self(target:nil,change:.clarify("给我一个具体时间吧，比如「改到明早九点半」。"))
        }
        return nil
    }
}

extension ButlerTime {
    init(event:FlowerEvent,cal:Calendar) {
        self.init()
        assign(event.start,cal:cal)
        lead=event.lead
    }
    mutating func assign(_ date:Date,cal:Calendar) {
        day=GardenDay(date,in:cal)
        hour=cal.component(.hour,from:date)
        minute=cal.component(.minute,from:date)
        period="24"
    }

    mutating func adjust(_ change:ButlerFollowUp,now:Date,cal:Calendar) throws {
        switch change.change {
        case .alert(let minutes):lead=minutes
        case .clock(var text):
            let original=try? clockHour()
            try read(&text,now:now,cal:cal)
            guard text.isEmpty else {throw ButlerQuestion("这个时间我没听明白。可以说「改到明天 15:30」。")}
            // A spoken 4 after 15:00 retains the afternoon. An explicit time
            // in 24-hour notation, or a new part of day, takes precedence.
            if let old=original,let h=hour,(1...11).contains(h),period.isEmpty {
                let candidate=h+(old>=12 ? 12:0)
                if abs(old-candidate)<6 {hour=candidate;period="24"}
            }
        case .shift(let minutes):
            guard let start=try? resolveStart(now:now,cal:cal) else {
                throw ButlerQuestion("先告诉我原来是几点吧，我才知道从哪儿开始挪。")
            }
            let unit:Calendar.Component = minutes%1440==0 ? .day:.minute
            guard let next=cal.date(byAdding:unit,value:unit == .day ? minutes/1440:minutes,to:start) else {
                throw ButlerQuestion("时间算不出来，能直接告诉我改到哪天几点吗？")
            }
            assign(next,cal:cal)
        case .fromNow(let amount):
            let until=ceil(now.timeIntervalSince1970/60)+Double(amount)
            assign(Date(timeIntervalSince1970:until*60),cal:cal)
        case .askAlert,.askOffset,.askOrigin:break // The dialog owns the pending clarification.
        case .clarify(let text):throw ButlerQuestion(text)
        case .title:break
        }
        if let n=change.additionalAlert {lead=n}
    }
}
