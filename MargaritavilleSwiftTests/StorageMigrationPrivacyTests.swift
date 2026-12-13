import Foundation
import Testing
@testable import MargaritavilleSwift

private func temporaryPrivacyDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("media-privacy-test-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

/// Simulate an incomplete copy without changing device storage or filling a disk.
private final class InterruptedPrivacyCopy: FileManager, @unchecked Sendable {
    override func copyItem(at srcURL: URL, to dstURL: URL) throws {
        try createDirectory(at: dstURL, withIntermediateDirectories: true)
        try Data([0x01]).write(to: dstURL.appendingPathComponent("partial"))
        throw CocoaError(.fileWriteOutOfSpace)
    }
}

@Test
func appDirectoryMigrationCanRetryWithoutExposingAnIncompleteCopy() throws {
    let base = try temporaryPrivacyDirectory()
    defer { try? FileManager.default.removeItem(at: base) }
    let legacy = try #require(AppIdentity.legacyApplicationSupportDirectoryNames.first)
    let source = base.appendingPathComponent(legacy, isDirectory: true)
    let expected = base.appendingPathComponent(AppIdentity.applicationSupportDirectoryName, isDirectory: true)
    try FileManager.default.createDirectory(at: source, withIntermediateDirectories: true)
    let original = source.appendingPathComponent("session")
    try Data([0x23]).write(to: original)

    #expect(throws: CocoaError.self) {
        try AppStorageDirectory.prepare(in: base, fileManager: InterruptedPrivacyCopy())
    }
    #expect(!FileManager.default.fileExists(atPath: expected.path))
    #expect(try FileManager.default.contentsOfDirectory(atPath: base.path) == [legacy])
    #expect(try Data(contentsOf: original) == Data([0x23]))

    let directory = try AppStorageDirectory.prepare(in: base)
    let copiedFile = directory.appendingPathComponent("session")
    #expect(try Data(contentsOf: copiedFile) == Data([0x23]))
    try Data([0x45]).write(to: copiedFile)
    #expect(try AppStorageDirectory.prepare(in: base) == directory)
    #expect(try Data(contentsOf: copiedFile) == Data([0x45]))
    #expect(try Data(contentsOf: original) == Data([0x23]))
}

@Test
func appDirectoryRefusesToReplaceAnExistingNonDirectory() throws {
    let base = try temporaryPrivacyDirectory()
    defer { try? FileManager.default.removeItem(at: base) }
    let existing = base.appendingPathComponent(AppIdentity.applicationSupportDirectoryName)
    try Data([0x22]).write(to: existing)
    #expect(throws: (any Error).self) { try AppStorageDirectory.prepare(in: base) }
    #expect(try Data(contentsOf: existing) == Data([0x22]))
}

#if canImport(UIKit)
@Test
func voiceFileRetryIsIdempotentAndDifferentBytesNeverReplaceAnExistingClip() throws {
    let base = try temporaryPrivacyDirectory()
    defer { try? FileManager.default.removeItem(at: base) }
    let source = base.appendingPathComponent("voice.m4a")
    let fileStore = LocalMediaFileStore(rootDirectory: base)
    let id = UUID()
    let original = Data([0x31, 0x32])
    try original.write(to: source)
    let first = try fileStore.saveVoiceAudio(from: source, transcript: nil, id: id)
    let second = try fileStore.saveVoiceAudio(from: source, transcript: nil, id: id)
    #expect(first.id == second.id && first.relativePath == second.relativePath)
    let saved = fileStore.url(for: first)
    #expect(try Data(contentsOf: saved) == original)
    #expect(try Data(contentsOf: source) == original)
    #if !targetEnvironment(simulator)
    let attrs = try FileManager.default.attributesOfItem(atPath: saved.path)
    #expect(attrs[.protectionKey] as? FileProtectionType == FileProtectionType.complete)
    #endif
    try Data([0x99]).write(to: source)
    #expect(throws: CocoaError.self) {
        try fileStore.saveVoiceAudio(from: source, transcript: nil, id: id)
    }
    #expect(try Data(contentsOf: saved) == original)
    try fileStore.delete(first)
    try fileStore.delete(first)
    #expect(!FileManager.default.fileExists(atPath: saved.path))
    #expect(try Data(contentsOf: source) == Data([0x99]))
}

@Test
func failedMediaSaveCleansOnlyItsStagedCopyAndKeepsTheSource() throws {
    let base = try temporaryPrivacyDirectory()
    defer { try? FileManager.default.removeItem(at: base) }
    let source = base.appendingPathComponent("voice.m4a")
    try Data([0x67]).write(to: source)
    let store = LocalMediaFileStore(fileManager: InterruptedPrivacyCopy(), rootDirectory: base)
    #expect(throws: CocoaError.self) {
        try store.saveVoiceAudio(from: source, transcript: nil)
    }
    #expect(try Data(contentsOf: source) == Data([0x67]))
    let media = base.appendingPathComponent("Media", isDirectory: true)
    #expect(try FileManager.default.contentsOfDirectory(atPath: media.path).isEmpty)
}

@Test
func invalidAttachmentCannotDeleteADirectory() throws {
    let base = try temporaryPrivacyDirectory()
    defer { try? FileManager.default.removeItem(at: base) }
    let existing = base.appendingPathComponent("Media/archive", isDirectory: true)
    try FileManager.default.createDirectory(at: existing, withIntermediateDirectories: true)
    let attachment = MediaAttachment(
        id: UUID(), kind: .audio, relativePath: "Media/archive", createdAt: Date()
    )
    #expect(throws: LocalMediaFileStoreError.self) {
        try LocalMediaFileStore(rootDirectory: base).delete(attachment)
    }
    #expect(FileManager.default.fileExists(atPath: existing.path))
}
#endif
