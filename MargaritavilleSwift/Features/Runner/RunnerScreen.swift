import SwiftUI

struct RunnerScreen: View {
    @Bindable var runnerStore: RunnerStore
    @Bindable var appSettings: AppSettingsStore
    @Bindable var workSession: WorkSessionStore
    let feedback: RunnerFeedbackEngine

    private struct DragState {
        let id: HousekeeperID
        let startIndex: Int
        var currentIndex: Int
        var translationY: CGFloat
    }

    @State private var activePicker: RunnerPickerMode?
    @State private var isSettingsPresented = false
    @State private var dragState: DragState?
    @State private var landedID: HousekeeperID?
    @State private var counterBump = false
    @State private var counterParty = false
    @State private var currentDate = Date()
    @State private var hdrPulseGeneration = 0
    @State private var rowHDRPulses: [HousekeeperID: RunnerHDRPulseEvent] = [:]
    @State private var counterHDRPulse: RunnerHDRPulseEvent?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private var strings: RunnerStrings {
        RunnerStrings(language: appSettings.runnerLanguage)
    }

    private var rows: [RunnerVisibleRow] {
        runnerStore.visibleRows(using: appSettings.housekeepers, locale: strings.language.locale)
    }

    private var doneCount: Int {
        rows.filter(\.entry.done).count
    }

    private var allDone: Bool {
        !rows.isEmpty && doneCount == rows.count
    }

