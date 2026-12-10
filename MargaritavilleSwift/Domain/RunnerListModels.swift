import Foundation

struct RunnerEntry: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: HousekeeperID
    var done: Bool

    init(id: HousekeeperID, done: Bool = false) {
        self.id = id
        self.done = done
    }
}

struct RunnerListSnapshot: Codable, Equatable, Sendable {
    var entries: [RunnerEntry]
    var manualOrder: Bool
    var createdAt: Date?

    init(
        entries: [RunnerEntry] = [],
        manualOrder: Bool = false,
        createdAt: Date? = nil
    ) {
        self.entries = entries
        self.manualOrder = manualOrder
        self.createdAt = createdAt
    }

    static let empty = RunnerListSnapshot()
}

struct RunnerVisibleRow: Equatable, Identifiable, Sendable {
    let entry: RunnerEntry
    let housekeeper: Housekeeper
    let index: Int

    var id: HousekeeperID { entry.id }
}

enum RunnerListEngine {
    static func sanitize(_ snapshot: RunnerListSnapshot) -> RunnerListSnapshot {
        var seen: Set<HousekeeperID> = []
        let entries = snapshot.entries.compactMap { entry -> RunnerEntry? in
            guard let normalizedID = MargaritavilleHousekeeperCatalog.normalizedID(entry.id),
                  seen.insert(normalizedID).inserted
            else {
                return nil
            }
            return RunnerEntry(id: normalizedID, done: entry.done)
        }
        let validDate: Date? = if let createdAt = snapshot.createdAt,
                                  createdAt.timeIntervalSince1970.isFinite,
                                  createdAt.timeIntervalSince1970 > 0 {
            createdAt
        } else {
            nil
        }
        return RunnerListSnapshot(
            entries: entries,
            manualOrder: snapshot.manualOrder,
            createdAt: validDate
        )
    }

    static func sortedDirectory(
        _ directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru")
    ) -> [Housekeeper] {
        directory.sorted { lhs, rhs in
            compareHousekeepers(lhs, rhs, locale: locale)
        }
    }

    static func visibleRows(
        from snapshot: RunnerListSnapshot,
        directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru")
    ) -> [RunnerVisibleRow] {
        let map = Dictionary(uniqueKeysWithValues: directory.map { ($0.id, $0) })
        var matched: [(entry: RunnerEntry, housekeeper: Housekeeper)] = snapshot.entries.compactMap { entry in
            guard let housekeeper = map[entry.id] else { return nil }
            return (entry, housekeeper)
        }
        if !snapshot.manualOrder {
            matched.sort { lhs, rhs in
                compareHousekeepers(lhs.housekeeper, rhs.housekeeper, locale: locale)
            }
        }
        return matched.enumerated().map { index, item in
            RunnerVisibleRow(entry: item.entry, housekeeper: item.housekeeper, index: index)
        }
    }

    static func togglingDone(
        id: HousekeeperID,
        in snapshot: RunnerListSnapshot
    ) -> (snapshot: RunnerListSnapshot, newDone: Bool)? {
        guard let index = snapshot.entries.firstIndex(where: { $0.id == id }) else {
            return nil
        }
        var next = snapshot
        next.entries[index].done.toggle()
        return (next, next.entries[index].done)
    }

    static func applyingNewList(
        selectedIDs: Set<HousekeeperID>,
        directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru"),
        now: Date = Date()
    ) -> RunnerListSnapshot {
        let map = Dictionary(uniqueKeysWithValues: directory.map { ($0.id, $0) })
        let ordered = selectedIDs
            .compactMap { map[$0] }
            .sorted { compareHousekeepers($0, $1, locale: locale) }
            .map { RunnerEntry(id: $0.id, done: false) }
        return RunnerListSnapshot(
            entries: ordered,
            manualOrder: false,
            createdAt: now
        )
    }

    static func applyingTeam(
        selectedIDs: Set<HousekeeperID>,
        to snapshot: RunnerListSnapshot,
        directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru"),
        now: Date = Date()
    ) -> RunnerListSnapshot {
        let map = Dictionary(uniqueKeysWithValues: directory.map { ($0.id, $0) })
        let kept = snapshot.entries.filter { selectedIDs.contains($0.id) && map[$0.id] != nil }
        let present = Set(kept.map(\.id))
        let added = selectedIDs
            .filter { !present.contains($0) }
            .compactMap { map[$0] }
            .sorted { compareHousekeepers($0, $1, locale: locale) }
            .map { RunnerEntry(id: $0.id, done: false) }

        return RunnerListSnapshot(
            entries: kept + added,
            manualOrder: snapshot.manualOrder,
            createdAt: snapshot.createdAt ?? now
        )
    }

    static func reordering(
        from sourceIndex: Int,
        to destinationIndex: Int,
        in snapshot: RunnerListSnapshot,
        directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru")
    ) -> RunnerListSnapshot? {
        var visible = visibleRows(from: snapshot, directory: directory, locale: locale).map(\.entry)
        guard sourceIndex != destinationIndex,
              visible.indices.contains(sourceIndex),
              visible.indices.contains(destinationIndex)
        else {
            return nil
        }
        let moved = visible.remove(at: sourceIndex)
        visible.insert(moved, at: destinationIndex)
        let shownIDs = Set(visible.map(\.id))
        let hiddenEntries = snapshot.entries.filter { !shownIDs.contains($0.id) }
        return RunnerListSnapshot(
            entries: visible + hiddenEntries,
            manualOrder: true,
            createdAt: snapshot.createdAt
        )
    }

    static func sortingAlphabetically(
        _ snapshot: RunnerListSnapshot,
        directory: [Housekeeper],
        locale: Locale = Locale(identifier: "ru")
    ) -> RunnerListSnapshot {
        let map = Dictionary(uniqueKeysWithValues: directory.map { ($0.id, $0) })
        var visible = visibleRows(from: snapshot, directory: directory, locale: locale).map(\.entry)
        visible.sort { lhs, rhs in
            guard let leftHK = map[lhs.id], let rightHK = map[rhs.id] else {
                return lhs.id < rhs.id
            }
            return compareHousekeepers(leftHK, rightHK, locale: locale)
        }
        let shownIDs = Set(visible.map(\.id))
        let hiddenEntries = snapshot.entries.filter { !shownIDs.contains($0.id) }
        return RunnerListSnapshot(
            entries: visible + hiddenEntries,
            manualOrder: false,
            createdAt: snapshot.createdAt
        )
    }

    static func compareHousekeepers(
        _ lhs: Housekeeper,
        _ rhs: Housekeeper,
        locale: Locale
    ) -> Bool {
        let leftFolded = lhs.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let rightFolded = rhs.displayName
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: locale)
        let comparison = leftFolded.compare(
            rightFolded,
            options: [.numeric, .caseInsensitive, .diacriticInsensitive],
            locale: locale
        )
        if comparison != .orderedSame {
            return comparison == .orderedAscending
        }
        return lhs.id < rhs.id
    }
}
