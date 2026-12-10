import Foundation
import Observation

@Observable
@MainActor
final class RunnerStore {
    private(set) var snapshot: RunnerListSnapshot
    private(set) var storageWriteFailed = false
    @ObservationIgnored private let storage: RunnerListStorage

    init(storage: RunnerListStorage = RunnerListStorage()) {
        self.storage = storage
        self.snapshot = storage.load()
    }

    func visibleRows(using directory: [Housekeeper], locale: Locale) -> [RunnerVisibleRow] {
        RunnerListEngine.visibleRows(from: snapshot, directory: directory, locale: locale)
    }

    @discardableResult
    func toggleDone(id: HousekeeperID) -> Bool? {
        guard let result = RunnerListEngine.togglingDone(id: id, in: snapshot) else {
            return nil
        }
        snapshot = result.snapshot
        persist()
        return result.newDone
    }

    func applyNewList(selectedIDs: Set<HousekeeperID>, directory: [Housekeeper], locale: Locale, now: Date = Date()) {
        guard !selectedIDs.isEmpty else { return }
        snapshot = RunnerListEngine.applyingNewList(
            selectedIDs: selectedIDs,
            directory: directory,
            locale: locale,
            now: now
        )
        persist()
    }

    func applyTeam(selectedIDs: Set<HousekeeperID>, directory: [Housekeeper], locale: Locale, now: Date = Date()) {
        guard !selectedIDs.isEmpty else { return }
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
        guard let next = RunnerListEngine.reordering(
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
        snapshot = RunnerListEngine.sortingAlphabetically(
            snapshot,
            directory: directory,
            locale: locale
        )
        persist()
    }

    private func persist() {
        storageWriteFailed = !storage.save(snapshot)
    }
}
