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
                HStack(spacing: 12) {
                    if let icon = MileageBrand.appIcon {
                        Image(nsImage: icon)
                            .resizable()
                            .frame(width: 76, height: 76)
                            .accessibilityHidden(true)
                            .padding(.leading, -7)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(store.states.isEmpty ? "Set up Mileage" : "Mileage accounts")
                            .font(.system(size: 24, weight: .semibold))
                        Text(store.states.isEmpty
                             ? "Connect an account to track usage from your menu bar."
                             : "Manage sign-ins and customize your menu bar keys.")
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Button("Menu Bar…", systemImage: "menubar.rectangle") { navigation.showPreferences = true }
                        .windowButton()
                }
                VStack(spacing: 0) {
                    ForEach(ProviderID.allCases) { service in
                        if service != ProviderID.allCases.first { Divider() }
                        providerRow(service)
                    }
                }
                .id(glyphRevision)
                .padding(.horizontal, 18)
                .padding(.vertical, 4)
                .background(.background.opacity(0.36), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.separator, lineWidth: 0.5))
                .padding(.top, 16)
            }
            .padding(.horizontal, 36)
            .padding(.top, 10)

            HStack(spacing: 12) {
                Label("Mileage reads CLI sign-ins and stores API keys in Keychain.", systemImage: "lock")
                    .foregroundStyle(.secondary)
                    .font(.callout)
                Spacer()
                if store.states.isEmpty {
                    Button("Set Up Later", action: close)
                        .windowButton()
                        .keyboardShortcut(.cancelAction)
                } else {
                    Button("Done", action: close)
                        .windowButton(primary: true)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .font(.system(size: 13))
            .padding(.horizontal, 36)
            .padding(.vertical, 16)
        }
        .font(.system(size: 14))
        .frame(width: 746)
        .background { SetupBackdrop().ignoresSafeArea() }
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
                        .windowButton(primary: true)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .padding(28)
            .frame(width: 430)
            .presentationBackground(.regularMaterial)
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
                Group {
                    switch service {
                    case .antigravity: Text("Usage · agy CLI")
                    case .grok: Text("Usage · Grok Bot or CLI")
                    default: Text(service.usesAPIKey ? "Balance · API key" : "Usage · Sign in")
                    }
                }
                .foregroundStyle(.secondary)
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
            Button {
                navigation.open(service)
            } label: {
                Text(accounts.isEmpty ? "Add…" : "Manage").frame(minWidth: 54)
            }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .accessibilityLabel("\(accounts.isEmpty ? "Add" : "Manage") \(service.displayName) accounts")
        }
        .frame(height: 50)
    }
}

/// Local state keeps the controls in sync with UserDefaults-backed preferences.
private struct MenuBarSection: View {
    let preferences: Preferences

    @ViewState private var detail: Preferences.BarDetail = .tightest

    private var sampleValues: String {
        switch detail {
        case .tightest: "C 55%·   X 84%"
        case .perAccount: "W 55%   P 72%   X 84%"
        case .everything: "W 55%|80%   P 72%|90%   X 84%|96%"
        case .iconOnly: ""
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Menu bar")
                .font(.title2.weight(.semibold))

            Picker("", selection: $detail) {
                ForEach(Preferences.BarDetail.allCases, id: \.self) { option in
                    Text(option.displayName).tag(option)
                }
            }
            .pickerStyle(.radioGroup)
            .labelsHidden()

            Text(detail.explanation)
                .fixedSize(horizontal: false, vertical: true)
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Text("Example").font(.callout).foregroundStyle(.secondary)
                Spacer()
                MenuBarExample(values: sampleValues)
            }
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
