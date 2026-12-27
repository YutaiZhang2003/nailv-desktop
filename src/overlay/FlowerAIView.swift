import SwiftUI
import AppKit

private struct ModelKeyInput:NSViewRepresentable {
    let prompt:String
    @Binding var value:String
    @Environment(\.isEnabled) private var enabled

    func makeNSView(context:Context)->ModelKeyField {
        let field=ModelKeyField(frame:.zero)
        field.isEditable=true
        field.isSelectable=true
        field.isBezeled=true
        field.bezelStyle = .roundedBezel
        field.controlSize = .large
        field.font = .systemFont(ofSize:NSFont.systemFontSize(for:.large))
        field.cell?.usesSingleLineMode=true
        field.cell?.isScrollable=true
        field.setContentCompressionResistancePriority(.defaultLow,for:.horizontal)
        field.setAccessibilityLabel("API 密钥")
        field.reset(to:value)
        return field
    }
    func updateNSView(_ field:ModelKeyField,context:Context) {
        field.placeholderString=prompt
        field.isEnabled=enabled
        field.onEdit={ value=$0 }
        if field.stringValue != value {field.reset(to:value)}
    }
    static func dismantleNSView(_ field:ModelKeyField,coordinator:()) {
        field.onEdit=nil
        field.reset()
    }
}

struct FlowerModelSettings:View {
    @ObservedObject var chat:FlowerChat
    @State private var provider:FlowerProvider
    @State private var model:String
    @State private var key=""
    @State private var remember:Bool
    @State private var error:String?
    @State private var saving=false
    @State private var removing=false
    @Environment(\.dismiss) private var dismiss

