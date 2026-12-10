import AVFoundation
import Foundation
import UIKit

enum RunnerFeedbackKind: String, CaseIterable, Sendable {
    case touch
    case press
    case action
    case open
    case close
    case select
    case deselect
    case lift
    case step
    case drop
    case cancel
    case done
    case undo
    case confirm
    case warning
    case celebrate
}

@MainActor
final class RunnerFeedbackEngine {
    var soundEnabled = true
    var hapticsEnabled = true

    private let selection = UISelectionFeedbackGenerator()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notification = UINotificationFeedbackGenerator()
    private let audio = RunnerSynthesizedAudioPlayer()
    private var prepareTask: Task<Void, Never>?

    init() {
        prepare()
    }

    func configure(sound: Bool, haptics: Bool) {
        soundEnabled = sound
        hapticsEnabled = haptics
        if sound {
            audio.warmUpIfNeeded()
        }
    }

    func fire(_ kind: RunnerFeedbackKind, sound: Bool = true, haptics: Bool = true) {
        if haptics && hapticsEnabled {
            playHaptic(kind)
        }
        if sound && soundEnabled {
            audio.play(kind)
        }
    }

    func testHaptics() {
        medium.impactOccurred(intensity: 0.95)
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(120))
            self?.medium.impactOccurred(intensity: 0.95)
            self?.schedulePrepare()
        }
    }

    private func playHaptic(_ kind: RunnerFeedbackKind) {
        switch kind {
        case .touch, .deselect:
            light.impactOccurred(intensity: 0.45)
        case .press, .close:
            light.impactOccurred(intensity: 0.65)
        case .select:
            medium.impactOccurred(intensity: 0.6)
        case .step:
            selection.selectionChanged()
        case .open:
            medium.impactOccurred(intensity: 0.72)
        case .lift:
            medium.impactOccurred(intensity: 0.88)
        case .action:
            heavy.impactOccurred(intensity: 0.9)
        case .drop:
            heavy.impactOccurred(intensity: 1.0)
        case .cancel:
            playSequence([(.light, 0.55, 0), (.light, 0.55, 45)])
        case .done:
            notification.notificationOccurred(.success)
            playSequence([(.medium, 0.85, 0), (.heavy, 0.95, 70)])
        case .undo:
            playSequence([(.medium, 0.65, 0), (.light, 0.55, 60)])
        case .confirm:
            notification.notificationOccurred(.success)
            playSequence([(.medium, 0.75, 0), (.medium, 0.9, 60)])
        case .warning:
            notification.notificationOccurred(.warning)
        case .celebrate:
            notification.notificationOccurred(.success)
            playSequence([(.medium, 0.8, 0), (.medium, 0.85, 75), (.heavy, 1.0, 150)])
        }
        schedulePrepare()
    }

    private func playSequence(_ steps: [(UIImpactFeedbackGenerator.FeedbackStyle, CGFloat, Int)]) {
        for (style, intensity, delayMs) in steps {
            if delayMs == 0 {
                impact(style: style, intensity: intensity)
            } else {
                Task { @MainActor [weak self] in
                    try? await Task.sleep(for: .milliseconds(delayMs))
                    self?.impact(style: style, intensity: intensity)
                }
            }
        }
    }

    private func impact(style: UIImpactFeedbackGenerator.FeedbackStyle, intensity: CGFloat) {
        switch style {
        case .light: light.impactOccurred(intensity: intensity)
        case .medium: medium.impactOccurred(intensity: intensity)
        case .heavy: heavy.impactOccurred(intensity: intensity)
        default: medium.impactOccurred(intensity: intensity)
        }
    }

    private func schedulePrepare() {
        guard prepareTask == nil else { return }
        prepareTask = Task { @MainActor [weak self] in
            await Task.yield()
            self?.prepareTask = nil
            self?.prepare()
        }
    }

    private func prepare() {
        selection.prepare()
        light.prepare()
        medium.prepare()
        heavy.prepare()
        notification.prepare()
    }
}

final class RunnerSynthesizedAudioPlayer: @unchecked Sendable {
    private let queue = DispatchQueue(label: "\(AppIdentity.loggerSubsystem).runner-synth-audio", qos: .userInteractive)
    private var wavCache: [RunnerFeedbackKind: Data] = [:]
    private var activePlayers: [AVAudioPlayer] = []
    private var sessionConfigured = false

    func warmUpIfNeeded() {
        queue.async { [weak self] in
            self?.configureSessionIfNeeded()
        }
    }

    func play(_ kind: RunnerFeedbackKind) {
        queue.async { [weak self] in
            guard let self else { return }
            configureSessionIfNeeded()
            let data = wavCache[kind] ?? {
                let rendered = RunnerSoundSynthesizer.renderWAV(for: kind)
                wavCache[kind] = rendered
                return rendered
            }()
            activePlayers.removeAll { !$0.isPlaying }
            do {
                let player = try AVAudioPlayer(data: data)
                player.volume = 0.55
                player.prepareToPlay()
                player.play()
                activePlayers.append(player)
            } catch {
                sessionConfigured = false
            }
        }
    }

    private func configureSessionIfNeeded() {
        guard !sessionConfigured else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
            sessionConfigured = true
        } catch {
            sessionConfigured = false
        }
    }
}
