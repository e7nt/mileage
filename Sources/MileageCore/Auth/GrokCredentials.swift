import Foundation

public extension LocalCLICredentials {
    /// Prefer one unambiguous personal Grok CLI sign-in. A desktop reading stands alone.
    /// It must never be paired with reset grants from a potentially different CLI account.
    static func grok(home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> Discovered {
        let file = home.appending(path: ".grok/auth.json")
        if let data = try? Data(contentsOf: file), let cli = grokLogin(data), !cli.isExpired {
            return cli
        }
        guard GrokDesktop(home: home).signedIn else {
            throw ProviderError.missingCredentials("Sign in to Grok Bot or run grok login on this Mac.")
        }
        return Discovered(provider: .grok, credential: .grokDesktop, label: "Grok Bot desktop", expiresAt: nil)
    }

    private static func grokLogin(_ data: Data) -> Discovered? {
        guard let scopes = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let personal = scopes.filter { $0.key.hasPrefix("https://auth.x.ai::") }
        guard personal.count == 1, let entry = personal.first?.value as? [String: Any],
              let token = entry["key"] as? String, !token.isEmpty, !token.hasPrefix("xai-"),
              token.utf8.allSatisfy({ (33...126).contains($0) }),
              (entry["auth_mode"] as? String ?? "oidc").lowercased() == "oidc",
              (entry["principal_type"] as? String)?.lowercased() != "team",
              (entry["team_id"] as? String ?? "").isEmpty else { return nil }
        let expiry = (entry["expires_at"] as? String).flatMap(FlexibleISO8601.date)
        if entry["expires_at"] != nil && expiry == nil { return nil }
        return Discovered(provider: .grok, credential: .oauth(accessToken: token, accountID: nil),
                          label: entry["email"] as? String ?? "Grok CLI", expiresAt: expiry)
    }
}
