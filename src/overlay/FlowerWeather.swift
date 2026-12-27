import Foundation

struct WeatherReport {
    let place:String
    let region:String
    let label:String
    let temperature:String
    let conditions:String
    let range:String
    let probability:Int?
    let advice:String
    let clock:String
    let symbol:String
    let hourly:Bool
    var precipitation:String {probability.map{(hourly ? "降水概率 ":"最高降水概率 ")+"\($0)%"} ?? "降水概率暂缺"}
    var text:String {
        let area=place+(region.isEmpty ? "":" · "+region)
        return [area+" · "+label,temperature+"  "+conditions,range,precipitation,advice,
                "当地更新 "+clock+" · Open-Meteo"].filter{!$0.isEmpty}.joined(separator:"\n")
    }
}

private struct WeatherPayload:Decodable {
    struct Current:Decodable {
        let time:String
        let temperature_2m,apparent_temperature:Double?
        let weather_code,is_day:Int?
    }
    struct Daily:Decodable {
        let time:[String]
        let temperature_2m_min,temperature_2m_max:[Double?]
        let precipitation_probability_max:[Int?]
        let weather_code:[Int?]
    }
    struct Hourly:Decodable {
        let time:[String]
        let temperature_2m:[Double?]
        let precipitation_probability,weather_code:[Int?]
        let rain,showers:[Double?]?
    }
    let timezone:String
    let current:Current
    let daily:Daily
    let hourly:Hourly?
    private static func condition(_ code:Int,night:Bool)->(String,String) {
        switch code {
        case 0:return ("晴",night ? "moon.stars.fill":"sun.max.fill")
        case 1,2:return (code==1 ? "晴间多云":"多云",night ? "cloud.moon.fill":"cloud.sun.fill")
        case 3:return ("阴","cloud.fill")
        case 45,48:return ("雾","cloud.fog.fill")
        case 51,53,55:return ("毛毛雨","cloud.drizzle.fill")
        case 56,57,66,67:return ("冻雨","cloud.sleet.fill")
        case 61,63,65:return (code==61 ? "小雨":code==63 ? "中雨":"大雨","cloud.rain.fill")
        case 71,73,75,77:return ("降雪","cloud.snow.fill")
        case 80,81,82:return ("阵雨","cloud.heavyrain.fill")
        case 85,86:return ("阵雪","cloud.snow.fill")
        case 95,97:return ("雷雨","cloud.bolt.rain.fill")
        case 96,99:return ("雷雨伴冰雹","cloud.bolt.rain.fill")
        default:return ("天气状况暂缺","thermometer.medium")
        }
    }

