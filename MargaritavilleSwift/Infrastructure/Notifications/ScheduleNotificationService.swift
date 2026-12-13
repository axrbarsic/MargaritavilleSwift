import SwiftUI
import UserNotifications

struct ScheduleNotificationClient: Sendable {
    struct UserRequest: Sendable {
        let roomID: RoomCell.ID
        let dueAt: Date
        let onFailure: @MainActor @Sendable (String) -> Void
    }

    let synchronize: @MainActor @Sendable ([RoomCell.ID: Date], UserRequest?) -> Void
    static let noop = ScheduleNotificationClient(synchronize: { _, _ in })

    static func live(_ service: LocalScheduleNotificationService) -> ScheduleNotificationClient {
        ScheduleNotificationClient { times, request in
            service.synchronize(times, request: request)
        }
    }
}

extension WorkSessionStore {
    /// A failed/unfinished load is not an empty schedule. Keep iOS reminders
    /// intact until the store has an authoritative snapshot.
    var notificationSchedule: [RoomCell.ID: Date]? {
        guard hasLoadedInitialSnapshot, loadFailure == nil else { return nil }
        var times: [RoomCell.ID: Date] = [:]
        for cart in carts {
            for room in cart.rooms {
                if let date = room.scheduledTime {
                    times[room.id] = min(times[room.id] ?? date, date)
                }
            }
        }
        return times
    }
}

private struct RoomScheduleObserver: ViewModifier {
    let store: WorkSessionStore
    @Environment(\.scheduleNotifications) private var notifications
    @Environment(\.scenePhase) private var phase

    func body(content: Content) -> some View {
        content
            .onChange(of: store.notificationSchedule, initial: true) { _, times in
                if let times { notifications.synchronize(times, nil) }
            }
            .onChange(of: phase) { _, newPhase in
                if newPhase == .active, let times = store.notificationSchedule {
                    notifications.synchronize(times, nil)
                }
            }
    }
}

extension View {
    func roomScheduleNotifications(for store: WorkSessionStore) -> some View {
        modifier(RoomScheduleObserver(store: store))
    }
}

/// Only this app's schedule namespace is managed; never clear unrelated alerts.
enum RoomScheduleReminder {
    static let prefix = AppIdentity.scheduleNotificationIdentifierPrefix + "."
    static let timestampKey = "roomDueAt"

    static func identifier(for roomID: String) -> String { prefix + roomID }

    static func message(roomID: String, dueAt: Date, calendar: Calendar = .current) -> String {
        let selection = RoomScheduleSelection(date: dueAt, calendar: calendar, roundToQuarter: false)
        return "Комната \(roomID): назначенное время \(selection.displayLabel)."
    }

    // A fully specified UTC trigger keeps the selected instant even during
    // repeated hours, a time-zone change or a calendar preference change.
    static func components(for dueAt: Date) -> DateComponents {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar.dateComponents(
            [.calendar, .timeZone, .year, .month, .day, .hour, .minute, .second],
            from: dueAt
        )
    }

    struct Plan {
        let remove: [String]
        let add: [String: Date]

        init(times: [String: Date], pending: [String: Date], now: Date) {
            let future = times.filter { $0.value > now }
            remove = pending.compactMap { id, date in
                guard id.hasPrefix(prefix) else { return nil }
                let room = String(id.dropFirst(prefix.count))
                return future[room] == date ? nil : id
            }
            add = future.filter { pending[identifier(for: $0.key)] != $0.value }
        }
    }
}

@MainActor
final class LocalScheduleNotificationService: NSObject, UNUserNotificationCenterDelegate {
    private let center = UNUserNotificationCenter.current()
    private var desired: [String: Date] = [:]
    private var requests: [String: ScheduleNotificationClient.UserRequest] = [:]
    private var needsSync = false
    private var isSynchronizing = false

    override init() {
        super.init()
        center.delegate = self
    }

