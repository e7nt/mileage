import Foundation
import MileageCore

/// `--once` polls every account, prints what the menu bar would show, and exits. Useful for
/// diagnosing a provider without a UI, and as a smoke test in CI.
@MainActor
func runOnce() async {
    let store = UsageStore()
    await store.refreshAllAwaiting()

    for summary in store.providerSummaries {
        let states = store.states(for: summary.provider)
        let worst = summary.gauge.map { " → bar shows \($0.compactDisplay)" } ?? ""
        print("\(summary.provider.displayName) (\(states.count) account(s))\(worst)")

        for state in states {
            print("  \(state.account.displayName) [\(state.account.source.rawValue)]")
            for gauge in state.snapshot?.gauges ?? [] {
                let reset = gauge.resetsAt.map { " · \(Formatting.resetPhrase(to: $0))" } ?? ""
                let marker = gauge.isPrimary ? "*" : " "
                switch gauge.kind {
                case .percentUsed:
                    print("    \(marker) \(gauge.label): \(gauge.compactDisplay) left\(reset)")
                case .currency:
                    print("    \(marker) \(gauge.label): \(gauge.compactDisplay)\(reset)")
                }
            }
            if let errorText = state.errorText {
                print("    ! \(errorText)")
            }
        }
    }
}

/// Install, upgrade and uninstall all live in the hosted installer, so there is one copy of
/// that logic and it can be fixed without shipping a new build. MILEAGE_SITE_URL points it at a
/// local server for testing.
func runInstaller(_ command: String) -> Never {
    let installer = Process()
    installer.executableURL = URL(fileURLWithPath: "/bin/sh")
    installer.arguments = [
        "-c",
        "curl -fsSL \"${MILEAGE_SITE_URL:-https://mileage.e7nt.com}/install.sh\" | sh -s -- \(command)",
    ]
    do {
        try installer.run()
    } catch {
        print("mileage: could not start the installer: \(error.localizedDescription)")
        exit(1)
    }
    installer.waitUntilExit()
    exit(installer.terminationStatus)
}
