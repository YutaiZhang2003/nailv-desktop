import AppKit
import ServiceManagement
import SwiftUI

struct GardenUndo:View {
    @ObservedObject var history:GardenHistory
    let hidden:Bool
    var didUndo:()->Void
    @State private var review:GardenChange?
    @State private var failed=false
    var body:some View {
        Button {
            review=history.latest
        } label:{
            Image(systemName:"arrow.uturn.backward.circle").font(.system(size:17)).frame(width:25,height:25)
        }.buttonStyle(.plain).foregroundColor(.moss).disabled(history.latest==nil)
            .accessibilityLabel("撤销上一步").help("撤销最近一次日程或待办操作")
            .alert("撤销上一步？",isPresented:Binding(get:{review != nil},set:{if !$0 {review=nil}}),presenting:review){item in
                Button("取消",role:.cancel){}
                Button("确认撤销"){
                    if history.undo(item.id) {didUndo()} else {failed=true}
                }
            } message:{item in
                Text((item.phone ? "微信 · ":"Mac · ")+item.detail+(hidden ? "":"「"+item.title+"」")+"\n已发出的提醒无法收回。")
            }
            .alert("记录已变动，没有撤销。",isPresented:$failed){Button("知道了",role:.cancel){}}
    }
}

private struct BriefTimePicker:View {
    let edition:BriefEdition
    @Binding var minute:Int

    // DatePicker needs a Date. Use a fixed day and zone for editing only, so
    // a local time such as 02:30 is editable even on a daylight-saving jump.
    private func date(_ n:Int)->Date {
        Date(timeIntervalSinceReferenceDate:TimeInterval(n*60))
    }
    var body:some View {
        let selection=Binding<Date>(get:{date(minute)},set:{value in
            let n=Int(value.timeIntervalSinceReferenceDate/60)
            if edition.minutes.contains(n) {minute=n}
        })
        let limits=date(edition.minutes.lowerBound)...date(edition.minutes.upperBound-1)
        let restore="恢复 "+edition.defaultTime
        HStack(spacing:9) {
            if minute == edition.defaultMinute {
                Text("默认").foregroundColor(.muted)
            } else {
                Button(restore){minute=edition.defaultMinute}
                    .buttonStyle(.plain).foregroundColor(.moss)
                    .accessibilityLabel("将"+edition.title+"恢复到 "+edition.defaultTime)
            }
            DatePicker(edition.title+"时间",selection:selection,in:limits,displayedComponents:.hourAndMinute)
                .labelsHidden().datePickerStyle(.field).font(.body)
                .environment(\.locale,Locale(identifier:"zh_CN"))
                .environment(\.timeZone,TimeZone(secondsFromGMT:0)!)
                .help(edition == .morning ? "早报可选 00:00–11:59":"晚报可选 12:00–23:59")
        }.font(.system(size:12)).fixedSize()
    }
}