    func localDay(_ now:Date)throws ->String {
        guard let zone=TimeZone(identifier:timezone) else {throw WeatherIssue.invalid}
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=zone
        let parts=cal.dateComponents([.year,.month,.day],from:now)
        return String(format:"%04d-%02d-%02d",parts.year!,parts.month!,parts.day!)
    }
    func report(_ q:WeatherQuestion,place:WeatherPlace,now:Date)throws ->WeatherReport {
        let i=q.day,d=daily
        guard try localDay(now)==d.time.first,d.time.indices.contains(i),
              current.time.hasPrefix(d.time[0]+"T"),current.time.count>=16,
              d.weather_code.indices.contains(i),d.precipitation_probability_max.indices.contains(i),
              d.temperature_2m_min.indices.contains(i),d.temperature_2m_max.indices.contains(i)
        else {throw WeatherIssue.invalid}
        func temp(_ value:Double?)->Int? {
            guard let value,(-120...100).contains(value) else {return nil}
            return Int(value.rounded())
        }
        var low=temp(d.temperature_2m_min[i]),high=temp(d.temperature_2m_max[i])
        var expected=d.weather_code[i],chance=d.precipitation_probability_max[i]
        var peak:String?
        var strongest:(span:String,mm:Double)?
        let timing=q.focus == .rainTime || q.focus == .rainAmount
        let part=q.period != .day || q.hour != nil || timing
        if part {
            guard let h=hourly else {throw WeatherIssue.invalid}
            let startHour=Int(current.time.dropFirst(11).prefix(2)) ?? 0
            let slots=h.time.indices.filter { n in
                let timestamp=h.time[n]
                guard timestamp.hasPrefix(d.time[i]+"T"),let hour=Int(timestamp.dropFirst(11).prefix(2)),
                      h.temperature_2m.indices.contains(n),h.precipitation_probability.indices.contains(n),
                      h.weather_code.indices.contains(n) else {return false}
                if let wanted=q.hour {return hour==wanted}
                return q.period.hours.contains(hour) && (!timing || i>0 || hour>=startHour)
            }
            let temperatures=slots.compactMap{temp(h.temperature_2m[$0])}
            if slots.isEmpty && timing {
                throw WeatherIssue("这个时段已经过去了。要不要看看接下来的天气？")
            }
            guard !temperatures.isEmpty,temperatures.count==slots.count else {throw WeatherIssue.invalid}
            low=temperatures.min()
            high=temperatures.max()
            // Temperatures are instantaneous. Open-Meteo labels precipitation
            // with the END of the preceding hour. Preserve order across midnight.
            // https://open-meteo.com/en/docs#hourly_parameter_definition
            let probabilities=slots.compactMap { n -> Int? in
                let end=n+1
                guard h.time.indices.contains(end),h.precipitation_probability.indices.contains(end),
                      let p=h.precipitation_probability[end],(0...100).contains(p) else {return nil}
                return p
            }
            func interval(_ n:Int)->String {
                String(h.time[n].suffix(5))+"–"+String(h.time[n+1].suffix(5))
            }
            chance=probabilities.count==slots.count ? probabilities.max():nil
            if let chance,let index=probabilities.firstIndex(of:chance) {
                peak=interval(slots[index])
            }
            expected=slots.compactMap { n ->Int? in
                guard h.weather_code.indices.contains(n+1) else {return nil}
                let start=h.weather_code[n],end=h.weather_code[n+1]
                return (end ?? 0)>=51 || (start ?? 0)>=51 ? end:start
            }.max()
            if q.focus == .rainAmount,let rain=h.rain,let showers=h.showers {
                let amounts=slots.compactMap { n ->(span:String,mm:Double)? in
                    let end=n+1
                    guard h.time.indices.contains(end),rain.indices.contains(end),showers.indices.contains(end),
                          let r=rain[end],let s=showers[end],r>=0,s>=0 else {return nil}
                    return (interval(n),r+s)
                }
                if amounts.count==slots.count {strongest=amounts.max(by:{$0.mm<$1.mm})}
            }
        }
        guard let low,let high,low<=high else {throw WeatherIssue.invalid}
        if let p=chance,!(0...100).contains(p){chance=nil}
        let currentView=i==0 && !part
        let night=currentView ? current.is_day==0 : q.hour.map{ $0<6 || $0>=18 } ?? (q.period == .evening)
        let code=(currentView ? current.weather_code:expected) ?? -1
        let (condition,symbol)=Self.condition(code,night:night)
        let span=low==high ? "\(low)°C":"\(low)–\(high)°C"
        var primary=span,detail=condition,range=""
        if let hour=q.hour {
            range=String(format:"%02d:00–%02d:00",hour,(hour+1)%24)
        }
        if currentView,let degrees=temp(current.temperature_2m) {
            primary="\(degrees)°C"
            if let value=temp(current.apparent_temperature) {detail+=" · 体感 \(value)°C"}
            range="全天 "+span
        }
        let wet=(51...99).contains(expected ?? -1) || (currentView && (51...99).contains(code))
        var advice:String
        if q.focus == .comparison {
            guard let earlierLow=temp(d.temperature_2m_min[0]),let earlierHigh=temp(d.temperature_2m_max[0]) else {throw WeatherIssue.invalid}
            func change(_ delta:Int)->String {delta==0 ? "一样":(delta<0 ? "低":"高")+"\(abs(delta))°C"}
            advice="今天 \(earlierLow)–\(earlierHigh)°C。明天最高温\(change(high-earlierHigh))，最低温\(change(low-earlierLow))。"
        } else if q.focus == .rainAmount {
            if let strongest {
                if strongest.mm>0 {
                    let mm=String(format:"%.1f",strongest.mm)
                    advice="预计 \(strongest.span) 雨量最大，约 \(mm) 毫米。"
                } else {advice="这段时间没有预报到明显的雨量。"}
            } else {advice="暂时没有完整的逐小时雨量，没法确定哪一小时雨最大。"}
        } else if q.focus == .rainTime {
            if let peak,let chance,chance>0 {advice="\(peak)  降水概率最高，约 \(chance)%。"}
            else {advice=chance==nil ? "逐小时降水概率暂缺，没法确定具体时段。":"这段时间预报的降水概率都很低。"}
        } else if q.focus == .clothes {
            switch low {
            case ..<5:advice="有点冻，穿件厚外套吧。"
            case ..<15:advice="带件外套吧，冷了就套上。"
            case ..<22:advice="薄外套或长袖就好。"
            default:advice="穿轻薄一点，短袖就好。"
            }
            if wet || (chance ?? 0)>=40 {advice+="伞也带上呀。"}
        } else if (expected ?? 0)>=95 && (expected ?? 100)<=99 {advice="可能有雷雨，出门前再看一眼预报吧。"}
        else if wet || (chance ?? 0)>=40 {
            if q.hour != nil {advice="这个点可能有降水，带把伞吧。"}
            else if let peak,(chance ?? 0)>=40 {advice="\(peak) 降水概率较高，带把伞吧。"}
            else {advice="出门记得带把伞呀。"}
        } else if q.focus == .rain {
            advice=chance==nil ? "降水概率还不确定，出门前再看看吧。":"降水概率不高，怕淋雨就带把折叠伞吧。"
        } else {advice=""}
        let stamp=String(current.time.dropFirst(5).prefix(11)).replacingOccurrences(of:"T",with:" ").replacingOccurrences(of:"-",with:"/")
        let label=q.label+" · "+String(d.time[i].suffix(5)).replacingOccurrences(of:"-",with:"/")
        return WeatherReport(place:place.name,region:place.region,label:label,temperature:primary,
            conditions:detail,range:range,probability:chance,advice:advice,clock:stamp,symbol:symbol,hourly:q.hour != nil)
    }
}

