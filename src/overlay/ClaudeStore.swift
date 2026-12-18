import Foundation

// Only the desktop session is a destination. CLI UUIDs locate the event
// stream and must never be treated as an additional desktop task.
final class ClaudeStore {
    private let app:URL, projects:URL
    private let fs = FileManager.default
    private let decoder = JSONDecoder()
    private let iso = ISO8601DateFormatter(), plain = ISO8601DateFormatter()
    init(desktop:URL? = nil, projects:URL? = nil) {
        let home = FileManager.default.homeDirectoryForCurrentUser
        app = desktop ?? home.appendingPathComponent("Library/Application Support/Claude")
        let config = ProcessInfo.processInfo.environment["CLAUDE_CONFIG_DIR"].flatMap {
            $0.hasPrefix("/") ? URL(fileURLWithPath:$0) : nil
        } ?? home.appendingPathComponent(".claude")
        self.projects = projects ?? config.appendingPathComponent("projects")
        iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
    }

    private struct Session:Decodable {
        let sessionId, cliSessionId, title:String?
        let isArchived, isRunning, lastTurnCutShort, interruptedAwaitingPerson:Bool?
        let createdAt, lastActivityAt, lastTurnEdgeAt, latestUserFrameAt, errorAt, interruptedByQuitAt, completedAt:Int64?
        let completedTurns:Int?
    }
    private struct Block:Decodable { let type,name:String? }
    private struct Message:Decodable {
        let stop_reason:String?
        let content:[Block]?
        enum CodingKeys:String,CodingKey { case stop_reason,content }
        init(from decoder:Decoder) throws {
            let fields = try decoder.container(keyedBy:CodingKeys.self)
            stop_reason = try? fields.decode(String.self,forKey:.stop_reason)
            // A plain string is a prompt, skipped entirely.
            content = try? fields.decode([Block].self,forKey:.content)
        }
    }
    private struct Event:Decodable {
        let type:String
        let subtype, timestamp, _audit_timestamp, uuid, parent_tool_use_id, sourceToolAssistantUUID:String?
        let isSidechain, isMeta, is_error, isApiErrorMessage:Bool?
        let message:Message?
        let duration_ms:Int64?
    }
    private enum Phase { case unknown, running, done, stopped }
    private struct Trace {
        var phase = Phase.unknown
        var start:Int64 = 0, time:Int64 = 0, promptAt:Int64 = 0
        var activity = "", completion = ""
        mutating func advance(_ e:Event, _ at:Int64, cowork:Bool, interrupted:Bool) {
            guard e.isSidechain != true, e.isMeta != true, e.parent_tool_use_id == nil,
                  at > 0, at >= time else { return }
            var kind = "", state = Phase.running
            let blocks = e.message?.content ?? []
            switch e.type {
            case "user":
                if interrupted { state = .stopped }
                else if e.sourceToolAssistantUUID != nil || blocks.contains(where:{$0.type == "tool_result"}) {
                    kind = "reasoning"
                } else { start = at; promptAt=at; kind = "reasoning" }
            case "assistant":
                let reason = e.message?.stop_reason ?? ""
                if e.isApiErrorMessage == true || ["max_tokens","refusal","error","context_window_exceeded"].contains(reason) {
                    state = .stopped
                } else if !cowork && ["end_turn","stop_sequence"].contains(reason) {
                    state = .done
                } else if let call = blocks.last(where:{$0.type == "tool_use" || $0.type == "server_tool_use"}) {
                    switch call.name {
                    case "Bash","PowerShell": kind = "commandExecution"
                    case "Read","Grep","Glob","LS": kind = "fileRead"
                    case "Write","Edit","NotebookEdit","MultiEdit": kind = "fileChange"
                    case "WebSearch","WebFetch","web_search": kind = "webSearch"
                    case "AskUserQuestion","ExitPlanMode": kind = "input"
                    case "Agent","Task": kind = "collabAgentToolCall"
                    default: kind = "mcpToolCall"
                    }
                } else { kind = blocks.contains(where:{$0.type=="thinking"}) ? "reasoning" : "agentMessage" }
            case "result":
                state = e.subtype == "success" && e.is_error != true ? .done : .stopped
                if let ms=e.duration_ms, ms>0 && ms<=at && (start == 0 || at-ms<start) { start = at-ms }
            case "system":
                if ["interrupt","interrupted","cancelled","aborted","error"].contains(e.subtype ?? "") { state = .stopped }
                else if e.subtype == "init" && phase != .running { start = at }
                else { return }
            default: return
            }
            if start == 0 { start = at }
            phase = state; time = at; activity = kind
            completion = state == .done ? (e.uuid.flatMap { UUID(uuidString:$0)?.uuidString } ?? String(at)) : ""
        }
    }

