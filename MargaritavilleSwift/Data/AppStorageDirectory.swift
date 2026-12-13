import Foundation

enum AppStorageDirectory {
    // Serialize the one-time copy and keep the test override under the same lock.
    private static let lock = NSLock()
    private nonisolated(unsafe) static var applicationSupportOverride: URL?

    static func configureApplicationSupportOverride(_ directory: URL?) {
        lock.withLock { applicationSupportOverride = directory }
    }

    /// For legacy read-only URL consumers. This fallback never creates a blank
    /// destination after a failed migration. Writers must use the throwing API.
    static func applicationSupportSubdirectory(
        fileManager: FileManager = .default
    ) -> URL {
        do {
            return try preparedApplicationSupportSubdirectory(fileManager: fileManager)
        } catch {
            if let override = lock.withLock({ applicationSupportOverride }) { return override }
            let base = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? fileManager.temporaryDirectory
            return base.appendingPathComponent(AppIdentity.applicationSupportDirectoryName, isDirectory: true)
        }
    }

    static func preparedApplicationSupportSubdirectory(
        fileManager: FileManager = .default
    ) throws -> URL {
        if let override = lock.withLock({ applicationSupportOverride }) {
            try fileManager.createDirectory(at: override, withIntermediateDirectories: true)
            return override
        }
        let support = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return try prepare(in: support, fileManager: fileManager)
    }

    static func prepare(in support: URL, fileManager: FileManager = .default) throws -> URL {
        try lock.withLock {
            let destination = support.appendingPathComponent(
                AppIdentity.applicationSupportDirectoryName, isDirectory: true
            )
            if try directoryExists(at: destination) { return destination }

            for name in AppIdentity.legacyApplicationSupportDirectoryNames {
                let source = support.appendingPathComponent(name, isDirectory: true)
                guard try directoryExists(at: source) else { continue }
                // The copy remains invisible under a unique sibling until complete.
                // Only this attempt's staging directory is disposable, never the source.
                let staging = support.appendingPathComponent(".migration-\(UUID().uuidString)", isDirectory: true)
                try fileManager.createDirectory(at: staging, withIntermediateDirectories: false)
                defer { try? fileManager.removeItem(at: staging) }
                let stagedCopy = staging.appendingPathComponent("payload", isDirectory: true)
                try fileManager.copyItem(at: source, to: stagedCopy)
                try fileManager.moveItem(at: stagedCopy, to: destination)
                return destination
            }

            try fileManager.createDirectory(at: destination, withIntermediateDirectories: true)
            return destination
        }
    }

    // Do not treat a permissions/protected-data error as a missing directory.
    private static func directoryExists(at url: URL) throws -> Bool {
        do {
            let values = try url.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink != true else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return true
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile || error.code == .fileNoSuchFile {
            return false
        }
    }
}
