import Combine
import Foundation

/// Persisted user preferences for MouseLock Gaming.
@MainActor
final class AppSettings: ObservableObject {

    private enum Keys {
        static let mouseSensitivity = "mlg.mouseSensitivity"
        static let invertY = "mlg.invertY"
        static let invertScroll = "mlg.invertScroll"
        static let requestDesktopSite = "mlg.requestDesktopSite"
        static let forceDesktopInput = "mlg.forceDesktopInput"
        static let keyboardCompatibilityMode = "mlg.keyboardCompatibilityMode"
        static let virtualGamepadMode = "mlg.virtualGamepadMode"
        static let gtaEnterCarWithE = "mlg.gtaEnterCarWithE"
    }

    static let shared = AppSettings()

    private let defaults: UserDefaults

    /// Range: 0.2x to 3.0x, default 1.0x.
    @Published var mouseSensitivity: Double {
        didSet {
            let clamped = min(max(mouseSensitivity, 0.2), 3.0)
            if clamped != mouseSensitivity {
                mouseSensitivity = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.mouseSensitivity)
        }
    }

    @Published var invertY: Bool {
        didSet {
            defaults.set(invertY, forKey: Keys.invertY)
        }
    }

    @Published var invertScroll: Bool {
        didSet {
            defaults.set(invertScroll, forKey: Keys.invertScroll)
        }
    }

    /// Requests the desktop version of web apps via desktop content mode and macOS Safari User-Agent.
    @Published var requestDesktopSite: Bool {
        didSet {
            defaults.set(requestDesktopSite, forKey: Keys.requestDesktopSite)
        }
    }

    /// Spoofs maxTouchPoints = 0 and fine pointer media queries so sites serve desktop controls.
    @Published var forceDesktopInput: Bool {
        didSet {
            defaults.set(forceDesktopInput, forKey: Keys.forceDesktopInput)
        }
    }

    /// Forwards hardware keys as synthetic web events when a game cannot use WebKit's native input.
    @Published var keyboardCompatibilityMode: Bool {
        didSet {
            defaults.set(keyboardCompatibilityMode, forKey: Keys.keyboardCompatibilityMode)
        }
    }

    /// Emulates a standard PS2/Xbox Web Gamepad (navigator.getGamepads) from keyboard + mouse.
    /// Useful for console-port browser games expecting controller input (e.g., E = Triangle/Enter Car).
    @Published var virtualGamepadMode: Bool {
        didSet {
            defaults.set(virtualGamepadMode, forKey: Keys.virtualGamepadMode)
        }
    }

    /// Maps the E key to also trigger F (Enter/Exit Vehicle in PC GTA: Vice City / reVC).
    @Published var gtaEnterCarWithE: Bool {
        didSet {
            defaults.set(gtaEnterCarWithE, forKey: Keys.gtaEnterCarWithE)
        }
    }

    /// Runtime-only status updated by MouseManager and KeyboardManager.
    @Published var isMouseConnected: Bool = false
    @Published var connectedMouseName: String?
    @Published var isKeyboardConnected: Bool = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if defaults.object(forKey: Keys.mouseSensitivity) != nil {
            let saved = defaults.double(forKey: Keys.mouseSensitivity)
            self.mouseSensitivity = min(max(saved, 0.2), 3.0)
        } else {
            self.mouseSensitivity = 1.0
        }

        self.invertY = defaults.bool(forKey: Keys.invertY)
        self.invertScroll = defaults.bool(forKey: Keys.invertScroll)

        if defaults.object(forKey: Keys.requestDesktopSite) != nil {
            self.requestDesktopSite = defaults.bool(forKey: Keys.requestDesktopSite)
        } else {
            self.requestDesktopSite = true
        }

        if defaults.object(forKey: Keys.forceDesktopInput) != nil {
            self.forceDesktopInput = defaults.bool(forKey: Keys.forceDesktopInput)
        } else {
            self.forceDesktopInput = true
        }

        self.virtualGamepadMode = defaults.bool(forKey: Keys.virtualGamepadMode)
        self.keyboardCompatibilityMode = defaults.bool(forKey: Keys.keyboardCompatibilityMode)

        if defaults.object(forKey: Keys.gtaEnterCarWithE) != nil {
            self.gtaEnterCarWithE = defaults.bool(forKey: Keys.gtaEnterCarWithE)
        } else {
            self.gtaEnterCarWithE = true
        }
    }

    func resetDefaults() {
        mouseSensitivity = 1.0
        invertY = false
        invertScroll = false
        requestDesktopSite = true
        forceDesktopInput = true
        keyboardCompatibilityMode = false
        virtualGamepadMode = false
        gtaEnterCarWithE = true
    }
}