/// Only a manually selected city or the opt-in flag are stored. Coordinates
/// obtained from the Mac are never written to defaults or exposed to a phone.
@MainActor final class FlowerWeather {
    enum Source:Codable,Equatable {case device,city(WeatherPlace)}
    private static let key="flower.weather.source.v1"
    private let prefs:UserDefaults
    private let transport:FlowerTransport
    private let locate:() async throws ->WeatherPlace
    private var cache:(place:WeatherPlace,at:Date,payload:WeatherPayload)?
    private var last:(place:WeatherPlace,question:WeatherQuestion,at:Date,source:Source?)?
    private var pending:(question:WeatherQuestion,at:Date,source:Source?)?
    private let phone:Bool

    init(prefs:UserDefaults = .standard,phone:Bool=false,transport:FlowerTransport=FlowerHTTPS(),
         locate:(() async throws ->WeatherPlace)?=nil) {
        self.prefs=prefs
        self.transport=transport
        self.phone=phone
        self.locate=locate ?? {try await WeatherLocation().once()}
    }

    var source:Source? {
        guard let data=prefs.data(forKey:Self.key),let choice=try? JSONDecoder().decode(Source.self,from:data) else {return nil}
        if phone && choice == .device {return nil}
        return choice
    }
    func select(_ choice:Source?) {
        guard !phone else {return}
        if let choice,let data=try? JSONEncoder().encode(choice) {prefs.set(data,forKey:Self.key)}
        else {prefs.removeObject(forKey:Self.key)}
        clear()
    }
    func clear() {endTopic();cache=nil}
    // A greeting must never request location or silently start a network call.
    // Don't describe a one-off search for another city as local weather.
    func outing(now:Date)->String? {
        guard let cache,(0..<600).contains(now.timeIntervalSince(cache.at)) else {return nil}
        switch source {
        case .city(let place) where place.id==cache.place.id:break
        case .device where !phone && cache.place.name=="Mac 附近":break
        default:return nil
        }
        guard let report=try? cache.payload.report(WeatherQuestion(),place:cache.place,now:now) else {return nil}
        return "\(report.place) \(report.temperature)，\(report.conditions)。"+report.advice
    }
    func endTopic() {last=nil;pending=nil}
    func inConversation(now:Date=Date())->Bool {
        if let pending,pending.source==source,(0..<600).contains(now.timeIntervalSince(pending.at)) {return true}
        return context(now) != nil
    }
    private func context(_ now:Date)->WeatherPlace? {
        guard let last,last.source==source,(0..<600).contains(now.timeIntervalSince(last.at)),
              let cache,(0..<600).contains(now.timeIntervalSince(cache.at)) else {return nil}
        return last.place
    }
    func question(_ text:String,now:Date=Date())->WeatherQuestion? {
        if let pending,pending.source==source,(0..<600).contains(now.timeIntervalSince(pending.at)),
           let reply=pending.question.answering(text) {return reply}
        return WeatherQuestion.parse(text,previous:context(now)==nil ? nil:last?.question)
    }
    func needsSelection(_ q:WeatherQuestion,now:Date)->Bool {
        q.problem==nil && q.city==nil && source==nil && (q.local || context(now)==nil)
    }

