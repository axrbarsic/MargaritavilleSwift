import Foundation
import SwiftData
import Testing
@testable import MargaritavilleSwift

private func privacyClip(_ transcript: String? = nil) -> MediaAttachment {
    let id = UUID()
    return MediaAttachment(
        id: id, kind: .audio, relativePath: "Media/\(id.uuidString).m4a",
        createdAt: Date(), transcript: transcript
    )
}

@Test
func historyPreviewDoesNotDuplicateNotesOrAttachments() throws {
    let store = WorkSessionStore.preview()
    let clip = privacyClip("Private transcript")
    store.updateTextNote("Private note", roomId: "303")
    store.updateCartNote("Private cart", cartId: 7)
    store.addRoomMedia(clip, roomId: "303")
    store.addCartMedia(privacyClip("Audio"), cartId: 7)
    store.appendHistory(kind: .workdayLocked, title: "Закрыто")

    let rendered = try #require(store.history.first?.snapshot.carts.first { $0.id == 7 })
    let room = try #require(rendered.rooms.first { $0.id == "303" })
    #expect(room.opened == true)
    #expect(room.completedTasks == Set(RoomTask.allCases))
    #expect(rendered.note == nil && rendered.mediaAttachments == nil)
    #expect(room.textNote == nil && room.voiceTranscript == nil && room.mediaAttachments == nil)
    for entry in store.history {
        let data = try JSONEncoder().encode(entry.snapshot)
        let json = String(decoding: data, as: UTF8.self)
        #expect(!json.contains("Private"))
        #expect(!json.contains(clip.id.uuidString))
    }
    #expect(store.room(id: "303")?.mediaAttachments == [clip])
    #expect(store.room(id: "303")?.textNote == "Private note")
    #expect(store.cart(id: 7)?.note == "Private cart")
}

@Test
func delayedVoiceResultsStayOrderedAndDoNotReviveDeletedClips() {
    let store = WorkSessionStore.preview()
    let first = privacyClip()
    let second = privacyClip()
    store.addRoomMedia(first, roomId: "303")
    store.addRoomMedia(second, roomId: "303")
    store.addRoomMedia(second, roomId: "303")
    #expect(store.room(id: "303")?.mediaAttachments?.count == 2)
    #expect(!store.applyVoiceTranscript("Wrong", attachmentID: first.id, roomID: "304"))
    #expect(!store.applyVoiceTranscript("Ambiguous", attachmentID: first.id, roomID: "303", cartID: 7))
    #expect(store.applyVoiceTranscript(" Second ", attachmentID: second.id, roomID: "303"))
    #expect(store.applyVoiceTranscript("First", attachmentID: first.id, roomID: "303"))
    #expect(!store.applyVoiceTranscript("Overwrite", attachmentID: first.id, roomID: "303"))
    #expect(store.room(id: "303")?.voiceTranscript == "First\nSecond")
    store.removeRoomMedia(first, roomId: "303")
    #expect(store.room(id: "303")?.voiceTranscript == "Second")
    store.removeRoomMedia(second, roomId: "303")
    let eventCount = store.history.count
    #expect(!store.applyVoiceTranscript("Late", attachmentID: first.id, roomID: "303"))
    #expect(store.history.count == eventCount)
    #expect(store.room(id: "303")?.voiceTranscript == nil)
    #expect(store.room(id: "303")?.voiceTranscriptUpdatedAt == nil)
}

