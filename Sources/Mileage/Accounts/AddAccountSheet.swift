import MileageCore
import SwiftUI

struct AddAccountSheet: View {
    @Bindable var flow: AddAccountFlow
    let store: UsageStore
    let defaultKey: String
    let dismiss: () -> Void

    private var busy: Bool { flow.phase == .working || flow.phase == .awaitingBrowser }
    private var enteringCode: Bool { flow.provider == .claude && flow.startedClaude }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(flow.title).sheetHeading()
            if !flow.provider.localOnly {
                AccountFields(name: $flow.name, key: $flow.menuBarKey, defaultKey: defaultKey, provider: flow.provider)
                    .disabled(busy)
            }
            VStack(alignment: .leading, spacing: 8) {
                instructions
                if case let .failed(message) = flow.phase {
                    Text(message).foregroundStyle(Formatting.Severity.critical.color)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 20)
            HStack(spacing: 14) {
                if busy { ProgressView().controlSize(.small) }
                Spacer()
                Button("Cancel") {
                    flow.cancelCodex()
                    dismiss()
                }
                .disabled(flow.phase == .working)
                .buttonStyle(SetupButton(width: 84))
                .keyboardShortcut(.cancelAction)
                Button(actionTitle, action: submit)
                    .disabled(busy || (enteringCode && flow.pastedCode.isEmpty)
                              || (flow.provider.usesAPIKey && flow.apiKey.isEmpty))
                    .buttonStyle(SetupButton(width: flow.provider == .grok ? 130 : 100, primary: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .accountSheet()
        .interactiveDismissDisabled(busy)
        .task {
            guard flow.provider.localOnly else { return }
            while !Task.isCancelled {
                do { try store.detectLocal([flow.provider]) } catch {
                    flow.phase = .failed(error.localizedDescription)
                    return
                }
                if !store.states(for: flow.provider).isEmpty { dismiss(); return }
                try? await Task.sleep(for: .seconds(2))
            }
        }
    }

    @ViewBuilder private var instructions: some View {
        switch flow.provider {
        case .claude:
            if enteringCode {
                HStack {
                    Text("Paste the code from Anthropic.")
                    Spacer()
                    Button("Restart sign-in") { flow.startClaude() }.buttonStyle(.link)
                }
                .disabled(busy)
                SecureField("code#state", text: $flow.pastedCode).accountField().disabled(busy)
            } else {
                Text("A name helps distinguish Claude accounts.\nSign In opens Anthropic in your browser.")
            }
        case .codex:
            if flow.phase == .awaitingBrowser {
                Text("Waiting for you to finish signing in with ChatGPT…")
            } else {
                Text("Sign In opens ChatGPT and returns automatically. Close any running codex login first. Both use port \(CodexOAuth.callbackPort).")
            }
        case .antigravity:
            Text("Install the Antigravity CLI, then run agy in Terminal to sign in. Mileage reads the five-hour and weekly limits automatically.")
            Text("Waiting for Antigravity…").foregroundStyle(.secondary).padding(.top, 12)
        case .grok:
            Text("Sign in to Grok Bot. With the same account in agent, Mileage checks usage and free resets automatically. Allow Keychain access if asked.")
            Link("Grok CLI setup", destination: URL(string: "https://docs.grok.com/build/overview")!)
            Text("Waiting for a local sign-in…").foregroundStyle(.secondary).padding(.top, 12)
        case .deepseek, .openrouter:
            SecureField(flow.provider == .openrouter ? "sk-or-…" : "sk-…", text: $flow.apiKey)
                .accountField().disabled(busy)
                .accessibilityLabel("API key")
            Text(flow.provider == .openrouter
                 ? "Use a key from openrouter.ai/settings/keys with permission to read credits."
                 : "Create a key at platform.deepseek.com.")
            Text("Mileage validates the key before saving it to Keychain.").font(.caption)
        }
    }

    private var actionTitle: String {
        if flow.provider == .antigravity { return "Done" }
        if flow.provider == .grok { return "Open Grok Bot" }
        if flow.provider.usesAPIKey { return "Save" }
        return enteringCode ? "Connect" : "Sign In…"
    }

    private func submit() {
        switch flow.provider {
        case .claude where !enteringCode: flow.startClaude()
        case .claude: Task { if await flow.finishClaude(store: store) { dismiss() } }
        case .codex: Task { if await flow.startCodex(store: store) { dismiss() } }
        case .antigravity: dismiss()
        case .grok:
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.anysphere.sand") {
                NSWorkspace.shared.open(url)
            } else {
                flow.phase = .failed("Grok Bot isn’t installed. You can also use the Grok CLI.")
            }
        case .deepseek, .openrouter: Task { if await flow.saveAPIKey(store: store) { dismiss() } }
        }
    }
}
