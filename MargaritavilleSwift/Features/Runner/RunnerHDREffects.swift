import QuartzCore
import SwiftUI
import UIKit

enum RunnerHDRPulseKind: Equatable, Sendable {
    /// Переключение статуса строки (жёлтый ↔ зелёный): мощный HDR-нагрев и долгое остывание.
    case statusToggle
    /// Перешагивание строки при перетаскивании за ≡.
    case dragStep
    /// Приземление строки после перетаскивания за ≡.
    case reorderDrop
    /// Волна при сортировке «По алфавиту» / обновлении «Состав» / «Новый список».
    case listWave
    /// Праздничный максимальный HDR-всплеск при 100% готовности листа.
    case celebrate

    var envelope: RoomHDRPulseEnvelope {
        switch self {
        case .statusToggle:
            RoomHDRPulseEnvelope(
                riseDuration: 0.12,
                peakTime: 0.34,
                fadeDuration: 2.05,
                cleanupTime: 2.50,
                brightnessMultiplier: 3.6
            )
        case .dragStep:
            RoomHDRPulseEnvelope(
                riseDuration: 0.04,
                peakTime: 0.09,
                fadeDuration: 0.42,
                cleanupTime: 0.56,
                brightnessMultiplier: 2.8
            )
        case .reorderDrop:
            RoomHDRPulseEnvelope(
                riseDuration: 0.07,
                peakTime: 0.20,
                fadeDuration: 1.45,
                cleanupTime: 1.75,
                brightnessMultiplier: 3.2
            )
        case .listWave:
            RoomHDRPulseEnvelope(
                riseDuration: 0.09,
                peakTime: 0.22,
                fadeDuration: 1.25,
                cleanupTime: 1.60,
                brightnessMultiplier: 3.0
            )
        case .celebrate:
            RoomHDRPulseEnvelope(
                riseDuration: 0.12,
                peakTime: 0.45,
                fadeDuration: 2.30,
                cleanupTime: 2.85,
                brightnessMultiplier: 4.0
            )
        }
    }
}

struct RunnerHDRPulseEvent: Equatable, Sendable {
    let generation: Int
    let kind: RunnerHDRPulseKind
    let isGreen: Bool
    let startedAt: Date

    func heat(at date: Date) -> CGFloat {
        kind.envelope.heat(startedAt: startedAt, now: date)
    }

    func isActive(at date: Date) -> Bool {
        date.timeIntervalSince(startedAt) < kind.envelope.totalDuration
    }
}

struct RunnerHDRColorComponents: Equatable, Sendable {
    let red: CGFloat
    let green: CGFloat
    let blue: CGFloat

    static let runnerYellow = RunnerHDRColorComponents(red: 1.000, green: 0.949, blue: 0.227)
    static let runnerGreen = RunnerHDRColorComponents(red: 0.145, green: 0.827, blue: 0.400)
    static let vividYellow = RunnerHDRColorComponents(red: 1.000, green: 0.769, blue: 0.000)
    static let vividGreen = RunnerHDRColorComponents(red: 0.000, green: 0.898, blue: 0.141)
    static let runnerCTA = RunnerHDRColorComponents(red: 0.118, green: 1.000, blue: 0.353)

    static func forBanner(done: Bool, vivid: Bool = false) -> RunnerHDRColorComponents {
        if vivid {
            return done ? .vividGreen : .vividYellow
        }
        return done ? .runnerGreen : .runnerYellow
    }

    var swiftUIColor: Color {
        Color(red: Double(red), green: Double(green), blue: Double(blue))
    }
}

