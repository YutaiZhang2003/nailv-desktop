import CoreLocation
import Foundation

struct WeatherPlace:Codable,Equatable,Identifiable {
    let name:String
    let region:String
    let latitude:Double
    let longitude:Double
    var id:String {"\(latitude)/\(longitude)"}
    var label:String {region.isEmpty ? name:name+" · "+region}
    init?(name:String,region:String="",lat:Double,lon:Double) {
        guard (-90...90).contains(lat),(-180...180).contains(lon),!name.isEmpty else {return nil}
        self.name=name
        self.region=region
        // Use the same 0.1° grid for the device and a city centre.
        latitude=(lat*10).rounded()/10
        longitude=(lon*10).rounded()/10
    }
}

struct WeatherIssue:Error {
    let message:String
    init(_ message:String) {self.message=message}
    static let unavailable=Self("暂时没查到天气。请检查网络，或者稍后再试。")
    static let invalid=Self("天气数据还不完整，过一会儿再查吧。")
    static let locate=Self("这次没能定位到 Mac。点「天气」选一个城市，或稍后重试。")
    static let denied=Self("没有定位权限。点「天气」手动选择城市，或在系统设置的「隐私与安全性 → 定位服务」里允许定位。")
}

/// A short-lived manager created only after a user chooses “跟随 Mac 位置”.
/// No continuous updates, no reverse-geocoder, no saved device coordinates.
@MainActor final class WeatherLocation:NSObject,@preconcurrency CLLocationManagerDelegate {
    private var manager:CLLocationManager?
    private var pending:CheckedContinuation<WeatherPlace,Error>?
    private var timer:Task<Void,Never>?
    private var requested=false

    func once() async throws ->WeatherPlace {
        try Task.checkCancellation()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                pending=continuation
                let location=CLLocationManager()
                manager=location
                location.desiredAccuracy=kCLLocationAccuracyThreeKilometers
                location.delegate=self
                timer=Task { [weak self] in
                    do {try await Task.sleep(nanoseconds:30_000_000_000)} catch {return}
                    self?.finish(.failure(WeatherIssue.locate))
                }
                if location.authorizationStatus == .notDetermined {location.requestWhenInUseAuthorization()}
                else {locationManagerDidChangeAuthorization(location)}
            }
        } onCancel: {
            Task { @MainActor in self.finish(.failure(CancellationError())) }
        }
    }
    private func finish(_ result:Result<WeatherPlace,Error>) {
        let receiver=pending
        pending=nil
        timer?.cancel()
        timer=nil
        manager?.delegate=nil
        manager?.stopUpdatingLocation()
        manager=nil
        receiver?.resume(with:result)
    }
    func locationManagerDidChangeAuthorization(_ manager:CLLocationManager) {
        guard pending != nil else {return}
        switch manager.authorizationStatus {
        case .notDetermined:break
        case .authorizedAlways:
            if !requested {requested=true;manager.requestLocation()}
        default:finish(.failure(WeatherIssue.denied))
        }
    }
    func locationManager(_ manager:CLLocationManager,didFailWithError error:Error) {
        finish(.failure((error as? CLError)?.code == .denied ? WeatherIssue.denied:WeatherIssue.locate))
    }
    func locationManager(_ manager:CLLocationManager,didUpdateLocations locations:[CLLocation]) {
        guard let last=locations.last,last.horizontalAccuracy>=0,last.horizontalAccuracy<=25_000,
              abs(last.timestamp.timeIntervalSinceNow)<600,
              let place=WeatherPlace(name:"Mac 附近",lat:last.coordinate.latitude,lon:last.coordinate.longitude)
        else {finish(.failure(WeatherIssue.locate));return}
        finish(.success(place))
    }
}
