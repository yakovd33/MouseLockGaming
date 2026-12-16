import Foundation
import GameController
import QuartzCore
import os

/// Captures raw hardware mouse deltas, button presses, and scroll wheel events via GameController
/// while Pointer Lock is active, batching high-frequency (500Hz–1000Hz) movement deltas on a CADisplayLink
/// and filtering iOS/Bluetooth teleport delta spikes (especially around left-click and lock transitions).
final class MouseManager: NSObject {

    private struct InputState {
        var isActive: Bool = false
        var sensitivity: Double = 1.0
        var invertY: Bool = false
        var invertScroll: Bool = false
        var pendingDX: Double = 0
        var pendingDY: Double = 0
        var cameraX: Double = 0
        var cameraY: Double = 0
        var lastCameraFrame: CFTimeInterval = 0
        var pendingScrollX: Double = 0
        var pendingScrollY: Double = 0
        var buttonsMask: Int = 0
        var activatedAt: CFTimeInterval = 0
        var lastButtonChangeAt: CFTimeInterval = 0
    }

    /// Invoked on the main thread when batched movement deltas are ready: (dx, dy, buttonsBitmask).
    var onMouseMove: ((Double, Double, Int) -> Void)?

    /// Invoked on the main thread when a mouse button changes: (webButtonIndex, isDown, buttonsBitmask).
    var onMouseButton: ((Int, Bool, Int) -> Void)?

    /// Invoked on the main thread when batched scroll deltas are ready: (deltaX, deltaY).
    var onMouseScroll: ((Double, Double) -> Void)?

    /// Invoked on the main thread when a hardware mouse connects or disconnects.
    var onConnectionChanged: ((Bool, String?) -> Void)?

    private let stateLock = OSAllocatedUnfairLock(initialState: InputState())
    private var displayLink: CADisplayLink?
    private var connectedMice: [ObjectIdentifier: GCMouse] = [:]

    /// Multiplier converting GCMouse scroll cursor impulses to Web WheelEvent pixel deltas.
    private let scrollPixelMultiplier: Double = 24.0

    /// Warmup window after lock activation to discard OS cursor-recenter jump packets.
    private let postActivationWarmupSeconds: CFTimeInterval = 0.04

    /// Tighter spike-rejection window immediately surrounding a mouse button press/release
    /// (prevents iOS/AssistiveTouch/Bluetooth cursor-warp spikes on left click).
    private let buttonSpikeGuardSeconds: CFTimeInterval = 0.03

    /// Raw per-packet spike rejection threshold (points in a single poll interval).
    private let maxValidRawPacketDelta: Double = 260.0
    private let maxValidButtonWindowRawDelta: Double = 110.0

    /// Per-packet and per-frame clamps after sensitivity scaling.
    private let maxScaledPacketDelta: Double = 140.0
    private let maxScaledFrameDelta: Double = 220.0

    var isMouseConnected: Bool {
        GCMouse.current != nil || !GCMouse.mice().isEmpty
    }

    var connectedMouseName: String? {
        (GCMouse.current ?? GCMouse.mice().first)?.vendorName
    }

    override init() {
        super.init()
        setupNotifications()
        attachExistingMice()
        setupDisplayLink()
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        displayLink?.invalidate()
        displayLink = nil
        for mouse in connectedMice.values {
            detachHandlers(from: mouse)
        }
        connectedMice.removeAll()
    }

    // MARK: - Configuration & Activation

    func updateSettings(sensitivity: Double, invertY: Bool, invertScroll: Bool) {
        stateLock.withLock { state in
            state.sensitivity = sensitivity
            state.invertY = invertY
            state.invertScroll = invertScroll
        }
    }

    /// A held camera stick supplies pixels per second, even when no hardware mouse is connected.
    func setCameraVelocity(x: Double, y: Double) {
        stateLock.withLock { state in
            guard state.isActive else { return }
            if state.cameraX == 0 && state.cameraY == 0 {
                state.lastCameraFrame = CACurrentMediaTime()
            }
            state.cameraX = x
            state.cameraY = y
        }
    }

