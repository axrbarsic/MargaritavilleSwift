import Foundation
import OSLog

struct RunnerListStorage: Sendable {
    private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "RunnerListStorage")

    private let customFileURL: URL?

    init(fileURL: URL? = nil) {
        customFileURL = fileURL
    }

    private func resolvedURL() throws -> URL {
        if let customFileURL { return customFileURL }
        return try AppStorageDirectory.preparedApplicationSupportSubdirectory()
            .appendingPathComponent("runner-list.json")
    }

    func load() throws -> RunnerListSnapshot {
        let url = try resolvedURL()
        do {
            let data = try Data(contentsOf: url)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .millisecondsSince1970
            let decoded = try decoder.decode(RunnerListSnapshot.self, from: data)
            return RunnerListEngine.sanitize(decoded)
        } catch CocoaError.fileReadNoSuchFile {
            // A genuine first launch is not a recovery failure. Do not use
            // fileExists: it can also return false when access was denied.
            return .empty
        } catch {
            Self.logger.error("Runner read failed: \(error.localizedDescription, privacy: .private)")
            throw error
        }
    }

    func save(_ snapshot: RunnerListSnapshot) throws {
        do {
            let fileURL = try resolvedURL()
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .millisecondsSince1970
            let data = try encoder.encode(RunnerListEngine.sanitize(snapshot))
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            Self.logger.error("Runner write failed: \(error.localizedDescription, privacy: .private)")
            throw error
        }
    }
}
