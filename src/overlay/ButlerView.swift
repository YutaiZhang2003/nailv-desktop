import SwiftUI
import AppKit

@MainActor final class ButlerPanel:NSObject, NSWindowDelegate {
    let model:NailvButler
    private let cloud:FlowerChat
    private let avatar:NSImage?
    private let openCalendar:()->Void
    private var window:NSWindow?
    init(model:NailvButler,avatar:NSImage?,cloud:FlowerChat?=nil,openCalendar:@escaping ()->Void) {
        self.model=model
        self.cloud=cloud ?? FlowerChat()
        self.avatar=avatar
        self.openCalendar=openCalendar
    }
    func show(on display:NSScreen? = nil) {
        model.refresh()
        if window == nil {
            FlowerEditing.shared.install()
            let content = ButlerView(model:model,todos:model.todos,avatar:avatar,openCalendar:openCalendar,cloud:cloud)
            let host = NSHostingView(rootView:content)
            host.sizingOptions=[]
            if #available(macOS 13.3,*) { host.safeAreaRegions=[] }
            let size=NSSize(width:434,height:606)
            let panel=NSWindow(contentRect:NSRect(origin:.zero,size:size),
                styleMask:[.titled,.closable,.miniaturizable,.resizable,.fullSizeContentView],
                backing:.buffered,defer:false)
            panel.title="奶绿小管家"
            panel.collectionBehavior=[.moveToActiveSpace,.fullScreenAuxiliary]
            panel.titlebarAppearsTransparent=true
            panel.titleVisibility = .hidden
            panel.isReleasedWhenClosed=false
            panel.isMovableByWindowBackground=true
            panel.contentView=host
            panel.setContentSize(size)
            panel.contentMinSize=NSSize(width:396,height:510)
            panel.delegate=self
            panel.center()
            window=panel
        }
        guard let window else {return}
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        NSApp.activate(ignoringOtherApps:true)
        window.deminiaturize(nil)
        if let screen=display ?? NSScreen.main { window.revealOnDisplay(screen) }
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
        model.focusRequest += 1
    }
    func windowWillClose(_ notification:Notification) {
        window=nil
        cloud.closeWindow()
        model.clear()
    }
}

struct ButlerView:View {
    @ObservedObject var model:NailvButler
    @ObservedObject var todos:GardenTodos
    let avatar:NSImage?
    let openCalendar:()->Void
    @ObservedObject var cloud:FlowerChat
    @State var listMode=false
    // A mode switch changes the send destination, never the editor or its draft.
    @State private var input=""
    @State var aiMode=false
    @State private var organize=false
    @State private var options=false
    @State private var lookup=false
    @State private var choosingTone=false
    @State private var planning:FlowerPlanSeed?
    @State private var showMemory=false
    @State private var memoryNotice:String?
    @State private var confirmClear=false
    @State private var finished=false
    @State private var removing:GardenTodo?
    @FocusState private var inputFocus:Bool
    @StateObject private var voice=ButlerVoice()

