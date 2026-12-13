import Foundation
import UIKit

struct LocalMediaFileStore {
    private let explicitRoot: URL?
    private let fileManager: FileManager

    init(fileManager: FileManager = .default, rootDirectory: URL? = nil) {
        self.fileManager = fileManager
        explicitRoot = rootDirectory
    }

    func save(capturedMedia: CapturedMedia) throws -> MediaAttachment {
        switch capturedMedia {
        case .photo(let image):
            guard let data = image.jpegData(compressionQuality: 0.88) else {
                throw LocalMediaFileStoreError.cannotEncodePhoto
            }
            let attachment = makeAttachment(id: UUID(), kind: .photo, fileExtension: "jpg")
            try publish(attachment) { staged in
                try data.write(to: staged, options: [.atomic, .completeFileProtection])
            }
            return attachment
        case .video(let temporaryURL):
            let attachment = makeAttachment(id: UUID(), kind: .video, fileExtension: "mov")
            try saveFile(from: temporaryURL, attachment: attachment)
            return attachment
        }
    }

    func saveVoiceAudio(from temporaryURL: URL, transcript: String?, id: UUID = UUID()) throws -> MediaAttachment {
        let attachment = makeAttachment(id: id, kind: .audio, fileExtension: "m4a", transcript: transcript)
        try saveFile(from: temporaryURL, attachment: attachment)
        return attachment
    }

    func url(for attachment: MediaAttachment) -> URL {
        let directory = explicitRoot ?? AppStorageDirectory.applicationSupportSubdirectory(fileManager: fileManager)
        return (try? checkedURL(for: attachment, in: directory))
            ?? directory.appendingPathComponent(".unavailable-media")
    }

    func delete(_ attachment: MediaAttachment) throws {
        let fileURL = try checkedURL(for: attachment, in: preparedRoot())
        do {
            try requireRegularFile(fileURL)
            try fileManager.removeItem(at: fileURL)
        } catch let error as CocoaError where error.code == .fileNoSuchFile || error.code == .fileReadNoSuchFile {
            // An already removed file is the only successful no-op.
            return
        }
    }

    private func makeAttachment(
        id: UUID, kind: MediaKind, fileExtension: String, transcript: String? = nil
    ) -> MediaAttachment {
        MediaAttachment(
            id: id,
            kind: kind,
            relativePath: "Media/\(id.uuidString).\(fileExtension)",
            createdAt: Date(),
            transcript: transcript
        )
    }

    private func preparedRoot() throws -> URL {
        try explicitRoot ?? AppStorageDirectory.preparedApplicationSupportSubdirectory(fileManager: fileManager)
    }

    private func checkedURL(for attachment: MediaAttachment, in root: URL) throws -> URL {
        let parts = attachment.relativePath.split(separator: "/", omittingEmptySubsequences: false)
        // Preserve historical room/<id>/… and cart/<id>/… paths. Do not let a
        // damaged attachment reference delete a directory, a database or a link.
        guard (parts.count == 2 && parts.first == "Media")
            || (parts.count == 3 && (parts.first == "room" || parts.first == "cart")),
              parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\0") })
        else { throw LocalMediaFileStoreError.invalidFile }
        let base = root.resolvingSymlinksInPath()
        let url = base.appendingPathComponent(attachment.relativePath, isDirectory: false)
        guard url.resolvingSymlinksInPath().standardizedFileURL.path == url.standardizedFileURL.path else {
            throw LocalMediaFileStoreError.invalidFile
        }
        return url
    }

    private func requireRegularFile(_ url: URL) throws {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
        guard values.isRegularFile == true, values.isSymbolicLink != true else {
            throw LocalMediaFileStoreError.invalidFile
        }
    }

    private func saveFile(from source: URL, attachment: MediaAttachment) throws {
        try requireRegularFile(source)
        let destination = try checkedURL(for: attachment, in: preparedRoot())
        if fileManager.fileExists(atPath: destination.path) {
            // A recovered draft can already have a committed file. Reuse it
            // only if the content is identical; never replace an existing copy.
            try requireRegularFile(destination)
            guard fileManager.contentsEqual(atPath: source.path, andPath: destination.path) else {
                throw CocoaError(.fileWriteFileExists)
            }
            return
        }
        try publish(attachment) { staged in
            try fileManager.copyItem(at: source, to: staged)
        }
    }

    /// The caller owns the source until the attachment metadata is durable.
    /// Publish only a fully written, protected copy; never change old attachments.
    private func publish(_ attachment: MediaAttachment, write: (URL) throws -> Void) throws {
        let destination = try checkedURL(for: attachment, in: preparedRoot())
        let directory = destination.deletingLastPathComponent()
        let attributes: [FileAttributeKey: Any] = [.protectionKey: FileProtectionType.complete]
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true, attributes: attributes)
        let staging = directory.appendingPathComponent(".writing-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: staging, withIntermediateDirectories: false, attributes: attributes)
        defer { try? fileManager.removeItem(at: staging) }
        let staged = staging.appendingPathComponent("attachment")
        try write(staged)
        try fileManager.setAttributes(attributes, ofItemAtPath: staged.path)
        try fileManager.moveItem(at: staged, to: destination)
    }
}

enum LocalMediaFileStoreError: LocalizedError {
    case cannotEncodePhoto
    case invalidFile

    var errorDescription: String? {
        switch self {
        case .cannotEncodePhoto:
            "Не удалось сохранить фото."
        case .invalidFile:
            "Некорректная ссылка на медиафайл."
        }
    }
}
