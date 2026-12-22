import Foundation

// A request describes constraints, not a command. Dates are local civil dates,
// minutes are measured from midnight, and Monday is day 1.
struct FlowerPlanRequest: Codable, Equatable {
    enum Action: String, Codable { case find, agenda, move }
    var action:Action
    var name:String
    var first:String
    var last:String
    var begin:Int
    var end:Int
    var duration:Int?
    var weekdays:[Int]?
    var lead:Int?
    var fixed:Bool?

    static func day(_ d:Date, _ cal:Calendar = FlowerCalendar.calendar) -> String {
        let t=GardenDay(d,in:cal)
        return String(format:"%04d-%02d-%02d",t.year,t.month,t.day)
    }
    static func clock(_ total:Int) -> String { String(format:"%02d:%02d",total/60,total%60) }
    func days(now:Date,cal:Calendar) throws -> [Date] {
        func parse(_ s:String) throws -> Date {
            let parts=s.components(separatedBy:"-").compactMap(Int.init)
            guard parts.count==3, (1...9999).contains(parts[0]), (1...12).contains(parts[1]), (1...31).contains(parts[2]),
                  let value=cal.date(from:DateComponents(year:parts[0],month:parts[1],day:parts[2],hour:12)),
                  Self.day(value,cal)==s else {throw ButlerQuestion("请检查日期。")}
            return cal.startOfDay(for:value)
        }
        let a=try parse(first), b=try parse(last)
        let today=cal.startOfDay(for:now)
        guard b>=a, b>=today, let count=cal.dateComponents([.day],from:a,to:b).day,
              (0..<31).contains(count), b<=cal.date(byAdding:.day,value:366,to:today)! else {
            throw ButlerQuestion("请在未来一年内选一段不超过 31 天的时间。")
        }
        guard begin>=0, end<=1440, begin<end, (1...1440).contains(duration ?? 60),
              FlowerEvent.choices.contains(lead ?? 0), (weekdays ?? []).allSatisfy({(1...7).contains($0)}),
              (weekdays ?? []).count<=7, Set(weekdays ?? []).count==(weekdays ?? []).count,
              name.count<=60,!name.contains(where:\.isNewline) else {
            throw ButlerQuestion("请核对时段、时长和日程名称。")
        }
        let result=(0...count).compactMap { cal.date(byAdding:.day,value:$0,to:a) }.filter { d in
            d>=today && (weekdays?.contains(FlowerRepeat.weekday(d,cal)) ?? true)
        }
        guard !result.isEmpty else {throw ButlerQuestion("这些日期已经过了，换个范围再找找吧。")}
        return result
    }

    static func instruction(now:Date) -> String {
        let cal=FlowerCalendar.calendar
        return """
        只把这条排程请求解析成一个纯 JSON 对象。今天 \(day(now,cal)) 周\(FlowerRepeat.names[FlowerRepeat.weekday(now,cal)-1])，Mac 本地时间 \(ReminderSchedule.clock(now))。本周从周一至周日。
        字段 action 为 find（查空档或新建）、agenda（查已有安排）或 move（按完整原名改期），name 是活动短标题，纯查空档留空。first、last 是含首尾的 YYYY-MM-DD。begin、end 为每天可用窗口起止的整数分钟，从午夜起算，上午 540 到 720，下午 780 到 1080，晚上 1080 到 1320，未限定 540 到 1320，查已有安排默认 0 到 1440。明确要求某个准确开始时刻才设 fixed 为 true，并用 begin 指定，end 为 1440。duration 为持续分钟，weekdays 为允许的周几整数数组（周一 1 至周日 7），lead 为提前提醒的分钟。可选字段没提就省略。缺日期默认未来七天。一次只解析一项，不猜已有日历内容。不能满足的约束或请求返回 {}。不要执行、删除、确认、输出代码块或解释。
        """
    }

