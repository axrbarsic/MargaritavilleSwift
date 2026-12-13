import Foundation

extension WorkSessionStore {
    func updateTextNote(_ text: String, roomId: RoomCell.ID) {
        mutateRoom(roomId, history: { _, after, _ in
            (.roomTextNoteChanged, "\(after.id): текстовая заметка")
        }) { room in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            room.textNote = trimmed.isEmpty ? nil : text
            room.textNoteUpdatedAt = trimmed.isEmpty ? nil : Date()
        }
    }

    func updateVoiceTranscript(_ text: String, roomId: RoomCell.ID) {
        mutateRoom(roomId, history: { _, after, _ in
            (.roomVoiceTranscriptChanged, "\(after.id): голосовая заметка")
        }) { room in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            room.voiceTranscript = trimmed.isEmpty ? nil : text
            room.voiceTranscriptUpdatedAt = trimmed.isEmpty ? nil : Date()
        }
    }

    func addRoomMedia(_ attachment: MediaAttachment, roomId: RoomCell.ID) {
        mutateRoom(roomId, history: { _, after, _ in
            (.roomMediaAdded, "\(after.id): добавлено \(attachment.historyLabel)")
        }) { room in
            var attachments = room.mediaAttachments ?? []
            guard !attachments.contains(where: { $0.id == attachment.id }) else { return }
            attachments.insert(attachment, at: 0)
            room.replaceAttachments(attachments)
        }
    }

    func removeRoomMedia(_ attachment: MediaAttachment, roomId: RoomCell.ID) {
        mutateRoom(roomId, history: { _, after, _ in
            (.roomMediaAdded, "\(after.id): удалено \(attachment.historyLabel)")
        }) { room in
            guard let attachments = room.mediaAttachments, attachments.contains(where: { $0.id == attachment.id })
            else { return }
            room.replaceAttachments(attachments.filter { $0.id != attachment.id })
        }
    }

    func updateCartNote(_ text: String, cartId: CartSection.ID) {
        mutateCart(cartId, history: { _, after, _ in
            (.cartNoteChanged, "Тележка \(after.id): заметка")
        }) { cart in
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            cart.note = trimmed.isEmpty ? nil : text
            cart.noteUpdatedAt = trimmed.isEmpty ? nil : Date()
        }
    }

    func addCartMedia(_ attachment: MediaAttachment, cartId: CartSection.ID) {
        mutateCart(cartId, history: { _, after, _ in
            (.cartMediaAdded, "Тележка \(after.id): добавлено \(attachment.historyLabel)")
        }) { cart in
            var attachments = cart.mediaAttachments ?? []
            guard !attachments.contains(where: { $0.id == attachment.id }) else { return }
            attachments.insert(attachment, at: 0)
            cart.replaceAttachments(attachments)
        }
    }

    func removeCartMedia(_ attachment: MediaAttachment, cartId: CartSection.ID) {
        mutateCart(cartId, history: { _, after, _ in
            (.cartMediaAdded, "Тележка \(after.id): удалено \(attachment.historyLabel)")
        }) { cart in
            guard let attachments = cart.mediaAttachments, attachments.contains(where: { $0.id == attachment.id })
            else { return }
            cart.replaceAttachments(attachments.filter { $0.id != attachment.id })
        }
    }

    /// A delayed recognition result belongs to one specific clip, not the
    /// currently open screen. A deletion or a retry must not recreate it.
    @discardableResult
    func applyVoiceTranscript(
        _ text: String,
        attachmentID: UUID,
        roomID: RoomCell.ID? = nil,
        cartID: CartSection.ID? = nil
    ) -> Bool {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return false }

        func updated(_ attachments: [MediaAttachment]?) -> [MediaAttachment]? {
            guard var attachments, let index = attachments.firstIndex(where: { $0.id == attachmentID }),
                  attachments[index].kind == .audio,
                  attachments[index].cleanTranscript == nil else { return nil }
            attachments[index].transcript = clean
            return attachments
        }

        var applied = false
        switch (roomID, cartID) {
        case (.some(let roomID), nil):
            mutateRoom(roomID, history: { _, after, _ in
                (.roomVoiceTranscriptChanged, "\(after.id): голосовая заметка")
            }) { room in
                guard let attachments = updated(room.mediaAttachments) else { return }
                room.replaceAttachments(attachments)
                applied = true
            }
        case (nil, .some(let cartID)):
            mutateCart(cartID, history: { _, after, _ in
                (.cartNoteChanged, "Тележка \(after.id): голосовая заметка")
            }) { cart in
                guard let attachments = updated(cart.mediaAttachments) else { return }
                cart.replaceAttachments(attachments)
                applied = true
            }
        default:
            return false
        }
        return applied
    }
}

private extension RoomCell {
    mutating func replaceAttachments(_ attachments: [MediaAttachment]) {
        let next = reconciledVoiceText(
            current: voiceTranscript, previous: mediaAttachments ?? [], next: attachments
        )
        mediaAttachments = attachments.isEmpty ? nil : attachments
        guard next != voiceTranscript else { return }
        voiceTranscript = next
        voiceTranscriptUpdatedAt = next == nil ? nil : Date()
    }
}

private extension CartSection {
    mutating func replaceAttachments(_ attachments: [MediaAttachment]) {
        let next = reconciledVoiceText(
            current: note, previous: mediaAttachments ?? [], next: attachments, acceptsLegacyLatest: true
        )
        mediaAttachments = attachments.isEmpty ? nil : attachments
        guard next != note else { return }
        note = next
        noteUpdatedAt = next == nil ? nil : Date()
    }
}

/// Media is stored newest first. Rebuild only a known generated transcript;
/// never search/replace an arbitrary phrase inside an edited note.
private func reconciledVoiceText(
    current: String?,
    previous: [MediaAttachment],
    next: [MediaAttachment],
    acceptsLegacyLatest: Bool = false
) -> String? {
    let before = previous.reversed().compactMap(\.cleanTranscript)
    let after = next.reversed().compactMap(\.cleanTranscript)
    guard before != after else { return current }
    let replacement = after.isEmpty ? nil : after.joined(separator: "\n")
    if before.isEmpty { return current ?? replacement }
    guard let current else { return nil }
    let generated = before.joined(separator: "\n")
    if current == generated || (acceptsLegacyLatest && current == before.last) {
        return replacement
    }
    // The legacy recorder appended a whole transcript block to a manual prefix.
    let suffix = "\n" + generated
    if current.hasSuffix(suffix) {
        let prefix = String(current.dropLast(suffix.count))
        return replacement.map { prefix + "\n" + $0 } ?? prefix
    }
    return current
}

private extension MediaAttachment {
    var cleanTranscript: String? {
        guard kind == .audio,
              let clean = transcript?.trimmingCharacters(in: .whitespacesAndNewlines),
              !clean.isEmpty else { return nil }
        return clean
    }

    var historyLabel: String {
        switch kind {
        case .photo:
            "фото"
        case .video:
            "видео"
        case .audio:
            "голос"
        }
    }
}