    private func fetch<T:Decodable>(_ type:T.Type,base:String,items:[(String,String)]) async throws->T {
        var url=URLComponents(string:base)!
        url.queryItems=items.map{URLQueryItem(name:$0.0,value:$0.1)}
        guard let endpoint=url.url else {throw WeatherIssue.invalid}
        let data:Data
        do {
            try Task.checkCancellation()
            data=try await transport.send(URLRequest(url:endpoint,timeoutInterval:10)).data
        } catch {
            try Task.checkCancellation()
            throw WeatherIssue.unavailable
        }
        try Task.checkCancellation()
        guard data.count<=500_000,let value=try? JSONDecoder().decode(type,from:data) else {throw WeatherIssue.invalid}
        return value
    }

    private struct Cities:Decodable {
        struct City:Decodable {
            let name:String
            let latitude,longitude:Double
            let admin1,country,feature_code:String?
        }
        let results:[City]?
    }
    func search(_ input:String)async throws->[WeatherPlace] {
        var name=input.butlerTrimmed
        if name.count>=3 && name.hasSuffix("市") {name.removeLast()}
        guard WeatherQuestion.validCity(name) else {throw WeatherIssue("输入城市名就好，比如「上海」或「New York」。")}
        let response=try await fetch(Cities.self,base:"https://geocoding-api.open-meteo.com/v1/search",
            items:[("name",name),("count","6"),("language","zh"),("format","json")])
        var used=Set<String>()
        let options=(response.results ?? []).compactMap { city ->WeatherPlace? in
            guard city.feature_code?.hasPrefix("P") != false else {return nil}
            let region=[city.admin1,city.country].compactMap{$0}.filter{$0 != city.name && $0 != city.name+"市"}.joined(separator:" · ")
            guard let place=WeatherPlace(name:city.name,region:region,lat:city.latitude,lon:city.longitude),
                  used.insert(place.id).inserted else {return nil}
            return place
        }
        guard !options.isEmpty else {throw WeatherIssue("没找到这个城市。试试完整城市名或英文名吧。")}
        return options
    }

    func query(_ q:WeatherQuestion,now:Date=Date())async throws->WeatherReport {
        try Task.checkCancellation()
        pending=q.needsPeriod ? (q,now,source) : nil
        if let text=q.problem {throw WeatherIssue(text)}
        let choice=source
        let place:WeatherPlace
        if let name=q.city {
            place=try await search(name)[0]
        } else if !q.local,let previous=context(now) {
            place=previous
        } else {
            switch choice {
            case .city(let city):place=city
            case .device:
                guard !phone else {throw WeatherIssue.denied}
                place=try await locate()
            case nil:throw WeatherIssue("想查哪里呢？直接发「上海天气」这样的城市加天气就可以。")
            }
        }
        try Task.checkCancellation()
        let payload:WeatherPayload
        let fetched:Date
        if let cache,cache.place.id==place.id,(0..<600).contains(now.timeIntervalSince(cache.at)),
           try cache.payload.localDay(now)==cache.payload.daily.time.first {
            payload=cache.payload
            fetched=cache.at
        } else {
            let items=[("latitude",String(place.latitude)),("longitude",String(place.longitude)),
                ("current","temperature_2m,apparent_temperature,weather_code,is_day"),
                ("hourly","temperature_2m,weather_code,precipitation_probability,rain,showers"),
                ("daily","weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
                ("timezone","auto"),("forecast_days","4")]
            payload=try await fetch(WeatherPayload.self,base:"https://api.open-meteo.com/v1/forecast",items:items)
            fetched=now
        }
        try Task.checkCancellation()
        guard source==choice else {throw CancellationError()}
        let result=try payload.report(q,place:place,now:now)
        cache=(place,fetched,payload)
        last=(place,q,now,choice)
        return result
    }
}
