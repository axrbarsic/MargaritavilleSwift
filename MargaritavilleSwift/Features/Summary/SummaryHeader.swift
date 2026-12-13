import SwiftUI

struct SummaryHeader: View {
    struct StatusChip: Identifiable, Equatable {
        let status: RoomStatus
        let count: Int
        let usesPurpleScheduled: Bool

        var id: RoomStatus { status }
    }

    let counts: SummaryCounts
    var statusChips: [StatusChip] = []
    var activeStatusFilter: RoomStatus? = nil
    var onStatusFilterChanged: ((RoomStatus?) -> Void)? = nil
    let onOpenSettings: () -> Void
    let onOpenSelection: () -> Void
    @Environment(\.interactionFeedback) private var feedback
    @Environment(\.settingsOpenRequiresLongPress) private var settingsOpenRequiresLongPress
    @Environment(\.zeroScreenReturnAction) private var returnToZeroScreen
    @State private var selectionPuzzleProgress: CGFloat = 0
    @State private var zeroScreenPuzzleProgress: CGFloat = 0
    @State private var zeroScreenReturnArmed = false
    @State private var zeroScreenReturnFeedbackStarted = false

    var body: some View {
        VStack(spacing: 6) {
            navigationRow
            if !statusChips.isEmpty {
                HStack(spacing: 8) {
                    ForEach(statusChips) { chip in statusChipButton(chip) }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var navigationRow: some View {
        GeometryReader { proxy in
            HStack(spacing: 8) {
                headerIconButton(
                    systemName: "line.3.horizontal",
                    accessibilityLabel: "Открыть настройки",
                    headerWidth: proxy.size.width,
                    action: onOpenSettings
                )
                .opacity(settingsButtonOpacity)

                Spacer(minLength: 8)

                centerStats
                    .frame(maxWidth: .infinity)

                Spacer(minLength: 94)
            }
            .padding(.leading, 18)
            .padding(.trailing, 10)
            .frame(width: proxy.size.width, height: proxy.size.height)
            .overlay {
                SummarySelectionPuzzleHandle(
                    progress: $selectionPuzzleProgress,
                    onComplete: openSelection
                )
            }
            .overlay {
                if returnToZeroScreen != nil {
                    SummaryZeroScreenPuzzleHandle(
                        progress: $zeroScreenPuzzleProgress
                    )
                    .allowsHitTesting(false)
                }
            }
        }
        .frame(height: 48)
    }

    private var settingsButtonOpacity: CGFloat {
        CGFloat(1) - min(max(selectionPuzzleProgress, zeroScreenPuzzleProgress) * CGFloat(1.65), CGFloat(1))
    }

    private func headerIconButton(
        systemName: String,
        accessibilityLabel: String,
        headerWidth: CGFloat,
        action: @escaping () -> Void
    ) -> some View {
        HoldActionTarget(
            enabled: true,
            useLongPress: settingsOpenRequiresLongPress,
            semanticLabel: accessibilityLabel,
            onActivate: action
        ) {
            Image(systemName: systemName)
                .font(.system(size: 23, weight: .black))
                .frame(width: 48, height: 48)
                .foregroundStyle(OceanKeyTheme.secondaryText)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAction(.default, action)
        .accessibilityActions {
            if let returnToZeroScreen {
                Button("Вернуться на стартовый экран", action: returnToZeroScreen)
            }
        }
        .simultaneousGesture(zeroScreenReturnGesture(headerWidth: headerWidth))
    }

    private func zeroScreenReturnGesture(headerWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 18, coordinateSpace: .local)
            .onChanged { value in
                guard returnToZeroScreen != nil else { return }
                let metrics = SummaryZeroScreenReturnMetrics(width: headerWidth)
                let next = min(max(value.translation.width, 0), metrics.travel * 1.08)
                guard next > 0 || zeroScreenPuzzleProgress > 0 else { return }
                if next > 2, !zeroScreenReturnFeedbackStarted {
                    zeroScreenReturnFeedbackStarted = true
                    feedback.holdStart()
                }
                let nextArmed = next >= metrics.travel
                if nextArmed, !zeroScreenReturnArmed {
                    feedback.holdCommit()
                } else if !nextArmed, next > metrics.travel * 0.82, !zeroScreenReturnArmed {
                    feedback.holdWarning()
                }
                zeroScreenPuzzleProgress = metrics.progress(for: next)
                zeroScreenReturnArmed = nextArmed
            }
            .onEnded { _ in
                guard zeroScreenReturnArmed else {
                    resetZeroScreenReturn()
                    return
                }
                zeroScreenPuzzleProgress = 1
                feedback.confirm()
                returnToZeroScreen?()
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(160))
                    resetZeroScreenReturn()
                }
            }
    }

    private func resetZeroScreenReturn() {
        zeroScreenPuzzleProgress = 0
        zeroScreenReturnArmed = false
        zeroScreenReturnFeedbackStarted = false
    }

    private func openSelection() {
        feedback.confirm()
        onOpenSelection()
    }

    private var centerStats: some View {
        HStack(spacing: 8) {
            progressCount("\(counts.total)", title: "Всего комнат", color: OceanKeyTheme.pending)
            progressCount("\(counts.completed)", title: "Готово", color: OceanKeyTheme.ready)
            progressCount("\(counts.remaining)", title: "Осталось", color: Color(hex: 0xFF3B30))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.58)
    }

    private func progressCount(_ value: String, title: String, color: Color) -> some View {
        Text(value)
            .font(.system(.title2, design: .rounded, weight: .black))
            .monospacedDigit()
            .foregroundStyle(color)
            .shadow(color: .black.opacity(0.82), radius: 1.4, x: 0, y: 1)
            .frame(minWidth: 26)
            .accessibilityLabel(title)
            .accessibilityValue(value)
    }

    private func statusChipButton(_ chip: StatusChip) -> some View {
        let isActive = activeStatusFilter == chip.status
        let fill = OceanKeyTheme.fill(
            for: chip.status,
            usesPurpleScheduled: chip.usesPurpleScheduled
        )
        return Button {
            feedback.tap()
            onStatusFilterChanged?(isActive ? nil : chip.status)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: chip.status.commandSystemName)
                    .font(.system(size: 14, weight: .bold))
                Text("\(chip.count)")
                    .font(.system(.headline, design: .rounded, weight: .black))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            .foregroundStyle(.black)
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay {
                if isActive {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(.black, lineWidth: 3)
                        .padding(2)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Фильтр: \(chip.status.commandDescription)")
        .accessibilityValue("\(chip.count)")
        .accessibilityAddTraits(isActive ? .isSelected : [])
        .disabled(onStatusFilterChanged == nil)
    }
}

private struct SummaryZeroScreenReturnMetrics {
    let width: CGFloat

    private let horizontalPadding: CGFloat = 18
    private let settingsButtonSize: CGFloat = 48
    private let startZoneWidth: CGFloat = 86

    var startCenterX: CGFloat { horizontalPadding + settingsButtonSize * 0.5 }
    var targetCenterX: CGFloat { width - horizontalPadding - startZoneWidth * 0.5 }
    var travel: CGFloat { max(targetCenterX - startCenterX, 1) }

    func progress(for drag: CGFloat) -> CGFloat {
        min(max(drag / travel, 0), 1)
    }
}

#Preview {
    SummaryHeader(
        counts: SummaryCounts(total: 10, completed: 10, remaining: 0),
        onOpenSettings: {},
        onOpenSelection: {}
    )
        .background(OceanKeyTheme.background)
}
