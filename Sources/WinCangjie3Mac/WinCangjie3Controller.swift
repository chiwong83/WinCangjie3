import Cocoa
import InputMethodKit

/// Main macOS InputMethodKit controller bridging key events to `CangjieEngine`.
@objc(WinCangjie3Controller)
final class WinCangjie3Controller: IMKInputController {
    private let engine: CangjieEngine
    private weak var currentClient: AnyObject?

    // Single-tap Shift detection (Microsoft Windows Chinese/English toggle)
    private var shiftPressedAlone: Bool = false
    private var lastShiftDownTime: TimeInterval = 0
    private let shiftTapMaxDuration: TimeInterval = 0.45

    override init!(server: IMKServer!, delegate: Any!, client inputClient: Any!) {
        self.engine = CangjieEngine(table: AppDelegate.sharedTable, preferences: .shared)
        super.init(server: server, delegate: delegate, client: inputClient)
    }

    // MARK: - IMKInputController Lifecycle

    override func recognizedEvents(_ sender: Any!) -> Int {
        // Must include `.flagsChanged` so single-tap Shift toggle is delivered to `handle(_:client:)`.
        return Int(NSEvent.EventTypeMask.keyDown.rawValue | NSEvent.EventTypeMask.flagsChanged.rawValue)
    }

    override func activateServer(_ sender: Any!) {
        super.activateServer(sender)
        currentClient = sender as AnyObject?
        shiftPressedAlone = false
        bindCandidateClickHandler()
    }

    override func deactivateServer(_ sender: Any!) {
        if engine.isComposing, let client = sender as? IMKTextInput {
            let effect = engine.commitPending()
            apply(effect: effect, to: client)
        } else {
            engine.resetComposition()
            CandidateWindowController.shared.hide()
        }
        shiftPressedAlone = false
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        guard let client = sender as? IMKTextInput else {
            engine.resetComposition()
            CandidateWindowController.shared.hide()
            return
        }
        let effect = engine.commitPending()
        apply(effect: effect, to: client)
    }

    // MARK: - Event Handling

    override func handle(_ event: NSEvent!, client sender: Any!) -> Bool {
        guard let event = event, let client = sender as? IMKTextInput else {
            return false
        }
        currentClient = sender as AnyObject?
        bindCandidateClickHandler()

        if event.type == .flagsChanged {
            return handleFlagsChanged(event, client: client)
        }

        guard event.type == .keyDown else {
            return false
        }

        // Any keyDown while Shift is held invalidates single-tap Shift toggle
        shiftPressedAlone = false

        let flags = event.modifierFlags
        let keyInput = KeyInput(
            characters: event.characters ?? "",
            keyCode: event.keyCode,
            hasCommand: flags.contains(.command),
            hasControl: flags.contains(.control),
            hasOption: flags.contains(.option),
            hasShift: flags.contains(.shift),
            hasCapsLock: flags.contains(.capsLock)
        )

        let result = engine.processKey(keyInput)
        switch result {
        case .ignored:
            return false
        case .handled(let effect):
            apply(effect: effect, to: client)
            return true
        }
    }

    private func handleFlagsChanged(_ event: NSEvent, client: IMKTextInput) -> Bool {
        guard engine.preferences.shiftToggleEnglish else {
            shiftPressedAlone = false
            return false
        }

        // Left Shift = 56, Right Shift = 60
        let isShiftKey = (event.keyCode == 56 || event.keyCode == 60)
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        let otherModifiersPresent = !flags.intersection([.command, .control, .option]).isEmpty

        if otherModifiersPresent {
            shiftPressedAlone = false
            return false
        }

        if isShiftKey {
            if flags.contains(.shift) {
                shiftPressedAlone = true
                lastShiftDownTime = event.timestamp
            } else if shiftPressedAlone {
                shiftPressedAlone = false
                let elapsed = event.timestamp - lastShiftDownTime
                if elapsed >= 0 && elapsed <= shiftTapMaxDuration {
                    let effect = engine.toggleInputMode()
                    apply(effect: effect, to: client)
                }
            }
        } else {
            shiftPressedAlone = false
        }

        return false
    }

