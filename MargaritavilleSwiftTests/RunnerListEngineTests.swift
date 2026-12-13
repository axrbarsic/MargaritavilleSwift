import Foundation
import Testing
@testable import MargaritavilleSwift

@Test
func runnerNewListSortsAlphabeticallyAndStartsYellow() {
    let directory = [
        Housekeeper(id: "ritza", displayName: "Ritza", palette: .sky),
        Housekeeper(id: "denise", displayName: "Denise", palette: .coral),
        Housekeeper(id: "eloise", displayName: "Éloïse", palette: .mint),
        Housekeeper(id: "amenda", displayName: "Amenda", palette: .orchid)
    ]
    let now = Date(timeIntervalSince1970: 1_793_926_380)
    let list = RunnerListEngine.applyingNewList(
        selectedIDs: ["ritza", "eloise", "denise", "amenda"],
        directory: directory,
        locale: Locale(identifier: "ru"),
        now: now
    )

    let rows = RunnerListEngine.visibleRows(from: list, directory: directory, locale: Locale(identifier: "ru"))
    #expect(rows.map(\.housekeeper.displayName) == ["Amenda", "Denise", "Éloïse", "Ritza"])
    #expect(rows.allSatisfy { !$0.entry.done })
    #expect(!list.manualOrder)
    #expect(list.createdAt == now)
}

@Test
func runnerToggleReorderAndSortAlphabeticallyKeepReadiness() throws {
    let directory = [
        Housekeeper(id: "amenda", displayName: "Amenda", palette: .orchid),
        Housekeeper(id: "denise", displayName: "Denise", palette: .coral),
        Housekeeper(id: "ritza", displayName: "Ritza", palette: .sky)
    ]
    var list = RunnerListEngine.applyingNewList(
        selectedIDs: ["amenda", "denise", "ritza"],
        directory: directory
    )

    let toggled = try #require(RunnerListEngine.togglingDone(id: "denise", in: list))
    #expect(toggled.newDone)
    list = toggled.snapshot

    let reordered = try #require(
        RunnerListEngine.reordering(from: 2, to: 0, in: list, directory: directory)
    )
    #expect(reordered.manualOrder)
    let manualRows = RunnerListEngine.visibleRows(from: reordered, directory: directory)
    #expect(manualRows.map(\.id) == ["ritza", "amenda", "denise"])
    #expect(manualRows.map(\.entry.done) == [false, false, true])

    let sorted = RunnerListEngine.sortingAlphabetically(reordered, directory: directory)
    #expect(!sorted.manualOrder)
    let sortedRows = RunnerListEngine.visibleRows(from: sorted, directory: directory)
    #expect(sortedRows.map(\.id) == ["amenda", "denise", "ritza"])
    #expect(sortedRows.map(\.entry.done) == [false, true, false])
}

@Test
func runnerTeamEditPreservesOrderReadinessAndCreatedAtWhileNewStartsYellow() throws {
    let directory = [
        Housekeeper(id: "amenda", displayName: "Amenda", palette: .orchid),
        Housekeeper(id: "denise", displayName: "Denise", palette: .coral),
        Housekeeper(id: "luisa", displayName: "Luisa", palette: .violet),
        Housekeeper(id: "ritza", displayName: "Ritza", palette: .sky)
    ]
    let createdAt = Date(timeIntervalSince1970: 1_793_926_380)
    var list = RunnerListSnapshot(
        entries: [
            RunnerEntry(id: "denise", done: true),
            RunnerEntry(id: "ritza", done: false),
            RunnerEntry(id: "amenda", done: false)
        ],
        manualOrder: true,
        createdAt: createdAt
    )

    list = RunnerListEngine.applyingTeam(
        selectedIDs: ["denise", "ritza", "luisa"],
        to: list,
        directory: directory,
        now: Date(timeIntervalSince1970: 1_794_000_000)
    )
    let rows = RunnerListEngine.visibleRows(from: list, directory: directory)
    #expect(rows.map(\.id) == ["denise", "ritza", "luisa"])
    #expect(rows.map(\.entry.done) == [true, false, false])
    #expect(list.createdAt == createdAt)
    #expect(list.manualOrder)

    // Removed then re-added starts yellow at the end.
    list = RunnerListEngine.applyingTeam(selectedIDs: ["ritza", "luisa"], to: list, directory: directory)
    list = RunnerListEngine.applyingTeam(selectedIDs: ["ritza", "luisa", "denise"], to: list, directory: directory)
    let readdedRows = RunnerListEngine.visibleRows(from: list, directory: directory)
    #expect(readdedRows.map(\.id) == ["ritza", "luisa", "denise"])
    #expect(readdedRows.map(\.entry.done) == [false, false, false])
}

