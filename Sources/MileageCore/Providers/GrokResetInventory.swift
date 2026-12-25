import Foundation

/// Decode the single GetRemainingResets RPC. Redemption IDs are used only for deduplication.
/// Reject incomplete responses, including valid-looking messages followed by a failed RPC.
enum GrokResetInventory {
    private static let invalid = ProviderError.decoding("Invalid Grok reset inventory")

    static func parse(_ data: Data, status: String?, now: Date) throws -> [UsageResetGrant] {
        guard data.count <= 262144, status == nil || status == "0" else { throw invalid }
        var bytes = data
        var success = status == "0"
        var seen = Set<Data>()
        var counts: [Date: Int] = [:]
        var receivedMessage = false
        while !bytes.isEmpty {
            guard bytes.count >= 5 else { throw invalid }
            let flag = bytes.removeFirst()
            let length = bytes.prefix(4).reduce(0) { ($0 << 8) | Int($1) }
            bytes = bytes.dropFirst(4)
            guard length <= bytes.count else { throw invalid }
            let frame = bytes.prefix(length)
            bytes = bytes.dropFirst(length)
            if flag == 0x80 {
                let statuses = String(decoding: frame, as: UTF8.self).split(whereSeparator: \.isNewline)
                    .compactMap { line -> String? in
                        let parts = line.split(separator: ":", maxSplits: 1)
                        guard parts.count == 2, parts[0].lowercased() == "grpc-status" else { return nil }
                        return parts[1].trimmingCharacters(in: .whitespaces)
                    }
                guard bytes.isEmpty, statuses == ["0"] else { throw invalid }
                success = true
                break
            }
            guard flag == 0 else { throw invalid }
            receivedMessage = true
            let records = try fields(frame).messages[10] ?? []
            guard frame.isEmpty || !records.isEmpty else { throw invalid }
            for record in records {
                let token = try fields(record).messages
                guard let id = token[10]?.first, !id.isEmpty, let stamp = token[30]?.first else { throw invalid }
                let timestamp = try fields(stamp).integers
                let nanos = timestamp[2] ?? 0
                guard let seconds = timestamp[1], seconds <= 253402300799, nanos < 1_000_000_000 else {
                    throw invalid
                }
                let expiry = Date(timeIntervalSince1970: Double(seconds) + Double(nanos) / 1e9)
                if expiry > now, seen.insert(id).inserted { counts[expiry, default: 0] += 1 }
            }
        }
        guard success, receivedMessage else { throw invalid }
        return counts.map { UsageResetGrant(count: $0.value, expiresAt: $0.key) }
    }

    private struct Fields {
        var messages: [UInt64: [Data]] = [:]
        var integers: [UInt64: UInt64] = [:]
    }

    private static func fields(_ data: Data) throws -> Fields {
        var bytes = data
        var result = Fields()
        while !bytes.isEmpty {
            let tag = try varint(&bytes)
            let number = tag >> 3
            guard (1...536870911).contains(number) else { throw invalid }
            let length: Int
            switch tag & 7 {
            case 0:
                result.integers[number] = try varint(&bytes)
                continue
            case 1: length = 8
            case 2:
                let count = try varint(&bytes)
                guard count <= bytes.count else { throw invalid }
                length = Int(count)
                result.messages[number, default: []].append(bytes.prefix(length))
            case 5: length = 4
            default: throw invalid
            }
            guard length <= bytes.count else { throw invalid }
            bytes = bytes.dropFirst(length)
        }
        return result
    }

    private static func varint(_ bytes: inout Data) throws -> UInt64 {
        var result: UInt64 = 0
        for shift in stride(from: 0, through: 63, by: 7) {
            guard !bytes.isEmpty else { throw invalid }
            let byte = bytes.removeFirst()
            guard shift < 63 || byte < 2 else { throw invalid }
            result |= UInt64(byte & 127) << shift
            if byte < 128 { return result }
        }
        throw invalid
    }
}
