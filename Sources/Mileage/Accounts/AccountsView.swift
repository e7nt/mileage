import MileageCore
import Observation
import SwiftUI

@MainActor
@Observable
final class AccountNavigation {
    var provider: ProviderID?
    var showPreferences = false
    private var pending: ProviderID?

    // Keep any partially filled sign-in form intact when a second Add is requested.
    func open(_ service: ProviderID) {
        guard provider != service else { return }
        if provider != nil || showPreferences {
            pending = service
        } else {
            provider = service
        }
    }

    func sheetClosed() {
        guard let pending else { return }
        self.pending = nil
        provider = pending
    }
}

struct AccountsView: View {
    let store: UsageStore
    let preferences: Preferences
    @Bindable var navigation = AccountNavigation()
    var close: () -> Void = {}

    @ViewState private var glyphRevision = 0

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text("Set up Mileage")
                    .font(.system(size: 26, weight: .semibold))
                Text("Keep an eye on usage and balances from your menu bar.")
                    .padding(.top, 13)
                Text("Connect accounts")
                    .fontWeight(.semibold)
                    .padding(.top, 34)
                VStack(spacing: 0) {
                    ForEach(ProviderID.allCases) { service in
                        providerRow(service)
                    }
                }
                .id(glyphRevision)
                .padding(.horizontal, 28)
                .padding(.vertical, 12)
                .background(Color.adaptive(0xFFFFFF, 0x333335), in: RoundedRectangle(cornerRadius: 12))
                .padding(.top, 16)
                Text("Manage your accounts and customize their menu bar keys.\nCLI credentials are read-only. API keys are stored in Keychain.")
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .padding(.top, 11)
            }
            .padding(.horizontal, 75)
            .padding(.top, 33)
            .padding(.bottom, 14)

            Divider()
            HStack(spacing: 12) {
                Button("Menu Bar…") { navigation.showPreferences = true }
                    .buttonStyle(SetupButton(width: 101))
                Spacer()
                if store.states.isEmpty {
                    Button("Set Up Later", action: close)
                        .buttonStyle(SetupButton(width: 101))
                        .keyboardShortcut(.cancelAction)
                }
                Button("Done", action: close)
                    .buttonStyle(SetupButton(primary: true))
                    .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 13))
            .padding(.horizontal, 49)
            .padding(.vertical, 16)
        }
        .font(.system(size: 14))
        .frame(width: 746)
        .background(Color.adaptive(0xF5F5F7, 0x252526))
        .sheet(item: $navigation.provider, onDismiss: navigation.sheetClosed) { service in
            ProviderSheet(store: store, provider: service, defaultKey: preferences.barGlyph(for: service))
        }
        .sheet(isPresented: $navigation.showPreferences, onDismiss: {
            glyphRevision += 1
            navigation.sheetClosed()
        }) {
            VStack(alignment: .leading, spacing: 16) {
                MenuBarSection(preferences: preferences)
                Divider()
                Text("Default menu bar keys").font(.headline)
                ForEach(ProviderID.allCases) { service in
                    HStack {
                        Text(service.displayName)
                        Spacer()
                        GlyphField(provider: service, preferences: preferences)
                    }
                }
                HStack {
                    Spacer()
                    Button("Done") { navigation.showPreferences = false }
                        .buttonStyle(SetupButton(primary: true))
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(28)
            .frame(width: 430)
        }
    }

    private func providerRow(_ service: ProviderID) -> some View {
        let accounts = store.states(for: service)
        let summary = accounts.map { state in
            let key = state.account.menuBarKey ?? preferences.barGlyph(for: service)
            return "\(state.account.displayName) (\(key))"
        }.joined(separator: ", ")
        return HStack(spacing: 0) {
            Text(service.displayName)
                .fontWeight(.semibold)
                .frame(width: 173, alignment: .leading)
            if accounts.isEmpty {
                switch service {
                case .antigravity: Text("Usage · agy CLI")
                case .grok: Text("Usage · Grok Bot or CLI")
                default: Text(service.usesAPIKey ? "Balance · API key" : "Usage · Sign in")
                }
            } else {
                Text(summary).lineLimit(1).help(summary)
                if accounts.count == 1, let snapshot = accounts.first?.snapshot {
                    TimelineView(.everyMinute) { _ in
                        let now = Date()
                        ResetDetails(snapshot: snapshot, now: now)
                            .padding(.leading, 10)
                    }
                }
            }
            Spacer(minLength: 10)
            Button(accounts.isEmpty ? "Add…" : "Manage") { navigation.open(service) }
                .buttonStyle(SetupButton(width: 72))
                .accessibilityLabel("\(accounts.isEmpty ? "Add" : "Manage") \(service.displayName) accounts")
        }
        .frame(height: 46)
    }
}

struct SetupButton: ButtonStyle {
    var width: CGFloat = 100
    var primary = false
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: width, height: 28)
            .foregroundStyle(primary ? Color.white : Color.primary)
            .background(primary ? Color.accentColor : Color.adaptive(0xECECEE, 0x515154),
                        in: RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .opacity(enabled ? (configuration.isPressed ? 0.65 : 1) : 0.5)
    }
}

/// Local state keeps the controls in sync with UserDefaults-backed preferences.
private struct MenuBarSection: View {
    let preferences: Preferences

    @ViewState private var detail: Preferences.BarDetail = .tightest

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Menu bar")
                .font(.headline)

            Picker("", selection: $detail) {
                ForEach(Preferences.BarDetail.allCases, id: \.self) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            Text(detail.explanation)
                .font(.caption)
                .foregroundStyle(.secondary)

            Text("Everything is always in the popover — this only decides how much is worth the menu bar's width.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { detail = preferences.barDetail }
        .onChange(of: detail) { _, new in preferences.barDetail = new }
    }
}

/// An empty label uses the provider default.
private struct GlyphField: View {
    let provider: ProviderID
    let preferences: Preferences

    @ViewState private var text = ""

    var body: some View {
        TextField(provider.defaultBarGlyph, text: $text)
            .textFieldStyle(.roundedBorder)
            .font(.system(size: 12, weight: .medium))
            .multilineTextAlignment(.center)
            .frame(width: 46)
            .help("Shown in the menu bar. Leave blank for \"\(provider.defaultBarGlyph)\".")
            .onAppear { text = preferences.customBarGlyph(for: provider) }
            .onChange(of: text) { _, new in
                preferences.setBarGlyph(new, for: provider)
                // Reflect the length cap back into the field rather than silently truncating.
                let stored = preferences.customBarGlyph(for: provider)
                if stored != new.trimmingCharacters(in: .whitespacesAndNewlines) {
                    text = stored
                }
            }
    }
}
