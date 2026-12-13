import CloudKit
import SwiftUI
import UIKit

@main
struct MargaritavilleSwiftApp: App {
    @Environment(\.scenePhase) private var scenePhase
#if DEBUG
    private let debugKeepAwake = DebugKeepAwakeController()
#endif
    @State private var workSession: WorkSessionStore
    @State private var runnerStore: RunnerStore
    @State private var appSettings: AppSettingsStore
    @State private var activeHotel: HotelProfile
    @State private var workSessionRepository: SwiftDataWorkSessionRepository
    @State private var aiVisualPresetStore: AIVisualPresetStore
    @State private var performanceTelemetry: PerformanceTelemetryStore
    @State private var appleSyncStatus: AppleSyncStatus
    @State private var didRequestWorkSessionLoad = false
    @State private var didRequestAppleSyncStatus = false
    private let interactionFeedback = InteractionFeedbackService()
    private let runnerFeedback = RunnerFeedbackEngine()
    private let scheduleNotifications = LocalScheduleNotificationService()
    private let saveLease = BackgroundSaveLease()

    init() {
        CameraEffectMigration.migrate()
        let settings = AppSettingsStore.load()
        let bootProfile = HotelProfile.margaritaville
        settings.selectedHotelID = bootProfile.id
        let repository = SwiftDataWorkSessionRepository(
            hotelID: bootProfile.id,
            syncMode: AppleSyncConfiguration.defaultSyncMode
        )
        _workSessionRepository = State(initialValue: repository)
        _workSession = State(initialValue: WorkSessionStore.bootstrapping(
            hotelProfile: bootProfile,
            repository: repository
        ))
        _runnerStore = State(initialValue: RunnerStore())
        _appSettings = State(initialValue: settings)
        _activeHotel = State(initialValue: bootProfile)
        _aiVisualPresetStore = State(initialValue: Self.makeAIVisualPresetStore())
        _performanceTelemetry = State(initialValue: PerformanceTelemetryStore())
        _appleSyncStatus = State(initialValue: .repository(repository))
    }

    @MainActor
    private static func makeAIVisualPresetStore() -> AIVisualPresetStore {
        if !AppleSyncConfiguration.canUsePrivateCloudKitAtRuntime() {
            return (try? AIVisualPresetStore(
                localFallbackReason: "У текущей сборки нет iCloud/CloudKit entitlement. Используй ручной backup в Файлы/iCloud Drive."
            )) ?? Self.makeInMemoryAIVisualPresetStore()
        }
        do {
            return try AIVisualPresetStore()
        } catch {
            return (try? AIVisualPresetStore(localFallbackReason: error.localizedDescription))
                ?? Self.makeInMemoryAIVisualPresetStore()
        }
    }

    @MainActor
    private static func makeInMemoryAIVisualPresetStore() -> AIVisualPresetStore {
        do {
            return try AIVisualPresetStore(inMemory: true)
        } catch {
            return AIVisualPresetStore.emptyMemoryOnly(lastError: error.localizedDescription)
        }
    }

    var body: some Scene {
        WindowGroup {
            AppRootView(
                workSession: workSession,
                runnerStore: runnerStore,
                appSettings: appSettings,
                aiVisualPresetStore: aiVisualPresetStore,
                performanceTelemetry: performanceTelemetry,
                interactionFeedbackService: interactionFeedback,
                runnerFeedback: runnerFeedback,
                activeHotel: activeHotel,
                onSelectHotel: selectHotel,
                onRetryWorkSessionLoad: { selectHotel(activeHotel) }
            )
                .environment(\.appleSyncStatus, appleSyncStatus)
                .roomScheduleNotifications(for: workSession)
                .environment(\.scheduleNotifications, .live(scheduleNotifications))
                .safeAreaInset(edge: .top, spacing: 0) {
                    WorkSessionSaveWarning(workSession: workSession)
                }
                .onAppear {
#if DEBUG
                    debugKeepAwake.update(
                        isAppActive: scenePhase == .active,
                        reason: "appear"
                    )
#endif
                    performanceTelemetry.start()
                }
                .task {
                    await loadWorkSessionIfNeeded()
                    await refreshAppleSyncStatusIfNeeded()
                }
                .onReceive(NotificationCenter.default.publisher(for: .CKAccountChanged)) { _ in
                    Task {
                        await refreshAppleSyncStatusIfNeeded(force: true)
                    }
                }
                .onChange(of: scenePhase) { _, phase in
#if DEBUG
                    debugKeepAwake.update(
                        isAppActive: phase == .active,
                        reason: "scenePhase:\(phase)"
                    )
#endif
                    if phase == .active {
                        saveLease.end()
                    } else {
                        workSession.flushPendingPersistence()
                        saveLease.protect([workSession.latestWrite, runnerStore.latestWrite])
                    }
                }
#if DEBUG
                .onReceive(
                    NotificationCenter.default.publisher(
                        for: UIApplication.willTerminateNotification
                    )
                ) { _ in
                    debugKeepAwake.reset(reason: "willTerminate")
                }
#endif
        }
    }

