import SwiftUI

struct RunnerHoldButton<Label: View>: View {
    enum Style {
        case primary
        case secondary
        case menuIcon
    }

    let style: Style
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let accessibilityLabel: String
    let feedback: RunnerFeedbackEngine
    let action: () -> Void
    @ViewBuilder let label: Label

    @State private var isHolding = false
    @State private var fillProgress: CGFloat = 0
    @State private var didCommit = false
    @State private var commitHDRGlow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        style: Style,
        isVividPalette: Bool = false,
        isHDREnabled: Bool = true,
        accessibilityLabel: String,
        feedback: RunnerFeedbackEngine,
        action: @escaping () -> Void,
        @ViewBuilder label: () -> Label
    ) {
        self.style = style
        self.isVividPalette = isVividPalette
        self.isHDREnabled = isHDREnabled
        self.accessibilityLabel = accessibilityLabel
        self.feedback = feedback
        self.action = action
        self.label = label()
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            backgroundFill
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Rectangle()
                            .fill(progressFillColor)
                            .frame(width: proxy.size.width * fillProgress)
                    }
                    .allowsHitTesting(false)
                }
                .clipShape(shape)
                .overlay {
                    if style == .secondary {
                        shape
                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
                            .allowsHitTesting(false)
                    }
                }

            // HDR-подсветка во время удержания и в момент срабатывания — СНАРУЖИ .clipShape,
            // чтобы iOS не резал RGBA16Float до SDR.
            if isHDREnabled && (isHolding || commitHDRGlow) && style != .menuIcon {
                RunnerHDRGlowOverlay(
                    components: style == .primary ? (isVividPalette ? .vividGreen : .runnerCTA) : .runnerGreen,
                    heat: commitHDRGlow ? 0.95 : 0.35,
                    intensity: commitHDRGlow ? 3.2 : 2.0,
                    cornerRadius: 14,
                    seed: 0.25
                )
            }

            label
        }
        .frame(maxWidth: style == .menuIcon ? nil : .infinity)
        .frame(width: style == .menuIcon ? 48 : nil, height: RunnerTheme.buttonHeight)
        .shadow(
            color: (isHDREnabled && (isHolding || commitHDRGlow) && style == .primary)
                ? RunnerTheme.cta(vivid: isVividPalette).opacity(commitHDRGlow ? 0.85 : 0.45)
                : .clear,
            radius: commitHDRGlow ? 16 : 8,
            y: 2
        )
        .scaleEffect(isHolding && !reduceMotion ? 0.97 : 1.0)
        .animation(.easeOut(duration: 0.12), value: isHolding)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAction(.default) {
            feedback.fire(.action)
            action()
        }
        .onLongPressGesture(
            minimumDuration: RunnerTheme.holdDuration,
            maximumDistance: RunnerTheme.moveTolerance,
            pressing: handlePressing,
            perform: handleCommit
        )
    }

    private var backgroundFill: Color {
        switch style {
        case .primary: RunnerTheme.cta(vivid: isVividPalette)
        case .secondary: RunnerTheme.secondary
        case .menuIcon: .clear
        }
    }

    private var progressFillColor: Color {
        switch style {
        case .primary: Color.black.opacity(0.20)
        case .secondary, .menuIcon: Color.white.opacity(0.24)
        }
    }

    private func handlePressing(_ pressing: Bool) {
        if pressing {
            guard !isHolding else { return }
            isHolding = true
            didCommit = false
            feedback.fire(.press)
            fillProgress = 0
            withAnimation(.linear(duration: RunnerTheme.holdDuration)) {
                fillProgress = 1
            }
        } else {
            isHolding = false
            withAnimation(.none) {
                fillProgress = 0
            }
        }
    }

    private func handleCommit() {
        guard !didCommit else { return }
        didCommit = true
        isHolding = false
        withAnimation(.none) {
            fillProgress = 0
        }
        if isHDREnabled {
            commitHDRGlow = true
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(360))
                commitHDRGlow = false
            }
        }
        feedback.fire(.action)
        action()
    }
}
