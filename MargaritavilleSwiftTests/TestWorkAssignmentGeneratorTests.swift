import Foundation
import Testing
@testable import MargaritavilleSwift

@Test
func testAssignmentUsesEveryRoomAndEveryAvailableHousekeeperEvenly() throws {
    var generator = SystemRandomNumberGenerator()

    let generated = try #require(TestWorkAssignmentGenerator.makeSelection(
        territories: HotelProfile.margaritaville.catalog,
        housekeeperIDs: MargaritavilleHousekeeperCatalog.defaultHousekeepers.map(\.id),
        changedAt: Date(timeIntervalSince1970: 1_900_000_000),
        using: &generator
    ))

    let expectedRooms = Set(HotelProfile.margaritaville.catalog.flatMap(\.rooms))
    let assignedRooms = generated.selection.cartRoomSelections.values.flatMap { $0 }
    let assignmentCounts = generated.selection.cartRoomSelections.values.map(\.count)

    #expect(Set(assignedRooms) == expectedRooms)
    #expect(assignedRooms.count == expectedRooms.count)
    #expect(generated.selection.cartHousekeeperIDs.count == MargaritavilleHousekeeperCatalog.defaultHousekeepers.count)
    #expect(Set(generated.selection.cartHousekeeperIDs.values) == Set(MargaritavilleHousekeeperCatalog.defaultHousekeepers.map(\.id)))
    #expect((assignmentCounts.max() ?? 0) - (assignmentCounts.min() ?? 0) <= 1)
    #expect(!generated.selection.workdayLocked)
    #expect(generated.selection.workdayLockUpdatedAt == nil)
}

@Test
func demoAssignmentIsAnIsolatedPreviewAndRefusesLiveOrLockedShifts() throws {
    let team = [Housekeeper(id: "demo", displayName: "Demo", palette: .mint)]
    let store = WorkSessionStore(carts: [], hotelProfile: .margaritaville)
    let original = store.selection
    let preview = try #require(store.testAssignmentPreview(housekeepers: team))
    #expect(preview.carts.flatMap(\.rooms).count == store.effectiveCatalog.flatMap(\.rooms).count)
    #expect(store.carts.isEmpty)
    #expect(store.selection == original)
    #expect(store.history.isEmpty)

    store.toggleCartSelection(1)
    #expect(store.testAssignmentPreview(housekeepers: team) == nil)
    store.toggleRoomSelection(cartNumber: 1, room: "101")
    store.lockWorkday()
    let locked = store.selection
    let history = store.history
    #expect(!store.canPreviewTestAssignment)
    #expect(store.testAssignmentPreview(housekeepers: team) == nil)
    #expect(store.selection == locked)
    #expect(store.history == history)
    #expect(store.visibleRoomIDs == ["101"])

    let loading = WorkSessionStore(carts: [], hasLoadedInitialSnapshot: false, hotelProfile: .margaritaville)
    #expect(loading.testAssignmentPreview(housekeepers: team) == nil)
}
