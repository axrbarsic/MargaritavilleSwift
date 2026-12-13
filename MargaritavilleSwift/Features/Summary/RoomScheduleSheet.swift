import SwiftUI

struct RoomScheduleSheet: View {
    let route: RoomScheduleRoute
    let onSet: (RoomCell.ID, Date) -> Void
    let onClear: (RoomCell.ID) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.interactionFeedback) private var feedback
    @State private var selection: RoomScheduleSelection
    @State private var now = Date()

    init(
        route: RoomScheduleRoute,
        onSet: @escaping (RoomCell.ID, Date) -> Void,
        onClear: @escaping (RoomCell.ID) -> Void
    ) {
        self.route = route
        self.onSet = onSet
        self.onClear = onClear
        _selection = State(
            initialValue: route.initialDate.map { RoomScheduleSelection(date: $0, roundToQuarter: false) }
                ?? RoomScheduleSelection.defaultSelection()
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            header
            DatePicker(
                dayLabel,
                selection: $selection.day,
                in: Calendar.current.startOfDay(for: now)...,
                displayedComponents: .date
            )
            .font(.headline)
            wheelPanel
            if selection.scheduledDate(after: now) == nil {
                Text("Выбери будущее время или другую дату.")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            actionRow
        }
        .padding(18)
        .background(OceanKeyTheme.surface)
        .presentationDetents([.height(450), .large])
        .task {
            while !Task.isCancelled {
                now = Date()
                do { try await Task.sleep(for: .seconds(10)) } catch { break }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private var dayLabel: String {
        let calendar = Calendar.current
        if calendar.isDate(selection.day, inSameDayAs: now) { return "Сегодня" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(selection.day, inSameDayAs: tomorrow) { return "Завтра" }
        return "Дата"
    }

    // Older snapshots may contain minutes that were not aligned to the wheel.
    private var minuteOptions: [Int] {
        let minutes = RoomScheduleSelection.minutes
        guard let initial = route.initialDate else { return minutes }
        let value = Calendar.current.component(.minute, from: initial)
        return minutes.contains(value) ? minutes : (minutes + [value]).sorted()
    }

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("Время открытия")
                    .font(.system(size: 24, weight: .black, design: .rounded))
                    .foregroundStyle(.white)
                Text("Комната \(route.roomID)")
                    .font(.system(size: 15, weight: .black, design: .rounded))
                    .foregroundStyle(OceanKeyTheme.secondaryText)
            }
            Spacer()
            Text(selection.displayLabel)
                .font(.system(size: 20, weight: .black, design: .rounded))
                .foregroundStyle(OceanKeyTheme.roomForeground)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(OceanKeyTheme.scheduled)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
    }

    private var wheelPanel: some View {
        HStack(spacing: 8) {
            schedulePicker("Час", values: RoomScheduleSelection.hours, selection: $selection.hour) { "\($0)" }
            schedulePicker("Мин", values: minuteOptions, selection: $selection.minute) {
                String(format: "%02d", $0)
            }
            periodPicker
        }
        .padding(10)
        .background(.black.opacity(0.18))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(OceanKeyTheme.scheduled.opacity(0.42), lineWidth: 1)
        }
    }

    private var periodPicker: some View {
        Picker("AM/PM", selection: $selection.period) {
            ForEach(RoomSchedulePeriod.allCases) { period in
                Text(period.label).tag(period)
            }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .frame(height: 142)
        .clipped()
        .onChange(of: selection.period) { _, _ in feedback.tap() }
    }

    private func schedulePicker(
        _ title: String,
        values: [Int],
        selection: Binding<Int>,
        label: @escaping (Int) -> String
    ) -> some View {
        Picker(title, selection: selection) {
            ForEach(values, id: \.self) { value in
                Text(label(value)).tag(value)
            }
        }
        .pickerStyle(.wheel)
        .frame(maxWidth: .infinity)
        .frame(height: 142)
        .clipped()
        .onChange(of: selection.wrappedValue) { _, _ in feedback.tap() }
    }

    private var actionRow: some View {
        HStack(spacing: 10) {
            Button(action: clearSchedule) {
                Text("Очистить")
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .buttonStyle(.bordered)

            Button(action: setSchedule) {
                Text("Установить")
                    .fontWeight(.black)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
            }
            .disabled(selection.scheduledDate(after: now) == nil)
            .buttonStyle(.borderedProminent)
            .tint(OceanKeyTheme.scheduled)
            .foregroundStyle(OceanKeyTheme.roomForeground)
        }
    }

    private func clearSchedule() {
        feedback.deselect()
        onClear(route.roomID)
        dismiss()
    }

    private func setSchedule() {
        now = Date()
        guard let dueAt = selection.scheduledDate(after: now) else { return }
        feedback.confirm()
        onSet(route.roomID, dueAt)
        dismiss()
    }
}

#Preview {
    RoomScheduleSheet(
        route: RoomScheduleRoute(roomID: "306", initialDate: Date()),
        onSet: { _, _ in },
        onClear: { _ in }
    )
    .preferredColorScheme(.dark)
}
