import Foundation

enum VoiceAttachmentTarget: Equatable, Hashable, Sendable {
    case room(RoomCell.ID)
    case cart(CartSection.ID)
    case unassigned

    var folder: String {
        switch self {
        case .room(let room):
            // Даже нестандартный номер не становится фрагментом пути к файлу.
            "room-" + room.utf8.map { String(format: "%02x", $0) }.joined()
        case .cart(let cart): "cart-\(cart)"
        case .unassigned: "unassigned"
        }
    }

    func attachments(in store: WorkSessionStore) -> [MediaAttachment]? {
        switch self {
        case .room(let id): store.room(id: id).map { $0.mediaAttachments ?? [] }
        case .cart(let id): store.cart(id: id).map { $0.mediaAttachments ?? [] }
        case .unassigned: nil
        }
    }

    func add(_ attachment: MediaAttachment, in store: WorkSessionStore) {
        switch self {
        case .room(let id): store.addRoomMedia(attachment, roomId: id)
        case .cart(let id): store.addCartMedia(attachment, cartId: id)
        case .unassigned: break
        }
    }

    func transcribed(_ text: String, id: UUID, in store: WorkSessionStore) {
        switch self {
        case .room(let roomID): store.applyVoiceTranscript(text, attachmentID: id, roomID: roomID)
        case .cart(let cartID): store.applyVoiceTranscript(text, attachmentID: id, cartID: cartID)
        case .unassigned: break
        }
    }
}

enum VoiceDraftFiles {
    static func newURL(for target: VoiceAttachmentTarget) throws -> URL {
        let root = try AppStorageDirectory.preparedApplicationSupportSubdirectory()
        var drafts = root.appendingPathComponent("VoiceDrafts", isDirectory: true)
        let folder = drafts.appendingPathComponent(target.folder, isDirectory: true)
        try FileManager.default.createDirectory(
            at: folder, withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete]
        )
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try drafts.setResourceValues(values)
        return folder.appendingPathComponent(UUID().uuidString).appendingPathExtension("m4a")
    }

    static func pending(for target: VoiceAttachmentTarget) throws -> [URL] {
        let folder = try AppStorageDirectory.preparedApplicationSupportSubdirectory()
            .appendingPathComponent("VoiceDrafts", isDirectory: true)
            .appendingPathComponent(target.folder, isDirectory: true)
        let manager = FileManager.default
        guard manager.fileExists(atPath: folder.path) else { return [] }
        return try manager.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey]
        ).filter { url in
            guard identifier(for: url, target: target) != nil,
                  let info = try? url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            else { return false }
            return info.isRegularFile == true && info.isSymbolicLink != true && (info.fileSize ?? 0) > 0
        }
    }

    static func identifier(for url: URL, target: VoiceAttachmentTarget) -> UUID? {
        let folder = url.deletingLastPathComponent()
        guard url.isFileURL, url.pathExtension == "m4a",
              folder.lastPathComponent == target.folder,
              folder.deletingLastPathComponent().lastPathComponent == "VoiceDrafts"
        else { return nil }
        return UUID(uuidString: url.deletingPathExtension().lastPathComponent)
    }
}
