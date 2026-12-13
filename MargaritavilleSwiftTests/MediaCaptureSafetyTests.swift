import AVFoundation
import Foundation
import Testing
@testable import MargaritavilleSwift

@MainActor
@Test
func cameraNeverPromptsForMicAfterDeniedCameraOrForStillPhoto() async {
    var prompts = [AVMediaType]()
    let denied = await CaptureAccess.resolve(kind: .video) { type in
        prompts.append(type)
        return false
    }
    #expect(denied == .cameraDenied)
    #expect(prompts == [.video])
    prompts.removeAll()
    let photo = await CaptureAccess.resolve(kind: .photo) { type in
        prompts.append(type)
        return true
    }
    #expect(photo == .granted)
    #expect(prompts == [.video])
    prompts.removeAll()
    let movie = await CaptureAccess.resolve(kind: .video) { type in
        prompts.append(type)
        return type == .video
    }
    #expect(movie == .microphoneDenied)
    #expect(prompts == [.video, .audio])
}

@Test
func recordingDraftCannotMoveBetweenOwners() {
    let id = UUID()
    let room = VoiceAttachmentTarget.room("303")
    let file = URL(fileURLWithPath: "/synthetic/VoiceDrafts/\(room.folder)/\(id.uuidString).m4a")
    #expect(VoiceDraftFiles.identifier(for: file, target: room) == id)
    #expect(VoiceDraftFiles.identifier(for: file, target: .room("304")) == nil)
    #expect(VoiceDraftFiles.identifier(for: file, target: .cart(303)) == nil)
    #expect(!VoiceAttachmentTarget.room("../").folder.contains("/"))
}

private final class VoiceRetryRepository: WorkSessionRepository, @unchecked Sendable {
    private(set) var attempts = 0
    func loadSnapshot() throws -> WorkSessionSnapshot? { nil }
    func save(snapshot: WorkSessionSnapshot) -> StorageWriteReceipt {
        attempts += 1
        if attempts == 1 { return .completed(.failure(CocoaError(.fileWriteOutOfSpace))) }
        return .completed()
    }
}

@MainActor
@Test
func voiceDraftSurvivesFailedMetadataWriteAndRetriesExactlyOnce() async throws {
    let repository = VoiceRetryRepository()
    let store = WorkSessionStore(
        carts: [CartSection(id: 7, building: "A3", rooms: [])],
        hotelProfile: .margaritaville,
        repository: repository
    )
    let target = VoiceAttachmentTarget.cart(7)
    let delivery = VoiceAttachmentDelivery()
    let id = UUID()
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let dir = root.appendingPathComponent("VoiceDrafts/\(target.folder)")
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let url = dir.appendingPathComponent("\(id.uuidString).m4a")
    let original = Data("synthetic recording".utf8)
    try original.write(to: url)
    do {
        _ = try await delivery.archive(url, id: id, target: target, store: store, storageRoot: root)
        Issue.record("Failed receipt was treated as a durable save")
    } catch {
        #expect(repository.attempts == 1)
        #expect(try Data(contentsOf: url) == original)
    }
    let attachment = try await delivery.archive(url, id: id, target: target, store: store, storageRoot: root)
    #expect(repository.attempts == 2)
    #expect(!FileManager.default.fileExists(atPath: url.path))
    #expect(try Data(contentsOf: root.appendingPathComponent(attachment.relativePath)) == original)
    #expect(store.cart(id: 7)?.mediaAttachments?.map(\.id) == [id])
    store.removeCartMedia(attachment, cartId: 7)
    target.transcribed("late text", id: id, in: store)
    #expect(store.cart(id: 7)?.mediaAttachments == nil)
    #expect(store.cart(id: 7)?.note == nil)
}
