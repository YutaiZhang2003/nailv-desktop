import Foundation

// The renderer can switch routes without creating any local transcript.
// Only carry stable identifiers, a window title and semantic status across polls.
struct SessionRoute: Hashable {
    let source:TaskSource, id:String
    static func mayBeChatShell(_ url:URL) -> Bool {
        guard url.scheme=="app", ["-","localhost","chatgpt",""].contains(url.host ?? "") else {return false}
        let path=url.fragment?.hasPrefix("/")==true ? (url.fragment ?? "") : url.path
        return ["","/","/index.html","/chatgpt","/chat","/chatgpt/new"].contains(path)
    }
    static func gptComposer(_ name:String) -> Bool {
        let value=name.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:".。… \n"))
        return ["ask anything","ask chatgpt anything","message chatgpt","ask chatgpt","send a message to chatgpt","向 chatgpt 发送消息","给 chatgpt 发送消息","询问 chatgpt","询问任何问题","有问题，尽管问","想问什么都可以","傳訊息給 chatgpt","詢問任何問題","问问 chatgpt"].contains(value)
    }
    init?(gpt url:URL) {
        guard let parts=URLComponents(url:url,resolvingAgainstBaseURL:false),
              parts.user==nil,parts.password==nil,parts.port==nil else {return nil}
        let scheme=parts.scheme?.lowercased(), host=parts.host?.lowercased()
        let web=scheme=="https" && host=="chatgpt.com"
        let desktop=scheme=="app" && ["-","localhost","chatgpt",""].contains(host ?? "")
        guard web || desktop else {return nil}
        var address=parts.percentEncodedPath
        if desktop && (address=="/index.html" || address=="/") && parts.fragment?.hasPrefix("/")==true {
            address=parts.fragment ?? ""
        }
        let path=address.split(separator:"/").map(String.init)
        guard let last=path.last,let uuid=UUID(uuidString:last) else {return nil}
        let base=Array(path.dropLast())
        guard base==["c"] || (base.count==3 && base[0]=="g" && base[2]=="c") ||
              (desktop && [["chatgpt"],["chat"],["chatgpt","c"],["chatgpt","chat"],["chatgpt","conversation"]].contains(base))
              else {return nil}
        source = .gpt;id=uuid.uuidString.lowercased()
    }
    // No invented conversation URL when the local renderer hides its route.
    init(windowID:String,client:TaskSource = .gpt) {source = client;id="window-"+windowID}
    init?(_ url:URL) {
        guard let parts=URLComponents(url:url,resolvingAgainstBaseURL:false),
              ["https","claude"].contains(parts.scheme?.lowercased() ?? ""),
              parts.host?.lowercased()=="claude.ai", parts.port==nil,
              parts.user==nil,parts.password==nil else {return nil}
        let path=parts.percentEncodedPath.split(separator:"/",omittingEmptySubsequences:false)
        guard path.count==3, path[0].isEmpty else {return nil}
        let key=String(path[2])
        switch path[1] {
        case "chat": source = .chat
        case "cowork": source = .cowork
        default:return nil
        }
        if source == .chat {
            id=key.lowercased()
        } else if key.hasPrefix("local_") {
            id=String(key.dropFirst(6)).lowercased()
            guard UUID(uuidString:id) != nil else {return nil}
        } else {
            guard TaskSource.cloudID(key) else {return nil}
            id=key
        }
        guard source.url(id) != nil else {return nil}
    }
}

struct SessionWindowSample {
    enum Phase:String {case running, waiting, complete, cancelled, ready, unknown}
    let route:SessionRoute
    let title:String
    let phase:Phase

    static func clean(_ title:String) -> String {
        var s=title.prefix(220).split(whereSeparator:\.isWhitespace).joined(separator:" ")
        for suffix in [" — Claude"," - Claude"," – Claude"," — ChatGPT"," - ChatGPT"," – ChatGPT"] where s.hasSuffix(suffix) {
            s.removeLast(suffix.count)
        }
        return ["Claude","ChatGPT","Claude Code","Cowork","New chat","新对话","新建对话"].contains(s) ? "" : String(s.prefix(180))
    }

