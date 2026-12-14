import Foundation
import GameController

/// Monitors hardware keyboard Shift+Control state via GameController (GCKeyboard)
/// so Shift+Ctrl cursor reveal works reliably even while WKWebView owns keyboard focus.
final class KeyboardModifierMonitor: NSObject {

    /// Called on the main thread whenever the combined Shift+Control pressed state changes.
    var onShiftControlChanged: ((Bool) -> Void)?

    private var lastShiftControlHeld: Bool = false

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
        updateState(false)
    }

    @objc private func keyboardDidConnect() {
        attachToCoalescedKeyboard()
    }

    @objc private func keyboardDidDisconnect() {
        updateState(false)
    }

    private func attachToCoalescedKeyboard() {
        guard let input = GCKeyboard.coalesced?.keyboardInput else { return }
        input.keyChangedHandler = { [weak self] keyboard, _, _, _ in
            guard let self else { return }
            let shiftDown =
                (keyboard.button(forKeyCode: .leftShift)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightShift)?.isPressed == true)
            let ctrlDown =
                (keyboard.button(forKeyCode: .leftControl)?.isPressed == true) ||
                (keyboard.button(forKeyCode: .rightControl)?.isPressed == true)
            self.updateState(shiftDown && ctrlDown)
        }
    }

    private func updateState(_ isHeld: Bool) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            guard self.lastShiftControlHeld != isHeld else { return }
            self.lastShiftControlHeld = isHeld
            self.onShiftControlChanged?(isHeld)
        }
    }
}