    static func decode(_ text:String,now:Date) throws -> Self {
        var s=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if s.hasPrefix("\u{60}\u{60}\u{60}"),s.hasSuffix("\u{60}\u{60}\u{60}"),let i=s.firstIndex(of:"\n") {
            s=String(s[s.index(after:i)...].dropLast(3))
        }
        guard s.utf8.count<=2048,let item=try? JSONDecoder().decode(Self.self,from:Data(s.utf8)) else {
            throw ButlerQuestion("这句话还没解析清楚。试着明确日期、时段和时长，再查一次。")
        }
        _=try item.days(now:now,cal:FlowerCalendar.calendar)
        return item
    }
}

struct FlowerSlot:Identifiable,Equatable {
    var id:Date { start }
    let start:Date
    let end:Date
    let free:Int
    var dayLabel:String {
        let d=GardenDay(start)
        return "\(d.month) 月 \(d.day) 日  周"+FlowerRepeat.names[FlowerRepeat.weekday(start,FlowerCalendar.calendar)-1]
    }
    var timeLabel:String {
        let final=FlowerCalendar.calendar.isDate(start,inSameDayAs:end) ? ReminderSchedule.clock(end) : "24:00"
        return ReminderSchedule.clock(start)+"–"+final
    }
}

struct FlowerSuggestions {
    let request:FlowerPlanRequest
    let original:FlowerEvent?
    let minutes:Int
    let lead:Int
    let zone:String
    let slots:[FlowerSlot]
    let agenda:[String]
    var summary:String {
        let r=request
        let span=r.first==r.last ? r.first:r.first+" 至 "+r.last
        let days=r.weekdays.map{"  周"+$0.sorted().map{FlowerRepeat.names[$0-1]}.joined(separator:"、")} ?? ""
        let times=FlowerPlanRequest.clock(r.begin)+(r.fixed==true ? " 开始":"–"+FlowerPlanRequest.clock(r.end))
        return span+days+"\n"+times+(r.action == .agenda ? "" : "  ·  "+FlowerEvent.length(minutes)+"  ·  "+FlowerEvent.label(lead))
    }
}

// Half-open intervals. Personal events on adjacent civil dates can straddle
// midnight. Use elapsed minutes for duration and wall-clock time for windows.
struct FlowerPlanner {
    let diary:FlowerCalendar
    let schedule:ReminderSchedule

    private func occupied(_ day:Date,excluding id:UUID?,cal:Calendar) -> [(Date,Date,String)] {
        var rows=[(Date,Date,String)]()
        for offset in -2...0 {
            let date=cal.date(byAdding:.day,value:offset,to:day)!
            for e in diary.events(on:date) where !e.isLive && e.id != id && e.end>day {
                rows.append((e.start,e.end,e.timeRange+"  "+e.title))
            }
        }
        // Daily alarms have no duration. Keep the minute of the alert free.
        for rule in schedule.rules where rule.runs(on:day) {
            let start=rule.scheduled(on:day)
            rows.append((start,start.addingTimeInterval(60),rule.timeLabel+"  "+rule.activity.spec.title))
        }
        return rows.sorted{$0.0<$1.0}
    }

