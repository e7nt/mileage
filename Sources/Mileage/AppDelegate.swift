import AppKit
import MileageCore

/// Menu bar utilities have no Dock icon and no main window, so the app is driven directly
/// rather than through a SwiftUI `App` scene.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemController: StatusItemController?
    private var store: UsageStore?

    func applicationDidFinishLaunching(_: Notification) {
        EditMenu.install()
        // UsageStore starts one immediate poll per account, including reset details.
        let store = UsageStore()
        self.store = store
        statusItemController = StatusItemController(store: store, preferences: Preferences())
    }

    // Finder and Spotlight send a reopen event when this menu bar app is already running.
    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        statusItemController?.reopen()
        return false
    }

    func applicationWillTerminate(_: Notification) {
        store?.stop()
    }
}
