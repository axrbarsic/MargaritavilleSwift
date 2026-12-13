import Foundation
import Observation

/// Не принадлежит экрану. После «Стоп» сохранение доживает до подтверждения
/// хранилища, даже если карточку уже закрыли. Повтор использует тот же UUID.
@MainActor
@Observable
final class VoiceAttachmentDelivery {
    static let shared = VoiceAttachmentDelivery()
    private(set) var pending: [VoiceAttachmentTarget: Set<URL>] = [:]
    private(set) var errors: [VoiceAttachmentTarget: String] = [:]
    private(set) var saving = Set<URL>()

    func refresh(_ target: VoiceAttachmentTarget) async {
        do {
            let urls = try await Task.detached { try VoiceDraftFiles.pending(for: target) }.value
            guard !Task.isCancelled else { return }
            pending[target] = Set(urls).subtracting(saving)
        } catch {
            errors[target] = "Не удалось проверить сохранённые черновики."
        }
    }

    func submit(
        _ url: URL,
        target: VoiceAttachmentTarget,
        store: WorkSessionStore,
        onSaved: @escaping @MainActor () -> Void
    ) {
        guard let id = VoiceDraftFiles.identifier(for: url, target: target),
              saving.insert(url).inserted else { return }
        pending[target]?.remove(url)
        errors[target] = nil
        Task {
            do {
                let attachment = try await archive(url, id: id, target: target, store: store)
                saving.remove(url)
                pending[target]?.remove(url)
                onSaved()
                guard attachment.transcript == nil,
                      target.attachments(in: store)?.contains(where: { $0.id == id }) == true
                else { return }
                let audioURL = LocalMediaFileStore().url(for: attachment)
                if let text = await VoiceTranscriptionService.transcribeLocally(audioURL) {
                    target.transcribed(text, id: id, in: store)
                }
            } catch {
                saving.remove(url)
                pending[target, default: []].insert(url)
                errors[target] = "Не удалось прикрепить запись. Черновик сохранён."
            }
        }
    }

    func archive(
        _ url: URL,
        id: UUID,
        target: VoiceAttachmentTarget,
        store: WorkSessionStore,
        storageRoot: URL? = nil
    ) async throws -> MediaAttachment {
        guard VoiceDraftFiles.identifier(for: url, target: target) == id,
              target.attachments(in: store) != nil else { throw DeliveryError.targetMissing }
        let saved = try await Task.detached(priority: .userInitiated) {
            try LocalMediaFileStore(rootDirectory: storageRoot).saveVoiceAudio(from: url, transcript: nil, id: id)
        }.value
        guard target.attachments(in: store) != nil else { throw DeliveryError.targetMissing }
        if target.attachments(in: store)?.contains(where: { $0.id == id }) != true {
            target.add(saved, in: store)
        } else {
            store.retryPersistenceIfNeeded()
        }
        guard let attachment = target.attachments(in: store)?.first(where: { $0.id == id }),
              attachment.kind == .audio, attachment.relativePath == saved.relativePath
        else { throw DeliveryError.targetMissing }
        try await store.flushPendingPersistenceAndWait()
        try await Task.detached { try FileManager.default.removeItem(at: url) }.value
        return attachment
    }

    private enum DeliveryError: Error { case targetMissing }
}
