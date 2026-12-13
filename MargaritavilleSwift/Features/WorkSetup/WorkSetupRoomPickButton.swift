import SwiftUI

struct RoomPickButton: View {
    let room: RoomID
    let selected: Bool
    let reservation: WorkSetupRoomReservation?
    let layout: HotelSummaryLayout
    let dayCategory: RoomDayCategory?
    let dayCategoryTime: Date?
    let showsDayCategory: Bool
    let selectionColor: Color
    let onTap: () -> Void

    var body: some View {
        HoldActionTarget(
            enabled: true,
            useLongPress: false,
            semanticLabel: "Комната \(room)",
            onActivate: onTap
        ) {
            ZStack {
                roomNumber
                if let reservation {
                    VStack(spacing: 3) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 11, weight: .black))
                        Text(reservation.displayName)
                            .font(.system(size: 9, weight: .black, design: .rounded))
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                    }
                    .foregroundStyle(.white.opacity(0.74))
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                if showsDayCategory, selected, let dayCategory {
                    categoryBadge(dayCategory)
                        .padding(.horizontal, 5)
                        .padding(.bottom, 5)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: fixedHeight)
            .foregroundStyle(foreground)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(stroke, lineWidth: selected ? 1.4 : 1)
            }
        }
        .accessibilityHint(reservation == nil ? "" : "Сейчас: \(reservation?.displayName ?? "другой сотрудник"). Нажми, чтобы подтвердить перенос.")
        .anchorPreference(key: WorkSetupRoomBoundsPreferenceKey.self, value: .bounds) {
            [room: $0]
        }
    }

    private var roomNumber: some View {
        WorkSetupRoomNumberForeground(room: room, layout: layout)
    }

    private var fixedHeight: CGFloat? {
        layout == .squareGrid4 ? 64 : 48
    }

    private func categoryBadge(_ dayCategory: RoomDayCategory) -> some View {
        HStack(spacing: 3) {
            Text(dayCategory.shortTitle)
            if let dayCategoryTime {
                Text(Self.timeFormatter.string(from: dayCategoryTime))
                    .monospacedDigit()
            }
        }
        .font(.system(size: 10, weight: .black, design: .rounded))
        .lineLimit(1)
        .minimumScaleFactor(0.70)
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(Color.black.opacity(0.22))
        .clipShape(Capsule())
    }

    private var foreground: Color {
        reservation == nil ? (selected ? OceanKeyTheme.roomForeground : .white) : .white.opacity(0.38)
    }

    private var background: Color {
        if reservation != nil { return Color.gray.opacity(0.22) }
        if selected, let dayCategory {
            return OceanKeyTheme.fill(for: dayCategory)
        }
        return selected ? selectionColor : OceanKeyTheme.surface.opacity(0.72)
    }

    private var stroke: Color {
        if let reservation { return reservation.paletteColor.opacity(0.45) }
        return selected ? .white.opacity(0.55) : OceanKeyTheme.accent.opacity(0.16)
    }

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "h:mm a"
        return formatter
    }()
}

enum WorkSetupConfirmation {
    case transfer(room: RoomID, source: Int, destination: Int)
    case removeRoom(room: RoomID, cart: Int)
    case removeCart(Int)

    var title: String {
        switch self {
        case let .transfer(room, _, _): "Передать номер \(room)?"
        case let .removeRoom(room, _): "Убрать номер \(room) из смены?"
        case .removeCart: "Убрать сотрудника из смены?"
        }
    }

    var isTransfer: Bool {
        if case .transfer = self { return true }
        return false
    }
}

struct WorkSetupRoomNumberForeground: View {
    let room: RoomID
    let layout: HotelSummaryLayout

    var body: some View {
        Text(RoomCatalog.displayRoomID(room, compactLetteredLabels: true))
            .font(.system(size: layout == .squareGrid4 ? 32 : 20, weight: .black, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.62)
            .padding(.horizontal, 5)
    }
}
