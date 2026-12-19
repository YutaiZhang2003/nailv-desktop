import Foundation
import SQLite3

let file = URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent("test db #"+UUID().uuidString)
try FileManager.default.createDirectory(at:file,withIntermediateDirectories:true)
defer { try? FileManager.default.removeItem(at:file) }
let store = TaskStore(home:file)
let now:Int64 = Int64(Date().timeIntervalSince1970)
do { _ = try store.read(now:now); fatalError("missing db") } catch StoreError.missing {}
assert(try! FileManager.default.contentsOfDirectory(atPath:file.path).isEmpty)
let stateURL = file.appendingPathComponent("state_5.sqlite")
let historyURL = file.appendingPathComponent("thread_history_1.sqlite")
var db:OpaquePointer?
precondition(sqlite3_open(stateURL.path,&db)==SQLITE_OK)
defer { sqlite3_close_v2(db) }
func run(_ sql:String) {
    var msg:UnsafeMutablePointer<CChar>?
    guard sqlite3_exec(db,sql,nil,nil,&msg)==SQLITE_OK else { fatalError(String(cString:msg!)) }
}
run("""
CREATE TABLE threads (id TEXT,rollout_path TEXT,name TEXT,updated_at_ms INTEGER,source TEXT,thread_source TEXT,archived INT,attached_thread_parent_id TEXT);
ATTACH DATABASE '\(historyURL.path)' AS h;
CREATE TABLE h.thread_turns (thread_id TEXT,turn_id TEXT,rollout_ordinal INT,status TEXT,started_at INT,completed_at INT);
CREATE TABLE h.thread_items (thread_id TEXT,turn_id TEXT,rollout_ordinal INT,item_type TEXT,created_at_ms INT);
""")
func uid(_ n:Int) -> String { String(format:"01234567-89ab-7def-8123-%012d",n) }
for i in 1...12 {
    let path = i == 1 ? uid(1001) : uid(i)
    let status = [2:"completed",3:"interrupted",4:"failed"][i] ?? "inProgress"
    let kind = [5:"subagent",6:"guardian_review"][i] ?? "user"
    let parent = i == 7 ? "'parent'" : "NULL"
    let archived = i == 8 ? 1 : 0
    let updated = (now - (i==9 ? 160000:10))*1000
    let name = i == 12 ? "NULL" : "'主标题   示例'"
    let start = i == 10 ? "NULL" : "\(now-1000+Int64(i))"
    run("""
    INSERT INTO threads VALUES ('\(uid(i))','/ignored/2026-12-17_\(path).jsonl',\(name),\(updated),'vscode','\(kind)',\(archived),\(parent));
    INSERT INTO h.thread_turns VALUES ('\(path)','a',1,'inProgress',\(now-3000),NULL);
    INSERT INTO h.thread_turns VALUES ('\(path)','b',2,'\(status)',\(start),NULL);
    INSERT INTO h.thread_items VALUES ('\(path)','b',55,'userMessage',\(now*1000-3000));
    INSERT INTO h.thread_items VALUES ('\(path)','b',60,'reasoning',\(now*1000));
    """)
}
run("UPDATE h.thread_turns SET completed_at=\(now) WHERE thread_id='\(uid(11))' AND turn_id='b'")
let before = try [stateURL,historyURL].map{ try Data(contentsOf:$0) }
let rows = try store.read(now:now)
assert(rows.map(\.id) == [uid(1),uid(12)])
assert(rows[0].url?.absoluteString == "codex://threads/"+uid(1))
assert(rows[0].name == "主标题 示例" && rows[1].name.isEmpty)
assert(rows[0].event == "reasoning")
let after = try [stateURL,historyURL].map{ try Data(contentsOf:$0) }
assert(before == after)
print("PASS   read-only, resumed, completed, stopped, failed, attached, archived, stale, missing, unnamed, malformed")
run("UPDATE h.thread_turns SET status='completed' WHERE thread_id='\(uid(1001))' AND turn_id='b'")
assert(try! store.read(now:now).map(\.id) == [uid(12)])
run("UPDATE h.thread_turns SET status='interrupted' WHERE thread_id='\(uid(12))' AND turn_id='b'")
assert(try! store.read(now:now).isEmpty)
run("INSERT INTO h.thread_turns VALUES ('\(uid(1001))','c',3,'inProgress',\(now),NULL)")
assert(try! store.read(now:now).map(\.id) == [uid(1)])
print("PASS   running → completed → idle → new turn")
let logical = uid(1), physical = uid(1001)
run("""
UPDATE h.thread_turns SET started_at=\(now-215), status='completed', completed_at=\(now-1)
WHERE thread_id='\(physical)' AND turn_id='c';
UPDATE h.thread_turns SET completed_at=\(now-1) WHERE status IN ('interrupted','failed');
UPDATE h.thread_turns SET completed_at=\(now-300) WHERE thread_id='\(uid(2))' AND turn_id='b';
""")
let completed = try TaskStore(home:file).read(now:now)
assert(completed.count==1 && completed[0].id==logical)
assert(completed[0].finished && completed[0].activity(now).label=="已完成")
assert(completed[0].finishedAgo(now)=="刚刚" && completed[0].finishedAgo(now+59)=="1 分钟前")
assert(completed[0].url==rows[0].url && completed[0].elapsed(now+200)=="03:34")
assert(try! store.read(now:now,retention:.off).isEmpty)
assert(try! store.read(now:now+298)==completed)
assert(try! store.read(now:now+299).isEmpty)
assert(try! store.read(now:now,retention:.fifteen).map(\.id)==[logical,uid(2)])
for setting in Retention.allCases where setting != .off {
    assert(try! store.read(now:now+setting.seconds-2,retention:setting).first?.id==logical)
    assert(try! store.read(now:now+setting.seconds-1,retention:setting).isEmpty)
}
print("PASS   actual completion, frozen elapsed time, click URL, restart, all retention boundaries")
run("""
INSERT INTO h.thread_turns VALUES ('\(physical)','d',4,'inProgress',\(now),NULL);
UPDATE h.thread_turns SET status='completed', completed_at=\(now) WHERE thread_id='\(uid(12))' AND turn_id='b';
""")
let mixed = try store.read(now:now,retention:.thirty)
assert(mixed.map(\.id)==[logical,uid(12),uid(2)] && mixed.map(\.finished)==[false,true,true])
assert(try! store.read(now:now,retention:.off).map(\.id)==[logical])
run("UPDATE h.thread_turns SET status='interrupted',completed_at=\(now) WHERE thread_id='\(physical)' AND turn_id='d'")
assert(try! store.read(now:now).map(\.id)==[uid(12)])
print("PASS   newest first, single row on follow-up, interruption, no resurrection of old results")

