import SwiftUI
import ServiceManagement

extension Color {
    static let moss = Color(light:0x45683c, dark:0xb8d493)
    static let tintLeaf = Color(red:0.31,green:0.47,blue:0.23)
    static let paper = Color(light:0xfafaf6,dark:0x23251f)
    static let card = Color(light:0xffffff,dark:0x30332c)
    static let sidebar = Color(light:0xeff2e6,dark:0x292e24)
    static let ink = Color(light:0x292f24,dark:0xeff1e8)
    static let muted = Color(light:0x62695d,dark:0xb9bfaf)

    init(light: Int, dark: Int) {
        self.init(nsColor:NSColor(name:nil) { look in
            let h = look.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed:CGFloat(h >> 16)/255, green:CGFloat((h >> 8) & 255)/255,
                           blue:CGFloat(h & 255)/255, alpha:1)
        })
    }
}

struct FlowerAvatar: View {
    let image: NSImage?
    let size: CGFloat
    var body: some View {
        ZStack(alignment:.top) {
            Color(light:0xe3e8c6,dark:0x5d6546)
            if let image {
                Image(nsImage:image).resizable().frame(width:size*1.32,height:size*2.31)
                    .offset(y:-size*0.06)
            } else {
                Image(systemName:"leaf.fill").font(.title).foregroundColor(.moss).padding()
            }
        }
        .frame(width:size,height:size,alignment:.top)
        .clipShape(Circle()).overlay(Circle().stroke(Color.card,lineWidth:2))
        .accessibilityHidden(true)
    }
}

struct Garden: View {
    // A small botanical ornament drawn at the window's display resolution.
    var body: some View {
        Canvas { c, size in
            let x = size.width * 0.52, bottom = size.height
            func stem(_ offset: CGFloat, _ h: CGFloat, _ r: CGFloat) {
                let tip = CGPoint(x:x+offset,y:bottom-h)
                var p = Path()
                p.move(to:CGPoint(x:x,y:bottom+4))
                p.addQuadCurve(to:tip, control:CGPoint(x:x+offset*0.24,y:bottom-h*0.77))
                c.stroke(p,with:.color(.moss.opacity(0.55)),lineWidth:1.25)
                var flower = c
                flower.translateBy(x:tip.x,y:tip.y)
                for _ in 0..<6 {
                    flower.fill(Path(ellipseIn:CGRect(x:-r*0.42,y:-r*1.25,width:r*0.84,height:r*1.13)),
                                with:.color(Color(light:0xfffffc,dark:0xd3d2b4)))
                    flower.rotate(by:.degrees(60))
                }
                flower.fill(Path(ellipseIn:CGRect(x:-r/3,y:-r/3,width:r*2/3,height:r*2/3)),
                            with:.color(Color(red:0.88,green:0.66,blue:0.24)))
            }
            stem(-36,49,10); stem(12,74,14); stem(49,39,7)
            for (a,h) in [(-1.2,52.0),(-0.92,33),(-0.36,63),(0.62,54),(1.18,56)] {
                var leaf = c
                leaf.translateBy(x:x,y:bottom+2)
                leaf.rotate(by:.radians(a))
                var p = Path()
                p.move(to:.zero)
                p.addQuadCurve(to:CGPoint(x:0,y:-h),control:CGPoint(x:15,y:-h/2))
                p.addQuadCurve(to:.zero,control:CGPoint(x:-13,y:-h/2))
                leaf.fill(p,with:.color(.moss.opacity(a < 0 ? 0.29 : 0.42)))
            }
        }.frame(height:100).accessibilityHidden(true)
    }
}

struct SettingsView: View {
    static let size = NSSize(width:734,height:552)
    @ObservedObject var model: FlowerSettings
    @State private var diagnosing=false

