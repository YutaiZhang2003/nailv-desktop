import AppKit
import Foundation
import ImageIO

let app = NSApplication.shared
do {
    let key="AXTrustedCheckOptionTargetBundleIdentifier"
    let prompt="AXTrustedCheckOptionPrompt"
    for client in [TaskSource.chat,TaskSource.gpt] {
        let check=ChatAccess.options(for:client,prompt:false,scoped:true)
        assert(check[key] as? String == client.bundleID && check[prompt] as? Bool == false)
        let ask=ChatAccess.options(for:client,prompt:true,scoped:true)
        assert(ask[key] as? String == client.bundleID && ask[prompt] as? Bool == true)
        let legacy=ChatAccess.options(for:client,prompt:true,scoped:false)
        assert(legacy.isEmpty)
    }
    assert(ChatAccess.options(for:.codex,prompt:true,scoped:true).isEmpty)
    print("PASS   per-client requests, silent checks, no wildcard or legacy expansion")
}
app.setActivationPolicy(.prohibited)
// Offscreen guide with fake callbacks only. Never request OS access in tests.
func guideChecks() {
    let domain="io.github.nailv-desktop.guide-test."+UUID().uuidString
    let prefs=UserDefaults(suiteName:domain)!
    defer {prefs.removePersistentDomain(forName:domain)}
    assert(!ChatAccess.shouldOffer(supported:false,installed:[.gpt,.chat],prefs:prefs))
    assert(!ChatAccess.shouldOffer(supported:true,installed:[],prefs:prefs))
    assert(ChatAccess.shouldOffer(supported:true,installed:[.chat],prefs:prefs))
    prefs.set(true,forKey:ChatAccess.introKey)
    assert(!ChatAccess.shouldOffer(supported:true,installed:[.gpt,.chat],prefs:prefs))
    var requests=[Set<TaskSource>]()
    var closed=0
    func make(_ available:Set<TaskSource>,initial:Set<TaskSource> = [],first:Bool=true)->AccessGuide {
        let panel=AccessGuide(available:available,initial:initial,firstLaunch:first)
        panel.apply={requests.append($0)}
        panel.onClose={closed+=1}
        panel.window.appearance=NSAppearance(named:.aqua)
        return panel
    }
    func button(_ g:AccessGuide,_ title:String)->NSButton {
        let buttons=g.window.contentView!.subviews.compactMap{$0 as? NSButton}
        guard let b=buttons.first(where:{$0.title==title}) else {fatalError("Missing button "+title)}
        return b
    }
    func preview(_ g:AccessGuide,_ name:String) {
        let v=g.window.contentView!
        v.layoutSubtreeIfNeeded()
        for item in v.subviews {
            assert(v.bounds.contains(item.frame))
            if let label=item as? NSTextField,let cell=label.cell {
                let required=cell.cellSize(forBounds:rect(0,0,label.bounds.width,999))
                assert(required.height <= label.bounds.height + 2,"Clipped text: "+label.stringValue)
            }
        }
        let bitmap=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(v.bounds.width)*2,pixelsHigh:Int(v.bounds.height)*2,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        bitmap.size=v.bounds.size
        v.cacheDisplay(in:v.bounds,to:bitmap)
        try! bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name+".png"))
    }
    let skip=make([.chat])
    assert(!button(skip,"ChatGPT").isEnabled && !button(skip,"申请权限").isEnabled)
    assert(button(skip,"Claude").state == .off)
    button(skip,"暂时跳过").performClick(nil)
    assert(requests.isEmpty && closed==1)
    let one=make([.chat])
    button(one,"Claude").performClick(nil)
    assert(one.selection == [.chat] && requests.isEmpty)
    button(one,"申请权限").performClick(nil)
    assert(requests==[[.chat]] && one.requesting)
    button(one,"重新申请").performClick(nil)
    assert(requests==[[.chat],[.chat]])
    button(one,"完成").performClick(nil)
    let both=make([.chat,.gpt])
    assert(both.selection.isEmpty && !button(both,"申请权限").isEnabled)
    button(both,"ChatGPT").performClick(nil)
    button(both,"Claude").performClick(nil)
    assert(requests.count==2 && both.selection==[.chat,.gpt])
    preview(both,"guide-select")
    both.status={app in app == .gpt ? .permission : .online}
    button(both,"申请权限").performClick(nil)
    assert(requests.count==3 && requests.last==[.gpt,.chat])
    preview(both,"guide-settings")
    both.window.appearance=NSAppearance(named:.darkAqua)
    preview(both,"guide-dark")
    both.status={_ in .online}
    both.refresh()
    let live=both.window.contentView!.subviews.compactMap{$0 as? NSTextField}.filter{$0.stringValue.contains("已连接")}
    assert(live.count==2)
    button(both,"上一步").performClick(nil)
    assert(both.selection==[.chat,.gpt] && !both.requesting)
    button(both,"Claude").performClick(nil)
    button(both,"ChatGPT").performClick(nil)
    assert(button(both,"只用本地任务").isEnabled)
    button(both,"取消").performClick(nil)
    assert(requests.count==3)
    let change=make([.chat,.gpt],initial:[.gpt,.chat],first:false)
    button(change,"Claude").performClick(nil)
    button(change,"ChatGPT").performClick(nil)
    button(change,"只用本地任务").performClick(nil)
    assert(requests.last?.isEmpty==true && closed==4)
    print("PASS   guide offer, skip, missing client, no implicit grant, one or both, retry, live status, local-only")

    MainActor.assumeIsolated {
        let title="每日同步直播日历"
        let all:Set<TaskSource>=[.chat,.gpt]
        var chatCalls=[Set<TaskSource>]()
        @MainActor func inputs(previous:Bool?=nil)->LiveSchedule {
            prefs.removePersistentDomain(forName:domain)
            if let previous {prefs.set(previous,forKey:"liveSchedule.automatic")}
            return LiveSchedule(prefs:prefs,diary:FlowerCalendar(prefs:prefs)) {
                throw URLError(.notConnectedToInternet)
            }
        }
        @MainActor func offer(_ sync:LiveSchedule,_ clients:Set<TaskSource>,supported:Bool=true)->AccessGuide? {
            let panel=ChatAccess.firstGuide(supported:supported,installed:clients,initial:[],prefs:prefs,live:sync)
            panel?.apply={chatCalls.append($0)}
            panel?.window.appearance=NSAppearance(named:.aqua)
            return panel
        }
        for cancel in [true,false] {
            let sync=inputs()
            let g=offer(sync,all)!
            assert(button(g,title).state == .off && !button(g,"保存设置").isEnabled)
            button(g,title).performClick(nil)
            assert(!sync.automatic && !sync.running && button(g,"开启同步").isEnabled)
            if cancel { button(g,"暂时跳过").performClick(nil) } else { g.window.close() }
            let restart=LiveSchedule(prefs:prefs,diary:FlowerCalendar(prefs:prefs))
            assert(!restart.automatic && offer(restart,all)==nil && chatCalls.isEmpty)
            assert(prefs.object(forKey:"liveSchedule.attempt")==nil)
        }
        for (installed,supported) in [(all,false),(Set<TaskSource>(),true),(all,true)] {
            let sync=inputs()
            let g=offer(sync,installed,supported:supported)!
            let chats=supported && !installed.isEmpty
            let buttons=g.window.contentView!.subviews.compactMap{$0 as? NSButton}
            assert(buttons.contains{$0.title=="Claude"} == chats)
            assert(prefs.bool(forKey:ChatAccess.introKey)==chats)
            button(g,title).performClick(nil)
            preview(g,chats ? "guide-welcome":"guide-calendar")
            g.window.appearance=NSAppearance(named:.darkAqua)
            preview(g,chats ? "guide-welcome-dark":"guide-calendar-dark")
            button(g,"开启同步").performClick(nil)
            assert(sync.automatic && sync.running && chatCalls.isEmpty && !g.requesting)
            assert(prefs.object(forKey:"liveSchedule.attempt") != nil)
            let reload=LiveSchedule(prefs:prefs,diary:FlowerCalendar(prefs:prefs))
            assert(reload.automatic && offer(reload,installed,supported:supported)==nil)
            if !chats {
                let later=offer(reload,all)!
                assert(button(later,"申请权限").isEnabled==false)
                button(later,"暂时跳过").performClick(nil)
                assert(reload.automatic)
            }
        }
        for choice in [true,false] {
            let sync=inputs(previous:choice)
            prefs.set(true,forKey:ChatAccess.introKey)
            assert(offer(sync,all)==nil && sync.automatic==choice)
        }
        for withCalendar in [false,true] {
            let sync=inputs()
            let g=offer(sync,all)!
            button(g,title).performClick(nil)
            if !withCalendar {button(g,title).performClick(nil)}
            button(g,"Claude").performClick(nil)
            if withCalendar {preview(g,"guide-combined")}
            button(g,withCalendar ? "开启同步并申请聊天权限" : "申请聊天权限").performClick(nil)
            assert(g.requesting && sync.automatic==withCalendar && chatCalls.last==[.chat])
            preview(g,"guide-after-welcome")
            button(g,"重新申请").performClick(nil)
            button(g,"上一步").performClick(nil)
            button(g,"取消").performClick(nil)
            assert(sync.automatic==withCalendar)
        }
        assert(chatCalls==[[.chat],[.chat],[.chat],[.chat]])
        print("PASS   independent calendar onboarding, offline skip/close, unsupported or absent clients, later chat, both, retry and upgrades")
    }
}
guideChecks()

