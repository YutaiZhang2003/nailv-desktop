import SwiftUI

struct FlowerWeatherCard:View {
    let report:WeatherReport
    private var sky:Color {
        report.symbol.hasPrefix("sun") ? Color(light:0x995812,dark:0xf4cd76):Color(light:0x285773,dark:0xb0d7ec)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack(alignment:.firstTextBaseline,spacing:6) {
                Text(report.place).font(.system(size:15,weight:.semibold)).lineLimit(1)
                Spacer(minLength:2)
                Text(report.label).font(.system(size:12,weight:.medium)).fixedSize()
            }.foregroundColor(sky)
            if !report.region.isEmpty {
                Text(report.region).font(.system(size:11)).lineLimit(1).foregroundColor(.muted).padding(.top,-7)
            }
            HStack(spacing:10) {
                VStack(alignment:.leading,spacing:1) {
                    Text(report.temperature).font(.system(size:30,weight:.semibold,design:.rounded))
                        .lineLimit(1).minimumScaleFactor(0.72)
                    Text(report.conditions).font(.system(size:13,weight:.medium))
                }
                Spacer(minLength:0)
                Image(systemName:report.symbol)
                    .font(.system(size:38,weight:.medium)).symbolRenderingMode(.palette)
                    .foregroundStyle(sky,Color(light:0xca821b,dark:0xffcf77),sky)
                    .accessibilityHidden(true)
            }
            ViewThatFits(in:.horizontal) {
                HStack(spacing:9) {
                    if !report.range.isEmpty {Text(report.range);Text("·")}
                    Text(report.precipitation)
                }.fixedSize()
                VStack(alignment:.leading,spacing:2) {
                    if !report.range.isEmpty {Text(report.range)}
                    Text(report.precipitation)
                }
            }.font(.system(size:12,weight:.medium)).monospacedDigit().foregroundColor(.muted)
            if !report.advice.isEmpty {
                Text(report.advice).font(.system(size:13,weight:.medium)).fixedSize(horizontal:false,vertical:true)
                    .padding(.horizontal,10).padding(.vertical,7).frame(maxWidth:.infinity,alignment:.leading)
                    .foregroundColor(sky).background(sky.opacity(0.09),in:RoundedRectangle(cornerRadius:10))
            }
            HStack(spacing:3) {
                Text("当地更新 "+report.clock).monospacedDigit()
                Spacer(minLength:0)
                Link("Open-Meteo ↗",destination:URL(string:"https://open-meteo.com/")!)
                    .foregroundColor(sky)
            }.font(.system(size:11)).foregroundColor(.muted)
        }
        .foregroundColor(.ink).padding(15).frame(maxWidth:306,alignment:.leading)
        .background(LinearGradient(colors:[sky.opacity(0.105),Color.card],startPoint:.topTrailing,endPoint:.bottomLeading),
                    in:RoundedRectangle(cornerRadius:18))
        .overlay(RoundedRectangle(cornerRadius:18).stroke(sky.opacity(0.15)))
        .contextMenu {
            Button("复制天气") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(report.text,forType:.string)
            }
        }
    }
}

struct WeatherChooser:View {
    @ObservedObject var model:NailvButler
    let query:WeatherQuestion
    var phoneActive=false
    @Environment(\.dismiss) private var dismiss
    @State private var city=""
    @State private var places=[WeatherPlace]()
    @State private var notice:String?
    @State private var loading=false
    @State private var task:Task<Void,Never>?
    @FocusState private var typing:Bool

    private var selected:String {
        switch model.weather.source {
        case .device:return "正在跟随 Mac 位置"
        case .city(let place):return "常用城市 · "+place.label
        case nil:return "选一个地点，看看"+query.label+"的天气。"
        }
    }
    private func choose(_ source:FlowerWeather.Source?) {
        task?.cancel()
        model.selectWeather(source,question:query)
    }
    private func search() {
        guard !loading,!city.butlerTrimmed.isEmpty else {return}
        let input=city
        task?.cancel()
        loading=true;notice=nil;places=[]
        task=Task {
            defer {if !Task.isCancelled {loading=false}}
            do {
                let results=try await model.weather.search(input)
                guard !Task.isCancelled else {return}
                places=results
            } catch {
                if !Task.isCancelled {notice=(error as? WeatherIssue)?.message ?? WeatherIssue.unavailable.message}
            }
        }
    }

    var body:some View {
        VStack(alignment:.leading,spacing:15) {
            HStack {
                Label("天气地点",systemImage:"cloud.sun").font(.system(size:18,weight:.semibold))
                Spacer()
                Button("取消") {dismiss()}.keyboardShortcut(.cancelAction)
            }
            Text(selected).font(.system(size:13)).foregroundColor(.muted).lineLimit(2)
            Button {choose(.device)} label:{
                HStack(spacing:10) {
                    Image(systemName:"location.fill").frame(width:34,height:34).background(Color.sidebar,in:Circle())
                    VStack(alignment:.leading,spacing:4) {
                        Text("跟随 Mac 位置").font(.system(size:14,weight:.semibold))
                        Text("只在查询时定位，坐标取整到 0.1°。").font(.system(size:12)).foregroundColor(.muted)
                    }
                    Spacer()
                    Image(systemName:"chevron.right").font(.system(size:12))
                }.padding(12).background(Color.card,in:RoundedRectangle(cornerRadius:14))
            }.buttonStyle(.plain).foregroundColor(.moss)
            VStack(alignment:.leading,spacing:8) {
                Text("手动设置常用城市").font(.system(size:13,weight:.semibold))
                HStack {
                    TextField("输入城市名，例如上海",text:$city).focused($typing).onSubmit(search)
                        .onChange(of:city) { _ in task?.cancel();loading=false;notice=nil;places=[] }
                    if loading {ProgressView().controlSize(.small)}
                    Button("搜索") {search()}.disabled(city.butlerTrimmed.isEmpty || loading)
                }
                if let notice {Text(notice).font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)}
                if !places.isEmpty {
                    ScrollView {
                        VStack(spacing:5) {
                            ForEach(places) { place in
                                Button {choose(.city(place))} label:{
                                    HStack {
                                        Text(place.label).lineLimit(2).multilineTextAlignment(.leading)
                                        Spacer()
                                        Image(systemName:"plus.circle").foregroundColor(.moss)
                                    }.padding(9).background(Color.card,in:RoundedRectangle(cornerRadius:10))
                                }.buttonStyle(.plain).help("设为常用城市并查看天气")
                            }
                        }
                    }.frame(height:min(150,CGFloat(places.count)*44))
                }
            }
            Divider()
            if phoneActive {
                Text("微信可以查常用城市，不能获取 Mac 定位。")
                    .font(.system(size:12)).foregroundColor(.muted)
            }
            Text("城市名或粗略坐标会发给 Open-Meteo，不经过聊天模型。").font(.system(size:12))
                .foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            HStack(spacing:8) {
                Link("Open-Meteo",destination:URL(string:"https://open-meteo.com/")!)
                Link("GeoNames",destination:URL(string:"https://www.geonames.org/")!)
                Spacer()
                if model.weather.source != nil {Button("清除地点") {choose(nil)}.buttonStyle(.plain)}
            }.font(.system(size:12)).foregroundColor(.moss)
        }.padding(21).frame(width:364).fixedSize(horizontal:false,vertical:true)
            .background(Color.paper).foregroundColor(.ink)
            .onDisappear{task?.cancel()}
    }
}
