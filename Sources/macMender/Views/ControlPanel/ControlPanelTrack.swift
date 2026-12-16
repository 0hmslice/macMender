import SwiftUI

/// A thin white level, like Control Center's. Its knob appears only while the pointer is over it.
struct ControlPanelTrack: View {
    private static let knob = CGSize(width: 22, height: 15)
    private static let keyboardStep = 1.0 / 16

    var title: String
    @Binding var value: Double

    @State private var isHovered = false
    @State private var isDragging = false

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let filled = width * min(max(value, 0), 1)
            let knobX = min(max(filled - Self.knob.width / 2, 0), width - Self.knob.width)
            ZStack(alignment: .leading) {
                Capsule().controlPanelGlow(.track).frame(height: 4)
                Capsule().fill(.white).frame(width: filled, height: 4)
                Capsule()
                    .fill(.white)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .frame(width: Self.knob.width, height: Self.knob.height)
                    .scaleEffect(isActive ? 1 : 0.2)
                    .opacity(isActive ? 1 : 0)
                    .offset(x: knobX)
            }
            .frame(maxHeight: .infinity)
            .contentShape(.rect)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        isDragging = true
                        set(drag.location.x / max(width, 1))
                    }
                    .onEnded { _ in isDragging = false }
            )
        }
        .frame(height: 18)
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isActive)
        .focusable(interactions: .activate)
        .onMoveCommand { direction in
            switch direction {
            case .left, .down: set(value - Self.keyboardStep)
            case .right, .up: set(value + Self.keyboardStep)
            @unknown default: break
            }
        }
        .accessibilityRepresentation {
            Slider(value: $value, in: 0...1) { Text(title) }
        }
    }

    private var isActive: Bool { isHovered || isDragging }

    private func set(_ newValue: Double) {
        value = min(max(newValue, 0), 1)
    }
}
