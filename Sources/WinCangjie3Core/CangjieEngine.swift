import Foundation

/// Platform-independent keyboard input abstraction for unit testing & macOS IMK bridging.
public struct KeyInput {
    public let characters: String
    public let keyCode: UInt16
    public let hasCommand: Bool
    public let hasControl: Bool
    public let hasOption: Bool
    public let hasShift: Bool
    public let hasCapsLock: Bool

    public init(
        characters: String,
        keyCode: UInt16,
        hasCommand: Bool = false,
        hasControl: Bool = false,
        hasOption: Bool = false,
        hasShift: Bool = false,
        hasCapsLock: Bool = false
    ) {
        self.characters = characters
        self.keyCode = keyCode
        self.hasCommand = hasCommand
        self.hasControl = hasControl
        self.hasOption = hasOption
        self.hasShift = hasShift
        self.hasCapsLock = hasCapsLock
    }
}

/// Standard macOS virtual key codes used by the engine.
public enum VirtualKeyCode {
    public static let returnKey: UInt16 = 36
    public static let tab: UInt16 = 48
    public static let space: UInt16 = 49
    public static let backspace: UInt16 = 51
    public static let escape: UInt16 = 53
    public static let enterNumpad: UInt16 = 76
    public static let pageUp: UInt16 = 116
    public static let pageDown: UInt16 = 121
    public static let leftArrow: UInt16 = 123
    public static let rightArrow: UInt16 = 124
    public static let downArrow: UInt16 = 125
    public static let upArrow: UInt16 = 126
}

/// Snapshot passed to the UI to render the floating candidate window.
public struct CandidatePresentation: Equatable {
    public let badgeText: String
    public let radicals: String
    public let rawCode: String
    public let isWildcard: Bool
    public let isAssociatedPhrase: Bool
    public let pageCandidates: [CangjieCandidate]
    public let selectedIndexInPage: Int
    public let currentPage: Int       // 0-based
    public let totalPages: Int
    public let totalCandidates: Int
    public let showCodeHints: Bool

    public init(
        badgeText: String = "倉3",
        radicals: String,
        rawCode: String,
        isWildcard: Bool,
        isAssociatedPhrase: Bool = false,
        pageCandidates: [CangjieCandidate],
        selectedIndexInPage: Int,
        currentPage: Int,
        totalPages: Int,
        totalCandidates: Int,
        showCodeHints: Bool
    ) {
        self.badgeText = badgeText
        self.radicals = radicals
        self.rawCode = rawCode
        self.isWildcard = isWildcard
        self.isAssociatedPhrase = isAssociatedPhrase
        self.pageCandidates = pageCandidates
        self.selectedIndexInPage = selectedIndexInPage
        self.currentPage = currentPage
        self.totalPages = totalPages
        self.totalCandidates = totalCandidates
        self.showCodeHints = showCodeHints
    }
}

/// Outcome of processing a single key event.
public struct EngineEffect: Equatable {
    public var commitText: String?
    public var preeditText: String
    public var beep: Bool
    public var candidatePresentation: CandidatePresentation?
    public var hudMessage: String?

    public init(
        commitText: String? = nil,
        preeditText: String = "",
        beep: Bool = false,
        candidatePresentation: CandidatePresentation? = nil,
        hudMessage: String? = nil
    ) {
        self.commitText = commitText
        self.preeditText = preeditText
        self.beep = beep
        self.candidatePresentation = candidatePresentation
        self.hudMessage = hudMessage
    }
}

public enum EngineResult: Equatable {
    case ignored
    case handled(EngineEffect)
}

/// Core Microsoft Windows Cangjie 3rd Generation input method engine.
public final class CangjieEngine {
    public let table: CangjieTable
    public let preferences: WinCangjiePreferences
    public let userFrequency: UserFrequencyStore
    public let phraseTable: PhraseTable?

    public private(set) var inputMode: InputMode = .chinese
    public private(set) var buffer: String = ""
    public private(set) var candidates: [CangjieCandidate] = []
    public private(set) var isSelectingCandidates: Bool = false
    public private(set) var selectedIndex: Int = 0 // global index into `candidates`

