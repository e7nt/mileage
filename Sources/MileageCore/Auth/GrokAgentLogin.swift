import Foundation
import Security

/// The signed-in agent CLI owns this item. Only the access token is needed.
/// Look up metadata on each poll so sign-out and token replacement invalidate the
/// in-memory copy without requiring a Keychain approval every five minutes.
actor GrokAgentLogin {
    private var lastChange: Date?
    private var cached: String?
    private var denied = false

    func retryPermission() { denied = false }

    func read() throws -> String? {
        guard !denied else { throw Failure.denied }
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "cursor-access-token",
            kSecAttrAccount as String: "cursor-user",
            kSecMatchLimit as String: kSecMatchLimitOne,
            kSecReturnAttributes as String: true,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess else {
            cached = nil
            if status == errSecItemNotFound { return nil }
            denied = true
            throw Failure.denied
        }
        let attributes = result as? [String: Any]
        let changed = attributes?[kSecAttrModificationDate as String] as? Date
        if let changed, changed == lastChange, let cached { return cached }

        cached = nil
        switch LocalCLICredentials.keychainSecret(service: "cursor-access-token", account: "cursor-user") {
        case .found(let bytes):
            lastChange = changed
            cached = String(data: bytes, encoding: .utf8)
            return cached
        case .notFound:
            return nil
        case .denied:
            denied = true
            throw Failure.denied
        }
    }

    enum Failure: String, Error {
        case denied = "Click Refresh and allow Mileage to read the agent login in Keychain."
        case mismatch = "Sign in to agent with the same account as Grok Bot for live usage."
        case expired = "The agent login expired. Sign in again with agent login."
        case unavailable = "Sign in to agent with your Grok Bot account for live usage."
        case changed = "Grok Bot changed accounts. Checking again on the next refresh."
    }

    /// Local association only. The dashboard authenticates the request.
    static func check(_ token: String, slot: String, now: Date) throws {
        guard token.utf8.allSatisfy({ (33...126).contains($0) }),
              let claims = JWT.claims(from: token), claims["sub"] as? String == slot else {
            throw Failure.mismatch
        }
        if let expiry = claims["exp"] as? Double, expiry <= now.timeIntervalSince1970 {
            throw Failure.expired
        }
    }
}
