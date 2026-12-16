import UIKit

// MARK: - Model

struct TouchKey: Equatable {
    let key: String
    let code: String
    let keyCode: Int
    var location: Int = 0

    static func letter(_ character: Character) -> TouchKey {
        let upper = String(character).uppercased()
        let value = Int(upper.unicodeScalars.first?.value ?? 0)
        return TouchKey(key: String(character).lowercased(), code: "Key\(upper)", keyCode: value)
    }

    static let space = TouchKey(key: " ", code: "Space", keyCode: 32)
    static let shift = TouchKey(key: "Shift", code: "ShiftLeft", keyCode: 16, location: 1)
    static let arrowUp = TouchKey(key: "ArrowUp", code: "ArrowUp", keyCode: 38)
    static let arrowDown = TouchKey(key: "ArrowDown", code: "ArrowDown", keyCode: 40)
    static let arrowLeft = TouchKey(key: "ArrowLeft", code: "ArrowLeft", keyCode: 37)
    static let arrowRight = TouchKey(key: "ArrowRight", code: "ArrowRight", keyCode: 39)
}

struct DirectionKeys {
    let up: TouchKey
    let left: TouchKey
    let down: TouchKey
    let right: TouchKey

    static let wasd = DirectionKeys(up: .letter("w"), left: .letter("a"), down: .letter("s"), right: .letter("d"))
    static let arrows = DirectionKeys(up: .arrowUp, left: .arrowLeft, down: .arrowDown, right: .arrowRight)
}

enum TouchAction: Equatable {
    case key(TouchKey)
    /// DOM button index: 0 = left, 1 = middle, 2 = right.
    case mouse(Int)
}

/// `move` sticks follow the Movement Output setting; `aux` sticks keep their own keys (or the right gamepad stick).
enum StickRole { case move, aux }

enum StickAxis: Int { case left = 0, right = 1 }

enum TouchControlKind {
    case joystick(DirectionKeys, StickRole)
    case dPad(DirectionKeys, StickRole)
    case lookStick
    case button(title: String?, symbol: String?, action: TouchAction)
    case lookPad
}

struct TouchControlSpec {
    enum Corner { case bottomLeft, bottomRight }

    let kind: TouchControlKind
    let corner: Corner
    /// Distance from the safe-area corner to the control's center, in points at 1x size.
    let dx: CGFloat
    let dy: CGFloat
    let diameter: CGFloat

    static func button(
        _ title: String? = nil,
        symbol: String? = nil,
        _ action: TouchAction,
        _ corner: Corner,
        _ dx: CGFloat,
        _ dy: CGFloat,
        _ diameter: CGFloat
    ) -> TouchControlSpec {
        TouchControlSpec(
            kind: .button(title: title, symbol: symbol, action: action),
            corner: corner, dx: dx, dy: dy, diameter: diameter
        )
    }
}