let view = Board(avatar:NSImage(contentsOfFile:"Portrait.png"))
let win = NSPanel(contentRect:view.frame,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
win.isOpaque = false
win.backgroundColor = .clear
win.contentView = view
let fake = [
    ("优化奶绿的扶眼镜动作","fileChange",882),
    ("检查新版任务弹幕的点击跳转","reasoning",187),
    ("运行桌宠动画测试","commandExecution",48),
    ("更新项目文档","webSearch",22),
    ("检查新的动效","mcpToolCall",12)
]
let now: Int64 = 1800000000
var data = fake.map { TaskRow(id:UUID().uuidString.lowercased(),name:$0.0,started:now-Int64($0.2),event:$0.1,eventTime:now) }
data[2].source = .cowork
data[3].source = .cowork
view.issue = nil
view.now = now
view.onReflow = {
    win.setContentSize(view.requiredSize)
    view.setFrameSize(view.requiredSize)
}
func savePreview(_ name:String,scale:Int=3) {
    let r = view.bounds
    let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(r.width)*scale,pixelsHigh:Int(r.height)*scale,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    bmp.size = r.size
    view.cacheDisplay(in:r,to:bmp)
    try! bmp.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name))
}
view.setTasks(Array(data.prefix(3)),animate:false)
savePreview("preview.png")
view.setTasks([],animate:false)
savePreview("idle.png")
view.setTasks(data,animate:false)
view.turnPage(1)
savePreview("pages.png")

