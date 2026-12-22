import Foundation
import Combine

// Local, typed planner backups. Do not copy the defaults domain: it also
// contains integration choices, client state and private chat configuration.
@MainActor final class GardenArchive:ObservableObject {
    struct BundleData:Codable {
        var version=1
        let date:Date
        let reason:String
        let events:[FlowerEvent]
        let tasks:[GardenTodo]
        let schedule:Data
    }
    struct File:Identifiable {
        let id:URL
        let date:Date
        let reason:String
        let summary:String
    }
    enum Failure:LocalizedError {
        case invalid, stale, failed
        var errorDescription:String? {
            switch self {
            case .invalid:return "记录不完整或版本不兼容。已保留原数据。"
            case .stale:return "确认期间数据已变化，请重新选择备份。"
            case .failed:return "操作失败，请检查磁盘空间及目录权限。"
            }
        }
    }
    static let schema="flower.organizer.schema"
    let root:URL
    private let prefs:UserDefaults
    @Published private(set) var files=[File]()
    @Published var notice:String?
    @Published private(set) var problem=false
    private var candidate:(URL,Data,NSArray)?
    init(prefs:UserDefaults,root:URL) {self.prefs=prefs;self.root=root}
    static func local(_ prefs:UserDefaults)->GardenArchive {
        let base=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask)[0]
        let name=Bundle.main.bundleIdentifier ?? "io.github.nailv-desktop.taskbubbles"
        return GardenArchive(prefs:prefs,root:base.appendingPathComponent(name+"/PlannerBackups.noindex"))
    }
    private func validate(_ archive:BundleData)throws->[String:Any] {
        guard archive.version==1, Set(archive.events.map(\.id)).count==archive.events.count,
              Set(archive.tasks.map(\.id)).count==archive.tasks.count,
              archive.events.allSatisfy({ !$0.isLive && !$0.title.isEmpty && $0.validDuration && FlowerEvent.choices.contains($0.lead)
                && ($0.recurrence?.valid ?? true) && $0.start.timeIntervalSinceReferenceDate.isFinite }),
              archive.tasks.allSatisfy({!$0.title.isEmpty && $0.day.date() != nil}) else {throw Failure.invalid}
        let record=try PropertyListSerialization.propertyList(from:archive.schedule,format:nil)
        guard let dict=record as? [String:Any], ReminderSchedule.validRecord(dict) else {throw Failure.invalid}
        return dict
    }
    private func snapshot(_ reason:String,at date:Date)throws->BundleData {
        func read<T:Decodable>(_ type:[T].Type,key:String)throws->[T] {
            guard prefs.object(forKey:key) != nil else {return []}
            guard let data=prefs.data(forKey:key) else {throw Failure.invalid}
            return try JSONDecoder().decode(type,from:data)
        }
        let routine=prefs.dictionary(forKey:ReminderSchedule.key)
        if prefs.object(forKey:ReminderSchedule.key) != nil && routine==nil {throw Failure.invalid}
        let schedule=try PropertyListSerialization.data(fromPropertyList:routine ?? ["entries":[]],format:.binary,options:0)
        let result=BundleData(date:date,reason:reason,
            events:try read([FlowerEvent].self,key:FlowerCalendar.key).filter{!$0.isLive},
            tasks:try read([GardenTodo].self,key:GardenTodos.key),schedule:schedule)
        _=try validate(result)
        return result
    }
    private func load(_ url:URL)throws->Data {
        guard url.deletingLastPathComponent().standardizedFileURL.path==root.standardizedFileURL.path,
              url.pathExtension=="garden",
              let attrs=try? FileManager.default.attributesOfItem(atPath:url.path),
              attrs[.type] as? FileAttributeType == .typeRegular,
              let size=attrs[.size] as? Int,size<32*1024*1024 else {throw Failure.invalid}
        return try Data(contentsOf:url)
    }
    private func decode(_ data:Data)throws->BundleData {
        let result=try PropertyListDecoder().decode(BundleData.self,from:data)
        _=try validate(result)
        return result
    }
    func reload(){
        let list=(try? FileManager.default.contentsOfDirectory(at:root,includingPropertiesForKeys:nil)) ?? []
        files=list.compactMap{ url -> File? in
            guard let item=try? decode(load(url)) else {return nil}
            return File(id:url,date:item.date,reason:item.reason,summary:"\(item.events.count) 项日程 · \(item.tasks.count) 项待办")
        }.sorted{$0.date>$1.date}
    }
    func fail(_ error:Error) {
        notice=(error as? Failure)?.errorDescription ?? Failure.failed.errorDescription
        problem=true
    }
    @discardableResult func backup(_ reason:String="手动保存",now:Date=Date())throws->URL {
        let bundle=try snapshot(reason,at:now)
        let data=try PropertyListEncoder().encode(bundle)
        guard data.count<32*1024*1024 else {throw Failure.failed}
        let fm=FileManager.default
        try fm.createDirectory(at:root,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let file=root.appendingPathComponent(UUID().uuidString+".garden")
        try data.write(to:file,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:file.path)
        guard try load(file)==data else {throw Failure.failed}
        reload()
        notice="已备份个人日程、待办和日常提醒。";problem=false
        return file
    }
    // Run before old defaults are normalized. v1.7 uses the same keys and
    // implicit one-off records. New optional repeat fields default to nil.
    func prepare() {
        reload()
        guard prefs.integer(forKey:Self.schema)<2 else {return}
        do {
            if [ReminderSchedule.key,FlowerCalendar.key,GardenTodos.key].contains(where:{prefs.object(forKey:$0) != nil}) {
                try backup("升级前")
                let data=try snapshot("",at:Date())
                if prefs.object(forKey:FlowerCalendar.key) != nil {
                    // Preserve all original bytes (including live entries).
                    guard let raw=prefs.data(forKey:FlowerCalendar.key),
                          let all=try? JSONDecoder().decode([FlowerEvent].self,from:raw),
                          Set(all.map(\.id)).count==all.count else {throw Failure.invalid}
                }
                notice="已保留 \(data.events.count) 项个人日程和 \(data.tasks.count) 项待办，并创建升级备份。"
            }
            prefs.set(2,forKey:Self.schema)
        } catch {fail(error)}
    }
    private func fingerprint()->NSArray {
        [FlowerCalendar.key,GardenTodos.key,ReminderSchedule.key].map{prefs.object(forKey:$0) ?? NSNull()} as NSArray
    }
    func review(_ url:URL)throws->String {
        candidate=nil
        let raw=try load(url)
        let item=try decode(raw)
        candidate=(url,raw,fingerprint())
        return "将替换个人日程、待办和五项日常提醒。备份中有 \(item.events.count) 项日程、\(item.tasks.count) 项待办。恢复前会自动备份当前数据。直播、聊天、密钥与绑定保持不变。"
    }
    func restore(_ url:URL,diary:FlowerCalendar,todos:GardenTodos,schedule:ReminderSchedule,now:Date=Date())throws {
        defer {candidate=nil}
        guard let c=candidate,c.0==url,try load(url)==c.1,fingerprint().isEqual(c.2) else {throw Failure.stale}
        let saved=try decode(c.1)
        let config=try validate(saved)
        guard !diary.readError,!todos.locked,!schedule.readOnly,
              Set(saved.events.map(\.id)).isDisjoint(with:diary.events.filter(\.isLive).map(\.id)) else {throw Failure.invalid}
        let previous=diary.events.filter{!$0.isLive}
        try backup("恢复前",now:now)
        guard diary.restorePersonal(saved.events) else {throw Failure.failed}
        guard todos.restore(saved.tasks) else {
            _=diary.restorePersonal(previous)
            throw Failure.failed
        }
        schedule.restore(config,now:now)
        diary.history.clear()
        notice="已恢复，原数据保留在「恢复前」备份里。";problem=false
    }
}
