import AppKit

@MainActor final class WeixinBot:NSObject {
    private let schedule: ReminderSchedule
    private let prefs:UserDefaults
    private let api: WXTransport
    private let store: WXStore
    private let now:()->Date
    private var login: Task<Void,Never>?
    private var inbox: Task<Void,Never>?
    private var alert: Task<Void,Never>?
    private var calendarAlert: Task<Void,Never>?
    private var briefAlert:Task<Void,Never>?
    private var weatherTask:Task<Void,Never>?
    private var assistant:WeixinButler?
    private var cloud:FlowerChat?
    private var latestPrivateMessage:Date?
    private var generation=UUID()
    private var account: WXAccount?
    private var panel: WXPanel?
    private var pin:String?
    private var state="off"
    private var status="未连接"
    // A successful reply doesn't prove an earlier scheduled push was accepted.
    // Keep just the last result per channel for this binding, in memory only.
    private var lastIncoming:String?
    private var lastReply:String?
    private var lastReminder:String?
    var deliveryDetails:[String] { [lastIncoming,lastReply,lastReminder].compactMap { $0 } }
    private func stamp(_ date:Date)->String {
        let day=ReminderSchedule.calendar.dateComponents([.month,.day],from:date)
        return "\(day.month!)/\(day.day!) "+ReminderSchedule.clock(date)
    }
    private func record(_ result:String,reminder:Bool) {
        let line=stamp(now())+" · "+result
        if reminder { lastReminder="主动提醒 · "+line }
        else { lastReply="私聊回复 · "+line }
    }
    private var hasSaved:Bool { prefs.bool(forKey:"wxHasBinding") }
    var bound:Bool {account != nil && state != "expired"}
    private(set) var usePush:Bool {
        get { prefs.bool(forKey:"wxSchedulePush") }
        set {
            if newValue != usePush {
                prefs.set(newValue,forKey:"wxSchedulePush")
                if !newValue {alert?.cancel();calendarAlert?.cancel();briefAlert?.cancel()}
                else if calendarEnabled { prefs.set(now(),forKey:"wxCalendarSince") }
                onStatusChange?()
            }
        }
    }
    // The Mac owner grants the additional scope locally. Neither a message
    // nor an existing daily-reminder subscription can opt a user into it.
    var syncEnabled:Bool { assistant != nil && prefs.bool(forKey:"wxButlerSync") }
    var calendarEnabled:Bool { syncEnabled && prefs.bool(forKey:"wxCalendarPush") }
    func share(diary:FlowerCalendar,todos:GardenTodos,cloud:FlowerChat?=nil,weatherAPI:FlowerTransport=FlowerHTTPS()) {
        weatherTask?.cancel()
        assistant=WeixinButler(diary:diary,todos:todos,schedule:schedule,prefs:prefs,weatherAPI:weatherAPI)
        self.cloud=cloud
        cloud?.weixinConnection(account?.boundAt,sync:syncEnabled)
    }
    func setSync(_ enabled:Bool) {
        guard !enabled || (bound && assistant != nil) else {return}
        weatherTask?.cancel()
        assistant?.reset()
        prefs.set(enabled,forKey:"wxButlerSync")
        cloud?.weixinConnection(account?.boundAt,sync:syncEnabled)
        if !enabled {
            assistant?.diary.history.forgetPhone()
            setCalendarPush(false)
        }
        onStatusChange?()
    }
    func setCalendarPush(_ enabled:Bool) {
        guard !enabled || (syncEnabled && bound) else {return}
        if enabled && !calendarEnabled { prefs.set(now(),forKey:"wxCalendarSince") }
        if !enabled {
            calendarAlert?.cancel();prefs.removeObject(forKey:"wxCalendarSince")
            setBriefPush(false)
        }
        prefs.set(enabled,forKey:"wxCalendarPush")
        onStatusChange?()
    }
    var onScheduleChange:(()->Void)?
    func resetDraft(){
        weatherTask?.cancel()
        assistant?.reset()
        calendarAlert?.cancel()
        if calendarEnabled {prefs.set(now(),forKey:"wxCalendarSince")}
    }
    var onStatusChange:(()->Void)?
    var canSendBriefs:Bool {bound && usePush && calendarEnabled && !prefs.bool(forKey:"wxMemoryOnly")}
    func setBriefPush(_ enabled:Bool) {
        guard !enabled || canSendBriefs else {return}
        if !enabled {briefAlert?.cancel()}
        prefs.set(enabled,forKey:BriefDelivery.phoneKey)
        onStatusChange?()
    }
    func checkBrief(now instant:Date) {
        guard briefAlert==nil,canSendBriefs,let assistant,
              ["online","sent","bound"].contains(state),account?.context.isEmpty==false,
              let edition=BriefDelivery(prefs).claim(now:instant,phone:true) else {return}
        let id=generation
        briefAlert=Task { [weak self] in
            guard let self else {return}
            defer {if id==self.generation {self.briefAlert=nil}}
            guard id==self.generation,!Task.isCancelled,self.canSendBriefs,self.prefs.bool(forKey:BriefDelivery.phoneKey),
                  let user=self.account,!user.context.isEmpty,BriefDelivery(self.prefs).enabled(edition),
                  GardenDay(instant)==GardenDay(self.now()) else {return}
            await self.transmit(assistant.report(edition,now:instant),using:user,reminder:true,id:id)
        }
    }
    var diagnosis:GardenDiagnostic {
        GardenDiagnostic.explain(state:state,bound:bound,saved:hasSaved,temporary:prefs.bool(forKey:"wxMemoryOnly"),
            context:account?.context.isEmpty==false,sync:syncEnabled,push:usePush,calendar:calendarEnabled,details:deliveryDetails)
    }
    func repair() {
        switch diagnosis.action {
        case .pair:openPairing()
        case .unlock:retry()
        case .rebind:disconnectAccount(reconnect:true)
        case .retry:
            guard account != nil,state=="retry" else {return}
            report("connecting","正在重新连接微信")
            listen()
        case .manage,.none:break
        }
    }
    var settingsSummary: String {
        if state=="bound",account?.context.isEmpty == true { return "已绑定，请用微信私聊发「报到」" }
        if account != nil && ["bound","online","sent"].contains(state) {
            if syncEnabled {
                return "已同步 · "+(usePush ? (calendarEnabled ? "日常和日历推送":"仅日常推送"):"推送已关")+(cloud?.phoneReady==true ? " · AI":"")
            }
            return usePush ? "已连接 · 仅日常推送" : "已连接 · 推送已关闭"
        }
        return status.replacingOccurrences(of:"\n",with:" ")
    }
    var avatar:NSImage?
    init(schedule:ReminderSchedule,prefs:UserDefaults = .standard,api:WXTransport = WXAPI(),
         store:WXStore = WXKeychain(),now:@escaping ()->Date = Date.init) {
        self.schedule=schedule;self.prefs=prefs;self.api=api
        self.store=store;self.now=now
        super.init()
    }
    func start() async {
        guard hasSaved,account==nil,state != "unlocking" else {return}
        let id=generation
        report("unlocking","正在读取本机钥匙串")
        do {
            let saved=try await store.read()
            guard id==generation,!Task.isCancelled else {return}
            guard let a=saved else {
                prefs.removeObject(forKey:"wxHasBinding")
                report("expired","未找到绑定记录，请重新扫码")
                return
            }
            account=a
            cloud?.weixinConnection(a.boundAt,sync:syncEnabled)
            report("connecting","正在连接微信")
            listen()
            if let due=schedule.due(at:now()) {notify(due)}
            notifyCalendar()
        } catch { if id==generation {report("locked","钥匙串暂不可用，请重试")} }
    }
    private func stop() {
        weatherTask?.cancel();weatherTask=nil
        briefAlert?.cancel();briefAlert=nil
        generation=UUID()
        login?.cancel();login=nil;inbox?.cancel();inbox=nil
        alert?.cancel();alert=nil;pin=nil
        calendarAlert?.cancel();calendarAlert=nil
        lastIncoming=nil;lastReply=nil;lastReminder=nil
        assistant?.reset()
        latestPrivateMessage=nil
        cloud?.weixinConnection(nil,sync:false)
    }
    func shutdown() { stop() }
    private func report(_ key:String,_ message:String,qr:String="") {
        state=key;status=message
        onStatusChange?()
        // Only coarse states are visible outside the app. No credentials,
        // message text, scan challenges or account identifiers in preferences.
        if prefs.string(forKey:"wxLinkStatus") != key { prefs.set(key,forKey:"wxLinkStatus") }
        if let panel, panel.window.isVisible {
            panel.display(key,status:message,qr:qr)
        }
    }
    private func persist(_ data:WXAccount) {
        account=data
        do {
            try store.write(data)
            prefs.set(true,forKey:"wxHasBinding")
            prefs.set(false,forKey:"wxMemoryOnly")
        } catch {
            prefs.set(true,forKey:"wxMemoryOnly")
        }
    }
    func openPairing() {
        guard account==nil, !hasSaved else {return}
        if let panel, panel.window.isVisible {panel.show();return}
        let p=WXPanel(avatar:avatar)
        p.onRefresh={ [weak self] in self?.bind() }
        p.onClose={ [weak self] in
            guard let self else {return}
            self.panel=nil
            if self.account==nil {
                self.stop()
                self.report("off","未连接")
            }
        }
        p.onPin={ [weak self] digits in self?.pin=digits }
        panel=p
        p.show()
        bind()
    }
    private func bind() {
        guard account==nil else {return}
        stop()
        let id=generation
        login=Task { [weak self] in
            guard let self else {return}
            do {
                for _ in 0..<4 {
                    self.report("loading","正在向微信申请绑定二维码…")
                    let qr=try await self.api.qr()
                    guard self.generation==id else {return}
                    guard let value=qr["qrcode"] as? String,!value.isEmpty,
                          let display=qr["qrcode_img_content"] as? String,WXAPI.qrContent(display) else { throw WXError.malformed }
                    self.report("qr","请用 iPhone 微信扫一扫\n确认绑定自己的 ClawBot",qr:display)
                    var host=WXAPI.origin
                    let end=Date().addingTimeInterval(260)
                    var verification:String?
                    var scanned=false
                    poll: while self.generation==id && Date()<end {
                        let response: WXObject
                        do {response=try await self.api.poll(value,host:host,pin:verification)}
                        catch let e as URLError where e.code == .timedOut || e.code == .networkConnectionLost {
                            try await Task.sleep(nanoseconds:500_000_000)
                            continue
                        }
                        guard self.generation==id else {return}
                        let mode=response["status"] as? String ?? ""
                        switch mode {
                        case "confirmed":
                            let account=try WXAccount(response:response,now:self.now())
                            self.pin=nil
                            self.persist(account)
                            self.login=nil
                            self.setSync(false)
                            self.usePush=false
                            self.report("bound","已绑定。请在微信里给机器人发「报到」\n需要推送时请发「开启微信提醒」。")
                            self.listen()
                            return
                        case "scaned_but_redirect","scanned_but_redirect":
                            guard let h=response["redirect_host"] as? String else { throw WXError.untrusted }
                            host=try WXAPI.host(from:h)
                            self.report("scanned","已扫码，请在 iPhone 微信中确认")
                            scanned=true
                        case "scaned","scanned":
                            verification=nil
                            if !scanned {self.report("scanned","已扫码，请在 iPhone 微信中确认")}
                            scanned=true
                        case "wait": break
                        case "expired","verify_code_blocked":break poll
                        case "binded_redirect":
                            self.report("failure","微信提示已有绑定，请在微信内检查连接")
                            return
                        case let s where s.contains("need_verifycode"):
                            self.report("pin",verification == nil ? "请在这里输入微信绑定页的验证码" : "验证码未通过，请看手机上的新提示")
                            self.pin=nil
                            while self.pin==nil && Date()<end {
                                try await Task.sleep(nanoseconds:200_000_000)
                            }
                            verification=self.pin
                            self.pin=nil
                            self.report("scanned","等待微信确认…")
                            scanned=false
                        default:throw WXError.malformed
                        }
                        try await Task.sleep(nanoseconds:400_000_000)
                    }
                    if self.generation != id {return}
                }
                self.report("expired","二维码已过期，请点下方按钮刷新")
            } catch {
                guard self.generation==id else {return}
                self.report("failure",(error as? WXError)?.message ?? "网络暂时不可用，请稍后刷新二维码")
            }
        }
    }
    // Only invoked after WXAccount.accept verified the binding, recipient,
    // message type, freshness and replay key. A chat turn cannot change
    // the owner's Mac permissions or confirm an existing local draft.
    private func conversationalReply(_ text:String,assistant:WeixinButler,now:Date,sentAt:Date?,id:UUID)->String? {
        guard let cloud,cloud.phoneEnabled,cloud.weixinAvailable else {return nil}
        let word=WXAssistant.command(text)
        if ["开启微信ai","关闭微信ai"].contains(word) {return "请在 Mac 小管家「记忆」中管理微信 AI。"}
        let command=FlowerMemory.command(text)
        if command==nil && assistant.needsLocal(text,now:now) {return nil}
        guard let sentAt,sentAt.timeIntervalSince1970>=floor(cloud.weixinSince),
              sentAt.timeIntervalSince(now)<=60,now.timeIntervalSince(sentAt)<=600,
              latestPrivateMessage.map({sentAt >= $0}) ?? true else {return "这条消息的时间较早或不完整，未交给模型，也没有改动记忆。"}
        guard !prefs.bool(forKey:"wxMemoryOnly") else {return "钥匙串暂时不可用，微信 AI 已暂停。"}
        assistant.endFollowUp()
        if let command {return cloud.handleMemory(command,phone:true)}
        guard cloud.phoneReady else {return "请先在 Mac 上选择模型并保存密钥。日程和待办照常可用。"}
        guard !FlowerMemory.sensitive(text) else {return "这条消息可能包含敏感信息，已留在本机处理，没有交给模型。"}
        let accepted=cloud.enqueuePhone(text) { [weak self,weak cloud] reply in
            guard let self,let current=self.account,self.generation==id,self.syncEnabled,cloud?.phoneReady==true else {return false}
            return await self.transmit(reply,using:current,reminder:false,id:id)
        }
        return accepted ? "" : "前面还有几条消息正在回复，请稍后再试。"
    }
    // An authenticated private query can use a city, never the Mac's location.
    // Keep polling for reminders and revocations while the weather loads.
    private func lookupWeather(_ query:WeatherQuestion,assistant:WeixinButler,now:Date,id:UUID) {
        assistant.endFollowUp()
        weatherTask?.cancel()
        weatherTask=Task { [weak self] in
            let answer:String
            do {answer=try await assistant.weather.query(query,now:now).text}
            catch {answer=(error as? WeatherIssue)?.message ?? WeatherIssue.unavailable.message}
            guard !Task.isCancelled,let self,self.generation==id,self.syncEnabled,
                  self.assistant===assistant,let owner=self.account else {return}
            await self.transmit(answer,using:owner,reminder:false,id:id)
        }
    }
    private func listen() {
        inbox?.cancel()
        let id=generation
        inbox=Task { [weak self] in
            guard let self else {return}
            var tries=0
            while self.generation==id, !Task.isCancelled, let a=self.account {
                do {
                    let result=try await self.api.receive(a)
                    guard self.generation==id,!Task.isCancelled else {return}
                    tries=0
                    let messages=result["msgs"] as? [WXObject] ?? []
                    for m in messages {
                        guard var active=self.account,self.generation==id,!Task.isCancelled else {return}
                        let now=self.now()
                        guard let command=active.accept(m,now:now) else {
                            if active.context.isEmpty && m["message_type"] as? Int == 1 {
                                self.report("ignored","没有匹配的私聊。请用扫码的微信发「报到」")
                            }
                            continue
                        }
                        self.lastIncoming="收到私聊 · "+self.stamp(now)
                        self.assistant?.diary.history.react(.message)
                        self.persist(active)
                        if command.count>2000 || command.utf8.count>16000 {
                            await self.transmit("消息太长，请分成 2000 字以内的短句。",using:active,reminder:false,id:id)
                            continue
                        }
                        if let wants=WXAssistant.switchRequest(command) {self.usePush=wants}
                        let ms=(m["create_time_ms"] as? NSNumber)?.doubleValue ?? 0
                        let sentAt=ms > 0 ? Date(timeIntervalSince1970:ms/1000) : nil
                        var response:String
                        if self.syncEnabled,let assistant=self.assistant {
                            if let query=assistant.weather.question(command,now:now) {
                                guard let sentAt,(-60...600).contains(now.timeIntervalSince(sentAt)),
                                      self.latestPrivateMessage.map({sentAt >= $0}) ?? true else {continue}
                                self.latestPrivateMessage=sentAt
                                self.lookupWeather(query,assistant:assistant,now:now,id:id)
                                continue
                            }
                            self.weatherTask?.cancel()
                            assistant.weather.endTopic()
                            if let sentAt {self.latestPrivateMessage=max(sentAt,self.latestPrivateMessage ?? sentAt)}
                            if let reply=self.conversationalReply(command,assistant:assistant,now:now,sentAt:sentAt,id:id) {
                                if !reply.isEmpty {await self.transmit(reply,using:active,reminder:false,id:id)}
                                continue
                            }
                            response=assistant.reply(command,now:now,sentAt:sentAt,push:self.usePush,
                                calendarPush:self.usePush && self.calendarEnabled)
                            if ["帮助","同步状态","使用说明"].contains(WXAssistant.command(command)),let cloud=self.cloud {
                                response+="\n微信 AI · "+(cloud.phoneReady ? "自动闲聊 · "+cloud.tone.title:"未启用")
                                if cloud.phoneReady {response+="\n"+FlowerMemory.help}
                            }
                        } else {
                            response=WXAssistant.reply(command,schedule:self.schedule,now:now,sentAt:sentAt)
                        }
                        if self.syncEnabled, WXAssistant.command(command)=="同步状态" {
                            response+="\n"+(self.lastReminder ?? "本次启动后还没有发送提醒。")
                            response+="\n早晚报推送 · "+(self.prefs.bool(forKey:BriefDelivery.phoneKey) && self.canSendBriefs ? "已开启":"未开启")
                            response+="\n发「下一项」可查看待确认的提醒。"
                        }
                        self.onScheduleChange?()
                        await self.transmit(response,using:active,reminder:false,id:id)
                    }
                    guard self.generation==id,!Task.isCancelled else {return}
                    if var latest=self.account,let cursor=result["get_updates_buf"] as? String,
                       !cursor.isEmpty,cursor != latest.cursor,cursor.utf8.count<131072 {
                        latest.cursor=cursor
                        self.persist(latest)
                    }
                    if ["connecting","retry"].contains(self.state) {
                        let fresh=self.account?.context.isEmpty != false
                        self.report(fresh ? "bound":"online",fresh ? "已绑定，请给机器人发「报到」":"微信已连接")
                    }
                    try await Task.sleep(nanoseconds:350_000_000)
                } catch {
                    guard self.generation==id,!Task.isCancelled else {return}
                    if (error as? WXError) == .expired {self.expire();return}
                    if (error as? URLError)?.code == .timedOut {
                        try? await Task.sleep(nanoseconds:600_000_000)
                        continue
                    }
                    tries=min(tries+1,6)
                    self.report("retry","微信暂时离线，正在重连")
                    try? await Task.sleep(nanoseconds:UInt64(1<<tries)*1_000_000_000)
                }
            }
        }
    }
    private func expire() {
        stop()
        setBriefPush(false)
        report("expired","登录已失效，请断开后重新扫码")
    }
    @discardableResult private func transmit(_ text:String,using a:WXAccount,reminder:Bool,id:UUID) async ->Bool {
        guard generation==id,!Task.isCancelled else {return false}
        do {
            try await api.send(text,to:a)
            guard generation==id,!Task.isCancelled else {return false}
            record("微信已接受",reminder:reminder)
            report("sent",reminder ? "微信已接受提醒，请在手机查看" : "微信已接受回复，请在手机查看")
            return true
        } catch {
            guard generation==id,!Task.isCancelled else {return false}
            if (error as? WXError) == .expired {expire();return false}
            let result:String
            if case WXError.service(let code)=error {
                result="微信未接受（\(code)）"
            } else {
                // A timeout can follow a successful submit. Do not repeat it.
                result="发送结果未确认"
            }
            record(result,reminder:reminder)
            report("unsent",result+"，请私聊发「报到」")
            return false
        }
    }
    func notify(_ notice:ReminderNotice) {
        guard !notice.preview,usePush,var a=account,state != "expired" else {return}
        let key=notice.fire.timeIntervalSince1970
        guard key > a.lastPush else {return}
        if a.context.isEmpty {
            report("bound","请先在微信里给机器人发「报到」")
            return
        }
        a.lastPush=key
        persist(a)
        let id=generation
        alert=Task { [weak self] in
            await self?.transmit(WXAssistant.prompt(notice),using:a,reminder:true,id:id)
        }
    }
    func notifyCalendar() {
        guard calendarAlert==nil,calendarEnabled,usePush,state != "expired",
              let a=account,!a.context.isEmpty,let assistant,
              let since=prefs.object(forKey:"wxCalendarSince") as? Date else {return}
        let due=assistant.diary.pendingWeixin(at:now(),since:since)
        guard !due.isEmpty else {return}
        let id=generation
        calendarAlert=Task { [weak self] in
            guard let self else {return}
            defer { if self.generation==id {self.calendarAlert=nil} }
            for event in due {
                guard self.generation==id,!Task.isCancelled,self.usePush,self.calendarEnabled,
                      let active=self.account,!active.context.isEmpty else {return}
                guard assistant.diary.claimWeixin(event,now:self.now()) else {continue}
                let title=self.prefs.bool(forKey:"privacy") ? "个人日程":event.title
                let text="奶绿 · 花店日历\n\(event.timeLabel)  \(title)（Mac 本地时间）\n回复「知道啦」「5分钟后」或「10分钟后」。"
                await self.transmit(text,using:active,reminder:true,id:id)
            }
        }
    }
    func addMenu(to menu:NSMenu) {
        let root=NSMenuItem(title:"微信小管家",action:nil,keyEquivalent:"")
        root.image=NSImage(systemSymbolName:"message.fill",accessibilityDescription:"微信小管家")
        let choices=NSMenu()
        root.submenu=choices;menu.addItem(root)
        func option(_ title:String,_ action:Selector?=nil,_ checked:Bool?=nil) {
            let t=NSMenuItem(title:title,action:action,keyEquivalent:"")
            t.target=self
            if let checked {t.state=checked ? .on:.off}
            choices.addItem(t)
        }
        option(status.replacingOccurrences(of:"\n",with:" "))
        if account==nil && !hasSaved {
            option("扫码连接我的微信…",#selector(pair))
            return
        }
        if prefs.bool(forKey:"wxMemoryOnly") {option("钥匙串不可用，连接暂存于本次运行")}
        if account != nil {
            for detail in deliveryDetails { option(detail) }
            option("微信提醒总开关",#selector(togglePush),usePush)
            if assistant != nil {
                choices.addItem(.separator())
                option("微信可查改日历和待办",#selector(toggleSync),syncEnabled)
                if syncEnabled {
                    option("推送个人日历提醒",#selector(toggleCalendar),calendarEnabled)
                    if let cloud {option("微信 AI · "+(cloud.phoneReady ? "自动闲聊":"已暂停")+"（小管家 → 记忆）")}
                    option(usePush ? "直播仅在 Mac 提醒":"总开关已关闭，不会推送")
                }
            }
            option(syncEnabled ? "在微信里发「帮助」查看用法" : "在微信里发「日程」查看安排")
        }
        if state == "locked" { option("重试访问钥匙串",#selector(retry)) }
        choices.addItem(.separator())
        option("断开本机连接…",#selector(unlink))
    }
    @objc private func retry(){ Task { await start() } }
    @objc private func pair(){ openPairing() }
    @objc private func togglePush(){ usePush.toggle() }
    @objc private func toggleSync(){ setSync(!syncEnabled) }
    @objc private func toggleCalendar(){ setCalendarPush(!calendarEnabled) }
    @objc private func unlink() {disconnectAccount(reconnect:false)}
    private func disconnectAccount(reconnect:Bool) {
        let box=NSAlert()
        box.messageText=reconnect ? "清除失效的绑定后重新扫码？":"断开微信小管家？"
        box.informativeText="停止本机收发，并移除钥匙串中的绑定凭证。Mac 日程提醒照常保留。如需撤销微信端绑定，请在微信里解除 ClawBot 连接。"
        box.addButton(withTitle:"取消")
        box.addButton(withTitle:reconnect ? "断开并重新扫码":"断开")
        guard box.runModal() == .alertSecondButtonReturn else {return}
        stop()
        setSync(false)
        account=nil
        panel?.window.close()
        do {
            try store.delete()
            for key in ["wxHasBinding","wxSchedulePush","wxMemoryOnly","wxButlerSync","wxCalendarPush","wxCalendarSince"] {prefs.removeObject(forKey:key)}
            report("off","未连接")
            if reconnect {openPairing()}
        } catch {
            prefs.set(false,forKey:"wxHasBinding")
            report("off","已停用，钥匙串记录未删除")
        }
    }
}