var clicked = [String]()
view.onClick = { row,complete in clicked.append(row.id); complete(false) }
func send(_ type:NSEvent.EventType,_ r:NSRect) {
    let location = view.convert(NSPoint(x:r.midX,y:r.midY),to:nil)
    let e = NSEvent.mouseEvent(with:type,location:location,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,
          windowNumber:win.windowNumber,context:nil,eventNumber:1,clickCount:1,pressure:1)!
    if type == .leftMouseDown { view.mouseDown(with:e) }
    else { view.mouseUp(with:e) }
}
func click(_ r:NSRect) { send(.leftMouseDown,r); send(.leftMouseUp,r) }
do {
    assert(Board.width == 342 && view.requiredSize.width == Board.width)
    assert(view.target(NSPoint(x:Board.faceBox.midX,y:Board.faceBox.midY)) == .header)
    var moves=0
    view.onMoved={ moves+=1 }
    click(Board.faceBox)
    assert(moves == 1 && clicked.isEmpty)
    view.onMoved=nil
    print("PASS   compact board and draggable portrait")
}
assert(view.pages==2)
let p = view.page
click(rect(view.pager.maxX-24,view.pager.minY,22,26))
assert(p != view.page)
click(rect(view.pager.minX,view.pager.minY,22,26))
assert(p == view.page)
view.setTasks(Array(data.prefix(3)),animate:false)
assert(view.visible.count == 3)
for j in view.visible.indices {
    click(view.rowBox(j))
    assert(clicked.last == data[j].id)
}
assert(clicked.count == 3)
send(.leftMouseDown,view.rowBox(0))
view.setTasks([data[1],data[2]],animate:false)
send(.leftMouseUp,view.rowBox(0))
assert(clicked.count == 3,"Wrong destination after a live list update")
print("PASS   hit tests, paging, disappearing tasks")
view.privacy = true
assert(view.visible.allSatisfy { !view.name(for:$0).contains($0.name) })
view.onFold = { view.folded.toggle(); view.onReflow?() }
click(Board.fold)
assert(view.folded && view.requiredSize.height == 70)
click(Board.fold)
assert(!view.folded && view.visible.count == 2)
view.privacy = false
assert(TaskRow(id:"abc/../../urgent",name:"bad",started:now,event:"",eventTime:0).url == nil)
assert(data[0].elapsed(now+3600) == "1:14:42")
assert(data[1].activity(now+120).label == "运行中")
view.setTasks([TaskRow(id:data[0].id,name:"比较不同项目里正在运行的长标题在弹幕中的省略处理效果和可读性",started:now-10053,event:"",eventTime:0)],animate:false)
savePreview("long.png")
view.issue = "未找到本地记录"
view.setTasks([],animate:false)
savePreview("bad.png")
print("PASS   fold, title privacy, invalid links, clock, status")

view.issue = nil
var completed = data[0]
completed.finishedAt = now-130
var recent = data[2]
recent.finishedAt = now-2
assert(view.status == "空闲")
view.setTasks([data[1],recent,completed],animate:false)
assert(view.runningCount==1 && view.finishedCount==2)
assert(view.status == "1 运行 · 2 完成")
savePreview("preview.png")
assert(view.visible.map(\.id)==[recent.id,completed.id,data[1].id])
assert(recent.secondsRemaining(now,retention:.five)==298)
assert(completed.secondsRemaining(now,retention:.five)==170)
assert(completed.secondsRemaining(now,retention:.one)==0)
click(view.rowBox(0))
assert(clicked.last == recent.id && recent.url==data[2].url)
view.pinning = false
assert(view.visible.map(\.id)==[data[1].id,recent.id,completed.id])
assert(view.rowBox(0).height == 61 && view.requiredSize.height==274)
view.pinning = true
assert(view.rowBox(0).height == 91 && view.rowBox(2).height == 61)
assert(view.requiredSize.height==334)
assert(view.visible.map(\.id)==[recent.id,completed.id,data[1].id])
view.setTasks([completed],animate:false)
assert(view.status == "1 个已完成")
click(view.rowBox(0))
assert(clicked.last == completed.id)
savePreview("complete.png")
let lastCount = clicked.count
send(.leftMouseDown,view.rowBox(0))
view.setTasks([],animate:false)
send(.leftMouseUp,view.rowBox(0))
assert(view.status=="空闲" && clicked.count==lastCount)
view.setTasks([data[0]],animate:false)
send(.leftMouseDown,view.rowBox(0))
view.setTasks([completed],animate:false)
send(.leftMouseUp,view.rowBox(0))
assert(clicked.count==lastCount+1 && clicked.last==completed.id)
view.privacy = true
assert(!view.name(for:completed).contains(completed.name))
view.privacy = false
print("PASS   completion click, expiry during click, transition, privacy, active and completed counts")