enum TouchControlsLayout: String, CaseIterable, Identifiable {
    case shooter
    case moveAndLook
    case dualStick
    case dPad
    case joystickActions
    case driving

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .shooter: return "Shooter"
        case .moveAndLook: return "Move & Look"
        case .dualStick: return "Dual Stick"
        case .dPad: return "D-Pad & Buttons"
        case .joystickActions: return "Joystick & Actions"
        case .driving: return "Driving"
        }
    }

    var summary: String {
        switch self {
        case .shooter:
            return "WASD joystick, drag to look (while Mouse Locked), Fire, Aim, Jump, Reload, Sprint and Crouch."
        case .moveAndLook:
            return "Move with the blue stick. Hold the amber stick to turn the camera. Push farther to turn faster."
        case .dualStick:
            return "WASD joystick on one side, arrow-key joystick on the other, plus four action keys."
        case .dPad:
            return "Arrow-key D-pad with Space, Shift, Z and X buttons for platformers and arcade games."
        case .joystickActions:
            return "WASD joystick with Space, E and Shift buttons."
        case .driving:
            return "Steer with the arrow keys, Gas and Brake pedals, and a Space button."
        }
    }

    /// Buttons that can be reassigned in Settings; `index` is the control's position in `specs`.
    var remappableButtons: [(index: Int, title: String, defaultAction: TouchAction)] {
        specs.enumerated().compactMap { index, spec in
            guard case .button(let title, let symbol, let action) = spec.kind else { return nil }
            let name = title ?? (symbol == "chevron.left" ? "Left" : "Right")
            return (index, name, action)
        }
    }

    var specs: [TouchControlSpec] {
        typealias Spec = TouchControlSpec
        switch self {
        case .shooter:
            return [
                Spec(kind: .lookPad, corner: .bottomRight, dx: 0, dy: 0, diameter: 0),
                Spec(kind: .joystick(.wasd, .move), corner: .bottomLeft, dx: 110, dy: 110, diameter: 150),
                .button("Sprint", .key(.shift), .bottomLeft, 60, 235, 52),
                .button("Crouch", .key(.letter("c")), .bottomLeft, 140, 235, 52),
                .button("Fire", .mouse(0), .bottomRight, 75, 115, 86),
                .button("Aim", .mouse(2), .bottomRight, 175, 160, 58),
                .button("Jump", .key(.space), .bottomRight, 170, 62, 62),
                .button("Reload", .key(.letter("r")), .bottomRight, 75, 225, 52)
            ]
        case .moveAndLook:
            return [
                Spec(kind: .joystick(.wasd, .move), corner: .bottomLeft, dx: 110, dy: 110, diameter: 150),
                Spec(kind: .lookStick, corner: .bottomRight, dx: 110, dy: 110, diameter: 150),
                .button("Jump", .key(.space), .bottomLeft, 110, 232, 66),
                .button("Fire", .mouse(0), .bottomRight, 110, 232, 66)
            ]
        case .dualStick:
            return [
                Spec(kind: .joystick(.wasd, .move), corner: .bottomLeft, dx: 110, dy: 110, diameter: 150),
                Spec(kind: .joystick(.arrows, .aux), corner: .bottomRight, dx: 110, dy: 110, diameter: 150),
                .button("Shift", .key(.shift), .bottomLeft, 60, 235, 54),
                .button("Q", .key(.letter("q")), .bottomLeft, 140, 235, 54),
                .button("Space", .key(.space), .bottomRight, 60, 235, 54),
                .button("E", .key(.letter("e")), .bottomRight, 140, 235, 54)
            ]
        case .dPad:
            return [
                Spec(kind: .dPad(.arrows, .move), corner: .bottomLeft, dx: 110, dy: 110, diameter: 150),
                .button("Space", .key(.space), .bottomRight, 80, 120, 76),
                .button("Shift", .key(.shift), .bottomRight, 175, 70, 58),
                .button("Z", .key(.letter("z")), .bottomRight, 175, 170, 54),
                .button("X", .key(.letter("x")), .bottomRight, 80, 225, 54)
            ]
        case .joystickActions:
            return [
                Spec(kind: .joystick(.wasd, .move), corner: .bottomLeft, dx: 110, dy: 110, diameter: 150),
                .button("Space", .key(.space), .bottomRight, 80, 110, 80),
                .button("E", .key(.letter("e")), .bottomRight, 175, 70, 62),
                .button("Shift", .key(.shift), .bottomRight, 170, 170, 56)
            ]
        case .driving:
            return [
                .button(symbol: "chevron.left", .key(.arrowLeft), .bottomLeft, 65, 75, 84),
                .button(symbol: "chevron.right", .key(.arrowRight), .bottomLeft, 165, 75, 84),
                .button("Space", .key(.space), .bottomLeft, 115, 170, 56),
                .button("Gas", .key(.arrowUp), .bottomRight, 75, 160, 92),
                .button("Brake", .key(.arrowDown), .bottomRight, 75, 58, 72)
            ]
        }
    }
}

// MARK: - Overlay

/// Everything the overlay needs to build and draw itself; live-only fields avoid rebuilding the controls.
struct TouchControlsConfiguration: Equatable {
    var layout: TouchControlsLayout
    var appearance: GamepadAppearance
    var moveOutput: TouchMoveOutput
    var lookOutput: TouchLookOutput
    var actionOverrides: [Int: TouchAction]
    var scale: CGFloat
    var opacity: CGFloat
    var mirrored: Bool
    var haptics: Bool
    var positions: [String: [Double]]

    func needsRebuild(comparedTo other: TouchControlsConfiguration?) -> Bool {
        guard let other else { return true }
        return appearance != other.appearance || layout != other.layout
            || moveOutput != other.moveOutput
            || lookOutput != other.lookOutput
            || actionOverrides != other.actionOverrides
    }
}

