import SwiftUI

extension Animation {
    static let standard: Animation = .spring(response: 0.35, dampingFraction: 1.0)
    static let snappy: Animation = .spring(response: 0.32, dampingFraction: 0.82)

    static func adaptive(_ animation: Animation = .standard, reduceMotion: Bool) -> Animation? {
        reduceMotion ? .easeInOut(duration: 0.16) : animation
    }
}

struct TactileCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        TactileCardBody(configuration: configuration)
    }

    private struct TactileCardBody: View {
        @Environment(\.accessibilityReduceMotion) private var reduceMotion
        let configuration: Configuration

        var body: some View {
            configuration.label
                .scaleEffect(configuration.isPressed ? (reduceMotion ? 0.99 : 0.96) : 1.0)
                .opacity(configuration.isPressed ? 0.88 : 1.0)
                .animation(
                    reduceMotion ? .easeOut(duration: 0.1) : .spring(response: 0.22, dampingFraction: 0.85),
                    value: configuration.isPressed
                )
        }
    }
}
