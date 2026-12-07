import MileageCore
import SwiftUI

struct AccountEditorRow: View {
    let store: UsageStore
    let state: UsageStore.AccountState

    @State private var draftLabel = ""
    @State private var isEditing = false
    @State private var saveFailure: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            row
            if let saveFailure {
                Text(saveFailure)
                    .font(.caption2)
                    .foregroundStyle(Formatting.Severity.critical.color)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var row: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(statusColor)
                .frame(width: 7, height: 7)

            if isEditing {
                TextField("Name", text: $draftLabel)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(commit)
                Button("Save", action: commit)
                    .controlSize(.small)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(state.account.displayName)
                        .font(.system(size: 12))
                    Text(subtitle)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Rename") {
                    draftLabel = state.account.label ?? ""
                    isEditing = true
                }
                .controlSize(.small)

                Button("Remove", role: .destructive, action: remove)
                    .controlSize(.small)
            }
        }
        .padding(8)
        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 6))
    }

    private func commit() {
        do {
            try store.accountStore.rename(state.id, to: draftLabel)
            store.syncStates()
            isEditing = false
            saveFailure = nil
        } catch {
            // Keep the draft visible so the user can retry.
            saveFailure = error.localizedDescription
        }
    }

    private func remove() {
        do {
            try store.accountStore.remove(state.id)
            store.syncStates()
            saveFailure = nil
        } catch {
            saveFailure = error.localizedDescription
        }
    }

    private var subtitle: String {
        switch state.account.source {
        case .cli:
            "read from the CLI · mileage never modifies it"
        case .oauth:
            state.errorText ?? "signed in to mileage"
        case .apiKey:
            state.errorText ?? "API key in Keychain"
        }
    }

    private var statusColor: Color {
        if state.needsAttention { return Formatting.Severity.critical.color }
        return state.snapshot == nil ? .secondary : Formatting.Severity.healthy.color
    }
}