final class TestPrefs: UserDefaults {
    var saved = [String:Any]()
    override func dictionary(forKey key:String) -> [String:Any]? { saved[key] as? [String:Any] }
    override func set(_ value:Any?, forKey key:String) { saved[key] = value }
    override func removeObject(forKey key:String) { saved.removeValue(forKey:key) }
}
let memory = TestPrefs()
let receipts = OpenedPins(prefs:memory)
let row = completed[0]
assert(row.turnID=="c")
receipts.mark(row)
assert(!String(describing:memory.saved).contains(logical) && !String(describing:memory.saved).contains(row.name))
let restored = OpenedPins(prefs:memory)
assert(restored.contains(row.completionID!))
var next = row
next.turnID = "other-turn"
assert(!restored.contains(next.completionID!))
restored.prune(now+1700)
assert(restored.contains(row.completionID!))
restored.prune(now+1800)
assert(!restored.contains(row.completionID!) && memory.saved.isEmpty)
print("PASS   per-turn identity, local fingerprint, restart, retention change and cleanup")

// The following fixtures are local to the temporary test folder. UUIDs are
// deliberately shared across products to exercise identity and click routing.
let desktop=file.appendingPathComponent("Claude"),projects=file.appendingPathComponent("projects")
let codeFolder=desktop.appendingPathComponent("claude-code-sessions/user/org")
let coworkFolder=desktop.appendingPathComponent("local-agent-mode-sessions/user/org")
let logFolder=projects.appendingPathComponent("example")
let codeID=uid(98),cliID=uid(900),coworkID=uid(12)
let meta=codeFolder.appendingPathComponent("local_"+codeID+".json")
let cowMeta=coworkFolder.appendingPathComponent("local_"+coworkID+".json")
let trace=logFolder.appendingPathComponent(cliID+".jsonl")
let audit=coworkFolder.appendingPathComponent("local_"+coworkID+"/audit.jsonl")
for folder in [codeFolder,logFolder,audit.deletingLastPathComponent()] {
    try FileManager.default.createDirectory(at:folder,withIntermediateDirectories:true)
}
func json(_ obj:[String:Any])->Data {try! JSONSerialization.data(withJSONObject:obj)}
func save(_ obj:[String:Any],_ url:URL){try! json(obj).write(to:url,options:.atomic)}
let time=ISO8601DateFormatter()
func log(_ url:URL,_ type:String,_ delta:Int64, _ fields:[String:Any]=[:]) {
    var event=fields
    event["type"]=type
    event["uuid"]=UUID().uuidString
    event[url==audit ? "_audit_timestamp":"timestamp"]=time.string(from:Date(timeIntervalSince1970:Double(now+delta)))
    if !FileManager.default.fileExists(atPath:url.path){try! Data().write(to:url)}
    let fh=try! FileHandle(forWritingTo:url)
    try! fh.seekToEnd();try! fh.write(contentsOf:json(event)+Data([10]));try! fh.close()
}
let claude=ClaudeStore(desktop:desktop)
let feed=TaskFeed(codex:store,claude:claude)
func read(_ filter:SourceFilter = .both,_ keep:Retention = .five,at seconds:Int64=0)->[TaskRow]{
    feed.read(filter:filter,retention:keep,now:now+seconds).rows
}
// The presence of local Code work, standalone CLI traces, cloud sessions
// or ordinary conversations must never add a task.
save(["sessionId":"local_"+codeID,"cliSessionId":cliID,"title":"Code","isRunning":true,"lastActivityAt":now*1000],meta)
log(trace,"user",-96)
log(trace,"assistant",-55,["message":["stop_reason":"tool_use","content":[["type":"tool_use","name":"Bash"]]]])
for name in ["cse_examplecloudsession","chat_"+uid(5),"local_invalid","local_"+uid(4)] {
    save(["sessionId":"local_"+uid(8),"isRunning":true,"lastActivityAt":now*1000],coworkFolder.appendingPathComponent(name+".json"))
}
assert(read(.claude).isEmpty && read().map(\.source)==[.codex])
for origin in ["{\"custom\":\"chatgpt\"}","{\"custom\":\"atlas\"}","other"] {
    run("UPDATE threads SET source='\(origin)' WHERE id='\(coworkID)'")
    assert(read().isEmpty)
}
run("UPDATE threads SET source='cli' WHERE id='\(coworkID)'")
assert(read(.codex).map(\.source)==[.codex])
assert(SourceFilter(rawValue:2) == .claude)
print("PASS   only local Codex and Cowork, ignore Code, standalone logs, chats, cloud and malformed records")
var cm:[String:Any]=["sessionId":"local_"+coworkID,"title":"  日程整理\n 测试  ","createdAt":(now-600)*1000]
save(cm,cowMeta)
log(audit,"user",-49,["message":["content":"example"]])
log(audit,"assistant",-41,["message":["content":[["type":"tool_use","name":"AskUserQuestion"]]]])
let both=read()
assert(both.map(\.source)==[.cowork,.codex])
assert(both[0].id==both[1].id && both[0].key != both[1].key)
assert(both[0].name=="日程整理 测试" && both[0].activity(now).label=="等待回复")
assert(both[0].url?.absoluteString=="claude://claude.ai/cowork/local_"+coworkID)
assert(TaskSource.cowork.url("../wrong")==nil && TaskSource.cowork.url(codeID+"?x=1")==nil)
assert(read(.codex).map(\.source)==[.codex])
assert(read(.claude).map(\.source)==[.cowork])
log(audit,"assistant",-31,["message":["stop_reason":"end_turn"]])
log(audit,"result",-30,["isSidechain":true,"subtype":"success"])
assert(read(.claude).allSatisfy{!$0.finished})
log(audit,"result",-23,["subtype":"success","is_error":false,"duration_ms":26000])
let done=read()
assert(done.map(\.source)==[.codex,.cowork] && done.allSatisfy(\.finished))
assert(done[1].finishedAt==now-23 && done[1].started==now-49 && done[1].elapsed(now)=="00:26")
assert(read(.claude,.off).isEmpty && read(.claude,.one,at:48).isEmpty)
let completedPin=done[1].completionID!
receipts.mark(done[1])
assert(receipts.contains(completedPin) && !receipts.contains(done[0].completionID!))
let savedData=try Data(contentsOf:audit)
assert(read(.claude).count==1 && (try! Data(contentsOf:audit))==savedData)
print("PASS   Cowork timing, sort, filters, routing, deduplication, retention, read-only")
log(audit,"user",-8)
log(audit,"assistant",-7,["message":["content":[["type":"tool_use","name":"Bash"]]]])
assert(read(.claude).first?.event=="commandExecution" && !read(.claude)[0].finished)
log(audit,"result",-5,["subtype":"success"])
assert(read(.claude)[0].completionID != completedPin && read(.claude)[0].finished)
log(audit,"result",-4,["subtype":"success","is_error":true])
assert(read(.claude).isEmpty)
log(audit,"user",-3)
cm["lastTurnCutShort"]=true
cm["lastTurnEdgeAt"]=(now-3)*1000
save(cm,cowMeta)
assert(read(.claude).isEmpty)
cm["lastTurnCutShort"]=false
save(cm,cowMeta)
log(audit,"user",-2,["message":["content":"[Request interrupted by user]"]])
assert(read(.claude).isEmpty)
log(audit,"user",-1)
assert(read(.claude).count==1 && read(.claude,.five,at:1801).isEmpty)
cm["isArchived"]=true;save(cm,cowMeta)
assert(read(.claude).isEmpty)
cm["isArchived"]=false;save(cm,cowMeta)
let partial=TaskFeed(codex:store,claude:ClaudeStore(desktop:file.appendingPathComponent("missing")))
for _ in 0..<6 {assert(partial.read(filter:.both,retention:.five,now:now).rows.map(\.source)==[.codex])}
log(audit,"user",-1)
let noCodex=TaskFeed(codex:TaskStore(home:desktop),claude:claude)
for _ in 0..<6 {assert(noCodex.read(filter:.both,retention:.five,now:now).rows.map(\.source)==[.cowork])}
print("PASS   resume, incomplete turns, interruption, failure, inactive expiry, archive, unavailable providers")
// A missing or unreadable local Cowork store is not a Claude outage.
// Keep the diagnostic in the source menu while the board follows tasks.
do {
    let local=file.appendingPathComponent("temporary-cowork")
    let sessions=local.appendingPathComponent("local-agent-mode-sessions")
    let isolated=TaskFeed(codex:store,claude:ClaudeStore(desktop:local))
    let later=now+3601
    func sample(_ filter:SourceFilter = .claude) -> FeedSnapshot {
        isolated.read(filter:filter,retention:.five,now:later)
    }
    let first=sample()
    assert(first.rows.isEmpty && first.issue==nil && first.localCoworkIssue==nil)
    for mode in [SourceFilter.claude,.both] {
        for _ in 0..<6 {
            let absent=sample(mode)
            assert(absent.rows.isEmpty && absent.issue==nil)
            assert(absent.localCoworkIssue==StoreError.missing.description)
        }
    }
    let issueOnDisk=sample()
    let row=TaskRow(id:uid(705),name:"test",started:later,event:"reasoning",eventTime:later,source:.chat)
    var pinned=row
    pinned.finishedAt=later+3
    for item in [row,pinned] {
        let merged=issueOnDisk.withWindows([item],now:later+4,retention:.five)
        assert(merged.rows==[item] && merged.issue==nil)
        assert(merged.localCoworkIssue==issueOnDisk.localCoworkIssue)
    }
    assert(issueOnDisk.withWindows([pinned],now:later+305,retention:.five).issue==nil)
    assert(sample(.codex).localCoworkIssue==nil)
    try FileManager.default.createDirectory(at:local,withIntermediateDirectories:true)
    // A regular file in place of the folder deterministically fails enumeration.
    try Data().write(to:sessions)
    _=sample()
    let unreadable=sample()
    assert(unreadable.localCoworkIssue==StoreError.access.description && unreadable.issue==nil)
    try FileManager.default.removeItem(at:sessions)
    try FileManager.default.createDirectory(at:sessions,withIntermediateDirectories:true)
    let recovered=sample()
    assert(recovered.rows.isEmpty && recovered.localCoworkIssue==nil && recovered.issue==nil)
    assert(FeedSnapshot(codexIssue:StoreError.access.description).issue=="Codex 不可用")
    print("PASS   local Cowork missing, unreadable, recovered, filters, Claude chat active, pinned and expired without a false alert")
}
// A long event, a split write, a replacement and another turn must never
// re-announce the previous pin. No real provider files are touched.
let previous=read(.claude)
assert(previous.count==1 && !previous[0].finished)
let big=String(repeating:"X",count:1024*1024+4096)
log(audit,"assistant",0,["message":["content":[["type":"text","text":big]]]])
assert(read(.claude).first?.started == previous.first?.started)
let partialRecord=json(["type":"result","subtype":"success","is_error":false,
                        "_audit_timestamp":time.string(from:Date(timeIntervalSince1970:Double(now)))])
