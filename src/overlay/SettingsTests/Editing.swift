import AppKit

@MainActor enum EditingTests {
    static func run() {
        let bar=NSMenu()
        bar.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu=NSMenu()
        NSApp.mainMenu=bar
        let appMenu=NSMenu()
        let menu=FlowerEditing.shared.install(applicationMenu:appMenu)
        precondition(FlowerEditing.shared.install()===menu)
        precondition(bar.items.count==2 && bar.items[0].submenu===appMenu && bar.items[1].submenu===menu)
        let actions=menu.items.filter{!$0.isSeparatorItem}
        for command in FlowerEdit.allCases {
            for modifier in [NSEvent.ModifierFlags.command,.control] {
                let flags=modifier.union(command == .redo ? .shift:[])
                let matches=actions.filter { $0.keyEquivalent==command.key && $0.keyEquivalentModifierMask==flags }
                precondition(matches.count==1 && matches[0].tag==command.rawValue && matches[0].target === FlowerEditing.shared)
                precondition(!matches[0].isHidden || matches[0].allowsKeyEquivalentWhenHidden)
            }
        }
        precondition(actions.contains{$0.keyEquivalent=="y" && $0.keyEquivalentModifierMask == .control && $0.tag==FlowerEdit.redo.rawValue})
        print("PASS Edit menu ownership, Command and Control shortcuts, hidden aliases and repeated installation")

        // A real AppKit secure field editor with an isolated pasteboard and
        // synthetic data. Never read the system clipboard, keychain or model settings.
        let board=NSPasteboard.withUniqueName()
        defer {board.releaseGlobally()}
        let frame=NSRect(x:0,y:0,width:300,height:40)
        let window=NSWindow(contentRect:frame,styleMask:.titled,backing:.buffered,defer:false)
        window.isReleasedWhenClosed=false
        window.alphaValue=0
        let key=ModelKeyField(frame:frame)
        let regular=NSTextField(frame:frame)
        key.reset()
        var draft=""
        key.onEdit={draft=$0}
        window.contentView!.addSubview(regular)
        window.contentView!.addSubview(key)
        window.orderBack(nil)
        defer {window.close()}
        precondition(window.makeFirstResponder(key))
        guard let text=window.firstResponder as? NSTextView else {fatalError("Missing secure editor")}
        precondition(ModelKeyField.focused(on:text) === key && !text.allowsUndo)
        func apply(_ edit:FlowerEdit) {key.performEdit(edit,in:text,board:board)}
        board.clearContents()
        board.setString("  demo-sample-123\n",forType:.string)
        apply(.paste)
        precondition(draft=="demo-sample-123" && draft==key.stringValue)
        apply(.undo)
        precondition(draft.isEmpty)
        apply(.redo)
        precondition(draft=="demo-sample-123")
        text.setSelectedRange(NSRange(location:5,length:6))
        apply(.copy)
        precondition(board.string(forType:.string)=="sample" && draft=="demo-sample-123")
        precondition(board.types?.contains(.init("org.nspasteboard.ConcealedType"))==true)
        apply(.cut)
        precondition(draft=="demo--123" && board.string(forType:.string)=="sample")
        apply(.undo)
        precondition(draft=="demo-sample-123")
        apply(.redo)
        precondition(draft=="demo--123")
        apply(.selectAll)
        apply(.paste)
        precondition(draft=="sample" && !key.canEdit(.redo,in:text))
        let saved=board.changeCount
        apply(.copy)
        apply(.cut)
        precondition(board.changeCount==saved && draft=="sample")
        window.makeFirstResponder(regular)
        guard let regularEditor=window.firstResponder as? NSTextView else {fatalError("Missing normal editor")}
        precondition(ModelKeyField.focused(on:regularEditor)==nil && !key.canEdit(.copy,in:regularEditor))
        key.reset()
        window.makeFirstResponder(key)
        guard let fresh=window.firstResponder as? NSTextView else {fatalError("Missing fresh editor")}
        precondition(!key.canEdit(.undo,in:fresh) && !key.canEdit(.redo,in:fresh) && key.stringValue.isEmpty)
        print("PASS masked input, isolated paste, selection, copy, cut, undo, redo, empty selection and history reset")
    }
}
