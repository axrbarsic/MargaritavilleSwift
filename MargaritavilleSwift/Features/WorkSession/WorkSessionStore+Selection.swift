import Foundation

extension WorkSessionStore {
    /// A profile for room lookups that includes this shift's catalog corrections.
    var effectiveHotelProfile: HotelProfile {
        guard !catalogOverrides.isEmpty else { return hotelProfile }
        return HotelProfile(
            id: hotelProfile.id,
            name: hotelProfile.name,
            catalog: effectiveCatalog,
            workflowKind: hotelProfile.workflowKind,
            dayCategoriesEnabled: hotelProfile.dayCategoriesEnabled,
            summaryLayout: hotelProfile.summaryLayout
        )
    }

    var selectedCartNumbers: [Int] {
        selection.selectedCartNumbers
    }

    func territory(forCart cartNumber: Int) -> Territory? {
        selection.territory(forCart: cartNumber, hotelProfile: effectiveHotelProfile)
    }

    func selectedRooms(forCart cartNumber: Int) -> Set<RoomID> {
        selection.rooms(forCart: cartNumber)
    }

    func housekeeperID(forCart cartNumber: Int) -> HousekeeperID? {
        selection.housekeeperID(forCart: cartNumber)
    }

    func blockedRooms(forCart cartNumber: Int, territory: Territory) -> [RoomID: Int] {
        selection.blockedRooms(forCart: cartNumber, territory: territory)
    }