let group = (0..<5).map { i in
    TaskRow(id:UUID().uuidString.lowercased(),name:"校对第 \(i+1) 组动作关键帧",started:now-670,
            event:"",eventTime:now-200,finishedAt:now-Int64(36*i+9))
}
view.setTasks([],animate:false)
view.setTasks(data + group.reversed(),animate:false)
assert(view.pinPages==3 && view.pages==3 && view.pinPage==0)
assert(view.visible==Array(group.prefix(2)) + Array(data.prefix(2)))
assert(view.requiredSize.height==Board.maximumHeight)
savePreview("many.png")
let fullHeight = view.requiredSize.height
let topBox = view.rowBox(0)
view.turnPage(1)
assert(view.rowBox(0)==topBox && view.visible[0]==group[0] && view.visible[2]==data[2])
view.turnPage(1)
assert(view.visible[0]==group[0] && view.visible[2]==data[4])
assert(view.pageOffset+view.requiredSize.height==fullHeight)
let beforePager = clicked.count
let nextPin = rect(view.pinPager.maxX-20,view.pinPager.minY,20,26)
click(nextPin)
assert(view.page==2 && view.pinPage==1)
assert(view.visible == [group[2],group[3],data[4]])
click(nextPin)
assert(view.page==2 && view.pinPage==2 && view.visible == [group[4],data[4]])
assert(view.pageOffset+view.requiredSize.height==fullHeight && clicked.count == beforePager)
savePreview("lastpins.png")
click(view.rowBox(0))
assert(clicked.last == group[4].id)
click(view.rowBox(1))
assert(clicked.last == data[4].id)
send(.leftMouseDown,view.rowBox(0))
let remaining = data.filter { $0.id != recent.id }
view.setTasks(remaining + group + [recent],animate:false)
send(.leftMouseUp,view.rowBox(0))
assert(view.pinPage==0 && view.visible.first==recent && clicked.count==beforePager+2)
view.setTasks(remaining + [recent],animate:false)
assert(view.pinPages==1 && view.visible.first==recent && view.pages==2)
view.setTasks(data,animate:false)
assert(view.pinned.isEmpty && view.visible.allSatisfy{ !$0.finished } && view.pages==2)
view.setTasks([],animate:false)
view.setTasks([recent],animate:false)
view.setTasks([data[2]],animate:false)
assert(view.pinned.isEmpty && view.visible == [data[2]] && view.requiredSize.height==138)
view.setTasks([recent],animate:false)
click(Board.fold)
assert(view.folded && view.visible.isEmpty && view.requiredSize.height==70 && view.pageOffset==0)
click(Board.fold)
assert(view.visible==[recent] && view.requiredSize.height==168)
print("PASS   independent pin and task pages, header anchor, overflow, expiry, reordering guard, resume, folding")

var seen = recent
seen.turnID = "turn-test-1"
let initial = [data[1],seen,completed]
view.setTasks(initial,animate:false)
var pending:((Bool)->Void)?
var launches = 0
var removals = 0
view.onClick = { item,complete in
    launches += 1
    pending = complete
}
view.onDismissed = { removals += 1 }
click(view.rowBox(0))
click(view.rowBox(0))
assert(launches==1)
pending?(false)
view.setTasks(initial,animate:false)
assert(view.pinned.first == seen)
click(view.rowBox(0))
let startTime = ProcessInfo.processInfo.systemUptime
pending?(true)
click(view.rowBox(0))
assert(launches==2)
view.advanceExits(at:startTime+0.27)
view.setTasks(initial,animate:false)
assert(view.pinned.first==seen && view.finishedCount==2)
savePreview("read.png")
view.advanceExits(at:startTime+0.57)
savePreview("fading.png")
view.advanceExits(at:startTime+0.83)
let midHeight = view.requiredSize.height
assert(midHeight >= 236 && midHeight < 334)
view.advanceExits(at:startTime+1.2)
assert(removals==1 && view.visible==[completed,data[1]] && view.requiredSize.height==236)
savePreview("after.png")
view.setTasks(initial,animate:false)
assert(view.visible==[completed,data[1]] && view.status=="1 运行 · 1 完成")
click(view.rowBox(1))
pending?(true)
view.advanceExits(at:ProcessInfo.processInfo.systemUptime+2)
assert(view.visible==[completed,data[1]] && removals==1)
var nextTurn = seen
nextTurn.turnID = "turn-test-2"
view.setTasks([nextTurn],animate:false)
assert(view.visible == [nextTurn])
click(view.rowBox(0))
view.setTasks([data[2]],animate:false)
pending?(true)
assert(view.visible == [data[2]])
view.setTasks([nextTurn],animate:false)
assert(view.visible.isEmpty)
var again = nextTurn
again.turnID = "turn-test-3"
view.setTasks([again],animate:false)
click(view.rowBox(0))
pending?(true)
RunLoop.main.run(until:Date(timeIntervalSinceNow:1.15))
assert(view.status == "空闲" && view.visible.isEmpty && view.requiredSize.height == 70)
view.setTasks([again],animate:false)
assert(view.visible.isEmpty)
print("PASS   retry, click deduplication, grayscale, fade, compaction, poll, unaffected neighbors, re-entry and timer")

// Use the production screen-space geometry on an off-screen NSPanel. Compare
// actual screen coordinates, not just the flipped positions inside the board.
let originalReflow = view.onReflow
var fixed = PanelAnchor()
let safe = NSScreen.screens.first!.visibleFrame
let parked = NSPoint(x:safe.maxX-Board.width-20,y:safe.minY+74)
view.onReflow = {
    let frame = fixed.frame(at:parked,size:view.requiredSize,reserve:view.pageOffset,safe:safe)
    win.setFrame(frame,display:false)
    view.setFrameSize(frame.size)
}
func screenY(_ box:NSRect) -> CGFloat {
    win.convertPoint(toScreen:view.convert(NSPoint(x:box.midX,y:box.midY),to:nil)).y
}
var geometryPin = recent
geometryPin.turnID = "anchor-test"
view.onClick = { _,complete in complete(true) }
view.setTasks([data[1],geometryPin,completed],animate:false)
let fixedTop = screenY(Board.bar)
let lower = screenY(view.rowBox(2))
var lastY = lower
click(view.rowBox(0))
let begin = ProcessInfo.processInfo.systemUptime
var moves = 0
for n in 0...60 {
    view.advanceExits(at:begin+Double(n)/60)
    let y = screenY(view.rowBox(view.visible.count-1))
    assert(screenY(Board.bar)==fixedTop && y>=lastY)
    if y>lastY { moves += 1 }
    lastY = y
}
assert(lastY-lower==Board.pinStep && view.visible == [completed,data[1]])
print("PASS   61 real NSPanel samples, header displacement",screenY(Board.bar)-fixedTop,"lower row up",lastY-lower,"in",moves,"steps")
view.setTasks([],animate:false)
assert(screenY(Board.bar)==fixedTop)
view.onReflow = originalReflow

