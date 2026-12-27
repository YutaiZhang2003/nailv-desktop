import Foundation

actor WeatherFixture:FlowerTransport {
    enum Mode {case normal,offline,broken,slow,unknown}
    private(set) var requests=[URL]()
    var mode=Mode.normal
    func change(_ next:Mode) {mode=next}
    // Shanghai is already on December 23, regardless of the test Mac's time zone.
    static var now:Date {ISO8601DateFormatter().date(from:"2026-12-22T20:30:00Z")!}
    private var date=WeatherFixture.now
    func anchor(_ now:Date){date=now}
    func send(_ request:URLRequest) async throws ->FlowerResponse {
        let url=request.url!
        requests.append(url)
        precondition(url.scheme=="https" && request.httpBody==nil && request.value(forHTTPHeaderField:"Authorization")==nil)
        if mode == .offline {throw URLError(.notConnectedToInternet)}
        if mode == .slow {try await Task.sleep(nanoseconds:2_000_000_000)}
        func output(_ data:[String:Any]) throws ->FlowerResponse {
            try FlowerResponse(data:JSONSerialization.data(withJSONObject:data))
        }
        if url.host=="geocoding-api.open-meteo.com" {
            if mode == .unknown {return try output([:])}
            let capital=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems?.first(where:{$0.name=="name"})?.value=="北京"
            let item:[String:Any]=["name":capital ? "北京":"上海","country":"中国","latitude":capital ? 39.9042:31.22222,"longitude":capital ? 116.4074:121.45806,"feature_code":"PPLA"]
            return try output(["results":[item,item]])
        }
        precondition(url.host=="api.open-meteo.com")
        if mode == .broken {return try output(["daily":["time":[]]])}
        let formatter=DateFormatter()
        formatter.locale=Locale(identifier:"en_US_POSIX")
        formatter.timeZone=TimeZone(identifier:"Asia/Shanghai")
        formatter.dateFormat="yyyy-MM-dd"
        let dates=(0...3).map{formatter.string(from:date.addingTimeInterval(Double($0)*86400))}
        let time=dates.flatMap{ d in (0..<24).map { d+String(format:"T%02d:00",$0) } }
        let daily:[String:Any]=["time":dates,"temperature_2m_max":[12,11,9],"temperature_2m_min":[6,5,2],
                               "precipitation_probability_max":[98,57,48],"weather_code":[55,53,51]]
        let current:[String:Any]=["time":dates[0]+"T04:30","temperature_2m":8.9,"apparent_temperature":7.1,"weather_code":3,"is_day":0]
        let hourly:[String:Any]=["time":time,"temperature_2m":Array(repeating:10,count:96),
            "precipitation_probability":(0..<96).map{$0%24==16 ? 46:12}, "weather_code":Array(repeating:1,count:96),
            "rain":(0..<96).map{$0%24==18 ? 3.0:0.0},"showers":(0..<96).map{$0%24==18 ? 0.7:0.0}]
        return try output(["timezone":"Asia/Shanghai","current":current,"daily":daily,"hourly":hourly])
    }
}
