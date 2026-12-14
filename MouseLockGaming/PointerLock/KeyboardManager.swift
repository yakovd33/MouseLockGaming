import Foundation
import GameController

struct HardwareKeyEvent {
    let key: String
    let code: String
    let keyCode: Int
    let location: Int
    let isDown: Bool
    let shiftKey: Bool
    let ctrlKey: Bool
    let altKey: Bool
    let metaKey: Bool
}

/// Captures hardware keyboard input via GameController (GCKeyboard.coalesced):
/// 1. Monitors Shift+Control hold state for temporary cursor reveal during Mouse Lock.
/// 2. Forwards full W3C KeyboardEvent payloads (key, code, keyCode, location, modifiers)
///    so WebGL/WebAssembly games & iframes reliably receive hardware keyboard input on iOS/iPadOS.
final class KeyboardManager: NSObject {

    /// Called on the main thread whenever the combined Shift+Control pressed state changes.
    var onShiftControlChanged: ((Bool) -> Void)?

    /// Called on the main thread when a hardware key is pressed or released.
    var onKeyEvent: ((HardwareKeyEvent) -> Void)?

    /// Called on the main thread when a hardware keyboard connects or disconnects.
    var onConnectionChanged: ((Bool) -> Void)?

    private var lastShiftControlHeld: Bool = false
    private var pressedKeys: [GCKeyCode: KeyMapping] = [:]

    var isKeyboardConnected: Bool {
        GCKeyboard.coalesced != nil
    }

