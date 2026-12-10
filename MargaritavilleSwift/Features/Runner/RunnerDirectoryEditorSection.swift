import SwiftUI

struct RunnerDirectoryEditorSection: View {
    @Bindable var appSettings: AppSettingsStore
    @Bindable var workSession: WorkSessionStore
    let strings: RunnerStrings
    let feedback: RunnerFeedbackEngine

    private enum EditorTarget: Equatable {
        case existing(HousekeeperID)
        case creating
    }

    @State private var editorTarget: EditorTarget?
    @State private var draftName = ""
    @State private var draftPalette: HousekeeperPalette = .coral
    @State private var editorError: String?
    @State private var confirmDeleteID: HousekeeperID?
    @State private var poppedPalette: HousekeeperPalette?

    private var sortedStaff: [Housekeeper] {
        RunnerListEngine.sortedDirectory(appSettings.housekeepers, locale: strings.language.locale)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(strings.directory.uppercased())
                .font(.system(size: 13, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(RunnerTheme.mintDim)
                .padding(.top, 18)
                .padding(.bottom, 6)

            ForEach(sortedStaff) { housekeeper in
                if editorTarget == .existing(housekeeper.id) {
                    employeeEditor(isNew: false, targetID: housekeeper.id)
                } else if confirmDeleteID == housekeeper.id {
                    deleteConfirmationCard(for: housekeeper)
                } else {
                    staffRow(housekeeper)
                }
            }

            if editorTarget == .creating {
                employeeEditor(isNew: true, targetID: nil)
            } else {
                Button {
                    startCreatingEmployee()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .black))
                        Text(strings.addEmployee)
                            .font(.system(size: 15, weight: .heavy, design: .rounded))
                    }
                    .foregroundStyle(Color(hex: 0xEEF5F0))
                    .frame(maxWidth: .infinity)
                    .frame(height: RunnerTheme.buttonHeight)
                    .background(RunnerTheme.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .padding(.top, 12)
            }
        }
    }

    private func staffRow(_ housekeeper: Housekeeper) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(housekeeper.palette.color)
                .frame(width: 12, height: 12)

            Text(housekeeper.displayName)
                .font(.system(size: 17, weight: .bold, design: .rounded))
                .foregroundStyle(Color(hex: 0xEEF5F0))
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                editorTarget = .existing(housekeeper.id)
                draftName = housekeeper.displayName
                draftPalette = housekeeper.palette
                confirmDeleteID = nil
                editorError = nil
                feedback.fire(.open)
            } label: {
                Text(strings.edit)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xEEF5F0))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(RunnerTheme.secondary)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                confirmDeleteID = housekeeper.id
                editorTarget = nil
                editorError = nil
                feedback.fire(.warning)
            } label: {
                Text(strings.remove)
                    .font(.system(size: 14, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(hex: 0xEEF5F0))
                    .padding(.horizontal, 12)
                    .frame(height: 34)
                    .background(Color(red: 170.0 / 255.0, green: 40.0 / 255.0, blue: 40.0 / 255.0).opacity(0.55))
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .frame(minHeight: 50)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func employeeEditor(isNew: Bool, targetID: HousekeeperID?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(strings.namePlaceholder, text: $draftName)
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .onSubmit { commitEmployee(isNew: isNew, targetID: targetID) }
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(RunnerTheme.fieldBackground)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(RunnerTheme.line, lineWidth: 1)
                }

            LazyVGrid(columns: Array(repeating: GridItem(.fixed(32), spacing: 8), count: 5), alignment: .leading, spacing: 8) {
                ForEach(HousekeeperPalette.allCases) { palette in
                    Button {
                        draftPalette = palette
                        poppedPalette = palette
                        feedback.fire(.select)
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(220))
                            if poppedPalette == palette { poppedPalette = nil }
                        }
                    } label: {
                        Circle()
                            .fill(palette.color)
                            .frame(width: 32, height: 32)
                            .overlay {
                                Circle()
                                    .stroke(draftPalette == palette ? Color.white : .clear, lineWidth: 3)
                            }
                            .scaleEffect(poppedPalette == palette ? 1.2 : 1.0)
                            .animation(.spring(response: 0.24, dampingFraction: 0.55), value: poppedPalette == palette)
                    }
                    .buttonStyle(.plain)
                }
            }

            if let editorError {
                Text(editorError)
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color(hex: 0xFF9C8A))
            }

            HStack(spacing: 8) {
                Button {
                    editorTarget = nil
                    editorError = nil
                } label: {
                    Text(strings.cancel)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RunnerTheme.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    commitEmployee(isNew: isNew, targetID: targetID)
                } label: {
                    Text(isNew ? strings.add : strings.save)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(RunnerTheme.darkOnCTA)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RunnerTheme.cta)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func deleteConfirmationCard(for housekeeper: Housekeeper) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(strings.removeConfirm(name: housekeeper.displayName))
                .font(.system(size: 16, weight: .bold, design: .rounded))
                .foregroundStyle(.white)
            Text(strings.removeNote)
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundStyle(Color(hex: 0x9FC3AD))

            HStack(spacing: 8) {
                Button {
                    confirmDeleteID = nil
                } label: {
                    Text(strings.cancel)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(Color(hex: 0xEEF5F0))
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RunnerTheme.secondary)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    appSettings.removeHousekeeper(id: housekeeper.id)
                    workSession.removeHousekeeperAssignments(housekeeperID: housekeeper.id)
                    confirmDeleteID = nil
                    feedback.fire(.drop)
                } label: {
                    Text(strings.remove)
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .foregroundStyle(RunnerTheme.darkOnCTA)
                        .frame(maxWidth: .infinity)
                        .frame(height: 42)
                        .background(RunnerTheme.cta)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 10)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.white.opacity(0.06)).frame(height: 1)
        }
    }

    private func startCreatingEmployee() {
        editorTarget = .creating
        draftName = ""
        draftPalette = HousekeeperPalette.allCases[appSettings.housekeepers.count % HousekeeperPalette.allCases.count]
        confirmDeleteID = nil
        editorError = nil
        feedback.fire(.open)
    }

    private func commitEmployee(isNew: Bool, targetID: HousekeeperID?) {
        let cleaned = draftName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        let truncated = String(cleaned.prefix(40))
        guard !truncated.isEmpty else {
            editorError = strings.nameRequired
            feedback.fire(.warning)
            return
        }
        if isNew {
            appSettings.addHousekeeper(named: truncated, palette: draftPalette)
        } else if let targetID {
            appSettings.renameHousekeeper(id: targetID, displayName: truncated)
            appSettings.setHousekeeperPalette(id: targetID, palette: draftPalette)
        }
        editorTarget = nil
        editorError = nil
        feedback.fire(.confirm)
    }
}
