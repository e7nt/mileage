import Foundation
import Testing
@testable import MileageCore

private actor DashboardHTTP: HTTPFetching {
    static let status = """
    {"usagePercent":23.2,"nextResetTimestampUtc":"2100-01-01T01:02:03Z",
     "hasNonZeroIncludedLimit":true,"grokPlanLabel":"Premium"}
    """
    let usage: String
    let inventory: String
    let onSend: @Sendable () throws -> Void
    private(set) var requests: [URLRequest] = []

    init(usage: String = status, inventory: String = "{}", onSend: @escaping @Sendable () throws -> Void = {}) {
        self.usage = usage
        self.inventory = inventory
        self.onSend = onSend
    }

    func send(_ request: URLRequest) throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        try onSend()
        let url = try #require(request.url)
        let data: String
        switch url.lastPathComponent {
        case "GetSandUsageStatus": data = usage
        case "billing": data = #"{"config":{"creditUsagePercent":42}}"#
        default: data = inventory
        }
        let response = try #require(HTTPURLResponse(url: url, statusCode: data == "offline" ? 503 : 200,
                                                    httpVersion: nil, headerFields: nil))
        return (Data(data.utf8), response)
    }
}

@Suite("Grok Bot live usage")
struct GrokDashboardTests {
    let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    var desktop: GrokDesktop { GrokDesktop(home: home) }
    var directory: URL { desktop.root.appending(path: "sand-client-persistence") }
    var status: URL { desktop.root.appending(path: "desktop-status.json") }
    var token: String { Self.jwt() }

    static func jwt(_ sub: String = "id|user", exp: Int = 4102444800) -> String {
        let claims = Data(#"{"sub":"\#(sub)","exp":\#(exp)}"#.utf8).base64EncodedString()
        return "test.\(claims).fixture"
    }

    func prepare(team: String = "null") throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data(#"{"signedIn":true}"#.utf8).write(to: status)
        let key = "sand.client.slice.client-meta.account-slot"
        try Data(#"{"value":"id|user"}"#.utf8).write(to: directory.appending(path: GrokDesktop.base32(key.utf8) + ".blob"))
        let cache = "sand.client.slice.account.id%7Cuser.weekly-usage.cache"
        let json = """
        {"value":{"kind":"present","selectedTeamId":\(team),"expiresAtMs":4102444800000,
        "reading":{"readAtMs":1700000000000,"usage":{"nextResetMs":4102500000000,"percentUsed":15,
        "hasNonZeroIncludedLimit":true,"readForTeamId":\(team)}}}}
        """
        try Data(json.utf8).write(to: directory.appending(path: GrokDesktop.base32(cache.utf8) + ".blob"))
    }

    @Test func liveUsageAndBankedResets() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        let http = DashboardHTTP(inventory: """
        {"resets":[{"id":"1","expiresAt":"2099-02-01T00:00:00Z"},{"id":1},{"id":"2"},
        {"id":3,"expiresAt":"2020-01-01T00:00:00Z"}]}
        """)
        let result = try await GrokProvider(http: http, home: home) { Self.jwt() }.fetch(credential: .grokDesktop)
        #expect(!result.isDesktopCache)
        #expect(result.primaryGauge?.kind == .percentUsed(23.2))
        #expect(result.primaryGauge?.resetsAt == FlexibleISO8601.date(from: "2100-01-01T01:02:03Z"))
        #expect(result.planLabel == "Premium")
        #expect(result.resetInventoryKnown == true)
        #expect(result.resetGrants.count == 2)
        #expect(result.resetGrants.first?.expiresAt == FlexibleISO8601.date(from: "2099-02-01T00:00:00Z"))
        let requests = await http.requests
        #expect(requests.map(\.url?.lastPathComponent) == ["GetSandUsageStatus", "ListSandBankedResets"])
        for request in requests {
            #expect(request.url?.host == "api2.cursor.sh")
            #expect(request.url?.scheme == "https")
            #expect(request.httpMethod == "POST")
            #expect(request.httpBody == Data("{}".utf8))
            #expect(!request.httpShouldHandleCookies)
            #expect(request.value(forHTTPHeaderField: "Connect-Protocol-Version") == "1")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)")
        }
    }

    @Test func summarySurvivesUnavailableInventory() async throws {
        for count in [0, 2] {
            let usage = DashboardHTTP.status.dropLast() + #","availableBankedResetCount":"\#(count)"}"#
            let http = DashboardHTTP(usage: String(usage), inventory: "offline")
            let result = try await GrokDashboard(http: http).fetch(token: token)
            #expect(result.resetInventoryKnown == true)
            #expect(result.resetGrants.map(\.count) == (count == 0 ? [] : [2]))
            #expect(await http.requests.count == (count == 0 ? 1 : 2))
        }
    }

    @Test func unknownAndEmptyAreDistinct() async throws {
        for data in ["offline", "malformed", #"{"resets":[{"id":"3","expiresAt":"bad"}]}"#, "{}", #"{"resets":[]}"#] {
            let result = try await GrokDashboard(http: DashboardHTTP(inventory: data)).fetch(token: token)
            #expect(result.resetInventoryKnown == (data == "{}" || data == #"{"resets":[]}"#))
            #expect(result.primaryGauge?.kind == .percentUsed(23.2))
        }
    }

    @Test func invalidLoginNeverLeavesMac() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        let http = DashboardHTTP()
        for value in [nil, "invalid", Self.jwt("other"), Self.jwt(exp: 1)] {
            let result = try await GrokProvider(http: http, home: home) { value }.fetch(credential: .grokDesktop)
            #expect(result.isDesktopCache)
            #expect(result.cacheNotice != nil)
        }
        let denied = GrokProvider(http: http, home: home) { throw GrokAgentLogin.Failure.denied }
        let result = try await denied.fetch(credential: .grokDesktop)
        #expect(result.cacheNotice == GrokAgentLogin.Failure.denied.rawValue)
        #expect(await http.requests.isEmpty)
    }

