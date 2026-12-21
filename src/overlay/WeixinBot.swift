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
    private var generation=UUID()
    private var account: WXAccount?
    private var panel: WXPanel?
    private var pin:String?
    private var state="off"
    private var status="未连接"
    private var lastDelivery=""
    private var hasSaved:Bool { prefs.bool(forKey:"wxHasBinding") }
    private var usePush:Bool {
        get { prefs.bool(forKey:"wxSchedulePush") }
        set { prefs.set(newValue,forKey:"wxSchedulePush") }
    }
    var onScheduleChange:(()->Void)?
    var onStatusChange:(()->Void)?
    var settingsSummary: String {
        if account != nil && ["bound","online","sent"].contains(state) {
            return usePush ? "已连接 · 推送已开启" : "已连接 · 推送已关闭"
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
            report("connecting","正在连接微信")
            listen()
            if let due=schedule.due(at:now()) {notify(due)}
        } catch { if id==generation {report("locked","钥匙串暂不可用，请重试")} }
    }
    private func stop() {
        generation=UUID()
        login?.cancel();login=nil;inbox?.cancel();inbox=nil
        alert?.cancel();alert=nil;pin=nil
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
                        self.persist(active)
                        if let wants=WXAssistant.switchRequest(command) {self.usePush=wants}
                        let ms=(m["create_time_ms"] as? NSNumber)?.doubleValue ?? 0
                        let sentAt=ms > 0 ? Date(timeIntervalSince1970:ms/1000) : nil
                        let response=WXAssistant.reply(command,schedule:self.schedule,now:now,sentAt:sentAt)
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
        report("expired","登录已失效，请断开后重新扫码")
    }
    private func transmit(_ text:String,using a:WXAccount,reminder:Bool,id:UUID) async {
        guard generation==id,!Task.isCancelled else {return}
        do {
            try await api.send(text,to:a)
            guard generation==id,!Task.isCancelled else {return}
            lastDelivery = reminder ? "日程提醒已提交微信" : "已提交私聊回复"
            report("sent","奶绿已提交回复，请在微信里查看")
        } catch {
            guard generation==id,!Task.isCancelled else {return}
            if (error as? WXError) == .expired {expire();return}
            let uncertain=(error as? WXError) == .malformed || error is URLError
            lastDelivery=uncertain ? "发送结果未确认" : "微信未接受消息"
            report("unsent",lastDelivery+"，请再发一句「报到」")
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
            option("微信日程提醒",#selector(togglePush),usePush)
            option("在微信里发「日程」查看安排")
        }
        if state == "locked" { option("重试访问钥匙串",#selector(retry)) }
        choices.addItem(.separator())
        option("断开本机连接…",#selector(unlink))
    }
    @objc private func retry(){ Task { await start() } }
    @objc private func pair(){ openPairing() }
    @objc private func togglePush(){ usePush.toggle() }
    @objc private func unlink() {
        let box=NSAlert()
        box.messageText="断开微信小管家？"
        box.informativeText="停止本机收发，并移除钥匙串中的绑定凭证。Mac 日程提醒照常保留。如需撤销微信端绑定，请在微信里解除 ClawBot 连接。"
        box.addButton(withTitle:"取消")
        box.addButton(withTitle:"断开")
        guard box.runModal() == .alertSecondButtonReturn else {return}
        stop()
        account=nil;lastDelivery=""
        panel?.window.close()
        do {
            try store.delete()
            for key in ["wxHasBinding","wxSchedulePush","wxMemoryOnly"] {prefs.removeObject(forKey:key)}
            report("off","未连接")
        } catch {
            prefs.set(false,forKey:"wxHasBinding")
            report("off","已停用，钥匙串记录未删除")
        }
    }
}
