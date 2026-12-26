import AppKit
import MileageCore
import SwiftUI

struct PopoverView: View {
    let store: UsageStore
    let openAccounts: (ProviderID?) -> Void

    var body: some View {
        // Read the actual time on open. The scheduled tick can be nearly a minute old.
        TimelineView(.everyMinute) { _ in
            let now = Date()
            VStack(spacing: 0) {
                ViewThatFits(in: .vertical) {
                    cards(now: now).fixedSize(horizontal: false, vertical: true)
                    ScrollView { cards(now: now) }
                }
                .frame(maxHeight: 560)
                SectionRule()
                footer
            }
        }
        .frame(width: 380)
        .background(Color.adaptive(0xF1F2F5, 0x1C1C1E))
    }

    private func cards(now: Date) -> some View {
        VStack(spacing: 5) {
            if let problem = store.storeProblem {
                Label(problem, systemImage: "exclamationmark.octagon.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(Formatting.Severity.critical.color)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 14)
            }
            ForEach(ProviderID.allCases) { provider in
                if provider != ProviderID.allCases.first { SectionRule() }
                ProviderSection(provider: provider, states: store.states(for: provider),
                                now: now, openAccounts: openAccounts)
                    .padding(.horizontal, 8)
            }
        }
        .padding(.vertical, 6)
    }

    private var footer: some View {
        ZStack {
            HStack {
                Button("Refresh") { store.refreshAllNow() }
                Spacer()
                Button("Quit") { NSApplication.shared.terminate(nil) }
            }
            Button("Manage Accounts…") { openAccounts(nil) }
        }
        .buttonStyle(FooterButtonStyle())
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
    }
}

private struct SectionRule: View {
    @Environment(\.colorScheme) private var scheme

    private static let light = load("DividerLight")
    private static let dark = load("DividerDark")

    private static func load(_ name: String) -> NSImage? {
        // Older SwiftPM accessors only search beside the executable, outside Contents/Resources.
        let bundle = Bundle.main.url(forResource: "Mileage_Mileage", withExtension: "bundle")
            .flatMap(Bundle.init(url:)) ?? .module
        return bundle.url(forResource: name, withExtension: "svg").flatMap(NSImage.init(contentsOf:))
    }

    var body: some View {
        if let image = scheme == .dark ? Self.dark : Self.light {
            Image(nsImage: image)
                .resizable()
                .frame(width: 380, height: 0.5)
                .accessibilityHidden(true)
        } else {
            Divider()
        }
    }
}

private struct FooterButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(Color.adaptive(0x424750, 0xD1D1D6))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.primary.opacity(configuration.isPressed ? 0.1 : 0))
            .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.adaptive(0xC7CBD1, 0xD1D1D6), lineWidth: 0.5))
            .contentShape(Rectangle())
    }
}