    override init() {
        super.init()
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardDidConnect),
            name: .GCKeyboardDidConnect,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(keyboardDidDisconnect),
            name: .GCKeyboardDidDisconnect,
            object: nil
        )
        attachToCoalescedKeyboard()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        GCKeyboard.coalesced?.keyboardInput?.keyChangedHandler = nil
    }

    func reset() {
        updateShiftControlState(false)
        releaseAllPressedKeys()
    }

    func releaseAllPressedKeys() {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.pressedKeys.isEmpty else { return }
            let toRelease = Array(self.pressedKeys.values)
            self.pressedKeys.removeAll()
            for mapping in toRelease {
                self.onKeyEvent?(
                    HardwareKeyEvent(
                        key: mapping.key,
                        code: mapping.code,
                        keyCode: mapping.keyCode,
                        location: mapping.location,
                        isDown: false,
                        shiftKey: false,
                        ctrlKey: false,
                        altKey: false,
                        metaKey: false
                    )
                )
            }
        }
    }

    // MARK: - Connection Lifecycle

    @objc private func keyboardDidConnect() {
        attachToCoalescedKeyboard()
        notifyConnectionChanged()
    }

    @objc private func keyboardDidDisconnect() {
        updateShiftControlState(false)
        releaseAllPressedKeys()
        notifyConnectionChanged()
    }

    private func notifyConnectionChanged() {
        let connected = isKeyboardConnected
        DispatchQueue.main.async { [weak self] in
            self?.onConnectionChanged?(connected)
        }
    }

    private func attachToCoalescedKeyboard() {
        guard let input = GCKeyboard.coalesced?.keyboardInput else {
            notifyConnectionChanged()
            return
        }

        input.keyChangedHandler = { [weak self] keyboard, _, keyCode, pressed in
            guard let self else { return }

            let shiftDown =
                (keyboard.button(forKeyCode: .leftShift)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightShift)?.isPressed == true)
            let ctrlDown =
                (keyboard.button(forKeyCode: .leftControl)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightControl)?.isPressed == true)
            let altDown =
                (keyboard.button(forKeyCode: .leftAlt)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightAlt)?.isPressed == true)
            let metaDown =
                (keyboard.button(forKeyCode: .leftGUI)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightGUI)?.isPressed == true)

            let shiftCtrlHeld = shiftDown && ctrlDown
            self.updateShiftControlState(shiftCtrlHeld)

            guard let mapping = Self.mapKeyCode(keyCode, shift: shiftDown) else {
                return
            }

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }

                let eventMapping: KeyMapping
                if pressed {
                    // Skip shortcut key-downs, but never skip releases of already forwarded keys.
                    guard !metaDown else { return }
                    guard !(shiftCtrlHeld && (keyCode == .leftShift || keyCode == .rightShift || keyCode == .leftControl || keyCode == .rightControl)) else { return }
                    guard self.pressedKeys[keyCode] == nil else { return }
                    self.pressedKeys[keyCode] = mapping
                    eventMapping = mapping
                } else {
                    guard let previousMapping = self.pressedKeys.removeValue(forKey: keyCode) else { return }
                    eventMapping = previousMapping
                }

                self.onKeyEvent?(
                    HardwareKeyEvent(
                        key: eventMapping.key,
                        code: eventMapping.code,
                        keyCode: eventMapping.keyCode,
                        location: eventMapping.location,
                        isDown: pressed,
                        shiftKey: shiftDown,
                        ctrlKey: ctrlDown,
                        altKey: altDown,
                        metaKey: metaDown
                    )
                )
            }
        }

        notifyConnectionChanged()
    }

    private func updateShiftControlState(_ isHeld: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.lastShiftControlHeld != isHeld else { return }
            self.lastShiftControlHeld = isHeld
            self.onShiftControlChanged?(isHeld)
        }
    }

    // MARK: - W3C KeyCode Mapping

    private struct KeyMapping {
        let key: String
        let code: String
        let keyCode: Int
        let location: Int

        init(_ key: String, _ code: String, _ keyCode: Int, location: Int = 0) {
            self.key = key
            self.code = code
            self.keyCode = keyCode
            self.location = location
        }
    }

    private static func mapKeyCode(_ keyCode: GCKeyCode, shift: Bool) -> KeyMapping? {
        switch keyCode {
        // Letters A-Z
        case .keyA: return KeyMapping(shift ? "A" : "a", "KeyA", 65)
        case .keyB: return KeyMapping(shift ? "B" : "b", "KeyB", 66)
        case .keyC: return KeyMapping(shift ? "C" : "c", "KeyC", 67)
        case .keyD: return KeyMapping(shift ? "D" : "d", "KeyD", 68)
        case .keyE: return KeyMapping(shift ? "E" : "e", "KeyE", 69)
        case .keyF: return KeyMapping(shift ? "F" : "f", "KeyF", 70)
        case .keyG: return KeyMapping(shift ? "G" : "g", "KeyG", 71)
        case .keyH: return KeyMapping(shift ? "H" : "h", "KeyH", 72)
        case .keyI: return KeyMapping(shift ? "I" : "i", "KeyI", 73)
        case .keyJ: return KeyMapping(shift ? "J" : "j", "KeyJ", 74)
        case .keyK: return KeyMapping(shift ? "K" : "k", "KeyK", 75)
        case .keyL: return KeyMapping(shift ? "L" : "l", "KeyL", 76)
        case .keyM: return KeyMapping(shift ? "M" : "m", "KeyM", 77)
        case .keyN: return KeyMapping(shift ? "N" : "n", "KeyN", 78)
        case .keyO: return KeyMapping(shift ? "O" : "o", "KeyO", 79)
        case .keyP: return KeyMapping(shift ? "P" : "p", "KeyP", 80)
        case .keyQ: return KeyMapping(shift ? "Q" : "q", "KeyQ", 81)
        case .keyR: return KeyMapping(shift ? "R" : "r", "KeyR", 82)
        case .keyS: return KeyMapping(shift ? "S" : "s", "KeyS", 83)
        case .keyT: return KeyMapping(shift ? "T" : "t", "KeyT", 84)
        case .keyU: return KeyMapping(shift ? "U" : "u", "KeyU", 85)
        case .keyV: return KeyMapping(shift ? "V" : "v", "KeyV", 86)
        case .keyW: return KeyMapping(shift ? "W" : "w", "KeyW", 87)
        case .keyX: return KeyMapping(shift ? "X" : "x", "KeyX", 88)
        case .keyY: return KeyMapping(shift ? "Y" : "y", "KeyY", 89)
        case .keyZ: return KeyMapping(shift ? "Z" : "z", "KeyZ", 90)

        // Top-row digits
        case .one: return KeyMapping(shift ? "!" : "1", "Digit1", 49)
        case .two: return KeyMapping(shift ? "@" : "2", "Digit2", 50)
        case .three: return KeyMapping(shift ? "#" : "3", "Digit3", 51)
        case .four: return KeyMapping(shift ? "$" : "4", "Digit4", 52)
        case .five: return KeyMapping(shift ? "%" : "5", "Digit5", 53)
        case .six: return KeyMapping(shift ? "^" : "6", "Digit6", 54)
        case .seven: return KeyMapping(shift ? "&" : "7", "Digit7", 55)
        case .eight: return KeyMapping(shift ? "*" : "8", "Digit8", 56)
        case .nine: return KeyMapping(shift ? "(" : "9", "Digit9", 57)
        case .zero: return KeyMapping(shift ? ")" : "0", "Digit0", 48)

        // Core gameplay keys
        case .returnOrEnter: return KeyMapping("Enter", "Enter", 13)
        case .escape: return KeyMapping("Escape", "Escape", 27)
        case .deleteOrBackspace: return KeyMapping("Backspace", "Backspace", 8)
        case .tab: return KeyMapping("Tab", "Tab", 9)
        case .spacebar: return KeyMapping(" ", "Space", 32)
        case .capsLock: return KeyMapping("CapsLock", "CapsLock", 20)

        // Arrows & Navigation
        case .upArrow: return KeyMapping("ArrowUp", "ArrowUp", 38)
        case .downArrow: return KeyMapping("ArrowDown", "ArrowDown", 40)
        case .leftArrow: return KeyMapping("ArrowLeft", "ArrowLeft", 37)
        case .rightArrow: return KeyMapping("ArrowRight", "ArrowRight", 39)
        case .home: return KeyMapping("Home", "Home", 36)
        case .end: return KeyMapping("End", "End", 35)
        case .pageUp: return KeyMapping("PageUp", "PageUp", 33)
        case .pageDown: return KeyMapping("PageDown", "PageDown", 34)
        case .insert: return KeyMapping("Insert", "Insert", 45)
        case .deleteForward: return KeyMapping("Delete", "Delete", 46)

        // Modifiers
        case .leftShift: return KeyMapping("Shift", "ShiftLeft", 16, location: 1)
        case .rightShift: return KeyMapping("Shift", "ShiftRight", 16, location: 2)
        case .leftControl: return KeyMapping("Control", "ControlLeft", 17, location: 1)
        case .rightControl: return KeyMapping("Control", "ControlRight", 17, location: 2)
        case .leftAlt: return KeyMapping("Alt", "AltLeft", 18, location: 1)
        case .rightAlt: return KeyMapping("Alt", "AltRight", 18, location: 2)

        // Punctuation
        case .hyphen: return KeyMapping(shift ? "_" : "-", "Minus", 189)
        case .equalSign: return KeyMapping(shift ? "+" : "=", "Equal", 187)
        case .openBracket: return KeyMapping(shift ? "{" : "[", "BracketLeft", 219)
        case .closeBracket: return KeyMapping(shift ? "}" : "]", "BracketRight", 221)
        case .backslash: return KeyMapping(shift ? "|" : "\\", "Backslash", 220)
        case .semicolon: return KeyMapping(shift ? ":" : ";", "Semicolon", 186)
        case .quote: return KeyMapping(shift ? "\"" : "'", "Quote", 222)
        case .graveAccentAndTilde: return KeyMapping(shift ? "~" : "`", "Backquote", 192)
        case .comma: return KeyMapping(shift ? "<" : ",", "Comma", 188)
        case .period: return KeyMapping(shift ? ">" : ".", "Period", 190)
        case .slash: return KeyMapping(shift ? "?" : "/", "Slash", 191)

        // Function keys
        case .F1: return KeyMapping("F1", "F1", 112)
        case .F2: return KeyMapping("F2", "F2", 113)
        case .F3: return KeyMapping("F3", "F3", 114)
        case .F4: return KeyMapping("F4", "F4", 115)
        case .F5: return KeyMapping("F5", "F5", 116)
        case .F6: return KeyMapping("F6", "F6", 117)
        case .F7: return KeyMapping("F7", "F7", 118)
        case .F8: return KeyMapping("F8", "F8", 119)
        case .F9: return KeyMapping("F9", "F9", 120)
        case .F10: return KeyMapping("F10", "F10", 121)
        case .F11: return KeyMapping("F11", "F11", 122)
        case .F12: return KeyMapping("F12", "F12", 123)

        // Numpad
        case .keypad0: return KeyMapping("0", "Numpad0", 96, location: 3)
        case .keypad1: return KeyMapping("1", "Numpad1", 97, location: 3)
        case .keypad2: return KeyMapping("2", "Numpad2", 98, location: 3)
        case .keypad3: return KeyMapping("3", "Numpad3", 99, location: 3)
        case .keypad4: return KeyMapping("4", "Numpad4", 100, location: 3)
        case .keypad5: return KeyMapping("5", "Numpad5", 101, location: 3)
        case .keypad6: return KeyMapping("6", "Numpad6", 102, location: 3)
        case .keypad7: return KeyMapping("7", "Numpad7", 103, location: 3)
        case .keypad8: return KeyMapping("8", "Numpad8", 104, location: 3)
        case .keypad9: return KeyMapping("9", "Numpad9", 105, location: 3)
        case .keypadEnter: return KeyMapping("Enter", "NumpadEnter", 13, location: 3)
        case .keypadPlus: return KeyMapping("+", "NumpadAdd", 107, location: 3)
        case .keypadHyphen: return KeyMapping("-", "NumpadSubtract", 109, location: 3)
        case .keypadAsterisk: return KeyMapping("*", "NumpadMultiply", 106, location: 3)
        case .keypadSlash: return KeyMapping("/", "NumpadDivide", 111, location: 3)
        case .keypadPeriod: return KeyMapping(".", "NumpadDecimal", 110, location: 3)

        default:
            return nil
        }
    }
}
