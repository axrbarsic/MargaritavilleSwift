import SwiftUI

struct RoomCell3DDepthOverlay: View {
    let isEnabled: Bool
    let isVIPJelly: Bool
    let shape: UnevenRoundedRectangle
    let vipJellyTime: TimeInterval?
    let vipJellySpeed: Double
    let vipJellySeed: Double
    let cornerRadius: CGFloat
    let isMenuExpanded: Bool

    var body: some View {
        if isEnabled {
            ZStack {
                // 160° specular top-left highlight -> mid clear -> deep bottom-right shade.
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.34), location: 0.0),
                        .init(color: .clear, location: 0.38),
                        .init(color: .black.opacity(0.28), location: 1.0)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                if isVIPJelly, let vipJellyTime {
                    vipJellyBevel(time: vipJellyTime)
                } else {
                    staticBevel
                }
            }
            .allowsHitTesting(false)
        }
    }

    private var staticBevel: some View {
        ZStack {
            VStack(spacing: 0) {
                LinearGradient(
                    colors: [.white.opacity(0.55), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 3)

                Spacer(minLength: 0)

                LinearGradient(
                    colors: [.clear, .black.opacity(0.32)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 6)
            }

            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [.white.opacity(0.45), .clear, .black.opacity(0.22)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1.2
                )
        }
    }

    private func vipJellyBevel(time: TimeInterval) -> some View {
        let jellyShape = VIPJellyCellShape(
            time: time,
            speed: vipJellySpeed,
            seed: vipJellySeed,
            cornerRadius: cornerRadius,
            isMenuExpanded: isMenuExpanded
        )
        return ZStack {
            jellyShape
                .stroke(Color.white.opacity(0.52), lineWidth: 3.5)
                .offset(y: 1.5)
                .blur(radius: 1.0)

            jellyShape
                .stroke(Color.black.opacity(0.34), lineWidth: 5.5)
                .offset(y: -2.5)
                .blur(radius: 1.4)
        }
    }
}

struct RoomCell3DShadowLayer: View {
    let isEnabled: Bool
    let isVIPJelly: Bool
    let baseColor: Color
    let shape: UnevenRoundedRectangle
    let vipJellyTime: TimeInterval?
    let vipJellySpeed: Double
    let vipJellySeed: Double
    let cornerRadius: CGFloat
    let isMenuExpanded: Bool

    var body: some View {
        if isEnabled {
            if isVIPJelly, let vipJellyTime {
                VIPJellyCellShape(
                    time: vipJellyTime,
                    speed: vipJellySpeed,
                    seed: vipJellySeed,
                    cornerRadius: cornerRadius,
                    isMenuExpanded: isMenuExpanded
                )
                .fill(Color.black.opacity(0.36))
                .offset(y: 5)
                .blur(radius: 4.5)
                .allowsHitTesting(false)
            } else {
                shape
                    .fill(baseColor)
                    .shadow(color: .black.opacity(0.45), radius: 5, x: 0, y: 4)
                    .allowsHitTesting(false)
            }
        }
    }
}