    private var header:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:11) {
                FlowerAvatar(image:avatar,size:48)
                VStack(alignment:.leading,spacing:3) {
                    Text("奶绿小管家").font(.system(size:18,weight:.bold))
                    Text(model.diary.zoneLabel)
                        .font(.system(size:12)).foregroundColor(.muted).lineLimit(1)
                }
                Spacer(minLength:4)
                if model.hotKeyAvailable {
                    Text("⌃⇧N").font(.system(size:12,weight:.medium)).padding(.vertical,4).padding(.horizontal,7)
                        .foregroundColor(.moss).background(Color.card,in:RoundedRectangle(cornerRadius:6))
                        .help("Control + Shift + N 打开对话")
                }
                Button {showMemory=true} label:{
                    Label("记忆",systemImage:"book.closed")
                        .font(.system(size:12,weight:.semibold)).fixedSize()
                        .padding(.horizontal,9).frame(height:32).background(Color.card,in:Capsule())
                }.buttonStyle(.plain).foregroundColor(.moss).disabled(voice.active)
                    .help("查看长期记忆、管理微信 AI 和最近 6 轮对话")
                Button(action:openCalendar) {
                    Image(systemName:"calendar").font(.system(size:17,weight:.medium))
                        .frame(width:34,height:34).background(Color.card,in:Circle())
                }.buttonStyle(.plain).foregroundColor(.moss).help("打开花店日历").accessibilityLabel("打开花店日历")
            }
            HStack(spacing:12) {
                tab(false,"对话","bubble.left.and.text.bubble.right")
                tab(true,"待办","checklist")
                if !listMode {
                    Button {planning=FlowerPlanSeed(text:input)} label:{
                        Label("智能排程",systemImage:"calendar.badge.clock")
                            .font(.system(size:13,weight:.medium)).fixedSize()
                    }.buttonStyle(.plain).foregroundColor(.moss).disabled(voice.active)
                        .help("在本机查日程、找空档或改期。只有点「AI 解析」才会调用模型。")
                }
                Spacer(minLength:0)
                GardenUndo(history:model.diary.history,hidden:model.diary.hidesTitles) { model.onRoutineChange?() }
                    .disabled(voice.active || model.inProgress)
                if !listMode && (!model.lines.isEmpty || !cloud.lines.isEmpty) && !voice.active {
                    Button {confirmClear=true} label:{ Image(systemName:"trash").frame(width:22,height:24) }.accessibilityLabel("清空对话")
                    .buttonStyle(.plain).font(.system(size:12)).foregroundColor(.muted).help("清空当前对话和两端共享的 AI 上下文，保留长期记忆、日程和待办。微信原消息不会删除。")
                }
            }
        }
        .padding(.horizontal,20).padding(.top,32)
        .background(LinearGradient(colors:[Color.sidebar,Color.sidebar.opacity(0.45)],startPoint:.topLeading,endPoint:.bottomTrailing))
    }
    private func tab(_ list:Bool,_ text:String,_ icon:String) -> some View {
        Button {
            if list && voice.active { voice.cancel() }
            listMode=list
            inputFocus = !list
        } label:{
            HStack(spacing:5) {
                Image(systemName:icon)
                Text(text)
                if list {
                    Text("\(todos.pending.count)").font(.system(size:12,weight:.semibold,design:.rounded))
                        .padding(.horizontal,7).padding(.vertical,2).background(Color.moss.opacity(0.11),in:Capsule())
                }
            }
            .font(.system(size:14,weight:listMode==list ? .semibold:.regular))
            .foregroundColor(listMode==list ? .moss:.muted).frame(height:36)
            .overlay(alignment:.bottom) {
                if listMode==list { Capsule().fill(Color.moss).frame(height:3) }
            }
        }.buttonStyle(.plain).accessibilityAddTraits(listMode==list ? .isSelected:[])
    }
    private func fillExample(_ text:String) {
        guard !voice.active && !model.inProgress && input.isEmpty else {return}
        voice.cancel()
        selectMode(false)
        input=text
        listMode=false
        inputFocus=true
    }
    private func example(_ text:String, _ symbol:String, preset:DayPreset? = nil) -> some View {
        Button { fillExample(preset?.tomorrow ?? text) } label: {
            HStack(spacing:12) {
                Image(systemName:symbol).font(.system(size:15,weight:.medium)).foregroundColor(.moss)
                    .frame(width:33,height:33).background(Color.sidebar,in:Circle())
                VStack(alignment:.leading,spacing:3) {
                    Text(text).font(.system(size:14,weight:preset == nil ? .regular:.semibold))
                    if let preset { Text("明天 " + preset.clock).font(.system(size:12)).monospacedDigit().foregroundColor(.muted) }
                }
                Spacer(minLength:0)
                if preset == nil { Image(systemName:"pencil").foregroundColor(.muted) }
            }
            .padding(.vertical,10).padding(.horizontal,13)
            .background(Color.card,in:RoundedRectangle(cornerRadius:15))
            .overlay(RoundedRectangle(cornerRadius:15).stroke(Color.moss.opacity(0.12)))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(!input.isEmpty || voice.active || model.inProgress)
    }
    private var intro:some View {
        VStack(alignment:.leading,spacing:10) {
            Label("今天想让我记点什么？",systemImage:"leaf.fill")
                .font(.system(size:18,weight:.semibold)).foregroundColor(.moss)
            Text("选一句改一改，也可以打字或点麦克风说话。")
                .foregroundColor(.muted).font(.system(size:13)).padding(.bottom,8)
            HStack(spacing:10) {
                ForEach([DayPreset.startWork,DayPreset.finishWork]) { preset in
                    example(preset.title,preset.symbol,preset:preset)
                }
            }
            example("每周三晚上七点提醒我散步","repeat")
            example("晚饭后提醒我洗衣服","clock")
            example("明早十点开会，路上四十分钟","figure.walk")
        }.padding(.horizontal,20).padding(.vertical,22)
    }
    private var transcript:[ButlerLine] {
        ButlerLine.transcript(local:model.lines,ai:cloud.lines)
    }
    private var needsSetup:Bool { aiMode && cloud.active == nil }
    private var weatherQuery:Bool {!input.isEmpty && model.weather.question(input) != nil}
    private var planningRequest:Bool {
        !input.isEmpty && (aiMode || !model.inProgress) && memoryCommand==nil && FlowerPlanRequest.detects(input,aiMode:aiMode && !organize)
    }
    private var deskCommand:Bool {
        var word=input.precomposedStringWithCompatibilityMapping.butlerTrimmed.filter{!$0.isWhitespace}
        _=word.takePhrase("^(?:奶绿小管家|小管家|奶绿|奶姐)[,]*")
        return BriefEdition.deskCommand(word) || model.lifeIntent(input,now:Date()) != nil ||
            (!organize && memoryCommand==nil && (model.agendaFollowUp(input) != nil || ButlerFollowUp.isLocalRequest(input,pending:model.inProgress)))
    }
    private var memoryCommand:FlowerMemory.Command? {input.isEmpty ? nil:FlowerMemory.command(input)}
    private var generating:Bool { aiMode && cloud.working }
    private var sendDisabled:Bool {
        voice.active || (aiMode && cloud.phoneBusy && memoryCommand==nil && !planningRequest && !deskCommand && !weatherQuery) ||
            (!needsSetup && input.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
    }
    private var placeholder:String {
        if needsSetup {return "先选一个模型，就能开始聊了"}
        if aiMode {return organize ? "想把哪件事整理成提醒？":"和奶绿聊聊……"}
        return model.inProgress ? "补充时间、修改内容或说「确认」":"奶绿，帮我记一下……"
    }
    private func selectMode(_ ai:Bool) {
        guard !voice.active,ai != aiMode else {return}
        voice.cancel()
        aiMode=ai
        organize=false
        DispatchQueue.main.async {inputFocus=true}
    }
    private func mode(_ ai:Bool)->some View {
        let selected=aiMode==ai
        return Button {selectMode(ai)} label:{
            HStack(spacing:4) {
                Image(systemName:ai ? "sparkles":"laptopcomputer").font(.system(size:12))
                Text(ai ? "AI":"本机").font(.system(size:12.5,weight:.semibold))
            }
            .padding(.horizontal,8).frame(height:26)
            .foregroundColor(selected ? .white:.moss)
            .background(selected ? Color.tintLeaf:Color.clear,in:Capsule())
            .contentShape(Capsule())
        }.buttonStyle(.plain).disabled(voice.active)
            .accessibilityLabel(ai ? "AI 聊天":"本机对话")
            .accessibilityAddTraits(selected ? .isSelected:[])
            .help(ai ? "切换会保留输入框中的文字。发送后，当前草稿会交给所选模型":"日程和待办由本机处理")
    }
    private var modeBar:some View {
        HStack(spacing:8) {
            HStack(spacing:1) {mode(false);mode(true)}
                .fixedSize(horizontal:true,vertical:false).padding(3).background(Color.sidebar,in:Capsule())
            Spacer(minLength:0)
            if aiMode {
                Button { choosingTone=true } label:{
                    HStack(spacing:3) {
                        Text(cloud.tone.title)
                        Image(systemName:"chevron.down").font(.system(size:9,weight:.bold))
                    }
                }.fixedSize().disabled(cloud.working || organize)
                    .help(organize ? "整理日程时只输出提醒草稿":"预览和切换口吻，保留输入和对话")
                    .popover(isPresented:$choosingTone,arrowEdge:.top) {
                        FlowerTonePicker(selected:cloud.tone) { next in
                            cloud.chooseTone(next)
                            choosingTone=false
                            inputFocus=true
                        }
                    }
                Button { lookup=true } label:{ Label("资料室",systemImage:"books.vertical") }
                    .fixedSize().help("用关键词查找 LAPLACE 的角色资料和直播回忆")
                Button { options=true } label:{
                    ViewThatFits(in:.horizontal) {
                        Label(cloud.active?.provider.rawValue ?? "选择模型",systemImage:"gearshape").fixedSize()
                        Text(cloud.active?.provider.rawValue ?? "选择模型").fixedSize()
                        Image(systemName:"gearshape").accessibilityLabel("配置模型")
                    }
                }.disabled(cloud.working).help("配置模型和 API 密钥")
            } else {
                Button {model.weatherSetup=WeatherQuestion()} label:{
                    Label("天气",systemImage:"cloud.sun").padding(.horizontal,8).frame(height:25)
                        .background(Color.sidebar,in:Capsule())
                }.help("查天气、设定常用城市或跟随 Mac 位置")
                if weatherQuery {Text("联网查天气").foregroundColor(.muted)}
                else {Label("本机处理",systemImage:"lock").foregroundColor(.muted)}
            }
        }.font(.system(size:12,weight:.medium)).lineLimit(1)
            .buttonStyle(.plain).foregroundColor(.moss).disabled(voice.active)
            .padding(.horizontal,18).padding(.top,4)
    }
    private var hints:some View {
        VStack(alignment:.leading,spacing:6) {
            if aiMode, let problem=cloud.problem {
                HStack {
                    Text(problem).foregroundColor(.red).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    Button("取回文字") {
                        input=cloud.lines.last(where:{$0.fromMe})?.text ?? "";inputFocus=true
                    }.disabled(!input.isEmpty || voice.active)
                }
            }
            if aiMode,let option=cloud.active {
                HStack {
                    Toggle("整理成日程",isOn:$organize).toggleStyle(.checkbox).disabled(generating || voice.active)
                    Spacer()
                    Text(weatherQuery ? "联网查天气 · 不调用模型":memoryCommand != nil ? "本机记忆":deskCommand || planningRequest ? "本机处理":organize ? "只发送本条 · 可能计费":option.provider.rawValue+" · 按量计费").lineLimit(1)
                }.foregroundColor(.muted)
            }
        }.font(.system(size:12)).padding(.horizontal,20)
    }
    private var cloudIntro:some View {
        VStack(alignment:.leading,spacing:12) {
            Label("今天想和奶绿聊什么？",systemImage:"sparkles")
                .font(.system(size:18,weight:.semibold)).foregroundColor(.moss)
            Text(cloud.memory.keepRecent ? "最近 6 轮 AI 对话保存在 Mac。点「记忆」可管理偏好和微信同步。":"输入「记住 我不吃香菜」保存偏好。点「记忆」管理微信 AI。")
                .foregroundColor(.muted).font(.system(size:13)).fixedSize(horizontal:false,vertical:true)
            if needsSetup {
                Button { options=true } label:{
                    HStack(spacing:11) {
                        Image(systemName:"slider.horizontal.3").frame(width:33,height:33)
                            .foregroundColor(.moss).background(Color.sidebar,in:Circle())
                        VStack(alignment:.leading,spacing:5) {
                            Text("选择模型并填写 API 密钥").font(.system(size:14,weight:.medium))
                            Text("DeepSeek · Gemini · GPT · Claude").font(.system(size:12)).foregroundColor(.muted)
                        }
                        Spacer(minLength:0)
                        Image(systemName:"chevron.right").foregroundColor(.muted)
                    }.padding(13).background(Color.card,in:RoundedRectangle(cornerRadius:15))
                }.buttonStyle(.plain).disabled(voice.active)
            } else {
                aiExample("奶绿，你们花店的店长是谁呀？","pawprint")
                aiExample("今天好累，陪我聊会儿吧","cup.and.saucer")
            }
            Button {lookup=true} label:{
                Label("去资料室找找奶绿的直播回忆",systemImage:"books.vertical")
                    .foregroundColor(.moss).font(.system(size:13,weight:.medium)).padding(.vertical,6)
            }.buttonStyle(.plain).disabled(voice.active)
        }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,20).padding(.vertical,22)
    }
    private func aiExample(_ text:String,_ symbol:String)->some View {
        Button {
            input=text;organize=false;inputFocus=true
        } label:{
            HStack(spacing:10) {
                Image(systemName:symbol).foregroundColor(.moss)
                Text(text)
                Spacer(minLength:0)
                Image(systemName:"pencil").foregroundColor(.muted)
            }.font(.system(size:14)).padding(14).background(Color.card,in:RoundedRectangle(cornerRadius:15))
        }.buttonStyle(.plain).disabled(voice.active || !input.isEmpty)
    }
    private func bubble(_ message:ButlerLine) -> some View {
        let canUse = !voice.active && input.isEmpty && !model.inProgress
        return HStack(alignment:.top,spacing:8) {
            if message.fromMe { Spacer(minLength:34) }
            else { FlowerAvatar(image:avatar,size:32) }
            VStack(alignment:message.fromMe ? .trailing:.leading,spacing:5) {
                if let provider=message.provider {
                    Label(provider,systemImage:"sparkles").font(.system(size:11,weight:.medium))
                        .foregroundColor(.moss).padding(.horizontal,4)
                }
                if let weather=message.weather {
                    FlowerWeatherCard(report:weather)
                } else {
                    Text(verbatim:message.text)
                        .font(.system(size:14)).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
                        .textSelection(.enabled)
                        .foregroundColor(message.fromMe ? .white:.ink)
                        .padding(.horizontal,13).padding(.vertical,10)
                        .background(message.fromMe ? Color.tintLeaf:Color.card,in:RoundedRectangle(cornerRadius:15))
                        .accessibilityLabel((message.fromMe ? "我说，":"奶绿说，")+message.text)
                        .contextMenu {
                            Button("复制整条消息") {
                                let board=NSPasteboard.general
                                board.clearContents()
                                board.setString(message.text,forType:.string)
                            }
                        }
                }
                if let source=message.recall {
                    FlowerSourceBadge(source:source)
                }
                if message.offersWeather && message.id==transcript.last?.id {
                    Button {
                        guard canUse else {return}
                        input="现在出门要带伞吗？"
                        inputFocus=true
                    } label: {
                        Label("看看要不要带伞",systemImage:"cloud.sun").font(.system(size:12))
                    }.buttonStyle(.bordered).disabled(!canUse)
                }
                if message.draft {
                    Button(canUse ? "带回本机核对":"请先处理本机草稿") {
                        guard canUse else {return}
                        selectMode(false);input=message.text;inputFocus=true
                    }.disabled(!canUse).font(.system(size:12)).buttonStyle(.bordered)
                }
            }
            if !message.fromMe { Spacer(minLength:22) }
        }.padding(.horizontal,16)
    }
    private func submit() {
        guard !voice.active,!generating else {return}
        voice.cancel()
        memoryNotice=nil
        if weatherQuery {
            model.send(input);input="";organize=false;inputFocus=true
            return
        }
        model.endWeatherTopic()
        if deskCommand {
            selectMode(false);model.send(input);input="";inputFocus=true
            return
        }
        if let command=memoryCommand {
            model.endFollowUp()
            if command == .list {showMemory=true}
            else {memoryNotice=cloud.handleMemory(command)}
            input="";organize=false;inputFocus=true
            return
        }
        if planningRequest {
            planning=FlowerPlanSeed(text:input)
            return
        }
        if needsSetup {options=true;return}
        guard !sendDisabled else {return}
        if aiMode {
            cloud.send(input,organize:organize)
            if cloud.working {model.endFollowUp();input="";organize=false}
        } else {
            model.send(input)
            input=""
        }
        inputFocus=true
    }
    private var composer:some View {
        HStack(spacing:9) {
            Button {
                switch voice.phase {
                case .idle:
                    let topic:ButlerVoice.Topic = weatherQuery || model.weather.inConversation() ? .weather : model.inProgress ? .editing : .general
                    voice.start(with:input,topic:topic)
                case .authorizing: voice.cancel()
                case .listening: voice.stop()
                case .finishing:break
                }
            } label:{
                Image(systemName:voice.active ? "stop.fill":"mic.fill")
                    .font(.system(size:15,weight:.semibold))
                    .foregroundColor(voice.active ? .white:.moss)
                    .frame(width:32,height:32)
                    .background(voice.active ? Color(red:0.75,green:0.24,blue:0.18):Color.sidebar,in:Circle())
            }.buttonStyle(.plain).disabled(voice.phase == .finishing)
                .accessibilityLabel(voice.active ? "停止听写":"普通话语音输入")
                .help(voice.active ? "点击停止":"点一下说话，识别结果会放进输入框")
            TextField(placeholder,text:$input,axis:.vertical)
                .lineLimit(1...4).font(.system(size:14)).textFieldStyle(.plain)
                .focused($inputFocus).disabled(voice.active).onSubmit(submit)
                .accessibilityLabel(aiMode ? "AI 输入":"本机输入")
            if generating {
                Button {cloud.stop()} label:{
                    Image(systemName:"stop.fill").foregroundColor(.white).frame(width:32,height:32)
                        .background(Color.tintLeaf,in:Circle())
                }.buttonStyle(.plain).accessibilityLabel("停止生成").help("停止生成")
            } else if weatherQuery {
                Button(action:submit) {
                    Image(systemName:"cloud.sun.fill").font(.system(size:15)).foregroundColor(.white)
                        .frame(width:32,height:32).background(Color.tintLeaf,in:Circle())
                }.buttonStyle(.plain).disabled(sendDisabled)
                    .accessibilityLabel("查天气").help("通过 Open-Meteo 查天气，不调用聊天模型")
            } else {
                let scheduling=planningRequest || deskCommand,memorizing=memoryCommand != nil
                Button(action:submit) {
                    Image(systemName:memorizing ? "book.closed":scheduling ? "calendar.badge.clock":needsSetup ? "gearshape":"arrow.up").font(.system(size:16,weight:.semibold))
                        .foregroundColor(.white).frame(width:32,height:32)
                        .background(sendDisabled ? Color.muted.opacity(0.45):Color.tintLeaf,in:Circle())
                }.buttonStyle(.plain).disabled(sendDisabled)
                    .accessibilityLabel(memorizing ? "本机记忆":scheduling ? "本机排程":needsSetup ? "模型设置":(aiMode ? "发送给模型":"发送"))
                    .help(memorizing || deskCommand ? "本机处理，不调用模型":scheduling ? "回车在本机查空档，不发送给模型":needsSetup ? "配置模型和 API 密钥":"回车发送")
            }
        }.padding(.horizontal,8).padding(.vertical,7)
            .background(Color.card,in:RoundedRectangle(cornerRadius:18))
            .overlay(RoundedRectangle(cornerRadius:18).stroke(Color.moss.opacity(inputFocus ? 0.62:0.24),lineWidth:1.1))
            .padding(.horizontal,15).padding(.bottom,15).padding(.top,1)
    }
    private func review(_ plan:ButlerPlan) -> some View {
        VStack(alignment:.leading,spacing:7) {
            Label(plan.verb,systemImage:plan.verb=="添加提醒" ? "bell.fill":"checklist")
                .font(.system(size:12,weight:.semibold)).foregroundColor(.moss)
            Text(verbatim:plan.title).font(.system(size:15,weight:.semibold)).fixedSize(horizontal:false,vertical:true)
            Text(verbatim:plan.subtitle(in:FlowerCalendar.calendar))
                .font(.system(size:13)).monospacedDigit().foregroundColor(.muted)
            HStack {
                if aiMode {
                    Label("仅保存在本机草稿中",systemImage:"lock").font(.system(size:12)).foregroundColor(.muted)
                    Spacer()
                    Button("回本机确认") {selectMode(false)}.buttonStyle(.bordered)
                } else {
                    Button("取消") { model.cancel(); inputFocus=true }.buttonStyle(.plain).foregroundColor(.muted)
                    Spacer()
                    switch plan {
                    case .revise,.event:
                        correction("改时间","时间改到")
                        correction("改标题","标题改成")
                    case .shopping:
                        correction("再加","还有")
                        correction("去掉","去掉")
                    case .add:
                        correction("改日期","日期改到")
                        correction("改标题","标题改成")
                    default:EmptyView()
                    }
                    Button("确认"+plan.verb) {
                        model.confirm()
                        inputFocus=true
                    }.buttonStyle(.borderedProminent).disabled(!input.isEmpty || voice.active)
                }
            }.padding(.top,4)
        }
        .padding(13).background(Color.sidebar,in:RoundedRectangle(cornerRadius:16))
        .overlay(RoundedRectangle(cornerRadius:16).stroke(Color.moss.opacity(0.18)))
        .padding(.horizontal,16).padding(.top,4)
    }
    private func correction(_ name:String,_ prefix:String)->some View {
        Button(name) {input=prefix;inputFocus=true}
            .buttonStyle(.plain).foregroundColor(.moss).font(.system(size:12))
            .disabled(!input.isEmpty || voice.active)
    }
    private var chat:some View {
        let messages=transcript
        return VStack(spacing:5) {
            ScrollViewReader { proxy in
                ScrollView {
                    if messages.isEmpty && !model.weatherBusy {
                        if aiMode { cloudIntro } else { intro }
                    }
                    else {
                        VStack(spacing:12) {
                            ForEach(messages) { line in bubble(line) }
                            if model.weatherBusy {
                                HStack(spacing:8) {
                                    ProgressView().controlSize(.small)
                                    Text("正在查天气…").foregroundColor(.muted)
                                    Button("取消") {model.stopWeather()}.buttonStyle(.plain).foregroundColor(.moss)
                                    Spacer()
                                }.font(.system(size:12)).padding(.horizontal,22)
                            }
                            if cloud.working {
                                HStack(spacing:7) {
                                    ProgressView().controlSize(.small)
                                    Text(cloud.lookingUp ? "在翻花店资料室…":"奶绿在想…").font(.system(size:12)).foregroundColor(.muted)
                                    Spacer()
                                }.padding(.horizontal,22)
                            }
                            if let plan=model.proposal {review(plan).disabled(voice.active)}
                            Color.clear.frame(height:1).id("bottom")
                        }.padding(.top,15)
                    }
                }.onChange(of:messages.last?.id) { _ in
                    DispatchQueue.main.async {proxy.scrollTo("bottom",anchor:.bottom)}
                }.onAppear { if !messages.isEmpty {proxy.scrollTo("bottom",anchor:.bottom)} }
                .onChange(of:aiMode) { ai in
                    if !ai && model.inProgress {DispatchQueue.main.async {proxy.scrollTo("bottom",anchor:.bottom)}}
                }
            }
            if let status=voice.status {
                HStack(spacing:8) {
                    Text(status).font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:0)
                    if !voice.active && voice.alternatives.count>1 && voice.alternatives.contains(input) {
                        Menu("其他听写结果") {
                            ForEach(voice.alternatives,id:\.self) { value in
                                Button(value) {input=value;inputFocus=true}
                            }
                        }.menuStyle(.borderlessButton).fixedSize().font(.system(size:12))
                    }
                    Button(voice.active ? "取消听写":"收起") { voice.cancel() }
                        .buttonStyle(.plain).foregroundColor(.moss).font(.system(size:12))
                }.padding(.horizontal,20)
            }
            if !aiMode && model.inProgress && model.proposal == nil && !voice.active {
                Button("取消这次记录") {model.cancel();inputFocus=true}
                    .buttonStyle(.plain).font(.system(size:12)).foregroundColor(.moss)
            }
            if let notice=memoryNotice ?? cloud.memoryWarning {
                HStack {
                    Text(notice).font(.system(size:12)).foregroundColor(.moss).fixedSize(horizontal:false,vertical:true)
                    Spacer()
                    if memoryNotice != nil {
                        Button {memoryNotice=nil} label:{Image(systemName:"xmark.circle.fill")}
                            .buttonStyle(.plain).foregroundColor(.muted).accessibilityLabel("收起记忆提示")
                    }
                }.padding(.horizontal,18).padding(.vertical,5)
            } else if cloud.phoneBusy {
                Label("奶绿正在回复微信…",systemImage:"message").font(.system(size:12)).foregroundColor(.moss)
            }
            modeBar
            if aiMode && (cloud.problem != nil || cloud.active != nil) {hints}
            composer
        }
    }

    private func todoRow(_ task:GardenTodo) -> some View {
        let done=task.completed != nil
        let overdue=task.day < model.today && !done
        let name=task.priority.name+"优先级"
        return HStack(alignment:.center,spacing:9) {
            Button { todos.toggle(task) } label:{
                Image(systemName:done ? "checkmark.circle.fill":"circle")
                    .font(.system(size:19)).foregroundColor(.moss).frame(width:25,height:32)
            }.buttonStyle(.plain).help(done ? "恢复待办":"标为完成")
                .accessibilityLabel((done ? "恢复":"完成")+task.title)
            VStack(alignment:.leading,spacing:4) {
                Text(verbatim:task.title).font(.system(size:14,weight:.medium))
                    .strikethrough(done).foregroundColor(done ? .muted:.ink)
                    .fixedSize(horizontal:false,vertical:true)
                HStack(spacing:8) {
                    Text((overdue ? "逾期 · ":"")+task.day.label(now:Date()))
                        .foregroundColor(overdue ? Color(light:0xa5502f,dark:0xffb098):.muted)
                    if !done {
                        Menu {
                            ForEach(GardenPriority.allCases,id:\.rawValue) { option in
                                Button(option.name+"优先级") {todos.change(task,priority:option)}
                            }
                        } label:{
                            Label(name,systemImage:task.priority == .normal ? "flag":"flag.fill")
                                .foregroundColor(task.priority == .high ? Color(light:0xab5722,dark:0xffbc74):.moss)
                        }.menuStyle(.borderlessButton).tint(task.priority == .high ? Color(light:0xab5722,dark:0xffbc74):.moss).fixedSize().help("调整优先级")
                    }
                }.font(.system(size:12))
            }
            Spacer(minLength:1)
            if !done {
                Button {todos.postpone(task)} label:{
                    Image(systemName:"calendar.badge.plus").frame(width:26,height:30)
                }.buttonStyle(.plain).foregroundColor(.moss)
                    .accessibilityLabel("延期"+task.title)
                    .help(task.day <= model.today ? "移到明天":"推迟一天")
            }
            Button {removing=task} label:{
                Image(systemName:"trash").frame(width:22,height:30)
            }.buttonStyle(.plain).foregroundColor(.muted).help("删除待办").accessibilityLabel("删除"+task.title)
        }
        .padding(.horizontal,11).padding(.vertical,12)
        .background(Color.card,in:RoundedRectangle(cornerRadius:15))
        .overlay(RoundedRectangle(cornerRadius:15).stroke(Color.moss.opacity(0.12)))
    }
    private var tasks:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Picker("查看待办",selection:$finished) {
                    Text("未完成 \(todos.pending.count)").tag(false)
                    Text("已完成 \(todos.finished.count)").tag(true)
                }.labelsHidden().pickerStyle(.segmented).frame(width:196)
                Spacer()
                Button {
                    selectMode(false)
                    listMode=false
                    if input.isEmpty && !model.inProgress { input="待办 " }
                    inputFocus=true
                } label:{Label("写待办",systemImage:"plus")}
                    .buttonStyle(.borderedProminent).disabled(todos.locked)
            }
            if let error=todos.problem {Text(error).foregroundColor(.orange).fixedSize(horizontal:false,vertical:true)}
            ScrollView {
                let rows = finished ? todos.finished:todos.pending
                if rows.isEmpty {
                    VStack(spacing:12) {
                        Image(systemName: finished ? "checkmark.seal":"leaf")
                            .font(.system(size:32)).foregroundColor(.moss)
                        Text(finished ? "勾选完成的事情会放在这里。":"清单空空的，今天想做点什么？")
                            .foregroundColor(.muted)
                        if !finished && !todos.locked && !model.inProgress && input.isEmpty {
                            HStack(spacing:8) {
                                ForEach(["买菜","取快递","交电费"],id:\.self) { title in
                                    Button { fillExample("待办 "+title) } label: {
                                        Label(title,systemImage:"plus").font(.system(size:13))
                                            .padding(.horizontal,10).padding(.vertical,7)
                                            .background(Color.sidebar,in:Capsule())
                                    }.buttonStyle(.plain).foregroundColor(.moss)
                                }
                            }
                        }
                    }.frame(maxWidth:.infinity).padding(.top,70)
                } else {
                    LazyVStack(spacing:9) { ForEach(rows) {task in todoRow(task)} }.padding(1)
                }
            }
            Text(finished ? "点勾号可恢复到未完成清单。":"点旗子改优先级，点日历延期。未完成的事项会留到明天。")
                .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(16)
        .alert("删除这项待办？",isPresented:Binding(get:{removing != nil},set:{ if !$0 {removing=nil} }),presenting:removing) { task in
            Button("取消",role:.cancel) {}
            Button("删除",role:.destructive) {todos.remove(task)}
        } message: {task in Text(verbatim:task.title)}
    }

    var body:some View {
        VStack(spacing:0) {
            header
            Divider()
            if listMode { tasks } else { chat }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.top)
        .background(Color.paper).foregroundColor(.ink).tint(.tintLeaf)
        .environment(\.locale,Locale(identifier:"zh_CN"))
        .sheet(isPresented:$options,onDismiss:{inputFocus=true}) {
            FlowerModelSettings(chat:cloud)
        }
        .sheet(isPresented:$showMemory,onDismiss:{memoryNotice=nil;inputFocus = !listMode}) {
            FlowerMemoryView(chat:cloud)
        }
        .sheet(item:$model.weatherSetup,onDismiss:{inputFocus = !listMode}) { query in
            WeatherChooser(model:model,query:query,phoneActive:cloud.weixinAvailable)
        }
        .sheet(isPresented:$lookup,onDismiss:{inputFocus=true}) {
            FlowerLookupView(chat:cloud) { value in input=value+input }
        }
        .sheet(item:$planning,onDismiss:{inputFocus=true}) {seed in
            FlowerPlanningView(model:model,cloud:cloud,seed:seed) {
                if input==seed.text {input="";organize=false}
            }
        }
        .onAppear { inputFocus = !listMode }
        .alert("清空对话？",isPresented:$confirmClear) {
            Button("取消",role:.cancel){}
            Button("清空",role:.destructive){model.clear();cloud.clear();memoryNotice=nil;input="";organize=false;inputFocus=true}
        } message:{Text("将清除本窗口草稿和两端共享的 AI 上下文。保留长期偏好、日程、待办与微信原消息。")}
        .onChange(of:model.memoryRequest){_ in showMemory=true}
        .onChange(of:cloud.active) { selected in
            organize=false
            if selected==nil {selectMode(false)}
        }
        .onChange(of:voice.draft) { words in if let words { input=words } }
        .onChange(of:voice.active) { listening in if !listening {inputFocus = !listMode} }
        .onDisappear { voice.cancel() }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.willCloseNotification)) { note in
            if (note.object as? NSWindow)?.title == "奶绿小管家" { voice.cancel() }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSWindow.didResignKeyNotification)) { note in
            if (note.object as? NSWindow)?.title == "奶绿小管家", voice.phase == .listening { voice.stop() }
        }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.willResignActiveNotification)) { _ in
            if voice.phase == .listening { voice.stop() }
        }
        .onChange(of:model.focusRequest) { _ in
            listMode=false
            DispatchQueue.main.async { inputFocus=true }
        }
    }
}
