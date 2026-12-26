import CryptoKit
import Foundation
import Testing
@testable import MileageCore

private actor GrokHTTP: HTTPFetching {
    let inventory: Data
    private(set) var requests: [URLRequest] = []

    init(inventory: Data) { self.inventory = inventory }

    func send(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
        let billing = """
        {"config":{"creditUsagePercent":14.21,"subscriptionTier":"Premium",
                   "currentPeriod":{"start":"2026-12-22T17:05:23Z","end":"2026-12-29T17:05:23Z"}}}
        """
        return (url.lastPathComponent == "billing" ? Data(billing.utf8) : inventory, response)
    }
}

@Suite("Grok Bot")
struct GrokProviderTests {
    let credential = ProviderCredential.oauth(accessToken: "test", accountID: nil)

    // A reset with an ID and a validity_end Timestamp. 2100-01-01 UTC or 1970-01-01 UTC.
    func record(_ id: UInt8, expired: Bool = false) -> [UInt8] {
        let time: [UInt8] = expired ? [8, 1] : [8, 128, 174, 153, 164, 15]
        let fields: [UInt8] = [82, 1, id, 242, 1, UInt8(time.count)] + time
        return [82, UInt8(fields.count)] + fields
    }

    func frame(_ payload: [UInt8], status: String = "0") -> Data {
        let trailer = Array("grpc-status: \(status)\r\n".utf8)
        return Data([0, 0, 0, 0, UInt8(payload.count)] + payload
                    + [128, 0, 0, 0, UInt8(trailer.count)] + trailer)
    }

    @Test func separateResetInventory() async throws {
        let http = GrokHTTP(inventory: frame(record(65) + record(65) + record(66) + record(67, expired: true)))
        let result = try await GrokProvider(http: http).fetch(credential: credential)
        #expect(result.resetInventoryKnown == true)
        #expect(result.primaryGauge?.label == "weekly")
        #expect(result.primaryGauge?.compactDisplay == "86%")
        #expect(result.resetGrants == [UsageResetGrant(count: 2, expiresAt: Date(timeIntervalSince1970: 4102444800))])
        let requests = await http.requests
        #expect(requests.map(\.url?.host) == ["cli-chat-proxy.grok.com", "grok.com"])
        #expect(requests.allSatisfy { !$0.httpShouldHandleCookies && $0.value(forHTTPHeaderField: "Authorization") == "Bearer test" })
        #expect(requests.last?.url?.lastPathComponent == "GetRemainingResets")
        #expect(requests.last?.httpBody == Data(repeating: 0, count: 5))
    }

    @Test func emptyInventoryIsKnown() async throws {
        let result = try await GrokProvider(http: GrokHTTP(inventory: frame([]))).fetch(credential: credential)
        #expect(result.resetInventoryKnown == true)
        #expect(result.resetGrants.isEmpty)
    }

    @Test func failedInventoryKeepsUsage() async throws {
        let invalid = [frame(record(65), status: "16"), frame([82, 20, 1]), frame([255, 255]),
                       frame(Array(repeating: 255, count: 12)), frame(record(65)).dropLast(), Data()]
        for data in invalid {
            let result = try await GrokProvider(http: GrokHTTP(inventory: data)).fetch(credential: credential)
            #expect(result.resetInventoryKnown == false)
            #expect(result.resetGrants.isEmpty)
            #expect(result.primaryGauge?.kind == .percentUsed(14.21))
        }
    }

    @Test func usesOnlyPersonalGrokLogin() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home.appending(path: ".grok"), withIntermediateDirectories: true)
        let url = home.appending(path: ".grok/auth.json")
        let login = #"{"https://auth.x.ai::personal":{"auth_mode":"oidc","key":"test"}}"#
        try Data(login.utf8).write(to: url)
        #expect(try LocalCLICredentials.grok(home: home).credential == credential)
        for bad in [login.replacingOccurrences(of: "test", with: "xai-key"),
                    login.replacingOccurrences(of: "auth.x.ai", with: "other.example"),
                    login.replacingOccurrences(of: "oidc", with: "api_key"),
                    login.replacingOccurrences(of: #""key""#, with: #""expires_at":"2020-01-01T00:00:00Z","key""#)] {
            try Data(bad.utf8).write(to: url)
            #expect(throws: ProviderError.self) { try LocalCLICredentials.grok(home: home) }
        }
    }

    @Test func desktopUsesActiveSlotAndPreservesReadingTime() async throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let desktop = GrokDesktop(home: home)
        let dir = desktop.root.appending(path: "sand-client-persistence")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let status = desktop.root.appending(path: "desktop-status.json")
        try Data(#"{"signedIn":true}"#.utf8).write(to: status)
        let slot = GrokDesktop.base32("sand.client.slice.client-meta.account-slot".utf8)
        try Data(#"{"value":"a|b"}"#.utf8).write(to: dir.appending(path: slot + ".blob"))
        let key = "sand.client.slice.account.a%7Cb.weekly-usage.cache"
        let file = dir.appending(path: GrokDesktop.base32(SHA256.hash(data: Data(key.utf8))) + ".kblob")
        let payload = """
        "\(key)"
        {"value":{"kind":"present","selectedTeamId":null,"expiresAtMs":4102444800000,
        "reading":{"readAtMs":1700000000000,"usage":{"nextResetMs":4102500000000,"percentUsed":14.21,
        "hasNonZeroIncludedLimit":true,"readForTeamId":null,"unifiedPlanName":"Premium"}}}}
        """
        try Data(payload.utf8).write(to: file)
        let discovered = try LocalCLICredentials.grok(home: home)
        #expect(discovered.credential == .grokDesktop)
        let http = GrokHTTP(inventory: frame(record(65)))
        let snapshot = try await GrokProvider(http: http, home: home).fetch(credential: discovered.credential)
        #expect(snapshot.fetchedAt == Date(timeIntervalSince1970: 1700000000))
        #expect(snapshot.primaryGauge?.compactDisplay == "86%")
        #expect(snapshot.resetInventoryKnown == false)
        #expect(await http.requests.isEmpty)
        #expect(throws: ProviderError.self) { try desktop.snapshot(now: Date(timeIntervalSince1970: 4102444800)) }
        for invalid in [payload.replacingOccurrences(of: key, with: "wrong"),
                        payload.replacingOccurrences(of: #""readForTeamId":null"#, with: #""readForTeamId":"other""#)] {
            try Data(invalid.utf8).write(to: file)
            #expect(throws: ProviderError.self) { try desktop.snapshot(now: Date()) }
        }
        try Data(#"{"signedIn":false}"#.utf8).write(to: status)
        #expect(throws: ProviderError.self) { try LocalCLICredentials.grok(home: home) }
    }
}