    func resolve(_ r:FlowerPlanRequest,now:Date = Date()) throws -> FlowerSuggestions {
        guard !diary.readError else {throw ButlerQuestion("花店日历暂时无法读取，无法安全判断空档。")}
        let cal=FlowerCalendar.calendar
        let days=try r.days(now:now,cal:cal)
        var old:FlowerEvent?
        if r.action == .move {
            let matches=diary.personalMatches(FlowerEvent.normalized(r.name),from:now).filter{$0.start>now}
            guard matches.count==1 else {throw ButlerQuestion("请用唯一的完整日程名称。找不到或有重名时，请打开日历核对。")}
            guard matches[0].recurrence == nil else {throw ButlerQuestion("重复日程请在日历里选择修改「仅这次」或「整组」。")}
            old=matches[0]
        }
        let minutes=r.duration ?? old?.minutes ?? 60
        let lead=r.lead ?? old?.lead ?? 0
        let length=TimeInterval(minutes*60)
        var results=[FlowerSlot](), agenda=[String]()
        for day in days {
            func wall(_ m:Int)->Date? {
                if m==1440 {return cal.date(byAdding:.day,value:1,to:day)}
                guard let t=cal.date(bySettingHour:m/60,minute:m%60,second:0,of:day),
                      cal.isDate(t,inSameDayAs:day),cal.component(.hour,from:t)==m/60,
                      cal.component(.minute,from:t)==m%60 else {return nil}
                return t
            }
            guard let low=wall(r.begin),let high=wall(r.end) else {continue}
            let busy=occupied(day,excluding:old?.id,cal:cal).filter{$0.1>low && $0.0<high}
            if r.action == .agenda {
                if !busy.isEmpty {
                    agenda.append(Self.label(day,cal)+"\n"+busy.map{$0.2}.joined(separator:"\n"))
                }
                continue
            }
            let earliest=now.addingTimeInterval(Double(max(0,lead))*60)
            var cursor=max(low,Date(timeIntervalSince1970:(floor(earliest.timeIntervalSince1970/60)+1)*60))
            var gaps=[(Date,Date)]()
            for (a,b,_) in busy {
                if a>cursor {gaps.append((cursor,min(high,a)))}
                cursor=max(cursor,b)
            }
            if cursor<high {gaps.append((cursor,high))}
            let free=gaps.reduce(0){$0+Int($1.1.timeIntervalSince($1.0)/60)}
            var choices=[Date]()
            for (a,b) in gaps where b.timeIntervalSince(a)>=length {
                if r.fixed==true {
                    if a==low {choices.append(a)}
                } else {
                    let rounded=a.addingTimeInterval(Double((15-cal.component(.minute,from:a)%15)%15)*60)
                    let first=rounded.addingTimeInterval(length)<=b ? rounded : a
                    choices.append(first)
                    let last=b.addingTimeInterval(-length)
                    if last.timeIntervalSince(first)>=min(length,3600) {choices.append(last)}
                }
            }
            for start in choices where start != old?.start || minutes != old?.minutes || lead != old?.lead {
                results.append(FlowerSlot(start:start,end:start.addingTimeInterval(length),free:free))
            }
        }
        // Offer one choice per day before filling the list with alternatives.
        results.sort { $0.free == $1.free ? $0.start<$1.start : $0.free>$1.free }
        var seen=Set<GardenDay>(), first=[FlowerSlot](), more=[FlowerSlot]()
        for row in results {
            if seen.insert(GardenDay(row.start)).inserted {first.append(row)} else {more.append(row)}
        }
        return FlowerSuggestions(request:r,original:old,minutes:minutes,lead:lead,zone:cal.timeZone.identifier,
                                 slots:first+more,agenda:agenda)
    }

    // Only the explicit review button can call this. Recheck the chosen
    // interval even if the order or number of recommendations has changed.
    @MainActor func confirm(_ plan:FlowerSuggestions,slot:FlowerSlot,title:String,now:Date=Date()) throws -> FlowerEvent {
        let name=FlowerEvent.normalized(title)
        guard !name.isEmpty,title.count<=60,plan.request.action != .agenda,
              plan.zone==FlowerCalendar.calendar.timeZone.identifier,plan.slots.contains(slot) else {
            throw ButlerQuestion("请重新核对名称、时区和时段。")
        }
        if let old=plan.original {
            guard diary.isCurrent(old),old.start>now,old.title==name else {throw ButlerQuestion("原日程已变化，请重新查询。")}
        }
        // Recheck the exact selection. If a different event has been removed
        // the original gap can grow and acquire new suggested start times.
        let cal=FlowerCalendar.calendar
        var exact=plan.request
        exact.first=FlowerPlanRequest.day(slot.start,cal)
        exact.last=exact.first
        exact.begin=cal.component(.hour,from:slot.start)*60+cal.component(.minute,from:slot.start)
        exact.fixed=true
        let check=try resolve(exact,now:now)
        guard plan.original?.id==check.original?.id, check.slots.contains(where:{$0.start==slot.start && $0.end==slot.end}) else {
            throw ButlerQuestion("这个空档已经过期或被占用，日历没有改动，请重新查询。")
        }
        var event=plan.original ?? FlowerEvent(title:name,start:slot.start)
        event.start=slot.start
        event.durationMinutes=plan.minutes
        event.lead=plan.lead
        guard diary.save(event,now:now,replacing:plan.original) else {throw ButlerQuestion("日历保存失败，请重新核对。")}
        return event
    }
    private static func label(_ date:Date,_ cal:Calendar)->String {
        let d=GardenDay(date,in:cal)
        return "\(d.month) 月 \(d.day) 日  周"+FlowerRepeat.names[FlowerRepeat.weekday(date,cal)-1]
    }
}

