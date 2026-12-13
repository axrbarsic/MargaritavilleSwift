import Foundation
import Testing
@testable import MargaritavilleSwift

private var scheduleCalendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "America/New_York")!
    return calendar
}

private func scheduleDate(_ day: String) -> Date {
    ISO8601DateFormatter().date(from: day)!
}

@Test
func scheduleCoversEveryQuarterOfEveryAMAndPMHour() {
    let calendar = scheduleCalendar
    let start = scheduleDate("2026-06-06T00:00:00-04:00")
    #expect(RoomScheduleSelection.hours == Array(1...12))
    for index in 0..<96 {
        let date = start.addingTimeInterval(Double(index * 900))
        let selection = RoomScheduleSelection(date: date, calendar: calendar)
        #expect(selection.hour == ((index / 4 + 11) % 12) + 1)
        #expect(selection.minute == index % 4 * 15)
        #expect(selection.period == (index < 48 ? .am : .pm))
        #expect(selection.scheduledDate(after: start.addingTimeInterval(-1), calendar: calendar) == date)
    }
}

@Test
func scheduleNextQuarterCarriesTheDayAndResistsStaleSheet() {
    let calendar = scheduleCalendar
    let before = scheduleDate("2026-12-31T23:59:59-05:00")
    let midnight = before.addingTimeInterval(1)
    let selection = RoomScheduleSelection.defaultSelection(now: before, calendar: calendar)
    #expect(selection.displayLabel == "12:00 AM")
    #expect(selection.scheduledDate(after: before, calendar: calendar) == midnight)
    #expect(selection.scheduledDate(after: midnight, calendar: calendar) == nil)
    #expect(selection.scheduledDate(after: midnight.addingTimeInterval(1), calendar: calendar) == nil)
    let next = RoomScheduleSelection.defaultSelection(now: midnight, calendar: calendar)
    #expect(next.scheduledDate(after: midnight, calendar: calendar) == midnight.addingTimeInterval(900))
}

@Test
func schedulePreventsSilentDayShiftsAndSupportsBothDSTTransitions() {
    let calendar = scheduleCalendar
    let beforeGap = scheduleDate("2026-03-08T01:59:59-05:00")
    let missing = RoomScheduleSelection(hour: 2, minute: 30, period: .am, day: beforeGap)
    #expect(missing.scheduledDate(after: beforeGap, calendar: calendar) == nil)
    let afterGap = RoomScheduleSelection.defaultSelection(now: beforeGap, calendar: calendar)
    #expect(afterGap.displayLabel == "3:00 AM")
    #expect(afterGap.scheduledDate(after: beforeGap, calendar: calendar) == beforeGap.addingTimeInterval(1))

    let beforeFold = scheduleDate("2026-11-01T01:59:59-04:00")
    let secondHour = RoomScheduleSelection.defaultSelection(now: beforeFold, calendar: calendar)
    #expect(secondHour.displayLabel == "1:00 AM")
    #expect(secondHour.scheduledDate(after: beforeFold, calendar: calendar) == beforeFold.addingTimeInterval(1))
    let afternoon = scheduleDate("2026-12-10T17:00:00-05:00")
    let past = RoomScheduleSelection(hour: 4, minute: 45, period: .pm, day: afternoon)
    #expect(past.scheduledDate(after: afternoon, calendar: calendar) == nil)
}

@Test
func scheduleReminderUsesActualTimeAndDoesNotClaimTheRoomOpened() {
    let date = scheduleDate("2026-06-06T17:53:00-04:00")
    let message = RoomScheduleReminder.message(roomID: "101", dueAt: date, calendar: scheduleCalendar)
    #expect(message == "Комната 101: назначенное время 5:53 PM.")
    let components = RoomScheduleReminder.components(for: date)
    #expect(components.timeZone?.secondsFromGMT() == 0)
    #expect(components.date == date)
    let nearest = RoomScheduleSelection(date: date, calendar: scheduleCalendar)
    #expect(nearest.displayLabel == "6:00 PM")
}

@Test
func schedulePlanCancelsOnlyStaleRoomRemindersAndReplacesLegacyTimes() {
    let now = scheduleDate("2026-06-06T16:00:00-04:00")
    let next = now.addingTimeInterval(900)
    let old = RoomScheduleReminder.identifier(for: "101")
    let changed = RoomScheduleReminder.identifier(for: "102")
    let legacy = RoomScheduleReminder.identifier(for: "103")
    let same = RoomScheduleReminder.identifier(for: "104")
    let plan = RoomScheduleReminder.Plan(
        times: ["102": next, "103": next, "104": next, "105": now, "106": next],
        pending: [old: next, changed: now, legacy: .distantPast, same: next, "other.alert": now],
        now: now
    )
    #expect(Set(plan.remove) == [old, changed, legacy])
    #expect(plan.add == ["102": next, "103": next, "106": next])
}

@Test
func scheduleResetAndRemovalClearTheReminderAndPreserveWriteTimestamps() throws {
    let now = Date()
    let room = RoomCell(id: "101", opened: false, completedTasks: [], isVIP: false)
    let cart = CartSection(id: 1, building: "A1", rooms: [room])
    let store = WorkSessionStore(carts: [cart], hotelProfile: .margaritaville)
    let due = now.addingTimeInterval(900)
    store.setSchedule(due, roomId: "101")
    #expect(store.notificationSchedule == ["101": due])
    store.resetSimpleCycle(roomId: "101")
    let reset = try #require(store.room(id: "101"))
    #expect(reset.scheduledTime == nil)
    #expect(reset.scheduledUpdatedAt != nil)
    #expect(reset.strippedUpdatedAt != nil && reset.linenUpdatedAt != nil && reset.balconyUpdatedAt != nil)
    #expect(store.notificationSchedule?.isEmpty == true)
    store.setSchedule(due, roomId: "101")
    store.carts = []
    #expect(store.notificationSchedule?.isEmpty == true)
    store.hasLoadedInitialSnapshot = false
    #expect(store.notificationSchedule == nil)
    store.hasLoadedInitialSnapshot = true
    store.recordLoadFailure(.init(message: "read failed"))
    #expect(store.notificationSchedule == nil)
}

@Test
func scheduleResumeUsesDueTimeOnlyForTheActualTransitionAndDoesNotReopenCompletedRooms() {
    let due = Date().addingTimeInterval(60)
    let resumed = due.addingTimeInterval(630)
    let rooms = [
        RoomCell(id: "101", opened: false, completedTasks: [], isVIP: false, scheduledTime: due),
        RoomCell(id: "102", opened: true, completedTasks: Set(RoomTask.allCases), isVIP: false, scheduledTime: due)
    ]
    let store = WorkSessionStore(
        carts: [CartSection(id: 1, building: "A1", rooms: rooms)], hotelProfile: .margaritaville
    )
    #expect(store.advanceScheduledRooms(now: due.addingTimeInterval(-1)).isEmpty)
    #expect(store.advanceScheduledRooms(now: resumed) == ["101"])
    #expect(store.room(id: "101")?.timeline.openedAt == due)
    #expect(store.room(id: "101")?.statusChangedAt == due)
    #expect(store.room(id: "101")?.scheduledUpdatedAt == resumed)
    #expect(store.room(id: "102")?.status(in: .simpleCycle) == .ready)
    #expect(store.notificationSchedule?.isEmpty == true)
    #expect(store.history.first?.happenedAt == due)
    #expect(store.advanceScheduledRooms(now: resumed).isEmpty)
}
