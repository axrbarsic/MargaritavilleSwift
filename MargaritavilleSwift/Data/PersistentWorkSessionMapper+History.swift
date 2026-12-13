import Foundation
import SwiftData

extension PersistentWorkSessionMapper {
    static func history(from records: [PersistentHistoryEntry]) -> [WorkSessionHistoryEntry] {
        var seen: Set<UUID> = []
        return records
            .sorted { $0.displayOrder < $1.displayOrder }
            .compactMap { record -> WorkSessionHistoryEntry? in
                guard let entry = historyEntry(from: record), seen.insert(entry.id).inserted else { return nil }
                return entry
            }
    }

    private static func historyEntry(from record: PersistentHistoryEntry) -> WorkSessionHistoryEntry? {
        guard let kind = WorkSessionHistoryKind(rawValue: record.kindRawValue),
              let snapshot = try? JSONDecoder().decode(WorkSessionHistorySnapshot.self, from: record.snapshotData)
        else { return nil }
        return WorkSessionHistoryEntry(
            id: record.eventID,
            happenedAt: record.happenedAt,
            kind: kind,
            title: record.title,
            roomID: record.roomID,
            cartID: record.cartID,
            snapshot: snapshot
        )
    }

    static func syncHistory(
        _ history: [WorkSessionHistoryEntry],
        session: PersistentWorkSession,
        context: ModelContext
    ) throws {
        let records = session.historyEntries ?? []
        let desiredIDs = Set(history.map(\.id))
        var nextRecords: [PersistentHistoryEntry] = []
        var existing: [UUID: PersistentHistoryEntry] = [:]
        for record in records {
            // Skipping a newer or unreadable event at load time is NOT a deletion.
            // Keep it attached to the session with its original payload and metadata.
            if !desiredIDs.contains(record.eventID) {
                if historyEntry(from: record) != nil {
                    context.delete(record)
                } else {
                    nextRecords.append(record)
                }
                continue
            }
            nextRecords.append(record)
            guard WorkSessionHistoryKind(rawValue: record.kindRawValue) != nil else { continue }
            if let previous = existing[record.eventID], historyEntry(from: previous) != nil { continue }
            existing[record.eventID] = record
        }

        var written: Set<UUID> = []
        for (index, entry) in history.enumerated() where written.insert(entry.id).inserted {
            // Events are immutable once written. Re-encoding a decoded event here
            // would silently discard any fields from a newer version of the app.
            if let record = existing[entry.id], record.kindRawValue == entry.kind.rawValue {
                if record.displayOrder != index { record.displayOrder = index }
                continue
            }
            let record = PersistentHistoryEntry(
                eventID: entry.id,
                happenedAt: entry.happenedAt,
                kindRawValue: entry.kind.rawValue,
                title: entry.title,
                roomID: entry.roomID,
                cartID: entry.cartID,
                snapshotData: try JSONEncoder().encode(entry.snapshot),
                displayOrder: index
            )
            context.insert(record)
            record.session = session
            nextRecords.append(record)
        }
        session.historyEntries = nextRecords
    }
}
