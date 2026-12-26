import AppKit
import MileageCore
import Observation

/// Handles provider sign-in, validation and saving for the add-account sheet.
@MainActor
@Observable
final class AddAccountFlow: Identifiable {
    enum Phase: Equatable {
        case start
        /// Claude redirects to a page we do not control, so the user pastes the code back.
        case awaitingPaste
        /// Codex redirects to loopback, so mileage just waits.
        case awaitingBrowser
        case working
        case failed(String)
    }

    let id = UUID()
    let provider: ProviderID
    var phase: Phase = .start
    var name = ""
    var menuBarKey = ""
    var pastedCode = ""
    private(set) var startedClaude = false
    var apiKey = ""

    private var pkce = PKCE()
    private var callbackServer: LoopbackCallbackServer?

    init(provider: ProviderID) {
        self.provider = provider
    }

    var title: String {
        "Add \(provider.displayName) \(provider.usesAPIKey ? "key" : "account")"
    }

    // MARK: Claude

    func startClaude() {
        startedClaude = true
        pastedCode = ""
        pkce = PKCE()
        phase = .awaitingPaste
        NSWorkspace.shared.open(ClaudeOAuth.authorizationURL(pkce: pkce))
    }

    func finishClaude(store: UsageStore) async -> Bool {
        phase = .working
        do {
            let tokens = try await ClaudeOAuth.exchange(pastedCode: pastedCode, pkce: pkce)
            try store.accountStore.add(
                Account(provider: .claude, source: .oauth, label: trimmedName, menuBarKey: menuBarKey),
                tokens: tokens
            )
            store.syncStates()
            return true
        } catch {
            phase = .failed(message(for: error))
            return false
        }
    }

    // MARK: Codex

    func startCodex(store: UsageStore) async -> Bool {
        pkce = PKCE()
        let state = PKCE().verifier

        let server: LoopbackCallbackServer
        do {
            server = try LoopbackCallbackServer(
                port: CodexOAuth.callbackPort,
                path: "/auth/callback"
            )
        } catch {
            phase = .failed(message(for: error))
            return false
        }
        callbackServer = server
        phase = .awaitingBrowser

        NSWorkspace.shared.open(CodexOAuth.authorizationURL(pkce: pkce, state: state))

        do {
            let code = try await CodexOAuth.awaitCallback(state: state, server: server)
            phase = .working
            let tokens = try await CodexOAuth.exchange(code: code, pkce: pkce)
            try store.accountStore.add(
                Account(provider: .codex, source: .oauth, label: trimmedName, menuBarKey: menuBarKey),
                tokens: tokens
            )
            store.syncStates()
            return true
        } catch {
            phase = .failed(message(for: error))
            return false
        }
    }

    func cancelCodex() {
        callbackServer?.cancel()
        callbackServer = nil
        phase = .start
    }

    // MARK: API key providers

    func saveAPIKey(store: UsageStore) async -> Bool {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            phase = .failed("Enter an API key")
            return false
        }
        guard let client = store.provider(for: provider) else {
            phase = .failed("\(provider.displayName) does not take an API key")
            return false
        }
        phase = .working
        do {
            // Validate before storing so a bad key fails here, not silently at the next poll.
            _ = try await client.fetch(credential: .apiKey(key))
            _ = try store.accountStore.addAPIKeyAccount(
                provider: provider,
                key: key,
                label: trimmedName,
                menuBarKey: menuBarKey
            )
            store.syncStates()
            return true
        } catch {
            phase = .failed(message(for: error))
            return false
        }
    }

    private var trimmedName: String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
    }
}