/// Самодостаточный HDR/EDR-слой: НЕ должен оборачиваться снаружи в SwiftUI `.clipShape`,
/// иначе iOS может создать 8-bit SDR mask layer и обрезать пиковую яркость до 1.0.
/// Скругление выполняется нативным `CAShapeLayer` прямо внутри `RunnerHDRGlowUIView`.
struct RunnerHDRGlowOverlay: View {
    let components: RunnerHDRColorComponents
    let heat: CGFloat
    let intensity: CGFloat
    let cornerRadius: CGFloat
    let seed: Double

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if heat > 0.002 {
            let effectiveIntensity = reduceMotion ? min(intensity, 1.4) : intensity
            ZStack {
                // Настоящий OLED EDR/HDR-слой напрямую в CoreAnimation композиторе.
                RunnerHDRCanvasView(
                    components: components,
                    intensity: effectiveIntensity,
                    cornerRadius: cornerRadius,
                    seed: seed
                )
                .opacity(Double(heat))

                // Сочный SDR-подсвет поверх для максимальной насыщенности на любой яркости экрана.
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(components.swiftUIColor)
                    .blendMode(.plusLighter)
                    .opacity(Double(heat) * 0.55)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

private struct RunnerHDRCanvasView: UIViewRepresentable {
    let components: RunnerHDRColorComponents
    let intensity: CGFloat
    let cornerRadius: CGFloat
    let seed: Double

    func makeUIView(context: Context) -> RunnerHDRGlowUIView {
        RunnerHDRGlowUIView()
    }

    func updateUIView(_ view: RunnerHDRGlowUIView, context: Context) {
        view.apply(
            components: components,
            intensity: intensity,
            cornerRadius: cornerRadius,
            seed: seed
        )
    }
}

private final class RunnerHDRGlowUIView: UIView {
    private var components = RunnerHDRColorComponents.runnerGreen
    private var intensity: CGFloat = 3.0
    private var cornerRadius: CGFloat = 12
    private var seed: Double = 0
    private var hasApplied = false
    private let maskLayer = CAShapeLayer()
    private var lastMaskBounds = CGRect.null
    private var lastMaskRadius: CGFloat = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        isUserInteractionEnabled = false
        backgroundColor = .clear
        contentMode = .redraw
        layer.contentsScale = UIScreen.main.scale
        layer.contentsFormat = .RGBA16Float
        layer.drawsAsynchronously = true
        configureDynamicRange()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        nil
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        updateMaskIfNeeded()
    }

    func apply(
        components: RunnerHDRColorComponents,
        intensity: CGFloat,
        cornerRadius: CGFloat,
        seed: Double
    ) {
        let displayChanged = !hasApplied
            || self.components != components
            || self.intensity != intensity
            || self.seed != seed
        let maskChanged = !hasApplied || self.cornerRadius != cornerRadius
        guard displayChanged || maskChanged else { return }

        self.components = components
        self.intensity = intensity
        self.cornerRadius = cornerRadius
        self.seed = seed
        hasApplied = true

        if displayChanged {
            configureDynamicRange()
            setNeedsDisplay()
        }
        if maskChanged {
            updateMaskIfNeeded()
        }
    }

    override func draw(_ rect: CGRect) {
        guard let context = UIGraphicsGetCurrentContext(), !bounds.isEmpty else { return }
        let headroom = targetHeadroom
        configureDynamicRange()
        RoomHDRRuntime.configure(context: context, targetHeadroom: headroom)

        context.clear(rect)
        let rgb = (red: components.red, green: components.green, blue: components.blue)
        context.setFillColor(
            RoomHDRRuntime.extendedColor(components: rgb, targetHeadroom: headroom, alpha: 1)
        )
        context.fill(rect)
        RoomHDRRuntime.drawSameColorLift(
            in: rect,
            context: context,
            components: rgb,
            targetHeadroom: headroom,
            seed: seed
        )
    }

    private var targetHeadroom: CGFloat {
        RoomHDRRuntime.targetHeadroom(intensity: intensity)
    }

    private func configureDynamicRange() {
        RoomHDRRuntime.configure(layer: layer, targetHeadroom: targetHeadroom)
    }

    private func updateMaskIfNeeded() {
        guard layer.mask !== maskLayer || lastMaskBounds != bounds || lastMaskRadius != cornerRadius else {
            return
        }
        maskLayer.frame = bounds
        maskLayer.path = UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).cgPath
        if layer.mask !== maskLayer {
            layer.mask = maskLayer
        }
        lastMaskBounds = bounds
        lastMaskRadius = cornerRadius
    }
}
