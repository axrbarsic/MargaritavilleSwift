import Foundation
import OSLog

struct RunnerListStorage: Sendable {
    private static let logger = Logger(subsystem: AppIdentity.loggerSubsystem, category: "RunnerListStorage")

    let fileURL: URL

    init(fileURL: URL? = nil) {
        if let fileURL {
            self.fileURL = fileURL
        } else {
            self.fileURL = AppStorageDirectory.applicationSupportSubdirectory()
                .appendingPathComponent("runner-list.json")
        }
    }

    func load() -> RunnerListSnapshot {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return .empty
        }
        do {
            let data = try Data(contentsOf: fileURL)
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .millisecondsSince1970
            let decoded = try decoder.decode(RunnerListSnapshot.self, from: data)
            return RunnerListEngine.sanitize(decoded)
        } catch {
            Self.logger.error("Failed to decode runner list, falling back to empty: \(error.localizedDescription, privacy: .public)")
            return .empty
        }
    }

    func save(_ snapshot: RunnerListSnapshot) -> Bool {
        do {
            let directory = fileURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .millisecondsSince1970
            let data = try encoder.encode(RunnerListEngine.sanitize(snapshot))
            try data.write(to: fileURL, options: [.atomic])
            return true
        } catch {
            Self.logger.error("Failed to save runner list: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
