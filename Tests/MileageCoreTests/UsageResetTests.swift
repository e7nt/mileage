import Foundation
import Testing

@testable import MileageCore

/// Keep the separate Codex usage and inventory responses tied to the same test account.
private actor ResetHTTP: HTTPFetching {
    let usage: String
    let inventory: String
    let status: Int
    private(set) var requests: [URLRequest] = []

    init(count: Int, inventory: String = "{}", status: Int = 200) {
        usage = """
        {
            "rate_limit":{"primary_window":{"used_percent":8,"reset_at":1798243200}},
            "rate_limit_reset_credits":{"available_count":\(count),"applicable_available_count":0}
        }
        """
        self.inventory = inventory
        self.status = status
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        requests.append(request)
        let url = try #require(request.url)
        let detail = url.lastPathComponent == "rate-limit-reset-credits"
        let response = try #require(HTTPURLResponse(url: url, statusCode: detail ? status : 200,
                                                    httpVersion: nil, headerFields: nil))
        return (Data((detail ? inventory : usage).utf8), response)
    }
}

@Suite("Banked usage resets")
struct UsageResetTests {
    let credential = ProviderCredential.oauth(accessToken: "test", accountID: "account-A")
    let now = Date(timeIntervalSince1970: 1_798_243_200)

    @Test("A banked Codex reset can be unavailable for immediate use")
    func bankedAndApplicable() async throws {
        let http = ResetHTTP(count: 1, inventory: """
        {"available_count":1,"credits":[
          {"status":"redeemed","expires_at":"2027-01-10T00:00:00Z"},
          {"status":"redeeming","expires_at":"2027-01-11T00:00:00Z"},
          {"status":"available","is_supported_by_plan":true,"expires_at":"2026-12-26T00:00:00.123456Z"}
        ]}
        """)
        let snapshot = try await CodexProvider(http: http).fetch(credential: credential)
        let requests = await http.requests
        #expect(requests.map { $0.url?.path } == ["/backend-api/wham/usage", "/backend-api/wham/rate-limit-reset-credits"])
        for request in requests {
            #expect(request.httpMethod == "GET")
            #expect(request.value(forHTTPHeaderField: "ChatGPT-Account-Id") == "account-A")
            #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test")
        }
        #expect(snapshot.gauges.count == 1)
        #expect(snapshot.activeResets(at: now).count == 1)
        let grant = try #require(snapshot.activeResets(at: now).first)
        #expect(grant.usableNow == false)
        #expect(snapshot.resetBadge(at: now) == "1 reset · Not usable now")
        #expect(grant.expiresSoon(from: now))
        #expect(!grant.expiresSoon(from: now.addingTimeInterval(-48 * 3600)))
        #expect(snapshot.activeResets(at: now.addingTimeInterval(1)).isEmpty)
    }

    @Test("A scheduled reset alone never causes a detail request or a free reset")
    func noInventory() async throws {
        let http = ResetHTTP(count: 0)
        let snapshot = try await CodexProvider(http: http).fetch(credential: credential)
        #expect(snapshot.primaryGauge?.resetsAt == now)
        #expect(snapshot.resetGrants.isEmpty)
        #expect(await http.requests.count == 1)
    }

    @Test("Inventory failures preserve the count and don't invalidate the account", arguments: [200, 401, 429, 503])
    func unavailableInventory(status: Int) async throws {
        let http = ResetHTTP(count: 3, inventory: "malformed", status: status)
        let snapshot = try await CodexProvider(http: http).fetch(credential: credential)
        #expect(snapshot.primaryGauge?.remainingPercent == 92)
        #expect(snapshot.activeResets(at: now) == [UsageResetGrant(count: 3, usableNow: false)])
    }

    @Test("Partial expiry details preserve the remaining balance without inventing dates")
    func partialResults() async throws {
        let http = ResetHTTP(count: 4, inventory: """
        {"available_count":4,"credits":[
          {"status":"available","expires_at":"2026-12-25T00:00:00Z"},
          {"status":"available","expires_at":"2026-12-30T00:00:00Z"}
        ]}
        """)
        let snapshot = try await CodexProvider(http: http).fetch(credential: credential)
        #expect(snapshot.activeResets(at: now).map(\.count) == [1, 2])
        #expect(snapshot.activeResets(at: now).last?.expiresAt == nil)
    }

    @Test("Claude grants have their own counts, expiry dates and usage restrictions")
    func claudePrograms() throws {
        let data = Data("""
        {"seven_day":{"utilization":45},"juniper_tide":{"resets_per_week":7,"available":true},
         "cedar_ember":{"eligible":true,"grants":[
          {"type":"reset","resets_left":2,"ends_at":"2026-12-31T00:00:00Z","label":"Weekly reset"},
          {"type":"reset","resets_left":1,"ends_at":"2026-12-27T10:00:00Z","usable_now":false},
          {"type":"reset","resets_left":1,"ends_at":"2026-12-25T10:00:00Z"},
          {"type":"reset","resets_left":1,"starts_at":"2027-01-01T00:00:00Z"},
          {"type":"reset","resets_left":5,"paused":true},
          {"type":"reset","resets_left":0},
          {"type":"other","resets_left":10}
        ]}}
        """.utf8)
        let snapshot = try ClaudeProvider().parse(data, now: now)
        let grants = snapshot.activeResets(at: now)
        #expect(grants.map(\.count) == [1, 2])
        #expect(grants.first?.usableNow == false)
        #expect(grants.last?.label == "Weekly reset")
        #expect(snapshot.resetBadge(at: now) == "3 resets · 1 unusable now")
        #expect(snapshot.bindingGauge?.remainingPercent == 55)
    }

    @Test("Absent, malformed and ineligible promotions do not interfere with Claude usage",
          arguments: ["null", "false", #"{"eligible":false,"grants":[{"type":"reset","resets_left":1}]}"#])
    func claudeWithoutResets(program: String) async throws {
        let http = StubHTTP(json: """
        {"five_hour":{"utilization":20},"cedar_ember":\(program)}
        """)
        let result = try await ClaudeProvider(http: http).fetch(credential: credential)
        #expect(result.resetGrants.isEmpty)
        #expect(result.gauges.count == 1)
        #expect(http.lastRequest?.url?.query == "at_wall=1")
        #expect(http.lastRequest?.httpMethod == "GET")
    }

    @Test("An organization denial does not trigger an OAuth token rotation")
    func claudeDenial() async throws {
        let http = StubHTTP(status: 403, json: """
        {"error":{"type":"permission_error","message":"OAuth authentication is currently not allowed for this organization."}}
        """)
        do {
            _ = try await ClaudeProvider(http: http).fetch(credential: credential)
            Issue.record("Expected the organization denial")
        } catch let error as ProviderError {
            guard case .missingCredentials = error else {
                Issue.record("Expected a permission message, got \(error)")
                return
            }
        }
    }
}
