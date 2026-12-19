import Foundation
import SQLite3
import CryptoKit

enum TaskSource: String {
    case codex = "Codex"
    case gpt = "ChatGPT"
    case cowork = "Claude Cowork"
    case chat = "Claude"
    var isOpenAI:Bool { self == .codex || self == .gpt }
    var bundleID:String { isOpenAI ? "com.openai.codex" : "com.anthropic.claudefordesktop" }
    var appName:String { isOpenAI ? "ChatGPT" : "Claude" }
    var shortName:String { self == .cowork ? "Cowork" : rawValue }
    func url(_ id:String) -> URL? {
        if self == .cowork && Self.cloudID(id) {
            return URL(string:"claude://claude.ai/cowork/" + id)
        }
        guard let uuid = UUID(uuidString:id), uuid.uuidString.lowercased() == id.lowercased() else { return nil }
        let key = uuid.uuidString.lowercased()
        // Use a validated local session ID. The UUID of the underlying
        // Claude Code transcript is different from the desktop route.
        switch self {
        case .codex: return URL(string:"codex://threads/" + key)
        case .gpt: return URL(string:"https://chatgpt.com/c/" + key)
        case .cowork: return URL(string:"claude://claude.ai/cowork/local_" + key)
        case .chat: return URL(string:"claude://claude.ai/chat/" + key)
        }
    }
    static func cloudID(_ id:String) -> Bool {
        guard id.hasPrefix("cse_") || id.hasPrefix("session_") else { return false }
        let suffix = id.drop(while:{$0 != "_"}).dropFirst()
        return (12...80).contains(suffix.count) && suffix.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}
enum SourceFilter:Int, CaseIterable {
    case both, codex, claude
    var label:String {
        switch self {
        case .both: return "Codex、ChatGPT、Claude 与 Cowork"
        case .codex: return "仅 Codex 和 ChatGPT"
        case .claude: return "仅 Claude 与 Cowork"
        }
    }
}

enum Retention: Int, CaseIterable {
    case off = 0, one = 1, five = 5, fifteen = 15, thirty = 30
    var seconds: Int64 { Int64(rawValue) * 60 }
    var title: String { self == .off ? "立即移除" : "\(rawValue) 分钟" }
}

struct TaskRow: Equatable {
    let id: String
    let name: String
    let started: Int64
    let event: String
    let eventTime: Int64
    var finishedAt: Int64? = nil
    var turnID: String = ""
    var source:TaskSource = .codex
    var key:String { source == .codex ? id : source.rawValue + "/" + id }
    var finished: Bool { finishedAt != nil }

    // A conversation may complete again, even during an earlier card's fade.
    var completionID: String? {
        guard let finishedAt else { return nil }
        let turn = turnID.isEmpty ? "\(started)/\(finishedAt)" : turnID
        return key + "/" + turn
    }

    var url:URL? { source.url(id) }

    func elapsed(_ now: Int64) -> String {
        Self.clock(max(0,(finishedAt ?? now)-started))
    }

    static func clock(_ t:Int64) -> String {
        let h = t/3600, m = (t/60)%60, s = t%60
        return h > 0 ? String(format: "%lld:%02lld:%02lld", h, m, s) :
                       String(format: "%02lld:%02lld", m, s)
    }

    func secondsRemaining(_ now:Int64, retention:Retention) -> Int64 {
        guard let finishedAt else { return 0 }
        return max(0,retention.seconds-max(0,now-finishedAt))
    }

    var anonymous: String { "会话 · " + id.suffix(5).uppercased() }

    func finishedAgo(_ now:Int64) -> String {
        guard let finishedAt else { return "" }
        let minutes = max(0,now-finishedAt)/60
        return minutes == 0 ? "刚刚" : "\(minutes) 分钟前"
    }