// Deliberately reuse one UUID and turn ID across providers. Pressing
// the mouse before a source change must never launch the other app.
var same = completed
same.source = .cowork
assert(same.key != completed.key && same.completionID != completed.completionID)
var routed=[TaskSource]()
view.onClick = { row,accept in routed.append(row.source); accept(true) }
view.setTasks([completed],animate:false)
send(.leftMouseDown,view.rowBox(0))
view.setTasks([same],animate:false)
send(.leftMouseUp,view.rowBox(0))
assert(routed.isEmpty)
view.setTasks([same,completed],animate:false)
click(view.rowBox(0))
view.advanceExits(at:ProcessInfo.processInfo.systemUptime+2)
assert(routed == [.cowork] && view.visible == [completed])
view.setTasks([completed,same],animate:false)
assert(view.visible == [completed])
let mixedDemo = [
    TaskRow(id:UUID().uuidString,name:"核对奶绿的动作与表情",started:now-142,event:"",eventTime:now-14,finishedAt:now-14,source:.cowork),
    TaskRow(id:UUID().uuidString,name:"优化桌宠的袖口过渡",started:now-102,event:"fileChange",eventTime:now),
    TaskRow(id:UUID().uuidString,name:"运行桌宠动画测试",started:now-75,event:"commandExecution",eventTime:now,source:.cowork),
    TaskRow(id:UUID().uuidString,name:"整理本周的项目资料",started:now-46,event:"input",eventTime:now,source:.cowork)
]
view.setTasks([],animate:false)
view.setTasks(mixedDemo,animate:false)
savePreview("preview.png")
for j in 1..<mixedDemo.count {
    click(view.rowBox(j))
    assert(routed.last == mixedDemo[j].source)
}
assert(view.status=="3 运行 · 1 完成")
view.privacy=true
view.rebuildTargets()
assert(mixedDemo.allSatisfy{view.name(for:$0)==$0.anonymous})
savePreview("masked.png")
view.privacy=false
view.filter = .claude
view.setTasks(Array(mixedDemo.suffix(2)),animate:false)
savePreview("claude-only.png")
view.filter = .both
view.setTasks([],animate:false)
print("PASS   dual-source identity, press/release race, mixed row clicks, privacy, badges")
do {
    let chat=TaskRow(id:UUID().uuidString,name:"整理今天的三件小事",started:now-64,event:"",eventTime:now-8,finishedAt:now-8,source:.chat)
    let gpt=TaskRow(id:UUID().uuidString,name:"给花店写一段简介",started:now-60,event:"",eventTime:now-4,finishedAt:now-4,source:.gpt)
    let first=TaskRow(id:UUID().uuidString,name:"校对本周的读书笔记",started:now-3,event:"reasoning",eventTime:now,source:.gpt)
    let second=TaskRow(id:UUID().uuidString,name:"整理项目资料",started:now-1,event:"reasoning",eventTime:now,source:.chat)
    view.setTasks([chat,gpt,first,second],animate:false)
    assert(view.visible.map(\.source)==[.gpt,.chat,.gpt,.chat])
    savePreview("chat-bridge.png",scale:2)
    view.setTasks([],animate:false)
    print("PASS   ChatGPT red and Claude gold pins, independent mixed conversation rows")
}

let redPin=TaskRow(id:UUID().uuidString,name:"完成弹幕机的交互测试",started:now-382,event:"",eventTime:now-107,finishedAt:now-107)
let four=[mixedDemo[1],mixedDemo[2],mixedDemo[0],redPin]
view.setTasks(four,animate:false)
assert(view.visible.map(\.source)==[.cowork,.codex,.codex,.cowork])
savePreview("preview.png",scale:2)
var earlier=mixedDemo[0]
earlier.finishedAt=now-135
view.setTasks([mixedDemo[2],mixedDemo[1],redPin,earlier],animate:false)
assert(view.visible.map(\.source)==[.codex,.cowork,.cowork,.codex])
savePreview("swapped.png",scale:2)
let extra=TaskRow(id:UUID().uuidString,name:"收纳调试笔记",started:now-200,event:"",eventTime:now-120,finishedAt:now-120,source:.cowork)
view.setTasks(four+[extra],animate:false)
view.turnPinPage(1)
assert(view.visible.first?.source == .cowork)
savePreview("cowork-pin.png",scale:2)
view.setTasks([],animate:false)

// Hovering and completing a task leave the avatar and title unchanged.
func headerPixels(_ r:NSRect) -> Data {
    let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(r.width)*2,pixelsHigh:Int(r.height)*2,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    bmp.size = r.size
    view.cacheDisplay(in:r,to:bmp)
    return bmp.representation(using:.png,properties:[:])!
}
let move = NSEvent.mouseEvent(with:.mouseMoved,location:view.convert(NSPoint(x:89,y:34),to:nil),
     modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,
     context:nil,eventNumber:0,clickCount:0,pressure:0)!
view.mouseExited(with:move)
let titleArea = rect(14,14,145,40)
let stillTitle = headerPixels(titleArea)
view.mouseMoved(with:move)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.25))
assert(stillTitle == headerPixels(titleArea))
view.mouseExited(with:move)
var finishing = mixedDemo[1]
view.setTasks([finishing],animate:false)
finishing.finishedAt = now
view.setTasks([finishing],animate:true)
RunLoop.main.run(until:Date(timeIntervalSinceNow:0.30))
assert(view.finishedCount == 1 && stillTitle == headerPixels(titleArea))
view.setTasks([],animate:false)
print("PASS   stable avatar and title during hover and task completion")

