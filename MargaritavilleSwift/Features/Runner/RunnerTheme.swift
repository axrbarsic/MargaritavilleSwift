import SwiftUI

enum RunnerTheme {
    static let background = Color(hex: 0x040805)
    static let mint = Color(hex: 0x8DFFC4)
    static let mintDim = Color(hex: 0x8DFFC4).opacity(0.78)
    static let yellow = Color(hex: 0xFFF23A)
    static let green = Color(hex: 0x25D366)
    static let vividYellow = Color(hex: 0xFFC400)
    static let vividGreen = Color(hex: 0x00E524)
    static let cta = Color(hex: 0x1EFF5A)
    static let vividCTA = Color(hex: 0x00FF44)
    static let ink = Color(hex: 0x111111)
    static let darkOnGreen = Color(hex: 0x04150B)
    static let darkOnCTA = Color(hex: 0x03160A)
    static let panel = Color(hex: 0x0D1510)
    static let fieldBackground = Color(hex: 0x16201A)
    static let line = Color(hex: 0x25D366).opacity(0.22)
    static let secondary = Color(red: 22.0 / 255.0, green: 28.0 / 255.0, blue: 25.0 / 255.0).opacity(0.76)
    static let numBackground = Color(hex: 0xEEF1EF)
    static let numInk = Color(hex: 0x121512)
    static let handleBackground = Color(red: 10.0 / 255.0, green: 22.0 / 255.0, blue: 15.0 / 255.0).opacity(0.74)
    static let handleBorder = Color(hex: 0x25D366).opacity(0.42)

    static let holdDuration: Double = 0.46
    static let moveTolerance: CGFloat = 8
    static let rowHeight: CGFloat = 56
    static let rowGap: CGFloat = 6
    static let rowStep: CGFloat = rowHeight + rowGap
    static let numWidth: CGFloat = 38
    static let handleWidth: CGFloat = 44
    static let buttonHeight: CGFloat = 48

    static func yellow(vivid: Bool) -> Color {
        vivid ? vividYellow : yellow
    }

    static func green(vivid: Bool) -> Color {
        vivid ? vividGreen : green
    }

    static func cta(vivid: Bool) -> Color {
        vivid ? vividCTA : cta
    }

    static func yellowGradientStops(vivid: Bool) -> [Gradient.Stop] {
        if vivid {
            return [
                .init(color: Color(hex: 0xFFE96A), location: 0.0),
                .init(color: vividYellow, location: 0.38),
                .init(color: Color(hex: 0xB88200), location: 1.0)
            ]
        }
        return [
            .init(color: Color(hex: 0xFFF893), location: 0.0),
            .init(color: yellow, location: 0.38),
            .init(color: Color(hex: 0xBFB62C), location: 1.0)
        ]
    }

    static func greenGradientStops(vivid: Bool) -> [Gradient.Stop] {
        if vivid {
            return [
                .init(color: Color(hex: 0x7BFF8E), location: 0.0),
                .init(color: vividGreen, location: 0.38),
                .init(color: Color(hex: 0x009B18), location: 1.0)
            ]
        }
        return [
            .init(color: Color(hex: 0x87E7AB), location: 0.0),
            .init(color: green, location: 0.38),
            .init(color: Color(hex: 0x1C9E4D), location: 1.0)
        ]
    }
}