    func activity(_ now: Int64) -> (label: String, icon: String, theme: Int) {
        if finished { return ("已完成", "checkmark.circle.fill", 1) }
        if event == "input" { return ("等待回复","questionmark.bubble",2) }
        guard now - eventTime < 40 else { return ("运行中", "waveform", 0) }
        switch event {
        case "reasoning": return ("思考中", "sparkles", 0)
        case "webSearch": return ("网页检索", "globe", 1)
        case "commandExecution": return ("执行命令", "terminal", 2)
        case "fileRead": return ("读取文件","doc.text",1)
        case "fileChange", "applyPatch": return ("编辑文件", "pencil.line", 2)
        case "mcpToolCall", "dynamicToolCall": return ("调用工具", "wrench.and.screwdriver", 1)
        case "agentMessage": return ("回复中", "text.bubble", 0)
        case "imageGeneration": return ("绘图中", "photo", 2)
        case "collabAgentToolCall": return ("协作中", "person.2", 1)
        default: return ("运行中", "waveform", 0)
        }
    }
}

// Keep a short-lived fingerprint, never the title or raw turn id. The longest
// selectable retention, not the current one, bounds the lifetime of a receipt.
final class OpenedPins {
    private let prefs: UserDefaults?
    private let key = "openedPinExpirations"
    private var expirations: [String:Int64]
    init(prefs:UserDefaults? = nil) {
        self.prefs = prefs
        expirations = (prefs?.dictionary(forKey:key) as? [String:NSNumber] ?? [:]).mapValues(\.int64Value)
    }
    private func digest(_ id:String) -> String {
        Data(SHA256.hash(data:Data(id.utf8))).base64EncodedString()
    }
    func contains(_ id:String) -> Bool {
        !expirations.isEmpty && expirations[digest(id)] != nil
    }
    func mark(_ row:TaskRow) {
        guard let id = row.completionID, let finish = row.finishedAt else { return }
        let horizon = Retention.allCases.map(\.seconds).max() ?? 0
        expirations[digest(id)] = finish + horizon
        prefs?.set(expirations,forKey:key)
    }
    func prune(_ now:Int64) {
        guard expirations.values.contains(where:{ $0 <= now }) else { return }
        expirations = expirations.filter { $0.value > now }
        if expirations.isEmpty { prefs?.removeObject(forKey:key) }
        else { prefs?.set(expirations,forKey:key) }
    }
}

enum StoreError: Error, CustomStringConvertible {
    case missing, busy, schema, access
    var description: String {
        switch self {
        case .missing: return "未找到本地记录"
        case .busy: return "同步重试中"
        case .schema: return "记录格式不兼容"
        case .access: return "本地记录不可读"
        }
    }
    init(_ rc: Int32) {
        switch rc {
        case SQLITE_BUSY, SQLITE_LOCKED: self = .busy
        case SQLITE_ERROR, SQLITE_SCHEMA: self = .schema
        default: self = .access
        }
    }
}

struct TaskStore {
    let home: URL
    init(home: URL? = nil) {
        if let home { self.home = home }
        else if let env = ProcessInfo.processInfo.environment["CODEX_HOME"], env.hasPrefix("/") {
            self.home = URL(fileURLWithPath: env, isDirectory: true)
        } else {
            self.home = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex", isDirectory: true)
        }
    }

    // A resumed thread can have a new rollout UUID. Join history on that UUID,
    // but always route clicks to the logical conversation id in state.
    // Check status only AFTER finding the newest turn, never a past open turn.
    static let query = """
    SELECT t.id, substr(trim(t.name),1,180), tt.started_at,
           x.item_type, x.created_at_ms, tt.completed_at, tt.turn_id
      FROM main.threads AS t
      JOIN h.thread_turns AS tt ON tt.rowid = (
        SELECT j.rowid FROM h.thread_turns AS j
        WHERE j.thread_id = CASE WHEN t.rollout_path LIKE '%.jsonl' AND length(t.rollout_path) >= 42
                      THEN substr(t.rollout_path,-42,36) ELSE t.id END
        ORDER BY j.rollout_ordinal DESC LIMIT 1
      )
      LEFT JOIN h.thread_items AS x ON tt.completed_at IS NULL AND x.rowid = (
        SELECT a.rowid FROM h.thread_items AS a
        WHERE a.thread_id=tt.thread_id AND a.turn_id=tt.turn_id
        ORDER BY a.rollout_ordinal DESC LIMIT 1
      )
     WHERE t.archived=0 AND t.attached_thread_parent_id IS NULL
       AND t.source IN ('vscode', 'cli')
       AND coalesce(t.thread_source,'user') NOT IN ('subagent','guardian_review')
       AND t.updated_at_ms >= ?1
       AND tt.started_at>0
       AND ((tt.status='inProgress' AND tt.completed_at IS NULL)
            OR (tt.status='completed' AND tt.completed_at>=tt.started_at
                AND tt.completed_at>?2 AND tt.completed_at<=?3))
     ORDER BY tt.completed_at IS NOT NULL, tt.completed_at DESC, tt.started_at ASC, t.id ASC
    """