@Test
func runnerSanitizeDeduplicatesAndHidesDeletedDirectoryEntries() {
    let directory = [
        Housekeeper(id: "denise", displayName: "Denise", palette: .coral),
        Housekeeper(id: "marie", displayName: "Marie", palette: .lime)
    ]
    let raw = RunnerListSnapshot(
        entries: [
            RunnerEntry(id: "denise", done: true),
            RunnerEntry(id: "ghost", done: true),
            RunnerEntry(id: "denise", done: false),
            RunnerEntry(id: "marie", done: false)
        ],
        manualOrder: true,
        createdAt: Date(timeIntervalSince1970: 1_793_926_380)
    )
    let sanitized = RunnerListEngine.sanitize(raw)
    let visible = RunnerListEngine.visibleRows(from: sanitized, directory: directory)
    #expect(visible.map(\.id) == ["denise", "marie"])
    #expect(visible.map(\.entry.done) == [true, false])
}

@MainActor
@Test
func runnerStorageRoundTripsAndHandlesCorruptJSON() async throws {
    let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("RunnerStorage-\(UUID().uuidString)")
    let fileURL = tempDir.appendingPathComponent("runner-list.json")
    defer { try? FileManager.default.removeItem(at: tempDir) }

    let storage = RunnerListStorage(fileURL: fileURL)
    #expect(try storage.load() == .empty)

    let snapshot = RunnerListSnapshot(
        entries: [RunnerEntry(id: "denise", done: true), RunnerEntry(id: "marie", done: false)],
        manualOrder: true,
        createdAt: Date(timeIntervalSince1970: 1_793_926_380)
    )
    try storage.save(snapshot)
    #expect(try storage.load() == snapshot)

    try "{broken json".write(to: fileURL, atomically: true, encoding: .utf8)
    #expect(throws: DecodingError.self) { try storage.load() }

    let store = RunnerStore(storage: storage)
    let directory = MargaritavilleHousekeeperCatalog.defaultHousekeepers
    let locale = Locale(identifier: "en_US")
    let original = try Data(contentsOf: fileURL)
    store.applyNewList(selectedIDs: ["denise"], directory: directory, locale: locale)
    await store.waitForLoading()
    #expect(store.storageReadFailed)
    #expect(!store.isLoading)
    store.applyNewList(selectedIDs: ["denise"], directory: directory, locale: locale)
    store.applyTeam(selectedIDs: ["marie"], directory: directory, locale: locale)
    store.sortAlphabetically(directory: directory, locale: locale)
    #expect(store.toggleDone(id: "denise") == nil)
    #expect(!store.reorder(from: 0, to: 1, directory: directory, locale: locale))
    #expect(store.latestWrite == nil)
    #expect(try Data(contentsOf: fileURL) == original)

    // Simulate the original becoming readable again (protected data or repair).
    try storage.save(snapshot)
    store.retryStorage()
    await store.waitForLoading()
    #expect(!store.storageReadFailed)
    #expect(store.snapshot == snapshot)
    #expect(store.toggleDone(id: "denise") == false)
    #expect(store.toggleDone(id: "marie") == true)
    let receipt = try #require(store.latestWrite)
    try await receipt.wait()
    #expect(try storage.load() == store.snapshot)

    // A path temporarily occupied by a directory must not lose the in-memory edit.
    let backup = tempDir.appendingPathComponent("previous-list.json")
    try FileManager.default.moveItem(at: fileURL, to: backup)
    try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: false)
    #expect(store.toggleDone(id: "denise") == true)
    let failed = try #require(store.latestWrite)
    do {
        try await failed.wait()
        Issue.record("Writing over a directory should fail")
    } catch {
        #expect(store.storageWriteFailed)
    }
    try FileManager.default.removeItem(at: fileURL)
    try FileManager.default.moveItem(at: backup, to: fileURL)
    store.retryStorage()
    let retry = try #require(store.latestWrite)
    try await retry.wait()
    #expect(!store.storageWriteFailed)
    #expect(try storage.load() == store.snapshot)
}