    init(chat:FlowerChat) {
        self.chat=chat
        let selected=chat.active?.provider ?? .deepseek
        _provider=State(initialValue:selected)
        _model=State(initialValue:chat.active?.model ?? chat.saved[selected.rawValue] ?? selected.suggested)
        _remember=State(initialValue:chat.saved[selected.rawValue] != nil)
    }
    private var hasKey:Bool {chat.saved[provider.rawValue] != nil}
    private func switchProvider(_ next:FlowerProvider) {
        guard next != provider else {return}
        key="";error=nil
        provider=next
        model=chat.saved[next.rawValue] ?? next.suggested
        remember=hasKey
    }
    private func apply() {
        guard !saving else {return}
        saving=true;error=nil
        Task { @MainActor in
            defer {saving=false}
            do {
                try await chat.apply(FlowerModel(provider:provider,model:model.trimmingCharacters(in:.whitespacesAndNewlines)),
                                     key:key,remember:remember)
                key="";dismiss()
            } catch {self.error=FlowerAIError.hint(error)}
        }
    }
    private func remove() {
        saving=true
        Task { @MainActor in
            defer {saving=false}
            do {
                try await chat.forget(provider)
                key="";error=nil;remember=false
            } catch {self.error=FlowerAIError.hint(error)}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Label("对话模型",systemImage:"sparkles").font(.system(size:18,weight:.bold)).foregroundColor(.moss)
                Spacer()
                if chat.active != nil {
                    Button("关闭 AI") { chat.disable();dismiss() }.buttonStyle(.plain).foregroundColor(.moss)
                }
            }
            HStack(spacing:6) {
                ForEach(FlowerProvider.allCases) { choice in
                    Button {switchProvider(choice)} label:{
                        Text(choice.rawValue).font(.system(size:12.5,weight:.medium))
                            .foregroundColor(choice==provider ? .white:.ink)
                            .frame(maxWidth:.infinity).frame(height:34)
                            .background(choice==provider ? Color.tintLeaf:Color.sidebar,in:RoundedRectangle(cornerRadius:10))
                    }.buttonStyle(.plain).accessibilityAddTraits(choice==provider ? .isSelected:[])
                }
            }
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Text("模型 ID").fontWeight(.medium)
                    Spacer()
                    Button("还原默认") {model=provider.suggested}.buttonStyle(.plain).foregroundColor(.moss).font(.system(size:12))
                }
                TextField(provider.suggested,text:$model).textFieldStyle(.roundedBorder).controlSize(.large).accessibilityLabel("模型 ID")
            }
            VStack(alignment:.leading,spacing:6) {
                HStack {
                    Text("API 密钥").fontWeight(.medium)
                    Spacer()
                    Link("获取密钥 ↗",destination:provider.portal).foregroundColor(.moss).font(.system(size:12))
                }
                ModelKeyInput(prompt:hasKey && remember ? "已保存，留空可沿用":"仅填 \(provider.rawValue) 的密钥",value:$key)
                    .id(provider).frame(height:30)
                    .help("支持 ⌘ 或 Control 加 A、C、X、V、Z。复制和剪切会将选中的密钥明文放入本机剪贴板。")
                HStack {
                    Toggle("存入本机钥匙串",isOn:$remember).font(.system(size:12))
                    Spacer()
                    if hasKey {
                        Button("移除已存密钥"){removing=true}.foregroundColor(.red).buttonStyle(.plain).font(.system(size:12))
                    }
                }
            }
            VStack(alignment:.leading,spacing:5) {
                Label(provider.host,systemImage:"lock").foregroundColor(.moss).fontWeight(.medium)
                Text("你发送的闲聊、口吻、相关偏好和最近上下文将交给 "+provider.rawValue+"，费用按你的 API 账户结算。开启后不会自动发送测试消息。切换模型会清空 AI 上下文。")
                Text("未存入钥匙串的密钥仅在当前窗口使用。点小管家「记忆」管理微信 AI 和上下文。")
            }.font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
                .padding(11).frame(maxWidth:.infinity,alignment:.leading).background(Color.sidebar,in:RoundedRectangle(cornerRadius:12))
            if let error {Text(error).font(.system(size:12)).foregroundColor(.red).fixedSize(horizontal:false,vertical:true)}
            HStack {
                if saving {ProgressView().controlSize(.small)}
                Spacer()
                Button("取消") {dismiss()}.keyboardShortcut(.cancelAction)
                Button("启用 "+provider.rawValue) {apply()}.buttonStyle(.borderedProminent)
                    .disabled(key.isEmpty && !(hasKey && remember))
            }
        }.disabled(saving).padding(22).frame(width:404)
            .foregroundColor(.ink).tint(.tintLeaf).background(Color.paper)
            .interactiveDismissDisabled(saving)
            .alert("从钥匙串移除 \(provider.rawValue) 密钥？",isPresented:$removing) {
                Button("取消",role:.cancel){}
                Button("移除",role:.destructive) {remove()}
            } message:{Text("只移除奶绿小管家在这台 Mac 上为此服务保存的密钥，不影响服务商账户。")}
    }
}

struct FlowerSourceBadge:View {
    let source:FlowerRecall
    @State private var expanded=false
    var body:some View {
        Button {expanded=true} label:{
            HStack(spacing:5) {
                Image(systemName:source.message==nil ? "book.closed":"info.circle")
                Text(source.label).lineLimit(1)
                Image(systemName:"chevron.right").font(.system(size:9,weight:.semibold))
            }
            .font(.system(size:11.5,weight:.medium)).padding(.horizontal,9).padding(.vertical,5)
            .foregroundColor(.moss).background(Color.sidebar,in:Capsule())
        }
        .buttonStyle(.plain).help("查看这次回复参考的资料")
        .popover(isPresented:$expanded,arrowEdge:.bottom) {
            FlowerSourceDetails(source:source)
        }
    }
}

struct FlowerSourceDetails:View {
    let source:FlowerRecall
    private var details:some View {
        VStack(alignment:.leading,spacing:10) {
            if let message=source.message {
                Text(message).foregroundColor(.muted)
            }
            if let note=source.local {
                Text("本机设定").fontWeight(.semibold).foregroundColor(.moss)
                Text(verbatim:note)
            }
            ForEach(source.hits) { hit in
                Divider()
                Text(source.plan.index.rawValue+(hit.date.isEmpty ? "":"  ·  "+hit.date))
                    .fontWeight(.semibold).foregroundColor(.moss)
                Text(verbatim:hit.text).lineSpacing(2)
            }
        }.textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            .frame(maxWidth:.infinity,alignment:.leading)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            Label(source.plan.term,systemImage:"books.vertical").font(.system(size:15,weight:.semibold)).foregroundColor(.moss)
            ViewThatFits(in:.vertical) {
                details
                ScrollView {details}
            }.frame(maxHeight:260)
            if !source.hits.isEmpty {
                HStack {
                    Text(source.plan.isStream ? "直播摘要 · 日期按北京时间":"公开角色资料").foregroundColor(.muted)
                    Spacer()
                    Link("LAPLACE ↗",destination:URL(string:"https://laplace.live/eidolon/mcp")!)
                }.font(.system(size:11.5))
            }
        }.font(.system(size:13)).padding(16).frame(width:310)
            .foregroundColor(.ink).background(Color.paper).tint(.tintLeaf)
    }
}