/// Floating on-screen joysticks and buttons that feed the same key/mouse bridge as hardware input.
/// Touches outside the controls fall through to the web view.
final class TouchControlsOverlayView: UIView {

    var onKey: ((TouchKey, Bool) -> Void)?
    var onMouseButton: ((Int, Bool) -> Void)?
    var onLook: ((CGFloat, CGFloat) -> Void)?
    var onPositionChanged: ((Int, CGPoint) -> Void)?
    var onLookStick: ((TouchLookOutput, CGFloat, CGFloat) -> Void)?
    /// Analog stick position in -1...1 for gamepad output; (0, 0) means released.
    var onAxes: ((StickAxis, CGFloat, CGFloat) -> Void)?

    /// The look pad only captures touches while Mouse Lock is active, so game menus stay tappable before that.
    var isLookEnabled = false {
        didSet {
            guard isLookEnabled != oldValue else { return }
            lookPad?.isUserInteractionEnabled = isLookEnabled
            if !isLookEnabled { lookPad?.cancelTracking() }
        }
    }

    private var configuration: TouchControlsConfiguration?
    private var placedControls: [(spec: TouchControlSpec, view: UIView)] = []
    private var lookPad: LookPadView?
    private var draggingIndex: Int?
    private var dragStart = CGPoint.zero
    private var controlStart = CGPoint.zero
    private let haptics = UIImpactFeedbackGenerator(style: .light)

    private var mirrored: Bool { configuration?.mirrored ?? false }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isMultipleTouchEnabled = true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func configure(_ new: TouchControlsConfiguration) {
        let previous = configuration
        configuration = new
        alpha = new.opacity
        if previous?.scale != new.scale || previous?.mirrored != new.mirrored || previous?.positions != new.positions {
            setNeedsLayout()
        }
        if new.needsRebuild(comparedTo: previous) {
            rebuild(for: new)
        }
    }

    func releaseAll() {
        lookPad?.cancelTracking()
        for (_, view) in placedControls {
            (view as? ReleasableControl)?.releaseAll()
        }
    }

    // Only the controls capture touches; everything else reaches the game underneath.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let area = bounds.inset(by: safeAreaInsets)

        if let lookPad {
            let width = area.width * 0.65
            lookPad.frame = CGRect(
                x: mirrored ? area.minX : area.maxX - width,
                y: area.minY,
                width: width,
                height: area.height
            )
        }

