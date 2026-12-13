import Foundation

struct LocalWorkSessionRepository: WorkSessionRepository, @unchecked Sendable {
    private let writer = DispatchQueue(label: "\(AppIdentity.bundleIdentifier).legacy-writer", qos: .utility)
    private let fileManager: FileManager
    private var fileURL: URL {
        get throws {
            try AppStorageDirectory.preparedApplicationSupportSubdirectory(fileManager: fileManager)
                .appendingPathComponent("work-session.json")
        }
    }
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init(fileManager: FileManager = .default) {
        self.fileManager = fileManager

        encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601

        decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
    }

    func loadSnapshot() throws -> WorkSessionSnapshot? {
        let data: Data
        let url = try fileURL
        do {
            data = try Data(contentsOf: url)
        } catch CocoaError.fileReadNoSuchFile {
            return nil
        }
        if let snapshot = try? decoder.decode(WorkSessionSnapshot.self, from: data) {
            return snapshot
        }
        let legacyCarts = try decoder.decode([CartSection].self, from: data)
        return WorkSessionSnapshot(
            selection: WorkSessionStore.selectionState(from: legacyCarts),
            carts: legacyCarts
        )
    }

    func save(snapshot: WorkSessionSnapshot) -> StorageWriteReceipt {
        StorageWriteReceipt.enqueue(on: writer) { try saveLegacySnapshot(snapshot) }
    }

    func saveLegacySnapshot(_ snapshot: WorkSessionSnapshot) throws {
        let fileURL = try self.fileURL
        let directoryURL = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directoryURL, withIntermediateDirectories: true)

        let data = try encoder.encode(snapshot)
        let temporaryURL = directoryURL.appendingPathComponent(UUID().uuidString)
        try data.write(to: temporaryURL, options: [.atomic])

        if FileManager.default.fileExists(atPath: fileURL.path) {
            _ = try FileManager.default.replaceItemAt(fileURL, withItemAt: temporaryURL)
        } else {
            try FileManager.default.moveItem(at: temporaryURL, to: fileURL)
        }
    }
}
