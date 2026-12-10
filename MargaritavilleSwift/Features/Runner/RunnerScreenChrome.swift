import SwiftUI

struct RunnerHeaderView: View {
    let dateText: String
    let doneCount: Int
    let totalCount: Int
    let counterBump: Bool
    let counterParty: Bool
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let counterHDRPulse: RunnerHDRPulseEvent?
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine
    let onOpenSettings: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var allDone: Bool {
        totalCount > 0 && doneCount == totalCount
    }

    var body: some View {
        HStack(spacing: 6) {
            RunnerHoldButton(
                style: .menuIcon,
                isVividPalette: isVividPalette,
                isHDREnabled: isHDREnabled,
                accessibilityLabel: strings.menu,
                feedback: feedback,
                action: onOpenSettings
            ) {
                Image(systemName: "line.3.horizontal")
                    .font(.system(size: 24, weight: .black))
                    .foregroundStyle(RunnerTheme.green(vivid: isVividPalette))
                    .shadow(color: .black.opacity(0.88), radius: 2, y: 1)
            }

            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("Runner")
                    .font(.system(size: 28, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.88), radius: 2.2, y: 1)
                    .lineLimit(1)

                Text(dateText)
                    .font(.system(size: 16, weight: .heavy, design: .rounded))
                    .foregroundStyle(RunnerTheme.mint)
                    .shadow(color: .black.opacity(0.88), radius: 2, y: 1)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if totalCount > 0 {
                counterBadgeContainer
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, 16)
        .padding(.top, 6)
        .padding(.bottom, 6)
        .frame(height: 54)
    }

    @ViewBuilder
    private var counterBadgeContainer: some View {
        if isHDREnabled, let pulse = counterHDRPulse {
            TimelineView(.animation(minimumInterval: 1.0 / 120.0)) { timeline in
                let heat = pulse.heat(at: timeline.date)
                counterBadge(
                    hdrComponents: .forBanner(done: pulse.isGreen, vivid: isVividPalette),
                    hdrHeat: heat,
                    hdrIntensity: pulse.kind.envelope.brightnessMultiplier
                )
            }
        } else {
            counterBadge(hdrComponents: .forBanner(done: allDone, vivid: isVividPalette), hdrHeat: 0, hdrIntensity: 1)
        }
    }

    private func counterBadge(
        hdrComponents: RunnerHDRColorComponents,
        hdrHeat: CGFloat,
        hdrIntensity: CGFloat
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let activeGreen = RunnerTheme.green(vivid: isVividPalette)
        return ZStack {
            // Снаружи .clipShape, чтобы OLED HDR не обрезался до SDR.
            if isHDREnabled && hdrHeat > 0.002 {
                RunnerHDRGlowOverlay(
                    components: hdrComponents,
                    heat: hdrHeat,
                    intensity: hdrIntensity,
                    cornerRadius: 12,
                    seed: 0.42
                )
            }

            Text("\(doneCount)/\(totalCount)")
                .font(.system(size: 17, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(allDone || hdrHeat > 0.35 ? RunnerTheme.darkOnGreen : Color(hex: 0xEEF3F0))
                .padding(.horizontal, 10)
        }
        .frame(minWidth: 56, maxHeight: 36)
        .frame(height: 36)
        .fixedSize(horizontal: true, vertical: true)
        .background {
            shape
                .fill(
                    allDone
                        ? activeGreen
                        : Color.black.opacity(0.54)
                )
                .overlay {
                    shape
                        .strokeBorder(
                            allDone ? Color.clear : Color.white.opacity(0.24),
                            lineWidth: 1
                        )
                }
                .shadow(
                    color: (isHDREnabled && hdrHeat > 0.02)
                        ? hdrComponents.swiftUIColor.opacity(Double(hdrHeat) * 0.85)
                        : .clear,
                    radius: 16 * hdrHeat,
                    y: 0
                )
        }
        .overlay {
            if counterParty && !reduceMotion {
                shape
                    .stroke(activeGreen.opacity(0.85), lineWidth: 3)
                    .scaleEffect(1.38)
                    .opacity(0)
            }
        }
        .scaleEffect(counterScale)
        .animation(reduceMotion ? .none : .spring(response: 0.28, dampingFraction: 0.5), value: counterBump)
        .animation(reduceMotion ? .none : .spring(response: 0.35, dampingFraction: 0.45), value: counterParty)
        .accessibilityLabel(strings.counterLabel(done: doneCount, total: totalCount))
    }

    private var counterScale: CGFloat {
        if reduceMotion { return 1.0 }
        if counterParty { return 1.24 }
        if counterBump { return 1.18 }
        return 1.0
    }
}

struct RunnerEmptyStateCard: View {
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine
    let onPickCleaners: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text(strings.emptyTitle)
                .font(.system(size: 21, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.bottom, 8)

            Text(strings.emptyHint)
                .font(.system(size: 15, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: 0xA9CDB6))
                .multilineTextAlignment(.center)
                .padding(.bottom, 18)

            RunnerHoldButton(
                style: .primary,
                isVividPalette: isVividPalette,
                isHDREnabled: isHDREnabled,
                accessibilityLabel: strings.pickCleaners,
                feedback: feedback,
                action: onPickCleaners
            ) {
                HStack(spacing: 7) {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .black))
                    Text(strings.pickCleaners)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                }
                .foregroundStyle(RunnerTheme.darkOnCTA)
                .padding(.horizontal, 20)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
        .padding(.bottom, 22)
        .frame(maxWidth: .infinity)
        .background(Color(red: 12.0 / 255.0, green: 20.0 / 255.0, blue: 15.0 / 255.0).opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(RunnerTheme.line, lineWidth: 1)
        }
        .padding(.top, 18)
    }
}

struct RunnerBottomBarView: View {
    let hasRows: Bool
    let isManualOrder: Bool
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine
    let onOpenTeam: () -> Void
    let onSortAlphabetically: () -> Void
    let onOpenNewList: () -> Void

    var body: some View {
        let compactLayout = hasRows && isManualOrder
        let fontSize: CGFloat = compactLayout ? 13.5 : 15
        let iconSize: CGFloat = compactLayout ? 13.5 : 16
        let innerGap: CGFloat = compactLayout ? 4 : 6
        let innerPad: CGFloat = compactLayout ? 5 : 8

        HStack(spacing: 8) {
            if hasRows {
                RunnerHoldButton(
                    style: .secondary,
                    isVividPalette: isVividPalette,
                    isHDREnabled: isHDREnabled,
                    accessibilityLabel: strings.team,
                    feedback: feedback,
                    action: onOpenTeam
                ) {
                    HStack(spacing: innerGap) {
                        Image(systemName: "person.fill")
                            .font(.system(size: iconSize, weight: .bold))
                        Text(strings.team)
                            .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.68)
                    }
                    .foregroundStyle(Color(hex: 0xEEF5F0))
                    .padding(.horizontal, innerPad)
                }

                if isManualOrder {
                    RunnerHoldButton(
                        style: .secondary,
                        isVividPalette: isVividPalette,
                        isHDREnabled: isHDREnabled,
                        accessibilityLabel: strings.alphabet,
                        feedback: feedback,
                        action: onSortAlphabetically
                    ) {
                        HStack(spacing: innerGap) {
                            Image(systemName: "textformat.abc")
                                .font(.system(size: iconSize - 0.5, weight: .bold))
                            Text(strings.alphabet)
                                .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.65)
                        }
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .padding(.horizontal, innerPad)
                    }
                }
            }

            RunnerHoldButton(
                style: .primary,
                isVividPalette: isVividPalette,
                isHDREnabled: isHDREnabled,
                accessibilityLabel: strings.newList,
                feedback: feedback,
                action: onOpenNewList
            ) {
                HStack(spacing: innerGap) {
                    Image(systemName: "plus")
                        .font(.system(size: iconSize, weight: .black))
                    Text(strings.newList)
                        .font(.system(size: fontSize, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                }
                .foregroundStyle(RunnerTheme.darkOnCTA)
                .padding(.horizontal, innerPad)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }
}