// All test dates use an isolated preference domain and a simulated clock.
func closingChecks() {
    let domain = "io.github.nailv-desktop.tests." + UUID().uuidString
    let prefs = UserDefaults(suiteName:domain)!
    defer { prefs.removePersistentDomain(forName:domain) }
    let cal = ReminderSchedule.calendar
    func at(_ month:Int,_ day:Int,_ hour:Int=18,_ minute:Int=0,_ year:Int=2026) -> Date {
        cal.date(from:DateComponents(year:year,month:month,day:day,hour:hour,minute:minute))!
    }
    let schedule = ReminderSchedule(prefs:prefs,now:at(1,1,0))
    let due = at(12,18)
    assert(!schedule.enabled && schedule.next(after:due)==nil && schedule.due(at:due)==nil)
    for kind in Activity.allCases { schedule.setEnabled(kind,true,now:at(1,1,0)) }
    assert(schedule.enabled && schedule[.finish].timeLabel == "18:00" && schedule.wave)
    assert(cal.timeZone.identifier == TimeZone.autoupdatingCurrent.identifier)
    let minuteBefore = at(12,18,17,59)
    assert(schedule.next(after:minuteBefore)?.fire == due && schedule.due(at:due.addingTimeInterval(-1)) == nil)
    let card = schedule.due(at:due)!
    assert(card.clock == "18:00" && schedule.claimWave(card) && !schedule.claimWave(card))
    assert(ReminderSchedule(prefs:prefs).due(at:at(12,18,19,59)) == card)
    assert(!ReminderSchedule(prefs:prefs).claimWave(card))
    for day in [19,20] {
        assert(schedule.due(at:at(12,day)) == nil)
        assert(schedule.next(after:at(12,day),only:.finish)?.fire == at(12,21))
    }
    for (m,friday,monday) in [(3,6,9),(10,30,2)] {
        let f = at(m,friday), mon = at(m == 10 ? 11:3,monday)
        assert(schedule.next(after:f,only:.finish)?.fire == mon)
        let diff = cal.timeZone.secondsFromGMT(for:mon) - cal.timeZone.secondsFromGMT(for:f)
        assert(mon.timeIntervalSince(f) == Double(72*3600 - diff))
    }
    assert(schedule.next(after:at(12,31),only:.finish)?.fire == at(1,1,18,0,2027))
    var clock = due
    var replies = [Int]()
    var store = schedule
    view.onReminder = { reminder, delay in
        replies.append(delay)
        guard case .daily(let daily) = reminder else { fatalError() }
        store.respond(daily,delay:delay,now:clock)
        view.setNotice(store.due(at:clock).map(BoardNotice.daily))
    }
    view.setTasks(Array(four.prefix(3)),animate:false)
    let header = Board.bar
    let first = view.rowBox(0)
    view.setNotice(.daily(card))
    assert(view.rowBox(0).minY == first.minY+116 && view.reminderButtons.count == 3)
    assert(view.visible.count == 3 && view.tasks.count == 3 && view.runningCount == 2)
    assert(view.target(NSPoint(x:20,y:78)) == .none)
    savePreview("closing.png",scale:2)
    view.setTasks(four+[extra],animate:false)
    assert(view.pages == 2 && view.pinPages == 2)
    assert(view.target(NSPoint(x:view.pinPager.maxX-6,y:view.pinPager.midY)) == .pinNext)
    click(rect(view.pinPager.maxX-10,view.pinPager.minY,6,18))
    assert(view.pinPage == 1 && view.notice == .daily(card) && view.visible.first?.source == .cowork)
    view.turnPinPage(-1)
    view.folded = true
    view.onReflow?()
    view.rebuildTargets()
    assert(view.visible.isEmpty && view.requiredSize.height == 186 && Board.bar == header)
    savePreview("closing-folded.png",scale:2)
    click(view.reminderButtons[1].frame)
    assert(replies == [5] && view.notice == nil && view.requiredSize.height == 70)
    store = ReminderSchedule(prefs:prefs)
    assert(store.next(after:clock)?.fire == at(12,18,18,5))
    assert(store.due(at:clock.addingTimeInterval(299)) == nil)
    clock = at(12,18,18,5)
    view.setNotice(store.due(at:clock).map(BoardNotice.daily))
    assert(store.claimWave(view.notice!.daily!))
    click(view.reminderButtons[2].frame)
    assert(replies == [5,10] && view.notice == nil)
    clock = at(12,18,18,15)
    view.setNotice(store.due(at:clock).map(BoardNotice.daily))
    click(view.reminderButtons[0].frame)
    assert(replies == [5,10,0] && view.notice == nil)
    store = ReminderSchedule(prefs:prefs)
    assert(store.due(at:at(12,18,19,59)) == nil && store.next(after:clock)?.fire == at(12,18,22))
    assert(store.due(at:at(12,21)) != nil)
    store.setEnabled(.finish,false,now:clock)
    assert(ReminderSchedule(prefs:prefs).due(at:at(12,21)) == nil)
    store.setEnabled(.finish,true,now:clock)
    assert(store.due(at:clock) == nil)
    store.changeTime(.finish,hour:21,minute:30,now:clock)
    assert(ReminderSchedule(prefs:prefs).next(after:clock)?.fire == at(12,18,21,30))
    var preview = card
    preview.preview = true
    view.setNotice(.daily(preview))
    assert(view.reminderButtons.count == 1)
    let box = view.reminderButtons[0].frame
    send(.leftMouseDown,box)
    view.setNotice(.daily(card))
    send(.leftMouseUp,box)
    assert(replies.count == 3 && view.notice == .daily(card))
    view.folded = false
    view.setNotice(nil)
    view.setTasks([],animate:false)
    view.onReminder = nil
    let appointment = FlowerEvent(title:"组会 · 汇报本周进展",start:at(12,18,15,30),lead:10)
    let note = CalendarReminder(appointment)
    var opened:UUID?
    var delays = [Int]()
    view.onCalendar = { opened = $0.id }
    view.onReminder = { alert,delay in
        assert(alert == .event(note))
        delays.append(delay)
    }
    let oldPrivacy = view.privacy
    view.privacy = false
    view.maximumDelay = 10
    view.setNotice(.event(note))
    view.setTasks(Array(four.prefix(2)),animate:false)
    savePreview("calendar-notice.png",scale:2)
    click(view.eventBody)
    assert(opened == appointment.id)
    for button in view.reminderButtons { click(button.frame) }
    assert(delays == [0,5,10])
    let diary = FlowerCalendar(prefs:prefs)
    let show = at(12,18,15,0)
    let day = LaplaceFeed.beijing.startOfDay(for:show)
    let feed = LaplaceFeed(source:.api,days:[day],slots:[show:"花店歌回（示例）"],through:day)
    assert(diary.merge(feed,now:show.addingTimeInterval(-30)))
    let live = diary.due(at:show).first!
    assert(live.isLive && BoardNotice.event(live).title(privateMode:true) == "日历事件")
    view.setNotice(.event(live))
    savePreview("calendar-broadcast.png",scale:2)
    view.setNotice(.event(note))
    view.privacy = true
    assert(view.notice?.title(privateMode:view.privacy) == "日历事件")
    view.folded = true
    view.otherReminders = 2
    view.setTasks([],animate:false)
    savePreview("calendar-private.png",scale:2)
    send(.leftMouseDown,view.reminderButtons[0].frame)
    view.setNotice(.daily(card))
    send(.leftMouseUp,view.reminderButtons[0].frame)
    assert(delays == [0,5,10])
    view.setNotice(nil)
    view.onCalendar = nil
    view.onReminder = nil
    view.otherReminders = 0
    view.privacy = oldPrivacy
    view.folded = false
    print("PASS   calendar body, preview, privacy, folded panel, stale clicks, dismiss and both snooze intervals")
    print("PASS   weekday 18:00 local, \(cal.timeZone.identifier), weekend, DST x2, midnight, restart, wake, snooze, acknowledge, preview, folded panel, phase-safe clicks")
}
closingChecks()

