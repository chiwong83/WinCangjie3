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
        self.engine = CangjieEngine(
            table: AppDelegate.sharedTable,
            preferences: .shared,
            userFrequency: .shared,
            phraseTable: AppDelegate.sharedPhrases
        )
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
            engine.resetAssociatedPhrases()
            CandidateWindowController.shared.hide()
        }
        shiftPressedAlone = false
        super.deactivateServer(sender)
    }

    override func commitComposition(_ sender: Any!) {
        guard let client = sender as? IMKTextInput else {
            engine.resetComposition()
            engine.resetAssociatedPhrases()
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
            if !engine.isShowingCandidates {
                CandidateWindowController.shared.hide()
            }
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
        menu.addItem(makeMenuItem(title: modeTitle, action: #selector(menuToggleInputMode(_:))))

        // Punctuation mode toggle
        let punctTitle = (prefs.punctuationMode == .fullWidth)
            ? "標點符號：全形（，。；：）"
            : "標點符號：半形（, . ; :）"
        menu.addItem(makeMenuItem(
            title: punctTitle,
            action: #selector(menuTogglePunctuation(_:)),
            checked: prefs.punctuationMode == .fullWidth
        ))

        menu.addItem(.separator())

        // Candidate window orientation (flat top-level items — immune to macOS IMK submenu IPC bug)
        let orientHeader = NSMenuItem(title: "候選視窗排列", action: nil, keyEquivalent: "")
        orientHeader.isEnabled = false
        menu.addItem(orientHeader)
        menu.addItem(makeMenuItem(
            title: "  橫排（微軟經典）",
            action: #selector(menuSelectOrientHorizontal(_:)),
            checked: prefs.candidateOrientation == .horizontal
        ))
        menu.addItem(makeMenuItem(
            title: "  直排",
            action: #selector(menuSelectOrientVertical(_:)),
            checked: prefs.candidateOrientation == .vertical
        ))

        menu.addItem(.separator())

        // Candidate sort order (flat top-level items)
        let sortHeader = NSMenuItem(title: "候選字排序方式", action: nil, keyEquivalent: "")
        sortHeader.isEnabled = false
        menu.addItem(sortHeader)
        menu.addItem(makeMenuItem(
            title: "  " + CandidateSortOrder.win11Frequency.displayName,
            action: #selector(menuSelectSortWin11(_:)),
            checked: prefs.candidateSortOrder == .win11Frequency
        ))
        menu.addItem(makeMenuItem(
            title: "  " + CandidateSortOrder.classicBig5.displayName,
            action: #selector(menuSelectSortClassicBig5(_:)),
            checked: prefs.candidateSortOrder == .classicBig5
        ))

        menu.addItem(.separator())

        // Character set tier (flat top-level items)
        let charsetHeader = NSMenuItem(title: "字集範圍", action: nil, keyEquivalent: "")
        charsetHeader.isEnabled = false
        menu.addItem(charsetHeader)
        menu.addItem(makeMenuItem(
            title: "  " + CharacterSetMode.big5AndHKSCS.displayName,
            action: #selector(menuSelectCharsetBig5HKSCS(_:)),
            checked: prefs.characterSetMode == .big5AndHKSCS
        ))
        menu.addItem(makeMenuItem(
            title: "  " + CharacterSetMode.classicBig5.displayName,
            action: #selector(menuSelectCharsetClassicBig5(_:)),
            checked: prefs.characterSetMode == .classicBig5
        ))
        menu.addItem(makeMenuItem(
            title: "  " + CharacterSetMode.extendedUnicode.displayName,
            action: #selector(menuSelectCharsetExtended(_:)),
            checked: prefs.characterSetMode == .extendedUnicode
        ))

        menu.addItem(.separator())

        // Windows 11-style dynamic frequency learning & associated phrases
        menu.addItem(makeMenuItem(
            title: "啟用關聯字（輸入後顯示常用詞聯想）",
            action: #selector(menuToggleAssociatedPhrases(_:)),
            checked: prefs.enableAssociatedPhrases
        ))
        menu.addItem(makeMenuItem(
            title: "動態調整常用字排序（自動記憶選字習慣）",
            action: #selector(menuToggleDynamicLearning(_:)),
            checked: prefs.dynamicFrequencyLearning
        ))
        menu.addItem(makeMenuItem(
            title: "重設個人常用字學習紀錄",
            action: #selector(menuResetUserFrequency(_:))
        ))

        menu.addItem(.separator())

        // Windows-style preferences toggles
        menu.addItem(makeMenuItem(
            title: "單按 Shift 鍵切換中／英",
            action: #selector(menuToggleShiftSwitch(_:)),
            checked: prefs.shiftToggleEnglish
        ))
        menu.addItem(makeMenuItem(
            title: "候選清單按空白鍵翻頁（關閉則直接選取）",
            action: #selector(menuToggleSpaceBehavior(_:)),
            checked: prefs.spaceCandidateBehavior == .nextPage
        ))
        menu.addItem(makeMenuItem(
            title: "無效碼按空白鍵自動清除（微軟行為）",
            action: #selector(menuToggleAutoClear(_:)),
            checked: prefs.autoClearOnInvalidCode
        ))
        menu.addItem(makeMenuItem(
            title: "啟用萬用字元查詢（* 或 z）",
            action: #selector(menuToggleWildcard(_:)),
            checked: prefs.enableWildcard
        ))
        menu.addItem(makeMenuItem(
            title: "萬用查詢時顯示倉頡碼提示",
            action: #selector(menuToggleCodeHint(_:)),
            checked: prefs.showCodeHint
        ))

        menu.addItem(.separator())

        menu.addItem(makeMenuItem(
            title: "關於微軟倉頡三代 (WinCangjie3 v1.2.0)",
            action: #selector(menuShowAbout(_:))
        ))

        return menu
    }

    private func makeMenuItem(title: String, action: Selector, checked: Bool = false) -> NSMenuItem {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = checked ? .on : .off
        return item
    }

    private func resolveClient(from sender: Any?) -> IMKTextInput? {
        if let dict = sender as? [AnyHashable: Any],
           let imkClient = dict["IMKCommandClient"] as? IMKTextInput {
            return imkClient
        }
        return currentClient as? IMKTextInput
    }

    private func showMenuFeedback(_ message: String, sender: Any?) {
        let rect: NSRect
        if let client = resolveClient(from: sender) {
            rect = queryCursorRect(from: client)
        } else {
            let mouse = NSEvent.mouseLocation
            rect = NSRect(x: mouse.x, y: mouse.y, width: 1, height: 18)
        }
        ModeIndicatorHUD.shared.show(message: message, near: rect)
    }

    // MARK: - Menu Actions
    // Note: InputMethodKit invokes menu selectors with `sender` set to an NSDictionary
    // (kIMKCommandMenuItemName / kIMKCommandClientName), NOT NSMenuItem.
    // All handlers take `Any?` and use dedicated selectors to avoid IMK IPC / type-cast failures.

    @objc private func menuToggleInputMode(_ sender: Any?) {
        let effect = engine.toggleInputMode()
        if let client = resolveClient(from: sender) {
            apply(effect: effect, to: client)
        }
    }

    @objc private func menuTogglePunctuation(_ sender: Any?) {
        let prefs = engine.preferences
        prefs.punctuationMode = (prefs.punctuationMode == .fullWidth) ? .halfWidth : .fullWidth
        showMenuFeedback(prefs.punctuationMode.displayName, sender: sender)
    }

    @objc private func menuSelectOrientHorizontal(_ sender: Any?) {
        engine.preferences.candidateOrientation = .horizontal
        showMenuFeedback("候選視窗：橫排", sender: sender)
    }

    @objc private func menuSelectOrientVertical(_ sender: Any?) {
        engine.preferences.candidateOrientation = .vertical
        showMenuFeedback("候選視窗：直排", sender: sender)
    }

    @objc private func menuSelectSortWin11(_ sender: Any?) {
        engine.preferences.candidateSortOrder = .win11Frequency
        showMenuFeedback("排序：微軟 Win 11 常用字頻", sender: sender)
    }

    @objc private func menuSelectSortClassicBig5(_ sender: Any?) {
        engine.preferences.candidateSortOrder = .classicBig5
        showMenuFeedback("排序：傳統 Big5 固定排序", sender: sender)
    }

    @objc private func menuSelectCharsetBig5HKSCS(_ sender: Any?) {
        engine.preferences.characterSetMode = .big5AndHKSCS
        showMenuFeedback("字集：繁體 Big5 + 香港常用字", sender: sender)
    }

    @objc private func menuSelectCharsetClassicBig5(_ sender: Any?) {
        engine.preferences.characterSetMode = .classicBig5
        showMenuFeedback("字集：純微軟 Big5 經典字集", sender: sender)
    }

    @objc private func menuSelectCharsetExtended(_ sender: Any?) {
        engine.preferences.characterSetMode = .extendedUnicode
        showMenuFeedback("字集：大字集（Unicode 擴展）", sender: sender)
    }

    @objc private func menuToggleAssociatedPhrases(_ sender: Any?) {
        engine.preferences.enableAssociatedPhrases.toggle()
        if !engine.preferences.enableAssociatedPhrases {
            engine.resetAssociatedPhrases()
            CandidateWindowController.shared.hide()
        }
        let msg = engine.preferences.enableAssociatedPhrases ? "關聯字聯想：開啟" : "關聯字聯想：關閉"
        showMenuFeedback(msg, sender: sender)
    }

    @objc private func menuToggleDynamicLearning(_ sender: Any?) {
        engine.preferences.dynamicFrequencyLearning.toggle()
        let msg = engine.preferences.dynamicFrequencyLearning ? "動態常用字學習：開啟" : "動態常用字學習：關閉"
        showMenuFeedback(msg, sender: sender)
    }

    @objc private func menuResetUserFrequency(_ sender: Any?) {
        engine.userFrequency.reset()
        showMenuFeedback("已重設個人常用字紀錄", sender: sender)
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
        版本：1.2.0
        詞庫條目：\(AppDelegate.sharedTable.totalEntries) 筆（Big5 + HKSCS 香港字 + Unicode 擴展）
        關聯字庫：\(AppDelegate.sharedPhrases.totalPhrases) 條（\(AppDelegate.sharedPhrases.totalPrefixes) 個字首）
        排序模式：\(engine.preferences.candidateSortOrder.displayName)
        視窗排列：\(engine.preferences.candidateOrientation == .horizontal ? "橫排" : "直排")
        已學習字碼：\(engine.userFrequency.learnedCodeCount) 組

        快捷操作：
        • 空白鍵：單字直接出字／多字開啟候選清單及翻頁
        • 1–9 數字鍵：選字／直接插入關聯字（可連續接續）
        • 單按 Shift 鍵：快速切換中／英文模式
        • zx 編碼（如 zxab=，、zxad=。）：微軟標點輸入
        • * 或 z：萬用字元查詢（例：a*a、o*s）
        """
        alert.alertStyle = .informational
        alert.addButton(withTitle: "確定")
        alert.runModal()
    }
}
