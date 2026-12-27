import SwiftUI

private extension Color {
    static let broadcast = Color(light:0xb45a26,dark:0xffb477)
}

struct CalendarZoneLabel: View {
    @ObservedObject var diary: FlowerCalendar
    var body: some View {
        Label("跟随 Mac · " + diary.zoneLabel,systemImage:"globe")
            .font(.system(size:12,weight:.medium)).monospacedDigit().lineLimit(1)
            .foregroundColor(.moss)
            .help("自动跟随系统时区 · " + FlowerCalendar.calendar.timeZone.identifier)
    }
}

struct FlowerCalendarView: View {
    @ObservedObject var model: FlowerSettings
    @ObservedObject var diary: FlowerCalendar
    var allowLiveSync = true
    @State private var editor: FlowerEvent?
    private var cal: Calendar { FlowerCalendar.calendar }
    private let week = ["一","二","三","四","五","六","日"]

    private struct Entry: Identifiable {
        var id: String
        let date: Date
        let title: String
        let note: String
        let item: FlowerEvent?
    }
    private var agenda: [Entry] {
        var list = diary.events(on:diary.selected).map {
            Entry(id:$0.id.uuidString,date:$0.start,title:$0.title,note:($0.isLive ? "直播 · " : $0.recurrenceNote+FlowerEvent.length($0.minutes)+" · ")+$0.status,item:$0)
        }
        for rule in model.schedule.rules where rule.runs(on:diary.selected) {
            list.append(Entry(id:rule.activity.rawValue,date:rule.scheduled(on:diary.selected),
                              title:rule.activity.spec.title,note:rule.activity.frequency,item:nil))
        }
        return list.sorted { $0.date < $1.date }
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack(spacing:11) {
                Button { diary.moveMonth(-1) } label: {
                    Image(systemName:"chevron.left").frame(width:21,height:23)
                }.buttonStyle(.plain).accessibilityLabel("上个月")
                Text(verbatim:"\(cal.component(.year,from:diary.selected)) 年 \(cal.component(.month,from:diary.selected)) 月")
                    .font(.system(size:16,weight:.semibold)).monospacedDigit().frame(width:110)
                Button { diary.moveMonth(1) } label: {
                    Image(systemName:"chevron.right").frame(width:21,height:23)
                }.buttonStyle(.plain).accessibilityLabel("下个月")
                Button("今天") { diary.selected = cal.startOfDay(for:Date()) }
                Spacer()
                Button { editor = diary.draft() } label: {
                    Label("添加日程",systemImage:"plus")
                }.buttonStyle(.borderedProminent).disabled(diary.readError)
            }
            HStack(alignment:.top,spacing:12) {
                month
                day
            }.frame(height:341)
            if allowLiveSync { LiveControls(sync:model.live,diary:diary) }
        }
        .sheet(item:$editor) { item in
            EventEditor(diary:diary,draft:item,preview:{ model.change(.previewEvent($0)) })
        }
    }

    private var month: some View {
        let days = FlowerCalendar.days(containing:diary.selected)
        let dots = Set(days.filter { day in diary.events.contains { !$0.isLive && $0.instance(on:day,cal:cal) != nil } })
        let live = Set(diary.events.filter(\.isLive).map { cal.startOfDay(for:$0.start) })
        return VStack(spacing:0) {
            HStack(spacing:0) {
                ForEach(week,id:\.self) { name in
                    Text(name).font(.system(size:12,weight:.medium)).foregroundColor(.muted).frame(width:36)
                }
            }.frame(height:34)
            Divider().padding(.bottom,5)
            ForEach(0..<6,id:\.self) { row in
                HStack(spacing:0) {
                    ForEach(0..<7,id:\.self) { col in
                        let date = days[row*7+col]
                        dayButton(date,marked:dots.contains(date),live:live.contains(date))
                    }
                }.frame(height:39)
            }
            Divider().padding(.vertical,10)
            HStack(spacing:6) {
                Circle().fill(Color.tintLeaf).frame(width:5,height:5)
                Text("日程")
                Spacer()
                Circle().fill(Color.broadcast).frame(width:5,height:5)
                Text("直播")
                Spacer()
                Circle().stroke(Color.moss).frame(width:12,height:12)
                Text("今天")
            }.font(.system(size:12)).foregroundColor(.muted).padding(.horizontal,10)
        }.padding(.top,7).padding(.horizontal,8)
            .frame(width:270,height:341,alignment:.top).calendarBox()
    }

    private func dayButton(_ date:Date, marked:Bool, live:Bool) -> some View {
        let selected = cal.isDate(date,inSameDayAs:diary.selected)
        let today = cal.isDateInToday(date)
        let inside = cal.isDate(date,equalTo:diary.selected,toGranularity:.month)
        return Button {
            diary.selected = date
        } label: {
            ZStack {
                Circle().fill(selected ? Color.tintLeaf : .clear).frame(width:31,height:31)
                if today && !selected {
                    Circle().stroke(Color.moss,lineWidth:1.1).frame(width:30,height:30)
                }
                Text(String(cal.component(.day,from:date)))
                    .font(.system(size:14,weight:selected || today ? .bold : .regular,design:.rounded))
                    .foregroundColor(selected ? .white : inside ? .ink : .muted.opacity(0.55))
                    .offset(y:marked || live ? -2 : 0)
                HStack(spacing:2) {
                    if marked { Circle().fill(selected ? .white : Color.moss).frame(width:4,height:4) }
                    if live { Circle().fill(selected ? Color.yellow : .broadcast).frame(width:4,height:4) }
                }.offset(y:10)
            }.frame(width:36,height:38).contentShape(Rectangle())
        }.buttonStyle(.plain)
        .accessibilityLabel("\(cal.component(.month,from:date)) 月 \(cal.component(.day,from:date)) 日" + (marked ? "，有日程" : "") + (live ? "，有直播" : ""))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var day: some View {
        let date = diary.selected
        let weekday = week[(cal.component(.weekday,from:date)+5)%7]
        let items = agenda
        return VStack(spacing:0) {
            HStack {
                Text("\(cal.component(.month,from:date)) 月 \(cal.component(.day,from:date)) 日  周\(weekday)")
                    .font(.system(size:14,weight:.semibold))
                Spacer()
                Text("\(items.count) 项").font(.system(size:12)).foregroundColor(.muted)
            }.padding(.horizontal,13).frame(height:42)
            Divider()
            if items.isEmpty {
                VStack(spacing:10) {
                    Image(systemName:"calendar.badge.plus").font(.system(size:27)).foregroundColor(.moss)
                    Text("这一天还没有安排").font(.system(size:13)).foregroundColor(.muted)
                    Button("添加日程") { editor = diary.draft() }.disabled(diary.readError)
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    VStack(spacing:1) {
                        ForEach(items) { row in
                            Button {
                                if let item = row.item { editor = item }
                                else { model.page = .schedule }
                            } label: {
                                HStack(spacing:9) {
                                    Text(ReminderSchedule.clock(row.date)).monospacedDigit()
                                        .font(.system(size:12,weight:.medium)).foregroundColor(.moss)
                                    VStack(alignment:.leading,spacing:3) {
                                        Text(row.title).font(.system(size:13,weight:.semibold)).lineLimit(1)
                                        Text(row.note).font(.system(size:11)).foregroundColor(row.item?.isLive == true ? .broadcast : .muted).lineLimit(1)
                                    }
                                    Spacer(minLength:0)
                                    Image(systemName:row.item == nil ? "repeat" : "chevron.right")
                                        .font(.system(size:11)).foregroundColor(.muted)
                                }.padding(.horizontal,9).frame(height:50)
                                    .background(RoundedRectangle(cornerRadius:9).fill(row.item == nil ? .clear : Color.sidebar))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).help(row.item == nil ? "打开日常提醒" : row.title + " · 点击编辑")
                        }
                    }.padding(6)
                }.id(date)
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).calendarBox()
    }
}

struct LiveControls: View {
    @ObservedObject var sync: LiveSchedule
    @ObservedObject var diary: FlowerCalendar
    private func date(_ value:Date, _ cal:Calendar = FlowerCalendar.calendar) -> String {
        "\(cal.component(.month,from:value))/\(cal.component(.day,from:value))"
    }
    private var status: String {
        if diary.readError { return "日历数据无法读取，已保留原文件。" }
        if sync.running { return "正在获取明前奶绿的直播安排…" }
        if let message = sync.message { return message }
        if let last = sync.success {
            let when = date(last) + " " + ReminderSchedule.clock(last)
            return "\(when) 已同步" + (sync.automatic ? " · 每天当地 00:00 更新" : " · 自动同步已关闭")
        }
        return "获取明前奶绿的公开排期，默认准时提醒。"
    }
    private var detail: String {
        guard let source = sync.source, let through = sync.through else { return "仅读取公开日程，不上传本机日历。" }
        return source.label + " 的原始排期至北京时间 " + date(through,LaplaceFeed.beijing) + "。开播时间已换算为本地时间。"
    }
    var body: some View {
        VStack(alignment:.leading,spacing:7) {
            HStack(spacing:10) {
                Toggle("每日同步直播日历",isOn:Binding(get:{sync.automatic},set:{sync.setAutomatic($0)}))
                    .toggleStyle(.switch).controlSize(.small).fixedSize().disabled(diary.readError)
                    .help("按 Mac 当前时区每天零点同步，休眠时顺延至唤醒。关闭后保留已导入场次和提醒。")
                if sync.running { ProgressView().controlSize(.small) }
                Spacer(minLength:0)
                Link("LAPLACE ↗",destination:LaplaceFeed.web).font(.system(size:12,weight:.medium))
                    .foregroundColor(.moss).help("查看 LAPLACE 的公开直播日程")
                TimelineView(.explicit([Date(),sync.retryAt].sorted())) { _ in
                    let wait = sync.retryAt > Date()
                    Button("立即同步") { sync.sync() }.disabled(sync.running || diary.readError || wait)
                        .help(wait ? "每分钟可同步一次" : "从 LAPLACE 获取最新直播安排")
                }.id(sync.retryAt).fixedSize()
            }
            HStack(spacing:4) {
                Text(status).lineLimit(1).foregroundColor(diary.readError ? .red : .muted)
                    .help(detail)
                Spacer(minLength:0)
                TimelineView(.everyMinute) { context in
                    if let next = diary.events.first(where:{ $0.isLive && $0.start > context.date }) {
                        Button("下场 \(date(next.start)) \(ReminderSchedule.clock(next.start)) ›") {
                            diary.selected = FlowerCalendar.calendar.startOfDay(for:next.start)
                        }.buttonStyle(.plain).foregroundColor(.broadcast).help("按 Mac 本地时间显示 · " + next.title)
                    } else {
                        Text(sync.success == nil ? "按 Mac 本地时间显示" : "暂无后续场次").foregroundColor(.muted)
                    }
                }.fixedSize()
            }.font(.system(size:12)).monospacedDigit()
        }.padding(.horizontal,2).font(.system(size:13))
    }
}

private extension View {
    func calendarBox() -> some View {
        background(RoundedRectangle(cornerRadius:13).fill(Color.card))
            .overlay(RoundedRectangle(cornerRadius:13).stroke(Color.moss.opacity(0.15)))
    }
}

struct EventEditor: View {
    @ObservedObject var diary: FlowerCalendar
    @State var draft: FlowerEvent
    let preview: (FlowerEvent)->Void
    @State private var deleting = false
    @State private var failed = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var typing: Bool
    @State private var original: FlowerEvent?
    @State private var kind:FlowerRepeat.Kind?
    @State private var weekly:Set<Int>
    @State private var whole=false
    @State private var limited:Bool
    @State private var end:Date
    init(diary:FlowerCalendar, draft:FlowerEvent, preview:@escaping (FlowerEvent)->Void) {
        self.diary=diary
        _draft=State(initialValue:draft)
        _original=State(initialValue:diary.events.contains(where:{$0.id==draft.id}) ? draft:nil)
        _kind=State(initialValue:draft.recurrence?.kind)
        _weekly=State(initialValue:Set(draft.recurrence?.weekdays ?? []))
        _limited=State(initialValue:draft.recurrence?.until != nil)
        _end=State(initialValue:draft.recurrence?.until?.date() ?? FlowerCalendar.calendar.date(byAdding:.month,value:3,to:draft.start)!)
        self.preview=preview
    }
    private var existing:Bool { original != nil }
    private var changed:Bool { original.map { !diary.isCurrent($0) } ?? false }
    private var single:Bool { original?.recurrence != nil && !whole }
    private var updated:FlowerEvent {
        var copy=draft
        copy.recurrence=nil
        if let kind,!draft.isLive,!single {
            if copy.trip != nil && FlowerEvent.choices.contains(copy.lead) {copy.trip=nil}
            copy.recurrence=FlowerRepeat(kind,start:draft.start,weekdays:Array(weekly),until:limited ? GardenDay(end):nil)
        }
        return copy
    }
    private var valid: Bool {
        guard !FlowerEvent.normalized(draft.title).isEmpty && draft.title.count<=60 && updated.validLead else {return false}
        if let rule=updated.recurrence {
            if rule.kind == .weekly && weekly.isEmpty {return false}
            return rule.valid && rule.first(onOrAfter:FlowerCalendar.calendar.startOfDay(for:draft.start)) != nil
        }
        return true
    }
    private func save() {
        if single,let original {
            if original==draft || diary.except(original,replacement:updated) {dismiss()} else {failed=true}
        } else if diary.save(updated,replacing:original) { dismiss() } else {failed=true}
    }
    @ViewBuilder private var repeatControls:some View {
        if !draft.isLive && !single {
            HStack {
                Label("重复",systemImage:"repeat")
                Spacer()
                Picker("重复",selection:$kind) {
                    if original?.recurrence == nil {Text("不重复").tag(nil as FlowerRepeat.Kind?)}
                    ForEach(FlowerRepeat.Kind.allCases) { item in
                        Text(item.rawValue).tag(Optional(item))
                    }
                }.labelsHidden().frame(width:161).onChange(of:kind) { value in
                    if value == .weekly && weekly.isEmpty { weekly=[FlowerRepeat.weekday(draft.start,FlowerCalendar.calendar)] }
                }
            }
            if kind == .weekly {
                HStack {
                    ForEach(1...7,id:\.self) { day in
                        Button {
                            if weekly.contains(day) {weekly.remove(day)} else {weekly.insert(day)}
                        } label:{
                            Text(FlowerRepeat.names[day-1]).font(.system(size:13,weight:.medium))
                                .frame(maxWidth:.infinity).frame(height:30)
                                .foregroundColor(weekly.contains(day) ? .white:.moss)
                                .background(weekly.contains(day) ? Color.tintLeaf:Color.sidebar,in:Capsule())
                        }.buttonStyle(.plain).accessibilityLabel("周"+FlowerRepeat.names[day-1])
                            .accessibilityAddTraits(weekly.contains(day) ? .isSelected:[])
                    }
                }
            }
            if kind != nil {
                HStack {
                    Toggle("设置结束日期",isOn:$limited)
                    Spacer()
                    if limited {
                        DatePicker("结束日期",selection:$end,displayedComponents:.date).labelsHidden().datePickerStyle(.field)
                    } else {Text("一直重复").foregroundColor(.muted)}
                }
            }
        }
    }
    private var suggestions: some View {
        HStack(spacing:8) {
            ForEach(DayPreset.suggestions) { preset in
                Button {
                    preset.apply(to:&draft)
                    typing = false
                } label: {
                    VStack(spacing:4) {
                        Label(preset.title,systemImage:preset.symbol).font(.system(size:13,weight:.medium))
                        Text(preset.clock).font(.system(size:12)).monospacedDigit().foregroundColor(.muted)
                    }
                    .frame(maxWidth:.infinity).padding(.vertical,8)
                    .background(Color.sidebar,in:RoundedRectangle(cornerRadius:10))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain).foregroundColor(.moss)
                 .help("填入\(preset.title)和时间，保存前可以修改")
            }
        }
    }
    private var timing: String {
        if changed { return "这条日程已变更，请关闭后重新打开。" }
        if draft.isLive && !existing { return "排期已变更，请关闭后重新选择直播。" }
        if draft.isLive && draft.start < Date() { return "已过预定开播时间，不会补发提醒。" }
        if let rule=updated.recurrence {
            if !updated.validLead {return "自定义出门时间只适用于单次日程。改成重复前，请选择一个常规提醒时间。"}
            if rule.kind == .weekly && weekly.isEmpty {return "请至少选择一个星期。"}
            if !valid {return "请检查日程名称、开始和结束日期。"}
            let after=Date().addingTimeInterval(Double(max(0,draft.lead))*60)
            let dates=rule.first(onOrAfter:after,skipping:draft.skippedDays)
            let next=dates.map { d in
                let g=GardenDay(d)
                return "\(g.month) 月 \(g.day) 日 "+ReminderSchedule.clock(d)
            } ?? "无后续日期"
            return rule.summary+" · "+(dates == nil ? next : "下次 "+next)
        }
        if single {return "修改只影响当前日期。其他日期仍按原规则重复。"}
        if draft.lead < 0 { return "只在日历中保留，不弹出提醒。" }
        let now = Date()
        if let stored = diary.events.first(where: { $0.id == draft.id }),
           stored.start == draft.start, stored.lead == draft.lead,
           stored.status != FlowerEvent.label(draft.lead) { return "当前状态为「" + stored.status + "」。" }
        if draft.start.addingTimeInterval(60) <= now { return "开始时间已过。保存后只在日历中保留。" }
        if draft.planned <= now { return "已到提醒时间，保存后会立即提醒。" }
        let parts = FlowerCalendar.calendar.dateComponents([.month,.day],from:draft.planned)
        return "\(parts.month!) 月 \(parts.day!) 日 \(ReminderSchedule.clock(draft.planned)) 在弹幕机提醒。"
    }
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            Label(draft.isLive ? "明前奶绿 · 直播安排" : existing ? "编辑日程" : "添加日程",systemImage:draft.isLive ? "dot.radiowaves.left.and.right" : "calendar")
                .font(.system(size:19,weight:.bold)).foregroundColor(.moss)
            if let old=original,let rule=old.recurrence {
                Picker("修改范围",selection:$whole) {
                    Text("仅这次").tag(false)
                    Text("整组").tag(true)
                }.pickerStyle(.segmented)
                .onChange(of:whole) { all in
                    let cal=FlowerCalendar.calendar
                    let target=all ? rule.anchor.date(in:cal) ?? old.start : old.start
                    draft.start=cal.date(bySettingHour:cal.component(.hour,from:draft.start),minute:cal.component(.minute,from:draft.start),second:0,of:target) ?? target
                }
            }
            if draft.isLive {
                Text(draft.title).font(.system(size:16,weight:.medium)).fixedSize(horizontal:false,vertical:true)
            } else {
                VStack(spacing:10) {
                    if !existing { suggestions }
                    TextField("日程名称",text:$draft.title).textFieldStyle(.roundedBorder)
                        .controlSize(.large).focused($typing)
                }
            }
            HStack {
                Text(draft.isLive ? "开播时间（Mac 本地时间）" : "开始时间")
                Spacer()
                if draft.isLive {
                    Text(CalendarReminder(draft).timeLabel).monospacedDigit()
                } else {
                    DatePicker("开始时间",selection:$draft.start,displayedComponents:[.date,.hourAndMinute])
                        .labelsHidden().datePickerStyle(.field).environment(\.timeZone,FlowerCalendar.calendar.timeZone)
                }
            }
            if !draft.isLive {
                HStack {
                    Text("占用时长")
                    Spacer()
                    Menu {
                        ForEach([15,30,45,60,90,120,150,180,240,360,480],id:\.self) { n in
                            Button(FlowerEvent.length(n)) { draft.durationMinutes=n }
                        }
                    } label: { Text(FlowerEvent.length(draft.minutes)) }
                    .frame(width:131).accessibilityLabel("占用时长")
                    Stepper("调整时长",value:Binding(get:{draft.minutes},set:{draft.durationMinutes=$0}),in:1...1440,step:5)
                        .labelsHidden()
                }.help("排程会留出这段时间。旧日程默认为 1 小时，调整时长不会改变提醒时间。")
            }
            repeatControls
            HStack {
                Text("弹幕提醒")
                Spacer()
                Picker("弹幕提醒",selection:$draft.lead) {
                    ForEach(draft.leadChoices,id:\.self) { Text(FlowerEvent.label($0)).tag($0) }
                }.labelsHidden().frame(width:161)
            }
            .disabled(draft.isLive && (!existing || draft.start <= Date()))
            Text(draft.title.count > 60 ? "名称请控制在 60 个字以内。" : timing)
                .font(.system(size:12)).foregroundColor(draft.title.count > 60 ? .red : .muted)
            Divider()
            HStack {
                if draft.isLive {
                    Link("直播间 ↗",destination:LaplaceFeed.room).foregroundColor(.moss)
                } else if existing && !changed {
                    Button(single ? "跳过本次":whole ? "删除整组":"删除",role:.destructive) { deleting = true }
                }
                Button("预览") {
                    let item=updated
                    let first=FlowerCalendar.calendar.startOfDay(for:draft.start)
                    preview(item.firstInstance(from:max(first,Date())) ?? item.firstInstance(from:first) ?? item)
                }.disabled(!valid || changed)
                Spacer()
                if changed || (draft.isLive && (!existing || draft.start <= Date())) {
                    Button("关闭") { dismiss() }.keyboardShortcut(.defaultAction)
                } else {
                    Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                    Button("保存") { save() }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent).disabled(!valid)
                }
            }
        }.padding(24).frame(width:423).background(Color.paper).tint(.tintLeaf)
            .environment(\.locale,Locale(identifier:"zh_CN"))
            .onAppear { typing = !draft.isLive }
            .alert(single ? "跳过这次日程？":whole ? "删除整组重复日程？":"删除这条日程？",isPresented:$deleting) {
                Button("取消",role:.cancel) {}
                Button(single ? "跳过":"删除",role:.destructive) {
                    if let original, single ? diary.except(original) : diary.remove(draft.id,matching:original) { dismiss() } else { failed=true }
                }
            } message: { Text(single ? "其他日期不受影响。":whole ? "这条规则生成的所有日程都会移除。":"这条日程和它的提醒将一起移除。") }
            .alert("暂时无法保存日程",isPresented:$failed) { Button("知道了") {} }
    }
}
