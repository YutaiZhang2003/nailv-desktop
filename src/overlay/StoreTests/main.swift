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
let codeID=uid(12),cliID=uid(900),coworkID=uid(77)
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
let claude=ClaudeStore(desktop:desktop,projects:projects)
let feed=TaskFeed(codex:store,claude:claude)
func read(_ filter:SourceFilter = .both,_ keep:Retention = .five,at seconds:Int64=0)->[TaskRow]{
    feed.read(filter:filter,retention:keep,now:now+seconds).rows
}
var cm:[String:Any]=["sessionId":"local_"+codeID,"cliSessionId":cliID,"title":"  标题一\n 测试  ","latestUserFrameAt":(now-96)*1000,"lastTurnEdgeAt":(now-96)*1000,"isArchived":false]
save(cm,meta)
save(["sessionId":"local_"+coworkID,"title":"日程整理","createdAt":(now-600)*1000],cowMeta)
log(trace,"user",-96,["message":["content":"not a session title"]])
log(trace,"assistant",-55,["message":["stop_reason":"tool_use","content":[["type":"tool_use","name":"Bash"]]]])
log(audit,"user",-49,["message":["content":"example"]])
log(audit,"assistant",-41,["message":["content":[["type":"tool_use","name":"AskUserQuestion"]]]])
let both=read()
assert(both.map(\.source)==[.code,.cowork,.codex])
assert(both[0].id==both[2].id && both[0].key != both[2].key)
assert(both[0].name=="标题一 测试" && both[0].event=="commandExecution")
assert(both[1].activity(now).label=="等待回复")
assert(both[0].url?.absoluteString=="claude://claude.ai/epitaxy/local_"+codeID)
assert(both[1].url?.absoluteString=="claude://claude.ai/cowork/local_"+coworkID)
assert(TaskSource.code.url("../wrong")==nil && TaskSource.cowork.url(codeID+"?x=1")==nil)
assert(read(.codex).map(\.source)==[.codex])
assert(read(.claude).map(\.source)==[.code,.cowork])
log(trace,"assistant",-25,["isSidechain":true,"message":["stop_reason":"end_turn"]])
log(audit,"assistant",-31,["message":["stop_reason":"end_turn"]])
assert(read(.claude).allSatisfy{!$0.finished})
log(audit,"result",-23,["subtype":"success","is_error":false,"duration_ms":26000])
log(trace,"assistant",-12,["message":["stop_reason":"end_turn"]])
log(trace,"system",-10,["subtype":"stop_hook_summary"])
log(trace,"last-prompt",-2)
let done=read()
assert(done.map(\.source)==[.codex,.code,.cowork] && done.allSatisfy(\.finished))
assert(done[1].finishedAt==now-12 && done[1].started==now-96 && done[2].elapsed(now)=="00:26")
assert(read(.claude,.off).isEmpty && read(.claude,.one,at:48).isEmpty)
let completedPin=done[1].completionID!
receipts.mark(done[1])
assert(receipts.contains(completedPin) && !receipts.contains(done[2].completionID!))
let savedData=try Data(contentsOf:trace)
assert(read(.claude).count==2 && (try! Data(contentsOf:trace))==savedData)
print("PASS   Claude Code and Cowork streams, time, sort, source filters, routing, deduplication, retention, read-only")
log(trace,"user",-8)
cm["latestUserFrameAt"]=(now-8)*1000
save(cm,meta)
assert(read(.claude)[0].source == .code && !read(.claude)[0].finished)
log(trace,"assistant",-5,["message":["stop_reason":"end_turn"]])
assert(read(.claude)[0].completionID != completedPin && read(.claude)[0].finished)
log(audit,"result",-2,["subtype":"success","is_error":true])
assert(read(.claude).map(\.source)==[.code])
cm["lastTurnCutShort"]=true
cm["lastTurnEdgeAt"]=(now-1)*1000
save(cm,meta)
assert(read(.claude).isEmpty)
cm["lastTurnCutShort"]=false
save(cm,meta)
log(trace,"user",-2,["message":["content":"[Request interrupted by user]"]])
assert(read(.claude).isEmpty)
log(trace,"user",-1)
assert(read(.claude).count==1 && read(.claude,.five,at:1801).isEmpty)
cm["isArchived"]=true;save(cm,meta)
assert(read(.claude).isEmpty)
let partial=TaskFeed(codex:store,claude:ClaudeStore(desktop:file.appendingPathComponent("missing"),projects:projects))
for _ in 0..<6 {assert(partial.read(filter:.both,retention:.five,now:now).rows.map(\.source)==[.codex])}
log(audit,"user",-1)
let noCodex=TaskFeed(codex:TaskStore(home:desktop),claude:claude)
for _ in 0..<6 {assert(noCodex.read(filter:.both,retention:.five,now:now).rows.map(\.source)==[.cowork])}
print("PASS   resume, incomplete turns, interruption, failure, inactive expiry, archive, unavailable providers")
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