    private struct Stamp:Equatable { let changed:Date; let size:Int; let inode:UInt64 }
    private struct Cursor { let stamp:Stamp; let offset:Int; let trace:Trace }
    private var metas = [URL:(Stamp,Session)](), tails = [URL:Cursor]()
    private var touched = Set<URL>()
    private func stamp(_ url:URL) -> Stamp? {
        guard let attrs=try? fs.attributesOfItem(atPath:url.path),
              attrs[.type] as? FileAttributeType == .typeRegular, let s=attrs[.size] as? NSNumber,
              let d=attrs[.modificationDate] as? Date, let inode=attrs[.systemFileNumber] as? NSNumber else {return nil}
        return Stamp(changed:d,size:s.intValue,inode:inode.uint64Value)
    }
    private func entries(_ url:URL, dirs:Bool) throws -> [URL] {
        guard fs.fileExists(atPath:url.path) else {return []}
        if (try? url.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == true {return []}
        let keys:Set<URLResourceKey> = [.isDirectoryKey,.isSymbolicLinkKey]
        return try fs.contentsOfDirectory(at:url,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles]).filter {
            guard let props=try? $0.resourceValues(forKeys:keys) else {return false}
            return props.isDirectory == dirs && props.isSymbolicLink != true
        }
    }
    private func session(_ url:URL) -> Session? {
        guard let s = stamp(url), s.size <= 8*1024*1024 else {return nil}
        touched.insert(url)
        if let (prev,m)=metas[url],prev == s { return m }
        guard let data=try? Data(contentsOf:url),let m=try? decoder.decode(Session.self,from:data) else {
            // An editor may be in the middle of replacing the JSON file.
            return metas[url]?.1
        }
        metas[url]=(s,m)
        return m
    }
    private func events(_ url:URL, stamp s:Stamp, cowork:Bool) -> Trace {
        touched.insert(url)
        let prev=tails[url]
        if let prev,prev.stamp==s { return prev.trace }
        guard let file=try? FileHandle(forReadingFrom:url) else {return Trace()}
        defer {try? file.close()}
        // Read a bounded tail only when the file has changed. Do not retain
        // message strings, tool arguments, file paths in tool calls, or outputs.
        let window = 1024*1024
        var offset = max(0,s.size-window)
        var discardPartial = offset>0
        var t = Trace()
        // Continue on a newline boundary. A partial final line is read again
        // next time. Replacements and truncated logs start a new cursor.
        if let prev, prev.stamp.inode==s.inode && s.size>prev.stamp.size {
            t=prev.trace
            if prev.offset>=offset {
                offset=prev.offset
                discardPartial=false
            }
        }
        var next=offset
        do {
            try file.seek(toOffset:UInt64(offset))
            guard let data=try file.read(upToCount:min(window,s.size-offset)) else {return t}
            if let last=data.lastIndex(of:10) {next=offset+last+1}
            let lines=data.split(separator:10,omittingEmptySubsequences:false)
            for line in lines.dropFirst(discardPartial ? 1 : 0) where !line.isEmpty {
                guard let e=try? decoder.decode(Event.self,from:Data(line)),
                      let ts=e._audit_timestamp ?? e.timestamp,
                      let date=iso.date(from:ts) ?? plain.date(from:ts) else {continue}
                let interrupted = e.type=="user" && e.sourceToolAssistantUUID==nil &&
                    line.range(of:Data("[Request interrupted by user".utf8)) != nil &&
                    e.message?.content?.contains(where:{$0.type=="tool_result"}) != true
                t.advance(e,Int64((date.timeIntervalSince1970*1000).rounded()),cowork:cowork,interrupted:interrupted)
            }
        } catch {return prev?.trace ?? t}
        tails[url]=Cursor(stamp:s,offset:next,trace:t)
        return t
    }

