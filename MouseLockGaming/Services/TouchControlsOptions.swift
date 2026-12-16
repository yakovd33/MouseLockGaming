import Foundation

/// How the movement joystick / D-pad talks to the game.
enum TouchMoveOutput: String, CaseIterable, Identifiable {
    case auto
    case wasd
    case arrows
    case wasdAndArrows
    case gamepad

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .auto: return "Automatic (Layout Default)"
        case .wasd: return "WASD Keys"
        case .arrows: return "Arrow Keys"
        case .wasdAndArrows: return "WASD + Arrow Keys"
        case .gamepad: return "Gamepad Stick (Analog)"
        }
    }

    var summary: String {
        switch self {
        case .auto: return "Each layout uses the keys that fit it best."
        case .wasd: return "For most shooters and .io games."
        case .arrows: return "For platformers, racing and retro games."
        case .wasdAndArrows: return "Presses both at once, which works when you don't know what a game listens to."
        case .gamepad: return "Sends analog movement through the Gamepad API for games with controller support."
        }
    }
}

/// How dragging on the game surface turns into camera movement.
enum TouchLookOutput: String, CaseIterable, Identifiable {
    case mouse
    case gamepadStick

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .mouse: return "Mouse Movement"
        case .gamepadStick: return "Gamepad Right Stick"
        }
    }

    var summary: String {
        switch self {
        case .mouse: return "Sends mouse-look deltas, like a real mouse with Pointer Lock."
        case .gamepadStick: return "Moves the right stick of a virtual gamepad for games with controller support."
        }
    }
}

/// A key or mouse button a floating button can be assigned to.
struct TouchBinding: Identifiable {
    let id: String
    let displayName: String
    let group: String
    let action: TouchAction

    static func id(for action: TouchAction) -> String {
        switch action {
        case .mouse(let button): return "mouse\(button)"
        case .key(let key): return "key:\(key.code)"
        }
    }

    static func binding(withID id: String) -> TouchBinding? {
        byID[id]
    }

    static let groups = ["Mouse", "Common", "Arrows", "Letters", "Numbers"]

    static func bindings(in group: String) -> [TouchBinding] {
        all.filter { $0.group == group }
    }

    static let all: [TouchBinding] = {
        var list: [TouchBinding] = []

        func add(_ name: String, _ group: String, _ action: TouchAction) {
            list.append(TouchBinding(id: id(for: action), displayName: name, group: group, action: action))
        }

        add("Left Click", "Mouse", .mouse(0))
        add("Right Click", "Mouse", .mouse(2))
        add("Middle Click", "Mouse", .mouse(1))

        add("Space", "Common", .key(.space))
        add("Shift", "Common", .key(.shift))
        add("Ctrl", "Common", .key(TouchKey(key: "Control", code: "ControlLeft", keyCode: 17, location: 1)))
        add("Alt", "Common", .key(TouchKey(key: "Alt", code: "AltLeft", keyCode: 18, location: 1)))
        add("Tab", "Common", .key(TouchKey(key: "Tab", code: "Tab", keyCode: 9)))
        add("Enter", "Common", .key(TouchKey(key: "Enter", code: "Enter", keyCode: 13)))
        add("Esc", "Common", .key(TouchKey(key: "Escape", code: "Escape", keyCode: 27)))

        add("Up Arrow", "Arrows", .key(.arrowUp))
        add("Down Arrow", "Arrows", .key(.arrowDown))
        add("Left Arrow", "Arrows", .key(.arrowLeft))
        add("Right Arrow", "Arrows", .key(.arrowRight))

        for scalar in "ABCDEFGHIJKLMNOPQRSTUVWXYZ".unicodeScalars {
            let letter = Character(scalar)
            add(String(letter), "Letters", .key(.letter(letter)))
        }

        for digit in 0...9 {
            let text = String(digit)
            add(text, "Numbers", .key(TouchKey(key: text, code: "Digit\(text)", keyCode: 48 + digit)))
        }

        return list
    }()

    private static let byID: [String: TouchBinding] = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
}
