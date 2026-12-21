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
        let installed = FlowerVersion("1.7.4")!
        assert(installed == FlowerVersion("v1.7.4"))
        assert(installed > FlowerVersion("v1.7.3")!)
        assert(installed < FlowerVersion("1.10.0")!)
        assert(installed > FlowerVersion("v1.6.99")!)
        for bad in ["", "v", "v1.7", "1.7.", "1.7.3-beta", "v1.7.3/..", "v01.7.0", "1.2.3.4", "-1.2.3"] {
            assert(FlowerVersion(bad) == nil)
        }
        let sample = Data(#"{"tag_name":"v1.8.0","name":"花店桌宠与弹幕机 · 新版本","html_url":"https://example.org/","draft":false,"prerelease":false}"#.utf8)
        let next = try FlowerRelease.parse(data:sample,status:200)
        assert(next.page.absoluteString == "https://github.com/YutaiZhang2003/nailv-desktop/releases/tag/v1.8.0")
        let request = FlowerRelease.request
        assert(request.url?.absoluteString == "https://api.github.com/repos/YutaiZhang2003/nailv-desktop/releases/latest")
        assert(request.httpBody == nil && !request.httpShouldHandleCookies && request.value(forHTTPHeaderField:"Authorization") == nil)
        for status in [403,404,429,500] { assert((try? FlowerRelease.parse(data:sample,status:status)) == nil) }
        for invalid in [#"{"tag_name":"v1.8.0","draft":true,"prerelease":false}"#,
                        #"{"tag_name":"v1.8.0","draft":false,"prerelease":true}"#,
                        #"{"tag_name":"v1.8.0-rc1","draft":false,"prerelease":false}"#, "{}"] {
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
        let fixture = FlowerEvent(title:"组会 · 汇报本周进展",start:seed,lead:10)
        let earlier = seed.addingTimeInterval(-3600)
        for offset in [-7,2,8,12] {
            let date = cal.date(byAdding:.day,value:offset,to:seed)!
            assert(book.save(FlowerEvent(title:"阅读笔记",start:date),now:date.addingTimeInterval(-60)))
        }
        assert(book.save(FlowerEvent(title:"整理实验记录",start:seed.addingTimeInterval(4500)),now:earlier))
        assert(book.save(fixture,now:earlier))
        assert(book.events(on:today).count == 2)
        assert(book.draft(now:earlier).lead == 0)
        assert(!book.save(FlowerEvent(title:"   ",start:seed)))
        try await checkLiveSchedule()
        checkLocalDays()
        let show = seed.addingTimeInterval(-1800)
        let sampleFeed = LaplaceFeed(source:.api,days:[LaplaceFeed.beijing.startOfDay(for:show)],
                                     slots:[show:"花店歌回（示例）"],through:show)
        assert(book.merge(sampleFeed,now:earlier))
        let showEvent = book.events.first(where:\.isLive)!
        for page in FlowerPage.allCases {
            model.page = page
            try await capture(SettingsView(model:model),size:SettingsView.size,file:"settings-\(page.rawValue)")
        }
        model.page = .calendar
        try await capture(SettingsView(model:model),size:SettingsView.size,file:"calendar-dark",dark:true)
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
        assert(UpdateCheck(installed:FlowerVersion("1.8.0")!,prefs:prefs).newer == nil)
        assert(UpdateCheck(installed:FlowerVersion("1.9.0")!,prefs:prefs).newer == nil)
        assert(UpdateCheck(installed:installed,prefs:prefs).newer == next)
        print("PASS stable releases, safe links, daily throttle, repeat suppression, manual retry, login states, time collisions and six settings pages")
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

    @MainActor static func capture<V: View>(_ content: V, size requested: NSSize, file: String, dark: Bool = false) async throws {
        let host = NSHostingView(rootView:content)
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
        if requested == .zero { assert(size.width >= 420 && size.height >= 210) }
        else { assert(size == requested) }
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:Int(size.width*2),pixelsHigh:Int(size.height*2),
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        rep.size = size
        host.cacheDisplay(in:host.bounds,to:rep)
        try rep.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:file+".png"))
    }
}
