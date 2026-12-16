import SwiftUI

struct TouchLayoutGrid: View {
    @Binding var selection: TouchControlsLayout
    let mirrored: Bool
    let appearance: GamepadAppearance
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: typeSize.isAccessibilitySize ? 240 : 122), spacing: 10)]
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(TouchControlsLayout.allCases) { layout in
                let selected = layout == selection
                Button {
                    selection = layout
                } label: {
                    VStack(spacing: 8) {
                        LayoutPreview(layout: layout, mirrored: mirrored, appearance: appearance)
                            .frame(height: 74)
                        Text(layout.displayName)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(selected ? Color(TouchControlStyle.movement) : .white)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .padding(.horizontal, 6)
                    .background {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .fill(LinearGradient(
                                colors: [Color(hex: selected ? "163B58" : "202C41"), Color(hex: "0A101D")],
                                startPoint: .top, endPoint: .bottom
                            ))
                    }
                    .overlay {
                        RoundedRectangle(cornerRadius: 15, style: .continuous)
                            .strokeBorder(selected ? Color(TouchControlStyle.movement) : .white.opacity(0.18),
                                          lineWidth: selected ? 2 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(Color(hex: "081529"), Color(TouchControlStyle.movement))
                                .padding(5)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(layout.displayName)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// The miniatures use the same corner offsets and sizes as the live controls.
private struct LayoutPreview: View {
    let layout: TouchControlsLayout
    let mirrored: Bool
    let appearance: GamepadAppearance

    var body: some View {
        GeometryReader { geometry in
            let scale = min(geometry.size.width / 480, geometry.size.height / 270)
            let width = 480 * scale
            ForEach(Array(layout.specs.enumerated()), id: \.offset) { _, spec in
                let left = (spec.corner == .bottomLeft) != mirrored
                let diameter = spec.diameter * scale
                control(spec.kind, size: diameter)
                    .frame(width: diameter, height: diameter)
                    .position(x: (geometry.size.width - width) / 2 + (left ? spec.dx : 480 - spec.dx) * scale,
                              y: geometry.size.height - spec.dy * scale)
            }
        }
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func control(_ kind: TouchControlKind, size: CGFloat) -> some View {
        switch kind {
        case .joystick, .lookStick, .dPad:
            let camera = isCamera(kind)
            let tint = Color(camera ? appearance.camera : appearance.movement)
            ZStack {
                Circle().fill(Color(appearance.base))
                Circle().strokeBorder(tint, lineWidth: 1.5)
                if case .dPad = kind {
                    Image(systemName: "plus")
                        .font(.system(size: size * 0.68, weight: .black))
                        .foregroundStyle(tint)
                } else {
                    Circle().fill(tint).frame(width: size * 0.65, height: size * 0.65)
                    Image(systemName: camera ? "eye.fill" : "arrow.up.and.down.and.arrow.left.and.right")
                        .font(.system(size: size * 0.35, weight: .bold))
                        .foregroundStyle(Color(appearance.base))
                }
            }
        case .button(let title, let symbol, _):
            ZStack {
                Circle().fill(Color(appearance.fill))
                Circle().strokeBorder(Color(appearance.action), lineWidth: 1.3)
                if let symbol {
                    Image(systemName: symbol)
                } else if title == "Shift" {
                    Image(systemName: "shift.fill")
                } else if title == "Space" {
                    Text("␣")
                } else if let title {
                    Text(String(title.prefix(1)))
                }
            }
            .font(.system(size: size * 0.51, weight: .bold))
            .foregroundStyle(.white)
        case .lookPad:
            EmptyView()
        }
    }

    private func isCamera(_ kind: TouchControlKind) -> Bool {
        if case .lookStick = kind { return true }
        return false
    }
}
