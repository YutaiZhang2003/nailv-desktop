import SwiftUI
import AppKit

// Reading a paper must never take keyboard focus from another application.
// Only an explicit tap on the local task editor enables typing.
private final class BriefWindow:NSPanel {
    private var editing=false
    override var canBecomeKey:Bool {editing}
    func setEditing(_ on:Bool) {
        editing=on
        if on {
            FlowerEditing.shared.install()
            makeKeyAndOrderFront(nil)
        } else if isKeyWindow {
            makeFirstResponder(nil)
            resignKey()
        }
    }
}

@MainActor final class BriefPanel {
    private var panel:NSPanel?
    private var expiry:Task<Void,Never>?
    private var pinned=false
    private var reading=false
    func close() {
        expiry?.cancel();expiry=nil
        panel?.orderOut(nil);panel=nil
    }
    var canPresent:Bool {panel==nil || (!pinned && !reading)}
    func show(_ edition:BriefEdition,diary:FlowerCalendar,todos:GardenTodos,schedule:ReminderSchedule,
              anchor:NSRect?,avatar:NSImage?,automatic:Bool,calendar:@escaping ()->Void,
              butler:@escaping ()->Void) {
        close()
        let area=(NSScreen.screens.first{screen in anchor.map{screen.visibleFrame.intersects($0)} ?? false} ?? NSScreen.main)?.visibleFrame ?? .zero
        let size=GardenPaper.size
        var origin=NSPoint(x:area.maxX-size.width-24,y:area.maxY-size.height-25)
        if let frame=anchor {
            origin.x=frame.minX-size.width-14
            if origin.x<area.minX {origin.x=frame.maxX+14}
            origin.y=frame.maxY-size.height
        }
        origin.x=min(area.maxX-size.width-8,max(origin.x,area.minX+8))
        origin.y=min(area.maxY-size.height-8,max(origin.y,area.minY+8))
        let p=BriefWindow(contentRect:NSRect(origin:origin,size:size),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        p.title=edition.title;p.isReleasedWhenClosed=false;p.hidesOnDeactivate=false
        p.hasShadow=true;p.backgroundColor = .clear;p.isOpaque=false;p.level = .floating
        p.isMovableByWindowBackground=true;p.collectionBehavior=[.moveToActiveSpace,.ignoresCycle]
        p.acceptsMouseMovedEvents=true
        pinned = !automatic;reading=false
        let paper=GardenPaper(edition:edition,diary:diary,todos:todos,schedule:schedule,avatar:avatar,now:Date(),
            close:{[weak self] in self?.close()},calendar:{ [weak self] in self?.close();calendar() },
            butler:{ [weak self] in self?.close();butler() },
            hold:{[weak self] in self?.pinned=true},
            edit:{[weak p] in p?.setEditing($0)})
        p.contentView=NSHostingView(rootView:paper.onHover{[weak self] over in self?.reading=over})
        panel=p
        p.orderFrontRegardless()
        if automatic {
            expiry=Task { [weak self] in
                try? await Task.sleep(nanoseconds:55_000_000_000)
                while !Task.isCancelled && self?.reading==true {try? await Task.sleep(nanoseconds:2_000_000_000)}
                if !Task.isCancelled,self?.pinned==false {self?.close()}
            }
        }
    }
}

struct GardenPaper:View {
    static let size=CGSize(width:366,height:449)
    let edition:BriefEdition
    @ObservedObject var diary:FlowerCalendar
    @ObservedObject var todos:GardenTodos
    let schedule:ReminderSchedule
    let avatar:NSImage?
    let now:Date
    var close:()->Void = {}
    var calendar:()->Void = {}
    var butler:()->Void = {}
    var hold:()->Void = {}
    var edit:(Bool)->Void = {_ in}
    @State var adding=false
    @State private var offer:[GardenTodo]?
    @State private var result:String?
    private var am:Bool {edition == .morning}
    private var accent:Color {am ? .moss:Color(light:0x5c567e,dark:0xccc4ff)}
    private func hero(_ paper:GardenBrief)->some View {
        ZStack(alignment:.topLeading) {
            LinearGradient(colors:am ? [Color(light:0xf9eed0,dark:0x51432c),Color(light:0xe1edcf,dark:0x36452f)] :
                [Color(light:0x373655,dark:0x353149),Color(light:0x545680,dark:0x47446e)],startPoint:.topLeading,endPoint:.bottomTrailing)
            HStack {
                VStack(alignment:.leading,spacing:6) {
                    Label(paper.dateLabel,systemImage:edition.symbol)
                        .font(.system(size:12,weight:.semibold,design:.rounded))
                        .foregroundColor(am ? .moss:Color(red:1,green:0.88,blue:0.62))
                    Text(edition.title).font(.system(size:25,weight:.bold,design:.serif)).tracking(2)
                    Text(paper.heading).font(.system(size:12.5,weight:.medium)).lineLimit(2)
                }.foregroundColor(am ? .ink:.white)
                Spacer()
                FlowerAvatar(image:avatar,size:64).overlay(Circle().stroke(.white.opacity(0.65),lineWidth:2))
            }.padding(.leading,19).padding(.trailing,38).frame(height:110)
            Button(action:close) {
                Image(systemName:"xmark").font(.system(size:11,weight:.bold))
                    .foregroundColor(am ? .moss:.white).frame(width:24,height:24).background(.white.opacity(0.19),in:Circle())
            }.buttonStyle(.plain).accessibilityLabel("收起报纸").padding(10).frame(maxWidth:.infinity,alignment:.trailing)
        }.frame(height:110)
    }
    private func subtitle(_ title:String,_ count:Int)->some View {
        HStack {
            Text(title).font(.system(size:14,weight:.semibold))
            Text(String(count)).font(.system(size:11,weight:.bold,design:.rounded))
                .padding(.horizontal,7).padding(.vertical,2).background(accent.opacity(0.11),in:Capsule())
            Spacer()
        }.foregroundColor(accent)
    }
    private func empty(_ s:String)->some View {
        Text(s).font(.system(size:13)).foregroundColor(.muted).padding(.vertical,5)
    }
    var body:some View {
        let paper=GardenBrief(edition,diary:diary,todos:todos,schedule:schedule,now:now,hidden:diary.hidesTitles)
        return VStack(spacing:0) {
            hero(paper)
            if adding {
                BriefTodoEditor(todos:todos,tomorrow:!am) { message in
                    adding=false
                    edit(false)
                    result=message
                }
            } else {
                contents(paper)
            }
        }.frame(width:Self.size.width,height:Self.size.height)
        .background(Color.paper).foregroundColor(.ink).font(.system(size:13.5)).tint(accent)
        .clipShape(RoundedRectangle(cornerRadius:20)).overlay(RoundedRectangle(cornerRadius:20).stroke(accent.opacity(0.18)))
        .environment(\.locale,Locale(identifier:"zh_CN"))
    }
    @ViewBuilder private func contents(_ paper:GardenBrief)->some View {
        ScrollView {
            VStack(alignment:.leading,spacing:am ? 10:6) {
                subtitle(paper.agendaLabel,paper.rows.count)
                if paper.rows.isEmpty {empty(diary.readError ? "暂时读不到日历。":"日历留白，慢慢安排。")}
                ForEach(paper.rows) { row in
                    HStack(alignment:.firstTextBaseline,spacing:10) {
                        Text(row.time).monospacedDigit().fontWeight(.medium).foregroundColor(accent)
                        Image(systemName:row.symbol).foregroundColor(accent).frame(width:16)
                        Text(verbatim:row.text).fixedSize(horizontal:false,vertical:true)
                    }
                }
                Divider().padding(.vertical,3)
                HStack {
                    subtitle("还没打勾",paper.tasks.count)
                    if !am && !paper.tasks.isEmpty && !paper.issue && !paper.hidden {
                        Button("把待办移到明天…") {hold();offer=paper.tasks}
                            .buttonStyle(.plain).foregroundColor(accent).font(.system(size:12,weight:.medium))
                            .disabled(offer != nil)
                    }
                }
                if paper.tasks.isEmpty {empty(todos.locked ? "暂时读不到待办。":"待办都清完啦。")}
                ForEach(paper.tasks) { item in
                    HStack(alignment:.firstTextBaseline,spacing:8){
                        Image(systemName:item.priority == .high ? "star.fill":"circle")
                            .font(.system(size:11)).foregroundColor(item.priority == .high ? .orange:accent)
                        Text(verbatim:paper.taskName(item)).fixedSize(horizontal:false,vertical:true)
                        Spacer()
                        if item.day<paper.day {Text("之前").font(.caption).foregroundColor(.muted)}
                    }
                }
                if !am && !paper.finished.isEmpty {
                    Divider().padding(.vertical,3)
                    subtitle("今天完成",paper.completed)
                    if !paper.hidden {
                        ForEach(paper.finished) { item in
                            HStack(alignment:.firstTextBaseline,spacing:8){
                                Image(systemName:"checkmark.circle.fill").foregroundColor(.moss)
                                Text(verbatim:item.title).fixedSize(horizontal:false,vertical:true)
                            }
                        }
                    }
                }
            }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,18).padding(.vertical,am ? 18:12)
        }
        if let result,offer==nil {
            Text(result).font(.system(size:12,weight:.medium)).foregroundColor(accent)
                .padding(.vertical,6).frame(maxWidth:.infinity).background(accent.opacity(0.08))
                .task(id:result) {
                    try? await Task.sleep(nanoseconds:3_500_000_000)
                    if !Task.isCancelled {self.result=nil}
                }
        }
        Divider()
        HStack(spacing:10) {
            if let rows=offer {
                Text("顺延 \(rows.count) 项？").fontWeight(.medium)
                Spacer()
                Button("取消"){offer=nil}
                Button("确认移到明天"){
                    result=todos.carry(rows,today:paper.day,now:Date()) ? "已顺延，可在小管家里撤销。":"待办有变化或同名，未移动。"
                    offer=nil
                }.buttonStyle(.borderedProminent)
            } else {
                action("花店日历","calendar",run:calendar)
                action("打开聊天","bubble.left",run:butler)
                    .help("打开奶绿小管家的对话框")
                action("添加待办","plus",primary:true) {
                    hold()
                    edit(true)
                    adding=true
                }.disabled(todos.locked).opacity(todos.locked ? 0.45:1)
                    .help(todos.locked ? "暂时读不到待办，请先检查本机数据。":"在小报里填写待办，确认后保存到本机")
            }
        }.font(.system(size:13)).padding(.horizontal,16).frame(height:56)
    }
    private func action(_ title:String,_ symbol:String,primary:Bool=false,run:@escaping ()->Void)->some View {
        Button(action:run) {
            HStack(spacing:5) {
                Image(systemName:symbol)
                Text(title).lineLimit(1)
            }.fontWeight(.semibold).frame(maxWidth:.infinity).frame(height:32)
                .foregroundColor(primary ? .paper:accent)
                .background(primary ? accent:accent.opacity(0.09),in:RoundedRectangle(cornerRadius:9))
                .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(title)
    }
}

// A dedicated editor keeps this local action independent from the shared
// conversation, including pending confirmations and unsent AI drafts.
private struct BriefTodoEditor:View {
    @ObservedObject var todos:GardenTodos
    @State var tomorrow:Bool
    let finish:(String?)->Void
    @State private var title=""
    @State private var priority=GardenPriority.normal
    @State private var problem:String?
    @FocusState private var typing:Bool
    private var name:String {title.split(whereSeparator:\.isWhitespace).joined(separator:" ")}
    private var valid:Bool {!todos.locked && (1...60).contains(name.count)}
    private func save() {
        guard valid,let date=FlowerCalendar.calendar.date(byAdding:.day,value:tomorrow ? 1:0,to:Date()) else {return}
        let task=GardenTodo(title:name,day:GardenDay(date),priority:priority)
        guard todos.save(task) else {
            problem=todos.problem ?? "暂时无法保存，请稍后再试。"
            typing=true
            return
        }
        finish(tomorrow ? "已添加到明天的待办。":"已添加到今天的待办。")
    }
    var body:some View {
        VStack(spacing:0) {
            VStack(alignment:.leading,spacing:16) {
                Label("添加待办",systemImage:"checklist").font(.system(size:17,weight:.semibold))
                TextField("比如，回家路上买牛奶",text:$title)
                    .textFieldStyle(.roundedBorder).controlSize(.large).focused($typing)
                    .accessibilityLabel("待办内容").onChange(of:title){_ in problem=nil}
                HStack {
                    Text("日期")
                    Spacer()
                    Picker("日期",selection:$tomorrow) {
                        Text("今天").tag(false)
                        Text("明天").tag(true)
                    }.labelsHidden().pickerStyle(.segmented)
                        .onChange(of:tomorrow){_ in problem=nil}
                }
                HStack {
                    Text("优先级")
                    Spacer()
                    Picker("优先级",selection:$priority) {
                        ForEach(GardenPriority.allCases,id:\.rawValue){Text($0.name).tag($0)}
                    }.labelsHidden().pickerStyle(.segmented)
                }
                if let error=name.count>60 ? "待办最多 60 个字，请缩短一点。":problem {
                    Text(error).font(.system(size:12)).foregroundColor(.red)
                } else {
                    Label("保存在本机，可在小管家里撤销。",systemImage:"lock")
                        .font(.system(size:12)).foregroundColor(.muted)
                }
            }.padding(20)
            Spacer(minLength:0)
            Divider()
            HStack {
                Button("取消"){finish(nil)}.keyboardShortcut(.cancelAction)
                Spacer()
                Button("确认添加",action:save).buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction).disabled(!valid)
            }.padding(.horizontal,16).frame(height:56)
        }.onAppear {typing=true}
    }
}