extension FlowerPlanRequest {
    // Keep ordinary reminder/todo commands in the existing local dialog.
    static func detects(_ input:String,aiMode:Bool=false) -> Bool {
        let s=input.butlerTrimmed
        func has(_ pattern:String)->Bool {s.range(of:pattern,options:.regularExpression) != nil}
        guard !has("待办|^(完成|删除|取消|跳过)|每(天|日|周|月|个|晚|早)|隔天") else {return false}
        if aiMode && (has("日历|日程|排期|改期|排程|把.+(改到|挪到|移到|调整到|推迟到)") ||
                        (has("今天|明天|后天|周[一二三四五六日天]|本周|这周|下周|周末|礼拜|星期|明早|今晚|明晚") &&
                         has("安排|抽空|有空|空着|留出|提醒我|几点有|有时间|忙不忙"))) {return true}
        return has("智能排程|排个程|空档|空挡|空余|空闲|哪天.*空|什么时候.*空|能排|腾出|哪天.*有时间") ||
            (has("有空|有时间") && has("明天|今天|后天|周|下午|上午|早上|晚上|明早|今晚|明晚|几点")) ||
            (has("找|安排|预留|留出|抽出|挑|排一下|排个|改到|挪到|移到") && has("小时|分钟|时间段|个时间")) ||
            has("(把|将).+(改到|挪到|移到|调整到|推迟到).*(上午|下午|晚上|早上|中午|[0-9]:|点|周末|工作日)") ||
            (has("这周|本周|下周|周末|未来.+天|星期") && has("安排|日程|计划|忙不忙"))
    }