let handle=try FileHandle(forWritingTo:audit)
try handle.seekToEnd()
try handle.write(contentsOf:partialRecord.prefix(32))
assert(read(.claude).first?.finished==false)
try handle.write(contentsOf:partialRecord.dropFirst(32)+Data([10]))
try handle.close()
assert(read(.claude).first?.finished==true)
try Data().write(to:audit,options:.atomic)
log(audit,"user",0)
assert(read(.claude).first?.finished==false)
let noArchive=read(.claude)
assert(noArchive.count==1 && noArchive[0].source == .cowork)
print("PASS   over 1 MiB, partial audit record, atomic file replacement, new turn")


do {
    func route(_ path:String)->SessionRoute? { SessionRoute(URL(string:"https://claude.ai/"+path)!) }
    let chat=route("chat/"+codeID+"?source=example")!
    let cloudID="cse_01AbCd1234567890test9999"
    let remote=route("cowork/"+cloudID)!
    let local=route("cowork/local_"+coworkID)!
    assert(route("code/session_AB12345678901234567890")==nil && route("epitaxy/local_"+codeID)==nil)
    assert(chat.source == .chat && chat.source.url(chat.id)?.absoluteString=="claude://claude.ai/chat/"+codeID)
    assert(remote.source == .cowork && remote.source.url(remote.id)?.absoluteString=="claude://claude.ai/cowork/"+cloudID)
    assert(local.id==coworkID && local.source == .cowork)
    let gpt=SessionRoute(gpt:URL(string:"app://-/chatgpt/"+codeID)!)!
    assert(gpt.source == .gpt && gpt.source.isOpenAI && !chat.source.isOpenAI)
    assert(gpt.source.url(gpt.id)?.absoluteString=="https://chatgpt.com/c/"+codeID)
    assert(SessionRoute(gpt:URL(string:"https://chatgpt.com/c/"+codeID)!)==gpt)
    assert(SessionRoute(gpt:URL(string:"app://-/index.html#/c/"+codeID)!)==gpt)
    assert(SessionRoute(gpt:URL(string:"app://-/local/"+codeID)!)==nil)
    assert(SessionRoute(gpt:URL(string:"https://chatgpt.com.evil.example/c/"+codeID)!)==nil)
    assert(SessionRoute.gptComposer("Ask anything…") && SessionRoute.gptComposer("询问任何问题"))
    assert(!SessionRoute.gptComposer("Ask Codex") && !SessionRoute.mayBeChatShell(URL(string:"app://-/threads/"+codeID)!))
    assert(SessionWindowSample.status("Stop streaming",button:true) == .running)
    assert(SessionWindowSample.status("停止生成 (Esc)",button:true) == .running)
    for part in ["new","chat/not-real","cowork/session_01","chat/"+codeID+"/foo","chat/"+cloudID,"project/"+codeID,"cowork/"+cloudID+"%2Ffoo","cowork/local_"+cloudID] {
        assert(route(part)==nil)
    }
    assert(SessionRoute(URL(string:"https://claude.ai.example.org/chat/"+codeID)!)==nil)
    assert(SessionRoute(URL(string:"https://x@claude.ai/chat/"+codeID)!)==nil)
    assert(TaskSource.cowork.url(cloudID+"?x=1")==nil && TaskSource.codex.url(cloudID)==nil)
    assert(SessionWindowSample.status("停止响应",button:true) == .running)
    assert(SessionWindowSample.status("Stop response",button:true) == .running)
    assert(SessionWindowSample.status("Claude 已完成回复。",button:false) == .complete)
    assert(SessionWindowSample.status("Claude has finished responding.",button:false) == .complete)
    assert(SessionWindowSample.status("停止响应",button:false) == .unknown)
    func sample(_ route:SessionRoute,_ phase:SessionWindowSample.Phase)->SessionWindowSample {
        SessionWindowSample(route:route,title:" 测试窗口  — Claude",phase:phase)
    }
    var tracker=SessionWindowTracker()
    func run(_ t:Double,_ states:[SessionWindowSample],_ keep:Retention = .five)->[TaskRow] {
        tracker.ingest(states,now:Double(now)+t,retention:keep)
    }
    assert(run(0,[sample(chat,.complete),sample(remote,.ready)]).isEmpty)
    let active=run(1,[sample(chat,.running),sample(remote,.running),sample(local,.running)])
    assert(active.count==3 && active.allSatisfy{!$0.finished && $0.name=="测试窗口"})
    let diskRows=FeedSnapshot(rows:both).withWindows(active,now:now+1,retention:.five).rows
    assert(diskRows.count==4 && diskRows.first{$0.source == .cowork && $0.id==coworkID}?.event=="input")
    assert(run(2,[sample(chat,.ready),sample(remote,.waiting)]).first{$0.source == .chat}?.finished==false)
    assert(run(2.5,[sample(chat,.running)]).count==3)
    let over=run(3,[sample(chat,.complete),sample(remote,.cancelled)])
    assert(over.count==2 && over.last?.source == .chat && over.last?.finished==true)
    assert(run(4,[sample(chat,.complete),sample(local,.ready)]).last?.completionID==over.last?.completionID)
    assert(run(5.5,[sample(local,.ready)]).allSatisfy(\.finished))
    assert(run(6,[sample(chat,.running)]).first?.started == now+6)
    assert(run(7,[sample(chat,.complete)]).first?.completionID != over.last?.completionID)
    assert(run(8,[]).count==2)
    assert(run(308,[]).isEmpty)
    assert(run(309,[sample(chat,.running)]).count==1)
    assert(run(310,[sample(chat,.complete)],.off).isEmpty)
    assert(run(311,[sample(chat,.running)]).count==1 && run(406,[]).isEmpty)
    print("PASS   Claude chat + Cowork without Code, links, focus, cancellation, debounce, history, merge, expiry and new turns")
    let pair=run(407,[sample(gpt,.running),sample(chat,.running)])
    assert(pair.count==2 && pair[0].key != pair[1].key)
    assert(run(408,[sample(gpt,.complete)]).last?.source == .gpt)
    assert(run(409,[sample(chat,.complete)]).allSatisfy(\.finished))
    let codex=TaskRow(id:codeID,name:"本地任务",started:now-2,event:"",eventTime:now)
    let merged=FeedSnapshot(rows:[codex]).withWindows(pair,now:now+407,retention:.five)
    assert(merged.rows.map(\.source) == [.codex,.chat])
    print("PASS   ordinary ChatGPT + Claude conversation, source grouping and Codex deduplication")
}