    @MainActor
    private func selectHotel(_ hotelProfile: HotelProfile) {
        // The single-hotel app only recreates a failed bootstrap. Never replace
        // a healthy store with a new writer while older writes may be in flight.
        guard hotelProfile.id == HotelProfile.margaritaville.id,
              workSession.loadFailure != nil else { return }
        let repository = SwiftDataWorkSessionRepository(
            hotelID: hotelProfile.id,
            syncMode: AppleSyncConfiguration.defaultSyncMode
        )
        workSessionRepository = repository
        workSession = WorkSessionStore.bootstrapping(
            hotelProfile: hotelProfile,
            repository: repository
        )
        appSettings.selectedHotelID = hotelProfile.id
        activeHotel = hotelProfile
        appleSyncStatus = .repository(repository)
        didRequestWorkSessionLoad = false
        didRequestAppleSyncStatus = false
        Task {
            await loadWorkSessionIfNeeded()
            await refreshAppleSyncStatusIfNeeded(force: true)
        }
    }

    @MainActor
    private func loadWorkSessionIfNeeded() async {
        guard !didRequestWorkSessionLoad else { return }
        didRequestWorkSessionLoad = true
        let repository = workSessionRepository
        let result = await WorkSessionStore.loadSnapshot(repository: repository)
        guard repository === workSessionRepository else { return }
        switch result {
        case .success(let snapshot):
            if let snapshot {
                workSession.apply(snapshot: snapshot)
            } else {
                workSession.finishInitialLoadWithoutSnapshot()
            }
        case .failure(let failure):
            workSession.recordLoadFailure(failure)
        }
    }

    @MainActor
    private func refreshAppleSyncStatusIfNeeded(force: Bool = false) async {
        guard force || !didRequestAppleSyncStatus else { return }
        didRequestAppleSyncStatus = true
        var status = AppleSyncStatus.repository(workSessionRepository)
        if case .privateCloudKit(let containerIdentifier) = workSessionRepository.syncMode {
            status.accountStatus = await AppleCloudAccountProbe.status(containerIdentifier: containerIdentifier)
        }
        appleSyncStatus = status
    }
}

private struct WorkSessionSaveWarning: View {
    let workSession: WorkSessionStore

    var body: some View {
        if workSession.latestWrite?.error != nil {
            VStack(alignment: .leading, spacing: 6) {
                Text("Смена не сохранена на устройстве")
                    .font(.headline)
                Text("Не закрывай приложение. Проверь свободное место и повтори сохранение.")
                    .font(.subheadline)
                Button("Повторить сохранение") {
                    workSession.retryPersistenceIfNeeded()
                }
                .buttonStyle(.borderedProminent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(.regularMaterial)
        }
    }
}

/// One bounded iOS background assertion for both stores. Never block the main
/// queue or cancel a real disk write just because the OS withdraws extra time.
@MainActor
private final class BackgroundSaveLease {
    private var identifier: UIBackgroundTaskIdentifier = .invalid
    private var timeout: Task<Void, Never>?
    private var pending = Set<ObjectIdentifier>()
    private var generation = 0

    func protect(_ writes: [StorageWriteReceipt?]) {
        let outstanding = writes.compactMap { $0 }.filter { $0.isPending }
        guard !outstanding.isEmpty else { return }
        if identifier == .invalid {
            generation += 1
            let token = generation
            identifier = UIApplication.shared.beginBackgroundTask(withName: "Save local shift") { [weak self] in
                guard let self, self.generation == token else { return }
                self.end()
            }
            guard identifier != .invalid else { return }
            timeout = Task { @MainActor [weak self] in
                do { try await Task.sleep(for: .seconds(12)) } catch { return }
                guard let self, self.generation == token else { return }
                self.end()
            }
        }
        let token = generation
        for receipt in outstanding {
            let key = ObjectIdentifier(receipt)
            guard pending.insert(key).inserted else { continue }
            receipt.whenFinished { [weak self] _ in
                guard let self, self.generation == token else { return }
                self.pending.remove(key)
                if self.pending.isEmpty { self.end() }
            }
        }
    }

    func end() {
        guard identifier != .invalid else { return }
        let completed = identifier
        identifier = .invalid
        timeout?.cancel()
        timeout = nil
        pending.removeAll()
        UIApplication.shared.endBackgroundTask(completed)
    }
}
