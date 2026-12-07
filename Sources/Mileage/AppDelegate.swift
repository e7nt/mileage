import AppKit
import MileageCore

/// Menu bar utilities have no Dock icon and no main window, so the app is driven directly
/// rather than through a SwiftUI `App` scene.
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItemController: StatusItemController?
    private var store: UsageStore?

    func applicationDidFinishLaunching(_: Notification) {
        EditMenu.install()
        let store = UsageStore()
        self.store = store
        statusItemController = StatusItemController(store: store, preferences: Preferences())
        store.refreshAllNow()
    }

    func applicationWillTerminate(_: Notification) {
        store?.stop()
    }
}