func routineChecks() {
    let domain = "io.github.nailv-desktop.tests." + UUID().uuidString
    let prefs = UserDefaults(suiteName:domain)!
    defer { prefs.removePersistentDomain(forName:domain) }
    let cal = ReminderSchedule.calendar
    func at(_ day:Int,_ hour:Int,_ min:Int = 0) -> Date {
        cal.date(from:DateComponents(year:2026,month:12,day:day,hour:hour,minute:min))!
    }
    let times:[(Activity,Int,Int)] = [(.wake,7,30),(.startWork,8,30),(.finish,18,0),(.care,22,0),(.sleep,23,0)]
    let s = ReminderSchedule(prefs:prefs,now:at(18,0))
    assert(s.rules.map(\.timeLabel) == ["07:30","08:30","18:00","22:00","23:00"])
    assert(s.rules.map(\.activity) == times.map { $0.0 })
    assert(s.rules.map { $0.activity.spec.title } == ["起床","上班","下班","放松","睡觉"])
    assert(!s.enabled && s.rules.allSatisfy { !$0.enabled })
    for kind in Activity.allCases { s.setEnabled(kind,true,now:at(18,0)) }
    for day in 18...24 {
        let weekend = day == 19 || day == 20
        let expected = times.filter { !(weekend && [.startWork,.finish].contains($0.0)) }
        var cursor = at(day,0)
        for (kind,h,m) in expected {
            let date = at(day,h,m)
            assert(s.next(after:cursor)?.fire == date)
            let item = s.due(at:date)!
            assert(item.activity == kind && item.fire == date && item.scheduled == date)
            assert(s.due(at:date.addingTimeInterval(-1))?.activity != kind)
            if day == 18 {
                view.setNotice(.daily(item))
                savePreview("reminder-"+kind.rawValue+".png",scale:2)
                let heading = ("奶绿提醒 · " + kind.spec.heading) as NSString
                assert(heading.size(withAttributes:[.font:NSFont.systemFont(ofSize:13.5,weight:.bold)]).width < 148)
                assert((item.message as NSString).size(withAttributes:[.font:NSFont.systemFont(ofSize:15.4,weight:.semibold)]).width < 286)
            }
            cursor = date
        }
        assert(s.next(after:cursor)?.fire == at(day+1,7,30))
        assert(s.due(at:at(day,12)) == nil && s.due(at:at(day,0)) == nil)
        if weekend {
            assert(s.due(at:at(day,8,30))?.activity != .startWork && s.due(at:at(day,18)) == nil)
        }
    }
    view.setNotice(nil)
    for (month,day) in [(3,8),(11,1)] {
        let sunday = cal.date(from:DateComponents(year:2026,month:month,day:day,hour:7,minute:30))!
        let before = cal.date(byAdding:.day,value:-1,to:sunday)!
        let diff = cal.timeZone.secondsFromGMT(for:sunday) - cal.timeZone.secondsFromGMT(for:before)
        assert(sunday.timeIntervalSince(before) == Double(86400 - diff))
        assert(s.next(after:before,only:.wake)?.fire == sunday && s.due(at:sunday)?.activity == .wake)
    }
    let r = s.due(at:at(18,7,30))!
    s.respond(r,delay:10,now:r.fire)
    assert(s.due(at:at(18,7,39)) == nil)
    let restart = ReminderSchedule(prefs:prefs)
    let retry = restart.due(at:at(18,7,40))!
    assert(retry.activity == .wake && retry.clock == "07:40")
    restart.respond(retry,delay:0,now:retry.fire)
    assert(restart.due(at:retry.fire) == nil && restart.next(after:retry.fire)?.activity == .startWork)
    let office = restart.due(at:at(18,8,30))!
    restart.respond(office,delay:0,now:office.fire)
    assert(restart.due(at:office.fire) == nil)
    let night = restart.due(at:at(18,23,57))!
    restart.respond(night,delay:5,now:at(18,23,57))
    assert(restart.next(after:at(18,23,58))?.fire == at(19,0,2))
    assert(restart.next(after:at(19,0))?.fire == at(19,0,2))
    assert(restart.due(at:at(19,0,2))?.activity == .sleep)
    assert(restart.due(at:at(19,1,3)) == nil)
    let beforeOffice = restart.due(at:at(21,8,29))!
    assert(restart.respond(beforeOffice,delay:5,now:at(21,8,29))?.activity == .startWork)
    assert(restart.due(at:at(21,8,34))?.activity == .startWork)
    assert(restart.due(at:at(21,12)) == nil)
    assert(!restart.changeTime(.care,hour:23,minute:0,now:at(21,12)))
    assert(restart.changeTime(.care,hour:17,minute:15,now:at(21,12)))
    assert(ReminderSchedule(prefs:prefs).rules.map(\.activity) == [.wake,.startWork,.care,.finish,.sleep])
    assert(ReminderSchedule(prefs:prefs).due(at:at(21,18))?.activity == .finish)
    prefs.removePersistentDomain(forName:domain)
    let fresh = ReminderSchedule(prefs:prefs,now:at(18,8,9))
    assert(fresh.due(at:at(18,8,9)) == nil && fresh.next(after:at(18,8,9)) == nil)
    assert(fresh.changeTime(.wake,hour:6,minute:55,now:at(18,8,9)) && !fresh.enabled)
    fresh.setEnabled(.finish,true,now:at(18,8,9))
    assert(fresh.next(after:at(18,8,9))?.fire == at(18,18))
    let card = fresh.due(at:at(18,18))!
    fresh.respond(card,delay:5,now:card.fire)
    var saved = prefs.dictionary(forKey:ReminderSchedule.key)!
    saved["timeZone"] = "Changed/ForTest"
    prefs.set(saved,forKey:ReminderSchedule.key)
    let travel = ReminderSchedule(prefs:prefs,now:at(18,18,3))
    assert(travel.due(at:at(18,18,5)) == nil && travel.next(after:at(18,18,5))?.fire == at(21,18))
    assert(travel[.wake].timeLabel == "06:55" && travel[.finish].enabled && !travel[.wake].enabled)
    print("PASS   opt-in schedule, five local reminders, time-zone change, restart, midnight, snooze, reschedule, card widths")
}
routineChecks()