    func read(now: Int64 = Int64(Date().timeIntervalSince1970), retention:Retention = .five) throws -> [TaskRow] {
        let state = home.appendingPathComponent("state_5.sqlite")
        let history = home.appendingPathComponent("thread_history_1.sqlite")
        for file in [state, history] {
            guard FileManager.default.fileExists(atPath: file.path) else { throw StoreError.missing }
            guard FileManager.default.isReadableFile(atPath: file.path) else { throw StoreError.access }
        }
        var handle: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_NOMUTEX
        let rc = sqlite3_open_v2(state.path, &handle, flags, nil)
        defer { if let handle { sqlite3_close_v2(handle) } }
        guard rc == SQLITE_OK, let db = handle else { throw StoreError(rc) }
        sqlite3_busy_timeout(db, 170)
        let setting = sqlite3_exec(db, "PRAGMA trusted_schema=OFF; PRAGMA query_only=ON;", nil, nil, nil)
        guard setting == SQLITE_OK else { throw StoreError(setting) }
        func prepare(_ sql: String) throws -> OpaquePointer {
            var s: OpaquePointer?
            let r = sqlite3_prepare_v2(db, sql, -1, &s, nil)
            guard r == SQLITE_OK, let s else { throw StoreError(r) }
            return s
        }
        do {
            let attach = try prepare("ATTACH DATABASE ?1 AS h")
            defer { sqlite3_finalize(attach) }
            let binding = sqlite3_bind_text(attach, 1, history.absoluteString + "?mode=ro", -1,
                                             unsafeBitCast(-1, to: sqlite3_destructor_type.self))
            guard binding == SQLITE_OK else { throw StoreError(binding) }
            let rc = sqlite3_step(attach)
            guard rc == SQLITE_DONE else { throw StoreError(rc) }
        }
        guard sqlite3_db_readonly(db, "main") == 1 && sqlite3_db_readonly(db, "h") == 1 else {
            throw StoreError.access
        }
        let q = try prepare(Self.query)
        defer { sqlite3_finalize(q) }
        // Ignore orphaned inProgress turns after 36 hours with no thread updates.
        sqlite3_bind_int64(q, 1, (now - 36*3600)*1000)
        // A fresh "updated" timestamp also occurs on rename or reopen.
        // Only a real successful completion can start a retention window.
        sqlite3_bind_int64(q, 2, now-retention.seconds)
        sqlite3_bind_int64(q, 3, now)
        var result = [TaskRow]()
        func text(_ i: Int32) -> String {
            guard let p = sqlite3_column_text(q,i) else { return "" }
            return String(cString: p)
        }
        while true {
            let step = sqlite3_step(q)
            if step == SQLITE_DONE { break }
            guard step == SQLITE_ROW else { throw StoreError(step) }
            let id = text(0)
            let name = text(1).split(whereSeparator: \.isWhitespace).joined(separator: " ")
            let finishedAt = sqlite3_column_type(q,5) == SQLITE_NULL ? nil : sqlite3_column_int64(q,5)
            let t = TaskRow(id:id,name:name,started:sqlite3_column_int64(q,2),
                            event:text(3),eventTime:sqlite3_column_int64(q,4)/1000,finishedAt:finishedAt,turnID:text(6))
            if t.url != nil { result.append(t) }
        }
        return result
    }
}
