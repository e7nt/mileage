import Foundation

/// One grant can contain several one-time resets. This is independent of quota
/// windows, recurring reset allowances and spendable credit balances.
public struct UsageResetGrant: Equatable, Sendable {
    public let count: Int
    public let expiresAt: Date?
    public let label: String?
    public let usableNow: Bool?

    public init(count: Int, expiresAt: Date? = nil, label: String? = nil, usableNow: Bool? = nil) {
        self.count = count
        self.expiresAt = expiresAt
        self.label = label
        self.usableNow = usableNow
    }

    public func expiresSoon(from now: Date) -> Bool {
        guard let expiresAt else { return false }
        return expiresAt > now && expiresAt.timeIntervalSince(now) <= 48 * 3600
    }

    public var expiryDescription: String {
        let subject = count == 1 ? "1 reset" : "\(count) resets"
        guard let expiresAt else { return "\(subject) · No expiry reported" }
        let date = expiresAt.formatted(date: .abbreviated, time: .shortened)
        return "\(subject) \(count == 1 ? "expires" : "expire") \(date)"
    }
}

public extension UsageSnapshot {
    /// Re-evaluate at display time, even when the last poll failed or the Mac was asleep.
    func activeResets(at now: Date) -> [UsageResetGrant] {
        resetGrants.filter { $0.count > 0 && ($0.expiresAt ?? .distantFuture) > now }
            .sorted { ($0.expiresAt ?? .distantFuture) < ($1.expiresAt ?? .distantFuture) }
    }
}