struct GardenSettingsView:View {
    @ObservedObject var model:FlowerSettings
    @State private var manage=false
    var delivery:BriefDelivery {BriefDelivery(model.prefs)}
    private func toggle(_ key:String,_ initial:Bool=false)->Binding<Bool>{
        Binding(get:{model.prefs.object(forKey:key) as? Bool ?? initial},set:{on in
            model.prefs.set(on,forKey:key);model.objectWillChange.send()
        })
    }
    private func row(_ edition:BriefEdition)->some View {
        let schedule=Binding(get:{delivery.schedule(edition)},set:{
            delivery.save($0,for:edition)
            model.objectWillChange.send()
        })
        return HStack(spacing:12){
            Image(systemName:edition.symbol).foregroundColor(edition == .morning ? .orange:.indigo).frame(width:21)
            VStack(alignment:.leading,spacing:4){
                Text(edition.title).fontWeight(.semibold)
                Text(edition == .morning ? "今日安排和未完成的待办":"今日完成的待办和明日安排").font(.system(size:12)).foregroundColor(.muted)
            }
            Spacer()
            BriefTimePicker(edition:edition,minute:schedule.minute)
            Button("查看"){model.seePaper(edition)}.accessibilityLabel("查看"+edition.title)
            Toggle("定时显示"+edition.title,isOn:schedule.enabled).labelsHidden().toggleStyle(.switch).controlSize(.small)
        }.frame(height:62)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13){
            HStack {
                Label("每天的两封小报",systemImage:"newspaper").fontWeight(.semibold).foregroundColor(.moss)
                Spacer()
                Button("重新打开向导…"){model.startGuide()}.buttonStyle(.plain).font(.system(size:12)).foregroundColor(.moss)
            }
            VStack(spacing:0){
                row(.morning)
                Divider()
                row(.evening)
                Divider()
                HStack {
                    Text("微信也收一份")
                    Spacer()
                    Button("连接设置"){model.page = .connections}.buttonStyle(.plain).foregroundColor(.moss)
                    Toggle("推送微信早晚报",isOn:Binding(get:{model.prefs.bool(forKey:BriefDelivery.phoneKey)},set:{model.briefPush($0)}))
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                        .disabled(!model.allowBriefPush() && !model.prefs.bool(forKey:BriefDelivery.phoneKey))
                }.frame(height:46)
            }.padding(.horizontal,14).background(Color.card,in:RoundedRectangle(cornerRadius:14))
            Text("跟随 Mac 当地时间，每期当天只发一次。唤醒时只补发当前时段。微信需开启提醒总开关、日历和待办同步及个人日历推送。直播仅在 Mac 展示。")
                .font(.system(size:12)).lineSpacing(2).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            VStack(spacing:0){
                HStack(spacing:12) {
                    Label("对话时让奶绿做动作",systemImage:"figure.wave")
                    Spacer()
                    Button("试一试"){model.testReaction()}.disabled(!toggle(BriefDelivery.reactionKey,true).wrappedValue)
                    Toggle("对话动作",isOn:toggle(BriefDelivery.reactionKey,true)).labelsHidden().toggleStyle(.switch).controlSize(.small)
                }.frame(height:47)
                Divider()
                HStack {
                    Label("AI、费用和记忆",systemImage:"lock.shield")
                    Spacer()
                    Button("查看与管理…"){model.privacyCenter()}
                }.frame(height:46)
                Divider()
                HStack {
                    Label("日程与待办备份",systemImage:"clock.arrow.circlepath")
                    Spacer()
                    Button("备份与恢复…"){manage=true}.disabled(model.archive==nil)
                }.frame(height:46)
            }.padding(.horizontal,14).background(Color.card,in:RoundedRectangle(cornerRadius:14))
            Text("暂停、安静待机或系统开启「减弱动态效果」时，不触发对话动作。")
                .font(.system(size:12)).foregroundColor(.muted)
        }.sheet(isPresented:$manage){
            if let store=model.archive {GardenBackupView(store:store,model:model)}
        }
    }
}

struct GardenDiagnosticView:View {
    @ObservedObject var model:FlowerSettings
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        let d=model.diagnostic()
        return VStack(alignment:.leading,spacing:15) {
            Label("微信连接诊断",systemImage:"message.fill").font(.system(size:19,weight:.semibold)).foregroundColor(.moss)
            VStack(alignment:.leading,spacing:9){
                Label(d.title,systemImage:d.healthy ? "checkmark.circle.fill":"info.circle.fill")
                    .font(.system(size:15,weight:.semibold)).foregroundColor(d.healthy ? .moss:.orange)
                Text(d.hint).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
            }.frame(maxWidth:.infinity,alignment:.leading).padding(15).background(Color.card,in:RoundedRectangle(cornerRadius:13))
            Text("本次运行的收发记录").fontWeight(.medium)
            if d.details.isEmpty { Text("暂无记录").foregroundColor(.muted) }
            ForEach(d.details,id:\.self){Text($0).font(.system(size:12)).monospacedDigit()}
            Text("这里不显示消息内容。诊断不会发送测试消息。微信接受请求后，实际送达仍需以手机为准。")
                .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("关闭"){dismiss()}.keyboardShortcut(.cancelAction)
                Spacer()
                if d.action != .none {
                    Button(d.action.rawValue){
                        dismiss()
                        DispatchQueue.main.async { if d.action == .manage {model.change(.weixin)} else {model.repair()} }
                    }.buttonStyle(.borderedProminent)
                }
            }
        }.padding(23).frame(width:416).foregroundColor(.ink).tint(.tintLeaf).background(Color.paper)
    }
}