@Test
func runnerSettingsPersistAndDirectoryRevisionMigrationReplacesLegacyRoster() throws {
    let suiteName = "RunnerSettingsTests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suiteName)!
    defer { defaults.removePersistentDomain(forName: suiteName) }

    let legacyHousekeepers = [
        Housekeeper(id: "anazline", displayName: "Ana", palette: .aqua),
        Housekeeper(id: "ketty", displayName: "Ketty", palette: .ruby),
        Housekeeper(id: "omelene-pm", displayName: "Omelene PM", palette: .orchid),
        Housekeeper(id: "bebitha", displayName: "Bebita", palette: .amber),
        Housekeeper(id: "custom-staff", displayName: "Sofia", palette: .mint)
    ]
    let encoded = try JSONEncoder().encode(legacyHousekeepers)
    defaults.set(encoded, forKey: AppSettingsStore.Keys.housekeepers)
    defaults.set(2, forKey: AppSettingsStore.Keys.housekeeperCatalogRevision)

    let migrated = AppSettingsStore.load(userDefaults: defaults)
    #expect(migrated.housekeepers.contains { $0.id == "anazline" && $0.displayName == "Anazine" })
    #expect(migrated.housekeepers.contains { $0.id == "ketty" && $0.displayName == "Kettia" })
    #expect(migrated.housekeepers.contains { $0.id == "amenda" && $0.displayName == "Amenda" })
    #expect(migrated.housekeepers.contains { $0.id == "miguerline" && $0.displayName == "Miguerline" })
    #expect(migrated.housekeepers.contains { $0.id == "miolene" && $0.displayName == "Miolene" })
    #expect(migrated.housekeepers.contains { $0.id == "katana" && $0.displayName == "Katana" })
    #expect(migrated.housekeepers.contains { $0.id == "manise" && $0.displayName == "Manise" })
    #expect(migrated.housekeepers.contains { $0.id == "custom-staff" && $0.displayName == "Sofia" })
    #expect(!migrated.housekeepers.contains { $0.id == "omelene-pm" })
    #expect(!migrated.housekeepers.contains { $0.id == "bebitha" })

    migrated.workMode = .runner
    migrated.runnerLanguage = .es
    migrated.runnerSoundEnabled = false
    migrated.runnerHapticsEnabled = false
    migrated.runnerDepthEnabled = true
    migrated.runnerHDREnabled = false

    let reloaded = AppSettingsStore.load(userDefaults: defaults)
    #expect(reloaded.workMode == .runner)
    #expect(reloaded.runnerLanguage == .es)
    #expect(!reloaded.runnerSoundEnabled)
    #expect(!reloaded.runnerHapticsEnabled)
    #expect(reloaded.runnerDepthEnabled)
    #expect(!reloaded.runnerHDREnabled)
}

@Test
func runnerHDRPulseEnvelopeSupportsDelayedWavesAndSmoothCooling() {
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let event = RunnerHDRPulseEvent(
        generation: 1,
        kind: .statusToggle,
        isGreen: true,
        startedAt: start.addingTimeInterval(0.1)
    )

    #expect(event.heat(at: start) == 0)
    #expect(event.isActive(at: start))
    #expect(event.heat(at: start.addingTimeInterval(0.32)) == 1)
    let midCooling = event.heat(at: start.addingTimeInterval(1.1))
    #expect(midCooling > 0.1 && midCooling < 0.9)
    #expect(event.heat(at: start.addingTimeInterval(3.0)) == 0)
    #expect(!event.isActive(at: start.addingTimeInterval(3.0)))
}

@Test
func runnerLocalizationFormatsDateAcrossAllSixLanguages() {
    let sampleDate = Date(timeIntervalSince1970: 1_793_926_380)
    for language in RunnerLanguage.allCases {
        let strings = RunnerStrings(language: language)
        #expect(strings.formatDate(sampleDate).count > 2)
        #expect(!strings.newList.isEmpty)
        #expect(!strings.emptyTitle.isEmpty)
    }
}
