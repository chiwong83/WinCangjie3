import XCTest
@testable import WinCangjie3Core

final class WinCangjie3CoreTests: XCTestCase {
    private var table: CangjieTable!
    private var prefs: WinCangjiePreferences!
    private var engine: CangjieEngine!

    override func setUp() {
        super.setUp()
        table = CangjieTable()
        let sampleTSV = """
        # Test subset of Microsoft Windows Cangjie 3
        a\t日\t0
        a\t曰\t0
        ohs\t作\t0
        mwyl\t面\t0
        hi\t么\t0
        hi\t鬼\t0
        goru\t起\t0
        bu\t目\t0
        bu\t冚\t1
        raiu\t嘅\t1
        rohf\t喺\t1
        zxab\t，\t0
        zxad\t。\t0
        """
        table.load(tsvContent: sampleTSV)
        let suiteName = "WinCangjie3Tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        prefs = WinCangjiePreferences(defaults: defaults)
        prefs.characterSetMode = .big5AndHKSCS
        engine = CangjieEngine(table: table, preferences: prefs)
    }

    func testSingleCandidateCommitsImmediatelyOnSpace() {
        // 作 = ohs (Microsoft Windows CJ3)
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

    func testMultiCandidateSelectionAndAutoCommitOnNextRadical() {
        // hi -> 1. 么, 2. 鬼 (exact Windows CJ3 order)
        _ = engine.processKey(KeyInput(characters: "h", keyCode: 4))
        _ = engine.processKey(KeyInput(characters: "i", keyCode: 34))
        let spaceRes = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = spaceRes {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["么", "鬼"])
        } else {
            XCTFail("Expected candidate list")
        }

        // Pressing '2' commits 鬼
        let pick2 = engine.processKey(KeyInput(characters: "2", keyCode: 19))
        if case .handled(let effect) = pick2 {
            XCTAssertEqual(effect.commitText, "鬼")
        } else {
            XCTFail("Expected commit of 2nd candidate")
        }

        // Typing next radical while candidate list is open auto-commits #1 (日) and starts new char
        _ = engine.processKey(KeyInput(characters: "a", keyCode: 0))
        _ = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        let nextRadical = engine.processKey(KeyInput(characters: "o", keyCode: 31))
        if case .handled(let effect) = nextRadical {
            XCTAssertEqual(effect.commitText, "日")
            XCTAssertEqual(effect.preeditText, "人")
        } else {
            XCTFail("Expected auto-commit + start next char")
        }
    }

    func testClassicBig5ModeVsHKSCSMode() {
        // In Big5+HKSCS mode, `bu` has 2 candidates: 目, 冚
        _ = engine.processKey(KeyInput(characters: "b", keyCode: 11))
        _ = engine.processKey(KeyInput(characters: "u", keyCode: 32))
        let resHK = engine.processKey(KeyInput(characters: " ", keyCode: VirtualKeyCode.space))
        if case .handled(let effect) = resHK {
            XCTAssertEqual(effect.candidatePresentation?.pageCandidates.map(\.character), ["目", "冚"])
        } else {
            XCTFail("Expected 2 candidates in Big5+HKSCS mode")
        }

        // In Classic Big5 mode, `bu` has only 目 -> commits immediately on Space!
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
}
