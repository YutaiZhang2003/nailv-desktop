import AppKit

// Menu equivalents go through AppKit only in this application. In particular,
// Control-A / V / Y must win over the text system's movement and yank bindings.
enum FlowerEdit:Int, CaseIterable {
    case undo, redo, cut, copy, paste, selectAll
    var label:String {
        switch self {
        case .undo:return "撤销"
        case .redo:return "重做"
        case .cut:return "剪切"
        case .copy:return "复制"
        case .paste:return "粘贴"
        case .selectAll:return "全选"
        }
    }
    var key:String {
        switch self {
        case .undo,.redo:return "z"
        case .cut:return "x"
        case .copy:return "c"
        case .paste:return "v"
        case .selectAll:return "a"
        }
    }
    var selector:Selector {
        switch self {
        case .undo:return NSSelectorFromString("undo:")
        case .redo:return NSSelectorFromString("redo:")
        case .cut:return #selector(NSText.cut(_:))
        case .copy:return #selector(NSText.copy(_:))
        case .paste:return #selector(NSText.paste(_:))
        case .selectAll:return #selector(NSText.selectAll(_:))
        }
    }
}

@MainActor final class FlowerEditing:NSObject, NSMenuItemValidation {
    static let shared=FlowerEditing()
    private let editMenu=NSMenu(title:"编辑")

    // AppKit reserves the first menu for the application and renames it.
    // Create that slot before installing Edit, including in accessory mode.
    @discardableResult
    func install(applicationMenu:NSMenu?=nil)->NSMenu {
        let bar=NSApp.mainMenu ?? NSMenu()
        if editMenu.supermenu === bar {return editMenu}
        let applicationItem=bar.items.first ?? bar.addItem(withTitle:"",action:nil,keyEquivalent:"")
        if let applicationMenu {applicationItem.submenu=applicationMenu}
        else if applicationItem.submenu == nil {applicationItem.submenu=NSMenu()}
        if editMenu.items.isEmpty {
            for command in FlowerEdit.allCases {
                if command == .cut || command == .selectAll {editMenu.addItem(.separator())}
                let shift:NSEvent.ModifierFlags = command == .redo ? .shift:[]
                add(command,command.key,.command.union(shift))
                add(command,command.key,.control.union(shift),hidden:true)
            }
            add(.redo,"y",.control,hidden:true)
            add(.redo,"y",.command,hidden:true)
        }
        bar.addItem(withTitle:"编辑",action:nil,keyEquivalent:"").submenu=editMenu
        if NSApp.mainMenu == nil {NSApp.mainMenu=bar}
        return editMenu
    }

    private func add(_ command:FlowerEdit,_ key:String,_ modifiers:NSEvent.ModifierFlags,hidden:Bool=false) {
        let item=editMenu.addItem(withTitle:command.label,action:#selector(run(_:)),keyEquivalent:key)
        item.target=self
        item.tag=command.rawValue
        item.keyEquivalentModifierMask=modifiers
        item.isHidden=hidden
        item.allowsKeyEquivalentWhenHidden=hidden
    }

    private var editor:NSTextView? {NSApp.keyWindow?.firstResponder as? NSTextView}

    func validateMenuItem(_ item:NSMenuItem)->Bool {
        guard let command=FlowerEdit(rawValue:item.tag) else {return false}
        if let text=editor {
            if let key=ModelKeyField.focused(on:text) {return key.canEdit(command,in:text)}
            switch command {
            case .copy:return text.isSelectable && text.selectedRange().length>0
            case .cut:return text.isEditable && text.selectedRange().length>0
            case .paste:return text.isEditable
            case .selectAll:return text.isSelectable
            case .undo:return text.isEditable && text.undoManager?.canUndo==true
            case .redo:return text.isEditable && text.undoManager?.canRedo==true
            }
        }
        return NSApp.target(forAction:command.selector) != nil
    }

    @objc private func run(_ item:NSMenuItem) {
        guard let command=FlowerEdit(rawValue:item.tag) else {return}
        if let text=editor {
            if let key=ModelKeyField.focused(on:text) {
                key.performEdit(command,in:text)
                return
            }
            if command == .undo || command == .redo {
                text.breakUndoCoalescing()
                if command == .undo {text.undoManager?.undo()}
                else {text.undoManager?.redo()}
                return
            }
        }
        NSApp.sendAction(command.selector,to:nil,from:item)
    }
}

// This field only holds a new, manually entered key. There is deliberately
// no vault read here. Never put a secret into the shared window undo manager.
@MainActor final class ModelKeyField:NSSecureTextField {
    var onEdit:((String)->Void)?
    private var past=[String]()
    private var future=[String]()
    private var current=""
    private var restoring=false

    static func focused(on editor:NSTextView)->ModelKeyField? {
        // The field editor delegates to the control even though NSTextField
        // doesn't formally adopt the full NSTextViewDelegate protocol.
        let owner:AnyObject?=editor.delegate
        guard let key=owner as? ModelKeyField,key.currentEditor()===editor else {return nil}
        return key
    }

    func reset(to value:String="") {
        past.removeAll()
        future.removeAll()
        current=value
        stringValue=value
        cell?.allowsUndo=false
    }

    override func textDidChange(_ notification:Notification) {
        super.textDidChange(notification)
        guard !restoring else {return}
        let next=stringValue
        guard next != current else {return}
        past.append(current)
        if past.count>32 {past.removeFirst()}
        future.removeAll()
        current=next
        onEdit?(next)
    }

    func canEdit(_ command:FlowerEdit,in text:NSTextView)->Bool {
        guard isEnabled,isEditable,currentEditor()===text else {return false}
        switch command {
        case .undo:return !past.isEmpty
        case .redo:return !future.isEmpty
        case .copy,.cut:return text.selectedRange().length>0
        case .selectAll,.paste:return true
        }
    }

    func performEdit(_ command:FlowerEdit,in text:NSTextView,board:NSPasteboard = .general) {
        guard canEdit(command,in:text) else {return}
        switch command {
        case .selectAll:text.selectAll(nil)
        case .paste:
            // Paste a single plain-text key, including a copied line with a trailing newline.
            guard let value=board.string(forType:.string) else {return}
            let trimmed=value.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !trimmed.isEmpty else {return}
            text.insertText(trimmed,replacementRange:text.selectedRange())
        case .copy,.cut:
            let selection=text.selectedRange()
            guard let range=Range(selection,in:current) else {return}
            let item=NSPasteboardItem()
            item.setString(String(current[range]),forType:.string)
            item.setData(Data(),forType:NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
            item.setData(Data(),forType:NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
            board.prepareForNewContents(with:.currentHostOnly)
            guard board.writeObjects([item]) else {return}
            if command == .cut {text.insertText("",replacementRange:selection)}
        case .undo,.redo:
            let next:String
            if command == .undo {
                guard let value=past.popLast() else {return}
                future.append(current)
                next=value
            } else {
                guard let value=future.popLast() else {return}
                past.append(current)
                next=value
            }
            restoring=true
            text.insertText(next,replacementRange:NSRange(location:0,length:current.utf16.count))
            restoring=false
            current=stringValue
            onEdit?(current)
        }
    }
}
