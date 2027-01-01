import AppKit
import SwiftUI

@main struct SettingsTests {
    @MainActor static func main() async throws {
        if CommandLine.arguments.contains("--live") {
            let published = try await FlowerRelease.fetch()
            print("GitHub latest", published.tag, published.page.absoluteString)
            return
        }
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "--laplace-file" {
            let feed = try LaplaceFeed.parse(Data(contentsOf:URL(fileURLWithPath:CommandLine.arguments[2])),source:.repository)
            print("LAPLACE",feed.days.count,"days",feed.slots.count,"shows. Last start",feed.slots.keys.max() as Any)
            return
        }
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        EditingTests.run()
        let suite = "flower.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName:suite)!
        let pet = UserDefaults(suiteName:suite+".pet")!
        defer {
            prefs.removePersistentDomain(forName:suite)
            pet.removePersistentDomain(forName:suite+".pet")
        }
        prefs.register(defaults:["alpha":100, "retentionMinutes":5, "pinCompleted":true])
        let schedule = ReminderSchedule(prefs:prefs)
        let avatar = NSImage(contentsOfFile:"Portrait.png")
        let installed = FlowerVersion("2.0.0")!
        let previous = FlowerVersion("v1.7.4")!
        assert(installed == FlowerVersion("v2.0.0"))
        let current = FlowerVersion("v2.0.17")!
        assert(current > installed && current > FlowerVersion("2.0.9")!)
        assert(current < FlowerVersion("2.5.0")!)
        assert(!schedule.enabled && !prefs.bool(forKey:"flowerChat.publicRecall.v1"))
        assert(prefs.object(forKey:"flowerChat.enabled.v1") == nil)
        assert(installed > previous && installed > FlowerVersion("1.99.99")!)
        assert(previous > FlowerVersion("v1.7.3")!)
        assert(previous < FlowerVersion("1.10.0")!)
        assert(previous > FlowerVersion("v1.6.99")!)
        for bad in ["", "v", "v2.5", "v1.7", "1.7.", "1.7.3-beta", "v1.7.3/..", "v01.7.0", "1.2.3.4", "-1.2.3"] {
            assert(FlowerVersion(bad) == nil)
        }
        let sample = Data(#"{"tag_name":"v2.5.0","name":"花店桌宠与弹幕机 · 新版本","html_url":"https://example.org/","draft":false,"prerelease":false}"#.utf8)
        let next = try FlowerRelease.parse(data:sample,status:200)
        assert(next.version == FlowerVersion("2.5.0") && current < next.version!)
        assert(next.page.absoluteString == "https://github.com/YutaiZhang2003/nailv-desktop/releases/tag/v2.5.0")
        let request = FlowerRelease.request
        assert(request.url?.absoluteString == "https://api.github.com/repos/YutaiZhang2003/nailv-desktop/releases/latest")
        assert(request.httpBody == nil && !request.httpShouldHandleCookies && request.value(forHTTPHeaderField:"Authorization") == nil)
        for status in [403,404,429,500] { assert((try? FlowerRelease.parse(data:sample,status:status)) == nil) }
        for invalid in [#"{"tag_name":"v2.5.0","draft":true,"prerelease":false}"#,
                        #"{"tag_name":"v2.5.0","draft":false,"prerelease":true}"#,
                        #"{"tag_name":"v2.5.0-rc1","draft":false,"prerelease":false}"#, "{}"] {
            assert((try? FlowerRelease.parse(data:Data(invalid.utf8),status:200)) == nil)
        }
        var requests = 0, banners = 0, fail = false
        let checker = UpdateCheck(installed:installed,prefs:prefs) {
            requests += 1
            if fail { throw URLError(.notConnectedToInternet) }
            return next
        }
        checker.onNewVersion = { _ in banners += 1 }
        checker.schedule()
        assert(requests == 0 && checker.nextCheck(after:Date()) == nil)
        var simulated: LoginState = .off
        var operations = [LoginOperation]()
        let model = FlowerSettings(prefs:prefs,pet:pet,schedule:schedule,avatar:avatar,updates:checker) { op in
            operations.append(op)
            switch op {
            case .status: break
            case .enable: simulated = .approval
            case .disable: simulated = .off
            }
            return simulated
        }
        func settle() async throws {
            for _ in 0..<80 {
                if !model.changing && !checker.running { return }
                try await Task.sleep(nanoseconds:10_000_000)
            }
            fatalError("Timeout")
        }
        model.readLogin(.status)
        try await settle()
        assert(operations == [.status] && model.login == .off)
        assert(!LoginState.missing.registered && !LoginState.failed.registered)
        assert(!model.petFlag(.mixScenes) && model.petFlag(.randomActions))
        assert(model.petIndex(.petSize) == 1)
        pet.set(NSStringFromRect(NSRect(x:32,y:42,width:224,height:392)),forKey:"desktopFrame")
        assert(model.petIndex(.petSize) == 2)
        pet.removeObject(forKey:"desktopFrame")
        let first = Activity.allCases[0], second = Activity.allCases[1]
        let start = schedule[first].timeLabel, enabled = schedule[first].enabled
        model.setTime(first,to:schedule[second].scheduled(on:Date()))
        assert(model.timeConflict && schedule[first].timeLabel == start)
        model.timeConflict = false
        model.setReminder(first,on:!enabled)
        assert(schedule[first].enabled != enabled)
        model.setReminder(first,on:enabled)
        let book = model.calendar
        let cal = FlowerCalendar.calendar
        let today = cal.startOfDay(for:Date().addingTimeInterval(86400))
        let seed = cal.date(bySettingHour:15,minute:30,second:0,of:today)!
        let fixture = FlowerEvent(title:"和朋友喝下午茶",start:seed,lead:10)
        let earlier = seed.addingTimeInterval(-3600)
        for offset in [-7,2,8,12] {
            let date = cal.date(byAdding:.day,value:offset,to:seed)!
            assert(book.save(FlowerEvent(title:"给花浇水",start:date),now:date.addingTimeInterval(-60)))
        }
        assert(book.save(FlowerEvent(title:"去超市买菜",start:seed.addingTimeInterval(4500)),now:earlier))
        assert(book.save(fixture,now:earlier))
        assert(book.events(on:today).count == 2)
        assert(book.draft(now:earlier).lead == 0)
        assert(!book.save(FlowerEvent(title:"   ",start:seed)))
        let voice=ButlerVoice()
        assert(!voice.active && voice.draft == nil)
        assert(ButlerVoice.merged(seed:"待办 ",words:" 取快递 ")=="待办 取快递")
        assert(ButlerVoice.merged(seed:"",words:"确认")=="确认")
        let readings=ButlerVoice.choices(seed:"明早",best:"八点半取花。",hypotheses:["八点半取花","八点半，取花","九点半取花","八点半取货","九点取花","十点取花"])
        assert(readings==["明早 八点半取花。","明早 九点半取花","明早 八点半取货","明早 九点取花"])
        assert(ButlerVoice.choices(seed:"",best:"你好",hypotheses:[])==["你好"])
        assert(ButlerVoice.hints(.editing).contains("往后挪") && ButlerVoice.hints(.weather).contains("淋雨"))
        print("PASS local speech vocabulary and alternate readings, preserve draft, time and top choice")
        print("PASS idle microphone and transcript handoff")
        let todos=GardenTodos(prefs:prefs)
        let chat=NailvButler(diary:book,todos:todos,schedule:schedule)
        let small=NSSize(width:396,height:510)
        let normal=NSSize(width:434,height:606)
        let offlineChat=FlowerChat(prefs:prefs)
        let butler=ButlerView(model:chat,todos:todos,avatar:avatar,openCalendar:{},cloud:offlineChat)
        try await capture(butler,size:normal,file:"butler-chat")
        try await capture(butler,size:small,file:"butler-intro-small",dark:true)
        try await offlineChat.apply(FlowerModel(provider:.gpt,model:"demo"),key:"dummy-test-key",remember:false)
        for (name,prompt) in [("planner","这周哪天下午比较空？找两个小时去健身"),("planner-dark","明天有什么安排？"),("planner-start","")] {
            let sheet=FlowerPlanningView(model:chat,cloud:offlineChat,seed:FlowerPlanSeed(text:prompt)) {fatalError("read only")}
            try await capture(sheet,size:NSSize(width:396,height:500),file:name,dark:name=="planner-dark")
        }
        offlineChat.disable()
        let memoryDomain="memory.ui."+UUID().uuidString
        let memoryPrefs=UserDefaults(suiteName:memoryDomain)!
        defer {memoryPrefs.removePersistentDomain(forName:memoryDomain)}
        memoryPrefs.set(["GPT":"sample"],forKey:"flowerChat.providers.v1")
        memoryPrefs.set("GPT",forKey:"flowerChat.enabled.v1")
        let remembered=FlowerChat(prefs:memoryPrefs,memory:FlowerMemory(keepRecent:true))
        remembered.weixinConnection(0,sync:true)
        remembered.setWeixin(true)
        let memorySheet=FlowerMemoryView(chat:remembered)
        try await capture(memorySheet,size:NSSize(width:402,height:510),file:"memory-empty")
        try remembered.storeFact("我不吃香菜")
        try remembered.storeFact("奶茶我喜欢三分糖，少冰。",phone:true)
        try await capture(memorySheet,size:NSSize(width:402,height:510),file:"memory-light")
        try await capture(memorySheet,size:NSSize(width:402,height:510),file:"memory-dark",dark:true)
        let ai=ButlerView(model:chat,todos:todos,avatar:avatar,openCalendar:{},cloud:offlineChat,aiMode:true)
        try await capture(ai,size:normal,file:"butler-mode-ai")
        try await capture(ai,size:small,file:"butler-mode-small",dark:true)
        try await capture(FlowerTonePicker(selected:.nailv) { _ in },size:.zero,file:"tone-light")
        try await capture(FlowerTonePicker(selected:.simple) { _ in },size:.zero,file:"tone-dark",dark:true)
        try await capture(FlowerLookupView(chat:offlineChat){_ in},size:NSSize(width:405,height:495),file:"library")
        try await capture(FlowerLookupView(chat:offlineChat){_ in},size:NSSize(width:405,height:495),file:"library-dark",dark:true)
        try await capture(FlowerModelSettings(chat:FlowerChat(prefs:prefs)),size:.zero,file:"model-settings")
        try await capture(ButlerView(model:chat,todos:todos,avatar:avatar,openCalendar:{},cloud:offlineChat,listMode:true),size:normal,file:"butler-empty")
        chat.send(DayPreset.finishWork.tomorrow)
        assert(chat.proposal != nil && !book.events.contains { $0.title=="下班" })
        try await capture(butler,size:normal,file:"butler-confirm")
        try await capture(butler,size:small,file:"butler-small",dark:true)
        try await capture(ai,size:normal,file:"butler-switched")
        chat.cancel()
        for s in ["待办 下班顺路取快递","高优先级待办 交电费","低优先级待办 明天给花浇水"] {
            chat.send(s)
            chat.confirm()
        }
        assert(todos.pending.count==3)
        let tasks=ButlerView(model:chat,todos:todos,avatar:avatar,openCalendar:{},cloud:offlineChat,listMode:true)
        try await capture(tasks,size:normal,file:"butler-todos")
        let longTitle=String(repeating:"去超市买点水果",count:7)
        assert(todos.save(GardenTodo(title:longTitle,day:GardenDay(Date()),priority:.high)))
        try await capture(tasks,size:small,file:"butler-todos-dark",dark:true)
        print("PASS Butler preview, pending confirmation, isolated tasks and light/dark layouts")
        try await checkLiveSchedule()
        checkLocalDays()
        let show = seed.addingTimeInterval(-1800)
        let sampleFeed = LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:show)],
                                     slots:[show:"花店歌回（示例）"],through:show)
        assert(book.merge(sampleFeed,now:earlier))
        let showEvent = book.events.first(where:\.isLive)!
        let archiveDir=FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer {try? FileManager.default.removeItem(at:archiveDir)}
        let archive=GardenArchive(prefs:prefs,root:archiveDir)
        model.archive=archive
        try archive.backup()
        for step in 0..<3 {
            try await capture(GardenWelcome(model:model,step:step,finish:{_ in}),size:GardenWelcome.size,file:"welcome-\(step)",dark:step==2)
        }
        let film=try await WelcomeFilm()
        let beats:[(WelcomeFrame.Beat,String,Double)]=[(.welcome,"hover",1.65),(.chat,"chat",3.2),(.calendar,"calendar",6.12),(.summary,"summary",8.88)]
        var shots=0, frames=0
        while let pose=try film.next() {
            precondition(pose.image?.width==528 && pose.image?.height==576)
            precondition(abs(pose.seconds-Double(frames)/36)<0.002)
            frames+=1
            guard shots<beats.count,pose.seconds>=beats[shots].2 else {continue}
            let (expected,name,_)=beats[shots]
            precondition(pose.beat==expected)
            try await capture(GardenWelcome(model:model,preview:pose,finish:{_ in}),size:GardenWelcome.size,
                              file:"welcome-"+name,dark:expected == .summary)
            shots+=1
        }
        precondition(frames==324 && shots==beats.count)
        let accessible=WelcomeTour(avatar:avatar,reduce:true)
        try await capture(accessible,size:NSSize(width:526,height:240),file:"welcome-reduced")
        precondition(!model.live.automatic && requests==0 && operations.allSatisfy{$0 == .status})
        print("PASS tutorial timing, full movie, shortcut explanations, reduced motion and local-only preview")
        try await checkWelcomeStartup(avatar:avatar)
        let localDomain="paper.tests."+UUID().uuidString
        let paperPrefs=UserDefaults(suiteName:localDomain)!
        defer {paperPrefs.removePersistentDomain(forName:localDomain)}
        func date(_ day:Int,_ h:Int,_ m:Int=0)->Date {
            cal.date(from:DateComponents(year:2026,month:12,day:day,hour:h,minute:m))!
        }
        let paperDay=date(23,8)
        let pages=FlowerCalendar(prefs:paperPrefs,now:paperDay)
        let paperTasks=GardenTodos(prefs:paperPrefs)
        let paperRoutine=ReminderSchedule(prefs:paperPrefs,now:paperDay)
        for (d,h,m,t) in [(23,9,30,"和小夏一起去花市"),(23,15,0,"取新做的花店招牌"),(24,10,0,"给阳台上的薄荷浇水"),(24,14,30,"去看冬季画展")] {
            precondition(pages.save(FlowerEvent(title:t,start:date(d,h,m)),now:paperDay))
        }
        let concert=date(23,20)
        precondition(pages.merge(LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:concert)],slots:[concert:"奶绿的冬日歌回"],through:concert),now:paperDay))
        for title in ["寄明信片","买一袋咖啡豆","整理照片","剪枝","换花瓶"] {
            let task=GardenTodo(title:title,day:GardenDay(paperDay),priority:title=="寄明信片" ? .high:.normal)
            precondition(paperTasks.save(task))
            if title=="买一袋咖啡豆" {
                try await capture(GardenPaper(edition:.morning,diary:pages,todos:paperTasks,schedule:paperRoutine,avatar:avatar,now:paperDay),size:GardenPaper.size,file:"morning")
            } else if title != "寄明信片" {paperTasks.toggle(task,now:date(23,18))}
        }
        try await capture(GardenPaper(edition:.evening,diary:pages,todos:paperTasks,schedule:paperRoutine,avatar:avatar,now:date(23,21)),size:GardenPaper.size,file:"evening",dark:true)
        let savedTasks=paperTasks.items
        for edition in BriefEdition.allCases {
            let form=GardenPaper(edition:edition,diary:pages,todos:paperTasks,schedule:paperRoutine,avatar:avatar,
                                 now:date(23,edition == .morning ? 8:21),adding:true)
            try await capture(form,size:GardenPaper.size,file:"add-"+edition.rawValue,dark:edition == .evening)
        }
        precondition(paperTasks.items==savedTasks)
        model.diagnostic={GardenDiagnostic.explain(state:"locked",bound:false,saved:true,temporary:false,context:false,sync:false,push:false,calendar:false,details:[])}
        try await capture(GardenDiagnosticView(model:model),size:.zero,file:"diagnose")
        try await capture(GardenBackupView(store:archive,model:model),size:.zero,file:"backup")
        print("PASS setup flow, morning and evening papers, connection diagnostics and local restore panel")
        for page in FlowerPage.allCases {
            model.page = page
            try await capture(SettingsView(model:model),size:SettingsView.size,file:"settings-\(page.rawValue)")
        }
        let previewCheck=UpdateCheck(installed:FlowerVersion("2.0.0")!,prefs:paperPrefs){throw URLError(.notConnectedToInternet)}
        let desk=FlowerSettings(prefs:paperPrefs,pet:pet,schedule:paperRoutine,avatar:avatar,updates:previewCheck){ _ in .off }
        desk.archive=archive
        desk.page = .desk
        try await capture(SettingsView(model:desk),size:SettingsView.size,file:"desk")
        let editions=BriefDelivery(paperPrefs)
        let early=BriefSchedule(enabled:true,minute:7*60+15)
        let late=BriefSchedule(enabled:false,minute:22*60+30)
        editions.save(early,for:.morning)
        editions.save(late,for:.evening)
        try await capture(GardenWelcome(model:desk,step:1,finish:{_ in}),size:GardenWelcome.size,file:"welcome-custom",dark:true)
        try await capture(SettingsView(model:desk),size:SettingsView.size,file:"desk-custom",dark:true)
        precondition(editions.schedule(.morning)==early && editions.schedule(.evening)==late)
        model.page = .connections
        model.weixinOptions={ (true,true,true,true) }
        model.weixinStatus={ "已同步 · 日常和日历推送" }
        try await capture(SettingsView(model:model),size:SettingsView.size,file:"settings-weixin")
        model.page = .calendar
        try await capture(SettingsView(model:model),size:SettingsView.size,file:"calendar-dark",dark:true)
        try await capture(EventEditor(diary:book,draft:book.draft(),preview:{_ in}),size:.zero,file:"calendar-add")
        var weekly=FlowerEvent(title:"散步",start:seed)
        weekly.recurrence=FlowerRepeat(.weekly,start:seed,weekdays:[1,3,5])
        try await capture(EventEditor(diary:book,draft:weekly,preview:{_ in}),size:.zero,file:"calendar-weekly")
        try await capture(EventEditor(diary:book,draft:fixture,preview:{_ in}),size:.zero,file:"calendar-edit")
        try await capture(EventEditor(diary:book,draft:showEvent,preview:{_ in}),size:.zero,file:"calendar-live")
        assert(book.merge(LaplaceFeed(source:.api,days:sampleFeed.days,slots:[:],through:show),now:earlier))
        assert(book.due(at:seed.addingTimeInterval(-601)).isEmpty)
        let fired = seed.addingTimeInterval(-600)
        let notice = book.due(at:fired).first!
        assert(notice.id == fixture.id && book.claimWave(notice) && !book.claimWave(notice))
        let other = FlowerEvent(title:"出发",start:fired)
        assert(book.save(other,now:earlier))
        assert(book.due(at:fired).count == 2)
        let routine = ReminderNotice(activity:first,scheduled:fired,fire:fired)
        let simultaneous = BoardNotice.pick(daily:routine,events:book.due(at:fired))
        assert(simultaneous == .event(book.due(at:fired)[0]))
        assert(!book.respond(CalendarReminder(fixture,preview:true),delay:0,now:fired))
        assert(book.respond(notice,delay:5,now:fired))
        assert(!book.respond(notice,delay:0,now:fired))
        let remaining = book.due(at:fired)
        assert(remaining.count == 1 && remaining.first!.id == other.id)
        assert(book.respond(remaining.first!,delay:0,now:fired))
        assert(BoardNotice.pick(daily:routine,events:book.due(at:fired)) == .daily(routine))
        let restart = FlowerCalendar(prefs:prefs)
        let later = fired.addingTimeInterval(300)
        assert(restart.due(at:later.addingTimeInterval(-1)).isEmpty)
        let resumed = restart.due(at:later).first!
        assert(resumed.snoozed && restart.claimWave(resumed))
        assert(restart.respond(resumed,delay:0,now:later))
        var edited = fixture
        edited.title = "项目会"
        assert(restart.save(edited,now:later) && restart.due(at:seed).isEmpty)
        edited.start = seed.addingTimeInterval(7200)
        edited.lead = 0
        assert(restart.save(edited,now:later))
        assert(restart.due(at:edited.start).contains(where:{$0.id==fixture.id}))
        assert(restart.due(at:edited.start.addingTimeInterval(3600)).isEmpty)
        restart.remove(fixture.id)
        assert(!FlowerCalendar(prefs:prefs).events.contains(where:{$0.id==fixture.id}))
        let leap = cal.date(from:DateComponents(year:2028,month:2,day:29,hour:0,minute:5))!
        let grid = FlowerCalendar.days(containing:leap)
        assert(grid.count == 42 && cal.component(.weekday,from:grid[0]) == 2 && grid.contains(cal.startOfDay(for:leap)))
        var cross = FlowerEvent(title:"跨天提醒",start:leap,lead:10)
        assert(restart.save(cross,now:leap.addingTimeInterval(-3600)))
        let c = restart.due(at:cross.planned).first!
        assert(restart.respond(c,delay:10,now:cross.planned))
        assert(FlowerCalendar(prefs:prefs).due(at:leap).first?.id == cross.id)
        cross.lead = -1
        assert(restart.save(cross,now:earlier) && restart.due(at:leap).isEmpty)
        print("PASS date grid, local events, defaults, advanced notice, same-minute queue, snooze, stale IDs, edit, disable, delete, restart, midnight, expiry and leap day")
        model.page = .general
        model.readLogin(.enable)
        checker.setAutomatic(true)
        checker.schedule()
        try await settle()
        assert(requests == 1 && banners == 1 && checker.newer == next)
        assert(model.login == .approval && model.login.registered)
        assert(checker.nextCheck(after:Date())! > 86000)
        assert(checker.nextCheck(after:Date().addingTimeInterval(86500)) == 0)
        try await capture(SettingsView(model:model),size:SettingsView.size,file:"settings-available",dark:true)
        try await capture(ReleaseHint(release:next,avatar:avatar,show:{},close:{}),
                          size:NSSize(width:340,height:96),file:"settings-notice")
        simulated = .enabled
        model.readLogin(.status)
        prefs.set(Date().addingTimeInterval(-86401),forKey:"updates.attempt")
        checker.schedule()
        try await settle()
        assert(requests == 2 && banners == 1 && model.login == .enabled)
        checker.setAutomatic(false)
        let success = checker.lastSuccess
        fail = true
        checker.check(manual:true)
        try await settle()
        assert(checker.error != nil && checker.lastSuccess == success && checker.newer == next)
        fail = false
        checker.check(manual:true)
        model.readLogin(.disable)
        try await settle()
        assert(requests == 4 && banners == 1 && checker.error == nil && model.login == .off)
        assert(UpdateCheck(installed:FlowerVersion("2.5.0")!,prefs:prefs).newer == nil)
        assert(UpdateCheck(installed:FlowerVersion("2.5.1")!,prefs:prefs).newer == nil)
        assert(UpdateCheck(installed:current,prefs:prefs).newer == next)
        assert(UpdateCheck(installed:FlowerVersion("2.2.0")!,prefs:prefs).newer == next)
        assert(UpdateCheck(installed:installed,prefs:prefs).newer == next)
        print("PASS stable releases, safe links, daily throttle, repeat suppression, manual retry, login states, time collisions and seven settings pages")
    }

    @MainActor static func checkLocalDays() {
        let domain = "flower.clock.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName:domain)!
        defer { prefs.removePersistentDomain(forName:domain) }
        func zone(_ id:String) -> Calendar {
            var c = Calendar(identifier:.gregorian)
            c.timeZone = TimeZone(identifier:id)!
            return c
        }
        let ny = zone("America/New_York"), sh = zone("Asia/Shanghai")
        let la = zone("America/Los_Angeles"), np = zone("Asia/Kathmandu")
        let fmt = ISO8601DateFormatter()
        let now = fmt.date(from:"2026-12-21T01:30:00Z")!
        let book = FlowerCalendar(prefs:prefs,now:now,calendar:ny)
        assert(ny.component(.day,from:book.selected) == 20)
        book.refreshLocalTime(now:now,calendar:sh)
        assert(sh.component(.day,from:book.selected) == 21 && book.zoneLabel.contains("+08:00"))
        book.selected = sh.date(byAdding:.day,value:3,to:book.selected)!
        book.refreshLocalTime(now:now,calendar:la)
        assert(la.component(.day,from:book.selected) == 24 && la.component(.hour,from:book.selected) == 0)
        let event = fmt.date(from:"2026-12-21T04:00:00Z")!
        let day = sh.startOfDay(for:event)
        let feed = LaplaceFeed(source:.api,days:[day],slots:[event:"测试"],through:day)
        assert(book.merge(feed,now:now))
        let upcoming = book.events[0]
        book.refreshLocalTime(now:now,calendar:np)
        assert(book.events == [upcoming] && book.zoneLabel.contains("+05:45"))
        assert(book.due(at:event).count == 1 && book.due(at:event.addingTimeInterval(-1)).isEmpty)
        prefs.set(true,forKey:"liveSchedule.automatic")
        prefs.set(now.addingTimeInterval(-120),forKey:"liveSchedule.success")
        let live = LiveSchedule(prefs:prefs,diary:book)
        for (cal,next) in [(ny,"2026-12-21T05:00:00Z"),(la,"2026-12-21T08:00:00Z"),
                           (sh,"2026-12-21T16:00:00Z"),(np,"2026-12-21T18:15:00Z")] {
            let due = fmt.date(from:next)!
            assert(live.delay(at:now,calendar:cal) == due.timeIntervalSince(now))
            assert(live.delay(at:due,calendar:cal) == 0)
        }
        let after = fmt.date(from:"2026-12-21T05:10:00Z")!
        assert(live.delay(at:after,calendar:ny) == 0 && live.delay(at:after,calendar:la)! > 0)
        for (iso,hours) in [("2026-03-08T05:00:00Z",23),("2026-11-01T04:00:00Z",25)] {
            let start = fmt.date(from:iso)!
            prefs.set(start,forKey:"liveSchedule.success")
            let dst = LiveSchedule(prefs:prefs,diary:book)
            assert(dst.delay(at:start,calendar:ny) == Double(hours * 3600))
        }
        print("PASS travel, local midnight in four zones, civil day navigation, DST 23/25 hours and absolute broadcast instants")
    }

    @MainActor static func checkLiveSchedule() async throws {
        let domain = "flower.live.tests." + UUID().uuidString
        let prefs = UserDefaults(suiteName:domain)!
        defer { prefs.removePersistentDomain(forName:domain) }
        let diary = FlowerCalendar(prefs:prefs)
        for src in [LaplaceFeed.Source.api,.repository] {
            assert(src.request.httpBody == nil && src.request.url?.scheme == "https")
            assert(src.request.value(forHTTPHeaderField:"Authorization") == nil && !src.request.httpShouldHandleCookies)
        }
        let json = #"""
        [{"year":2026,"week":51,"events":[
            {"date":"2026-12-17 20:00+08:00","type":"game","title":"已播"},
            {"date":"2026-12-18 20:00+08:00","type":"watch","title":"周五"},
            {"date":"2026-12-18T12:00:00Z","type":"watch","title":"周五修订"},
            {"date":"2026-12-19T20:00:00.000+08:00","type":"rest","title":"休息"},
            {"date":"2026-12-20 20:00+08:00","type":"video","title":"视频"},
            {"date":"2026-12-21 20:00+08:00","type":"sing","title":"歌回","cancelled":true},
            {"date":"2026-12-22","type":"radio","title":"时间待定"}]}]
        """#
        let feed = try LaplaceFeed.parse(Data(json.utf8),source:.api)
        assert(feed.slots.count == 2 && feed.days.count == 6)
        let time = ISO8601DateFormatter().date(from:"2026-12-18T12:00:00Z")!
        assert(feed.slots[time] == "周五修订")
        let prior = time.addingTimeInterval(-3600)
        let local = FlowerEvent(title:"自己的日程",start:time)
        assert(diary.save(local,now:prior) && diary.merge(feed,now:prior))
        assert(diary.events.count == 3 && diary.due(at:prior).isEmpty && diary.due(at:time).count == 2)
        var item = diary.events.first(where:{ $0.isLive && $0.start == time })!
        assert(item.lead == 0)
        item.lead = 10
        assert(diary.save(item,now:prior))
        let notice = diary.due(at:item.planned).first!
        assert(notice.isLive && diary.respond(notice,delay:5,now:item.planned))
        assert(diary.merge(feed,now:prior) && diary.due(at:item.planned).isEmpty)
        let reload = FlowerCalendar(prefs:prefs)
        let resume = item.planned.addingTimeInterval(300)
        assert(reload.due(at:resume).first?.id == item.id)
        let source = #"""
        export const events: WeekItem[] = [
          // { date: "2026-12-31 20:00+08:00", type: "game", title: "模板", },
          { year: 2026, week: 51, events: [
            { date: "2026-12-18 20:00+08:00", type: "sing", title: "旧场", cancelled: true, },
            { date: "2026-12-18 21:00+08:00", type: "sing", title: "新场 \"花店\"", },
          ] },
        ];
        """#
        let repo = try LaplaceFeed.parse(Data(source.utf8),source:.repository)
        assert(repo.slots.count == 1 && repo.slots[time.addingTimeInterval(3600)] == "新场 \"花店\"")
        assert(reload.merge(repo,now:prior) && reload.events.contains(local))
        assert(reload.events.first(where:{ $0.id == item.id })?.lead == 10)
        assert(!reload.save(item,now:prior))
        let cancelled = source.replacingOccurrences(of:"type: \"sing\"",with:"type: \"rest\"")
        assert(reload.merge(try! LaplaceFeed.parse(Data(cancelled.utf8),source:.repository),now:prior))
        assert(reload.events.contains(local) && !reload.events.contains(where:{$0.id == item.id}))
        for bad in ["[]","<html>challenge</html>",json.replacingOccurrences(of:"+08:00",with:"")] {
            assert((try? LaplaceFeed.parse(Data(bad.utf8),source:.api)) == nil)
        }
        assert((try? LaplaceFeed.parse(Data(source.dropLast(2).utf8),source:.repository)) == nil)
        var calls = 0
        let live = LiveSchedule(prefs:prefs,diary:reload) {
            calls += 1
            if calls > 1 { throw URLError(.notConnectedToInternet) }
            return feed
        }
        live.schedule()
        assert(!live.automatic && !live.running && calls == 0)
        live.setAutomatic(true)
        live.schedule()
        while live.running { await Task.yield() }
        assert(calls == 1 && live.success != nil && live.source == .api)
        let next = FlowerCalendar.calendar.dateInterval(of:.day,for:Date())!.end
        assert(live.delay(at:Date())! > 0 && live.delay(at:next.addingTimeInterval(61)) == 0)
        let before = reload.events
        let reopened = LiveSchedule(prefs:prefs,diary:reload)
        assert(reopened.automatic && reopened.delay(at:Date())! > 0 && reopened.source == .api)
        live.sync()
        assert(!live.running && live.message == nil)
        prefs.set(Date().addingTimeInterval(-70),forKey:"liveSchedule.attempt")
        let offline = LiveSchedule(prefs:prefs,diary:reload) { throw URLError(.notConnectedToInternet) }
        offline.sync()
        while offline.running { await Task.yield() }
        assert(offline.message != nil && reload.events == before)
        offline.setAutomatic(false)
        live.setAutomatic(false)
        assert(live.delay(at:Date()) == nil && !prefs.bool(forKey:"liveSchedule.automatic"))
        print("PASS LAPLACE source parsing, timezone, cancellations, per-show edits, overlap, deduplication, restart, daily opt-in and offline cache")
    }

    @MainActor static func checkWelcomeStartup(avatar:NSImage?) async throws {
        let suite="flower.welcome.tests."+UUID().uuidString
        let p=UserDefaults(suiteName:suite)!
        defer {p.removePersistentDomain(forName:suite)}
        var requests=0, operations=[LoginOperation]()
        var state=LoginState.off, registration=LoginState.enabled
        let updates=UpdateCheck(installed:FlowerVersion("2.0.0")!,prefs:p){
            requests+=1
            return FlowerRelease(tag:"v2.0.0",title:"Fixture")
        }
        let model=FlowerSettings(prefs:p,pet:p,schedule:ReminderSchedule(prefs:p),avatar:avatar,updates:updates){op in
            operations.append(op)
            switch op {
            case .status: break
            case .enable: if registration == .failed {return .failed}; state=registration
            case .disable: state = .off
            }
            return state
        }
        func read() async {
            await withCheckedContinuation{done in model.readLogin(.status){done.resume()}}
        }
        func save(_ launch:Bool?,_ auto:Bool?) async -> String? {
            await withCheckedContinuation{done in
                model.saveStartup(loginChoice:launch,updateChoice:auto){notice in done.resume(returning:notice)}
            }
        }
        await read()
        var notice=await save(nil,nil)
        precondition(notice==nil && state == .off && !updates.automatic && requests==0 && operations == [.status])
        notice=await save(true,nil)
        precondition(notice==nil && operations == [.status,.enable] && !updates.automatic && requests==0)
        notice=await save(nil,true)
        try await capture(GardenWelcome(model:model,finish:{_ in}),size:GardenWelcome.size,file:"welcome-startup-on",dark:true)
        precondition(notice==nil && updates.automatic && requests==1 && state == .enabled)
        operations.removeAll()
        notice=await save(nil,nil)
        precondition(notice==nil && operations.isEmpty && state == .enabled && updates.automatic)
        notice=await save(false,false)
        precondition(notice==nil && operations == [.disable] && state == .off && !updates.automatic)
        registration = .approval
        notice=await save(true,nil)
        precondition(notice?.contains("允许")==true && model.login == .approval)
        _=await save(false,nil)
        registration = .failed
        notice=await save(true,true)
        precondition(notice?.contains("重试")==true && state == .off && model.login == .off && updates.automatic)
        state = .install
        await read()
        operations.removeAll()
        notice=await save(nil,false)
        precondition(notice==nil && operations.isEmpty && !updates.automatic && requests==1)
        for unavailable in [LoginState.install,.pending,.failed] {precondition(!unavailable.canChange)}
        print("PASS welcome defaults, existing preferences, independent switches, approval, failure and unavailable login items")
    }

    @MainActor static func capture<V: View>(_ content: V, size requested: NSSize, file: String, dark: Bool = false) async throws {
        let host = NSHostingView(rootView:content)
        if file.hasPrefix("butler-") { host.sizingOptions=[] }
        let initial = requested == .zero ? host.fittingSize : requested
        let window = NSWindow(contentRect:NSRect(origin:.zero,size:initial),styleMask:.borderless,backing:.buffered,defer:false)
        window.appearance = NSAppearance(named:dark ? .darkAqua : .aqua)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.alphaValue = 0
        window.orderBack(nil)
        defer { window.close() }
        try await Task.sleep(nanoseconds:170_000_000)
        host.layoutSubtreeIfNeeded()
        window.displayIfNeeded()
        let size = host.bounds.size
        if file == "model-settings" { assert(size.width == 404 && size.height >= 340,"Model form clipped: \(size)") }
        else if file.hasPrefix("tone-") { assert(size.width==286 && size.height>210 && size.height<370) }
        else if file=="diagnose" {assert(size.width==416 && size.height>245)}
        else if requested == .zero { assert(size.width >= 420 && size.height >= 210) }
        else { assert(size == requested,"\(file) expected \(requested), received \(size)") }
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*2),pixelsHigh:Int(size.height*2),
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        rep.size = size
        host.cacheDisplay(in:host.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file+".png"))
    }
}