    @discardableResult
    func toggleCartSelection(_ cartNumber: Int) -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.toggleCart(cartNumber, hotelProfile: hotelProfile, changedAt: changedAt)
        reconcileCartsAfterSelectionChange(
            result,
            title: "Тележка \(cartNumber): выбор изменен",
            happenedAt: changedAt,
            cartID: cartNumber
        )
        return result
    }

    @discardableResult
    func setCartBinding(cartNumber: Int, territory: Territory) -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.setCartBinding(cartNumber: cartNumber, territory: territory, changedAt: changedAt)
        reconcileCartsAfterSelectionChange(
            result,
            title: "Тележка \(cartNumber): зона \(territory.id)",
            happenedAt: changedAt,
            cartID: cartNumber
        )
        return result
    }

    @discardableResult
    func setCartHousekeeper(
        cartNumber: Int,
        housekeeperID: HousekeeperID?
    ) -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.setHousekeeper(housekeeperID, cartNumber: cartNumber, changedAt: changedAt)
        reconcileCartsAfterSelectionChange(
            result,
            title: "Тележка \(cartNumber): уборщица изменена",
            happenedAt: changedAt,
            cartID: cartNumber
        )
        return result
    }

    @discardableResult
    func removeHousekeeperAssignments(
        housekeeperID: HousekeeperID
    ) -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.removeHousekeeperAssignments(housekeeperID: housekeeperID, changedAt: changedAt)
        reconcileCartsAfterSelectionChange(
            result,
            title: "Уборщица удалена из назначений",
            happenedAt: changedAt
        )
        return result
    }

    @discardableResult
    func toggleRoomSelection(cartNumber: Int, room: RoomID) -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.toggleRoom(cartNumber: cartNumber, room: room, changedAt: changedAt)
        reconcileCartsAfterSelectionChange(
            result,
            title: "\(room): выбор комнаты изменен",
            happenedAt: changedAt,
            cartID: cartNumber
        )
        return result
    }

    @discardableResult
    func transferRoom(
        _ room: RoomID,
        from source: Int,
        to destination: Int
    ) -> WorkSessionSelectionCommandResult {
        guard hasLoadedInitialSnapshot, loadFailure == nil, !selection.workdayLocked,
              cart(id: source)?.rooms.contains(where: { $0.id == room }) == true,
              cart(id: destination) != nil,
              territory(forCart: source) != nil, territory(forCart: destination) != nil
        else { return .ignored }
        let changedAt = Date()
        let result = selection.transferRoom(room, from: source, to: destination, changedAt: changedAt)
        // Keep the original carts alive until both sides of the transfer have been applied.
        reconcileCartsAfterSelectionChange(
            result,
            title: "\(room): перенос с тележки \(source) на \(destination)",
            happenedAt: changedAt,
            cartID: destination
        )
        return result
    }

    @discardableResult
    func lockWorkday() -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.lockWorkday(changedAt: changedAt)
        if result == .changed {
            appendHistory(kind: .workdayLocked, title: "Рабочий день зафиксирован", happenedAt: changedAt)
            persist(immediately: true)
        }
        return result
    }

    @discardableResult
    func unlockWorkdayForEditing() -> WorkSessionSelectionCommandResult {
        let changedAt = Date()
        let result = selection.unlockWorkdayForEditing(changedAt: changedAt)
        if result == .changed {
            appendHistory(kind: .workdayUnlocked, title: "Рабочий день открыт для редактирования", happenedAt: changedAt)
            persist(immediately: true)
        }
        return result
    }

    var canPreviewTestAssignment: Bool {
        hasLoadedInitialSnapshot && loadFailure == nil && !selection.workdayLocked
            && carts.isEmpty && selection.cartBindings.isEmpty
            && selection.cartHousekeeperIDs.isEmpty && !selection.hasSelectedRooms
    }

    func testAssignmentPreview(housekeepers: [Housekeeper]) -> TestWorkAssignmentPreview? {
        guard canPreviewTestAssignment else { return nil }
        let profile = effectiveHotelProfile
        var generator = SystemRandomNumberGenerator()
        let changedAt = Date()
        guard let generated = TestWorkAssignmentGenerator.makeSelection(
            territories: profile.catalog,
            housekeeperIDs: housekeepers.map(\.id),
            changedAt: changedAt,
            using: &generator
        ) else {
            return nil
        }

        return TestWorkAssignmentPreview(
            summary: generated.summary,
            selection: generated.selection,
            carts: WorkSessionBuilder.makeCarts(
                from: generated.selection,
                hotelProfile: profile,
                now: changedAt
            )
        )
    }

    static func selectionState(from carts: [CartSection], hotelProfile: HotelProfile = .current) -> WorkSessionSelectionState {
        var state = WorkSessionSelectionState()
        for cart in carts {
            let territory = RoomCatalog.territory(id: cart.building, in: hotelProfile)
                ?? cart.rooms.lazy.compactMap { RoomCatalog.territory(for: $0.id, in: hotelProfile) }.first
                ?? WorkSessionSelectionRules.preferredTerritory(
                    forCart: cart.id,
                    existingBindings: state.cartBindings,
                    hotelProfile: hotelProfile
                )
            let cartNumber = WorkSessionSelectionRules.clampedCartNumber(cart.id)
            state.cartBindings[cartNumber] = WorkSessionCartBinding(
                cartNumber: cartNumber,
                territoryID: territory.id
            )
            let selectedRooms = Set(cart.rooms.map(\.id))
            if !selectedRooms.isEmpty {
                state.cartRoomSelections[cartNumber] = selectedRooms
            }
        }
        return state
    }

    private func reconcileCartsAfterSelectionChange(
        _ result: WorkSessionSelectionCommandResult,
        title: String,
        happenedAt: Date,
        cartID: CartSection.ID? = nil
    ) {
        guard result == .changed else { return }
        carts = WorkSessionBuilder.makeCarts(
            from: selection,
            preserving: carts.flatMap(\.rooms),
            preservingCartDetailsFrom: carts,
            hotelProfile: effectiveHotelProfile,
            now: happenedAt
        )
        appendHistory(kind: .selectionChanged, title: title, cartID: cartID, happenedAt: happenedAt)
        persist()
    }
}

extension RoomCell {
    var hasWorkToPreserve: Bool {
        opened || !completedTasks.isEmpty || isVIP || scheduledTime != nil
            || dayCategory != nil || dayCategoryTime != nil || textNote != nil
            || voiceTranscript != nil || mediaAttachments?.isEmpty == false
            || timeline.openedAt != nil || timeline.completedAt != nil
    }
}

extension CartSection {
    var hasAssignmentsOrWork: Bool {
        !rooms.isEmpty || note != nil || mediaAttachments?.isEmpty == false
            || consumables?.contains(where: { $0.quantity != 0 || $0.isCompleted }) == true
    }
}