    // MARK: - Applying Engine Effects

    private func bindCandidateClickHandler() {
        CandidateWindowController.shared.onCandidateClicked = { [weak self] indexInPage in
            guard let self = self, let client = self.currentClient as? IMKTextInput else { return }
            if let effect = self.engine.selectCandidateInCurrentPage(at: indexInPage) {
                self.apply(effect: effect, to: client)
            }
        }
    }

    private func apply(effect: EngineEffect, to client: IMKTextInput) {
        if let text = effect.commitText, !text.isEmpty {
            client.insertText(text, replacementRange: NSRange(location: NSNotFound, length: NSNotFound))
        }

        if effect.preeditText.isEmpty {
            client.setMarkedText(
                "",
                selectionRange: NSRange(location: 0, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
            )
        } else {
            let attrs: [NSAttributedString.Key: Any] = [
                .underlineStyle: NSUnderlineStyle.single.rawValue,
                .markedClauseSegment: 0
            ]
            let attributed = NSAttributedString(string: effect.preeditText, attributes: attrs)
            let len = (effect.preeditText as NSString).length
            client.setMarkedText(
                attributed,
                selectionRange: NSRange(location: len, length: 0),
                replacementRange: NSRange(location: NSNotFound, length: NSNotFound)
            )
        }

        if effect.beep {
            NSSound.beep()
        }

        let cursorRect = queryCursorRect(from: client)

        if let presentation = effect.candidatePresentation {
            CandidateWindowController.shared.show(
                presentation: presentation,
                orientation: engine.preferences.candidateOrientation,
                cursorRect: cursorRect
            )
        } else {
            CandidateWindowController.shared.hide()
        }

        if let hud = effect.hudMessage {
            ModeIndicatorHUD.shared.show(message: hud, near: cursorRect)
        }
    }

    private func queryCursorRect(from client: IMKTextInput) -> NSRect {
        var lineRect = NSRect.zero
        _ = client.attributes(forCharacterIndex: 0, lineHeightRectangle: &lineRect)
        if lineRect.origin == .zero && lineRect.size == .zero {
            let mouse = NSEvent.mouseLocation
            return NSRect(x: mouse.x, y: mouse.y, width: 1, height: 18)
        }
        return lineRect
    }

    // MARK: - Input Source Menu

    override func menu() -> NSMenu! {
        let menu = NSMenu(title: "微軟倉頡三代")
        let prefs = engine.preferences

        // Mode toggle
        let modeTitle = (engine.inputMode == .chinese)
            ? "目前模式：中文（倉頡三代）— 切換至英文"
            : "目前模式：英文 — 切換至中文（倉頡三代）"
        let modeItem = NSMenuItem(title: modeTitle, action: #selector(menuToggleInputMode(_:)), keyEquivalent: "")
        modeItem.target = self
        menu.addItem(modeItem)

        // Punctuation mode toggle
        let punctTitle = (prefs.punctuationMode == .fullWidth)
            ? "標點符號：全形（，。；：）"
            : "標點符號：半形（, . ; :）"
        let punctItem = NSMenuItem(title: punctTitle, action: #selector(menuTogglePunctuation(_:)), keyEquivalent: "")
        punctItem.target = self
        punctItem.state = (prefs.punctuationMode == .fullWidth) ? .on : .off
        menu.addItem(punctItem)

        menu.addItem(.separator())

        // Character set tier submenu
        let charsetItem = NSMenuItem(title: "字集範圍", action: nil, keyEquivalent: "")
        let charsetSubmenu = NSMenu(title: "字集範圍")
        for mode in CharacterSetMode.allCases {
            let item = NSMenuItem(title: mode.displayName, action: #selector(menuSelectCharset(_:)), keyEquivalent: "")
            item.target = self
            item.tag = mode.rawValue
            item.state = (prefs.characterSetMode == mode) ? .on : .off
            charsetSubmenu.addItem(item)
        }
        charsetItem.submenu = charsetSubmenu
        menu.addItem(charsetItem)

        // Candidate sort order submenu (Win 11 frequency vs Classic Big5)
        let sortItem = NSMenuItem(title: "候選字排序方式", action: nil, keyEquivalent: "")
        let sortSubmenu = NSMenu(title: "候選字排序方式")
        for order in CandidateSortOrder.allCases {
            let item = NSMenuItem(title: order.displayName, action: #selector(menuSelectSortOrder(_:)), keyEquivalent: "")
            item.target = self
            item.tag = order.rawValue
            item.state = (prefs.candidateSortOrder == order) ? .on : .off
            sortSubmenu.addItem(item)
        }
        sortItem.submenu = sortSubmenu
        menu.addItem(sortItem)

        // Orientation submenu
        let orientItem = NSMenuItem(title: "候選視窗排列", action: nil, keyEquivalent: "")
        let orientSubmenu = NSMenu(title: "候選視窗排列")
        let horiz = NSMenuItem(title: "橫排（微軟經典）", action: #selector(menuSelectOrientation(_:)), keyEquivalent: "")
        horiz.target = self
        horiz.tag = CandidateOrientation.horizontal.rawValue
        horiz.state = (prefs.candidateOrientation == .horizontal) ? .on : .off
        let vert = NSMenuItem(title: "直排", action: #selector(menuSelectOrientation(_:)), keyEquivalent: "")
        vert.target = self
        vert.tag = CandidateOrientation.vertical.rawValue
        vert.state = (prefs.candidateOrientation == .vertical) ? .on : .off
        orientSubmenu.addItem(horiz)
        orientSubmenu.addItem(vert)
        orientItem.submenu = orientSubmenu
        menu.addItem(orientItem)

        menu.addItem(.separator())

        // Windows 11-style dynamic frequency learning
        let learnItem = NSMenuItem(
            title: "動態調整常用字排序（自動記憶選字習慣）",
            action: #selector(menuToggleDynamicLearning(_:)),
            keyEquivalent: ""
        )
        learnItem.target = self
        learnItem.state = prefs.dynamicFrequencyLearning ? .on : .off
        menu.addItem(learnItem)

        let resetLearnItem = NSMenuItem(
            title: "重設個人常用字學習紀錄",
            action: #selector(menuResetUserFrequency(_:)),
            keyEquivalent: ""
        )
        resetLearnItem.target = self
        menu.addItem(resetLearnItem)

        menu.addItem(.separator())

        // Windows-style preferences toggles
        let shiftItem = NSMenuItem(title: "單按 Shift 鍵切換中／英", action: #selector(menuToggleShiftSwitch(_:)), keyEquivalent: "")
        shiftItem.target = self
        shiftItem.state = prefs.shiftToggleEnglish ? .on : .off
        menu.addItem(shiftItem)

        let spaceItem = NSMenuItem(title: "候選清單按空白鍵翻頁（關閉則直接選取）", action: #selector(menuToggleSpaceBehavior(_:)), keyEquivalent: "")
        spaceItem.target = self
        spaceItem.state = (prefs.spaceCandidateBehavior == .nextPage) ? .on : .off
        menu.addItem(spaceItem)

        let clearInvalidItem = NSMenuItem(title: "無效碼按空白鍵自動清除（微軟行為）", action: #selector(menuToggleAutoClear(_:)), keyEquivalent: "")
        clearInvalidItem.target = self
        clearInvalidItem.state = prefs.autoClearOnInvalidCode ? .on : .off
        menu.addItem(clearInvalidItem)

        let wildcardItem = NSMenuItem(title: "啟用萬用字元查詢（* 或 z）", action: #selector(menuToggleWildcard(_:)), keyEquivalent: "")
        wildcardItem.target = self
        wildcardItem.state = prefs.enableWildcard ? .on : .off
        menu.addItem(wildcardItem)

        let hintItem = NSMenuItem(title: "萬用查詢時顯示倉頡碼提示", action: #selector(menuToggleCodeHint(_:)), keyEquivalent: "")
        hintItem.target = self
        hintItem.state = prefs.showCodeHint ? .on : .off
        menu.addItem(hintItem)

        menu.addItem(.separator())

        let aboutItem = NSMenuItem(
            title: "關於微軟倉頡三代 (WinCangjie3 v1.1)",
            action: #selector(menuShowAbout(_:)),
            keyEquivalent: ""
        )
        aboutItem.target = self
        menu.addItem(aboutItem)

        return menu
    }

    // MARK: - Menu Actions

    @objc private func menuToggleInputMode(_ sender: Any?) {
        let effect = engine.toggleInputMode()
        if let client = currentClient as? IMKTextInput {
            apply(effect: effect, to: client)
        }
    }

    @objc private func menuTogglePunctuation(_ sender: Any?) {
        let prefs = engine.preferences
        prefs.punctuationMode = (prefs.punctuationMode == .fullWidth) ? .halfWidth : .fullWidth
        if let client = currentClient as? IMKTextInput {
            let rect = queryCursorRect(from: client)
            ModeIndicatorHUD.shared.show(message: prefs.punctuationMode.displayName, near: rect)
        }
    }

    @objc private func menuSelectCharset(_ sender: NSMenuItem) {
        if let mode = CharacterSetMode(rawValue: sender.tag) {
            engine.preferences.characterSetMode = mode
        }
    }

    @objc private func menuSelectSortOrder(_ sender: NSMenuItem) {
        if let order = CandidateSortOrder(rawValue: sender.tag) {
            engine.preferences.candidateSortOrder = order
        }
    }

    @objc private func menuSelectOrientation(_ sender: NSMenuItem) {
        if let orient = CandidateOrientation(rawValue: sender.tag) {
            engine.preferences.candidateOrientation = orient
        }
    }

    @objc private func menuToggleDynamicLearning(_ sender: Any?) {
        engine.preferences.dynamicFrequencyLearning.toggle()
    }

    @objc private func menuResetUserFrequency(_ sender: Any?) {
        engine.userFrequency.reset()
        if let client = currentClient as? IMKTextInput {
            let rect = queryCursorRect(from: client)
            ModeIndicatorHUD.shared.show(message: "已重設個人常用字紀錄", near: rect)
        }
    }

    @objc private func menuToggleShiftSwitch(_ sender: Any?) {
        engine.preferences.shiftToggleEnglish.toggle()
    }

    @objc private func menuToggleSpaceBehavior(_ sender: Any?) {
        let prefs = engine.preferences
        prefs.spaceCandidateBehavior = (prefs.spaceCandidateBehavior == .nextPage) ? .commitSelected : .nextPage
    }

    @objc private func menuToggleAutoClear(_ sender: Any?) {
        engine.preferences.autoClearOnInvalidCode.toggle()
    }

    @objc private func menuToggleWildcard(_ sender: Any?) {
        engine.preferences.enableWildcard.toggle()
    }

    @objc private func menuToggleCodeHint(_ sender: Any?) {
        engine.preferences.showCodeHint.toggle()
    }

    @objc private func menuShowAbout(_ sender: Any?) {
        let alert = NSAlert()
        alert.messageText = "微軟倉頡三代 (WinCangjie3)"
        alert.informativeText = """
        版本：1.1.0
        詞庫條目：\(AppDelegate.sharedTable.totalEntries) 筆（Big5 + HKSCS 香港字 + Unicode 擴展）
        排序模式：\(engine.preferences.candidateSortOrder.displayName)
        已學習字碼：\(engine.userFrequency.learnedCodeCount) 組

        快捷操作：
        • 空白鍵：單字直接出字／多字開啟候選清單及翻頁
        • 1–9 數字鍵：選取候選字（自動學習常用字排前）
        • 單按 Shift 鍵：快速切換中／英文模式
        • zx 編碼（如 zxab=，、zxad=。）：微軟標點輸入
        • * 或 z：萬用字元查詢（例：a*a、o*s）
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "確定")
        alert.runModal()
    }
}
