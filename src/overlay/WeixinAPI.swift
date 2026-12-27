import Foundation
import Security
import CryptoKit

typealias WXObject = [String:Any]

enum WXError: Error, Equatable {
    case untrusted, malformed, expired, service(Int), transport, vault
    var message: String {
        switch self {
        case .untrusted: return "微信服务地址异常，已停止连接"
        case .malformed: return "微信返回的数据不完整"
        case .expired: return "微信登录已过期，请重新扫码"
        case .service(let code): return "微信暂时未接受请求（\(code)）"
        case .transport: return "微信连接中断"
        case .vault: return "无法访问本机钥匙串"
        }
    }
}

struct WXAccount: Codable {
    let token: String
    let bot: String
    let owner: String
    let host: String
    var cursor: String = ""
    var context: String = ""
    var seen = [String]()
    var lastPush: TimeInterval = 0
    var boundAt: TimeInterval = 0

    init(response: WXObject, now:Date) throws {
        func field(_ name:String) throws -> String {
            guard let value = response[name] as? String, !value.isEmpty,
                  value.utf8.count < 8192, !value.contains(where:{$0.isNewline}) else { throw WXError.malformed }
            return value
        }
        token = try field("bot_token")
        bot = try field("ilink_bot_id")
        owner = try field("ilink_user_id")
        host = try WXAPI.host(from:response["baseurl"] as? String ?? WXAPI.origin)
        boundAt = now.timeIntervalSince1970
    }
    // Never route to arbitrary inbound IDs. Reject group, self, partial, stale
    // or replayed commands before retaining a conversation context.
    mutating func accept(_ m:WXObject, now:Date) -> String? {
        guard m["from_user_id"] as? String == owner,
              (m["group_id"] == nil || (m["group_id"] as? String) == ""),
              (m["message_type"] as? Int) == 1,
              ((m["message_state"] as? Int) ?? 2) == 2,
              ((m["delete_time_ms"] as? NSNumber)?.doubleValue ?? 0) <= 0,
              let ctx = m["context_token"] as? String, !ctx.isEmpty, ctx.utf8.count < 32768,
              let items = m["item_list"] as? [WXObject], items.count == 1,
              let item = items.first, item["type"] as? Int == 1,
              let part = item["text_item"] as? WXObject,
              let text = part["text"] as? String, !text.isEmpty else { return nil }
        if let target = m["to_user_id"] as? String, !target.isEmpty, target != bot { return nil }
        let sent = ((m["create_time_ms"] as? NSNumber)?.doubleValue ?? 0)/1000
        if sent > 0 && (sent < boundAt-30 || abs(sent-now.timeIntervalSince1970)>600) { return nil }
        let id = ["message_id","client_id","seq"].compactMap { key -> String? in
            let x = (m[key] as? NSNumber)?.stringValue ?? m[key] as? String
            return x.flatMap { $0.isEmpty || $0=="0" ? nil : $0 }
        }.first ?? "\(sent)|\(ctx)|\(text)"
        let hash = Data(SHA256.hash(data:Data(id.utf8))).base64EncodedString()
        guard !seen.contains(hash) else { return nil }
        seen = Array((seen + [hash]).suffix(128))
        context = ctx
        // One extra character lets the caller reject oversized messages
        // instead of silently submitting truncated questions to a model.
        return String(text.prefix(2001))
    }
}

