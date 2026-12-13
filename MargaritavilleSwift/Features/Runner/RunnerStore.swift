import Foundation
import Observation

@Observable
@MainActor
final class RunnerStore {
    private(set) var snapshot = RunnerListSnapshot.empty
    private(set) var storageReadFailed = false
    private(set) var isLoading = false
    private(set) var latestWrite: StorageWriteReceipt?
    var storageWriteFailed: Bool { latestWrite?.error != nil }

    @ObservationIgnored private let storage: RunnerListStorage
    @ObservationIgnored private let queue = DispatchQueue(
        label: "\(AppIdentity.bundleIdentifier).runner-storage", qos: .userInitiated
    )
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    init(storage: RunnerListStorage = RunnerListStorage()) {
        self.storage = storage
        startLoad()
    }

    private var canModify: Bool { !isLoading && !storageReadFailed }

    private func startLoad() {
        guard !isLoading else { return }
        isLoading = true
        loadTask = Task { @MainActor [weak self, storage, queue] in
            let result: Result<RunnerListSnapshot, Error> = await withCheckedContinuation { continuation in
                queue.async {
                    continuation.resume(returning: Result { try storage.load() })
                }
            }
            guard let self else { return }
            switch result {
            case .success(let loaded):
                snapshot = loaded
                storageReadFailed = false
            case .failure:
                // Preserve the unreadable file and never infer an empty shift.
                storageReadFailed = true
            }
            isLoading = false
            loadTask = nil
        }
    }

    func waitForLoading() async {
        await loadTask?.value
    }

    func retryStorage() {
        guard !isLoading else { return }
        if storageReadFailed {
            startLoad()
        } else if storageWriteFailed {
            persist()
        }
    }

    func visibleRows(using directory: [Housekeeper], locale: Locale) -> [RunnerVisibleRow] {
        RunnerListEngine.visibleRows(from: snapshot, directory: directory, locale: locale)
    }

    @discardableResult
    func toggleDone(id: HousekeeperID) -> Bool? {
        guard canModify, let result = RunnerListEngine.togglingDone(id: id, in: snapshot) else {
            return nil
        }
        snapshot = result.snapshot
        persist()
        return result.newDone
    }

    func applyNewList(selectedIDs: Set<HousekeeperID>, directory: [Housekeeper], locale: Locale, now: Date = Date()) {
        guard canModify, !selectedIDs.isEmpty else { return }
        snapshot = RunnerListEngine.applyingNewList(
            selectedIDs: selectedIDs,
            directory: directory,
            locale: locale,
            now: now
        )
        persist()
    }

    func applyTeam(selectedIDs: Set<HousekeeperID>, directory: [Housekeeper], locale: Locale, now: Date = Date()) {
        guard canModify, !selectedIDs.isEmpty else { return }
        snapshot = RunnerListEngine.applyingTeam(
            selectedIDs: selectedIDs,
            to: snapshot,
            directory: directory,
            locale: locale,
            now: now
        )
        persist()
    }

    @discardableResult
    func reorder(from sourceIndex: Int, to destinationIndex: Int, directory: [Housekeeper], locale: Locale) -> Bool {
        guard canModify, let next = RunnerListEngine.reordering(
            from: sourceIndex,
            to: destinationIndex,
            in: snapshot,
            directory: directory,
            locale: locale
        ) else {
            return false
        }
        snapshot = next
        persist()
        return true
    }

    func sortAlphabetically(directory: [Housekeeper], locale: Locale) {
        guard canModify else { return }
        snapshot = RunnerListEngine.sortingAlphabetically(
            snapshot,
            directory: directory,
            locale: locale
        )
        persist()
    }

    private func persist() {
        guard canModify else { return }
        latestWrite = StorageWriteReceipt.enqueue(on: queue) { [storage, snapshot] in
            try storage.save(snapshot)
        }
    }
}
