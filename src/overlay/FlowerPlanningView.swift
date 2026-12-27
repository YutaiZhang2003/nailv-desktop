import SwiftUI

struct FlowerPlanSeed:Identifiable {
    let id=UUID()
    let text:String
}

struct FlowerPlanningView:View {
    @ObservedObject var model:NailvButler
    @ObservedObject var cloud:FlowerChat
    let seed:FlowerPlanSeed
    let saved:()->Void
    @Environment(\.dismiss) private var dismiss
    @State private var text=""
    @State private var submitted=""
    @State private var result:FlowerSuggestions?
    @State private var chosen:FlowerSlot?
    @State private var title=""
    @State private var problem:String?
    @State private var usingAI=false
    @State private var job:Task<Void,Never>?
    @FocusState private var typing:Bool

    private var planner:FlowerPlanner {FlowerPlanner(diary:model.diary,schedule:model.schedule)}
    private var empty:Bool {text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
    private var validName:Bool {!FlowerEvent.normalized(title).isEmpty && title.count<=60}
    private var privacy:String {
        guard let option=cloud.active else {return "本机查询无需模型。想解析复杂句，可在 AI 对话里选择模型。"}
        return "点「AI 解析」仅将本条要求和本地时间发给 \(option.provider.rawValue)，可能计费。日历与聊天记录留在本机。"
    }
    private func reset() {
        result=nil;chosen=nil;title="";problem=nil;usingAI=false
    }
    private func showError(_ error:Error) {
        reset()
        problem=(error as? ButlerQuestion)?.message ?? FlowerAIError.hint(error)
    }
    private func show(_ request:FlowerPlanRequest,now:Date) throws {
        let plan=try planner.resolve(request,now:now)
        result=plan
        title=plan.original?.title ?? request.name
    }
    private func local(_ question:String) {
        guard job==nil else {return}
        reset()
        submitted=question
        let now=Date()
        do {try show(FlowerPlanRequest.local(question,now:now),now:now)}
        catch {showError(error)}
    }
    private func parse() {
        guard job==nil,!empty else {return}
        reset()
        submitted=text
        let query=text
        let zone=FlowerCalendar.calendar.timeZone.identifier
        job=Task { @MainActor in
            defer {job=nil}
            do {
                let request=try await cloud.interpretPlan(query)
                try Task.checkCancellation()
                guard zone==FlowerCalendar.calendar.timeZone.identifier else {throw ButlerQuestion("时区已变化，请重新查询。")}
                try show(request,now:Date())
                usingAI=true
            } catch { if !Task.isCancelled {showError(error)} }
        }
    }
    private func confirm() {
        guard let result,let chosen,text==submitted,validName,job==nil else {return}
        do {
            let item=try planner.confirm(result,slot:chosen,title:title)
            let verb=result.original == nil ? "已添加":"已改期"
            model.reportPlanning(submitted,result:"\(verb)「\(item.title)」\n\(chosen.dayLabel)  \(item.timeRange) · \(FlowerEvent.label(item.lead))",event:item)
            saved()
            dismiss()
        } catch {showError(error)}
    }

    private var header:some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Label("智能排程",systemImage:"calendar.badge.clock")
                    .font(.system(size:17,weight:.semibold)).foregroundColor(.moss)
                Spacer()
                Text("直播不占空档").font(.system(size:12,weight:.medium)).foregroundColor(.moss)
                    .padding(.horizontal,9).padding(.vertical,4).background(Color.card,in:Capsule())
            }
            TextField("想做什么，哪天有空？",text:$text,axis:.vertical)
                .lineLimit(1...3).textFieldStyle(.roundedBorder).controlSize(.large)
                .focused($typing).disabled(job != nil).onSubmit {if !empty {local(text)}}
            HStack(spacing:10) {
                Button {local(text)} label:{Label("本机查询",systemImage:"magnifyingglass")}
                    .buttonStyle(.borderedProminent).disabled(empty || job != nil)
                Button(action:parse) {Label("AI 解析",systemImage:"sparkles")}
                    .disabled(cloud.active==nil || cloud.working || empty || job != nil)
                Spacer(minLength:0)
                if job != nil {ProgressView().controlSize(.small)}
            }
            Text(privacy).font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true)
        }.padding(16).background(Color.sidebar)
    }

    private var examples:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("试试这样问").font(.system(size:14,weight:.semibold))
            ForEach(["这周哪天下午比较空？找两个小时去健身","下周工作日上午找一个半小时读书","明天有什么安排？"],id:\.self) { phrase in
                Button {
                    text=phrase
                    local(phrase)
                } label:{
                    HStack {
                        Text(phrase)
                        Spacer(minLength:0)
                        Image(systemName:"arrow.up.left").foregroundColor(.moss)
                    }.padding(11).background(Color.card,in:RoundedRectangle(cornerRadius:11)).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Text("改期可以说「把散步改到明天下午」。旧日程按 1 小时预留，可在日历里改时长。")
                .font(.system(size:12)).foregroundColor(.muted).fixedSize(horizontal:false,vertical:true).padding(.top,4)
        }
    }
    private func row(_ slot:FlowerSlot) -> some View {
        let selected=slot==chosen
        return Button {chosen=slot} label:{
            HStack(spacing:10) {
                Image(systemName:selected ? "checkmark.circle.fill":"circle")
                    .foregroundColor(selected ? .moss:.muted).font(.system(size:16))
                Text(slot.dayLabel).font(.system(size:13,weight:.medium))
                Spacer(minLength:4)
                Text(slot.timeLabel).monospacedDigit().font(.system(size:14,weight:.semibold)).foregroundColor(.moss)
            }.padding(11).background(selected ? Color.sidebar:Color.card,in:RoundedRectangle(cornerRadius:11))
                .overlay(RoundedRectangle(cornerRadius:11).stroke(Color.moss.opacity(selected ? 0.65:0.08)))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
            .help("这个时段内，当天共有 "+FlowerEvent.length(slot.free)+" 空闲")
    }
    @ViewBuilder private func options(_ plan:FlowerSuggestions) -> some View {
        let agenda=plan.request.action == .agenda
        HStack {
            Text(agenda ? "个人安排":"建议时段").font(.system(size:14,weight:.semibold))
            Spacer()
            Text(usingAI ? "AI 解析 · 本机核对":"本机查询").font(.system(size:12)).foregroundColor(.moss)
        }
        Text(plan.summary).font(.system(size:12)).monospacedDigit().foregroundColor(.muted)
            .fixedSize(horizontal:false,vertical:true)
        if agenda {
            if plan.agenda.isEmpty {Text("这段时间没有个人安排。").foregroundColor(.moss)}
            ForEach(plan.agenda,id:\.self) {line in
                Text(verbatim:line).lineSpacing(4).textSelection(.enabled).frame(maxWidth:.infinity,alignment:.leading)
                    .padding(11).background(Color.card,in:RoundedRectangle(cornerRadius:11))
            }
        } else {
            if let old=plan.original {
                Text("改期「\(old.title)」\n原定 \(FlowerPlanRequest.day(old.start))  \(old.timeRange)")
                    .fixedSize(horizontal:false,vertical:true)
            } else if !plan.slots.isEmpty {
                TextField("日程名称（保存前填写）",text:$title).textFieldStyle(.roundedBorder)
                    .accessibilityLabel("日程名称")
                if title.count>60 {Text("名称请控制在 60 个字以内。").foregroundColor(.red)}
            }
            if plan.slots.isEmpty {
                Text("没找到符合要求的连续空档。可以放宽日期、换个时段或缩短时长。")
                    .fixedSize(horizontal:false,vertical:true).foregroundColor(.muted)
            } else {
                ForEach(plan.slots) {slot in row(slot)}
            }
        }
    }
    private var footer:some View {
        HStack(spacing:10) {
            Button("关闭") {job?.cancel();dismiss()}.keyboardShortcut(.cancelAction)
            Spacer(minLength:0)
            if let plan=result,!plan.slots.isEmpty {
                if let chosen {
                    Text(chosen.dayLabel+"\n"+chosen.timeLabel).font(.system(size:11)).monospacedDigit()
                        .foregroundColor(.moss).multilineTextAlignment(.trailing)
                } else {Text("选择一个时段").font(.system(size:12)).foregroundColor(.muted)}
                Button(plan.original==nil ? "确认添加":"确认改期",action:confirm)
                    .buttonStyle(.borderedProminent).disabled(chosen==nil || !validName || text != submitted)
            } else {
                Text("确认后才会写入日历").font(.system(size:12)).foregroundColor(.muted)
            }
        }.frame(height:32).padding(.horizontal,16).padding(.vertical,10)
    }
    var body:some View {
        VStack(spacing:0) {
            header
            Divider()
            ScrollView {
                LazyVStack(alignment:.leading,spacing:9) {
                    if let problem {Text(problem).foregroundColor(.red).fixedSize(horizontal:false,vertical:true)}
                    if job != nil {Text("正在解析这条要求…").foregroundColor(.muted)}
                    else if let result {options(result)}
                    else {examples}
                }.padding(16)
            }.id(submitted)
            Divider()
            footer
        }.frame(width:396,height:500)
            .background(Color.paper).foregroundColor(.ink).tint(.tintLeaf)
            .environment(\.locale,Locale(identifier:"zh_CN"))
            .onAppear {
                text=seed.text
                if !seed.text.butlerTrimmed.isEmpty {local(seed.text)}
                else {typing=true}
            }
            .onChange(of:text) { value in if value != submitted {reset()} }
            .onDisappear {job?.cancel()}
    }
}
