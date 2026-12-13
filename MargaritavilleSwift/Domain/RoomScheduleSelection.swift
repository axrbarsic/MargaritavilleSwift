import Foundation

enum RoomSchedulePeriod: String, CaseIterable, Codable, Identifiable, Sendable {
    case am
    case pm

    var id: String { rawValue }
    var label: String { rawValue.uppercased() }
}

/// The day belongs to the selection, not the time when the sheet is dismissed.
/// The full anchor also disambiguates a repeated local hour at the end of DST.
struct RoomScheduleSelection: Codable, Equatable, Sendable {
    static let hours = Array(1...12)
    static let minutes = [0, 15, 30, 45]

    var day: Date
    var hour: Int
    var minute: Int
    var period: RoomSchedulePeriod

    var displayLabel: String {
        "\(hour):\(String(format: "%02d", minute)) \(period.label)"
    }

    init(hour: Int, minute: Int, period: RoomSchedulePeriod, day: Date = Date()) {
        self.day = day
        self.hour = hour
        self.minute = minute
        self.period = period
    }

    init(date: Date, calendar: Calendar = .current, roundToQuarter: Bool = true) {
        let anchor = roundToQuarter ? Self.quarter(containing: date, next: false, calendar: calendar) : date
        let hour24 = calendar.component(.hour, from: anchor)
        self.init(
            hour: hour24 % 12 == 0 ? 12 : hour24 % 12,
            minute: calendar.component(.minute, from: anchor),
            period: hour24 >= 12 ? .pm : .am,
            day: anchor
        )
    }

    /// Reject a past or nonexistent wall time. Never turn it into an immediate
    /// opening, move it to another day, or silently normalize a DST gap.
    func scheduledDate(after now: Date = Date(), calendar: Calendar = .current) -> Date? {
        guard Self.hours.contains(hour), (0..<60).contains(minute) else { return nil }
        let hour24 = hour % 12 + (period == .pm ? 12 : 0)
        let start = calendar.startOfDay(for: day)
        guard let end = calendar.date(byAdding: .day, value: 1, to: start), now < end else { return nil }
        if calendar.component(.hour, from: day) == hour24,
           calendar.component(.minute, from: day) == minute, day > now {
            return day
        }
        let target = DateComponents(hour: hour24, minute: minute, second: 0)
        for occurrence in [Calendar.RepeatedTimePolicy.first, .last] {
            if let date = calendar.nextDate(
                after: start.addingTimeInterval(-1),
                matching: target,
                matchingPolicy: .strict,
                repeatedTimePolicy: occurrence,
                direction: .forward
            ), date < end, date > now {
                return date
            }
        }
        return nil
    }

    static func defaultSelection(now: Date = Date(), calendar: Calendar = .current) -> RoomScheduleSelection {
        RoomScheduleSelection(
            date: quarter(containing: now, next: true, calendar: calendar),
            calendar: calendar,
            roundToQuarter: false
        )
    }

    private static func quarter(containing date: Date, next: Bool, calendar: Calendar) -> Date {
        let minute = calendar.component(.minute, from: date)
        let minuteStart = calendar.dateInterval(of: .minute, for: date)?.start ?? date
        let remainder = minute % 15
        let delta = next || remainder >= 8 ? 15 - remainder : -remainder
        return minuteStart.addingTimeInterval(TimeInterval(delta * 60))
    }
}