    private func row(_ session:Session, id:String, source:TaskSource, trace t:Trace,
                     now:Int64, retention:Retention) -> TaskRow? {
        let user=max(session.latestUserFrameAt ?? 0,t.promptAt), edge=session.lastTurnEdgeAt ?? 0
        let end=session.completedAt ?? 0
        let last=max(t.time,user)
        let activity=max(last,session.lastActivityAt ?? 0)
        var phase=t.phase, when=t.time, kind=t.activity
        // lastTurnEdgeAt is set on both start and stop. It alone must
        // never trigger a completion notification.
        if user>t.time && (edge<=user || session.isRunning==true) {
            phase = .running; when=user; kind="reasoning"
        } else if user>t.time && phase == .done { return nil }
        if session.isRunning == true && activity > 0 {
            phase = .running; when=max(when,activity)
        } else if end>0 && end>=last && phase != .stopped {
            phase = .done; when=end
        }
        if session.isRunning != true {
            if max(session.errorAt ?? 0,session.interruptedByQuitAt ?? 0)>=max(1,when) {return nil}
            if session.lastTurnCutShort == true && edge>=user && when<=edge+1000 {return nil}
            if session.interruptedAwaitingPerson == true && edge>=user {return nil}
            if session.isRunning == false && phase == .running {return nil}
        }
        guard phase == .running || phase == .done,when>0,when/1000<=now else {return nil}
        let done=phase == .done
        let horizon:Int64=session.isRunning==true ? 36*3600 : 1800
        guard done ? when/1000>now-retention.seconds : when/1000>now-horizon else {return nil}
        let initial=source == .cowork && t.start>0 ? t.start :
            (user>0 && user<=when ? user : (t.start>0 ? t.start : (session.createdAt ?? when)))
        let start=min(when,max(1,initial))
        let title=(session.title ?? "").prefix(180).split(whereSeparator:\.isWhitespace).joined(separator:" ")
        return TaskRow(id:id,name:title,started:start/1000,event:kind,eventTime:when/1000,
                       finishedAt:done ? when/1000 : nil,turnID:done ? (t.completion.isEmpty ? String(when) : t.completion) : "",
                       source:source)
    }
    func read(now:Int64=Int64(Date().timeIntervalSince1970),retention:Retention = .five) throws -> [TaskRow] {
        touched.removeAll(keepingCapacity:true)
        defer { metas=metas.filter{touched.contains($0.key)}; tails=tails.filter{touched.contains($0.key)} }
        let roots:[(TaskSource,String)]=[(.code,"claude-code-sessions"),(.cowork,"local-agent-mode-sessions")]
        var retained=[String:TaskRow]()
        var found=false
        var files=[String:URL]()
        let cutoff=now-1800
        for (source,subdir) in roots {
            let root=app.appendingPathComponent(subdir)
            guard fs.fileExists(atPath:root.path) else {continue}
            found=true
            if source == .code {
                for project in try entries(projects,dirs:true) {
                    for log in try entries(project,dirs:false) where log.pathExtension == "jsonl" {
                        let key=log.deletingPathExtension().lastPathComponent.lowercased()
                        guard UUID(uuidString:key) != nil else {continue}
                        if let old=files[key],let prev=stamp(old),let latest=stamp(log),latest.changed<=prev.changed {continue}
                        files[key]=log
                    }
                }
            }
            for account in try entries(root,dirs:true) {
                for org in try entries(account,dirs:true) {
                    for path in try entries(org,dirs:false) where path.pathExtension=="json" && path.lastPathComponent.hasPrefix("local_") {
                        let label=path.deletingPathExtension().lastPathComponent
                        guard let uuid=UUID(uuidString:String(label.dropFirst(6))),
                              let m=session(path), m.isArchived != true,
                              m.sessionId==nil || m.sessionId==label else {continue}
                        let log:URL?
                        if source == .code {
                            log=m.cliSessionId.flatMap{files[$0.lowercased()]}
                        } else {
                            let folder=path.deletingPathExtension()
                            if (try? folder.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink)==true {continue}
                            log=folder.appendingPathComponent("audit.jsonl")
                        }
                        let s=log.flatMap{stamp($0)}
                        let fresh=(s?.changed.timeIntervalSince1970 ?? 0)>=Double(cutoff)
                        if !fresh && m.isRunning != true &&
                           max(m.latestUserFrameAt ?? 0,m.lastActivityAt ?? 0,m.completedAt ?? 0,m.createdAt ?? 0)/1000<cutoff {continue}
                        var t=Trace()
                        if let log,let s {t=events(log,stamp:s,cowork:source == .cowork)}
                        guard let task=row(m,id:uuid.uuidString.lowercased(),source:source,trace:t,now:now,retention:retention) else { continue }
                        if let old=retained[task.key],old.eventTime>task.eventTime { continue }
                        retained[task.key]=task
                    }
                }
            }
        }
        guard found else { throw StoreError.missing }
        return Array(retained.values)
    }
}

