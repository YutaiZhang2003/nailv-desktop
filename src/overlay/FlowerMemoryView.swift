import SwiftUI

struct FlowerMemoryView:View {
    @ObservedObject var chat:FlowerChat
    @Environment(\.dismiss) private var dismiss
    @State private var text=""
    @State private var editing:FlowerMemory.Fact?
    @State private var pending:Removal?
    @State private var notice:String?
    @State private var grantPhone=false
    @State private var privacy=false
    @State private var problem:String?
    @FocusState private var typing:Bool
    private enum Removal:Identifiable {
        case one(FlowerMemory.Fact),all,recent
        var id:String {title}
        var title:String {
            switch self {
            case .one(let note):return "忘记偏好 #\(note.id)？"
            case .all:return "忘记所有长期偏好？"
            case .recent:return "清除最近的 AI 对话？"
            }
        }
        var explanation:String {
            switch self {
            case .recent:return "两端下次聊天都会重新开始。保留长期记忆和微信里的原消息。"
            default:return "为避免从旧回复里再次引用，也会清除两端共用的最近 AI 对话。微信里的原消息会保留。"
            }
        }
    }
    private var phoneDetail:String {
        guard chat.weixinAvailable else {return "先连接本人微信并启用小管家同步。"}
        guard let model=chat.active,chat.phoneCanChat else {return "先选择模型并将密钥保存在钥匙串。"}
        return "本人私聊的闲聊交给 \(model.provider.rawValue)，按量计费。日程和待办留在本机。"
    }
    private func edit(_ task:() throws ->Void) {
        notice=nil;problem=nil
        do {try task()}
        catch {problem=(error as? ButlerQuestion)?.message ?? "暂时无法保存。"}
    }
    private func cancelEdit() {editing=nil;text="";typing=false}
    private func save() {
        edit {
            let note=try chat.storeFact(text,replacing:editing)
            notice=editing==nil ? "已记住 #\(note.id)":"已更新 #\(note.id)，最近对话已清除。"
            cancelEdit()
        }
    }
    private func remove(_ selection:Removal) {
        edit {
            switch selection {
            case .recent:chat.clear()
            case .all:try chat.forgetFact(nil);cancelEdit()
            case .one(let fact):
                try chat.forgetFact(fact)
                if editing?.id==fact.id {cancelEdit()}
            }
        }
    }
    private func setting(_ title:String,_ subtitle:String,icon:String,value:Binding<Bool>,disabled:Bool=false)->some View {
        HStack(spacing:10) {
            Image(systemName:icon).frame(width:25).foregroundColor(.moss).font(.system(size:17,weight:.medium))
            VStack(alignment:.leading,spacing:3) {
                HStack(spacing:6) {
                    Text(title).font(.system(size:13,weight:.semibold))
                    Text(value.wrappedValue ? "已开启":"已关闭").font(.system(size:11,weight:.medium))
                        .foregroundColor(value.wrappedValue ? .moss:.muted)
                }
                Text(subtitle).font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
            }
            Spacer(minLength:2)
            Toggle(title,isOn:value).labelsHidden().toggleStyle(.switch).controlSize(.small)
                .disabled(disabled).accessibilityLabel(title)
        }.padding(.horizontal,11).padding(.vertical,10)
    }
    private var settings:some View {
        VStack(spacing:0) {
            setting("微信自动闲聊",phoneDetail,icon:"message.fill",value:Binding(get:{chat.phoneEnabled},set:{on in
                if on {grantPhone=true} else {chat.setWeixin(false)}
            }),
                    disabled:!chat.phoneEnabled && !chat.phoneCanChat)
            Divider().padding(.leading,46)
            setting("引用长期记忆","只记下你指定的偏好。AI 闲聊时，相关条目会发给所选模型。",icon:"book.closed.fill",
                    value:Binding(get:{chat.memory.enabled},set:{on in edit {try chat.updateMemory(enabled:on,keepRecent:chat.memory.keepRecent)}}),
                    disabled:chat.memory.locked)
            Divider().padding(.leading,46)
            setting("两端接着聊","最近 6 轮 AI 对话保存在 Mac，续聊时发给模型。关闭会清除上下文。",icon:"arrow.triangle.2.circlepath",
                    value:Binding(get:{chat.memory.keepRecent},set:{on in edit {try chat.updateMemory(enabled:chat.memory.enabled,keepRecent:on)}}),
                    disabled:chat.memory.locked)
        }.background(Color.card,in:RoundedRectangle(cornerRadius:14))
    }
    private var add:some View {
        VStack(alignment:.leading,spacing:7) {
            HStack {
                Text(editing.map{"编辑偏好 #\($0.id)"} ?? "长期记忆").font(.system(size:14,weight:.semibold))
                Text("\(chat.memory.facts.count) / 32").font(.system(size:12)).foregroundColor(.muted)
                Spacer()
                if editing != nil {
                    Button("取消编辑"){cancelEdit()}.buttonStyle(.plain).foregroundColor(.moss)
                } else if !chat.memory.facts.isEmpty {
                    Button("全部忘记"){pending = .all}.buttonStyle(.plain).foregroundColor(.muted)
                }
            }
            HStack {
                TextField("例如，我不吃香菜",text:$text).textFieldStyle(.roundedBorder).controlSize(.large)
                    .focused($typing).onSubmit(save).accessibilityLabel("偏好内容")
                Button(editing==nil ? "记住":"保存",action:save).buttonStyle(.borderedProminent)
                    .disabled(text.butlerTrimmed.isEmpty || text.count>120 || chat.memory.locked)
            }
            if let error=problem ?? chat.memoryWarning {
                Text(error).foregroundColor(.red).font(.system(size:12))
            } else if text.count>120 {
                Text("每条最多 120 个字。").foregroundColor(.red)
            } else {
                Text(editing==nil ? notice ?? "也可以在聊天里说「记住 我不吃香菜」。":"修改后会清除最近的 AI 对话。")
                    .font(.system(size:12)).foregroundColor(.muted)
            }
        }
    }
    private var privacyInfo:some View {
        DisclosureGroup("AI 费用、数据与最近对话",isExpanded:$privacy) {
            VStack(alignment:.leading,spacing:8) {
                if let option=chat.active {
                    Text(option.provider.rawValue+"  ·  "+option.model).fontWeight(.semibold)
                    Text(option.provider.host).textSelection(.enabled)
                } else {Text("当前没有启用 AI。")}
                Text("本机指令和早晚报不调用模型。AI 由所选服务商按你的 API 账户计费。自动闲聊也可能产生费用，关闭后仍可用微信查改日程。")
                Text("普通 AI 对话会发送本条文字、口吻、最近上下文、相关偏好及参考资料。AI 排程只发送要求和本机时间。资料室的自动查询可关闭，开启后只向 LAPLACE 发送预设关键词。")
                Text("偏好和开启续聊后的记录存于本机文件，未额外加密。清除记录不撤回微信或服务商已收到的内容。关闭续聊后，当前窗口仍可保留临时上下文。")
                let items=chat.memory.recent(for:chat.active)
                Text("保存在 Mac 的对话 · \(items.count) / 6 轮").fontWeight(.semibold)
                ForEach(Array(items.enumerated()),id:\.offset){_,item in
                    Divider()
                    Text(item.phone ? "微信":"Mac").foregroundColor(.moss).fontWeight(.medium)
                    Text(verbatim:item.question).textSelection(.enabled)
                    Text(verbatim:item.answer).textSelection(.enabled).foregroundColor(.muted)
                }
            }.font(.system(size:12)).lineSpacing(2).foregroundColor(.ink)
                .fixedSize(horizontal:false,vertical:true).padding(.top,7)
        }.font(.system(size:13,weight:.medium)).foregroundColor(.moss)
            .padding(12).background(Color.card,in:RoundedRectangle(cornerRadius:13))
    }
    private func row(_ fact:FlowerMemory.Fact)->some View {
        HStack(alignment:.center,spacing:8) {
            VStack(alignment:.leading,spacing:4) {
                Text("#\(fact.id) · "+(fact.phone ? "微信":"Mac")).font(.system(size:11,weight:.medium)).foregroundColor(.moss)
                Text(verbatim:fact.text).textSelection(.enabled).fixedSize(horizontal:false,vertical:true)
            }
            Spacer()
            Button {
                editing=fact;text=fact.text;problem=nil;notice=nil;typing=true
            } label:{Image(systemName:"pencil").frame(width:24,height:24)}
                .accessibilityLabel("编辑记忆 #\(fact.id)").help("编辑这条记忆")
            Button {pending = .one(fact)} label:{Image(systemName:"trash").frame(width:24,height:24)}
                .accessibilityLabel("忘记 #\(fact.id)").help("忘记这条记忆")
        }.buttonStyle(.plain).padding(10).background(Color.card,in:RoundedRectangle(cornerRadius:10))
    }
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Label("奶绿的记忆",systemImage:"book.closed.fill").font(.system(size:17,weight:.semibold)).foregroundColor(.moss)
                Spacer()
                Text(chat.phoneReady ? "微信 · "+chat.tone.title:"Mac 本机").font(.system(size:12,weight:.medium))
                    .foregroundColor(.moss).padding(.vertical,5).padding(.horizontal,9).background(Color.card,in:Capsule())
            }.padding(.horizontal,16).frame(height:53).background(Color.sidebar)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment:.leading,spacing:13) {
                        settings
                        privacyInfo
                        add.id("editor")
                        if chat.memory.facts.isEmpty {
                            Text("还没有偏好。普通闲聊不会自动存为长期记忆。")
                                .font(.system(size:12)).foregroundColor(.muted).padding(.vertical,12)
                        }
                        ForEach(chat.memory.facts.reversed()) {row($0)}
                    }.padding(15)
                }.onChange(of:editing?.id){ id in if id != nil {proxy.scrollTo("editor",anchor:.top)}}
            }
            Divider()
            HStack {
                Button("清除最近对话（\(chat.memory.count) 轮）"){pending = .recent}.buttonStyle(.plain).foregroundColor(.moss)
                    .disabled(chat.memory.count==0)
                Spacer()
                Button("完成"){dismiss()}.keyboardShortcut(.cancelAction)
            }.padding(.horizontal,16).frame(height:48)
        }.frame(width:402,height:510).foregroundColor(.ink).background(Color.paper).tint(.tintLeaf)
            .alert("开启微信自动闲聊？",isPresented:$grantPhone) {
                Button("取消",role:.cancel){}
                Button("同意并开启"){chat.setWeixin(true)}
            } message:{
                Text("绑定人的普通私聊会自动发送给 "+(chat.active?.provider.rawValue ?? "所选模型")+"，可能附带相关记忆和对话并按量计费。日程和待办请使用明确指令，避免被识别成闲聊。")
            }
            .alert(pending?.title ?? "",isPresented:Binding(get:{pending != nil},set:{if !$0 {pending=nil}}),presenting:pending) { target in
                Button("取消",role:.cancel){}
                Button("确认",role:.destructive){remove(target)}
            } message:{ target in Text(target.explanation) }
    }
}
