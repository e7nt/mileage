import Foundation

public struct GrokProvider: UsageProvider {
    public let id = ProviderID.grok
    private let http: HTTPFetching
    private let desktop: GrokDesktop

    public init(http: HTTPFetching = URLSessionHTTPClient(session: URLSession(configuration: .ephemeral)),
                home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.http = http
        desktop = GrokDesktop(home: home)
    }

    public func fetch(credential: ProviderCredential) async throws -> UsageSnapshot {
        if credential == .grokDesktop { return try desktop.snapshot(now: Date()) }
        guard case let .oauth(token, nil) = credential else {
            throw ProviderError.missingCredentials("Sign in with a personal Grok account.")
        }

        var request = URLRequest(url: URL(string: "https://cli-chat-proxy.grok.com/v1/billing?format=credits")!)
        request.httpShouldHandleCookies = false
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("xai-grok-cli", forHTTPHeaderField: "x-xai-token-auth")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.send(request)
        if let error = HTTPStatus.error(for: response, body: data) { throw error }

        struct Billing: Decodable {
            struct Config: Decodable {
                struct Period: Decodable {
                    let start: String?
                    let end: String?
                }
                let creditUsagePercent: Double
                let subscriptionTier: String?
                let currentPeriod: Period?
                let billingPeriodStart: String?
                let billingPeriodEnd: String?
            }
            let config: Config
        }
        guard let config = try? JSONDecoder().decode(Billing.self, from: data).config,
              (0...100).contains(config.creditUsagePercent) else {
            throw ProviderError.decoding("Grok did not report a usage percentage")
        }
        let end = config.currentPeriod?.end.flatMap(FlexibleISO8601.date)
        let resetsAt = end ?? config.billingPeriodEnd.flatMap(FlexibleISO8601.date)
        let start = (end == nil ? config.billingPeriodStart : config.currentPeriod?.start)
            .flatMap(FlexibleISO8601.date)
        var label = "usage"
        if let start, let resetsAt {
            let days = resetsAt.timeIntervalSince(start) / 86400
            if (6...8).contains(days) { label = "weekly" }
            if (27...32).contains(days) { label = "monthly" }
        }
        let gauge = QuotaGauge(label: label, kind: .percentUsed(config.creditUsagePercent),
                               resetsAt: resetsAt, isPrimary: true)
        let now = Date()
        // Some plans allow billing reads but do not expose the reset inventory.
        let grants = try? await remainingResets(token: token, now: now)
        return UsageSnapshot(gauges: [gauge], fetchedAt: now, planLabel: config.subscriptionTier,
                             resetGrants: grants ?? [], resetInventoryKnown: grants != nil)
    }

    private func remainingResets(token: String, now: Date) async throws -> [UsageResetGrant] {
        let url = URL(string: "https://grok.com/prod_mc_billing.ConsumerUiSvc/GetRemainingResets")!
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.httpShouldHandleCookies = false
        request.httpMethod = "POST"
        request.httpBody = Data(repeating: 0, count: 5) // Empty gRPC-Web query
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("https://grok.com", forHTTPHeaderField: "Origin")
        request.setValue("https://grok.com/?_s=usage", forHTTPHeaderField: "Referer")
        request.setValue("application/grpc-web+proto", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "x-grpc-web")
        let (data, response) = try await http.send(request)
        if let error = HTTPStatus.error(for: response, body: data) { throw error }
        return try GrokResetInventory.parse(data, status: response.value(forHTTPHeaderField: "grpc-status"), now: now)
    }
}