        // Reduce outer padding before shrinking controls. Keep each group on its own half,
        // with space above for the toolbar, even at the largest size on a phone.
        let controls = placedControls.filter { $0.spec.diameter > 0 }
        guard !controls.isEmpty else { return }
        let footprint = controls.reduce(CGRect.null) { rect, item in
            let spec = item.spec
            let radius = spec.diameter / 2
            return rect.union(CGRect(x: spec.dx - radius, y: spec.dy - radius,
                                     width: spec.diameter, height: spec.diameter))
        }
        let halfWidth = max(0, area.width / 2 - 6)
        let height = max(0, area.height - 52)
        let scale = max(0, min(configuration?.scale ?? 1,
                               (halfWidth - 10) / footprint.width,
                               (height - 10) / footprint.height))
        let shiftX = max(0, footprint.maxX * scale - halfWidth)
        let shiftY = max(0, footprint.maxY * scale - height)
        for (index, item) in placedControls.enumerated() where item.spec.diameter > 0 {
            let spec = item.spec
            let view = item.view
            let size = spec.diameter * scale
            let fromLeft = (spec.corner == .bottomLeft) != mirrored
            let distance = spec.dx * scale - shiftX
            let centerX = fromLeft ? area.minX + distance : area.maxX - distance
            let centerY = area.maxY - spec.dy * scale + shiftY
            let saved = configuration?.positions[String(index)]
            let center = saved?.count == 2
                ? CGPoint(x: area.minX + CGFloat(saved![0]) * area.width,
                          y: area.minY + CGFloat(saved![1]) * area.height)
                : CGPoint(x: centerX, y: centerY)
            if draggingIndex != index {
                view.frame = CGRect(x: min(max(center.x, area.minX + size / 2), area.maxX - size / 2) - size / 2,
                                    y: min(max(center.y, area.minY + size / 2), area.maxY - size / 2) - size / 2,
                                    width: size, height: size)
            }
        }
    }

    @objc private func dragControl(_ gesture: UILongPressGestureRecognizer) {
        guard let control = gesture.view,
              let index = placedControls.firstIndex(where: { $0.view === control }),
              let area = Optional(bounds.inset(by: safeAreaInsets)),
              area.width > 0, area.height > 0 else { return }
        switch gesture.state {
        case .began:
            releaseAll()
            draggingIndex = index
            dragStart = gesture.location(in: self)
            controlStart = control.center
            control.layer.zPosition = 20
            control.transform = CGAffineTransform(scaleX: 1.08, y: 1.08)
            pulse(0.9)
        case .changed:
            guard draggingIndex == index else { return }
            let point = gesture.location(in: self)
            let radius = control.bounds.width / 2
            control.center = CGPoint(
                x: min(max(controlStart.x + point.x - dragStart.x, area.minX + radius), area.maxX - radius),
                y: min(max(controlStart.y + point.y - dragStart.y, area.minY + radius), area.maxY - radius)
            )
        case .ended:
            guard draggingIndex == index else { return }
            let position = CGPoint(x: (control.center.x - area.minX) / area.width,
                                   y: (control.center.y - area.minY) / area.height)
            draggingIndex = nil
            control.layer.zPosition = 0
            control.transform = .identity
            onPositionChanged?(index, position)
        case .cancelled, .failed:
            draggingIndex = nil
            control.layer.zPosition = 0
            control.transform = .identity
            setNeedsLayout()
        default: break
        }
    }

    private func pulse(_ intensity: CGFloat) {
        if configuration?.haptics == true {
            haptics.impactOccurred(intensity: intensity)
        }
    }

    /// Which keys and/or analog stick a direction control drives, given the Movement Output setting.
    private func outputs(for role: StickRole, keys: DirectionKeys, moveOutput: TouchMoveOutput) -> ([DirectionKeys], StickAxis?) {
        switch (role, moveOutput) {
        case (.aux, .gamepad): return ([], .right)
        case (.aux, _): return ([keys], nil)
        case (.move, .auto): return ([keys], nil)
        case (.move, .wasd): return ([.wasd], nil)
        case (.move, .arrows): return ([.arrows], nil)
        case (.move, .wasdAndArrows): return ([.wasd, .arrows], nil)
        case (.move, .gamepad): return ([], .left)
        }
    }

    private func rebuild(for configuration: TouchControlsConfiguration) {
        releaseAll()
        placedControls.forEach { $0.view.removeFromSuperview() }
        placedControls = []
        draggingIndex = nil
        lookPad = nil

        let emitKey: (TouchKey, Bool) -> Void = { [weak self] key, isDown in
            if isDown { self?.pulse(0.6) }
            self?.onKey?(key, isDown)
        }

        for (index, spec) in configuration.layout.specs.enumerated() {
            let view: UIView
            switch spec.kind {
            case .lookPad:
                let pad = LookPadView()
                pad.onLook = { [weak self] dx, dy in self?.onLook?(dx, dy) }
                pad.isUserInteractionEnabled = isLookEnabled
                lookPad = pad
                view = pad
            case .lookStick:
                view = DirectionalControlView(style: .camera, appearance: configuration.appearance, keySets: [], emitKey: emitKey) { [weak self] x, y in
                    self?.onLookStick?(configuration.lookOutput, x, y)
                }
            case .joystick(let keys, let role), .dPad(let keys, let role):
                var style = DirectionalControlView.Style.stick
                if case .dPad = spec.kind { style = .cross }
                let (keySets, axis) = outputs(for: role, keys: keys, moveOutput: configuration.moveOutput)
                view = DirectionalControlView(style: style, appearance: configuration.appearance, keySets: keySets, emitKey: emitKey) { [weak self] x, y in
                    if let axis { self?.onAxes?(axis, x, y) }
                }
            case .button(let title, let symbol, let defaultAction):
                var action = defaultAction
                var label = title
                var icon = symbol
                if let override = configuration.actionOverrides[index] {
                    action = override
                    label = TouchBinding.binding(withID: TouchBinding.id(for: override))?.displayName
                    icon = nil
                }
                view = TouchButtonView(title: label, symbol: icon, appearance: configuration.appearance) { [weak self] isDown in
                    if isDown { self?.pulse(0.8) }
                    switch action {
                    case .key(let key): self?.onKey?(key, isDown)
                    case .mouse(let button): self?.onMouseButton?(button, isDown)
                    }
                }
            }
            if !(view is LookPadView) {
                let hold = UILongPressGestureRecognizer(target: self, action: #selector(dragControl(_:)))
                hold.minimumPressDuration = 0.5
                hold.cancelsTouchesInView = true
                view.addGestureRecognizer(hold)
            }
            addSubview(view)
            placedControls.append((spec, view))
        }
        setNeedsLayout()
    }
}

