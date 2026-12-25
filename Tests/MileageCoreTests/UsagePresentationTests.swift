import Foundation
import Testing
@testable import MileageCore

@Suite("Usage explanations")
struct UsagePresentationTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func menuBarDescribesTheLimitingWindow() throws {
        let usage = UsageSnapshot(gauges: [
            QuotaGauge(label: "5h", kind: .percentUsed(10), isPrimary: true),
            QuotaGauge(label: "weekly", kind: .percentUsed(96)),
            QuotaGauge(label: "credits", kind: .currency(amount: 2, code: "USD")),
        ], fetchedAt: now)
        #expect(usage.bindingGauge?.menuBarDescription == "weekly · 4% left")
        #expect(usage.gauges.last?.menuBarDescription == "credits · $2.00")
    }

    @Test func codexReportsPartialEligibilityWithoutGuessingWhichGrant() throws {
        let json = """
        {"rate_limit":{"primary_window":{"used_percent":10}},
         "rate_limit_reset_credits":{"available_count":3,"applicable_available_count":1}}
        """
        let usage = try CodexProvider().parse(Data(json.utf8), now: now)
        #expect(usage.resetBadge(at: now) == "3 resets · 1 usable now")
        #expect(usage.resetGrants.first?.usableNow == nil)
    }

    @Test func badgeChangesWhenARestrictedGrantExpires() {
        let usage = UsageSnapshot(gauges: [], fetchedAt: now, resetGrants: [
            UsageResetGrant(count: 1, expiresAt: now.addingTimeInterval(1), usableNow: false),
            UsageResetGrant(count: 2, expiresAt: now.addingTimeInterval(2)),
        ], applicableResetCount: 1)
        #expect(usage.resetBadge(at: now) == "3 resets · 1 usable now")
        #expect(usage.resetBadge(at: now.addingTimeInterval(1)) == "2 resets left")
        #expect(usage.resetBadge(at: now.addingTimeInterval(2)) == nil)
    }

    @Test func unknownBalanceIsDifferentFromZero() throws {
        let missing = #"{"rate_limit":{"primary_window":{"used_percent":10}}}"#
        let zero = #"{"rate_limit":{"primary_window":{"used_percent":10}},"rate_limit_reset_credits":{"available_count":0}}"#
        let absent = try CodexProvider().parse(Data(missing.utf8), now: now)
        let empty = try CodexProvider().parse(Data(zero.utf8), now: now)
        #expect(absent.resetInventoryKnown == false)
        #expect(absent.missingResetExplanation(for: .codex)?.contains("Codex") == true)
        #expect(empty.resetInventoryKnown == true)
        #expect(empty.missingResetExplanation(for: .codex) == nil)
    }

    @Test func onlyDesktopReadingsShowCacheGuidance() {
        let cached = UsageSnapshot(gauges: [], fetchedAt: now, resetInventoryKnown: false, isDesktopCache: true)
        let live = UsageSnapshot(gauges: [], fetchedAt: now, resetInventoryKnown: false)
        #expect(!cached.needsCacheRefresh(at: now.addingTimeInterval(899)))
        #expect(cached.needsCacheRefresh(at: now.addingTimeInterval(900)))
        #expect(!live.needsCacheRefresh(at: now.addingTimeInterval(3600)))
        #expect(cached.missingResetExplanation(for: .grok) != live.missingResetExplanation(for: .grok))
        #expect(live.missingResetExplanation(for: .antigravity)?.contains("Antigravity") == true)
    }
}