    static func local(_ input:String,now:Date=Date()) throws -> Self {
        let cal=FlowerCalendar.calendar
        let today=cal.startOfDay(for:now)
        func offset(_ i:Int)->Date {cal.date(byAdding:.day,value:i,to:today)!}
        let unclear=ButlerQuestion("还没看懂时间要求。可以换成「明天下午找两个小时去健身」，或点「AI 解析」。")
        guard input.count<=500 else {throw ButlerQuestion("请把要求缩短到 500 字以内。")}
        var s=input.precomposedStringWithCompatibilityMapping.butlerTrimmed
        func has(_ p:String)->Bool {s.range(of:p,options:.regularExpression) != nil}
        func strip(_ p:String) {s=s.replacingOccurrences(of:p,with:"",options:.regularExpression).butlerTrimmed}
        strip(#"^(?:奶绿[,\s]*)?(?:请|麻烦)?(?:你)?(?:帮我|给我|替我)?"#)
        strip(#"[, ]*(?:尽量)?(?:不要[和跟]|别[跟和]|避开|错开)(?:明前)?奶绿(?:的)?直播(?:撞车|重叠|冲突|重复)?$"#)
        guard !s.isEmpty,!has("删除|取消|每(?:周|月|天|日|晚|个)|隔天|重复|待办|直播安排|直播日程") else {
            throw ButlerQuestion("这里只查个人安排、找空档或改期一次。重复提醒和待办请用本机对话。")
        }

        var action:Action = .find
        var name=""
        if let move=s.takePhrase(#"^(?:把|将)(?:日程|提醒)?\s*(.+?)\s*(?:改到|挪到|移到|调整到|推迟到)(.+)$"#) {
            name=move[1].butlerTrimmed.trimmingCharacters(in:CharacterSet(charactersIn:"「」“”\""))
            s=move[2].butlerTrimmed
            action = .move
        } else if !has("空|小时|分钟|新建|添加|找|预留|腾|改到|挪到|移到|安排一下") &&
                    has("日程|有什么安排|有哪些安排|什么计划|有啥安排|忙不忙|安排$|安排了什么") {
            action = .agenda
        }
        guard !has("除了|除去|不含|不要|避开|最晚|最早|之前|之后|以前|以后|接着|下个?月|周内|月底|凌晨以|半夜|改到|挪到|移到|不超过|至少|以上|以内|或者|分别|每隔|改期|改成") else {throw unclear}

        var first=today,last=offset(6),limited=false
        var weekdays:[Int]?
        if let span=s.takePhrase(#"(?:未来|接下来|今后)\s*([0-9一二两三四五六七八九十]{1,2})\s*天"#) {
            guard let n=ButlerTime.number(span[1]),(1...31).contains(n) else {throw unclear}
            last=offset(n-1);limited=true
        }
        if let week=s.takePhrase(#"(?:(下下|下|本|这)(?:个)?(?:周|星期|礼拜)(?![一二三四五六日天1-7])([末]?)|(周末))"#) {
            guard !limited || week[0]=="周末" else {throw unclear}
            if !limited {
                let mon=1-FlowerRepeat.weekday(today,cal)+(week[1]=="下下" ? 14 : week[1]=="下" ? 7 : 0)
                first=offset(max(0,mon));last=offset(mon+6);limited=true
            }
            if week[0].hasSuffix("末") {weekdays=[6,7]}
        }
        if s.takePhrase("工作日|周一(?:到|至)周?五") != nil {
            guard weekdays==nil else {throw unclear}
            weekdays=Array(1...5);limited=true
        }

        var lead:Int?
        if s.takePhrase("不用提醒|不提醒|无需提醒") != nil {lead = -1}
        else if s.takePhrase("准时提醒") != nil {lead=0}
        else if let early=s.takePhrase(#"提前\s*(半|[0-9一二两三四五六七八九十]{1,4})\s*个?(小时|分钟)(?:提醒我?)?"#) {
            if early[1]=="半",early[2]=="小时" {lead=30}
            else if let n=ButlerTime.number(early[1]) {lead=n*(early[2]=="小时" ? 60:1)}
            guard let lead,FlowerEvent.choices.contains(lead) else {throw ButlerQuestion("可以提前 5、10、15、30 分钟，或 1、2、24 小时提醒。")}
        }
        guard !has(#"提前|(?:小时|分钟)(?:以|之)?后"#) else {throw unclear}
        let digits="[0-9零〇一二两三四五六七八九十]"
        // Do not consume a weekday as part of a duration (e.g. 周三两小时).
        s=s.replacingOccurrences(of:#"((?:周|星期|礼拜)[一二三四五六日天1-7])(?=[一二两三四五六七八九十0-9])"#,with:"$1 ",options:.regularExpression)
        var duration:Int?
        if let full=s.takePhrase(#"(\#(digits){1,4})\s*(?:个)?(\.5|半)?\s*小时(?:(半)|\s*(\#(digits){1,4})\s*(?:分钟|分))?"#) {
            guard let h=ButlerTime.number(full[1]),h<=24 else {throw unclear}
            let m=full[4].isEmpty ? 0 : ButlerTime.number(full[4]) ?? -1
            guard (0...59).contains(m) else {throw unclear}
            duration=h*60+m+(full[2].isEmpty && full[3].isEmpty ? 0:30)
        } else if s.takePhrase("半个?小时") != nil {duration=30}
        else if let m=s.takePhrase(#"(\#(digits){1,4})\s*分钟"#) {
            guard let n=ButlerTime.number(m[1]) else {throw unclear}
            duration=n
        }
        guard !has("小时|分钟|\\d+\\.\\d+|[0-9]\\.$") else {throw unclear}

        var window:(Int,Int)?
        if let range=s.takePhrase(#"(?:从)?(\d{1,2}):(\d\d)\s*(?:至|到|[-–~])\s*(\d{1,2}):(\d\d)(?:之间)?"#) {
            guard let a=Int(range[1]),let b=Int(range[2]),let c=Int(range[3]),let d=Int(range[4]),b<60,d<60 else {throw unclear}
            window=(a*60+b,c*60+d)
        } else {
            let point = #"(?:凌晨|早上|上午|中午|下午|晚上|傍晚)?\#(digits){1,2}点(?:半|一刻|三刻|\#(digits){1,2}分)?"#
            if let range=s.takePhrase(#"(?:从)?(\#(point))\s*(?:到|至|[-–~])\s*(\#(point))(?:之间)?"#) {
                var start=ButlerTime(),finish=ButlerTime(),a=range[1],b=range[2]
                try start.read(&a,now:now,cal:cal)
                try finish.read(&b,now:now,cal:cal)
                if finish.period.isEmpty {finish.period=start.period}
                window=(try start.clockHour()*60+start.minute,try finish.clockHour()*60+finish.minute)
            }
        }
        var when=ButlerTime()
        try when.read(&s,now:now,cal:cal)
        if let date=when.day?.date(in:cal) {
            guard !limited else {throw unclear}
            first=date;last=date
        } else if action == .move && !limited {
            throw ButlerQuestion("要改到哪天呢？比如「把散步改到明天下午」。")
        }
        guard !has("上午|下午|傍晚|凌晨|晚上|周末|[本下这]周|时间段以|到[一二三四五六七八九十0-9]+点") else {throw unclear}
        var fixed=false
        if when.hour != nil {
            guard window==nil else {throw unclear}
            window=(try when.clockHour()*60+when.minute,1440);fixed=true
        } else if window==nil {
            switch when.period {
            case "上午":window=(540,720)
            case "早上","早晨","清晨":window=(360,540)
            case "中午":window=(720,840)
            case "下午":window=(780,1080)
            case "晚上","晚间","夜里":window=(1080,1320)
            case "傍晚":window=(1020,1140)
            case "凌晨":window=(0,360)
            default:window=action == .agenda ? (0,1440):(540,1320)
            }
        }
        if action == .find {
            let intent=limited || when.day != nil || when.hasTime || duration != nil || Self.detects(input)
            guard intent else {throw unclear}
            strip("智能排程|看看|查一下|帮我|给我|替我|有没有空|什么时候有空|哪一天|哪天|什么时间|什么时候|比较空|最空|更空|有空|空闲时间|有时间|空闲|空余|空档|空挡|哪段时间|时间段|能不能|可以吗|好吗|比较合适|安排一下|安排一个|找出|找个|预留|挑个|留出|腾出|抽出|用来|拿来|连续|空出|持续|时长|需要的时间")
            strip(#"^[,\s]*(?:(?:我想|我需要|想要|安排|预约|计划|找|腾|留|选|挑|排|一段|一个|个|时间|提醒我|添加|日程|去|的|想|能|来|做一次|为我|在|还有|还有没有|吗)[,\s]*)+"#)
            strip(#"[, ]*(?:的时间|的时段|的空当|一下|吗|吧|呢|可以|合适|可用)$"#)
            name=s.butlerEventTitle
        } else if action == .move && !s.butlerTrimmed.isEmpty {throw unclear}
        guard let (a,b)=window else {throw unclear}
        let r=Self(action:action,name:name,first:day(first,cal),last:day(last,cal),begin:a,end:b,duration:duration,weekdays:weekdays,lead:lead,fixed:fixed)
        _=try r.days(now:now,cal:cal)
        return r
    }
}
