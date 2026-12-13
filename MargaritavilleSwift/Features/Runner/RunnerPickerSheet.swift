import SwiftUI

enum RunnerPickerMode: Identifiable, Sendable {
    case newList
    case team

    var id: String {
        switch self {
        case .newList: "new"
        case .team: "team"
        }
    }
}

struct RunnerPickerSheet: View {
    let mode: RunnerPickerMode
    let directory: [Housekeeper]
    let initialSelectedIDs: Set<HousekeeperID>
    let isVividPalette: Bool
    let isHDREnabled: Bool
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine
    let onConfirm: (Set<HousekeeperID>) -> Void
    let onCancel: () -> Void

    @State private var selectedIDs: Set<HousekeeperID>
    @State private var poppedID: HousekeeperID?
    @State private var hdrGlowID: HousekeeperID?

    init(
        mode: RunnerPickerMode,
        directory: [Housekeeper],
        initialSelectedIDs: Set<HousekeeperID>,
        isVividPalette: Bool = false,
        isHDREnabled: Bool = true,
        strings: RunnerStrings,
        feedback: RunnerFeedbackEngine,
        onConfirm: @escaping (Set<HousekeeperID>) -> Void,
        onCancel: @escaping () -> Void
    ) {
        self.mode = mode
        self.directory = directory
        self.initialSelectedIDs = initialSelectedIDs
        self.isVividPalette = isVividPalette
        self.isHDREnabled = isHDREnabled
        self.strings = strings
        self.feedback = feedback
        self.onConfirm = onConfirm
        self.onCancel = onCancel
        _selectedIDs = State(initialValue: mode == .team ? initialSelectedIDs : [])
    }

    private var sortedStaff: [Housekeeper] {
        RunnerListEngine.sortedDirectory(directory, locale: strings.language.locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Capsule()
                .fill(Color.white.opacity(0.22))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity)
                .padding(.top, 10)
                .padding(.bottom, 12)

            Text(mode == .team ? strings.pickTitleTeam : strings.pickTitleNew)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 16)

            Text(mode == .team ? strings.pickNoteTeam : strings.pickNoteNew)
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(Color(hex: 0x9FC3AD))
                .padding(.top, 4)
                .padding(.bottom, 10)
                .padding(.horizontal, 16)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(sortedStaff) { housekeeper in
                        pickRow(housekeeper)
                    }
                }
                .padding(.horizontal, 16)
            }
            .scrollIndicators(.visible)

            HStack(spacing: 8) {
                Button {
                    feedback.fire(.close)
                    onCancel()
                } label: {
                    Text(strings.cancel)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .frame(maxWidth: .infinity)
                        .frame(height: RunnerTheme.buttonHeight)
                        .background(RunnerTheme.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    guard !selectedIDs.isEmpty else { return }
                    feedback.fire(.confirm)
                    onConfirm(selectedIDs)
                } label: {
                    Text(selectedIDs.isEmpty ? strings.pickNone : strings.pickDone(selectedIDs.count))
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .foregroundStyle(RunnerTheme.darkOnCTA)
                        .frame(maxWidth: .infinity)
                        .frame(height: RunnerTheme.buttonHeight)
                        .background(RunnerTheme.cta(vivid: isVividPalette))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .opacity(selectedIDs.isEmpty ? 0.45 : 1)
                }
                .buttonStyle(.plain)
                .disabled(selectedIDs.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(RunnerTheme.panel.ignoresSafeArea())
        .preferredColorScheme(.dark)
    }

    private func pickRow(_ housekeeper: Housekeeper) -> some View {
        let isSelected = selectedIDs.contains(housekeeper.id)
        return Button {
            toggle(housekeeper.id)
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(housekeeper.palette.color)
                    .frame(width: 12, height: 12)

                Text(housekeeper.displayName)
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundStyle(Color(hex: 0xEEF5F0))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .frame(maxWidth: .infinity, alignment: .leading)

                let activeGreen = RunnerTheme.green(vivid: isVividPalette)
                ZStack {
                    Circle()
                        .fill(isSelected ? activeGreen : .clear)
                        .overlay {
                            Circle()
                                .stroke(isSelected ? activeGreen : Color.white.opacity(0.35), lineWidth: 2)
                        }
                        .frame(width: 28, height: 28)

                    if isSelected && isHDREnabled && hdrGlowID == housekeeper.id {
                        RunnerHDRGlowOverlay(
                            components: isVividPalette ? .vividGreen : .runnerGreen,
                            heat: 1.0,
                            intensity: 3.4,
                            cornerRadius: 14,
                            seed: 0.3
                        )
                        .frame(width: 28, height: 28)
                    }

                    if isSelected {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .black))
                            .foregroundStyle(RunnerTheme.darkOnGreen)
                    }
                }
                .scaleEffect(poppedID == housekeeper.id ? 1.2 : 1.0)
                .animation(.spring(response: 0.24, dampingFraction: 0.55), value: poppedID == housekeeper.id)
            }
            .padding(.vertical, 10)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(housekeeper.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(Color.white.opacity(0.06))
                .frame(height: 1)
        }
    }

    private func toggle(_ id: HousekeeperID) {
        let didSelect: Bool
        if selectedIDs.contains(id) {
            selectedIDs.remove(id)
            feedback.fire(.deselect)
            didSelect = false
        } else {
            selectedIDs.insert(id)
            feedback.fire(.select)
            didSelect = true
        }
        poppedID = id
        if didSelect && isHDREnabled {
            hdrGlowID = id
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            if poppedID == id {
                poppedID = nil
            }
            try? await Task.sleep(for: .milliseconds(320))
            if hdrGlowID == id {
                hdrGlowID = nil
            }
        }
    }
}