    func setActive(_ active: Bool) {
        let now = CACurrentMediaTime()
        let liveHardwareMask = active ? currentHardwareButtonsMask() : 0
        let heldButtonsToRelease: Int = stateLock.withLock { state in
            let previousMask = state.buttonsMask
            state.isActive = active
            state.pendingDX = 0
            state.pendingDY = 0
            state.pendingScrollX = 0
            state.pendingScrollY = 0
            if active {
                state.activatedAt = now
                state.buttonsMask = liveHardwareMask
                return 0
            } else {
                state.cameraX = 0
                state.cameraY = 0
                state.buttonsMask = 0
                return previousMask
            }
        }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.displayLink?.isPaused = !active

            // Cleanly release any buttons that were held down when pointer lock ended
            if !active && heldButtonsToRelease != 0 {
                var remaining = heldButtonsToRelease
                if (remaining & 1) != 0 {
                    remaining &= ~1
                    self.onMouseButton?(0, false, remaining)
                }
                if (remaining & 2) != 0 {
                    remaining &= ~2
                    self.onMouseButton?(2, false, remaining)
                }
                if (remaining & 4) != 0 {
                    remaining &= ~4
                    self.onMouseButton?(1, false, remaining)
                }
            }
        }
    }

    // MARK: - DisplayLink Batching

    private func setupDisplayLink() {
        let link = CADisplayLink(target: self, selector: #selector(handleDisplayLinkTick))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        }
        link.isPaused = true
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    @objc private func handleDisplayLinkTick(_ link: CADisplayLink) {
        let frameTime = link.targetTimestamp
        let snapshot: (dx: Double, dy: Double, sx: Double, sy: Double, buttons: Int, active: Bool) =
            stateLock.withLock { state in
                guard state.isActive else {
                    return (0, 0, 0, 0, 0, false)
                }
                // Cap long frames so resuming after a hitch never causes a camera jump.
                let elapsed = min(max(0, frameTime - state.lastCameraFrame), 1.0 / 30)
                state.lastCameraFrame = frameTime
                let result = (
                    Self.clamp(state.pendingDX + state.cameraX * elapsed, limit: self.maxScaledFrameDelta),
                    Self.clamp(state.pendingDY + state.cameraY * elapsed, limit: self.maxScaledFrameDelta),
                    state.pendingScrollX,
                    state.pendingScrollY,
                    state.buttonsMask,
                    true
                )
                state.pendingDX = 0
                state.pendingDY = 0
                state.pendingScrollX = 0
                state.pendingScrollY = 0
                return result
            }

        guard snapshot.active else { return }

        if abs(snapshot.dx) > 0.0001 || abs(snapshot.dy) > 0.0001 {
            onMouseMove?(snapshot.dx, snapshot.dy, snapshot.buttons)
        }
        if abs(snapshot.sx) > 0.0001 || abs(snapshot.sy) > 0.0001 {
            onMouseScroll?(snapshot.sx, snapshot.sy)
        }
    }

    // MARK: - GCMouse Discovery

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(mouseDidConnect(_:)),
            name: .GCMouseDidConnect,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(mouseDidDisconnect(_:)),
            name: .GCMouseDidDisconnect,
            object: nil
        )
    }

    private func attachExistingMice() {
        if let current = GCMouse.current {
            attachHandlers(to: current)
        }
        for mouse in GCMouse.mice() {
            attachHandlers(to: mouse)
        }
        notifyConnectionChanged()
    }

    @objc private func mouseDidConnect(_ notification: Notification) {
        if let mouse = notification.object as? GCMouse {
            attachHandlers(to: mouse)
        } else {
            attachExistingMice()
        }
        notifyConnectionChanged()
    }

    @objc private func mouseDidDisconnect(_ notification: Notification) {
        if let mouse = notification.object as? GCMouse {
            detachHandlers(from: mouse)
            connectedMice.removeValue(forKey: ObjectIdentifier(mouse))
        }
        notifyConnectionChanged()
    }

    private func notifyConnectionChanged() {
        let connected = isMouseConnected
        let name = connectedMouseName
        DispatchQueue.main.async { [weak self] in
            self?.onConnectionChanged?(connected, name)
        }
    }

    // MARK: - Input Handlers

    private func attachHandlers(to mouse: GCMouse) {
        let id = ObjectIdentifier(mouse)
        guard connectedMice[id] == nil else { return }
        connectedMice[id] = mouse

        guard let input = mouse.mouseInput else { return }

        input.mouseMovedHandler = { [weak self] _, deltaX, deltaY in
            guard let self else { return }
            let rawX = Double(deltaX)
            let rawY = Double(deltaY)
            guard rawX.isFinite && rawY.isFinite else { return }

            let now = CACurrentMediaTime()

            self.stateLock.withLock { state in
                guard state.isActive else { return }

                // Discard bogus OS recenter deltas right after pointer lock engages.
                if (now - state.activatedAt) < self.postActivationWarmupSeconds {
                    return
                }

                // Reject single-packet teleport spikes (common on iOS/Bluetooth right on click or wake).
                let nearButtonEvent = (now - state.lastButtonChangeAt) < self.buttonSpikeGuardSeconds
                let spikeLimit = nearButtonEvent ? self.maxValidButtonWindowRawDelta : self.maxValidRawPacketDelta
                if abs(rawX) > spikeLimit || abs(rawY) > spikeLimit {
                    return
                }

                // GCMouse uses positive-up for deltaY; web movementY uses positive-down.
                let yDirection = state.invertY ? 1.0 : -1.0
                let scaledX = Self.clamp(rawX * state.sensitivity, limit: self.maxScaledPacketDelta)
                let scaledY = Self.clamp(rawY * yDirection * state.sensitivity, limit: self.maxScaledPacketDelta)

                state.pendingDX += scaledX
                state.pendingDY += scaledY
            }
        }

        // Left button: web button = 0, bitmask = 1
        input.leftButton.pressedChangedHandler = { [weak self] _, _, pressed in
            self?.handleButton(webButton: 0, bit: 1, pressed: pressed)
        }

        // Right button: web button = 2, bitmask = 2
        input.rightButton?.pressedChangedHandler = { [weak self] _, _, pressed in
            self?.handleButton(webButton: 2, bit: 2, pressed: pressed)
        }

        // Middle button: web button = 1, bitmask = 4
        input.middleButton?.pressedChangedHandler = { [weak self] _, _, pressed in
            self?.handleButton(webButton: 1, bit: 4, pressed: pressed)
        }

        // Scroll wheel
        input.scroll.valueChangedHandler = { [weak self] _, xValue, yValue in
            guard let self else { return }
            let sx = Double(xValue)
            let sy = Double(yValue)
            guard sx.isFinite && sy.isFinite else { return }

            self.stateLock.withLock { state in
                guard state.isActive else { return }
                let sign = state.invertScroll ? -1.0 : 1.0
                // Web WheelEvent: positive deltaY scrolls down; GCMouse yValue is positive-up.
                state.pendingScrollX += sx * self.scrollPixelMultiplier * sign
                state.pendingScrollY += -sy * self.scrollPixelMultiplier * sign
            }
        }
    }

    private func detachHandlers(from mouse: GCMouse) {
        guard let input = mouse.mouseInput else { return }
        input.mouseMovedHandler = nil
        input.leftButton.pressedChangedHandler = nil
        input.rightButton?.pressedChangedHandler = nil
        input.middleButton?.pressedChangedHandler = nil
        input.scroll.valueChangedHandler = nil
    }

    private func handleButton(webButton: Int, bit: Int, pressed: Bool) {
        let now = CACurrentMediaTime()

        let payload: (dx: Double, dy: Double, prevButtons: Int, nextButtons: Int, shouldEmit: Bool) =
            stateLock.withLock { state in
                guard state.isActive else {
                    return (0, 0, 0, 0, false)
                }

                // Deduplicate repeated pressedChangedHandler callbacks for the same button state.
                let wasPressed = (state.buttonsMask & bit) != 0
                guard wasPressed != pressed else {
                    return (0, 0, state.buttonsMask, state.buttonsMask, false)
                }

                let prevButtons = state.buttonsMask
                if pressed {
                    state.buttonsMask |= bit
                } else {
                    state.buttonsMask &= ~bit
                }
                state.lastButtonChangeAt = now

                let dx = state.pendingDX
                let dy = state.pendingDY
                state.pendingDX = 0
                state.pendingDY = 0

                // Drop any suspiciously large pending delta right at the moment of button press.
                let safeDX = abs(dx) <= self.maxValidButtonWindowRawDelta ? dx : 0
                let safeDY = abs(dy) <= self.maxValidButtonWindowRawDelta ? dy : 0

                return (safeDX, safeDY, prevButtons, state.buttonsMask, true)
            }

        guard payload.shouldEmit else { return }

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            // Flush prior movement with the PREVIOUS buttons mask so games never see a drag-move before mousedown.
            if abs(payload.dx) > 0.0001 || abs(payload.dy) > 0.0001 {
                self.onMouseMove?(payload.dx, payload.dy, payload.prevButtons)
            }
            self.onMouseButton?(webButton, pressed, payload.nextButtons)
        }
    }

    private func currentHardwareButtonsMask() -> Int {
        var mask = 0
        for mouse in GCMouse.mice() {
            guard let input = mouse.mouseInput else { continue }
            if input.leftButton.isPressed { mask |= 1 }
            if input.rightButton?.isPressed == true { mask |= 2 }
            if input.middleButton?.isPressed == true { mask |= 4 }
        }
        return mask
    }

    private static func clamp(_ value: Double, limit: Double) -> Double {
        min(max(value, -limit), limit)
    }
}
