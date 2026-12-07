import AppKit
import MileageCore
import SwiftUI

/// Keeps account setup open while the user signs in through a browser.
@MainActor
final class AccountsWindowController {
    private var window: NSWindow?
    private let store: UsageStore
    private let preferences: Preferences

    init(store: UsageStore, preferences: Preferences) {
        self.store = store
        self.preferences = preferences
    }

    func show() {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 460, height: 460),
                styleMask: [.titled, .closable, .miniaturizable],
                backing: .buffered,
                defer: false
            )
            window.title = "Accounts"
            window.isReleasedWhenClosed = false
            window.center()
            window.contentView = NSHostingView(
                rootView: AccountsView(store: store, preferences: preferences)
            )
            self.window = window
        }

        // Bring the window forward; a menu-bar app has no Dock icon.
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }
}