    var body: some View {
        HStack(spacing:0) {
            VStack(spacing:0) {
                FlowerAvatar(image:model.avatar,size:62).padding(.top,43)
                Text("花店设置").font(.system(size:17,weight:.semibold)).padding(.top,10)
                if let checker = model.updates {
                    Text("v\(checker.installed.description)").font(.system(size:12,design:.rounded))
                        .foregroundColor(.muted).padding(.top,3)
                }
                VStack(spacing:5) {
                    ForEach(FlowerPage.allCases) { page in
                        let selected = page == model.page
                        Button {
                            model.page = page
                            model.refresh()
                            if page == .general { model.updates?.acknowledge(); model.dismissHint() }
                        } label: {
                            HStack(spacing:11) {
                                Image(systemName:page.symbol).frame(width:21)
                                Text(page.title)
                                Spacer(minLength:0)
                                if page == .general, let checker = model.updates { UpdateDot(checker:checker) }
                            }.padding(.horizontal,14).frame(height:38)
                            .font(.system(size:14,weight:selected ? .semibold : .medium))
                            .foregroundColor(selected ? .white : .ink)
                            .background(RoundedRectangle(cornerRadius:10).fill(selected ? Color.tintLeaf : .clear))
                            .contentShape(Rectangle())
                        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }.padding(.horizontal,13).padding(.top,17)
                Spacer(minLength:4)
                Garden()
            }.frame(width:178).frame(maxHeight:.infinity).background(Color.sidebar)
            Divider().opacity(0.45)
            VStack(alignment:.leading,spacing:0) {
                HStack {
                    Text(model.page.title).font(.system(size:23,weight:.bold))
                    Spacer(minLength:4)
                    if model.page == .pet && model.characters.count > 1 {
                        if let current = model.selectedPet {
                            Text(current).font(.system(size:13)).foregroundColor(.muted)
                        }
                        Button { model.change(.choosePet) } label: {
                            Label("选择桌宠…",systemImage:"person.2")
                        }.buttonStyle(.bordered)
                    }
                    if model.page == .calendar || model.page == .schedule {
                        GardenUndo(history:model.calendar.history,hidden:model.prefs.bool(forKey:"privacy")) {model.change(.changedSchedule)}
                        CalendarZoneLabel(diary:model.calendar)
                    }
                }.padding(.top,38).padding(.bottom,19)
                switch model.page {
                case .general: general
                case .pet: pet
                case .board: board
                case .schedule: schedule
                case .calendar: FlowerCalendarView(model:model,diary:model.calendar)
                case .connections: connections
                case .desk: GardenSettingsView(model:model)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,28).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
        }.frame(width:Self.size.width,height:Self.size.height)
        .font(.system(size:14)).foregroundColor(.ink).tint(.tintLeaf).background(Color.paper)
        .ignoresSafeArea(.container,edges:.top)
        .environment(\.locale,Locale(identifier:"zh_CN"))
        .sheet(isPresented:$diagnosing){GardenDiagnosticView(model:model)}
    }

    private var general: some View {
        Group {
            SectionTitle("启动", "power")
            Card {
                Line(title:"登录 Mac 时启动", note:model.loginError ?? model.login.label, height:69) {
                    Switch("登录 Mac 时启动", isOn:Binding(
                        get:{ model.login.registered },
                        set:{ model.readLogin($0 ? .enable : .disable) }))
                        .disabled(model.changing || !model.login.canChange)
                }
                if [.approval,.failed].contains(model.login) || model.loginError != nil {
                    Divider()
                    HStack {
                        Button("打开系统登录项") { SMAppService.openSystemSettingsLoginItems() }
                        Spacer()
                        Button("重新读取") { model.readLogin(.status) }.disabled(model.changing)
                    }.padding(.vertical,10)
                }
            }
            if let checker = model.updates {
                UpdatesView(checker:checker)
            } else {
                Footnote("请打开完整的「花店桌宠与弹幕机」应用来管理登录项和检查更新。")
            }
        }
    }
    private func petIndex(_ key: PetOption) -> Binding<Int> {
        Binding(get:{ model.petIndex(key) },set:{ model.setPet(key,$0) })
    }
    private func petToggle(_ label: String, _ key: PetOption) -> some View {
        Switch(label,isOn:Binding(get:{ model.petFlag(key) },set:{ model.setPet(key,$0) }))
    }
    private var pet: some View {
        let natural = model.petIndex(.idleMode) == 0
        let random = model.petFlag(.randomActions)
        return Group {
            SectionTitle("外观与互动", "leaf")
            Card {
                Line(title:"显示大小") {
                    Picker("显示大小",selection:petIndex(.petSize)) {
                        Text("小号").tag(0); Text("标准").tag(1); Text("大号").tag(2); Text("特大").tag(3)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:263)
                }
                Divider()
                Line(title:"保持置顶") { petToggle("保持置顶",.keepOnTop) }
                Divider()
                Line(title:"视线跟随鼠标") { petToggle("视线跟随鼠标",.followPointer) }
                Divider()
                Line(title:"鼠标穿透",note:"开启后仍可从菜单栏的叶子进入设置。",height:56) {
                    petToggle("鼠标穿透",.clickThrough)
                }
            }
            SectionTitle("待机", "moon.stars").padding(.top,19)
            Card {
                Line(title:"待机方式") {
                    Picker("待机方式",selection:petIndex(.idleMode)) {
                        Text("自然待机").tag(0); Text("持续摇头").tag(1); Text("安静待机").tag(2)
                    }.labelsHidden().pickerStyle(.segmented).frame(width:263)
                }
                Divider()
                Line(title:"随机做日常动作") {
                    petToggle("随机做日常动作",.randomActions).disabled(!natural)
                }
                Divider()
                Line(title:"偶尔播放场景",note:!natural ? "选择「自然待机」后可用。" : !random ? "请先开启随机日常动作。" : "每隔两三个日常动作，随机播放一幕。",height:56) {
                    petToggle("偶尔播放场景",.mixScenes).disabled(!natural || !random)
                }
            }
            FooterButton("显示桌宠","leaf.fill") { model.change(.showPet) }
        }
    }
    private func boardToggle(_ label: String, _ key: BoardOption) -> some View {
        Switch(label,isOn:Binding(get:{model.prefs.bool(forKey:key.rawValue)},set:{model.change(.flag(key,$0))}))
    }
    private var board: some View {
        Group {
            SectionTitle("任务与完成卡", "pin")
            Card {
                Line(title:"任务来源") {
                    Picker("任务来源",selection:Binding(get:{model.prefs.integer(forKey:"taskSources")},
                                                      set:{model.change(.source($0))})) {
                        ForEach(SourceFilter.allCases,id:\.rawValue) { Text($0.label).tag($0.rawValue) }
                    }.labelsHidden().frame(width:271)
                }
                Divider()
                Line(title:"Super Chat 置顶") { boardToggle("Super Chat 置顶",.pinCompleted) }
                Divider()
                Line(title:"完成后保留") {
                    Picker("完成后保留",selection:Binding(get:{model.prefs.integer(forKey:"retentionMinutes")},
                                                        set:{model.change(.retention($0))})) {
                        ForEach(Retention.allCases,id:\.rawValue) { Text($0.title).tag($0.rawValue) }
                    }.labelsHidden().frame(width:131)
                }
            }
            SectionTitle("窗口与隐私", "macwindow").padding(.top,19)
            Card {
                Line(title:"隐藏会话和日历标题") { boardToggle("隐藏会话和日历标题",.privacy) }
                Divider()
                Line(title:"空闲时自动隐藏") { boardToggle("空闲时自动隐藏",.idleHidden) }
                Divider()
                Line(title:"收起任务列表") { boardToggle("收起任务列表",.fold) }
                Divider()
                Line(title:"不透明度") {
                    Picker("不透明度",selection:Binding(get:{model.prefs.integer(forKey:"alpha")},
                                                      set:{model.change(.alpha($0))})) {
                        ForEach([70,85,100],id:\.self) { Text("\($0)%").tag($0) }
                    }.labelsHidden().pickerStyle(.segmented).frame(width:204)
                }
            }
            FooterButton("移到桌宠旁边","arrow.up.left.and.down.right.and.arrow.up.right.and.down.left") { model.change(.position) }
        }
    }
    private var schedule: some View {
        let schedule = model.schedule
        return Group {
            SectionTitle("五项日程", "clock")
            Card {
                ForEach(Activity.allCases,id:\.rawValue) { kind in
                    if kind != Activity.allCases.first { Divider() }
                    HStack(spacing:14) {
                        VStack(alignment:.leading,spacing:3) {
                            Text(kind.spec.title).fontWeight(.medium)
                            Text(kind.frequency).font(.system(size:12)).foregroundColor(.muted)
                        }
                        Spacer()
                        DatePicker(kind.spec.title,selection:Binding(
                            get:{schedule[kind].scheduled(on:Date())},
                            set:{model.setTime(kind,to:$0)}), displayedComponents:.hourAndMinute)
                            .labelsHidden().environment(\.timeZone,ReminderSchedule.calendar.timeZone)
                            .fixedSize()
                        Button("预览") {model.change(.preview(kind))}.controlSize(.small)
                            .accessibilityLabel("预览" + kind.spec.title)
                        Switch(kind.spec.title,isOn:Binding(get:{schedule[kind].enabled},
                                                           set:{model.setReminder(kind,on:$0)}))
                    }.frame(height:54)
                }
            }.disabled(schedule.readOnly).alert("这个时间已有其他提醒",isPresented:$model.timeConflict) {
                Button("知道了") { model.refresh() }
            } message: { Text("已保留原时间，请选择其他时间。") }
            Card {
                Line(title:"提醒时挥手") {
                    Switch("提醒时挥手",isOn:Binding(get:{schedule.wave},set:{ on in
                        if on != schedule.wave { schedule.toggleWave(); model.change(.changedSchedule) }
                    }))
                }
            }.padding(.top,15).disabled(schedule.readOnly)
            Footnote(schedule.readOnly ? "日常提醒格式无法读取，已保留原记录并暂停修改。":"按 Mac 本地时间提醒。修改时间后需单独开启。预览仅在弹幕机显示。")
        }
    }
    private var connections: some View {
        let wx=model.weixinOptions()
        return Group {
            SectionTitle("聊天窗口", "lock.shield")
            Card {
                Line(title:"ChatGPT",note:"普通聊天",height:57) { StatusLabel(model.clientStatus(.gpt)) }
                Divider()
                Line(title:"Claude",note:"普通聊天与云端 Cowork",height:57) { StatusLabel(model.clientStatus(.chat)) }
                Divider()
                Line(title:"窗口访问权限",height:51) {
                    Button("管理授权…") { model.change(.access) }
                }
            }
            Footnote("Codex 和本地 Cowork 无需窗口授权。只在你选择后才会向系统申请权限。")
            SectionTitle("微信小管家", "message").padding(.top,16)
            Card {
                Line(title:"微信 ClawBot",note:model.weixinStatus(),height:55) {
                    Button("诊断"){diagnosing=true}
                    Button("管理微信…") { model.change(.weixin) }
                }
                Divider()
                Line(title:"微信可查改日历和待办",height:40) {
                    Switch("微信可查改日历和待办",isOn:Binding(get:{model.weixinOptions().sync},
                        set:{model.change(.shareWithWeixin($0))})).disabled(!wx.bound && !wx.sync)
                }
                Divider()
                Line(title:"推送个人日历提醒",height:40) {
                    Switch("推送个人日历提醒",isOn:Binding(get:{model.weixinOptions().calendar},
                        set:{model.change(.pushCalendar($0))})).disabled(!wx.sync || !wx.bound)
                }
            }
            Footnote(wx.calendar && !wx.push ? "微信推送已暂停。在「管理微信」打开提醒总开关即可恢复。" :
                "本人私聊发「帮助」查用法。微信 AI 在小管家「记忆」管理。直播仅在 Mac 提醒。")
        }
    }
}

private struct UpdateDot: View {
    @ObservedObject var checker: UpdateCheck
    var body: some View {
        if checker.newer != nil {
            Circle().fill(Color.orange).frame(width:7,height:7).accessibilityLabel("有新版本")
        }
    }
}

private struct UpdatesView: View {
    @ObservedObject var checker: UpdateCheck
    private var subtitle: String {
        if checker.running { return "正在向 GitHub 查询正式版…" }
        if let error = checker.error { return error }
        if let newer = checker.newer { return newer.title.isEmpty ? "可前往 GitHub 查看更新说明。" : newer.title }
        if let latest = checker.release?.version {
            return latest == checker.installed ? "已是最新正式版" : "GitHub 最新正式版为 v\(latest)，当前版本更新。"
        }
        return "检查 GitHub 上的最新正式版。"
    }
    var body: some View {
        Group {
            SectionTitle("软件更新", "arrow.triangle.2.circlepath").padding(.top,22)
            Card {
                Line(title:"自动检查更新", note:"弹幕机运行时每天检查一次，发现新版时弹出提示。",height:66) {
                    Switch("自动检查更新",isOn:Binding(get:{checker.automatic},set:{checker.setAutomatic($0)}))
                }
                Divider()
                Line(title:"当前版本  v" + checker.installed.description,note:subtitle,height:79) {
                    HStack {
                        if checker.running { ProgressView().controlSize(.small) }
                        Button("检查更新") { checker.check(manual:true) }.disabled(checker.running)
                    }
                }
                if let upgrade = checker.newer {
                    Divider()
                    Line(title:"可更新到 " + upgrade.tag,height:53) {
                        Button("查看更新与下载 ↗") {
                            checker.acknowledge()
                            NSWorkspace.shared.open(upgrade.page)
                        }.buttonStyle(.borderedProminent)
                    }
                }
            }
            HStack {
                Text(checker.lastSuccess.map { "上次成功检查  " + DateFormatter.localizedString(from:$0,dateStyle:.short,timeStyle:.short) } ?? "尚未检查")
                    .font(.system(size:12)).foregroundColor(.muted)
                Spacer()
                Button("GitHub 发布页 ↗") { NSWorkspace.shared.open(FlowerRelease.releases) }
                    .buttonStyle(.plain).foregroundColor(.moss).font(.system(size:12,weight:.medium))
            }.padding(.horizontal,3).padding(.top,13)
            Footnote("只获取公开版本信息。下载与安装由你决定。")
        }
    }
}

struct ReleaseHint: View {
    let release: FlowerRelease
    let avatar: NSImage?
    let show: () -> Void
    let close: () -> Void
    var body: some View {
        HStack(spacing:14) {
            FlowerAvatar(image:avatar,size:52)
            VStack(alignment:.leading,spacing:9) {
                Text("花店有新版本  " + release.tag).font(.system(size:15,weight:.semibold)).lineLimit(1)
                HStack(spacing:11) {
                    Button("查看更新",action:show).buttonStyle(.borderedProminent)
                    Button("稍后",action:close).buttonStyle(.plain)
                }.controlSize(.small)
            }
            Spacer(minLength:0)
        }.padding(.horizontal,19).frame(width:340,height:96).tint(.tintLeaf)
            .background(RoundedRectangle(cornerRadius:17).fill(Color.sidebar))
            .overlay(RoundedRectangle(cornerRadius:17).stroke(Color.moss.opacity(0.18)))
    }
}

private struct Card<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment:.leading,spacing:0,content:content)
            .padding(.horizontal,16).padding(.vertical,3)
            .background(RoundedRectangle(cornerRadius:13).fill(Color.card))
            .overlay(RoundedRectangle(cornerRadius:13).stroke(Color.moss.opacity(0.14)))
    }
}
private struct Line<Content: View>: View {
    var title: String
    var note: String? = nil
    var height: CGFloat = 43
    @ViewBuilder var content: () -> Content
    var body: some View {
        HStack(spacing:12) {
            VStack(alignment:.leading,spacing:4) {
                Text(title).fontWeight(.medium)
                if let note { Text(note).font(.system(size:12)).foregroundColor(.muted).lineLimit(2).fixedSize(horizontal:false,vertical:true) }
            }
            Spacer(minLength:0)
            content().fixedSize()
        }.frame(height:height)
    }
}
private struct Switch: View {
    let title: String
    @Binding var isOn: Bool
    init(_ title: String, isOn: Binding<Bool>) { self.title = title; self._isOn = isOn }
    var body: some View {
        Toggle(title,isOn:$isOn).labelsHidden().toggleStyle(.switch).controlSize(.small)
    }
}
private struct SectionTitle: View {
    let text: String, image: String
    init(_ text: String, _ image: String) { self.text = text; self.image = image }
    var body: some View {
        Label(text,systemImage:image).font(.system(size:13,weight:.semibold)).foregroundColor(.moss)
            .padding(.leading,3).padding(.bottom,8)
    }
}
private struct Footnote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size:12)).foregroundColor(.muted).lineSpacing(3)
            .fixedSize(horizontal:false,vertical:true).padding(.top,12).padding(.horizontal,3)
    }
}
private struct FooterButton: View {
    let text: String, icon: String
    let action: () -> Void
    init(_ text: String,_ icon: String, action: @escaping () -> Void) {
        self.text = text; self.icon = icon; self.action = action
    }
    var body: some View {
        Button(action:action) {Label(text,systemImage:icon)}
            .buttonStyle(.plain).font(.system(size:13,weight:.medium))
            .foregroundColor(.moss).padding(.top,13).padding(.leading,3)
    }
}
private struct StatusLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.system(size:12,weight:.medium)).foregroundColor(.moss)
            .padding(.horizontal,10).padding(.vertical,5).background(Capsule().fill(Color.sidebar))
    }
}
