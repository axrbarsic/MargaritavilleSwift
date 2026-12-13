import SwiftUI

struct RunnerRowView: View {
    let row: RunnerVisibleRow
    let displayNumber: Int
    let isDepthEnabled: Bool
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let hdrPulseEvent: RunnerHDRPulseEvent?
    let isDragging: Bool
    let isLanded: Bool
    let isAnyDragActive: Bool
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine
    let onToggleReady: () -> Void
    let onMove: (Int) -> Void
    let onDragChanged: (DragGesture.Value) -> Void
    let onDragEnded: (DragGesture.Value) -> Void

    @State private var isPressingBanner = false
    @State private var flashPhase = 0
    @State private var touchFeedbackTask: Task<Void, Never>?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityDifferentiateWithoutColor) private var differentiateWithoutColor

    private var needsLiveHDRTimeline: Bool {
        isHDREnabled && (hdrPulseEvent != nil || isDragging)
    }

    private var rowSeed: Double {
        Double(abs(row.id.hashValue % 10_000)) / 10_000.0
    }

    var body: some View {
        HStack(spacing: RunnerTheme.rowGap) {
            numberBadge
            nameBannerContainer
            dragHandle
        }
        .frame(height: RunnerTheme.rowHeight)
        .scaleEffect(rowScale)
        .animation(reduceMotion ? .none : .easeOut(duration: 0.14), value: isDragging)
        .animation(reduceMotion ? .none : .spring(response: 0.28, dampingFraction: 0.65), value: isLanded)
    }

    private var rowScale: CGFloat {
        if reduceMotion { return 1.0 }
        if isDragging { return 1.02 }
        if isLanded { return 1.035 }
        return 1.0
    }

    private var numberBadge: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return ZStack {
            RunnerTheme.numBackground

            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: Color(hex: 0xE4E8E6), location: 0.55),
                    .init(color: Color(hex: 0xC4CBC7), location: 1.0)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .opacity(isDepthEnabled ? 1 : 0)

            VStack(spacing: 0) {
                Color.white.opacity(0.85).frame(height: 1)
                Spacer(minLength: 0)
                Color.black.opacity(0.20).frame(height: 2)
            }
            .opacity(isDepthEnabled ? 1 : 0)

            VStack(spacing: 2) {
                if differentiateWithoutColor && row.entry.done {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(RunnerTheme.numInk)
                        .font(.system(size: 16, weight: .bold))
                }
                Text("\(displayNumber)")
                    .font(.system(size: 15, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(RunnerTheme.numInk)
            }
        }
        .frame(width: RunnerTheme.numWidth, height: RunnerTheme.rowHeight)
        .clipShape(shape)
        .background {
            shape
                .fill(RunnerTheme.numBackground)
                .shadow(
                    color: badgeShadowColor,
                    radius: isDragging ? 10 : (isDepthEnabled ? 4 : 0),
                    y: isDragging ? 6 : (isDepthEnabled ? 3 : 0)
                )
        }
        .accessibilityHidden(true)
    }

    private var badgeShadowColor: Color {
        if isDragging { return .black.opacity(0.55) }
        if isDepthEnabled { return .black.opacity(0.45) }
        return .clear
    }

    @ViewBuilder
    private var nameBannerContainer: some View {
        if needsLiveHDRTimeline {
            TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
                let hdr = resolveHDRSample(at: timeline.date)
                nameBanner(hdrComponents: hdr.components, hdrHeat: hdr.heat, hdrIntensity: hdr.intensity)
            }
        } else {
            let pressingHeat: CGFloat = (isHDREnabled && isPressingBanner) ? 0.34 : 0
            nameBanner(
                hdrComponents: .forBanner(done: row.entry.done, vivid: isVividPalette),
                hdrHeat: pressingHeat,
                hdrIntensity: 2.2
            )
        }
    }

    private func resolveHDRSample(at now: Date) -> (components: RunnerHDRColorComponents, heat: CGFloat, intensity: CGFloat) {
        var heat: CGFloat = 0
        var intensity: CGFloat = 2.6
        var isGreen = row.entry.done

        if let event = hdrPulseEvent, event.isActive(at: now) {
            heat = event.heat(at: now)
            intensity = event.kind.envelope.brightnessMultiplier
            isGreen = event.isGreen
        }

        if isDragging {
            let breath = 0.80 + 0.12 * CGFloat(sin(now.timeIntervalSinceReferenceDate * 5.8))
            if breath > heat {
                heat = breath
                intensity = max(intensity, 2.8)
                isGreen = row.entry.done
            }
        } else if isPressingBanner {
            heat = max(heat, 0.34)
        }

        return (.forBanner(done: isGreen, vivid: isVividPalette), heat, intensity)
    }

    private func nameBanner(
        hdrComponents: RunnerHDRColorComponents,
        hdrHeat: CGFloat,
        hdrIntensity: CGFloat
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let baseFill = row.entry.done
            ? RunnerTheme.green(vivid: isVividPalette)
            : RunnerTheme.yellow(vivid: isVividPalette)
        let hdrRubberScale: CGFloat = (isHDREnabled && !reduceMotion)
            ? (1.0 + 0.048 * hdrHeat)
            : 1.0

        return ZStack {
            // Базовая поверхность и 3D-фаски клипаются формой карточки.
            bannerSurface
                .clipShape(shape)

            // OLED HDR/EDR-слой лежит ОТДЕЛЬНО, БЕЗ SwiftUI .clipShape поверх него,
            // чтобы не сработал 8-bit SDR mask clamp! Скругление делает CAShapeLayer внутри.
            if isHDREnabled && hdrHeat > 0.002 {
                RunnerHDRGlowOverlay(
                    components: hdrComponents,
                    heat: hdrHeat,
                    intensity: hdrIntensity,
                    cornerRadius: 12,
                    seed: rowSeed
                )
            }

            // 3D-блик и нижняя фаска поверх свечения (тонко, не закрывая HDR).
            if isDepthEnabled {
                depthBevelOverlay
                    .clipShape(shape)
            }

            bannerLabel
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            shape
                .fill(baseFill)
                .shadow(
                    color: bannerShadowColor,
                    radius: isDragging ? 12 : (isDepthEnabled ? 5 : 0),
                    y: isDragging ? 7 : (isDepthEnabled ? 4 : 0)
                )
                .shadow(
                    color: (isHDREnabled && hdrHeat > 0.02)
                        ? hdrComponents.swiftUIColor.opacity(Double(hdrHeat) * 0.82)
                        : .clear,
                    radius: 16 * hdrHeat,
                    y: 0
                )
        }
        .scaleEffect(bannerScale * hdrRubberScale)
        .animation(bannerScaleAnimation, value: bannerScale)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(row.housekeeper.displayName)
        .accessibilityValue(row.entry.done ? strings.rowReady : strings.rowTodo)
        .accessibilityAction(.default, handleBannerCommit)
        .onLongPressGesture(
            minimumDuration: RunnerTheme.holdDuration,
            maximumDistance: RunnerTheme.moveTolerance,
            pressing: handleBannerPressing,
            perform: handleBannerCommit
        )
    }

    private var bannerShadowColor: Color {
        if isDragging { return .black.opacity(0.60) }
        if isDepthEnabled { return .black.opacity(0.50) }
        return .clear
    }

    private var bannerSurface: some View {
        ZStack {
            RunnerTheme.yellow(vivid: isVividPalette)
            LinearGradient(
                stops: RunnerTheme.yellowGradientStops(vivid: isVividPalette),
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .opacity(isDepthEnabled ? 1 : 0)

            ZStack {
                RunnerTheme.green(vivid: isVividPalette)
                LinearGradient(
                    stops: RunnerTheme.greenGradientStops(vivid: isVividPalette),
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .opacity(isDepthEnabled ? 1 : 0)
            }
            .opacity(row.entry.done ? 1 : 0)
            .animation(reduceMotion ? .none : .easeOut(duration: 0.18), value: row.entry.done)

            if !isHDREnabled {
                Color.white
                    .opacity(flashPhase == 1 ? 0.36 : (isDragging ? 0.08 : 0))
                    .animation(reduceMotion ? .none : .easeOut(duration: 0.12), value: flashPhase)
            }
        }
        .allowsHitTesting(false)
    }

    private var depthBevelOverlay: some View {
        ZStack {
            VStack(spacing: 0) {
                Color.white.opacity(0.65).frame(height: 1.5)
                Spacer(minLength: 0)
                Color.black.opacity(0.22).frame(height: 3)
            }
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.45), .clear, Color.black.opacity(0.18)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        }
        .allowsHitTesting(false)
    }

    private var bannerLabel: some View {
        ZStack {
            if isDepthEnabled {
                Text(row.housekeeper.displayName)
                    .font(.custom("Georgia-BoldItalic", size: 22))
                    .foregroundStyle(Color.white.opacity(0.35))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .offset(y: 1)
                    .accessibilityHidden(true)
            }

            Text(row.housekeeper.displayName)
                .font(.custom("Georgia-BoldItalic", size: 22))
                .foregroundStyle(RunnerTheme.ink)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, 12)
        .allowsHitTesting(false)
    }

    private var bannerScale: CGFloat {
        if reduceMotion { return 1.0 }
        if flashPhase == 1 { return 0.94 }
        if flashPhase == 2 { return 1.035 }
        if isPressingBanner { return 0.96 }
        return 1.0
    }

    private var bannerScaleAnimation: Animation? {
        if reduceMotion { return .none }
        return flashPhase == 0
            ? .easeOut(duration: 0.14)
            : .spring(response: 0.24, dampingFraction: 0.62)
    }

    private var dragHandle: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let glowComponents: RunnerHDRColorComponents = isVividPalette ? .vividGreen : .runnerGreen
        return ZStack {
            (isDragging ? RunnerTheme.green(vivid: isVividPalette).opacity(0.28) : RunnerTheme.handleBackground)
                .clipShape(shape)

            // Снаружи .clipShape, чтобы ручка тоже горела настоящим HDR при перетаскивании.
            if isHDREnabled && isDragging {
                RunnerHDRGlowOverlay(
                    components: glowComponents,
                    heat: 0.85,
                    intensity: 2.8,
                    cornerRadius: 12,
                    seed: rowSeed
                )
            }

            Text("≡")
                .font(.system(size: 24, weight: .black, design: .rounded))
                .foregroundStyle(isDragging && isHDREnabled ? RunnerTheme.darkOnGreen : RunnerTheme.mint)
        }
        .frame(width: RunnerTheme.handleWidth, height: RunnerTheme.rowHeight)
        .overlay {
            shape
                .strokeBorder(RunnerTheme.handleBorder, lineWidth: 1)
                .allowsHitTesting(false)
        }
        .background {
            if isDragging {
                shape
                    .fill(RunnerTheme.handleBackground)
                    .shadow(color: .black.opacity(0.55), radius: 10, y: 6)
                    .shadow(
                        color: isHDREnabled ? glowComponents.swiftUIColor.opacity(0.75) : .clear,
                        radius: 12,
                        y: 0
                    )
            }
        }
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(strings.dragHandle(name: row.housekeeper.displayName))
        .accessibilityValue("\(displayNumber)")
        .accessibilityAction(named: Text(strings.moveUp)) { onMove(-1) }
        .accessibilityAction(named: Text(strings.moveDown)) { onMove(1) }
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: onMove(1)
            case .decrement: onMove(-1)
            @unknown default: break
            }
        }
        .highPriorityGesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .named("runnerSheet"))
                .onChanged(onDragChanged)
                .onEnded(onDragEnded)
        )
    }

    private func handleBannerPressing(_ pressing: Bool) {
        guard !isAnyDragActive else {
            isPressingBanner = false
            touchFeedbackTask?.cancel()
            touchFeedbackTask = nil
            return
        }
        if pressing {
            guard !isPressingBanner else { return }
            isPressingBanner = true
            touchFeedbackTask?.cancel()
            touchFeedbackTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(55))
                if !Task.isCancelled && isPressingBanner && !isAnyDragActive {
                    feedback.fire(.touch)
                }
            }
        } else {
            isPressingBanner = false
            touchFeedbackTask?.cancel()
            touchFeedbackTask = nil
        }
    }

    private func handleBannerCommit() {
        guard !isAnyDragActive else { return }
        isPressingBanner = false
        touchFeedbackTask?.cancel()
        touchFeedbackTask = nil
        onToggleReady()
        triggerFlash()
    }

    private func triggerFlash() {
        guard !reduceMotion else { return }
        flashPhase = 1
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(90))
            flashPhase = 2
            try? await Task.sleep(for: .milliseconds(160))
            flashPhase = 0
        }
    }
}