private struct ProviderSection: View {
    let provider: ProviderID
    let states: [UsageStore.AccountState]
    let now: Date
    let openAccounts: (ProviderID?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if states.isEmpty {
                HStack {
                    heading
                    Spacer()
                    Button("Add…") { openAccounts(provider) }
                        .accessibilityLabel("Add \(provider.displayName)")
                        .buttonStyle(.link)
                        .font(.system(size: 11))
                }
                Text(provider.usesAPIKey ? "Add an API key to track credit." : "No account yet.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
            } else {
                if states.count > 1 { heading }
                ForEach(states) { state in
                    AccountRow(state: state, now: now, showsName: states.count > 1)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
        .background(Color.adaptive(0xFFFFFF, 0x2C2C2E), in: RoundedRectangle(cornerRadius: 12))
    }

    private var heading: some View {
        Text(provider.displayName).font(.system(size: 12, weight: .bold))
    }
}

// The header and every gauge share a column boundary, including partial and missing readings.
private enum UsageColumns {
    static let label: CGFloat = 100
    static let meter: CGFloat = 94
    static let value: CGFloat = 67
    static let headerGap: CGFloat = 5
}

private struct AccountRow: View {
    let state: UsageStore.AccountState
    let now: Date
    let showsName: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: UsageColumns.headerGap) {
                HStack(spacing: 6) {
                    Text(showsName ? state.account.displayName : state.account.provider.displayName)
                        .font(.system(size: showsName ? 11 : 12, weight: .bold))
                        .lineLimit(1)
                        .help(state.account.displayName)
                    if showsName, let plan = state.snapshot?.planLabel {
                        Text(plan)
                            .font(.system(size: 8.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.adaptive(0xEDEDED, 0x48484A), in: Capsule())
                    }
                }
                .frame(width: UsageColumns.label - UsageColumns.headerGap, alignment: .leading)
                if let snapshot = state.snapshot {
                    if snapshot.activeResets(at: now).isEmpty {
                        if let explanation = snapshot.missingResetExplanation(for: state.account.provider) {
                            ResetBalanceHelp(explanation: explanation)
                        } else if snapshot.resetInventoryKnown == true {
                            Text("No resets left").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    } else {
                        ResetDetails(snapshot: snapshot, now: now)
                    }
                }
                Spacer(minLength: 0)
                if state.isRefreshing {
                    ProgressView().controlSize(.mini)
                } else if let snapshot = state.snapshot {
                    let age = Formatting.relativeAge(of: snapshot.fetchedAt, from: now)
                    Text(snapshot.isDesktopCache ? "cached \(age)" : "updated \(age)")
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                }
            }
            if state.isRefreshing, state.snapshot == nil,
               state.account.provider == .claude, state.account.source == .cli {
                Text("Checking Claude Code. If macOS asks, allow Keychain access to show usage.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.isRefreshing, state.snapshot == nil, state.account.provider == .grok {
                Text("Checking Grok Bot. If macOS asks, allow access to the agent login for live usage.")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let snapshot = state.snapshot {
                ForEach(snapshot.gauges) { gauge in
                    GaugeRow(gauge: gauge, now: now)
                }
                if snapshot.needsCacheRefresh(at: now) {
                    Label(snapshot.cacheNotice ?? "Grok Bot’s weekly reading is cached. Open Settings → Usage to update it.",
                          systemImage: "clock.arrow.circlepath")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let error = state.errorText {
                Label(error, systemImage: state.needsAttention ? "exclamationmark.triangle.fill" : "clock.arrow.circlepath")
                    .font(.system(size: 10))
                    .foregroundStyle(state.needsAttention ? Formatting.Severity.critical.color : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ResetBalanceHelp: View {
    let explanation: String
    @ViewState private var presented = false

    var body: some View {
        Button { presented.toggle() } label: {
            HStack(spacing: 3) {
                Text("Reset count unknown")
                Image(systemName: "info.circle")
            }
            .font(.system(size: 9))
            .foregroundStyle(.secondary)
        }
        .buttonStyle(.plain)
        .help(explanation)
        .accessibilityHint(explanation)
        .popover(isPresented: $presented) {
            Text(explanation)
                .font(.system(size: 12))
                .frame(width: 240, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
        }
    }
}

struct ResetDetails: View {
    let snapshot: UsageSnapshot
    let now: Date
    @ViewState private var presented = false

    var body: some View {
        if let badge = snapshot.resetBadge(at: now) {
            let grants = snapshot.activeResets(at: now)
            let urgent = grants.contains { $0.expiresSoon(from: now) }
            Button { presented.toggle() } label: {
                HStack(spacing: 3) {
                    Text(badge).lineLimit(1).minimumScaleFactor(0.85)
                    if urgent {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .accessibilityLabel("Expires within 48 hours")
                    }
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(Color.adaptive(0x9A5B00, 0xFFC66D))
            }
            .buttonStyle(.plain)
            .help(grants.map(\.expiryDescription).joined(separator: "\n"))
            .popover(isPresented: $presented) {
                ResetExpiryList(grants: grants, now: now)
            }
        }
    }
}

struct ResetExpiryList: View {
    let grants: [UsageResetGrant]
    let now: Date

    var body: some View {
        ViewThatFits(in: .vertical) {
            details.fixedSize(horizontal: false, vertical: true)
            ScrollView { details }
        }
        .frame(width: 275)
        .frame(maxHeight: 300)
        .padding(14)
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(grants.indices, id: \.self) { index in
                let grant = grants[index]
                if index > 0 { Divider() }
                Text(grant.expiryDescription).font(.system(size: 13, weight: .semibold))
                if let label = grant.label {
                    Text(label).foregroundStyle(.secondary)
                }
                if grant.expiresSoon(from: now) {
                    Label("Expires within 48 hours", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Color.adaptive(0x9A5B00, 0xFFC66D))
                }
                if grant.usableNow == false {
                    Text("Not currently usable").foregroundStyle(.secondary)
                }
            }
        }
        .font(.system(size: 11))
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct GaugeRow: View {
    let gauge: QuotaGauge
    let now: Date

    var body: some View {
        HStack(spacing: 0) {
            Text(gauge.label)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .frame(width: UsageColumns.label, alignment: .leading)
                .help(gauge.label)

            if let remaining = gauge.remainingPercent {
                GeometryReader { proxy in
                    Capsule().fill(Color.adaptive(0xD9D9D9, 0x535358))
                        .overlay(alignment: .leading) {
                            Capsule().fill(gauge.severity().meterColor)
                                .frame(width: proxy.size.width * min(remaining, 100) / 100)
                        }
                }
                .frame(width: UsageColumns.meter, height: 10)
                .accessibilityHidden(true)
            } else {
                Color.clear.frame(width: UsageColumns.meter, height: 1)
            }
            Text(valueText)
                .fontWeight(.bold)
                .foregroundStyle(gauge.severity().valueColor)
                .padding(.leading, 9)
                .monospacedDigit()
                .frame(width: gauge.remainingPercent == nil ? nil : UsageColumns.value, alignment: .leading)
            if let reset = gauge.resetsAt {
                Text(Formatting.resetPhrase(to: reset, from: now))
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .help(reset.formatted())
            } else if gauge.remainingPercent != nil {
                Text("—")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .help("The provider didn’t report a renewal time for this window.")
                    .accessibilityLabel("Renewal time not reported")
            } else {
                Spacer(minLength: 0)
            }
        }
        .font(.system(size: 10))
        .lineLimit(1)
        .minimumScaleFactor(0.85)
        .accessibilityElement(children: .combine)
    }

    private var valueText: String {
        switch gauge.kind {
        case .percentUsed: "\(gauge.compactDisplay) left"
        case let .currency(amount, code): Formatting.currency(amount, code: code)
        }
    }
}
