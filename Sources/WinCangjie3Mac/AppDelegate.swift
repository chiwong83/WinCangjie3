import Cocoa
import InputMethodKit

/// Application delegate owning the shared Cangjie 3 dictionary and IMKServer instance.
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let connectionName = "WinCangjie3_1_Connection"

    private var server: IMKServer?
    static let sharedTable = CangjieTable()

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadCangjieTable()

        guard let bundleID = Bundle.main.bundleIdentifier else {
            NSLog("[WinCangjie3] Missing CFBundleIdentifier in Info.plist")
            return
        }

        server = IMKServer(name: AppDelegate.connectionName, bundleIdentifier: bundleID)
        if server == nil {
            NSLog("[WinCangjie3] Failed to initialize IMKServer for connection: %@", AppDelegate.connectionName)
        } else {
            NSLog("[WinCangjie3] IMKServer started (%d entries loaded)", AppDelegate.sharedTable.totalEntries)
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
}
