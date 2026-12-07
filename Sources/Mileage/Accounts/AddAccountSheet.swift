import MileageCore
import SwiftUI

struct AddAccountSheet: View {
    let flow: AddAccountFlow
    let store: UsageStore
    let dismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(flow.title)
                .font(.headline)

            TextField("Name (optional)", text: Bindable(flow).name)
                .textFieldStyle(.roundedBorder)
            Text("Claude does not report which account is which, so a name is the only way to tell several apart.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
                .opacity(flow.provider == .claude ? 1 : 0)

            content

            if case let .failed(message) = flow.phase {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(Formatting.Severity.critical.color)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button("Cancel") {
                    flow.cancelCodex()
                    dismiss()
                }
            }
        }
        .padding(18)
        .frame(width: 420)
    }

    @ViewBuilder
    private var content: some View {
        switch flow.provider {
        case .claude: claude
        case .codex: codex
        case .deepseek, .openrouter: apiKeyForm
        }
    }

    private var claude: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Open Anthropic sign-in…") { flow.startClaude() }

            if flow.phase == .awaitingPaste || isPasteReady {
                Text("Sign in, then paste the code the page gives you:")
                    .font(.caption)
                TextField("code#state", text: Bindable(flow).pastedCode)
                    .textFieldStyle(.roundedBorder)
                Button("Connect") {
                    Task { if await flow.finishClaude(store: store) { dismiss() } }
                }
                .disabled(flow.pastedCode.isEmpty || flow.phase == .working)
            }
        }
    }

    private var isPasteReady: Bool {
        if case .failed = flow.phase { return true }
        return false
    }

    private var codex: some View {
        VStack(alignment: .leading, spacing: 10) {
            switch flow.phase {
            case .awaitingBrowser:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Waiting for the browser to finish sign-in…")
                        .font(.caption)
                }
            case .working:
                ProgressView().controlSize(.small)
            default:
                Button("Sign in with ChatGPT…") {
                    Task { if await flow.startCodex(store: store) { dismiss() } }
                }
                Text("Opens your browser and returns automatically. Close any running `codex login` first — both use port \(CodexOAuth.callbackPort).")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    private var apiKeyForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            SecureField(keyPlaceholder, text: Bindable(flow).apiKey)
                .textFieldStyle(.roundedBorder)
            Text("\(keyOrigin) Stored in your Keychain and validated before saving.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
            Button("Save") {
                Task { if await flow.saveAPIKey(store: store) { dismiss() } }
            }
            .disabled(flow.apiKey.isEmpty || flow.phase == .working)
        }
    }

    private var keyPlaceholder: String {
        switch flow.provider {
        case .openrouter: "sk-or-…"
        default: "sk-…"
        }
    }

    private var keyOrigin: String {
        switch flow.provider {
        case .openrouter:
            "Create one at openrouter.ai/settings/keys, allowed to read your credits."
        default:
            "Create one at platform.deepseek.com."
        }
    }
}
