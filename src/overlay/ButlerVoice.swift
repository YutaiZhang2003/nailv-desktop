import AppKit
import AVFoundation
import Speech

// One explicit, bounded dictation session. Recognition only edits the composer.
// There is no path from audio callbacks to send(), confirm() or the calendar.
@MainActor final class ButlerVoice:ObservableObject {
    enum Phase { case idle, authorizing, listening, finishing }
    @Published private(set) var phase:Phase = .idle
    @Published private(set) var status:String?
    @Published private(set) var draft:String?
    var active:Bool { phase != .idle }
    private var seed=""
    private var generation=0
    private var engine:AVAudioEngine?
    private var recognizer:SFSpeechRecognizer?
    private var request:SFSpeechAudioBufferRecognitionRequest?
    private var task:SFSpeechRecognitionTask?
    private var heard=false

    func start(with text:String) {
        guard !active else {return}
        generation += 1
        let id=generation
        seed=text
        heard=false
        draft=nil
        phase = .authorizing
        status="等待语音识别和麦克风授权…"
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized:authorizeMic(id)
        case .notDetermined:
            SFSpeechRecognizer.requestAuthorization { [weak self] permission in
                DispatchQueue.main.async {
                    guard let self, self.generation==id else {return}
                    if permission == .authorized {self.authorizeMic(id)}
                    else {self.release("未获语音识别权限。可在「隐私与安全性 → 语音识别」中开启。")}
                }
            }
        default:release("未获语音识别权限。可在「隐私与安全性 → 语音识别」中开启。")
        }
    }
    private func authorizeMic(_ id:Int) {
        guard let local=SFSpeechRecognizer(locale:Locale(identifier:"zh-CN")),
              local.supportsOnDeviceRecognition else {
            release("普通话本机识别尚未就绪。请在系统键盘的「听写」中添加普通话，或先打字。")
            return
        }
        recognizer=local
        if AVCaptureDevice.authorizationStatus(for:.audio) == .authorized {
            listen(id)
        } else {
            AVCaptureDevice.requestAccess(for:.audio) { [weak self] allowed in
                DispatchQueue.main.async {
                    guard let self, self.generation==id else {return}
                    if allowed { self.listen(id) }
                    else { self.release("未获麦克风权限。可在「隐私与安全性 → 麦克风」中开启。") }
                }
            }
        }
    }
    // This callback runs on the audio thread, never the main actor.
    nonisolated private static func connect(_ node:AVAudioInputNode,format:AVAudioFormat,request:SFSpeechAudioBufferRecognitionRequest) {
        node.installTap(onBus:0,bufferSize:1024,format:format) { buffer,_ in request.append(buffer) }
    }
    private func listen(_ id:Int, retryFocus:Bool = true) {
        guard id == generation, phase == .authorizing else { return }
        // System permission sheets may dismiss just after their callbacks.
        // Never start capturing in a different app or behind the calendar.
        guard NSApp.isActive, NSApp.keyWindow?.title == "奶绿小管家" else {
            if retryFocus {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.45) { [weak self] in
                    self?.listen(id,retryFocus:false)
                }
            } else { release("请回到对话窗口后再点麦克风。") }
            return
        }
        guard let recognizer,recognizer.supportsOnDeviceRecognition,recognizer.isAvailable else {
            release("本机普通话识别暂时不可用，请稍后重试。")
            return
        }
        let engine=AVAudioEngine()
        let node=engine.inputNode
        let format=node.outputFormat(forBus:0)
        guard format.channelCount>0, format.sampleRate>0 else {
            release("没找到可用的麦克风，请检查系统的声音输入。")
            return
        }
        let req=SFSpeechAudioBufferRecognitionRequest()
        req.requiresOnDeviceRecognition=true
        req.shouldReportPartialResults=true
        req.taskHint = .dictation
        req.contextualStrings=["奶绿","待办","提醒我","优先级","上班","下班","花店日历","取快递","买菜","交电费","推迟到明天"]
        self.engine=engine
        request=req
        Self.connect(node,format:format,request:req)
        engine.prepare()
        do {try engine.start()} catch {
            release("麦克风启动失败，请检查输入设备。")
            return
        }
        phase = .listening
        status="正在听普通话 · 点停止结束，最长 30 秒"
        task=recognizer.recognitionTask(with:req) { [weak self] result,error in
            let text=result?.bestTranscription.formattedString ?? ""
            let final=result?.isFinal == true
            let failed=error != nil
            DispatchQueue.main.async {
                guard let self,self.generation==id else {return}
                if !text.isEmpty {
                    self.draft=Self.merged(seed:self.seed,words:text)
                    self.heard=true
                }
                if final || failed {
                    self.release(self.heard ? "已转为文字，请检查后发送。":"没有听清，请重试或直接打字。")
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+30) { [weak self] in
            guard let self,self.generation==id else {return}
            self.stop()
        }
    }
    static func merged(seed:String,words:String) -> String {
        let clean=words.trimmingCharacters(in:.whitespacesAndNewlines)
        return seed+(seed.isEmpty || seed.last?.isWhitespace == true || clean.isEmpty ? "" : " ")+clean
    }
    private func endAudio() {
        if let engine {
            engine.stop()
            engine.inputNode.removeTap(onBus:0)
            self.engine=nil
        }
        request?.endAudio()
        request=nil
    }
    func stop() {
        guard phase == .listening else {return}
        phase = .finishing
        status="正在整理文字…"
        let id=generation
        endAudio()
        DispatchQueue.main.asyncAfter(deadline:.now()+2) { [weak self] in
            guard let self,self.generation==id else {return}
            self.release(self.heard ? "已转为文字，请检查后发送。":"没有听清，请重试或直接打字。")
        }
    }
    func cancel() {
        if active {draft=seed;release(nil)}
        else {status=nil}
    }
    private func release(_ message:String?) {
        generation+=1
        endAudio()
        task?.cancel()
        task=nil
        recognizer=nil
        status=message
        phase = .idle
    }
}
