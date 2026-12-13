import AVFoundation
import Foundation
import Speech

private enum VoiceTranscriptionError: LocalizedError {
    case recorderUnavailable

    var errorDescription: String? { "Не удалось запустить запись" }
}

private final class ResumeGuard: @unchecked Sendable {
    private let lock = NSLock()
    private var done = false

    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if done { return false }
        done = true
        return true
    }
}

private func requestSpeechRecognitionPermission() async {
    await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
        SFSpeechRecognizer.requestAuthorization { _ in continuation.resume() }
    }
}

private func requestMicrophonePermission() async -> Bool {
    await withCheckedContinuation { continuation in
        AVAudioApplication.requestRecordPermission { allowed in
            continuation.resume(returning: allowed)
        }
    }
}

/// Запись живёт в защищённом черновике. «Стоп» передаёт его владельцу сразу:
/// закрытие экрана и доступность Speech не определяют судьбу оригинала.
@MainActor
final class VoiceTranscriptionService: VoiceTranscriptionServicing {
    private let audioCaptureOwnerID = UUID()
    private let destination: VoiceAttachmentTarget
    private let locale: Locale
    private var recorder: AVAudioRecorder?
    private var recordingURL: URL?
    private var activeSessionID: UUID?
    private var hasAudioSession = false
    private var onCompletion: CompletionHandler?
    private var onStatus: StatusHandler?
    private var onPhase: PhaseHandler?

    private var phase = VoiceCapturePhase.idle {
        didSet { onPhase?(phase) }
    }

    init(destination: VoiceAttachmentTarget = .unassigned, locale: Locale = Locale(identifier: "ru-RU")) {
        self.destination = destination
        self.locale = locale
    }

    func start(
        baseText: String,
        onTranscript: @escaping TranscriptHandler,
        onCompletion: CompletionHandler?,
        onStatus: @escaping StatusHandler,
        onPhase: @escaping PhaseHandler
    ) async {
        guard phase.canToggle, !phase.isRecording, !Task.isCancelled else { return }
        let sessionID = UUID()
        activeSessionID = sessionID
        self.onCompletion = onCompletion
        self.onStatus = onStatus
        self.onPhase = onPhase
        phase = .requestingPermission
        onStatus("Проверяю доступ...")
        let microphoneAllowed = await requestMicrophonePermission()
        guard activeSessionID == sessionID else { return }
        guard microphoneAllowed else {
            fail("Нет доступа к микрофону")
            return
        }
        // Отказ в Speech не препятствует записи и не включает сетевую обработку.
        if SFSpeechRecognizer(locale: locale)?.supportsOnDeviceRecognition == true,
           SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            await requestSpeechRecognitionPermission()
        }
        guard activeSessionID == sessionID else { return }
        phase = .starting
        onStatus("Запускаю микрофон...")
        do {
            let destination = self.destination
            let url = try await Task.detached { try VoiceDraftFiles.newURL(for: destination) }.value
            guard activeSessionID == sessionID else { return }
            try beginRecording(at: url)
            phase = .recording
            onStatus("Идёт запись...")
        } catch {
            guard activeSessionID == sessionID else { return }
            fail("Ошибка записи: \(error.localizedDescription)")
        }
    }

    func stop() {
        guard phase == .recording, let url = recordingURL else { return }
        phase = .finishing
        recorder?.stop()
        recorder = nil
        recordingURL = nil
        deactivateSession()
        let completion = onCompletion
        endSession(phase: .idle, status: "Готово к записи")
        completion?(VoiceTranscriptionResult(transcript: nil, audioURL: url))
    }

    func cancel() {
        // Не уничтожаем уже записанный звук при закрытии карточки.
        if phase == .recording {
            stop()
        } else {
            endSession(phase: .idle, status: "Готово к записи")
        }
    }

    private func beginRecording(at url: URL) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .default, options: [])
        try session.setActive(true)
        hasAudioSession = true
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 44_100,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let recorder = try AVAudioRecorder(url: url, settings: settings)
        guard recorder.record() else {
            throw VoiceTranscriptionError.recorderUnavailable
        }
        self.recorder = recorder
        recordingURL = url
        AudioCaptureActivityMonitor.shared.begin(ownerID: audioCaptureOwnerID)
    }

    private func fail(_ message: String) {
        deactivateSession()
        endSession(phase: .failed(message), status: message)
    }

    private func endSession(phase: VoiceCapturePhase, status: String) {
        activeSessionID = nil
        self.phase = phase
        onStatus?(status)
        onCompletion = nil
        onStatus = nil
        onPhase = nil
    }

    private func deactivateSession() {
        guard hasAudioSession else { return }
        hasAudioSession = false
        AudioCaptureActivityMonitor.shared.end(ownerID: audioCaptureOwnerID)
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    /// Вызывается только для уже сохранённого вложения. Никакого сетевого fallback.
    static func transcribeLocally(_ url: URL) async -> String? {
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ru-RU")),
              recognizer.supportsOnDeviceRecognition, recognizer.isAvailable
        else { return nil }
        let request = SFSpeechURLRecognitionRequest(url: url)
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        request.addsPunctuation = true
        let gate = ResumeGuard()
        var task: SFSpeechRecognitionTask?
        var timeout: Task<Void, Never>?
        defer {
            timeout?.cancel()
            task?.cancel()
        }
        return await withCheckedContinuation { continuation in
            task = recognizer.recognitionTask(with: request) { @Sendable result, error in
                guard result?.isFinal == true || error != nil, gate.claim() else { return }
                continuation.resume(returning: result?.isFinal == true ? result?.bestTranscription.formattedString : nil)
            }
            timeout = Task {
                do { try await Task.sleep(for: .seconds(90)) } catch { return }
                if gate.claim() { continuation.resume(returning: nil) }
            }
        }
    }
}