    func synchronize(_ times: [String: Date], request: ScheduleNotificationClient.UserRequest?) {
        let changed = desired.compactMap { roomID, date in
            times[roomID] == date ? nil : RoomScheduleReminder.identifier(for: roomID)
        }
        remove(changed)
        desired = times
        requests = requests.filter { times[$0.key] == $0.value.dueAt }
        if let request, times[request.roomID] == request.dueAt { requests[request.roomID] = request }
        needsSync = true
        guard !isSynchronizing else { return }
        isSynchronizing = true
        Task { await reconcile() }
    }

    // A single writer serializes authorization, replacements and cancellations.
    // A reset while the system prompt is open cannot resurrect a stale request.
    private func reconcile() async {
        defer { isSynchronizing = false }
        while needsSync {
            needsSync = false
            let pending = await Self.pendingTimes()
            guard !needsSync else { continue }
            let plan = RoomScheduleReminder.Plan(times: desired, pending: pending, now: Date())
            remove(plan.remove)
            requests = requests.filter { plan.add[$0.key] == $0.value.dueAt }
            guard !plan.add.isEmpty else { continue }

            let authorized = await Self.isAuthorized(ask: !requests.isEmpty)
            guard !needsSync else { continue }
            guard authorized else {
                for request in requests.values where request.dueAt > Date() {
                    request.onFailure("Время установлено. Чтобы получать напоминания, разреши уведомления для Margaritaville в настройках iPhone.")
                }
                requests.removeAll()
                continue
            }
            for (roomID, dueAt) in plan.add.sorted(by: { $0.value < $1.value }) {
                guard !needsSync else { break }
                guard dueAt > Date() else { requests[roomID] = nil; continue }
                let added = await Self.add(roomID: roomID, dueAt: dueAt)
                guard desired[roomID] == dueAt else {
                    remove([RoomScheduleReminder.identifier(for: roomID)])
                    continue
                }
                if !added {
                    requests[roomID]?.onFailure("Время установлено, но iPhone не подтвердил напоминание для комнаты \(roomID).")
                }
                requests[roomID] = nil
            }
        }
    }

    private func remove(_ identifiers: [String]) {
        guard !identifiers.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    nonisolated private static func pendingTimes() async -> [String: Date] {
        let pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
        var times: [String: Date] = [:]
        for item in pending where item.identifier.hasPrefix(RoomScheduleReminder.prefix) {
            let stamp = item.content.userInfo[RoomScheduleReminder.timestampKey] as? TimeInterval
            // Replace notifications created by builds that did not record dueAt.
            times[item.identifier] = stamp.map { Date(timeIntervalSince1970: $0) } ?? .distantPast
        }
        return times
    }

    nonisolated private static func isAuthorized(ask: Bool) async -> Bool {
        let center = UNUserNotificationCenter.current()
        switch await center.notificationSettings().authorizationStatus {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined where ask:
            return (try? await center.requestAuthorization(options: [.alert, .sound])) == true
        default: return false
        }
    }

    nonisolated private static func add(roomID: String, dueAt: Date) async -> Bool {
        let content = UNMutableNotificationContent()
        content.title = AppIdentity.scheduleNotificationTitle
        content.body = RoomScheduleReminder.message(roomID: roomID, dueAt: dueAt)
        content.sound = .default
        content.userInfo = [RoomScheduleReminder.timestampKey: dueAt.timeIntervalSince1970]
        let trigger = UNCalendarNotificationTrigger(
            dateMatching: RoomScheduleReminder.components(for: dueAt),
            repeats: false
        )
        let request = UNNotificationRequest(
            identifier: RoomScheduleReminder.identifier(for: roomID), content: content, trigger: trigger
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}

private struct ScheduleNotificationEnvironmentKey: EnvironmentKey {
    static let defaultValue = ScheduleNotificationClient.noop
}

extension EnvironmentValues {
    var scheduleNotifications: ScheduleNotificationClient {
        get { self[ScheduleNotificationEnvironmentKey.self] }
        set { self[ScheduleNotificationEnvironmentKey.self] = newValue }
    }
}
