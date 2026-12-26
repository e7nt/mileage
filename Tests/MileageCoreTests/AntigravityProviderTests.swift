import Foundation
import Testing
@testable import MileageCore

@Suite("Antigravity CLI")
struct AntigravityProviderTests {
    @Test func separatesModelGroupsAndScheduledWindows() throws {
        let json = """
        {"command":{"data":{"groups":[
          {"name":"Gemini Models","buckets":[
            {"window":"weekly","remaining_fraction":1,"reset_time":"2026-12-27T05:16:22Z"},
            {"window":"5h","remaining_fraction":0.75}]},
          {"name":"Claude and GPT models","buckets":[
            {"window":"weekly","remaining_fraction":0.2},
            {"window":"5h","remaining_fraction":0},
            {"window":"bogus","remaining_fraction":2}]}
        ]}}}
        """
        let result = try AntigravityProvider.parse(Data(json.utf8))
        #expect(result.gauges.map(\.label) == ["Gemini weekly", "Gemini 5h", "Claude/GPT weekly", "Claude/GPT 5h"])
        #expect(result.gauges.map(\.compactDisplay) == ["100%", "75%", "20%", "0%"])
        #expect(result.bindingGauge?.label == "Claude/GPT 5h")
        let expected = try #require(FlexibleISO8601.date(from: "2026-12-27T05:16:22Z"))
        #expect(result.gauges.compactMap(\.resetsAt) == [expected])
        #expect(result.resetGrants.isEmpty)
        #expect(result.resetInventoryKnown == false)
    }

    @Test func rejectsMissingQuotas() {
        for raw in ["{}", #"{"command":{"data":{"groups":[]}}}"#] {
            #expect(throws: ProviderError.self) { try AntigravityProvider.parse(Data(raw.utf8)) }
        }
    }

    @Test @MainActor func detectsConfiguredCLIOnce() throws {
        let home = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: home) }
        let store = AccountStore(secrets: InMemorySecretStore(), directory: home)
        let cli = home.appending(path: ".local/bin/agy")
        try FileManager.default.createDirectory(at: cli.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: cli, withDestinationURL: URL(fileURLWithPath: "/usr/bin/true"))
        #expect(try store.adoptCLIAccounts(providers: [.antigravity], home: home).isEmpty)
        try FileManager.default.createDirectory(at: home.appending(path: ".gemini/antigravity-cli"), withIntermediateDirectories: true)
        let adopted = try store.adoptCLIAccounts(providers: [.antigravity], home: home)
        #expect(adopted.first?.provider == .antigravity)
        #expect(try store.adoptCLIAccounts(providers: [.antigravity], home: home).isEmpty)
    }
}
