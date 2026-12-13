import SwiftUI

struct HousekeeperCatalogEditorSection: View {
    @Bindable var appSettings: AppSettingsStore
    @Bindable var workSession: WorkSessionStore
    @Environment(\.interactionFeedback) private var feedback
    @State private var deleteTarget: Housekeeper?
    @State private var newName = ""
    @State private var message = "Имена идут из свежих листов; список можно менять под смену."

    var body: some View {
        SettingsPanel(
            title: "Уборщицы",
            subtitle: "Имена, цвета и назначения тележек для первого экрана Margaritaville."
        ) {
            inputRow
            Text(message)
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(OceanKeyTheme.secondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 6)
            ForEach(appSettings.housekeepers) { housekeeper in
                housekeeperRow(housekeeper)
            }
        }
        .modifier(HousekeeperDeleteConfirmation(
            target: $deleteTarget,
            appSettings: appSettings,
            workSession: workSession,
            strings: RunnerStrings(language: .ru)
        ) { housekeeper in
            feedback.deselect()
            message = "\(housekeeper.displayName) удалена из справочника."
        })
    }

    private var inputRow: some View {
        HStack(spacing: 10) {
            TextField("Имя", text: $newName)
                .textInputAutocapitalization(.words)
                .font(.system(size: 17, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(.black.opacity(0.24))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

            Button(action: addHousekeeper) {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .black))
                    .frame(width: 48, height: 48)
                    .foregroundStyle(OceanKeyTheme.roomForeground)
                    .background(OceanKeyTheme.accent)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Добавить сотрудника")
        }
    }

    private func housekeeperRow(_ housekeeper: Housekeeper) -> some View {
        HStack(spacing: 10) {
            Menu {
                ForEach(HousekeeperPalette.allCases) { palette in
                    Button {
                        feedback.tap()
                        appSettings.setHousekeeperPalette(id: housekeeper.id, palette: palette)
                    } label: {
                        Text(palette.rawValue.capitalized)
                    }
                }
            } label: {
                Circle()
                    .fill(housekeeper.palette.color)
                    .frame(width: 44, height: 44)
                    .overlay {
                        Circle()
                            .stroke(.white.opacity(0.65), lineWidth: 1.2)
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Цвет: \(housekeeper.displayName)")
            .accessibilityValue(housekeeper.palette.rawValue.capitalized)

            HousekeeperNameField(
                housekeeper: housekeeper,
                onCommit: { name in
                    appSettings.renameHousekeeper(id: housekeeper.id, displayName: name)
                    message = "\(name) сохранена."
                }
            )

            Button {
                deleteTarget = housekeeper
            } label: {
                Image(systemName: "trash.fill")
                    .font(.system(size: 15, weight: .black))
                    .frame(width: 44, height: 44)
                    .foregroundStyle(.white.opacity(0.82))
                    .background(Color.red.opacity(0.24))
                    .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить: \(housekeeper.displayName)")
        }
        .padding(10)
        .background(OceanKeyTheme.surface.opacity(0.84))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(housekeeper.palette.color.opacity(0.34), lineWidth: 1)
        }
    }

    private func addHousekeeper() {
        if let housekeeper = appSettings.addHousekeeper(named: newName) {
            feedback.confirm()
            message = "\(housekeeper.displayName) добавлена."
            newName = ""
        } else {
            feedback.holdWarning()
            message = "Напиши имя перед добавлением."
        }
    }
}

// Both editors share one alert and revalidate against live assignments on commit.
struct HousekeeperDeleteConfirmation: ViewModifier {
    @Binding var target: Housekeeper?
    let appSettings: AppSettingsStore
    let workSession: WorkSessionStore
    let strings: RunnerStrings
    let onDeleted: (Housekeeper) -> Void
    @Environment(RunnerStore.self) private var runnerStore: RunnerStore?

    func body(content: Content) -> some View {
        let blocked = target.flatMap { reason(for: $0.id) }
        return content.alert(
            blocked == nil ? strings.removeConfirm(name: target?.displayName ?? "") : (target?.displayName ?? ""),
            isPresented: Binding(get: { target != nil }, set: { if !$0 { target = nil } }),
            presenting: target
        ) { person in
            if blocked == nil {
                Button(strings.remove, role: .destructive) {
                    guard reason(for: person.id) == nil else { return }
                    appSettings.removeHousekeeper(id: person.id)
                    onDeleted(person)
                }
            }
            Button(blocked == nil ? strings.cancel : strings.close, role: .cancel) {}
        } message: { _ in
            Text(blocked ?? strings.removeNote)
        }
    }

    private func reason(for id: HousekeeperID) -> String? {
        guard workSession.hasLoadedInitialSnapshot, workSession.loadFailure == nil,
              let runnerStore, !runnerStore.isLoading, !runnerStore.storageReadFailed,
              !runnerStore.storageWriteFailed, appSettings.housekeeper(id: id) != nil
        else { return strings.removeUnavailable }
        if workSession.selection.cartHousekeeperIDs.values.contains(id) { return strings.removeHouseman }
        if runnerStore.snapshot.entries.contains(where: { $0.id == id }) { return strings.removeRunner }
        if appSettings.housekeepers.count < 2 { return strings.removeLast }
        return nil
    }
}

private struct HousekeeperNameField: View {
    let housekeeper: Housekeeper
    let onCommit: (String) -> Void
    @State private var draftName: String

    init(housekeeper: Housekeeper, onCommit: @escaping (String) -> Void) {
        self.housekeeper = housekeeper
        self.onCommit = onCommit
        _draftName = State(initialValue: housekeeper.displayName)
    }

    var body: some View {
        TextField("Имя", text: $draftName)
            .textInputAutocapitalization(.words)
            .font(.system(size: 17, weight: .black, design: .rounded))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .frame(height: 46)
            .background(.black.opacity(0.20))
            .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
            .onSubmit(commit)
            .onChange(of: draftName) { _, value in
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                onCommit(trimmed)
            }
    }

    private func commit() {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            draftName = housekeeper.displayName
        } else {
            onCommit(trimmed)
        }
    }
}
