import Cocoa
import InputMethodKit

/// Application delegate owning the shared Cangjie 3 dictionary, associated phrases table, and IMKServer instance.
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let connectionName = "WinCangjie3_1_Connection"

    private var server: IMKServer?
    static let sharedTable = CangjieTable()
    static let sharedPhrases = PhraseTable()

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadCangjieTable()
        loadPhraseTable()

        guard let bundleID = Bundle.main.bundleIdentifier else {
            NSLog("[WinCangjie3] Missing CFBundleIdentifier in Info.plist")
            return
        }

        server = IMKServer(name: AppDelegate.connectionName, bundleIdentifier: bundleID)
        if server == nil {
            NSLog("[WinCangjie3] Failed to initialize IMKServer for connection: %@", AppDelegate.connectionName)
        } else {
            NSLog(
                "[WinCangjie3] IMKServer started (%d char entries, %d associated phrases)",
                AppDelegate.sharedTable.totalEntries,
                AppDelegate.sharedPhrases.totalPhrases
            )
        }
    }

    private func loadCangjieTable() {
        if let tableURL = Bundle.main.url(forResource: "cangjie3", withExtension: "tsv") {
            do {
                try AppDelegate.sharedTable.load(from: tableURL)
            } catch {
                NSLog("[WinCangjie3] Error loading cangjie3.tsv: %@", error.localizedDescription)
            }
        } else {
            NSLog("[WinCangjie3] cangjie3.tsv not found in app bundle Resources")
        }
    }

    private func loadPhraseTable() {
        if let phrasesURL = Bundle.main.url(forResource: "phrases", withExtension: "tsv") {
            do {
                try AppDelegate.sharedPhrases.load(from: phrasesURL)
            } catch {
                NSLog("[WinCangjie3] Error loading phrases.tsv: %@", error.localizedDescription)
            }
        } else {
            NSLog("[WinCangjie3] phrases.tsv not found in app bundle Resources")
        }
    }
}