// MARK: - Controls

private protocol ReleasableControl: AnyObject {
    func releaseAll()
}

enum GamepadAppearance: String, CaseIterable, Identifiable {
    case midnight, neon, classic
    var id: String { rawValue }
    var name: String {
        switch self {
        case .midnight: return "Midnight"
        case .neon: return "Neon"
        case .classic: return "Classic"
        }
    }
    var base: UIColor {
        switch self {
        case .midnight: return UIColor(red: 0.035, green: 0.065, blue: 0.13, alpha: 0.94)
        case .neon: return UIColor(red: 0.09, green: 0.035, blue: 0.17, alpha: 0.96)
        case .classic: return UIColor(red: 0.12, green: 0.14, blue: 0.18, alpha: 0.96)
        }
    }
    var fill: UIColor {
        switch self {
        case .midnight: return UIColor(red: 0.10, green: 0.16, blue: 0.26, alpha: 1)
        case .neon: return UIColor(red: 0.20, green: 0.10, blue: 0.30, alpha: 1)
        case .classic: return UIColor(red: 0.22, green: 0.25, blue: 0.30, alpha: 1)
        }
    }
    var movement: UIColor {
        switch self {
        case .midnight: return UIColor(red: 0.30, green: 0.82, blue: 1, alpha: 1)
        case .neon: return UIColor(red: 0.42, green: 1, blue: 0.65, alpha: 1)
        case .classic: return UIColor(red: 0.75, green: 0.82, blue: 0.94, alpha: 1)
        }
    }
    var camera: UIColor {
        switch self {
        case .midnight: return UIColor(red: 1, green: 0.72, blue: 0.27, alpha: 1)
        case .neon: return UIColor(red: 1, green: 0.40, blue: 0.82, alpha: 1)
        case .classic: return UIColor(red: 0.96, green: 0.72, blue: 0.42, alpha: 1)
        }
    }
    var action: UIColor { UIColor(red: 0.83, green: 0.90, blue: 1, alpha: 1) }
}

enum TouchControlStyle {
    static let base = UIColor(red: 0.035, green: 0.065, blue: 0.13, alpha: 0.94)
    static let fill = UIColor(red: 0.10, green: 0.16, blue: 0.26, alpha: 1)
    static let movement = UIColor(red: 0.30, green: 0.82, blue: 1, alpha: 1)
    static let camera = UIColor(red: 1, green: 0.72, blue: 0.27, alpha: 1)
    static let action = UIColor(red: 0.83, green: 0.90, blue: 1, alpha: 1)

    static func style(_ view: UIView, rim: UIColor) {
        view.layer.borderWidth = 2
        view.layer.borderColor = rim.cgColor
        view.layer.shadowColor = UIColor.black.cgColor
        view.layer.shadowOpacity = 0.82
        view.layer.shadowRadius = 4
        view.layer.shadowOffset = CGSize(width: 0, height: 2)
    }

    static func round(_ view: UIView) {
        view.layer.cornerRadius = view.bounds.width / 2
        view.layer.shadowPath = UIBezierPath(ovalIn: view.bounds).cgPath
    }
}

private final class TouchButtonView: UIView, ReleasableControl {

    private let onPress: (Bool) -> Void
    private let appearance: GamepadAppearance
    private let label = UILabel()
    private let iconView = UIImageView()
    private var isPressed = false

