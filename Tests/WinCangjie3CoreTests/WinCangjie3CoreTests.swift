import XCTest
@testable import WinCangjie3Core

final class WinCangjie3CoreTests: XCTestCase {
    private var table: CangjieTable!
    private var prefs: WinCangjiePreferences!
    private var userFreq: UserFrequencyStore!
    private var engine: CangjieEngine!

    override func setUp() {
        super.setUp()
        table = CangjieTable()
        let sampleTSV = """
        # Test subset of Microsoft Windows Cangjie 3 (code\tchar\ttier\tfreq)
        a\t日\t0\t1917852
        a\t曰\t0\t6925
        ohs\t作\t0\t500000
        mwyl\t面\t0\t500000
        hi\t么\t0\t354
        hi\t鬼\t0\t381868
        okr\t佑\t0\t7586
        okr\t知\t0\t2594784
        goru\t起\t0\t500000
        bu\t目\t0\t500000
        bu\t冚\t1\t5000
        raiu\t嘅\t1\t900000
        rohf\t喺\t1\t800000
        zxab\t，\t0\t0
        zxad\t。\t0\t0
        """
        table.load(tsvContent: sampleTSV)
        let suiteName = "WinCangjie3Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        prefs = WinCangjiePreferences(defaults: defaults)
        prefs.characterSetMode = .big5AndHKSCS
        prefs.candidateSortOrder = .win11Frequency
        prefs.dynamicFrequencyLearning = true
        userFreq = UserFrequencyStore(storageURL: nil)
        engine = CangjieEngine(table: table, preferences: prefs, userFrequency: userFreq)
    }

    func testSingleCandidateCommitsImmediatelyOnSpace() {
        _ = engine.processKey(KeyInput(characters: "o", keyCode: 31))
        _ = engine.processKey(KeyInput(characters: "h", keyCode: 4))
        let r3 = engine.processKey(KeyInput(characters: "s", keyCode: 1))
        if case .handled(let effect) = r3 {
            XCTAssertEqual(effect.preeditText, "人竹尸")
        } else {
            XCTFail("Expected handled radical input")
        }

        let spaceRes = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = spaceRes {
            XCTAssertEqual(effect.commitText, "作")
            XCTAssertEqual(effect.preeditText, "")
            XCTAssertNil(effect.candidatePresentation)
        } else {
            XCTFail("Expected immediate commit on Space")
        }
    }

    func testWin11FrequencyOrderVsClassicBig5Order() {
        // Win 11 default: 鬼 comes before 么; 知 comes before 佑
        _ = engine.processKey(KeyInput(characters: "h", keyCode: 4))
        _ = engine.processKey(KeyInput(characters: "i", keyCode: 34))
        let resWin11 = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resWin11 {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["鬼", "么"])
        } else {
            XCTFail("Expected candidate list")
        }

        // Classic Big5 mode: 么 comes before 鬼
        engine.resetComposition()
        prefs.candidateSortOrder = .classicBig5
        _ = engine.processKey(KeyInput(characters: "h", keyCode: 4))
        _ = engine.processKey(KeyInput(characters: "i", keyCode: 34))
        let resClassic = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resClassic {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["么", "鬼"])
        } else {
            XCTFail("Expected classic Big5 candidate list")
        }
    }

    func testDynamicFrequencyLearningPromotesSelectedCandidate() {
        // Initially `okr` -> ["知", "佑"]
        _ = engine.processKey(KeyInput(characters: "o", keyCode: 31))
        _ = engine.processKey(KeyInput(characters: "k", keyCode: 40))
        _ = engine.processKey(KeyInput(characters: "r", keyCode: 15))
        _ = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))

        // User picks #2 ("佑")
        let pick2 = engine.processKey(KeyInput(characters: "2", keyCode: 19))
        if case .handled(let effect) = pick2 {
            XCTAssertEqual(effect.commitText, "佑")
        } else {
            XCTFail("Expected commit of 佑")
        }

        // Next time typing `okr`, learned candidate "佑" rises to #1!
        _ = engine.processKey(KeyInput(characters: "o", keyCode: 31))
        _ = engine.processKey(KeyInput(characters: "k", keyCode: 40))
        _ = engine.processKey(KeyInput(characters: "r", keyCode: 15))
        let resNext = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resNext {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["佑", "知"])
        } else {
            XCTFail("Expected learned candidate 佑 promoted to #1")
        }
    }

    func testClassicBig5ModeVsHKSCSMode() {
        _ = engine.processKey(KeyInput(characters: "b", keyCode: 11))
        _ = engine.processKey(KeyInput(characters: "u", keyCode: 32))
        let resHK = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resHK {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["目", "冚"])
        } else {
            XCTFail("Expected 2 candidates in Big5+HKSCS mode")
        }

        engine.resetComposition()
        prefs.characterSetMode = .classicBig5
        _ = engine.processKey(KeyInput(characters: "b", keyCode: 11))
        _ = engine.processKey(KeyInput(characters: "u", keyCode: 32))
        let resClassic = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resClassic {
            XCTAssertEqual(effect.commitText, "目")
            XCTAssertNil(effect.candidatePresentation)
        } else {
            XCTFail("Expected instant commit in Classic Big5 mode")
        }
    }

    func testWindowsZXPunctuation() {
        for ch in ["z", "x", "a", "b"] {
            _ = engine.processKey(KeyInput(characters: ch, keyCode: 0))
        }
        let res = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = res {
            XCTAssertEqual(effect.commitText, "，")
        } else {
            XCTFail("Expected full-width comma from zxab")
        }
    }

    func testWildcardLookup() {
        for ch in ["o", "*", "s"] {
            _ = engine.processKey(KeyInput(characters: ch, keyCode: 0))
        }
        let res = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = res {
            XCTAssertEqual(effect.commitText, "作")
        } else {
            XCTFail("Expected wildcard o*s to match 作")
        }
    }

    func testAssociatedPhrasesAndNonBlockingTyping() {
        let phrases = PhraseTable()
        phrases.load(tsvContent: "作\t品,業,為\n品\t質,牌\n")
        let assocEngine = CangjieEngine(table: table, preferences: prefs, userFrequency: userFreq, phraseTable: phrases)

        // Commit 作 (ohs + Space) -> should open non-blocking 關聯 bar
        for ch in ["o", "h", "s"] {
            _ = assocEngine.processKey(KeyInput(characters: ch, keyCode: 0))
        }
        let spaceRes = assocEngine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = spaceRes {
            XCTAssertEqual(effect.commitText, "作")
            XCTAssertEqual(effect.candidatePresentation?.isAssociatedPhrase, true)
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["品", "業", "為"])
        } else {
            XCTFail("Expected associated phrases after committing 作")
        }

        // Pressing '1' inserts 品 and chains to 品's associated phrases!
        let pick1 = assocEngine.processKey(KeyInput(characters: "1", keyCode: 18))
        if case .handled(let effect) = pick1 {
            XCTAssertEqual(effect.commitText, "品")
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["質", "牌"])
        } else {
            XCTFail("Expected chained associated phrases after selecting 品")
        }

        // Typing Return (without touching arrows) dismisses bar and passes through newline
        let ret = assocEngine.processKey(KeyInput(characters: "\r", keyCode: VirtualKeyCode.returnKey))
        XCTAssertEqual(ret, .ignored)
        XCTAssertFalse(assocEngine.isSelectingAssociatedPhrases)
    }
}
