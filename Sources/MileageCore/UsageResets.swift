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

public extension UsageSnapshot {
    /// Keep the restriction visible before the user opens expiry details. A count of
    /// applicable resets from the last poll is meaningful only while the same grants remain.
    func resetBadge(at now: Date) -> String? {
        let grants = activeResets(at: now)
        guard !grants.isEmpty else { return nil }
        let total = grants.reduce(0) { $0 + $1.count }
        let restricted = grants.filter { $0.usableNow == false }.reduce(0) { $0 + $1.count }
        let title = total == 1 ? "1 reset" : "\(total) resets"
        if restricted == total { return "\(title) · Not usable now" }
        if grants.count == resetGrants.count, let applicableResetCount,
           applicableResetCount >= 0, applicableResetCount < total, applicableResetCount <= total - restricted {
            return applicableResetCount == 0 ? "\(title) · Not usable now" : "\(title) · \(applicableResetCount) usable now"
        }
        if restricted > 0 { return "\(title) · \(restricted) unusable now" }
        return "\(title) left"
    }

    func missingResetExplanation(for provider: ProviderID) -> String? {
        guard resetInventoryKnown == false else { return nil }
        switch provider {
        case .antigravity:
            return "The Antigravity CLI reports quota windows only. It doesn’t include a free reset count."
        case .grok where isDesktopCache:
            return "Grok Bot’s desktop reading only includes weekly usage. Mileage checks for free resets when you sign in to a compatible Grok CLI."
        case .grok:
            return "Grok returned your usage without a reset balance. Mileage will check again on the next refresh."
        case .claude, .codex:
            return "\(provider.displayName) didn’t report a free reset count for this account."
        case .deepseek, .openrouter:
            return nil
        }
    }
}
