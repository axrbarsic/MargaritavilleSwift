import Foundation

extension WorkSessionStore {
    func addCartConsumable(
        title: String,
        quantity: Int = 0,
        cartId: CartSection.ID
    ) {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        mutateCart(cartId, history: { _, after, _ in
            (.cartConsumablesChanged, "Тележка \(after.id): добавлен расходник \(trimmed)")
        }) { cart in
            var items = cart.consumables ?? []
            items.append(
                CartConsumableItem(
                    id: "custom_\(UUID().uuidString)",
                    title: trimmed,
                    quantity: max(0, quantity),
                    updatedAt: Date(),
                    completedAt: nil
                )
            )
            cart.consumables = items
        }
    }

    func updateCartConsumableQuantity(
        itemID: CartConsumableItem.ID,
        quantity: Int,
        cartId: CartSection.ID
    ) {
        updateCartConsumableQuantity(
            itemID: itemID,
            title: nil,
            quantity: quantity,
            cartId: cartId
        )
    }

    func updateCartConsumableQuantity(
        itemID: CartConsumableItem.ID,
        title: String?,
        quantity: Int,
        cartId: CartSection.ID
    ) {
        mutateCart(cartId, history: { _, after, _ in
            guard let item = after.consumables?.first(where: { $0.id == itemID }) else { return nil }
            return (.cartConsumablesChanged, "Тележка \(after.id): \(item.title) \(item.quantity)")
        }) { cart in
            CartConsumableCatalog.editItem(itemID, title: title, in: &cart.consumables) { item, _ in
                item.quantity = max(0, quantity)
                if item.quantity == 0 {
                    item.completedAt = nil
                }
            }
        }
    }

    func toggleCartConsumableCompletion(
        itemID: CartConsumableItem.ID,
        cartId: CartSection.ID
    ) {
        toggleCartConsumableCompletion(itemID: itemID, title: nil, cartId: cartId)
    }

    func toggleCartConsumableCompletion(
        itemID: CartConsumableItem.ID,
        title: String?,
        cartId: CartSection.ID
    ) {
        mutateCart(cartId, history: { _, after, _ in
            guard let item = after.consumables?.first(where: { $0.id == itemID }) else { return nil }
            let suffix = item.isCompleted ? "выполнено" : "снова в работе"
            return (.cartConsumablesChanged, "Тележка \(after.id): \(item.title) \(suffix)")
        }) { cart in
            CartConsumableCatalog.editItem(itemID, title: title, in: &cart.consumables) { item, now in
                item.completedAt = item.isCompleted ? nil : now
            }
        }
    }
}