struct FlowerLookupView:View {
    @ObservedObject var chat:FlowerChat
    let use:(String)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var query=""
    @State private var index:FlowerKnowledge.Index?
    @State private var hits=[FlowerKnowledge.Hit]()
    @State private var message:String?
    @State private var task:Task<Void,Never>?
    @FocusState private var typing:Bool
    private func search() {
        guard let index,task==nil,!query.isEmpty else {return}
        hits=[];message=nil
        let q=query,kind=index
        task=Task { @MainActor in
            do {
                let results=try await FlowerKnowledge().search(q,in:kind)
                guard !Task.isCancelled else {return}
                hits=results
                if results.isEmpty {message="没有找到匹配的资料。换个关键词试试。"}
            } catch {
                guard !Task.isCancelled else {return}
                message=FlowerAIError.hint(error)
            }
            task=nil
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Label("花店资料室",systemImage:"books.vertical").font(.system(size:18,weight:.bold)).foregroundColor(.moss)
                Spacer()
                Link("LAPLACE ↗",destination:URL(string:"https://laplace.live/eidolon/mcp")!).font(.system(size:12))
            }
            VStack(alignment:.leading,spacing:5) {
                Toggle(isOn:Binding(get:{chat.automaticRecall},set:chat.setAutomaticRecall)) {
                    Text("聊天时自动查资料").font(.system(size:14,weight:.semibold))
                }.toggleStyle(.switch).controlSize(.small)
                Text("奶绿口吻下，Mac 和微信只用预设关键词查 LAPLACE。相关片段会交给所选模型。")
                    .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.sidebar,in:RoundedRectangle(cornerRadius:12))
            Picker("资料类别",selection:$index) {
                Text("本机设定").tag(nil as FlowerKnowledge.Index?)
                ForEach(FlowerKnowledge.Index.allCases) { source in Text(source.rawValue).tag(Optional(source)) }
            }.pickerStyle(.segmented).labelsHidden().disabled(task != nil)
                .onChange(of:index) { _ in hits=[];message=nil;query="";typing=true }
            HStack {
                TextField(index == nil ? "筛选本机设定，比如「店长」":index == .character ? "比如「店长 坚果」":"比如「健身环大冒险」",text:$query)
                    .textFieldStyle(.roundedBorder).controlSize(.large).focused($typing)
                    .onSubmit(search).disabled(task != nil).onChange(of:query){ _ in hits=[];message=nil }
                if index != nil {
                    Button("联网查询") {search()}.buttonStyle(.borderedProminent).disabled(query.isEmpty || task != nil)
                }
            }
            ScrollView {
                if index==nil {
                    let topics=FlowerSubject.allCases.filter { topic in
                        guard let note=topic.note else {return false}
                        let key=query.precomposedStringWithCompatibilityMapping.filter{!$0.isWhitespace}
                        return key.isEmpty || ([topic.rawValue,note]+topic.terms).contains {
                            $0.filter{!$0.isWhitespace}.localizedCaseInsensitiveContains(key)
                        }
                    }
                    if topics.isEmpty {
                        Text("本机没找到。可以切到角色资料或直播片段查询。").foregroundColor(.muted).padding(.top,32)
                    } else {
                        VStack(alignment:.leading,spacing:9) {
                            ForEach(topics,id:\.self) { topic in
                                VStack(alignment:.leading,spacing:5) {
                                    Text(topic.rawValue).fontWeight(.semibold).foregroundColor(.moss)
                                    Text(verbatim:topic.note ?? "").textSelection(.enabled).lineSpacing(2)
                                        .fixedSize(horizontal:false,vertical:true)
                                }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                                    .background(Color.card,in:RoundedRectangle(cornerRadius:12))
                            }
                        }.font(.system(size:13))
                    }
                } else if task != nil {
                    ProgressView("翻找资料中…").controlSize(.small).padding(.top,70)
                } else if hits.isEmpty {
                    VStack(spacing:13) {
                        Image(systemName:"text.magnifyingglass").font(.system(size:32)).foregroundColor(.moss)
                        Text(message ?? "输入关键词，查找角色资料或直播回忆。")
                            .multilineTextAlignment(.center).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
                    }.padding(.top,40).padding(.horizontal,20).frame(maxWidth:.infinity)
                } else if let index {
                    VStack(spacing:10) {
                        ForEach(hits) { hit in
                            VStack(alignment:.leading,spacing:7) {
                                HStack {
                                    Text(hit.date.isEmpty ? index.rawValue:hit.date).monospacedDigit().foregroundColor(.moss)
                                    Spacer()
                                    Button("放入输入框") {
                                        use("参考 LAPLACE 的"+index.rawValue+" "+hit.date+"「"+hit.text+"」\n")
                                        dismiss()
                                    }.buttonStyle(.plain).foregroundColor(.moss)
                                }.font(.system(size:12,weight:.medium))
                                Text(verbatim:hit.text).textSelection(.enabled).fixedSize(horizontal:false,vertical:true).lineSpacing(2)
                            }.padding(12).frame(maxWidth:.infinity,alignment:.leading).background(Color.card,in:RoundedRectangle(cornerRadius:12))
                        }
                    }
                }
            }
            Divider()
            HStack(alignment:.center) {
                Text(index==nil ? "查看和筛选本机设定不联网，也不消耗模型额度。":"手动查询会把输入的关键词发给 LAPLACE。选中的内容可在发送前编辑。")
                    .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
                Spacer()
                Button("关闭") {dismiss()}.keyboardShortcut(.cancelAction)
            }
        }.padding(20).frame(width:405,height:495)
            .background(Color.paper).foregroundColor(.ink).tint(.tintLeaf)
            .onAppear{typing=true}.onDisappear{task?.cancel()}
    }
}

