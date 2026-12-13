#if DEBUG
import SwiftUI

struct SettingsTestDataSection: View {
    @Bindable var workSession: WorkSessionStore
    let housekeepers: [Housekeeper]

    @Environment(\.interactionFeedback) private var feedback
    @State private var confirmPreview = false
    @State private var preview: TestWorkAssignmentPreview?
    @State private var previewFailed = false

    var body: some View {
        SettingsPanel(
            title: "Демонстрация",
            subtitle: workSession.canPreviewTestAssignment
                ? "Предпросмотр не изменяет и не сохраняет рабочую смену."
                : "Доступно только при пустой незаблокированной смене."
        ) {
            Button { confirmPreview = true } label: {
                SettingsInfoRow(
                    title: "Пример распределения номеров",
                    value: "Посмотреть",
                    systemName: "shuffle.circle.fill",
                    subtitle: "Комнаты распределяются между сотрудниками случайно, только для просмотра."
                )
            }
            .buttonStyle(.plain)
            .disabled(!workSession.canPreviewTestAssignment)
            .confirmationDialog("Создать пример распределения?", isPresented: $confirmPreview, titleVisibility: .visible) {
                Button("Показать пример", action: showPreview)
                Button("Отмена", role: .cancel) {}
            } message: {
                Text("Рабочая смена не изменится. После закрытия пример исчезнет.")
            }
            .alert("Не удалось создать пример", isPresented: $previewFailed) {
                Button("Закрыть", role: .cancel) {}
            }
        }
        .sheet(item: $preview) { sample in
            NavigationStack {
                List {
                    Text("Сотрудников: \(sample.summary.housekeeperCount). Комнат: \(sample.summary.roomCount).")
                    ForEach(sample.carts) { cart in
                        let id = sample.selection.housekeeperID(forCart: cart.id)
                        let name = housekeepers.first { $0.id == id }?.displayName
                        VStack(alignment: .leading, spacing: 6) {
                            Text(name ?? "Тележка \(cart.id)").font(.headline)
                            Text(cart.rooms.map(\.id).joined(separator: ", "))
                        }
                    }
                }
                .navigationTitle("Пример без сохранения")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Закрыть") { preview = nil }
                    }
                }
            }
        }
    }

    private func showPreview() {
        guard let sample = workSession.testAssignmentPreview(housekeepers: housekeepers) else {
            feedback.invalid()
            previewFailed = true
            return
        }
        preview = sample
        feedback.confirm()
    }
}
#endif