// Called on the overlay's background queue. An unavailable provider
// cannot clear or delay the other provider's history on later reads.
struct FeedSnapshot {
    var rows:[TaskRow] = []
    var codexIssue:String?
    var claudeIssue:String?
    var issue:String? {
        if !rows.isEmpty {return nil}
        if codexIssue != nil && claudeIssue != nil {return "同步重试中"}
        if codexIssue != nil {return "Codex 不可用"}
        if claudeIssue != nil {return "Claude 不可用"}
        return nil
    }
}
final class TaskFeed {
    private struct Slot {
        var rows=[TaskRow]()
        var failures=0
        var issue:String?
        mutating func update(_ load:()throws->[TaskRow]){
            do { rows=try load(); failures=0; issue=nil }
            catch {
                failures+=1
                if failures>=2 {issue=(error as? StoreError)?.description ?? "本地记录不可读"}
                if failures>=5 {rows=[]}
            }
        }
    }
    private let codex:TaskStore, claude:ClaudeStore
    private var a=Slot(),b=Slot()
    init(codex:TaskStore=TaskStore(),claude:ClaudeStore=ClaudeStore()){
        self.codex=codex; self.claude=claude
    }
    func read(filter:SourceFilter,retention:Retention,now:Int64=Int64(Date().timeIntervalSince1970)) -> FeedSnapshot {
        let codex=self.codex,claude=self.claude
        if filter != .claude {a.update{try codex.read(now:now,retention:retention)}} else {a=Slot()}
        if filter != .codex {b.update{try claude.read(now:now,retention:retention)}} else {b=Slot()}
        let rows=(a.rows+b.rows).filter{!$0.finished || $0.secondsRemaining(now,retention:retention)>0}.sorted {
            if $0.finished != $1.finished {return !$0.finished}
            if $0.finishedAt != $1.finishedAt {return ($0.finishedAt ?? 0)>($1.finishedAt ?? 0)}
            if $0.started != $1.started {return $0.started<$1.started}
            return $0.key<$1.key
        }
        return FeedSnapshot(rows:rows,codexIssue:a.issue,claudeIssue:b.issue)
    }
}
