import AppKit
import MileageCore
import SwiftUI

/// Keeps account setup open while the user signs in through a browser.
@MainActor
final class AccountsWindowController {
    private var window: NSWindow?
    private let store: UsageStore
    private let preferences: Preferences
    private let navigation = AccountNavigation()

    init(store: UsageStore, preferences: Preferences) {
        self.store = store
        self.preferences = preferences
    }

    var isOpen: Bool {
        window?.isVisible == true || window?.isMiniaturized == true
    }

    func show(provider: ProviderID? = nil) {
        if window == nil {
            let window = NSWindow(
                contentRect: NSRect(x: 0, y: 0, width: 746, height: 581),
                styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView],
                backing: .buffered,
                defer: false
            )
            window.title = "Mileage Accounts"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isOpaque = false
            window.backgroundColor = .clear
            window.isReleasedWhenClosed = false

            window.contentView = NSHostingView(
                rootView: AccountsView(store: store, preferences: preferences, navigation: navigation) { [weak window] in
                    window?.performClose(nil)
                }
            )
            window.center()
            self.window = window
        }

        // Bring the window forward; a menu-bar app has no Dock icon.
        NSApp.activate(ignoringOtherApps: true)
        if window?.isMiniaturized == true { window?.deminiaturize(nil) }
        window?.makeKeyAndOrderFront(nil)
        if let provider { navigation.open(provider) }
    }
}