@Test
func voiceDeletionKeepsManualTextAndIndependentCartNotes() {
    let store = WorkSessionStore.preview()
    let first = privacyClip("First")
    let second = privacyClip("Second")
    store.addRoomMedia(first, roomId: "303")
    store.addRoomMedia(second, roomId: "303")
    store.updateVoiceTranscript("Handwritten\nFirst\nSecond", roomId: "303")
    store.removeRoomMedia(first, roomId: "303")
    #expect(store.room(id: "303")?.voiceTranscript == "Handwritten\nSecond")
    store.removeRoomMedia(second, roomId: "303")
    #expect(store.room(id: "303")?.voiceTranscript == "Handwritten")

    let third = privacyClip()
    store.updateCartNote("Do not change", cartId: 7)
    store.addCartMedia(third, cartId: 7)
    #expect(store.applyVoiceTranscript("A voice", attachmentID: third.id, cartID: 7))
    #expect(store.cart(id: 7)?.mediaAttachments?.first?.transcript == "A voice")
    store.removeCartMedia(third, cartId: 7)
    #expect(store.cart(id: 7)?.note == "Do not change")
}

@Test
func cartLegacyTranscriptAndDuplicatePhrasesAreRebuiltByID() {
    let store = WorkSessionStore.preview()
    let first = privacyClip("Same")
    let second = privacyClip("Same")
    store.addCartMedia(first, cartId: 7)
    store.addCartMedia(second, cartId: 7)
    #expect(store.cart(id: 7)?.note == "Same\nSame")
    store.removeCartMedia(first, cartId: 7)
    #expect(store.cart(id: 7)?.note == "Same")
    let third = privacyClip("Last")
    store.addCartMedia(third, cartId: 7)
    store.updateCartNote("Last", cartId: 7)
    store.removeCartMedia(third, cartId: 7)
    #expect(store.cart(id: 7)?.note == "Same")
    store.removeCartMedia(second, cartId: 7)
    #expect(store.cart(id: 7)?.note == nil)
    #expect(store.cart(id: 7)?.noteUpdatedAt == nil)
}

@Test
func historyRoundTripRetainsOpaqueEventsAndOriginalForwardCompatiblePayloads() throws {
    let schema = Schema([PersistentWorkSession.self, PersistentHistoryEntry.self])
    let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none)
    let container = try ModelContainer(for: schema, configurations: [config])
    let context = ModelContext(container)
    let known = WorkSessionHistoryKind.roomOpened.rawValue
    let extended = Data(#"{"counts":{"total":0,"completed":0,"remaining":0},"carts":[],"future":true}"#.utf8)
    let invalid = Data([0x01, 0x02])
    func event(_ kind: String, bytes: Data, position: Int) -> PersistentHistoryEntry {
        PersistentHistoryEntry(
            eventID: UUID(), happenedAt: .distantPast, kindRawValue: kind, title: "Event",
            roomID: nil, cartID: nil, snapshotData: bytes, displayOrder: position
        )
    }
    let visible = event(known, bytes: extended, position: 0)
    let hidden = event("futureEvent", bytes: extended, position: 1)
    let unreadable = event(known, bytes: invalid, position: 2)
    let session = PersistentWorkSession(historyEntries: [visible, hidden, unreadable])
    context.insert(session)
    try context.save()
    var events = PersistentWorkSessionMapper.history(from: session.historyEntries ?? [])
    #expect(events.map(\.id) == [visible.eventID])
    let inserted = WorkSessionHistoryEntry(
        kind: .roomClosed, title: "New",
        snapshot: WorkSessionHistorySnapshot(carts: [], counts: SummaryCounts(total: 0, completed: 0, remaining: 0))
    )
    events.insert(inserted, at: 0)
    try PersistentWorkSessionMapper.syncHistory(events, session: session, context: context)
    try context.save()
    let reader = ModelContext(container)
    let reloaded = try #require(try reader.fetch(FetchDescriptor<PersistentWorkSession>()).first)
    let rows = reloaded.historyEntries ?? []
    #expect(rows.count == 4)
    #expect(rows.first { $0.eventID == visible.eventID }?.snapshotData == extended)
    #expect(rows.first { $0.eventID == hidden.eventID }?.snapshotData == extended)
    #expect(rows.first { $0.eventID == unreadable.eventID }?.snapshotData == invalid)
    #expect(PersistentWorkSessionMapper.history(from: rows).map(\.id) == [inserted.id, visible.eventID])
}