    init(title: String?, symbol: String?, appearance: GamepadAppearance, onPress: @escaping (Bool) -> Void) {
        self.onPress = onPress
        self.appearance = appearance
        super.init(frame: .zero)
        backgroundColor = appearance.fill
        TouchControlStyle.style(self, rim: appearance.action)
        accessibilityLabel = title ?? (symbol == "chevron.left" ? "Left" : "Right")
        accessibilityTraits = .button
        label.text = title
        label.textColor = .white
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.6
        addSubview(label)

        if let symbol {
            iconView.image = UIImage(systemName: symbol)
            iconView.tintColor = .white
            iconView.contentMode = .scaleAspectFit
            addSubview(iconView)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        TouchControlStyle.round(self)
        label.font = .systemFont(ofSize: max(12, bounds.width * 0.24), weight: .heavy)
        label.frame = bounds.insetBy(dx: bounds.width * 0.12, dy: 0)
        iconView.frame = bounds.insetBy(dx: bounds.width * 0.28, dy: bounds.width * 0.28)
    }

    func releaseAll() {
        setPressed(false)
    }

    private func setPressed(_ pressed: Bool) {
        guard pressed != isPressed else { return }
        isPressed = pressed
        backgroundColor = pressed ? appearance.movement : appearance.fill
        label.textColor = pressed ? appearance.base : .white
        iconView.tintColor = label.textColor
        layer.borderColor = (pressed ? UIColor.white : appearance.action).cgColor
        transform = pressed ? CGAffineTransform(scaleX: 0.93, y: 0.93) : .identity
        onPress(pressed)
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { setPressed(true) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { setPressed(false) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { setPressed(false) }
}

/// Analog-looking stick or cross-shaped D-pad that presses the four direction keys (diagonals press two).
private final class DirectionalControlView: UIView, ReleasableControl {

    enum Style { case stick, camera, cross }

    private enum Direction: String, CaseIterable { case up, left, down, right }

    private let style: Style
    private let appearance: GamepadAppearance
    private let keySets: [DirectionKeys]
    private let emitKey: (TouchKey, Bool) -> Void
    private let emitVector: (CGFloat, CGFloat) -> Void
    private let knob = UIView()
    private let glyph = UIImageView()
    private var accent: UIColor { style == .camera ? appearance.camera : appearance.movement }
    private var arrowViews: [Direction: UIImageView] = [:]
    private var held: Set<Direction> = []
    private var activeTouch: UITouch?

    init(
        style: Style,
        appearance: GamepadAppearance,
        keySets: [DirectionKeys],
        emitKey: @escaping (TouchKey, Bool) -> Void,
        emitVector: @escaping (CGFloat, CGFloat) -> Void
    ) {
        self.style = style
        self.appearance = appearance
        self.keySets = keySets
        self.emitKey = emitKey
        self.emitVector = emitVector
        super.init(frame: .zero)
        backgroundColor = appearance.base
        TouchControlStyle.style(self, rim: accent)
        for direction in Direction.allCases {
            let image = UIImage(systemName: "chevron.\(direction.rawValue)", withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
            let arrow = UIImageView(image: image)
            arrow.tintColor = .white
            arrow.contentMode = .scaleAspectFit
            addSubview(arrow)
            arrowViews[direction] = arrow
        }

        glyph.contentMode = .scaleAspectFit
        if style == .cross {
            glyph.image = UIImage(systemName: "plus", withConfiguration: UIImage.SymbolConfiguration(weight: .heavy))
            glyph.tintColor = accent
            addSubview(glyph)
        } else {
            knob.backgroundColor = accent
            TouchControlStyle.style(knob, rim: .white)
            knob.isUserInteractionEnabled = false
            glyph.image = UIImage(systemName: style == .camera ? "eye.fill" : "arrow.up.and.down.and.arrow.left.and.right",
                                  withConfiguration: UIImage.SymbolConfiguration(weight: .bold))
            glyph.tintColor = appearance.base
            knob.addSubview(glyph)
            addSubview(knob)
        }
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        TouchControlStyle.round(self)

        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        let icon = bounds.width * (style == .cross ? 0.21 : 0.105)
        let reach = bounds.width * (style == .cross ? 0.33 : 0.37)
        for (direction, view) in arrowViews {
            view.bounds = CGRect(x: 0, y: 0, width: icon, height: icon)
            switch direction {
            case .up: view.center = CGPoint(x: center.x, y: center.y - reach)
            case .down: view.center = CGPoint(x: center.x, y: center.y + reach)
            case .left: view.center = CGPoint(x: center.x - reach, y: center.y)
            case .right: view.center = CGPoint(x: center.x + reach, y: center.y)
            }
        }

        if style == .cross {
            glyph.frame = bounds.insetBy(dx: bounds.width * 0.39, dy: bounds.height * 0.39)
        } else {
            let size = bounds.width * 0.43
            knob.bounds = CGRect(x: 0, y: 0, width: size, height: size)
            TouchControlStyle.round(knob)
            glyph.frame = knob.bounds.insetBy(dx: size * 0.24, dy: size * 0.24)
            if activeTouch == nil { knob.center = center }
        }
    }

    func releaseAll() {
        activeTouch = nil
        apply([])
        emitVector(0, 0)
        recenterKnob()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil, let touch = touches.first else { return }
        activeTouch = touch
        update(for: touch)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        update(for: touch)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        releaseAll()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        releaseAll()
    }

    private func update(for touch: UITouch) {
        let location = touch.location(in: self)
        let radius = bounds.width / 2
        guard radius > 0 else { return }

        var offset = CGPoint(x: location.x - bounds.midX, y: location.y - bounds.midY)
        let length = hypot(offset.x, offset.y)
        let normalized = CGPoint(x: offset.x / radius, y: offset.y / radius)
        let threshold: CGFloat = style == .cross ? 0.26 : 0.32

        var next: Set<Direction> = []
        if length / radius > 0.18 {
            if normalized.x > threshold { next.insert(.right) }
            if normalized.x < -threshold { next.insert(.left) }
            if normalized.y > threshold { next.insert(.down) }
            if normalized.y < -threshold { next.insert(.up) }
        }
        apply(next)

        let travel = style == .cross ? radius * 0.8 : max(radius - knob.bounds.width / 2, 1)
        if style == .camera {
            // Radial dead zone with a progressive response for precise small movements.
            let amount = max(0, min(1, (length / travel - 0.12) / 0.88))
            let gain = amount * (0.35 + 0.65 * amount) / max(length, 1)
            emitVector(offset.x * gain, offset.y * gain)
        } else {
            let x = min(max(offset.x / travel, -1), 1)
            let y = min(max(offset.y / travel, -1), 1)
            if hypot(x, y) < 0.12 { emitVector(0, 0) } else { emitVector(x, y) }
        }

        if style != .cross {
            if length > travel, length > 0 {
                offset = CGPoint(x: offset.x / length * travel, y: offset.y / length * travel)
            }
            knob.center = CGPoint(x: bounds.midX + offset.x, y: bounds.midY + offset.y)
        }
    }

    private func apply(_ next: Set<Direction>) {
        for direction in Direction.allCases {
            let wasHeld = held.contains(direction)
            let isHeld = next.contains(direction)
            guard wasHeld != isHeld else { continue }
            for keys in keySets {
                emitKey(key(for: direction, in: keys), isHeld)
            }
            arrowViews[direction]?.tintColor = isHeld ? accent : .white
            arrowViews[direction]?.transform = isHeld ? CGAffineTransform(scaleX: 1.25, y: 1.25) : .identity
        }
        held = next
    }

    private func recenterKnob() {
        guard style != .cross else { return }
        UIView.animate(withDuration: 0.12) {
            self.knob.center = CGPoint(x: self.bounds.midX, y: self.bounds.midY)
        }
    }

    private func key(for direction: Direction, in keys: DirectionKeys) -> TouchKey {
        switch direction {
        case .up: return keys.up
        case .left: return keys.left
        case .down: return keys.down
        case .right: return keys.right
        }
    }
}

/// Invisible drag surface that turns finger movement into mouse-look deltas.
private final class LookPadView: UIView {

    var onLook: ((CGFloat, CGFloat) -> Void)?
    private var activeTouch: UITouch?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func cancelTracking() {
        activeTouch = nil
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard activeTouch == nil else { return }
        activeTouch = touches.first
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = activeTouch, touches.contains(touch) else { return }
        let current = touch.location(in: self)
        let previous = touch.previousLocation(in: self)
        onLook?(current.x - previous.x, current.y - previous.y)
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = activeTouch, touches.contains(touch) { activeTouch = nil }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let touch = activeTouch, touches.contains(touch) { activeTouch = nil }
    }
}
