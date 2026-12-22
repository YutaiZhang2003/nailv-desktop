import AppKit
import Carbon.HIToolbox

// Standard Carbon hot-key registration receives this one combination only.
// No global keyboard monitor and no accessibility permission are needed.
private let keyStamp:UInt32 = 0x4E4C5642
private func butlerKey(_ next:EventHandlerCallRef?,_ event:EventRef?,_ context:UnsafeMutableRawPointer?) -> OSStatus {
    guard let event, let context else {return OSStatus(eventNotHandledErr)}
    var key = EventHotKeyID()
    let status = GetEventParameter(event,EventParamName(kEventParamDirectObject),
        EventParamType(typeEventHotKeyID),nil,MemoryLayout<EventHotKeyID>.size,nil,&key)
    guard status==noErr, key.signature==keyStamp, key.id==1 else {return OSStatus(eventNotHandledErr)}
    let owner=Unmanaged<ButlerShortcut>.fromOpaque(context).takeUnretainedValue()
    DispatchQueue.main.async { [weak owner] in owner?.activate() }
    return noErr
}

@MainActor final class ButlerShortcut:NSObject {
    private var key:EventHotKeyRef?
    private var handler:EventHandlerRef?
    private let open:()->Void
    var registered:Bool { key != nil }
    init(registerGlobal:Bool=true,open:@escaping ()->Void) {
        self.open=open
        super.init()
        guard registerGlobal else {return}
        var type=EventTypeSpec(eventClass:OSType(kEventClassKeyboard),eventKind:UInt32(kEventHotKeyPressed))
        if InstallEventHandler(GetApplicationEventTarget(),butlerKey,1,&type,Unmanaged.passUnretained(self).toOpaque(),&handler)==noErr {
            let token=EventHotKeyID(signature:keyStamp,id:1)
            let ok=RegisterEventHotKey(UInt32(kVK_ANSI_N),UInt32(controlKey | shiftKey),token,GetApplicationEventTarget(),0,&key)
            if ok != noErr { key=nil }
        }
    }
    // A key equivalent also handles app-directed keystrokes which skip
    // the system hot-key dispatcher. It does not monitor other apps.
    func addLocalShortcut(to menu:NSMenu) {
        let item=menu.addItem(withTitle:"和奶绿对话",action:#selector(activate),keyEquivalent:"n")
        item.target=self
        item.keyEquivalentModifierMask=[.control,.shift]
        item.isHidden=true
        item.allowsKeyEquivalentWhenHidden=true
    }
    @objc func activate() { open() }
    func stop() {
        if let key { UnregisterEventHotKey(key); self.key=nil }
        if let handler { RemoveEventHandler(handler); self.handler=nil }
    }
}