    // Match the accessible names of controls, not words in a response.
    static func status(_ label:String,button:Bool) -> Phase {
        var value=label.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
            .trimmingCharacters(in:CharacterSet(charactersIn:"。.！!"))
        if button {
            for suffix in [" (esc)"," (escape)","（esc）"," (⎋)"," ⎋"] where value.hasSuffix(suffix) {
                value.removeLast(suffix.count)
            }
            if ["停止流式传输","停止流式输出","停止生成内容","停止生成响应","停止回覆","停止回應","停止生成回覆","中止回复","停止回合","停止操作","stop generating response","stop claude's response","stop request","stop replying"].contains(value) {return .running}
            if ["start voice mode","start voice chat","send prompt","send a message","发送提示","发送提示词","启动语音模式","听写","语音模式","启动语音对话"].contains(value) {return .ready}
            switch value {
            case "stop","stop response","stop generating","stop generation","stop claude","stop task","stop session","stop streaming","stop generating message","stop turn","stop execution","停止","停止输出","停止回复","停止生成","停止回应","停止回應","停止响应","停止作答","停止任务","停止运行","停止回答","停止 claude","停止產生","停止生成回复","中断回复","停止傳送":return .running
            case "dictate","voice input","use voice mode","send","send message","send prompt","start dictation","语音输入","使用语音模式","发送","发送消息","傳送","語音輸入","使用語音模式":return .ready
            default:return .unknown
            }
        }
        if ["chatgpt is responding","chatgpt is generating a response","chatgpt is thinking","chatgpt 正在回复","chatgpt 正在思考"].contains(value) {return .running}
        if ["chatgpt has finished responding","chatgpt 已完成回复","chatgpt 已回复","回答已完成","已生成回复","response finished"].contains(value) {return .complete}
        switch value {
        case "claude has finished responding","claude finished responding","claude has completed the response","response complete","response completed","completed","task completed","claude 已完成回复","claude 已完成回覆","claude 已完成响应","claude 已完成回答","claude 已完成回应","回复已完成","已完成","任务已完成":return .complete
        case "claude is responding","claude is thinking","claude is generating a response","generating response","running","in progress","working","claude 正在回复","claude 正在回覆","claude 正在响应","claude 正在思考","正在回复","运行中","进行中","工作中":return .running
        case "awaiting approval","waiting for approval","needs your input","waiting for your input","等待批准","等待回复","需要你的输入","等待确认":return .waiting
        case "response interrupted","response stopped","claude's response was interrupted","cancelled","canceled","failed","已中断","回复已停止","已取消","已停止","已失败","claude 已停止回复","任务失败":return .cancelled
        default:return .unknown
        }
    }
}

struct SessionWindowTracker {
    private struct Turn {
        var row:TaskRow
        var lastSeen:TimeInterval
        var idleSince:TimeInterval?
    }
    private var turns=[SessionRoute:Turn]()
    mutating func ingest(_ samples:[SessionWindowSample],now:TimeInterval,retention:Retention,open:Bool=true) -> [TaskRow] {
        // A closed window or inaccessible sidebar isn't proof of completion.
        turns=turns.filter {
            if $0.value.row.finished {return $0.value.row.secondsRemaining(Int64(now),retention:retention)>0}
            return open && now >= $0.value.lastSeen && now-$0.value.lastSeen < 90
        }
        let stamp=Int64(now)
        for sample in samples {
            let route=sample.route, name=SessionWindowSample.clean(sample.title)
            let old=turns[route]
            let previous=old?.row
            if sample.phase == .running || sample.phase == .waiting {
                let label=sample.phase == .waiting ? "input" : "reasoning"
                let active=previous?.finished == false ? previous : nil
                let row=TaskRow(id:route.id,name:name.isEmpty ? (previous?.name ?? "") : name,
                    started:active?.started ?? stamp,event:label,
                    eventTime:active?.event == label ? (active?.eventTime ?? stamp) : stamp,
                    source:route.source)
                turns[route]=Turn(row:row,lastSeen:now)
                continue
            }
            // Never backfill old chats on launch, login, focus or navigation.
            guard var state=old else {continue}
            if !name.isEmpty && name != state.row.name {
                state.row=TaskRow(id:route.id,name:name,started:state.row.started,event:state.row.event,
                    eventTime:state.row.eventTime,finishedAt:state.row.finishedAt,turnID:state.row.turnID,source:route.source)
                turns[route]=state
            }
            guard !state.row.finished else {continue}
            switch sample.phase {
            case .cancelled: turns.removeValue(forKey:route);continue
            case .ready:
                // Short gaps are normal when a tool changes the composer.
                state.idleSince=state.idleSince ?? now
                if now-(state.idleSince ?? now) < 1.25 {turns[route]=state;continue}
            case .complete: break
            default:state.idleSince=nil;turns[route]=state;continue
            }
            if retention == .off {turns.removeValue(forKey:route);continue}
            state.row=TaskRow(id:route.id,name:state.row.name,started:state.row.started,event:"",
                eventTime:stamp,finishedAt:stamp,turnID:UUID().uuidString,source:route.source)
            turns[route]=state
        }
        return turns.values.map(\.row).sorted(by:FeedSnapshot.ordered)
    }
}
