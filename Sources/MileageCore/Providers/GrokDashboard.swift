import Foundation

/// Read-only Connect RPCs used by Grok Bot. The agent token stays on the dashboard host.
struct GrokDashboard {
    let http: HTTPFetching

    private enum Method: String {
        case status = "GetSandUsageStatus"
        case inventory = "ListSandBankedResets"
    }

    private func query(_ method: Method, token: String) async throws -> Data {
        let url = URL(string: "https://api2.cursor.sh/aiserver.v1.DashboardService/\(method.rawValue)")!
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.httpMethod = "POST"
        request.httpBody = Data("{}".utf8)
        request.httpShouldHandleCookies = false
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
        let (data, response) = try await http.send(request)
        if let error = HTTPStatus.error(for: response, body: Data()) { throw error }
        return data
    }

    private struct Status: Decodable {
        let usagePercent: Double
        let nextResetTimestampUtc: String
        let hasNonZeroIncludedLimit: Bool
        let includedLimitZero: Bool?
        let usesPooledEnterpriseAllowance: Bool?
        let isTeamSeat: Bool?
        let grokPlanLabel: String?
    }

    /// Proto JSON encodes int64 as a decimal string. Some servers also send numbers.
    private struct Number: Decodable {
        let value: Int
        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let text = try? container.decode(String.self), let n = Int(text) {
                value = n
            } else {
                value = try container.decode(Int.self)
            }
        }
    }

    private struct Summary: Decodable { let availableBankedResetCount: Number? }
    private struct Inventory: Decodable {
        struct Item: Decodable {
            let id: Number
            let expiresAt: String?
        }
        let resets: [Item]?
    }

    private func grants(_ data: Data, now: Date) throws -> [UsageResetGrant]? {
        let inventory = try JSONDecoder().decode(Inventory.self, from: data)
        // An empty proto message is the default encoding of a successful empty list.
        if inventory.resets == nil {
            guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object.isEmpty else { return nil }
        }
        var seen = Set<Int>()
        var grants: [UsageResetGrant] = []
        for item in inventory.resets ?? [] {
            guard item.id.value > 0 else { return nil }
            if !seen.insert(item.id.value).inserted { continue }
            let expiry = item.expiresAt.flatMap(FlexibleISO8601.date)
            if item.expiresAt != nil && expiry == nil { return nil }
            if let expiry, expiry <= now { continue }
            grants.append(UsageResetGrant(count: 1, expiresAt: expiry))
        }
        return grants
    }

    func fetch(token: String) async throws -> UsageSnapshot {
        let data = try await query(.status, token: token)
        let now = Date()
        guard let status = try? JSONDecoder().decode(Status.self, from: data),
              status.hasNonZeroIncludedLimit, status.includedLimitZero != true,
              status.usesPooledEnterpriseAllowance != true, status.isTeamSeat != true,
              (0...100).contains(status.usagePercent),
              let end = FlexibleISO8601.date(from: status.nextResetTimestampUtc), end > now else {
            throw ProviderError.decoding("Grok Bot has no personal weekly reading.")
        }

        let summary = try? JSONDecoder().decode(Summary.self, from: data).availableBankedResetCount?.value
        var resets: [UsageResetGrant]?
        if summary == 0 {
            resets = []
        } else {
            try Task.checkCancellation()
            if let list = try? await query(.inventory, token: token) {
                resets = try? grants(list, now: now)
            }
            if resets == nil, let summary, summary > 0 {
                resets = [UsageResetGrant(count: summary)]
            }
        }
        return UsageSnapshot(
            gauges: [QuotaGauge(label: "weekly", kind: .percentUsed(status.usagePercent), resetsAt: end, isPrimary: true)],
            fetchedAt: now, planLabel: status.grokPlanLabel, accountLabel: "Grok Bot",
            resetGrants: resets ?? [], resetInventoryKnown: resets != nil
        )
    }
}

/// Never forward either provider's Authorization header to a redirect target.
final class GrokSessionDelegate: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