    @Test func billingFallbackRequiresSameAccountAndUsesSeparateToken() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        try FileManager.default.createDirectory(at: home.appending(path: ".grok"), withIntermediateDirectories: true)
        let file = home.appending(path: ".grok/auth.json")
        for sub in ["other", "id|user"] {
            let cli = Self.jwt(sub, exp: 4102444801)
            let login = #"{"https://auth.x.ai::personal":{"auth_mode":"oidc","key":"\#(cli)"}}"#
            try Data(login.utf8).write(to: file)
            let http = DashboardHTTP(usage: "offline")
            let provider = GrokProvider(http: http, home: home) { Self.jwt() }
            let result = try await provider.fetch(credential: .grokDesktop)
            let requests = await http.requests
            #expect(requests.first?.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)")
            if sub == "other" {
                #expect(result.isDesktopCache)
                #expect(requests.count == 1)
            } else {
                #expect(result.primaryGauge?.kind == .percentUsed(42))
                #expect(requests.map(\.url?.host) == ["api2.cursor.sh", "cli-chat-proxy.grok.com", "grok.com"])
                #expect(requests.dropFirst().allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == "Bearer \(cli)" })
            }
        }
    }

    @Test func liveReadingDoesNotRequireFreshCache() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        let key = "sand.client.slice.account.id%7Cuser.weekly-usage.cache"
        let file = directory.appending(path: GrokDesktop.base32(key.utf8) + ".blob")
        let cache = try String(contentsOf: file, encoding: .utf8)
        try Data(cache.replacingOccurrences(of: "4102444800000", with: "1000").utf8).write(to: file)
        let provider = GrokProvider(http: DashboardHTTP(), home: home) { Self.jwt() }
        let result = try await provider.fetch(credential: .grokDesktop)
        #expect(!result.isDesktopCache)
        let offline = GrokProvider(http: DashboardHTTP(usage: "offline"), home: home) { Self.jwt() }
        await #expect(throws: ProviderError.self) { try await offline.fetch(credential: .grokDesktop) }
    }

    @Test func noPersonalRequestForTeam() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare(team: #""team""#)
        let http = DashboardHTTP()
        let provider = GrokProvider(http: http, home: home) { Issue.record("Unexpected access"); return Self.jwt() }
        let result = try await provider.fetch(credential: .grokDesktop)
        #expect(result.isDesktopCache)
        #expect(await http.requests.isEmpty)
    }

    @Test func rejectSignOutDuringRequest() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        let url = status
        let http = DashboardHTTP { try Data(#"{"signedIn":false}"#.utf8).write(to: url) }
        let provider = GrokProvider(http: http, home: home) { Self.jwt() }
        await #expect(throws: ProviderError.self) { try await provider.fetch(credential: .grokDesktop) }
    }

    @Test func invalidOrUnavailableUsagePreservesCacheAge() async throws {
        defer { try? FileManager.default.removeItem(at: home) }
        try prepare()
        let usage = DashboardHTTP.status
        for response in ["offline", "{}", usage.replacingOccurrences(of: "23.2", with: "101"),
                         usage.replacingOccurrences(of: "2100", with: "2000"),
                         usage.replacingOccurrences(of: "true", with: "false")] {
            let http = DashboardHTTP(usage: response)
            let provider = GrokProvider(http: http, home: home) { Self.jwt() }
            let result = try await provider.fetch(credential: .grokDesktop)
            #expect(result.fetchedAt == Date(timeIntervalSince1970: 1700000000))
            #expect(result.isDesktopCache)
            #expect(result.resetInventoryKnown == false)
            #expect(await http.requests.count == 1)
        }
    }
}
