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
    func detectLocal(_ providers: [ProviderID]) throws {}
    func refreshAllNow() {}
    func provider(for id: ProviderID) -> (any UsageProvider)? { nil }
}

@MainActor
func sample(_ provider: ProviderID, name: String, key: String? = nil, source: Account.Source = .oauth,
            remaining: Double = 74, balance: Decimal? = nil, grants: [UsageResetGrant] = []) -> UsageStore.AccountState {
    let now = Date()
    let gauges: [QuotaGauge]
    if let balance {
        gauges = [QuotaGauge(label: "balance", kind: .currency(amount: balance, code: "USD"), isPrimary: true)]
    } else if provider == .antigravity {
        gauges = [
            QuotaGauge(label: "Gemini weekly", kind: .percentUsed(12), resetsAt: now.addingTimeInterval(86400), isPrimary: true),
            QuotaGauge(label: "Gemini 5h", kind: .percentUsed(8), resetsAt: now.addingTimeInterval(7200)),
            QuotaGauge(label: "Claude/GPT weekly", kind: .percentUsed(0)),
            QuotaGauge(label: "Claude/GPT 5h", kind: .percentUsed(0)),
        ]
    } else if provider == .grok {
        gauges = [QuotaGauge(label: "weekly", kind: .percentUsed(100 - remaining),
                             resetsAt: now.addingTimeInterval(432000), isPrimary: true)]
    } else {
        gauges = [
            QuotaGauge(label: "5h", kind: .percentUsed(100 - remaining),
                       resetsAt: now.addingTimeInterval(7200), isPrimary: true),
            QuotaGauge(label: "weekly", kind: .percentUsed(45), resetsAt: now.addingTimeInterval(172800)),
        ]
    }
    return UsageStore.AccountState(
        account: Account(provider: provider, source: source, label: name, menuBarKey: key),
        snapshot: UsageSnapshot(gauges: gauges, fetchedAt: now.addingTimeInterval(-60), planLabel: "Pro", resetGrants: grants, resetInventoryKnown: provider == .antigravity ? false : nil)
    )
}

@MainActor
func render<V: View>(_ view: V, to url: URL, width: CGFloat, dark: Bool = false) throws {
    let content = view
        .background {
            // Offscreen windows have no desktop to sample. Provide a neutral backdrop
            // for the transparent views without capturing anything on the user's Mac.
            LinearGradient(colors: dark ? [Color(red: 0.17, green: 0.21, blue: 0.29), Color(white: 0.15)]
                                        : [Color(red: 0.89, green: 0.93, blue: 0.99), Color(white: 0.97)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .environment(\.colorScheme, dark ? .dark : .light)
        .frame(width: width)
        .fixedSize(horizontal: false, vertical: true)
    let host = NSHostingView(rootView: content)
    host.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
    let size = NSSize(width: width, height: host.fittingSize.height.rounded(.up))
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                          styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = host.appearance
    window.contentView = host
    defer { window.contentView = nil }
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

let now = Date()
let upcoming = UsageResetGrant(count: 1, expiresAt: now.addingTimeInterval(36 * 3600))
let later = UsageResetGrant(count: 2, expiresAt: now.addingTimeInterval(10 * 86400))
let store = UsageStore()
store.states = [
    sample(.claude, name: "Work", key: "W", remaining: 4, grants: [upcoming, later]),
    sample(.claude, name: "Personal", key: "P", remaining: 88),
    sample(.codex, name: "Personal", source: .cli, remaining: 30,
           grants: [UsageResetGrant(count: 1, expiresAt: upcoming.expiresAt, usableNow: false)]),
    sample(.antigravity, name: "Antigravity CLI", source: .cli),
    sample(.grok, name: "Personal", source: .cli, remaining: 86, grants: [later]),
    sample(.deepseek, name: "Personal", source: .apiKey, balance: Decimal(string: "18.42")!),
    sample(.openrouter, name: "Personal", source: .apiKey, balance: Decimal(string: "12.80")!),
]
let preferences = Preferences(defaults: UserDefaults(suiteName: "mileage-screenshots-\(UUID().uuidString)")!)
// The app uses real window controls. Reproduce the title bar only for offscreen captures.
@MainActor
func setup(_ store: UsageStore) -> some View {
    VStack(spacing: 0) {
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: 32)
            .overlay(alignment: .leading) {
                HStack(spacing: 8) {
                    ForEach(["Close", "Minimize", "Zoom"], id: \.self) { action in
                        let url = Bundle.module.url(forResource: "WindowControl" + action, withExtension: "svg")!
                        Image(nsImage: NSImage(contentsOf: url)!)
                            .resizable().frame(width: 12, height: 11)
                    }
                }
                .padding(.leading, 23)
            }
        AccountsView(store: store, preferences: preferences)
    }
}

for dark in [false, true] {
    let suffix = dark ? "-dark.png" : ".png"
    try render(PopoverView(store: store, openAccounts: { _ in }),
               to: output.appending(path: "usage" + suffix), width: 380, dark: dark)
    let setupStore = UsageStore()
    if dark { setupStore.states = store.states(for: .claude) }
    try render(setup(setupStore), to: output.appending(path: "accounts" + suffix), width: 746, dark: dark)
}

try render(ResetExpiryList(grants: [upcoming, later], now: now),
           to: output.appending(path: "reset-expiry.png"), width: 303)

let flow = AddAccountFlow(provider: .claude)
flow.name = "Work"
flow.menuBarKey = "W"
try render(AddAccountSheet(flow: flow, store: store, defaultKey: "C", dismiss: {}),
           to: output.appending(path: "connect-claude.png"), width: 494)
try render(ProviderSheet(store: store, provider: .claude, defaultKey: "C"),
           to: output.appending(path: "manage-claude.png"), width: 494)
try render(EditAccountSheet(store: store, account: store.states[0].account, defaultKey: "C", dismiss: {}),
           to: output.appending(path: "edit-claude.png"), width: 494)

// Exercise the same sizing negotiation as the menu bar host. A long list must
// scroll inside the popover, keeping the footer on screen.
let crowded = UsageStore()
crowded.states = (1...16).map { sample(.claude, name: "Long account name number \($0)") }
let crowdedHost = NSHostingController(rootView: PopoverView(store: crowded, openAccounts: { _ in }))
let crowdedSize = crowdedHost.view.fittingSize
print("Long account list: \(crowdedSize)")
// The wordmark and actions stay pinned around a scrollable 530-point body.
precondition(crowdedSize.width == 380 && (580...640).contains(crowdedSize.height))
precondition(MileageBrand.wordmark?.isValid == true && MileageBrand.reverse?.isValid == true)
precondition(MileageBrand.appIcon?.isValid == true && MileageBrand.menuIcon?.isTemplate == true)
