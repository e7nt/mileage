import Foundation

public extension LocalCLICredentials {
    static func antigravity(home: URL = FileManager.default.homeDirectoryForCurrentUser) throws -> Discovered {
        let cli = home.appending(path: ".local/bin/agy")
        let files = FileManager.default
        guard files.isExecutableFile(atPath: cli.path),
              files.fileExists(atPath: home.appending(path: ".gemini/antigravity-cli").path) else {
            throw ProviderError.missingCredentials("Install the Antigravity CLI and sign in with agy.")
        }
        return Discovered(provider: .antigravity, credential: .antigravityCLI,
                          label: "Antigravity CLI", expiresAt: nil)
    }
}

/// Delegate authentication to the installed CLI. No shell, project configuration or stored tokens.
public struct AntigravityProvider: UsageProvider {
    public let id = ProviderID.antigravity
    private let executable: URL

    public init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
        executable = home.appending(path: ".local/bin/agy")
    }

    public func fetch(credential: ProviderCredential) async throws -> UsageSnapshot {
        guard credential == .antigravityCLI else {
            throw ProviderError.missingCredentials("Sign in with agy on this Mac.")
        }
        let process = Process()
        process.executableURL = executable
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.arguments = ["usage", "--json"]
        process.standardInput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        let pipe = Pipe()
        process.standardOutput = pipe
        try Task.checkCancellation()
        try process.run()
        let timeout = Task {
            try await Task.sleep(for: .seconds(30))
            if process.isRunning { process.terminate() }
        }
        defer { timeout.cancel() }
        let data = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Data, Error>) in
                DispatchQueue.global(qos: .utility).async {
                    do {
                        let output = try pipe.fileHandleForReading.readToEnd() ?? Data()
                        process.waitUntilExit()
                        continuation.resume(returning: output)
                    } catch {
                        if process.isRunning { process.terminate() }
                        continuation.resume(throwing: error)
                    }
                }
            }
        } onCancel: {
            if process.isRunning { process.terminate() }
        }
        try Task.checkCancellation()
        guard process.terminationReason == .exit else {
            throw ProviderError.decoding("Antigravity usage timed out")
        }
        guard process.terminationStatus == 0 else {
            throw ProviderError.missingCredentials("Check your sign-in with agy usage, then refresh Mileage.")
        }
        return try Self.parse(data)
    }

    static func parse(_ data: Data) throws -> UsageSnapshot {
        struct Response: Decodable {
            struct Command: Decodable {
                struct Usage: Decodable {
                    struct Group: Decodable {
                        struct Bucket: Decodable {
                            let window: String
                            let remaining_fraction: Double?
                            let reset_time: String?
                        }
                        let name: String
                        let buckets: [Bucket]
                    }
                    let groups: [Group]
                }
                let data: Usage
            }
            let command: Command
        }
        guard let response = try? JSONDecoder().decode(Response.self, from: data) else {
            throw ProviderError.decoding("Antigravity did not return a usage report")
        }
        var gauges: [QuotaGauge] = []
        var labels = Set<String>()
        for group in response.command.data.groups {
            let name = switch group.name.lowercased() {
            case "gemini models": "Gemini"
            case "claude and gpt models": "Claude/GPT"
            default: group.name
            }
            for bucket in group.buckets {
                let label = "\(name) \(bucket.window)"
                guard !name.isEmpty, !bucket.window.isEmpty, let remaining = bucket.remaining_fraction,
                      (0...1).contains(remaining), labels.insert(label).inserted else { continue }
                gauges.append(QuotaGauge(label: label, kind: .percentUsed((1 - remaining) * 100),
                                         resetsAt: bucket.reset_time.flatMap(FlexibleISO8601.date),
                                         isPrimary: gauges.isEmpty))
            }
        }
        guard !gauges.isEmpty else { throw ProviderError.decoding("Antigravity reported no quotas") }
        return UsageSnapshot(gauges: gauges, fetchedAt: Date(), resetInventoryKnown: false)
    }
}
