// Sample state for documentation images. This executable never starts the app or polls providers.
import AppKit
import MileageCore
import Observation
import SwiftUI

private struct SampleSecrets: SecretStoring {
    func string(for account: String) throws -> String? { nil }
    func set(_ value: String, for account: String) throws {}
    func delete(_ account: String) throws {}
}

/// Only the interface needed by the views. No CLI discovery, saved accounts or network work.
@MainActor
@Observable
final class UsageStore {
    struct AccountState: Identifiable {
        var account: Account
        var snapshot: UsageSnapshot?
        var errorText: String?
        var needsAttention = false
        var isRefreshing = false
        var id: UUID { account.id }
    }

    var states: [AccountState] = []
    var storeProblem: String?
    let accountStore = AccountStore(
        secrets: SampleSecrets(),
        directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    )

    func states(for provider: ProviderID) -> [AccountState] {
        states.filter { $0.account.provider == provider }
    }

    func syncStates() {}
    func refreshAllNow() {}
    func provider(for id: ProviderID) -> (any UsageProvider)? { nil }
}

@MainActor
func sample(_ provider: ProviderID, name: String, source: Account.Source = .oauth,
            remaining: Double = 74, balance: Decimal? = nil) -> UsageStore.AccountState {
    let now = Date()
    let gauges: [QuotaGauge]
    if let balance {
        gauges = [QuotaGauge(label: "balance", kind: .currency(amount: balance, code: "USD"), isPrimary: true)]
    } else {
        gauges = [
            QuotaGauge(label: "5h", kind: .percentUsed(100 - remaining),
                       resetsAt: now.addingTimeInterval(7200), isPrimary: true),
            QuotaGauge(label: "weekly", kind: .percentUsed(45), resetsAt: now.addingTimeInterval(172800)),
        ]
    }
    return UsageStore.AccountState(
        account: Account(provider: provider, source: source, label: name),
        snapshot: UsageSnapshot(gauges: gauges, fetchedAt: now.addingTimeInterval(-60), planLabel: "Pro")
    )
}

@MainActor
func render<V: View>(_ view: V, to url: URL, width: CGFloat, height: CGFloat? = nil) throws {
    let content = view.preferredColorScheme(.light).frame(width: width).background(Color.white)
    let host = NSHostingView(rootView: content)
    host.appearance = NSAppearance(named: .aqua)
    host.frame = NSRect(x: 0, y: 0, width: width, height: height ?? 600)
    host.layoutSubtreeIfNeeded()
    host.frame.size.height = height ?? host.fittingSize.height
    host.layoutSubtreeIfNeeded()

    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
        fatalError("Could not create screenshot for \(url.lastPathComponent)")
    }
    host.cacheDisplay(in: host.bounds, to: bitmap)
    guard let data = bitmap.representation(using: .png, properties: [:]) else {
        fatalError("Could not encode screenshot for \(url.lastPathComponent)")
    }
    try data.write(to: url)
    print("Rendered \(url.lastPathComponent)")
}

let output = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
NSApplication.shared.setActivationPolicy(.prohibited)

let store = UsageStore()
store.states = [
    sample(.claude, name: "Work", remaining: 4),
    sample(.claude, name: "Personal", remaining: 88),
    sample(.codex, name: "Personal", source: .cli, remaining: 43),
    sample(.deepseek, name: "Personal", source: .apiKey, balance: Decimal(string: "18.42")!),
    sample(.openrouter, name: "Personal", source: .apiKey, balance: Decimal(string: "12.80")!),
]
let preferences = Preferences(defaults: UserDefaults(suiteName: "mileage-screenshots-\(UUID().uuidString)")!)
try render(PopoverView(store: store, openAccounts: {}), to: output.appending(path: "usage.png"), width: 380)
try render(AccountsView(store: store, preferences: preferences),
           to: output.appending(path: "accounts.png"), width: 460, height: 650)

let flow = AddAccountFlow(provider: .claude)
flow.phase = .awaitingPaste
try render(AddAccountSheet(flow: flow, store: store, dismiss: {}),
           to: output.appending(path: "connect-claude.png"), width: 456)