if CommandLine.arguments.contains("--demo") {
    view.setTasks(four,animate:false)
    view.onClick = { _,accept in accept(true) }
    let w = Int(view.bounds.width)*2, h = Int(view.bounds.height)*2
    let url = URL(fileURLWithPath:"opened.gif")
    let steps = 25
    let dest = CGImageDestinationCreateWithURL(url as CFURL,"com.compuserve.gif" as CFString,steps+2,nil)!
    CGImageDestinationSetProperties(dest,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
    func frame(_ delay:Double, pulse:Double? = nil) {
        let r = view.bounds
        let bmp = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:w,pixelsHigh:Int(r.height)*2,
                bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
                bytesPerRow:0,bitsPerPixel:0)!
        bmp.size = r.size
        view.cacheDisplay(in:r,to:bmp)
        let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,
                         space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
        ctx.setFillColor(color(0xe1dbd4).cgColor)
        ctx.fill(rect(0,0,CGFloat(w),CGFloat(h)))
        ctx.draw(bmp.cgImage!,in:rect(0,CGFloat(h)-r.height*2,CGFloat(w),r.height*2))
        if let pulse, pulse<0.28 {
            let p = pulse/0.28
            let radius = 8+35*p
            let circle = rect(600-radius,CGFloat(h)-226-radius,2*radius,2*radius)
            ctx.setFillColor(color(0x925725,0.2*(1-p)).cgColor)
            ctx.fillEllipse(in:circle)
            ctx.setLineWidth(3.5)
            ctx.setStrokeColor(color(0x925725,0.94*(1-p)).cgColor)
            ctx.strokeEllipse(in:circle)
        }
        let img = ctx.makeImage()!
        if pulse==0.60 || pulse==0.84 || delay==1.22 {
            let name = delay==1.22 ? "end" : pulse==0.84 ? "up" : "fade"
            try! NSBitmapImageRep(cgImage:img).representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:name+"-check.png"))
        }
        let opts = [kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay]]
        CGImageDestinationAddImage(dest,img,opts as CFDictionary)
    }
    frame(1.1)
    click(rect(297,110,6,6))
    let base = ProcessInfo.processInfo.systemUptime
    for step in 0..<steps {
        let t = Double(step)/25
        view.advanceExits(at:base+t)
        frame(0.04,pulse:t)
    }
    assert(view.tasks == [mixedDemo[1],mixedDemo[2],redPin])
    frame(1.22)
    precondition(CGImageDestinationFinalize(dest))
    let src = CGImageSourceCreateWithURL(url as CFURL,nil)!
    assert(CGImageSourceGetCount(src)==steps+2)
    print("PASS   GIF demo",w,h,CGImageSourceGetCount(src),"frames")
}