// Serialized bot state including the cursor and context lives only in the
// current user's login keychain. UserDefaults stores switches and UI state.
protocol WXStore {
    func read() async throws -> WXAccount?
    func write(_ account:WXAccount) throws
    func delete() throws
}
struct WXKeychain: WXStore {
    let service: String
    init(service:String = "io.github.nailv-desktop.taskbubbles.weixin") { self.service = service }
    private var key: [String:Any] {
        [kSecClass as String:kSecClassGenericPassword, kSecAttrService as String:service,
         kSecAttrAccount as String:"personal-weixin-v1"]
    }
    // System authorization may need the owner's attention after an upgrade.
    // Keep that wait off the main actor so local reminders remain operational.
    func read() async throws -> WXAccount? {
        var q=key
        q[kSecReturnData as String]=true
        q[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?
        let status=SecItemCopyMatching(q as CFDictionary,&result)
        if status==errSecItemNotFound { return nil }
        guard status==errSecSuccess,let data=result as? Data,
              let state=try? JSONDecoder().decode(WXAccount.self,from:data),
              !state.owner.isEmpty, !state.token.isEmpty,
              (try? WXAPI.host(from:state.host)) == state.host else { throw WXError.vault }
        return state
    }
    func write(_ account:WXAccount) throws {
        let data = try JSONEncoder().encode(account)
        let patch=[kSecValueData as String:data]
        var status=SecItemUpdate(key as CFDictionary,patch as CFDictionary)
        if status==errSecItemNotFound {
            var q=key
            q[kSecValueData as String]=data
            q[kSecAttrLabel as String]="花店弹幕机 · 微信小管家"
            status=SecItemAdd(q as CFDictionary,nil)
        }
        guard status==errSecSuccess else { throw WXError.vault }
    }
    func delete() throws {
        let status=SecItemDelete(key as CFDictionary)
        guard status==errSecSuccess || status==errSecItemNotFound else { throw WXError.vault }
    }
}

protocol WXTransport {
    func qr() async throws -> WXObject
    func poll(_ code:String, host:String, pin:String?) async throws -> WXObject
    func receive(_ account:WXAccount) async throws -> WXObject
    func send(_ text:String, to account:WXAccount) async throws
}

private final class WXNoRedirect:NSObject, URLSessionTaskDelegate {
    func urlSession(_ session:URLSession, task:URLSessionTask,
                    willPerformHTTPRedirection response:HTTPURLResponse, newRequest request:URLRequest,
                    completionHandler:@escaping (URLRequest?)->Void) { completionHandler(nil) }
}

final class WXAPI: WXTransport {
    static let origin="ilinkai.weixin.qq.com"
    static let version="3.0.0"
    static func host(from address:String) throws -> String {
        let raw=address.contains("://") ? address : "https://"+address
        guard let u=URLComponents(string:raw), u.scheme=="https",
              let h=u.host?.lowercased(), h.contains("."),
              (h.hasSuffix(".weixin.qq.com") || h.hasSuffix(".wechat.com")),
              h.utf8.allSatisfy({(97...122).contains($0) || (48...57).contains($0) || $0==45 || $0==46}),
              !h.contains(".."), h.first != ".", u.user==nil, u.password==nil,
              u.port==nil || u.port==443, u.query==nil,u.fragment==nil,
              u.path.isEmpty || u.path=="/" else { throw WXError.untrusted }
        return h
    }
    static func qrContent(_ s:String) -> Bool {
        guard let c=URLComponents(string:s),c.scheme=="https",let host=c.host,
              (try? Self.host(from:host)) != nil,c.user==nil,c.password==nil,
              c.port==nil || c.port==443,s.utf8.count < 2048 else { return false }
        return true
    }
    private let session:URLSession
    init() {
        let c=URLSessionConfiguration.ephemeral
        c.urlCache=nil; c.httpCookieStorage=nil; c.urlCredentialStorage=nil
        c.httpShouldSetCookies=false; c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.timeoutIntervalForResource=55
        session=URLSession(configuration:c,delegate:WXNoRedirect(),delegateQueue:nil)
    }
    deinit {session.invalidateAndCancel()}
    func request(_ method:String,host:String=WXAPI.origin,query:[URLQueryItem]=[],
                 payload:WXObject?=nil,auth:String?=nil,timeout:TimeInterval=18) throws -> URLRequest {
        var u=URLComponents()
        u.scheme="https";u.host=try Self.host(from:host);u.path="/ilink/bot/"+method
        if !query.isEmpty {
            u.queryItems=query
            u.percentEncodedQuery=u.percentEncodedQuery?.replacingOccurrences(of:"+",with:"%2B")
        }
        guard let url=u.url else {throw WXError.malformed}
        var r=URLRequest(url:url,timeoutInterval:timeout)
        r.setValue("bot",forHTTPHeaderField:"iLink-App-Id")
        r.setValue(String(3<<16),forHTTPHeaderField:"iLink-App-ClientVersion")
        if var body=payload {
            r.httpMethod="POST"
            r.setValue("application/json",forHTTPHeaderField:"Content-Type")
            r.setValue("ilink_bot_token",forHTTPHeaderField:"AuthorizationType")
            let id=Data(String(UInt32.random(in:0...UInt32.max)).utf8).base64EncodedString()
            r.setValue(id,forHTTPHeaderField:"X-WECHAT-UIN")
            if let token=auth {
                r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
                body["base_info"]=["channel_version":Self.version,"bot_agent":"Nailv/2.0.17"]
            }
            r.httpBody=try JSONSerialization.data(withJSONObject:body)
        }
        return r
    }
    static func decode(_ data:Data, status:Int) throws -> WXObject {
        if status==401 || status==403 { throw WXError.expired }
        guard status==200 else {throw WXError.service(status)}
        guard data.count<=4_194_304, let json = try? JSONSerialization.jsonObject(with:data) as? WXObject else {
            throw WXError.malformed
        }
        for key in ["errcode","ret"] where json[key] != nil {
            guard let n=json[key] as? Int else {throw WXError.malformed}
            if n == -14 {throw WXError.expired}
            if n != 0 {throw WXError.service(n)}
        }
        return json
    }
    private func call(_ req:URLRequest) async throws -> WXObject {
        let (data,resp)=try await session.data(for:req)
        try Task.checkCancellation()
        guard let http=resp as? HTTPURLResponse else {throw WXError.transport}
        return try Self.decode(data,status:http.statusCode)
    }
    func qr() async throws -> WXObject {
        try await call(request("get_bot_qrcode",query:[URLQueryItem(name:"bot_type",value:"3")],payload:["local_token_list":[String]()]))
    }
    func poll(_ code:String,host:String,pin:String?) async throws -> WXObject {
        var q=[URLQueryItem(name:"qrcode",value:code)]
        if let pin {q.append(URLQueryItem(name:"verify_code",value:pin))}
        return try await call(request("get_qrcode_status",host:host,query:q,timeout:38))
    }
    func receive(_ account:WXAccount) async throws -> WXObject {
        try await call(request("getupdates",host:account.host,payload:["get_updates_buf":account.cursor],auth:account.token,timeout:43))
    }
    static func message(_ text:String,to a:WXAccount) throws -> WXObject {
        guard !a.context.isEmpty,!a.owner.isEmpty else {throw WXError.malformed}
        let msg:WXObject=["from_user_id":"","to_user_id":a.owner,"client_id":"nailv-"+UUID().uuidString,
                         "message_type":2,"message_state":2,"context_token":a.context,
                         "item_list":[["type":1,"text_item":["text":text]] as WXObject]]
        return ["msg":msg]
    }
    func send(_ text:String,to account:WXAccount) async throws {
        let response=try await call(request("sendmessage",host:account.host,payload:Self.message(text,to:account),auth:account.token))
        guard response["ret"] as? Int == 0 || response["errcode"] as? Int == 0 || response["message_id"] != nil else {
            throw WXError.malformed
        }
    }
}