    // Non-blocking associated phrases (關聯字) state
    public private(set) var associatedPrefix: String = ""
    public private(set) var associatedPhrases: [String] = []
    public private(set) var isSelectingAssociatedPhrases: Bool = false
    public private(set) var associatedSelectedIndex: Int = 0
    private var associatedSelectionTouched: Bool = false

    private let maxCodeLength = 5
    private var doubleQuoteOpen: Bool = true
    private var singleQuoteOpen: Bool = true

    public init(
        table: CangjieTable,
        preferences: WinCangjiePreferences = .shared,
        userFrequency: UserFrequencyStore = .shared,
        phraseTable: PhraseTable? = nil
    ) {
        self.table = table
        self.preferences = preferences
        self.userFrequency = userFrequency
        self.phraseTable = phraseTable
    }

    public var isComposing: Bool {
        !buffer.isEmpty || isSelectingCandidates
    }

    public var isShowingCandidates: Bool {
        isSelectingCandidates || isSelectingAssociatedPhrases
    }

    public var currentPreedit: String {
        CangjieKeyMap.displayRadicals(for: buffer)
    }

    /// Toggle between Chinese (Cangjie 3) and direct English input (typically via single-tap Shift).
    public func toggleInputMode() -> EngineEffect {
        var committed: String? = nil
        if isSelectingCandidates, let current = currentSelectedCandidate {
            committed = current.character
            recordLearnedSelection(current)
        }
        resetComposition()
        resetAssociatedPhrases()
        inputMode = (inputMode == .chinese) ? .english : .chinese
        return EngineEffect(
            commitText: committed,
            preeditText: "",
            beep: false,
            candidatePresentation: nil,
            hudMessage: inputMode.hudLabel
        )
    }