struct GardenBackupView:View {
    @ObservedObject var store:GardenArchive
    @ObservedObject var model:FlowerSettings
    @Environment(\.dismiss) private var dismiss
    @State private var target:URL?
    @State private var summary=""
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            Label("日程与待办备份",systemImage:"externaldrive").font(.system(size:18,weight:.semibold)).foregroundColor(.moss)
            Text("首次升级和恢复前会在这台 Mac 留一份副本。包含个人日程、待办和日常提醒。文件含明文标题，请妥善保管。不会保存直播、聊天、偏好记忆、密钥或微信凭证。")
                .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("立即备份"){do {try store.backup()} catch {store.fail(error)}}.buttonStyle(.borderedProminent)
                Button("打开备份文件夹"){NSWorkspace.shared.open(store.root)}.disabled(store.files.isEmpty)
                Spacer()
                Button("刷新"){store.reload()}
            }
            ScrollView {
                VStack(alignment:.leading,spacing:8) {
                    if store.files.isEmpty {Text("还没有可恢复的备份。").foregroundColor(.muted).padding(10)}
                    ForEach(store.files){item in
                        HStack{
                            VStack(alignment:.leading,spacing:4){
                                Text(item.reason+" · "+item.date.formatted(date:.abbreviated,time:.standard)).fontWeight(.medium)
                                Text(item.summary).foregroundColor(.muted).font(.caption)
                            }
                            Spacer()
                            Button("恢复…"){
                                do {summary=try store.review(item.id);target=item.id} catch {store.fail(error)}
                            }
                        }.padding(11).background(Color.card,in:RoundedRectangle(cornerRadius:12))
                    }
                }.frame(maxWidth:.infinity,alignment:.leading)
            }.frame(height:202)
            if let notice=store.notice {Text(notice).font(.caption).foregroundColor(store.problem ? .red:.moss)}
            HStack{Spacer();Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)}
        }.padding(22).frame(width:452).foregroundColor(.ink).tint(.tintLeaf).background(Color.paper)
        .onAppear{store.reload()}
        .alert("恢复这一份备份？",isPresented:Binding(get:{target != nil},set:{if !$0 {target=nil}}),presenting:target){url in
            Button("取消",role:.cancel){}
            Button("备份当前数据并恢复",role:.destructive){do {try model.restoreBackup(url)} catch {store.fail(error)}}
        } message:{_ in Text(summary)}
    }
}

