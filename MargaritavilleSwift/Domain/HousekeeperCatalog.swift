import Foundation

typealias HousekeeperID = String

struct Housekeeper: Codable, Equatable, Hashable, Identifiable, Sendable {
    let id: HousekeeperID
    var displayName: String
    var palette: HousekeeperPalette
}

enum HousekeeperPalette: String, CaseIterable, Codable, Identifiable, Sendable {
    case aqua
    case amber
    case coral
    case orchid
    case sky
    case mint
    case ruby
    case violet
    case lime
    case slate

    var id: String { rawValue }
}

enum MargaritavilleHousekeeperCatalog {
    /// Версия встроенного состава из актуального PWA-архива (18 актуальных уборщиц).
    static let currentRevision = 3

    /// Актуальный состав из архива (график 30–31 окт + 28 нояб):
    /// старые id сохранены, чтобы существующие назначения тележек не потерялись.
    static let defaultHousekeepers: [Housekeeper] = [
        Housekeeper(id: "amenda", displayName: "Amenda", palette: .orchid),
        Housekeeper(id: "anazline", displayName: "Anazine", palette: .orchid),
        Housekeeper(id: "denise", displayName: "Denise", palette: .coral),
        Housekeeper(id: "fabiola", displayName: "Fabiola", palette: .coral),
        Housekeeper(id: "francia", displayName: "Francia", palette: .lime),
        Housekeeper(id: "gurline", displayName: "Gurlene", palette: .mint),
        Housekeeper(id: "katana", displayName: "Katana", palette: .mint),
        Housekeeper(id: "kerlange", displayName: "Kerlange", palette: .slate),
        Housekeeper(id: "ketty", displayName: "Kettia", palette: .aqua),
        Housekeeper(id: "luisa", displayName: "Luisa", palette: .sky),
        Housekeeper(id: "manise", displayName: "Manise", palette: .violet),
        Housekeeper(id: "marie", displayName: "Marie", palette: .ruby),
        Housekeeper(id: "miguerline", displayName: "Miguerline", palette: .amber),
        Housekeeper(id: "miolene", displayName: "Miolene", palette: .amber),
        Housekeeper(id: "nadia", displayName: "Nadia", palette: .aqua),
        Housekeeper(id: "ritza", displayName: "Ritza", palette: .sky),
        Housekeeper(id: "vida", displayName: "Vida", palette: .violet),
        Housekeeper(id: "wonderline", displayName: "Wonderline", palette: .lime)
    ]

    /// Устаревшие встроенные ID из старых сборок, подлежащие замене при миграции на ревизию 3.
    static let legacyDefaultIDs: Set<HousekeeperID> = [
        "kerlange", "anazline", "bebitha", "denise", "fabiola", "francia",
        "gurline", "ketty", "luisa", "marie", "marie-pierre", "nadia",
        "nadia-m-dc", "nidia", "omelene-pm", "ritza", "rosalie", "simone",
        "vida", "wonderline"
    ]

    static func housekeeper(id: HousekeeperID?, in housekeepers: [Housekeeper]) -> Housekeeper? {
        guard let id else { return nil }
        return housekeepers.first { $0.id == id }
    }

    static func normalizedID(_ value: HousekeeperID?) -> HousekeeperID? {
        guard let value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func normalizedHousekeepers(_ housekeepers: [Housekeeper]) -> [Housekeeper] {
        var usedIDs: Set<HousekeeperID> = []
        return housekeepers.compactMap { housekeeper in
            let name = housekeeper.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { return nil }
            let id = uniqueID(
                preferredID: normalizedID(housekeeper.id) ?? stableID(for: name),
                usedIDs: &usedIDs
            )
            return Housekeeper(id: id, displayName: name, palette: housekeeper.palette)
        }
    }

    static func canonicalHousekeepers(_ housekeepers: [Housekeeper]) -> [Housekeeper] {
        let normalized = normalizedHousekeepers(housekeepers)
        return normalized.isEmpty ? defaultHousekeepers : normalized
    }

    /// Переход со старого списка на актуальный состав из архива (ревизия 3):
    /// заменяет старые встроенные имена и удаляет устаревшие; вручную добавленные
    /// пользовательские сотрудники (не из старого встроенного списка) сохраняются в конце.
    static func migrateToCurrentRoster(from saved: [Housekeeper]) -> [Housekeeper] {
        let freshIDs = Set(defaultHousekeepers.map(\.id))
        let custom = normalizedHousekeepers(saved).filter { housekeeper in
            !legacyDefaultIDs.contains(housekeeper.id) && !freshIDs.contains(housekeeper.id)
        }
        return canonicalHousekeepers(defaultHousekeepers + custom)
    }

    static func makeHousekeeper(
        displayName: String,
        palette: HousekeeperPalette? = nil,
        existing: [Housekeeper]
    ) -> Housekeeper? {
        let name = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return nil }
        var usedIDs = Set(existing.map(\.id))
        let id = uniqueID(preferredID: stableID(for: name), usedIDs: &usedIDs)
        let resolvedPalette = palette ?? HousekeeperPalette.allCases[existing.count % HousekeeperPalette.allCases.count]
        return Housekeeper(id: id, displayName: name, palette: resolvedPalette)
    }

    private static func stableID(for displayName: String) -> HousekeeperID {
        let folded = displayName
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .lowercased()
        let scalars = folded.unicodeScalars.map { scalar -> Character in
            CharacterSet.alphanumerics.contains(scalar) ? Character(scalar) : "-"
        }
        let collapsed = String(scalars)
            .split(separator: "-")
            .joined(separator: "-")
        return collapsed.isEmpty ? "housekeeper" : collapsed
    }

    private static func uniqueID(
        preferredID: HousekeeperID,
        usedIDs: inout Set<HousekeeperID>
    ) -> HousekeeperID {
        if !usedIDs.contains(preferredID) {
            usedIDs.insert(preferredID)
            return preferredID
        }
        var suffix = 2
        while usedIDs.contains("\(preferredID)-\(suffix)") {
            suffix += 1
        }
        let id = "\(preferredID)-\(suffix)"
        usedIDs.insert(id)
        return id
    }
}
