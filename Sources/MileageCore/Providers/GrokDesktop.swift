import CryptoKit
import Foundation

/// Grok Bot's local status and weekly usage cache. Only read the active account's entry.
struct GrokDesktop {
    let home: URL
    let root: URL

    init(home: URL) {
        self.home = home
        root = home.appending(path: "Library/Application Support/Grok Bot")
    }

    var signedIn: Bool {
        struct Status: Decodable { let signedIn: Bool }
        guard let data = try? Data(contentsOf: root.appending(path: "desktop-status.json")) else { return false }
        return (try? JSONDecoder().decode(Status.self, from: data))?.signedIn == true
    }

    var activeSlot: String? {
        struct Slot: Decodable { let value: String }
        guard signedIn, let slot = read(Slot.self, key: "sand.client.slice.client-meta.account-slot")?.value,
              !slot.isEmpty else { return nil }
        return slot
    }

    private struct Cache: Decodable {
        struct Value: Decodable {
            struct Reading: Decodable {
                struct Usage: Decodable {
                    let percentUsed: Double
                    let nextResetMs: Double
                    let hasNonZeroIncludedLimit: Bool
                    let unifiedPlanName: String?
                    let readForTeamId: String?
                }
                let usage: Usage
                let readAtMs: Double
            }
            let kind: String
            let selectedTeamId: String?
            let reading: Reading
            let expiresAtMs: Double
        }
        let value: Value
    }

    private func cache(slot: String) -> Cache.Value? {
        let unreserved = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_.!~*'()"))
        guard let id = slot.addingPercentEncoding(withAllowedCharacters: unreserved) else { return nil }
        return read(Cache.self, key: "sand.client.slice.account.\(id).weekly-usage.cache")?.value
    }

    var personalSlot: String? {
        guard let slot = activeSlot else { return nil }
        if let value = cache(slot: slot), value.selectedTeamId != nil || value.reading.usage.readForTeamId != nil {
            return nil
        }
        return slot
    }

    func snapshot(now: Date, notice: String? = nil) throws -> UsageSnapshot {
        guard let slot = activeSlot, let value = cache(slot: slot),
              value.kind == "present", value.expiresAtMs > now.timeIntervalSince1970 * 1000 else {
            throw ProviderError.missingCredentials(notice ?? "No current Grok Bot reading. Open Settings → Usage in Grok Bot.")
        }
        let usage = value.reading.usage
        let end = Date(timeIntervalSince1970: usage.nextResetMs / 1000)
        let readAt = Date(timeIntervalSince1970: value.reading.readAtMs / 1000)
        guard value.selectedTeamId == usage.readForTeamId, usage.hasNonZeroIncludedLimit,
              (0...100).contains(usage.percentUsed), end > now, value.reading.readAtMs > 0, readAt <= now else {
            throw ProviderError.missingCredentials("Grok Bot has no current weekly reading for this account.")
        }
        return UsageSnapshot(
            gauges: [QuotaGauge(label: "weekly", kind: .percentUsed(usage.percentUsed), resetsAt: end, isPrimary: true)],
            fetchedAt: readAt, planLabel: usage.unifiedPlanName, accountLabel: "Grok Bot desktop",
            resetInventoryKnown: false, isDesktopCache: true, cacheNotice: notice
        )
    }

    /// New files use a digest filename and include the JSON-encoded key on the first line.
    /// An invalid newer entry must not revive a legacy reading for a previous session.
    private func read<T: Decodable>(_ type: T.Type, key: String) -> T? {
        let directory = root.appending(path: "sand-client-persistence")
        let name = Self.base32(SHA256.hash(data: Data(key.utf8)))
        let current = directory.appending(path: name + ".kblob")
        let decoder = JSONDecoder()
        if FileManager.default.fileExists(atPath: current.path) {
            guard let bytes = try? Data(contentsOf: current), let newline = bytes.firstIndex(of: 10),
                  (try? decoder.decode(String.self, from: bytes[..<newline])) == key else { return nil }
            return try? decoder.decode(type, from: bytes[(newline + 1)...])
        }
        let legacy = directory.appending(path: Self.base32(key.utf8) + ".blob")
        guard let bytes = try? Data(contentsOf: legacy) else { return nil }
        return try? decoder.decode(type, from: bytes)
    }

    static func base32(_ bytes: some Sequence<UInt8>) -> String {
        let alphabet = Array("abcdefghijklmnopqrstuvwxyz234567")
        var buffer = 0, bits = 0
        var result = ""
        for byte in bytes {
            buffer = (buffer << 8) | Int(byte)
            bits += 8
            while bits >= 5 {
                bits -= 5
                result.append(alphabet[(buffer >> bits) & 31])
            }
        }
        if bits > 0 { result.append(alphabet[(buffer << (5 - bits)) & 31]) }
        return result
    }
}
