import Combine
import Foundation

/// Search engines available to the URL bar when the input is not a URL.
enum SearchEngine: String, CaseIterable, Identifiable {
    case google
    case duckDuckGo
    case bing
    case crazyGames
    case poki
    case itch
    case y8
    case newgrounds

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .google: return "Google"
        case .duckDuckGo: return "DuckDuckGo"
        case .bing: return "Bing"
        case .crazyGames: return "CrazyGames"
        case .poki: return "Poki"
        case .itch: return "itch.io"
        case .y8: return "Y8 Games"
        case .newgrounds: return "Newgrounds"
        }
    }

    var isGameSearch: Bool {
        switch self {
        case .google, .duckDuckGo, .bing: return false
        default: return true
        }
    }

    func searchURL(for query: String) -> URL? {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        guard let q = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }

        let template: String
        switch self {
        case .google: template = "https://www.google.com/search?q=\(q)"
        case .duckDuckGo: template = "https://duckduckgo.com/?q=\(q)"
        case .bing: template = "https://www.bing.com/search?q=\(q)"
        case .crazyGames: template = "https://www.crazygames.com/search/\(q)"
        case .poki: template = "https://poki.com/en/search/\(q)"
        case .itch: template = "https://itch.io/search?q=\(q)"
        case .y8: template = "https://www.y8.com/search?q=\(q)"
        case .newgrounds: template = "https://www.newgrounds.com/search/conduct/games?terms=\(q)"
        }
        return URL(string: template)
    }
}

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
        static let searchEngine = "mlg.searchEngine"
        static let touchControlsEnabled = "mlg.touchControlsEnabled"
        static let touchControlsLayout = "mlg.touchControlsLayout"
        static let touchControlsScale = "mlg.touchControlsScale"
        static let touchControlsOpacity = "mlg.touchControlsOpacity"
        static let gamepadAppearance = "mlg.gamepadAppearance"
        static let touchControlsMirrored = "mlg.touchControlsMirrored"
        static let touchMoveOutput = "mlg.touchMoveOutput"
        static let touchLookOutput = "mlg.touchLookOutput"
        static let touchLookSpeed = "mlg.touchLookSpeed"
        static let touchHaptics = "mlg.touchHaptics"
        static let touchBindings = "mlg.touchBindings"
        static let touchSiteLayouts = "mlg.touchSiteLayouts"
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

    @Published var searchEngine: SearchEngine {
        didSet {
            defaults.set(searchEngine.rawValue, forKey: Keys.searchEngine)
        }
    }

    /// Shows floating on-screen joysticks and buttons over the game.
    @Published var touchControlsEnabled: Bool {
        didSet { defaults.set(touchControlsEnabled, forKey: Keys.touchControlsEnabled) }
    }

    @Published var touchControlsLayout: TouchControlsLayout {
        didSet { defaults.set(touchControlsLayout.rawValue, forKey: Keys.touchControlsLayout) }
    }

    @Published var gamepadAppearance: GamepadAppearance {
        didSet { defaults.set(gamepadAppearance.rawValue, forKey: Keys.gamepadAppearance) }
    }

    /// Range: 0.7x to 1.5x, default 1.0x.
    @Published var touchControlsScale: Double {
        didSet {
            let clamped = min(max(touchControlsScale, 0.7), 1.5)
            if clamped != touchControlsScale {
                touchControlsScale = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.touchControlsScale)
        }
    }

    /// Range: 0.25 to 1.0, default 0.9.
    @Published var touchControlsOpacity: Double {
        didSet {
            let clamped = min(max(touchControlsOpacity, 0.25), 1.0)
            if clamped != touchControlsOpacity {
                touchControlsOpacity = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.touchControlsOpacity)
        }
    }

    /// Swaps the left and right sides of the layout for left-handed play.
    @Published var touchControlsMirrored: Bool {
        didSet { defaults.set(touchControlsMirrored, forKey: Keys.touchControlsMirrored) }
    }

    @Published var touchMoveOutput: TouchMoveOutput {
        didSet { defaults.set(touchMoveOutput.rawValue, forKey: Keys.touchMoveOutput) }
    }

    @Published var touchLookOutput: TouchLookOutput {
        didSet { defaults.set(touchLookOutput.rawValue, forKey: Keys.touchLookOutput) }
    }

    /// Range: 0.3x to 3.0x, default 1.0x. Multiplies the shared mouse sensitivity for drag-to-look.
    @Published var touchLookSpeed: Double {
        didSet {
            let clamped = min(max(touchLookSpeed, 0.3), 3.0)
            if clamped != touchLookSpeed {
                touchLookSpeed = clamped
                return
            }
            defaults.set(clamped, forKey: Keys.touchLookSpeed)
        }
    }

    @Published var touchHaptics: Bool {
        didSet { defaults.set(touchHaptics, forKey: Keys.touchHaptics) }
    }

    /// Per-button overrides keyed "<layout>.<control index>" with a `TouchBinding` id as the value.
    @Published var touchBindings: [String: String] {
        didSet { defaults.set(touchBindings, forKey: Keys.touchBindings) }
    }

    /// Layout remembered per site host, overriding the global layout on that site.
    @Published var touchSiteLayouts: [String: String] {
        didSet { defaults.set(touchSiteLayouts, forKey: Keys.touchSiteLayouts) }
    }

    func touchLayout(forHost host: String?) -> TouchControlsLayout {
        if let host, let raw = touchSiteLayouts[host], let layout = TouchControlsLayout(rawValue: raw) {
            return layout
        }
        return touchControlsLayout
    }

    /// Resolved action overrides for one layout, keyed by control index.
    func touchActionOverrides(for layout: TouchControlsLayout) -> [Int: TouchAction] {
        var result: [Int: TouchAction] = [:]
        let prefix = "\(layout.rawValue)."
        for (key, bindingID) in touchBindings where key.hasPrefix(prefix) {
            if let index = Int(key.dropFirst(prefix.count)), let binding = TouchBinding.binding(withID: bindingID) {
                result[index] = binding.action
            }
        }
        return result
    }

    /// True when on-screen controls need the virtual gamepad to be exposed to the page.
    var touchControlsNeedGamepad: Bool {
        touchControlsEnabled && (touchMoveOutput == .gamepad || touchLookOutput == .gamepadStick)
    }

    /// Runtime-only status updated by MouseManager and KeyboardManager.
    @Published var isMouseConnected: Bool = false
    @Published var connectedMouseName: String?
    @Published var isKeyboardConnected: Bool = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        self.searchEngine = defaults.string(forKey: Keys.searchEngine).flatMap(SearchEngine.init(rawValue:)) ?? .google

        self.touchControlsEnabled = defaults.bool(forKey: Keys.touchControlsEnabled)
        self.touchControlsLayout = defaults.string(forKey: Keys.touchControlsLayout)
            .flatMap(TouchControlsLayout.init(rawValue:)) ?? .shooter
        self.gamepadAppearance = defaults.string(forKey: Keys.gamepadAppearance)
            .flatMap(GamepadAppearance.init(rawValue:)) ?? .midnight
        self.touchControlsMirrored = defaults.bool(forKey: Keys.touchControlsMirrored)
        self.touchMoveOutput = defaults.string(forKey: Keys.touchMoveOutput)
            .flatMap(TouchMoveOutput.init(rawValue:)) ?? .auto
        self.touchLookOutput = defaults.string(forKey: Keys.touchLookOutput)
            .flatMap(TouchLookOutput.init(rawValue:)) ?? .mouse
        if defaults.object(forKey: Keys.touchLookSpeed) != nil {
            self.touchLookSpeed = min(max(defaults.double(forKey: Keys.touchLookSpeed), 0.3), 3.0)
        } else {
            self.touchLookSpeed = 1.0
        }
        self.touchHaptics = defaults.object(forKey: Keys.touchHaptics) == nil
            ? true
            : defaults.bool(forKey: Keys.touchHaptics)
        self.touchBindings = defaults.dictionary(forKey: Keys.touchBindings) as? [String: String] ?? [:]
        self.touchSiteLayouts = defaults.dictionary(forKey: Keys.touchSiteLayouts) as? [String: String] ?? [:]
        if defaults.object(forKey: Keys.touchControlsScale) != nil {
            self.touchControlsScale = min(max(defaults.double(forKey: Keys.touchControlsScale), 0.7), 1.5)
        } else {
            self.touchControlsScale = 1.0
        }
        if defaults.object(forKey: Keys.touchControlsOpacity) != nil {
            self.touchControlsOpacity = min(max(defaults.double(forKey: Keys.touchControlsOpacity), 0.25), 1.0)
        } else {
            self.touchControlsOpacity = 0.9
        }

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
        searchEngine = .google
        touchControlsEnabled = false
        touchControlsLayout = .shooter
        gamepadAppearance = .midnight
        touchControlsScale = 1.0
        touchControlsOpacity = 0.9
        touchControlsMirrored = false
        touchMoveOutput = .auto
        touchLookOutput = .mouse
        touchLookSpeed = 1.0
        touchHaptics = true
        touchBindings = [:]
        touchSiteLayouts = [:]
    }
}
