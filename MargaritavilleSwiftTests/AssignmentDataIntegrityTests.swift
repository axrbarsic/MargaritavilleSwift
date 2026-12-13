import Foundation
import Testing
@testable import MargaritavilleSwift

@Test
func confirmedRoomTransferPreservesWorkAndCartOwnershipInOneEvent() throws {
    let time = Date(timeIntervalSince1970: 1_800_000_000)
    let room = RoomCell(
        id: "101", opened: false, completedTasks: [], isVIP: true, scheduledTime: time,
        dayCategory: .dueOut, timeline: RoomTimeline(selectedAt: time),
        textNote: "test", voiceTranscript: "audio",
        mediaAttachments: [MediaAttachment(id: UUID(), kind: .photo, relativePath: "test.jpg", createdAt: time)]
    )
    let store = WorkSessionStore(carts: [
        CartSection(id: 1, building: "A1", rooms: [room], note: "source"),
        CartSection(id: 2, building: "B1", rooms: [], note: "destination")
    ], hotelProfile: .margaritaville)
    store.setCartHousekeeper(cartNumber: 1, housekeeperID: "source")
    store.setCartHousekeeper(cartNumber: 2, housekeeperID: "destination")
    #expect(store.toggleRoomSelection(cartNumber: 2, room: room.id) == .blocked)
    store.lockWorkday()
    #expect(store.transferRoom(room.id, from: 1, to: 2) == .ignored)
    store.unlockWorkdayForEditing()
    let count = store.history.count
    #expect(store.transferRoom(room.id, from: 1, to: 99) == .ignored)
    #expect(store.transferRoom(room.id, from: 1, to: 2) == .changed)
    #expect(store.transferRoom(room.id, from: 1, to: 2) != .changed)
    #expect(store.history.count == count + 1)
    #expect(store.visibleRoomIDs == [room.id])
    #expect(store.cart(id: 1)?.rooms.isEmpty == true)
    #expect(store.cart(id: 2)?.rooms == [room])
    #expect(store.cart(id: 1)?.note == "source")
    #expect(store.cart(id: 2)?.note == "destination")
    #expect(store.housekeeperID(forCart: 1) == "source")
    #expect(store.housekeeperID(forCart: 2) == "destination")
    #expect(store.selection.roomOwnerCart(room.id) == 2)
    let removed = try #require(store.selection.roomSelectionUpdatedAt[1]?[room.id])
    #expect(store.selection.roomSelectionUpdatedAt[2]?[room.id] == removed)
}

@Test
func unassignedCartCannotCreateAnInvisibleRoomOrStartWorkday() {
    let store = WorkSessionStore(carts: [], hotelProfile: .margaritaville)
    #expect(store.toggleRoomSelection(cartNumber: 1, room: "101") == .ignored)
    #expect(store.lockWorkday() == .ignored)
    #expect(!store.selection.hasSelectedRooms)
    #expect(store.history.isEmpty)
}

@Test
func editingOtherItemsAndTogglingCustomConsumablesPreserveTheirQuantities() throws {
    let store = WorkSessionStore(carts: [CartSection(id: 1, building: "A1", rooms: [])],
                                 hotelProfile: .margaritaville)
    store.updateCartConsumableQuantity(itemID: "kit", title: "Kit", quantity: 3, cartId: 1)
    store.updateCartConsumableQuantity(itemID: "extra", title: "Extra", quantity: 4, cartId: 1)
    store.updateCartConsumableQuantity(itemID: "bath_towel", quantity: 2, cartId: 1)
    store.addCartConsumable(title: "Third", quantity: 1, cartId: 1)
    func item(_ id: String) -> CartConsumableItem? {
        store.cart(id: 1)?.consumables?.first(where: { $0.id == id })
    }
    let extra = try #require(item("extra"))
    #expect(item("kit")?.quantity == 3)
    store.toggleCartConsumableCompletion(itemID: "kit", title: "New title", cartId: 1)
    #expect(item("kit")?.quantity == 3)
    #expect(item("kit")?.isCompleted == true)
    #expect(store.history.first?.title.hasSuffix("New title выполнено") == true)
    store.toggleCartConsumableCompletion(itemID: "kit", cartId: 1)
    #expect(item("kit")?.isCompleted == false)
    #expect(item("kit")?.quantity == 3)
    #expect(store.history.first?.title.hasSuffix("New title снова в работе") == true)
    store.toggleCartConsumableCompletion(itemID: "kit", cartId: 1)
    store.updateCartConsumableQuantity(itemID: "kit", quantity: 0, cartId: 1)
    #expect(item("kit")?.completedAt == nil)
    #expect(item("extra") == extra)
    #expect(item("bath_towel")?.quantity == 2)
    #expect(store.cart(id: 1)?.consumables?.count == 4)
}

@Test
func catalogRejectsMalformedNewIDsWithoutTrappingOrStrandingOldAliases() {
    let legacy = RoomCatalogOverride(roomID: "0101", territoryID: "A1", isRemoved: false, updatedAt: .distantPast)
    let store = WorkSessionStore(carts: [], catalogOverrides: [legacy], hotelProfile: .margaritaville)
    #expect(store.removeCatalogRoom("0101") == .changed)
    for invalid in ["0101", "1011", "10", "1-01", "101AB", String(repeating: "9", count: 200)] {
        #expect(store.addCatalogRoom(invalid) == .invalidRoom)
    }
    let overflow = String(repeating: "9", count: 100)
    #expect(RoomCatalog.inferredTerritory(for: overflow, in: .margaritaville) == nil)
    #expect(store.addCatalogRoom(" 101a ") == .changed)
    #expect(store.addCatalogRoom("101A") == .duplicate)
}

@Test
func addedRoomUsesItsOwnTerritoryInMixedCartLabelsAndSummary() {
    let store = WorkSessionStore(carts: [], hotelProfile: .margaritaville)
    #expect(store.addCatalogRoom("350") == .changed)
    store.toggleCartSelection(1)
    store.toggleRoomSelection(cartNumber: 1, room: "350")
    store.toggleRoomSelection(cartNumber: 1, room: "101")
    #expect(store.cart(id: 1)?.building == "A1/B3")
    let sections = MargaritavilleSummaryRoomGrouping.housekeeperSections(
        carts: store.carts, selection: store.selection, hotelProfile: store.effectiveHotelProfile, statusFilter: nil
    )
    #expect(sections.first?.locationLabel == "A1 B3")
    #expect(sections.first?.rooms.map(\.id) == ["101", "350"])
}