struct GardenWelcome:View {
    static let key="flower.welcome.v2"
    static let size=NSSize(width:526,height:472)
    @ObservedObject var model:FlowerSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let preview:WelcomeFrame?
    let finish:(Bool)->Void
    @State var step:Int
    @State private var morning:BriefSchedule
    @State private var evening:BriefSchedule
    @State private var reacts:Bool
    @State private var live:Bool
    @State private var request=false
    @State private var loginChoice:Bool?
    @State private var updateChoice:Bool?
    @State private var saving=false
    @State private var loginNotice:String?
    init(model:FlowerSettings,step:Int=0,preview:WelcomeFrame?=nil,finish:@escaping (Bool)->Void){
        self.preview=preview
        self.model=model;self.finish=finish;_step=State(initialValue:step)
        let b=BriefDelivery(model.prefs)
        _morning=State(initialValue:b.schedule(.morning))
        _evening=State(initialValue:b.schedule(.evening))
        _reacts=State(initialValue:model.prefs.object(forKey:BriefDelivery.reactionKey) as? Bool ?? true)
        _live=State(initialValue:model.live.automatic)
    }
    private var loginDetail:String {
        if !model.login.canChange {return model.login.label}
        if model.login == .approval && loginChoice != false {return model.login.label}
        return "登录后，奶绿桌宠和花店弹幕机会一起打开。"
    }
    private func option(_ icon:String,_ name:String,_ hint:String,_ binding:Binding<Bool>,note:String?=nil)->some View {
        HStack(spacing:12) {
            Image(systemName:icon).font(.system(size:16,weight:.medium)).foregroundColor(.moss)
                .frame(width:23).accessibilityHidden(true)
            Text(name).font(.system(size:15,weight:.medium))
            if let note {Text(note).foregroundColor(.muted).font(.system(size:14))}
            Spacer()
            Toggle(name,isOn:binding).labelsHidden().toggleStyle(.switch).controlSize(.small).accessibilityHint(hint)
        }.frame(height:46).padding(.horizontal,17).help(hint)
    }
    private var startupItems:some View {
        let loginNote:String? = {
            switch model.login {
            case .approval where loginChoice != false:return "待系统批准"
            case .install:return "请先移到应用程序"
            case .failed:return "请检查登录项"
            case .pending:return "读取中…"
            default:return nil
            }
        }()
        return VStack(spacing:0) {
            option("power","登录 Mac 时自动启动",loginDetail,Binding(
                get:{loginChoice ?? model.login.registered},
                set:{loginChoice = $0 == model.login.registered ? nil : $0}),note:loginNote)
                .disabled(model.changing || !model.login.canChange)
            Divider().padding(.leading,52).padding(.trailing,17)
            option("arrow.triangle.2.circlepath","自动检查新版本",
                 model.updates == nil ? "请打开完整的「花店桌宠与弹幕机」应用。" :
                 "每天检查一次 GitHub 正式版，有更新时提醒你下载。",Binding(
                    get:{updateChoice ?? model.updates?.automatic ?? false},
                    set:{updateChoice = $0 == model.updates?.automatic ? nil : $0}))
                .disabled(model.updates == nil)
            Divider().padding(.leading,52).padding(.trailing,17)
            option("figure.wave","让奶绿回应对话","记好日程就翻开手账，做完待办会开心地小跳。",$reacts)
        }.background(Color.card,in:RoundedRectangle(cornerRadius:16))
            .padding(.horizontal,22).frame(height:167)
    }
    private func item(_ icon:String,_ title:String,_ detail:String,toggle:Binding<Bool>?=nil,clock:BriefTimePicker?=nil)->some View {
        HStack(spacing:13) {
            Image(systemName:icon).font(.system(size:17,weight:.medium)).foregroundColor(.moss)
                .frame(width:36,height:36).background(Color.sidebar,in:Circle())
            VStack(alignment:.leading,spacing:4){
                Text(title).font(.system(size:16,weight:.semibold))
                Text(detail).font(.system(size:14)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:0)
            if let clock {clock}
            if let toggle {
                Toggle(title,isOn:toggle).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
        }.padding(.horizontal,15).frame(minHeight:79).background(Color.card,in:RoundedRectangle(cornerRadius:15))
    }
    private func save(){
        guard !saving else {return}
        saving=true
        let delivery=BriefDelivery(model.prefs)
        delivery.save(morning,for:.morning)
        delivery.save(evening,for:.evening)
        model.prefs.set(reacts,forKey:BriefDelivery.reactionKey)
        model.live.setAutomatic(live)
        model.refresh()
        model.saveStartup(loginChoice:loginChoice,updateChoice:updateChoice){notice in
            if let notice {loginNotice=notice} else {finish(request)}
        }
    }
    var body:some View {
        VStack(spacing:0) {
            if step==0 {
                WelcomeTour(avatar:model.avatar,preview:preview,reduce:reduceMotion)
                startupItems
            } else {
                HStack(spacing:15){
                    FlowerAvatar(image:model.avatar,size:58)
                    Text(step==1 ? "要开启花店早晚报吗？" : "连接由你决定")
                        .font(.system(size:23,weight:.bold))
                    Spacer()
                }.padding(.horizontal,24).frame(height:104).background(Color.sidebar)
                VStack(alignment:.leading,spacing:11) {
                    if step==1 {
                        item("sun.max",BriefEdition.morning.title,"今天的日程和待办",toggle:$morning.enabled,
                             clock:BriefTimePicker(edition:.morning,minute:$morning.minute))
                        item("moon.stars",BriefEdition.evening.title,"今日回顾和明日安排",toggle:$evening.enabled,
                             clock:BriefTimePicker(edition:.evening,minute:$evening.minute))
                        item("play.rectangle","每日同步直播日历","从 LAPLACE 获取档期，仅在 Mac 提醒",toggle:$live)
                    } else {
                        item("lock.shield","接入聊天窗口","下一步授权查看 ChatGPT 和 Claude 的任务状态",toggle:$request)
                        item("message","微信私聊","在「连接与授权」扫码，只回复绑定人")
                        item("sparkles","AI 聊天","自备密钥，消息和相关记忆会发给模型，按量计费")
                    }
                }.padding(.horizontal,22).frame(height:303)
            }
            Divider()
            HStack {
                Button("跳过设置"){finish(false)}.buttonStyle(.plain).foregroundColor(.muted)
                Spacer()
                if step>0 {Button("上一步"){step-=1}}
                Button(saving ? "正在保存…" : step==2 ? (request ? "继续授权":"完成设置"):"下一步"){
                    if step==2 {save()} else {step+=1}
                }.buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
                    .disabled(step==2 && loginChoice != nil && model.changing)
            }.overlay(alignment:.leading){
                HStack(spacing:5){ForEach(0..<3){i in Capsule().fill(Color.moss.opacity(i==step ? 1:0.23)).frame(width:i==step ? 18:6,height:6)}}
                    .padding(.leading,104)
            }.padding(.horizontal,24).frame(height:64)
        }.frame(width:Self.size.width,height:Self.size.height).background(Color.paper).foregroundColor(.ink).tint(.tintLeaf)
            .disabled(saving)
            .onAppear {model.readLogin(.status)}
            .alert("登录 Mac 时自动启动",isPresented:Binding(get:{loginNotice != nil},set:{if !$0 {loginNotice=nil}}),presenting:loginNotice){_ in
                if !request && model.login == .approval && model.loginError == nil {
                    Button("打开系统登录项"){finish(false); SMAppService.openSystemSettingsLoginItems()}
                    Button("稍后",role:.cancel){finish(false)}
                } else {
                    Button("知道了"){finish(request)}
                }
            } message:{Text($0)}
    }
}
