import AppKit

let arguments = CommandLine.arguments

if arguments.contains("--version") {
    // The installer runs this through a `mileage` symlink, which Bundle.main doesn't follow,
    // so locate the bundle from the real executable (Mileage.app/Contents/MacOS/Mileage).
    let appURL = Bundle.main.executableURL?.resolvingSymlinksInPath()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let version = appURL.flatMap { Bundle(url: $0)?.infoDictionary?["CFBundleShortVersionString"] }
    // Builds outside an app bundle (`swift run`) have no Info.plist.
    print(version as? String ?? "dev")
    exit(0)
}

if arguments.contains("--upgrade") {
    runInstaller("upgrade")
}

if arguments.contains("--uninstall") {
    runInstaller("uninstall")
}

if arguments.contains("--once") {
    await runOnce()
    exit(0)
}

let application = NSApplication.shared
let delegate = AppDelegate()
application.delegate = delegate
// .accessory keeps mileage out of the Dock and the app switcher.
application.setActivationPolicy(.accessory)
application.run()
