import Foundation

public struct GrokProvider: UsageProvider {
    public let id = ProviderID.grok
    private let http: HTTPFetching
    private let desktop: GrokDesktop

    private let login: GrokAgentLogin?
    private let readToken: @Sendable () async throws -> String?

    public init(http: HTTPFetching? = nil, home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        self.http = http ?? URLSessionHTTPClient(session: URLSession(
            configuration: .ephemeral, delegate: GrokSessionDelegate(), delegateQueue: nil
        ))
        desktop = GrokDesktop(home: home)
        let login = home == FileManager.default.homeDirectoryForCurrentUser ? GrokAgentLogin() : nil
        self.login = login
        readToken = { try await login?.read() }
    }

    init(http: HTTPFetching, home: URL, readToken: @escaping @Sendable () async throws -> String?) {
        self.http = http
        desktop = GrokDesktop(home: home)
        login = nil
        self.readToken = readToken
    }

    public func retryPermission() async { await login?.retryPermission() }

    public func fetch(credential: ProviderCredential) async throws -> UsageSnapshot {
        guard credential == .grokDesktop else { return try await billing(credential) }
        guard let slot = desktop.personalSlot else { return try desktop.snapshot(now: Date()) }

        let notice: String
        do {
            guard let token = try await readToken() else { throw GrokAgentLogin.Failure.unavailable }
            try GrokAgentLogin.check(token, slot: slot, now: Date())
            try Task.checkCancellation()
            guard desktop.personalSlot == slot else { throw GrokAgentLogin.Failure.changed }
            let usage = try await GrokDashboard(http: http).fetch(token: token)
            try Task.checkCancellation()
            guard desktop.personalSlot == slot else { throw GrokAgentLogin.Failure.changed }
            return usage
        } catch let failure as GrokAgentLogin.Failure {
            notice = failure.rawValue
        } catch ProviderError.unauthorized {
            notice = "Grok Bot rejected the agent login. Check your sign-in with agent status."
        } catch {
            notice = "Live Grok Bot usage is unavailable. Mileage will retry automatically."
        }
        try Task.checkCancellation()
        // A different CLI can use a different identity. Never combine its resets with desktop usage.
        if desktop.personalSlot == slot, let cli = LocalCLICredentials.grokCLI(home: desktop.home),
           case .oauth(let token, nil) = cli.credential, JWT.claims(from: token)?["sub"] as? String == slot,
           let usage = try? await billing(cli.credential), desktop.personalSlot == slot {
            return usage
        }
        try Task.checkCancellation()
        return try desktop.snapshot(now: Date(), notice: notice)
    }

    private func billing(_ credential: ProviderCredential) async throws -> UsageSnapshot {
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