    var body: some View {
        ZStack {
            AppBackgroundView()

            VStack(spacing: 0) {
                RunnerHeaderView(
                    dateText: strings.formatDate(runnerStore.snapshot.createdAt ?? currentDate),
                    doneCount: doneCount,
                    totalCount: rows.count,
                    counterBump: counterBump,
                    counterParty: counterParty,
                    isVividPalette: appSettings.vividStatusPaletteEnabled,
                    isHDREnabled: appSettings.runnerHDREnabled,
                    counterHDRPulse: counterHDRPulse,
                    strings: strings,
                    feedback: feedback
                ) {
                    feedback.fire(.open)
                    isSettingsPresented = true
                }

                if runnerStore.isLoading {
                    ProgressView()
                        .controlSize(.large)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if runnerStore.storageReadFailed {
                    ScrollView {
                        storageWarningBanner(strings.readWarning)
                    }
                } else {
                    if runnerStore.storageWriteFailed {
                        storageWarningBanner(strings.storageWarning)
                    }

                    contentArea

                    RunnerBottomBarView(
                        hasRows: !rows.isEmpty,
                        isManualOrder: runnerStore.snapshot.manualOrder,
                        isVividPalette: appSettings.vividStatusPaletteEnabled,
                        isHDREnabled: appSettings.runnerHDREnabled,
                        strings: strings,
                        feedback: feedback,
                        onOpenTeam: {
                            feedback.fire(.open)
                            activePicker = .team
                        },
                        onSortAlphabetically: {
                            runnerStore.sortAlphabetically(
                                directory: appSettings.housekeepers,
                                locale: strings.language.locale
                            )
                            triggerListWave(kind: .listWave)
                        },
                        onOpenNewList: {
                            feedback.fire(.open)
                            activePicker = .newList
                        }
                    )
                }
            }
        }
        .onAppear {
            feedback.configure(
                sound: appSettings.runnerSoundEnabled,
                haptics: appSettings.runnerHapticsEnabled
            )
            currentDate = Date()
        }
        .onDisappear {
            dragState = nil
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { dragState = nil }
        }
        .onChange(of: appSettings.runnerHDREnabled) { _, enabled in
            if !enabled {
                rowHDRPulses.removeAll()
                counterHDRPulse = nil
            }
        }
        .sheet(item: $activePicker) { mode in
            RunnerPickerSheet(
                mode: mode,
                directory: appSettings.housekeepers,
                initialSelectedIDs: Set(rows.map(\.id)),
                isVividPalette: appSettings.vividStatusPaletteEnabled,
                isHDREnabled: appSettings.runnerHDREnabled,
                strings: strings,
                feedback: feedback,
                onConfirm: { selectedIDs in
                    let previousIDs = Set(rows.map(\.id))
                    if mode == .team {
                        runnerStore.applyTeam(
                            selectedIDs: selectedIDs,
                            directory: appSettings.housekeepers,
                            locale: strings.language.locale
                        )
                        let addedIDs = selectedIDs.subtracting(previousIDs)
                        if !addedIDs.isEmpty {
                            triggerListWave(kind: .listWave, onlyIDs: addedIDs)
                        } else {
                            triggerListWave(kind: .listWave)
                        }
                    } else {
                        runnerStore.applyNewList(
                            selectedIDs: selectedIDs,
                            directory: appSettings.housekeepers,
                            locale: strings.language.locale
                        )
                        triggerListWave(kind: .listWave)
                    }
                    activePicker = nil
                },
                onCancel: {
                    activePicker = nil
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
        .sheet(isPresented: $isSettingsPresented) {
            RunnerSettingsSheet(
                appSettings: appSettings,
                workSession: workSession,
                feedback: feedback,
                onSwitchMode: { nextMode in
                    isSettingsPresented = false
                    appSettings.workMode = nextMode
                },
                onClose: {
                    isSettingsPresented = false
                }
            )
            .presentationDetents([.large])
            .presentationDragIndicator(.hidden)
        }
    }

    private func storageWarningBanner(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Button(action: { runnerStore.retryStorage() }) {
                Label(strings.retry, systemImage: "arrow.clockwise")
                    .frame(minHeight: 44)
            }
            .buttonStyle(.bordered)
        }
        .foregroundStyle(.white)
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(hex: 0x78281E), in: RoundedRectangle(cornerRadius: 12))
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private var contentArea: some View {
        ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if rows.isEmpty {
                        RunnerEmptyStateCard(
                            isVividPalette: appSettings.vividStatusPaletteEnabled,
                            isHDREnabled: appSettings.runnerHDREnabled,
                            strings: strings,
                            feedback: feedback
                        ) {
                            feedback.fire(.open)
                            activePicker = .newList
                        }
                    } else {
                        VStack(spacing: RunnerTheme.rowGap) {
                            ForEach(rows) { row in
                                RunnerRowView(
                                    row: row,
                                    displayNumber: displayNumber(for: row),
                                    isDepthEnabled: appSettings.runnerDepthEnabled,
                                    isVividPalette: appSettings.vividStatusPaletteEnabled,
                                    isHDREnabled: appSettings.runnerHDREnabled,
                                    hdrPulseEvent: rowHDRPulses[row.id],
                                    isDragging: dragState?.id == row.id,
                                    isLanded: landedID == row.id,
                                    isAnyDragActive: dragState != nil,
                                    strings: strings,
                                    feedback: feedback,
                                    onToggleReady: {
                                        handleToggleReady(id: row.id)
                                    },
                                    onMove: { step in
                                        moveRow(id: row.id, by: step, scrollProxy: scrollProxy)
                                    },
                                    onDragChanged: { value in
                                        handleDragChanged(row: row, value: value, scrollProxy: scrollProxy)
                                    },
                                    onDragEnded: { _ in
                                        handleDragEnded()
                                    }
                                )
                                .id(row.id)
                                .offset(y: rowOffset(for: row))
                                .zIndex(dragState?.id == row.id ? 10 : 0)
                                .animation(
                                    dragState?.id == row.id || reduceMotion
                                        ? .none
                                        : .easeInOut(duration: 0.18),
                                    value: dragState?.currentIndex
                                )
                            }
                        }
                        .coordinateSpace(name: "runnerSheet")

                        Text(strings.hint)
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(RunnerTheme.mintDim)
                            .shadow(color: .black.opacity(0.85), radius: 2, y: 1)
                            .padding(.top, 14)
                            .padding(.horizontal, 2)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 18)
            }
            .scrollDisabled(dragState != nil)
            .scrollIndicators(.hidden)
        }
    }

    private func moveRow(id: HousekeeperID, by step: Int, scrollProxy: ScrollViewProxy) {
        let current = rows
        guard dragState == nil, let source = current.firstIndex(where: { $0.id == id }),
              current.indices.contains(source + step),
              runnerStore.reorder(from: source, to: source + step, directory: appSettings.housekeepers, locale: strings.language.locale)
        else { return }
        feedback.fire(.drop)
        scrollProxy.scrollTo(id, anchor: nil)
    }

    private func handleToggleReady(id: HousekeeperID) {
        let wasAllDone = allDone
        guard let newDone = runnerStore.toggleDone(id: id) else { return }
        feedback.fire(newDone ? .done : .undo)
        triggerCounterBump()
        triggerRowHDRPulse(id: id, kind: .statusToggle, isGreen: newDone)
        triggerCounterHDRPulse(kind: .reorderDrop, isGreen: newDone)
        if !wasAllDone && allDone {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(260))
                feedback.fire(.celebrate)
                triggerCounterParty()
                triggerCounterHDRPulse(kind: .celebrate, isGreen: true)
                triggerListWave(kind: .celebrate)
            }
        }
    }

    private func triggerRowHDRPulse(
        id: HousekeeperID,
        kind: RunnerHDRPulseKind,
        isGreen: Bool,
        delayMilliseconds: Int = 0
    ) {
        guard appSettings.runnerHDREnabled else { return }
        hdrPulseGeneration += 1
        let generation = hdrPulseGeneration
        let start = Date().addingTimeInterval(Double(delayMilliseconds) / 1000.0)
        let event = RunnerHDRPulseEvent(
            generation: generation,
            kind: kind,
            isGreen: isGreen,
            startedAt: start
        )
        rowHDRPulses[id] = event
        let cleanupMs = delayMilliseconds + Int(ceil(kind.envelope.cleanupTime * 1000))
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(cleanupMs))
            guard rowHDRPulses[id]?.generation == generation else { return }
            rowHDRPulses[id] = nil
        }
    }

    private func triggerCounterHDRPulse(kind: RunnerHDRPulseKind, isGreen: Bool) {
        guard appSettings.runnerHDREnabled else { return }
        hdrPulseGeneration += 1
        let generation = hdrPulseGeneration
        let event = RunnerHDRPulseEvent(
            generation: generation,
            kind: kind,
            isGreen: isGreen,
            startedAt: Date()
        )
        counterHDRPulse = event
        Task { @MainActor in
            try? await Task.sleep(for: kind.envelope.cleanupDelay)
            guard counterHDRPulse?.generation == generation else { return }
            counterHDRPulse = nil
        }
    }

    private func triggerListWave(
        kind: RunnerHDRPulseKind,
        onlyIDs: Set<HousekeeperID>? = nil
    ) {
        guard appSettings.runnerHDREnabled else { return }
        let targetRows = rows.filter { row in
            onlyIDs == nil || onlyIDs?.contains(row.id) == true
        }.prefix(14)
        for (offset, row) in targetRows.enumerated() {
            triggerRowHDRPulse(
                id: row.id,
                kind: kind,
                isGreen: kind == .celebrate ? true : row.entry.done,
                delayMilliseconds: offset * 42
            )
        }
    }

    private func triggerCounterBump() {
        guard !reduceMotion else { return }
        counterBump = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            counterBump = false
        }
    }

    private func triggerCounterParty() {
        guard !reduceMotion else { return }
        counterParty = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(550))
            counterParty = false
        }
    }

    private func handleDragChanged(row: RunnerVisibleRow, value: DragGesture.Value, scrollProxy: ScrollViewProxy) {
        let count = rows.count
        guard count > 1 else { return }
        if dragState == nil {
            feedback.fire(.lift)
            dragState = DragState(
                id: row.id,
                startIndex: row.index,
                currentIndex: row.index,
                translationY: 0
            )
        }
        guard var current = dragState, current.id == row.id else { return }
        let step = RunnerTheme.rowStep
        let minOffset = -CGFloat(current.startIndex) * step - 8
        let maxOffset = CGFloat(count - 1 - current.startIndex) * step + 8
        let clamped = min(max(value.translation.height, minOffset), maxOffset)
        current.translationY = clamped

        let proposed = Int((CGFloat(current.startIndex) + clamped / step).rounded())
        let targetIndex = min(max(proposed, 0), count - 1)
        if targetIndex != current.currentIndex {
            current.currentIndex = targetIndex
            feedback.fire(.step)
            triggerRowHDRPulse(id: row.id, kind: .dragStep, isGreen: row.entry.done)
            if rows.indices.contains(targetIndex) {
                let anchorID = rows[targetIndex].id
                withAnimation(.easeOut(duration: 0.16)) {
                    scrollProxy.scrollTo(anchorID, anchor: nil)
                }
            }
        }
        dragState = current
    }

    private func handleDragEnded() {
        guard let current = dragState else { return }
        dragState = nil
        if current.startIndex != current.currentIndex {
            let movedID = current.id
            let movedDone = rows.first(where: { $0.id == movedID })?.entry.done ?? false
            _ = runnerStore.reorder(
                from: current.startIndex,
                to: current.currentIndex,
                directory: appSettings.housekeepers,
                locale: strings.language.locale
            )
            feedback.fire(.drop)
            triggerRowHDRPulse(id: movedID, kind: .reorderDrop, isGreen: movedDone)
            landedID = movedID
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(280))
                if landedID == movedID {
                    landedID = nil
                }
            }
        } else {
            feedback.fire(.drop)
        }
    }

    private func rowOffset(for row: RunnerVisibleRow) -> CGFloat {
        guard let drag = dragState else { return 0 }
        if row.id == drag.id { return drag.translationY }
        let step = RunnerTheme.rowStep
        if drag.startIndex < drag.currentIndex, row.index > drag.startIndex, row.index <= drag.currentIndex {
            return -step
        }
        if drag.startIndex > drag.currentIndex, row.index >= drag.currentIndex, row.index < drag.startIndex {
            return step
        }
        return 0
    }

    private func displayNumber(for row: RunnerVisibleRow) -> Int {
        guard let drag = dragState else { return row.index + 1 }
        if row.id == drag.id { return drag.currentIndex + 1 }
        if drag.startIndex < drag.currentIndex, row.index > drag.startIndex, row.index <= drag.currentIndex {
            return row.index
        }
        if drag.startIndex > drag.currentIndex, row.index >= drag.currentIndex, row.index < drag.startIndex {
            return row.index + 2
        }
        return row.index + 1
    }
}