    /// Explicitly switch input mode.
    public func setInputMode(_ mode: InputMode) -> EngineEffect {
        guard mode != inputMode else {
            return EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation())
        }
        return toggleInputMode()
    }

    /// Commit any pending composition (called when switching apps or clicking elsewhere).
    public func commitPending() -> EngineEffect {
        var committed: String? = nil
        if isSelectingCandidates, let current = currentSelectedCandidate {
            committed = current.character
            recordLearnedSelection(current)
        } else if !buffer.isEmpty {
            let matches = queryBuffer()
            if let first = matches.first {
                committed = first.character
            }
        }
        resetComposition()
        resetAssociatedPhrases()
        return EngineEffect(commitText: committed, preeditText: "", beep: false, candidatePresentation: nil)
    }

    /// Clear composition state without committing.
    public func resetComposition() {
        buffer = ""
        candidates = []
        isSelectingCandidates = false
        selectedIndex = 0
    }

    /// Clear non-blocking associated phrase suggestions.
    public func resetAssociatedPhrases() {
        associatedPrefix = ""
        associatedPhrases = []
        isSelectingAssociatedPhrases = false
        associatedSelectedIndex = 0
        associatedSelectionTouched = false
    }

    /// Handle clicking a candidate or associated phrase by its 0-based index within the current page.
    public func selectCandidateInCurrentPage(at indexInPage: Int) -> EngineEffect? {
        let pageSize = preferences.candidatePageSize
        if isSelectingAssociatedPhrases {
            let currentPage = associatedSelectedIndex / pageSize
            let globalIndex = currentPage * pageSize + indexInPage
            guard globalIndex >= 0 && globalIndex < associatedPhrases.count else { return nil }
            let suffix = associatedPhrases[globalIndex]
            return makeCommitEffect(text: suffix, allowAssociated: true)
        }
        guard isSelectingCandidates else { return nil }
        let currentPage = selectedIndex / pageSize
        let globalIndex = currentPage * pageSize + indexInPage
        guard globalIndex >= 0 && globalIndex < candidates.count else { return nil }
        let candidate = candidates[globalIndex]
        recordLearnedSelection(candidate)
        resetComposition()
        return makeCommitEffect(text: candidate.character, allowAssociated: true)
    }

    /// Main key event entry point.
    public func processKey(_ key: KeyInput) -> EngineResult {
        // Never intercept Command shortcuts (Cmd+C, Cmd+V, Cmd+Space, etc.)
        if key.hasCommand {
            resetAssociatedPhrases()
            return .ignored
        }

        // Ctrl+Alt+punctuation or Ctrl+punctuation quick full-width punctuation (Windows habit)
        if key.hasControl && !key.hasCommand {
            resetAssociatedPhrases()
            if let quick = WindowsPunctuation.ctrlQuickPunctuation[key.characters], !isComposing {
                return .handled(EngineEffect(commitText: quick))
            }
            // Let other Control shortcuts (like Ctrl+Space, Ctrl+A, Ctrl+C in Terminal) pass through
            return .ignored
        }

        if key.hasOption {
            resetAssociatedPhrases()
            return .ignored
        }

        // English direct input mode (or Caps Lock active while not composing, matching Windows ChangJie)
        if inputMode == .english || (key.hasCapsLock && !isComposing) {
            resetAssociatedPhrases()
            if preferences.fullWidthAlphanumeric,
               let ch = key.characters.first,
               let ascii = ch.asciiValue,
               ascii >= 0x21 && ascii <= 0x7E {
                return .handled(EngineEffect(commitText: WindowsPunctuation.toFullWidthCharacter(key.characters)))
            }
            return .ignored
        }

        // --- Non-blocking Associated Phrases (關聯字) Mode ---
        if isSelectingAssociatedPhrases && !isComposing {
            if let assocResult = handleAssociatedPhraseKey(key) {
                return assocResult
            }
            // Any other key (letters, Space, Backspace, Return if untouched, punctuation)
            // dismisses the bar cleanly and flows directly into normal typing!
            resetAssociatedPhrases()
        }

        // --- Chinese (Windows Cangjie 3) Mode ---

        // 1. Escape cancels composition / candidate list
        if key.keyCode == VirtualKeyCode.escape {
            guard isComposing else { return .ignored }
            resetComposition()
            return .handled(EngineEffect(preeditText: "", candidatePresentation: nil))
        }

        // 2. Backspace deletes last radical (and closes candidate window if open)
        if key.keyCode == VirtualKeyCode.backspace {
            guard isComposing else { return .ignored }
            if isSelectingCandidates {
                isSelectingCandidates = false
                candidates = []
                selectedIndex = 0
            }
            if !buffer.isEmpty {
                buffer.removeLast()
            }
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: nil))
        }

        // 3. Space key — the heart of Microsoft Windows Cangjie 3
        if key.keyCode == VirtualKeyCode.space {
            return handleSpace()
        }

        // 4. Enter / Return
        if key.keyCode == VirtualKeyCode.returnKey || key.keyCode == VirtualKeyCode.enterNumpad {
            return handleReturn()
        }

        // 5. Navigation & paging when candidate window is open
        if isSelectingCandidates {
            if let navResult = handleCandidateNavigation(key) {
                return navResult
            }
        }

        // 6. Number keys 1–9 select candidate when candidate window is open
        if let digit = digitValue(of: key.characters), digit >= 1 && digit <= 9 {
            if isSelectingCandidates {
                return handleCandidateDigitSelection(digit)
            }
            if !buffer.isEmpty {
                // Classic Windows ChangJie: pressing a digit while still composing beeps
                return .handled(EngineEffect(preeditText: currentPreedit, beep: true, candidatePresentation: nil))
            }
            if preferences.fullWidthAlphanumeric {
                return .handled(EngineEffect(commitText: WindowsPunctuation.toFullWidthCharacter(key.characters)))
            }
            return .ignored
        }

        // 7. Cangjie radical letters (a–z) and wildcard `*`
        if let ch = key.characters.first, key.characters.count == 1 {
            let lower = Character(ch.lowercased())

            // Uppercase letter with Shift held while idle -> output English capital directly (handy Windows/Mac hybrid!)
            // Note: Only if Shift is actively held while pressing A-Z and not currently composing.
            if key.hasShift && ch.isUppercase && !isComposing {
                return .ignored
            }

            if CangjieKeyMap.isCangjieLetter(lower) {
                return handleRadicalInput(lower)
            }

            if ch == "*" && preferences.enableWildcard {
                return handleWildcardInput()
            }
        }

        // 8. Punctuation when idle or composing
        if !key.characters.isEmpty {
            if isSelectingCandidates {
                // Commit currently highlighted candidate + punctuation
                if let current = currentSelectedCandidate {
                    recordLearnedSelection(current)
                }
                let chosen = currentSelectedCandidate?.character ?? ""
                resetComposition()
                let punct = mappedPunctuation(for: key.characters) ?? key.characters
                return .handled(EngineEffect(commitText: chosen + punct, preeditText: "", candidatePresentation: nil))
            }
            if !buffer.isEmpty {
                // Composing: invalid key beeps
                return .handled(EngineEffect(preeditText: currentPreedit, beep: true, candidatePresentation: nil))
            }
            if let punct = mappedPunctuation(for: key.characters) {
                return .handled(EngineEffect(commitText: punct))
            }
        }

        return .ignored
    }

    // MARK: - Private Handlers

    private var currentSelectedCandidate: CangjieCandidate? {
        guard selectedIndex >= 0 && selectedIndex < candidates.count else { return nil }
        return candidates[selectedIndex]
    }

    private func recordLearnedSelection(_ candidate: CangjieCandidate) {
        guard preferences.dynamicFrequencyLearning, candidates.count > 1 else { return }
        userFrequency.recordSelection(code: candidate.code, character: candidate.character)
    }

    private func handleRadicalInput(_ letter: Character) -> EngineResult {
        var autoCommitted: String? = nil

        // Classic Windows Cangjie 3 flow: typing the next radical while candidate list is open
        // automatically commits the currently highlighted candidate (default #1) and begins the next char!
        if isSelectingCandidates {
            if let current = currentSelectedCandidate {
                autoCommitted = current.character
                recordLearnedSelection(current)
            }
            resetComposition()
        }

        // Enforce 5-radical maximum (Windows ChangJie limit)
        if buffer.count >= maxCodeLength {
            return .handled(EngineEffect(
                commitText: autoCommitted,
                preeditText: currentPreedit,
                beep: true,
                candidatePresentation: nil
            ))
        }

        buffer.append(letter)
        return .handled(EngineEffect(
            commitText: autoCommitted,
            preeditText: currentPreedit,
            beep: false,
            candidatePresentation: nil
        ))
    }

    private func handleWildcardInput() -> EngineResult {
        var autoCommitted: String? = nil
        if isSelectingCandidates {
            if let current = currentSelectedCandidate {
                autoCommitted = current.character
                recordLearnedSelection(current)
            }
            resetComposition()
        }
        if buffer.count >= maxCodeLength {
            return .handled(EngineEffect(
                commitText: autoCommitted,
                preeditText: currentPreedit,
                beep: true,
                candidatePresentation: nil
            ))
        }
        buffer.append("*")
        return .handled(EngineEffect(
            commitText: autoCommitted,
            preeditText: currentPreedit,
            beep: false,
            candidatePresentation: nil
        ))
    }

    private func handleSpace() -> EngineResult {
        // Empty buffer: pass through regular space (or full-width space if full-width alphanumeric enabled)
        if !isComposing {
            if preferences.fullWidthAlphanumeric {
                return .handled(EngineEffect(commitText: "\u{3000}"))
            }
            return .ignored
        }

        // If candidate window is already open:
        if isSelectingCandidates {
            let pageSize = preferences.candidatePageSize
            let totalPages = max(1, (candidates.count + pageSize - 1) / pageSize)

            switch preferences.spaceCandidateBehavior {
            case .nextPage:
                if totalPages > 1 {
                    let currentPage = selectedIndex / pageSize
                    let nextPage = (currentPage + 1) % totalPages
                    selectedIndex = nextPage * pageSize
                    return .handled(EngineEffect(
                        preeditText: currentPreedit,
                        beep: false,
                        candidatePresentation: makeCandidatePresentation()
                    ))
                } else {
                    if let current = currentSelectedCandidate {
                        recordLearnedSelection(current)
                    }
                    let chosen = currentSelectedCandidate?.character ?? ""
                    resetComposition()
                    return .handled(makeCommitEffect(text: chosen, allowAssociated: !chosen.isEmpty))
                }

            case .commitSelected:
                if let current = currentSelectedCandidate {
                    recordLearnedSelection(current)
                }
                let chosen = currentSelectedCandidate?.character ?? ""
                resetComposition()
                return .handled(makeCommitEffect(text: chosen, allowAssociated: !chosen.isEmpty))
            }
        }

        // Special case: bare "*" + Space outputs literal asterisk
        if buffer == "*" {
            resetComposition()
            let out = (preferences.punctuationMode == .fullWidth) ? "＊" : "*"
            return .handled(EngineEffect(commitText: out, preeditText: "", candidatePresentation: nil))
        }

        // Look up candidates for current buffer
        let matches = queryBuffer()
        if matches.isEmpty {
            // Classic Microsoft Windows ChangJie: invalid code beeps and optionally clears buffer
            if preferences.autoClearOnInvalidCode {
                resetComposition()
            }
            return .handled(EngineEffect(preeditText: currentPreedit, beep: true, candidatePresentation: nil))
        }

        if matches.count == 1 {
            // Signature Windows ChangJie instant commit when only 1 candidate matches!
            let chosen = matches[0].character
            let isPunct = matches[0].code.hasPrefix("zx")
            resetComposition()
            return .handled(makeCommitEffect(text: chosen, allowAssociated: !isPunct))
        }

        // Multiple candidates -> open floating candidate window
        candidates = matches
        selectedIndex = 0
        isSelectingCandidates = true
        return .handled(EngineEffect(
            preeditText: currentPreedit,
            beep: false,
            candidatePresentation: makeCandidatePresentation()
        ))
    }

    private func handleReturn() -> EngineResult {
        guard isComposing else { return .ignored }

        if isSelectingCandidates {
            if let current = currentSelectedCandidate {
                recordLearnedSelection(current)
            }
            let chosen = currentSelectedCandidate?.character ?? ""
            resetComposition()
            return .handled(makeCommitEffect(text: chosen, allowAssociated: !chosen.isEmpty))
        }

        // While composing without candidate list: commit exact first match if valid, else commit raw buffer
        let matches = queryBuffer()
        if let first = matches.first {
            let isPunct = first.code.hasPrefix("zx")
            resetComposition()
            return .handled(makeCommitEffect(text: first.character, allowAssociated: !isPunct))
        } else {
            let raw = buffer
            resetComposition()
            return .handled(EngineEffect(commitText: raw, preeditText: "", beep: false, candidatePresentation: nil))
        }
    }

    private func handleCandidateDigitSelection(_ digit: Int) -> EngineResult {
        let pageSize = preferences.candidatePageSize
        let currentPage = selectedIndex / pageSize
        let targetIndex = currentPage * pageSize + (digit - 1)

        guard targetIndex < candidates.count else {
            return .handled(EngineEffect(
                preeditText: currentPreedit,
                beep: true,
                candidatePresentation: makeCandidatePresentation()
            ))
        }

        let candidate = candidates[targetIndex]
        recordLearnedSelection(candidate)
        resetComposition()
        return .handled(makeCommitEffect(text: candidate.character, allowAssociated: true))
    }

    private func handleCandidateNavigation(_ key: KeyInput) -> EngineResult? {
        let pageSize = preferences.candidatePageSize
        let total = candidates.count
        guard total > 0 else { return nil }
        let totalPages = max(1, (total + pageSize - 1) / pageSize)
        let currentPage = selectedIndex / pageSize

        switch key.keyCode {
        case VirtualKeyCode.rightArrow, VirtualKeyCode.downArrow:
            selectedIndex = (selectedIndex + 1) % total
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))

        case VirtualKeyCode.leftArrow, VirtualKeyCode.upArrow:
            selectedIndex = (selectedIndex - 1 + total) % total
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))

        case VirtualKeyCode.pageDown:
            let nextPage = (currentPage + 1) % totalPages
            selectedIndex = nextPage * pageSize
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))

        case VirtualKeyCode.pageUp:
            let prevPage = (currentPage - 1 + totalPages) % totalPages
            selectedIndex = prevPage * pageSize
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))

        default:
            break
        }

        // Classic Windows & Mac paging shortcuts while candidate window is open:
        // '>' / '=' / '.' -> next page; '<' / '-' / ',' -> prev page
        switch key.characters {
        case ">", "=", ".":
            let nextPage = (currentPage + 1) % totalPages
            selectedIndex = nextPage * pageSize
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))
        case "<", "-", ",":
            let prevPage = (currentPage - 1 + totalPages) % totalPages
            selectedIndex = prevPage * pageSize
            return .handled(EngineEffect(preeditText: currentPreedit, candidatePresentation: makeCandidatePresentation()))
        default:
            return nil
        }
    }

    private func queryBuffer() -> [CangjieCandidate] {
        let maxTier = preferences.characterSetMode.rawValue
        let sortOrder = preferences.candidateSortOrder
        let uf = preferences.dynamicFrequencyLearning ? userFrequency : nil
        let isWildcard = isWildcardBuffer(buffer)
        if isWildcard && preferences.enableWildcard {
            return table.lookupWildcard(pattern: buffer, maxTier: maxTier, sortOrder: sortOrder)
        }
        return table.lookup(code: buffer, maxTier: maxTier, sortOrder: sortOrder, userFrequency: uf)
    }

    private func isWildcardBuffer(_ code: String) -> Bool {
        if code.contains("*") { return true }
        // `zx...` is Windows full-width punctuation, not wildcard;
        // any other `z` acts as a single-radical wildcard (matching macOS & modern CJ users).
        if code.contains("z") && !code.hasPrefix("zx") {
            return true
        }
        return false
    }

    private func makeCandidatePresentation() -> CandidatePresentation? {
        guard isSelectingCandidates, !candidates.isEmpty else { return nil }
        let pageSize = preferences.candidatePageSize
        let totalPages = max(1, (candidates.count + pageSize - 1) / pageSize)
        let currentPage = selectedIndex / pageSize
        let start = currentPage * pageSize
        let end = min(start + pageSize, candidates.count)
        let pageSlice = Array(candidates[start..<end])
        let idxInPage = selectedIndex - start

        return CandidatePresentation(
            badgeText: "倉3",
            radicals: currentPreedit,
            rawCode: buffer,
            isWildcard: isWildcardBuffer(buffer),
            isAssociatedPhrase: false,
            pageCandidates: pageSlice,
            selectedIndexInPage: idxInPage,
            currentPage: currentPage,
            totalPages: totalPages,
            totalCandidates: candidates.count,
            showCodeHints: preferences.showCodeHint && isWildcardBuffer(buffer)
        )
    }

    // MARK: - Associated Phrases (關聯字)

    private func makeCommitEffect(text: String, allowAssociated: Bool) -> EngineEffect {
        guard allowAssociated,
              preferences.enableAssociatedPhrases,
              let phrases = phraseTable?.lookup(after: text),
              !phrases.isEmpty,
              let lastChar = text.last else {
            resetAssociatedPhrases()
            return EngineEffect(commitText: text, preeditText: "", beep: false, candidatePresentation: nil)
        }

        associatedPrefix = String(lastChar)
        associatedPhrases = phrases
        associatedSelectedIndex = 0
        associatedSelectionTouched = false
        isSelectingAssociatedPhrases = true

        return EngineEffect(
            commitText: text,
            preeditText: "",
            beep: false,
            candidatePresentation: makeAssociatedPresentation()
        )
    }

    private func handleAssociatedPhraseKey(_ key: KeyInput) -> EngineResult? {
        let pageSize = preferences.candidatePageSize
        let total = associatedPhrases.count
        guard total > 0 else {
            resetAssociatedPhrases()
            return nil
        }
        let totalPages = max(1, (total + pageSize - 1) / pageSize)
        let currentPage = associatedSelectedIndex / pageSize

        // Escape dismisses associated phrase bar without passing Esc to app
        if key.keyCode == VirtualKeyCode.escape {
            resetAssociatedPhrases()
            return .handled(EngineEffect(preeditText: "", candidatePresentation: nil))
        }

        // Digits 1–9 immediately insert the associated phrase & chain next predictions
        if let digit = digitValue(of: key.characters), digit >= 1 && digit <= 9 {
            let targetIndex = currentPage * pageSize + (digit - 1)
            if targetIndex < total {
                let suffix = associatedPhrases[targetIndex]
                return .handled(makeCommitEffect(text: suffix, allowAssociated: true))
            }
            return .handled(EngineEffect(
                preeditText: "",
                beep: true,
                candidatePresentation: makeAssociatedPresentation()
            ))
        }

        // Arrow navigation selects within associated phrase bar
        switch key.keyCode {
        case VirtualKeyCode.rightArrow, VirtualKeyCode.downArrow:
            associatedSelectionTouched = true
            associatedSelectedIndex = (associatedSelectedIndex + 1) % total
            return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))

        case VirtualKeyCode.leftArrow, VirtualKeyCode.upArrow:
            associatedSelectionTouched = true
            associatedSelectedIndex = (associatedSelectedIndex - 1 + total) % total
            return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))

        case VirtualKeyCode.pageDown:
            associatedSelectionTouched = true
            let nextPage = (currentPage + 1) % totalPages
            associatedSelectedIndex = nextPage * pageSize
            return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))

        case VirtualKeyCode.pageUp:
            associatedSelectionTouched = true
            let prevPage = (currentPage - 1 + totalPages) % totalPages
            associatedSelectedIndex = prevPage * pageSize
            return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))

        case VirtualKeyCode.returnKey, VirtualKeyCode.enterNumpad:
            // Only intercept Enter if user actively highlighted an associated word;
            // otherwise dismiss bar and let Enter insert a normal newline!
            if associatedSelectionTouched {
                let suffix = associatedPhrases[associatedSelectedIndex]
                return .handled(makeCommitEffect(text: suffix, allowAssociated: true))
            }
            return nil

        default:
            break
        }

        // Paging shortcuts (`>`/`=` next page, `<`/`-` prev page) when multiple pages exist
        if totalPages > 1 {
            switch key.characters {
            case ">", "=":
                associatedSelectionTouched = true
                let nextPage = (currentPage + 1) % totalPages
                associatedSelectedIndex = nextPage * pageSize
                return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))
            case "<", "-":
                associatedSelectionTouched = true
                let prevPage = (currentPage - 1 + totalPages) % totalPages
                associatedSelectedIndex = prevPage * pageSize
                return .handled(EngineEffect(preeditText: "", candidatePresentation: makeAssociatedPresentation()))
            default:
                break
            }
        }

        // Everything else (letters, Space, Backspace, punctuation) dismisses bar and proceeds normally
        return nil
    }

    private func makeAssociatedPresentation() -> CandidatePresentation? {
        guard isSelectingAssociatedPhrases, !associatedPhrases.isEmpty else { return nil }
        let pageSize = preferences.candidatePageSize
        let totalPages = max(1, (associatedPhrases.count + pageSize - 1) / pageSize)
        let currentPage = associatedSelectedIndex / pageSize
        let start = currentPage * pageSize
        let end = min(start + pageSize, associatedPhrases.count)
        let pageSlice = associatedPhrases[start..<end].map {
            CangjieCandidate(character: $0, code: "", tier: 0)
        }
        let idxInPage = associatedSelectedIndex - start

        return CandidatePresentation(
            badgeText: "關聯",
            radicals: associatedPrefix,
            rawCode: "",
            isWildcard: false,
            isAssociatedPhrase: true,
            pageCandidates: pageSlice,
            selectedIndexInPage: associatedSelectionTouched ? idxInPage : -1,
            currentPage: currentPage,
            totalPages: totalPages,
            totalCandidates: associatedPhrases.count,
            showCodeHints: false
        )
    }

    private func digitValue(of str: String) -> Int? {
        guard str.count == 1, let ch = str.first, ch >= "0" && ch <= "9" else { return nil }
        return Int(String(ch))
    }

    private func mappedPunctuation(for str: String) -> String? {
        guard preferences.punctuationMode == .fullWidth else { return nil }
        if str == "\"" {
            let out = doubleQuoteOpen ? "「" : "」"
            doubleQuoteOpen.toggle()
            return out
        }
        if str == "'" {
            let out = singleQuoteOpen ? "『" : "』"
            singleQuoteOpen.toggle()
            return out
        }
        return WindowsPunctuation.directFullWidth[str]
    }
}
