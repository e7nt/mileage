import MileageCore
import SwiftUI

struct AccountsView: View {
    let store: UsageStore
    let preferences: Preferences

    @State private var flow: AddAccountFlow?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                MenuBarSection(preferences: preferences)
                Divider()
                ForEach(ProviderID.allCases) { provider in
                    providerSection(provider)
                }
            }
            .padding(18)
        }
        .frame(minWidth: 460, minHeight: 460)
        .sheet(item: $flow) { flow in
            AddAccountSheet(flow: flow, store: store) { self.flow = nil }
        }
    }

    private func providerSection(_ provider: ProviderID) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                GlyphField(provider: provider, preferences: preferences)
                Text(provider.displayName)
                    .font(.headline)
                Spacer()
                Button(provider.usesAPIKey ? "Add key…" : "Add account…") {
                    flow = AddAccountFlow(provider: provider)
                }
                .controlSize(.small)
            }

            let accounts = store.states(for: provider)
            if accounts.isEmpty {
                Text("None yet.")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            } else {
                ForEach(accounts) { state in
                    AccountEditorRow(store: store, state: state)
                }
            }
        }
    }
}

/// Local state keeps the controls in sync with UserDefaults-backed preferences.
private struct MenuBarSection: View {
    let preferences: Preferences

    @State private var detail: Preferences.BarDetail = .tightest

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

    @State private var text = ""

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