// Both examples are fixed copy. Previewing a tone never asks for a key.
struct FlowerTonePicker: View {
    let selected: FlowerTone
    let choose: (FlowerTone) -> Void
    var body: some View {
        VStack(alignment:.leading,spacing:11) {
            HStack {
                Text("聊天口吻").font(.system(size:16,weight:.bold))
                Spacer()
                Text("离线示例").font(.system(size:11)).foregroundColor(.muted)
            }
            Text("你说「再打一把就睡」").font(.system(size:13)).foregroundColor(.muted)
            ForEach(FlowerTone.allCases) { tone in
                let current = selected == tone
                Button { choose(tone) } label: {
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Text(tone.title).font(.system(size:13,weight:.semibold))
                            Spacer()
                            Image(systemName:current ? "checkmark.circle.fill" : "circle")
                        }.foregroundColor(current ? .moss : .muted)
                        Text(tone == .nailv ? "你先说好，输了不算的那一把，算哪一把呀？" : "好，打完这局就休息吧。")
                            .font(.system(size:13)).lineSpacing(2)
                            .multilineTextAlignment(.leading).fixedSize(horizontal:false,vertical:true)
                    }.padding(12).frame(maxWidth:.infinity,alignment:.leading)
                        .background(current ? Color.sidebar : Color.card,in:RoundedRectangle(cornerRadius:12))
                        .overlay(RoundedRectangle(cornerRadius:12).stroke(Color.moss.opacity(current ? 0.48 : 0.12)))
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel(tone.title)
                    .accessibilityAddTraits(current ? .isSelected : [])
            }
            Text("从下一条 AI 回复开始生效。保留对话和草稿，整理日程不受影响。")
                .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(16).frame(width:286).background(Color.paper).foregroundColor(.ink)
    }
}
