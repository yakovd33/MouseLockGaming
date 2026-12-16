import Combine
import SwiftUI
import UIKit
import WebKit

/// Root view controller owning the WKWebView, native iOS/iPadOS Pointer Lock lifecycle,
/// Shift+Ctrl temporary cursor reveal, GCMouse hardware input forwarding,
/// Full Screen mode with clear Exit Full Screen controls, and Desktop/Mobile site switching.
final class GameBrowserViewController: UIViewController {

    // MARK: - Pointer Lock & System Chrome State

    private var isPointerLocked = false

    /// True while the user holds Shift+Ctrl during Pointer Lock to temporarily reveal the cursor.
    private var isShiftControlHeld = false
    private var isShowingGameControls = false
    private var isCursorTemporarilyRevealed: Bool {
        isPointerLocked && (isShiftControlHeld || isShowingGameControls)
    }

    /// True while a text field in the page has focus; game key forwarding is paused so typing works.
    private var isTextInputFocused = false
    /// Native pointer lock hides the OS cursor whenever locked AND not holding Shift+Ctrl.
    override var prefersPointerLocked: Bool {
        isPointerLocked && !isCursorTemporarilyRevealed
    }

    override var prefersHomeIndicatorAutoHidden: Bool {
        true
    }

    override var prefersStatusBarHidden: Bool {
        true
    }

    override var preferredScreenEdgesDeferringSystemGestures: UIRectEdge {
        (isPointerLocked || isFullscreenMode) ? .all : []
    }

    override var canBecomeFirstResponder: Bool {
        true
    }

    // MARK: - Keyboard Shortcuts

    override var keyCommands: [UIKeyCommand]? {
        var commands: [UIKeyCommand] = []

        let focusURL = UIKeyCommand(
            title: "Focus Address Bar",
            action: #selector(handleFocusURLShortcut),
            input: "l",
            modifierFlags: .command
        )
        focusURL.wantsPriorityOverSystemBehavior = true
        commands.append(focusURL)

        if !isShowingHome {
            let reload = UIKeyCommand(
                title: "Reload Page",
                action: #selector(handleReloadShortcut),
                input: "r",
                modifierFlags: .command
            )
            reload.wantsPriorityOverSystemBehavior = true
            commands.append(reload)

            let toggleFullscreen = UIKeyCommand(
                title: isFullscreenMode ? "Exit Full Screen" : "Enter Full Screen",
                action: #selector(handleToggleFullscreenShortcut),
                input: "f",
                modifierFlags: [.command, .shift]
            )
            toggleFullscreen.wantsPriorityOverSystemBehavior = true
            commands.append(toggleFullscreen)
        }

        // Only intercept Esc when pointer is locked so games can still use Esc for menus when unlocked.
        if isPointerLocked {
            let escapeUnlock = UIKeyCommand(
                title: "Unlock Mouse Pointer",
                action: #selector(handleEscapeShortcut),
                input: UIKeyCommand.inputEscape,
                modifierFlags: []
            )
            escapeUnlock.wantsPriorityOverSystemBehavior = true
            commands.append(escapeUnlock)
        }

        return commands
    }

    // MARK: - Core Components

    private let settings = AppSettings.shared
    private let bookmarkStore = BookmarkStore.shared
    private let mouseManager = MouseManager()
    private let keyboardManager = KeyboardManager()
    private let pointerLockBridge = PointerLockBridge()
    private var cancellables = Set<AnyCancellable>()

    private var webView: WKWebView!
    private let topBar = BrowserTopBarView()
    private let touchControls = TouchControlsOverlayView()
    private var touchMouseButtons = 0
    private var lastGamepadWanted = false
    private var homeHostingController: UIHostingController<HomeView>?

    private var webViewTopToBarConstraint: NSLayoutConstraint!
    private var webViewTopToSuperviewConstraint: NSLayoutConstraint!
    private var topBarTopConstraint: NSLayoutConstraint!

    private var isShowingHome = true

    /// Playtime tracking for the currently open game page.
    private var playSessionURL: String?
    private var playSessionStart: Date?
    private var isFullscreenMode = false
    private var isTopBarCurrentlyHidden = false
    private var hasLoadedAnyPage = false

    private var loadingProgressObservation: NSKeyValueObservation?
    private var isLoadingObservation: NSKeyValueObservation?
    private var urlObservation: NSKeyValueObservation?
    private var canGoBackObservation: NSKeyValueObservation?
    private var canGoForwardObservation: NSKeyValueObservation?

    private var hudDismissWorkItem: DispatchWorkItem?
    private var pillDimWorkItem: DispatchWorkItem?

    /// Floating top-center pill shown in Full Screen or when Pointer Lock hides the toolbar.
    /// Provides a clear "Exit Full Screen" button (or "Show Bar" when auto-hidden by lock).
    private lazy var exitFullscreenPill: UIButton = {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseBackgroundColor = UIColor(red: 0.08, green: 0.10, blue: 0.16, alpha: 0.86)
        config.baseForegroundColor = UIColor.white.withAlphaComponent(0.92)
        config.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 12, bottom: 5, trailing: 12)
        config.imagePadding = 6

        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.layer.borderColor = UIColor.white.withAlphaComponent(0.18).cgColor
        button.layer.borderWidth = 0.85
        button.layer.cornerRadius = 14
        button.clipsToBounds = true
        button.accessibilityLabel = "Exit Full Screen"
        button.addTarget(self, action: #selector(handleExitFullscreenOrRevealBar), for: .touchUpInside)
        return button
    }()

    private lazy var floatingGamepad: UIButton = {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.baseBackgroundColor = TouchControlStyle.base
        config.background.strokeColor = TouchControlStyle.action.withAlphaComponent(0.5)
        config.background.strokeWidth = 1
        config.contentInsets = .zero
        let button = UIButton(configuration: config)
        button.accessibilityLabel = "Game Controls"
        button.addTarget(self, action: #selector(presentGameControls), for: .touchUpInside)
        return button
    }()

    private lazy var floatingBar: UIStackView = {
        let stack = UIStackView(arrangedSubviews: [exitFullscreenPill, floatingGamepad])
        stack.translatesAutoresizingMaskIntoConstraints = false
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.isHidden = true
        return stack
    }()

    /// Brief non-interactive HUD banner showing pointer lock, Shift+Ctrl cursor reveal, and desktop mode notices.
    private let hudToastContainer: UIView = {
        let container = UIView()
        container.translatesAutoresizingMaskIntoConstraints = false
        container.backgroundColor = UIColor(red: 0.07, green: 0.09, blue: 0.14, alpha: 0.92)
        container.layer.cornerRadius = 18
        container.layer.borderWidth = 1
        container.layer.borderColor = UIColor(red: 0.25, green: 0.72, blue: 0.52, alpha: 0.65).cgColor
        container.clipsToBounds = true
        container.alpha = 0
        container.isUserInteractionEnabled = false
        return container
    }()

    private let hudToastLabel: UILabel = {
        let label = UILabel()
        label.translatesAutoresizingMaskIntoConstraints = false
        label.textColor = .white
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textAlignment = .center
        label.numberOfLines = 2
        return label
    }()

    // MARK: - Lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.055, green: 0.067, blue: 0.086, alpha: 1.0)

        setupPointerLockEngine()
        setupWebView()
        setupTouchControls()
        setupTopBarAndOverlays()
        setupHomeOverlay()
        setupObservers()
        bindSettings()

        // Ensure UIKit hides the pointer over the view whenever locked and not holding Shift+Ctrl.
        view.addInteraction(UIPointerInteraction(delegate: self))

        updateChromeState(animated: false)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        webView?.configuration.userContentController.removeScriptMessageHandler(
            forName: PointerLockBridge.messageHandlerName
        )
    }

    // MARK: - UIResponder Shift+Ctrl Fallback (for Simulator & UIKit key events)

    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        super.pressesBegan(presses, with: event)
        if let flags = event?.modifierFlags {
            let shiftCtrl = flags.contains(.shift) && flags.contains(.control)
            if shiftCtrl {
                handleShiftControlHeldChanged(true)
            }
        }
    }

    override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        super.pressesEnded(presses, with: event)
        if let flags = event?.modifierFlags {
            let shiftCtrl = flags.contains(.shift) && flags.contains(.control)
            if !shiftCtrl && isCursorTemporarilyRevealed {
                handleShiftControlHeldChanged(false)
            }
        }
    }

    override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        super.pressesCancelled(presses, with: event)
        if isCursorTemporarilyRevealed {
            handleShiftControlHeldChanged(false)
        }
    }

    // MARK: - Setup

    private func setupPointerLockEngine() {
        pointerLockBridge.delegate = self

        mouseManager.updateSettings(
            sensitivity: settings.mouseSensitivity,
            invertY: settings.invertY,
            invertScroll: settings.invertScroll
        )

        mouseManager.onMouseMove = { [weak self] dx, dy, buttons in
            guard let self, self.isPointerLocked, !self.isCursorTemporarilyRevealed else { return }
            self.pointerLockBridge.sendMouseMove(dx: dx, dy: dy, buttons: buttons | self.touchMouseButtons, in: self.webView)
        }

        mouseManager.onMouseButton = { [weak self] button, isDown, buttons in
            guard let self else { return }
            // Always allow button-release events (isDown == false) so held buttons cleanly release on unlock/peek.
            if isDown {
                guard self.isPointerLocked, !self.isCursorTemporarilyRevealed else { return }
            }
            self.pointerLockBridge.sendMouseButton(
                button: button,
                isDown: isDown,
                buttons: buttons,
                in: self.webView
            )
        }

        mouseManager.onMouseScroll = { [weak self] dx, dy in
            guard let self, self.isPointerLocked, !self.isCursorTemporarilyRevealed else { return }
            self.pointerLockBridge.sendMouseWheel(dx: dx, dy: dy, in: self.webView)
        }

        mouseManager.onConnectionChanged = { [weak self] connected, name in
            guard let self else { return }
            self.settings.isMouseConnected = connected
            self.settings.connectedMouseName = name
        }

        keyboardManager.onShiftControlChanged = { [weak self] isHeld in
            self?.handleShiftControlHeldChanged(isHeld)
        }

        keyboardManager.onKeyEvent = { [weak self] event in
            guard let self, !self.isShowingHome else { return }
            // Key-ups always pass through so keys held in the game are released cleanly.
            if event.isDown && (self.isShowingGameControls || self.isTextInputFocused || self.topBar.urlField.isFirstResponder || self.presentedViewController != nil) { return }
            self.pointerLockBridge.sendKeyEvent(event, in: self.webView)
        }

        keyboardManager.onConnectionChanged = { [weak self] connected in
            self?.settings.isKeyboardConnected = connected
            self?.applyKeyboardForwardingState()
        }

        settings.isMouseConnected = mouseManager.isMouseConnected
        settings.connectedMouseName = mouseManager.connectedMouseName
        settings.isKeyboardConnected = keyboardManager.isKeyboardConnected
    }

    private func setupWebView() {
        let contentController = WKUserContentController()
        contentController.add(pointerLockBridge, name: PointerLockBridge.messageHandlerName)
        for script in pointerLockBridge.makeUserScripts(forceDesktopInput: settings.forceDesktopInput) {
            contentController.addUserScript(script)
        }

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.defaultWebpagePreferences.preferredContentMode = settings.requestDesktopSite ? .desktop : .mobile
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.allowsAirPlayForMediaPlayback = true
        config.allowsPictureInPictureMediaPlayback = false

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.translatesAutoresizingMaskIntoConstraints = false
        wv.customUserAgent = settings.requestDesktopSite ? PointerLockBridge.desktopUserAgent : nil
        wv.navigationDelegate = self
        wv.uiDelegate = self
        wv.allowsBackForwardNavigationGestures = false
        wv.isOpaque = false
        wv.backgroundColor = UIColor(red: 0.055, green: 0.067, blue: 0.086, alpha: 1.0)
        wv.scrollView.backgroundColor = UIColor(red: 0.055, green: 0.067, blue: 0.086, alpha: 1.0)
        wv.scrollView.contentInsetAdjustmentBehavior = .never
        wv.isHidden = true

        self.webView = wv
        view.addSubview(wv)

        loadingProgressObservation = wv.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                self?.topBar.updateLoading(isLoading: webView.isLoading, progress: Float(webView.estimatedProgress))
            }
        }
        isLoadingObservation = wv.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                self?.topBar.updateLoading(isLoading: webView.isLoading, progress: Float(webView.estimatedProgress))
            }
        }
        urlObservation = wv.observe(\.url, options: [.new]) { [weak self] webView, _ in
            DispatchQueue.main.async {
                guard let self, !self.isShowingHome else { return }
                let currentURL = webView.url?.absoluteString ?? ""
                self.topBar.updateURLText(currentURL)
                self.refreshBookmarkState()
            }
        }
        canGoBackObservation = wv.observe(\.canGoBack, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshNavigationButtons() }
        }
        canGoForwardObservation = wv.observe(\.canGoForward, options: [.new]) { [weak self] _, _ in
            DispatchQueue.main.async { self?.refreshNavigationButtons() }
        }
    }

    private func setupTouchControls() {
        touchControls.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(touchControls, aboveSubview: webView)
        NSLayoutConstraint.activate([
            touchControls.topAnchor.constraint(equalTo: view.topAnchor),
            touchControls.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            touchControls.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            touchControls.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])

        touchControls.onKey = { [weak self] key, isDown in
            guard let self else { return }
            self.pointerLockBridge.sendTouchKey(key, isDown: isDown, in: self.webView)
        }

        touchControls.onMouseButton = { [weak self] button, isDown in
            guard let self else { return }
            // DOM `buttons` bitmask: left = 1, right = 2, middle = 4.
            let bit = [0: 1, 1: 4, 2: 2][button] ?? 1
            if isDown {
                self.touchMouseButtons |= bit
            } else {
                self.touchMouseButtons &= ~bit
            }
            self.pointerLockBridge.sendMouseButton(
                button: button,
                isDown: isDown,
                buttons: self.touchMouseButtons,
                in: self.webView
            )
        }

        touchControls.onLook = { [weak self] dx, dy in
            guard let self, self.isPointerLocked, !self.isCursorTemporarilyRevealed else { return }
            let gain = Double(self.settings.mouseSensitivity) * 1.5 * self.settings.touchLookSpeed
            let verticalSign = self.settings.invertY ? -1.0 : 1.0
            switch self.settings.touchLookOutput {
            case .mouse:
                self.pointerLockBridge.sendMouseMove(
                    dx: Double(dx) * gain,
                    dy: Double(dy) * gain * verticalSign,
                    buttons: self.touchMouseButtons,
                    in: self.webView
                )
            case .gamepadStick:
                self.pointerLockBridge.sendTouchLook(
                    dx: Double(dx) * gain,
                    dy: Double(dy) * gain * verticalSign,
                    in: self.webView
                )
            }
        }

        touchControls.onLookStick = { [weak self] output, x, y in
            guard let self else { return }
            let speed = self.settings.touchLookSpeed
            let vertical = Double(y) * (self.settings.invertY ? -1 : 1)
            switch output {
            case .mouse:
                if x != 0 || y != 0 {
                    guard !self.isShowingHome, !self.isCursorTemporarilyRevealed,
                          self.presentedViewController == nil else { return }
                    if !self.isPointerLocked {
                        self.setPointerLocked(true, notifyWeb: true, showToast: false, manual: true)
                    }
                }
                let rate = 900 * speed * self.settings.mouseSensitivity
                self.mouseManager.setCameraVelocity(x: Double(x) * rate, y: vertical * rate)
            case .gamepadStick:
                // A held right stick stays deflected until release, unlike a drag gesture.
                self.pointerLockBridge.sendTouchAxes(.right, x: Double(x) * speed, y: vertical * speed, in: self.webView)
            }
        }

        touchControls.onAxes = { [weak self] axis, x, y in
            guard let self else { return }
            self.pointerLockBridge.sendTouchAxes(axis, x: Double(x), y: Double(y), in: self.webView)
        }

        applyTouchControlsState()
    }

    private func setupTopBarAndOverlays() {
        topBar.translatesAutoresizingMaskIntoConstraints = false
        topBar.delegate = self
        topBar.updateDesktopMode(isDesktop: settings.requestDesktopSite)
        topBar.updateSensitivity(settings.mouseSensitivity)
        topBar.updateSearchEngine(settings.searchEngine)

        hudToastContainer.addSubview(hudToastLabel)

        view.addSubview(topBar)
        view.addSubview(floatingBar)
        view.addSubview(hudToastContainer)

        topBarTopConstraint = topBar.topAnchor.constraint(equalTo: view.topAnchor)
        webViewTopToBarConstraint = webView.topAnchor.constraint(equalTo: topBar.bottomAnchor)
        webViewTopToSuperviewConstraint = webView.topAnchor.constraint(equalTo: view.topAnchor)

        NSLayoutConstraint.activate([
            topBarTopConstraint,
            topBar.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            topBar.trailingAnchor.constraint(equalTo: view.trailingAnchor),

            webViewTopToBarConstraint,
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            floatingBar.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 6),
            floatingBar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            exitFullscreenPill.heightAnchor.constraint(equalToConstant: 32),
            floatingGamepad.widthAnchor.constraint(equalToConstant: 44),
            floatingGamepad.heightAnchor.constraint(equalToConstant: 36),

            hudToastContainer.topAnchor.constraint(equalTo: floatingBar.bottomAnchor, constant: 10),
            hudToastContainer.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            hudToastContainer.leadingAnchor.constraint(greaterThanOrEqualTo: view.safeAreaLayoutGuide.leadingAnchor, constant: 20),
            hudToastContainer.trailingAnchor.constraint(lessThanOrEqualTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -20),

            hudToastLabel.topAnchor.constraint(equalTo: hudToastContainer.topAnchor, constant: 8),
            hudToastLabel.bottomAnchor.constraint(equalTo: hudToastContainer.bottomAnchor, constant: -8),
            hudToastLabel.leadingAnchor.constraint(equalTo: hudToastContainer.leadingAnchor, constant: 16),
            hudToastLabel.trailingAnchor.constraint(equalTo: hudToastContainer.trailingAnchor, constant: -16)
        ])
    }

    private func setupHomeOverlay() {
        let homeView = HomeView(
            bookmarkStore: bookmarkStore,
            settings: settings,
            onSelectGame: { [weak self] item in
                self?.openURLString(item.urlString)
            },
            onOpenSettings: { [weak self] in
                self?.presentSettingsSheet()
            },
            onSubmitSearch: { [weak self] query in
                self?.openURLString(query)
            }
        )

        let hosting = UIHostingController(rootView: homeView)
        hosting.view.translatesAutoresizingMaskIntoConstraints = false
        hosting.view.backgroundColor = UIColor(red: 0.055, green: 0.067, blue: 0.086, alpha: 1.0)

        addChild(hosting)
        view.insertSubview(hosting.view, belowSubview: topBar)
        NSLayoutConstraint.activate([
            hosting.view.topAnchor.constraint(equalTo: topBar.bottomAnchor),
            hosting.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hosting.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            hosting.view.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
        hosting.didMove(toParent: self)
        self.homeHostingController = hosting
    }

    private func setupObservers() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handlePointerLockStateDidChange(_:)),
            name: UIPointerLockState.didChangeNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationWillResignActive),
            name: UIApplication.willResignActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleApplicationDidBecomeActive),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
    }

    private func bindSettings() {
        Publishers.CombineLatest3(
            settings.$mouseSensitivity,
            settings.$invertY,
            settings.$invertScroll
        )
        .receive(on: DispatchQueue.main)
        .sink { [weak self] sensitivity, invertY, invertScroll in
            self?.mouseManager.updateSettings(
                sensitivity: sensitivity,
                invertY: invertY,
                invertScroll: invertScroll
            )
            self?.topBar.updateSensitivity(sensitivity)
        }
        .store(in: &cancellables)

        settings.$requestDesktopSite
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] isDesktop in
                self?.applyDesktopSitePreference(isDesktop, showToast: true)
            }
            .store(in: &cancellables)

        settings.$forceDesktopInput
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] forceDesktop in
                self?.reinstallUserScripts(forceDesktopInput: forceDesktop)
            }
            .store(in: &cancellables)

        bookmarkStore.$bookmarks
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.refreshBookmarkState()
            }
            .store(in: &cancellables)

        settings.$searchEngine
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] engine in
                self?.topBar.updateSearchEngine(engine)
            }
            .store(in: &cancellables)

        settings.objectWillChange
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyTouchControlsState()
            }
            .store(in: &cancellables)

        settings.$virtualGamepadMode
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                self?.applyVirtualGamepadState()
            }
            .store(in: &cancellables)

        settings.$keyboardCompatibilityMode
            .dropFirst()
            .removeDuplicates()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.keyboardManager.releaseAllPressedKeys()
                DispatchQueue.main.async { [weak self] in
                    self?.applyKeyboardForwardingState()
                }
            }
            .store(in: &cancellables)
    }

    // MARK: - Input Mode Sync

    /// Enables WebKit key de-duplication only while the hardware keyboard is actually forwarded.
    private func applyKeyboardForwardingState() {
        guard let webView else { return }
        let enabled = settings.keyboardCompatibilityMode && keyboardManager.isKeyboardConnected && !isShowingHome
        pointerLockBridge.setNativeKeyboardEnabled(enabled, in: webView)
    }

    private func applyVirtualGamepadState() {
        guard let webView else { return }
        let wanted = (settings.virtualGamepadMode || settings.touchControlsNeedGamepad) && !isShowingHome
        lastGamepadWanted = wanted
        pointerLockBridge.setVirtualGamepadEnabled(wanted, in: webView)
    }

    private func applyTouchControlsState() {
            let visible = settings.touchControlsEnabled && !isShowingHome
            let host = isShowingHome ? nil : webView?.url?.host
            let layout = settings.touchLayout(forHost: host)
            touchControls.configure(
                TouchControlsConfiguration(
                    layout: layout,
                    appearance: settings.gamepadAppearance,
                    moveOutput: settings.touchMoveOutput,
                    lookOutput: settings.touchLookOutput,
                    actionOverrides: settings.touchActionOverrides(for: layout),
                    scale: CGFloat(settings.touchControlsScale),
                    opacity: CGFloat(settings.touchControlsOpacity),
                    mirrored: settings.touchControlsMirrored,
                    haptics: settings.touchHaptics,
                    positions: [:]
                )
            )
            if !visible {
                touchControls.releaseAll()
            }
            touchControls.isHidden = !visible
            touchControls.isLookEnabled = visible && isPointerLocked && !isCursorTemporarilyRevealed
            topBar.updateTouchControls(isEnabled: settings.touchControlsEnabled)
            var config = floatingGamepad.configuration
            config?.image = UIImage(systemName: visible ? "gamecontroller.fill" : "gamecontroller")
            config?.baseForegroundColor = visible ? TouchControlStyle.movement : .white
            floatingGamepad.configuration = config
            floatingGamepad.accessibilityValue = visible ? layout.displayName : "Off"

            let gamepadWanted = (settings.virtualGamepadMode || settings.touchControlsNeedGamepad) && !isShowingHome
            if gamepadWanted != lastGamepadWanted {
                applyVirtualGamepadState()
            }
        }
    // MARK: - Pointer Lock & Shift+Ctrl Cursor Reveal

    private func setPointerLocked(_ locked: Bool, notifyWeb: Bool, showToast: Bool = true, manual: Bool = false) {
        if locked && isShowingHome {
            return
        }

        let changed = (isPointerLocked != locked)
        isPointerLocked = locked

        if !locked {
            touchControls.releaseAll()
            isShiftControlHeld = false
            keyboardManager.reset()
        }

        // Update UIKit native pointer lock (hides OS cursor when locked) & edge gesture deferral
        setNeedsUpdateOfPrefersPointerLocked()
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()

        // Disable WKWebView scroll/pan gestures while locked so left-click hold never triggers scrolling or drag-select.
        let lockCaptured = locked && !isCursorTemporarilyRevealed
        webView.scrollView.isScrollEnabled = !lockCaptured
        webView.scrollView.panGestureRecognizer.isEnabled = !lockCaptured

        // Activate / deactivate hardware mouse delta capture
        mouseManager.setActive(lockCaptured)

        // Sync lock state & CSS cursor hiding back to JS
        if notifyWeb {
            pointerLockBridge.notifyLockState(locked, manual: manual, in: webView)
        } else {
            pointerLockBridge.setCursorHidden(lockCaptured, in: webView)
        }

        // Keep WebView focused for hardware keyboard (WASD, Space, Shift, R, etc.)
        if locked {
            topBar.urlField.resignFirstResponder()
            focusWebViewForKeyboardInput()
            if changed && showToast {
                showHUDToast(
                    text: "Mouse Locked (Cursor Hidden) • Hold Shift+Ctrl to show cursor • Esc to unlock",
                    accentColor: UIColor(red: 0.20, green: 0.78, blue: 0.54, alpha: 0.75),
                    duration: 3.6
                )
            }
        } else if changed {
            hideHUDToast()
        }

        topBar.updatePointerLock(isLocked: locked)
        updateChromeState(animated: true)
        applyTouchControlsState()
    }

    /// Temporarily reveals the cursor while holding Shift+Ctrl during Pointer Lock,
    /// then hides and re-locks the cursor seamlessly when released.
    private func handleShiftControlHeldChanged(_ isHeld: Bool) {
        guard isPointerLocked, isShiftControlHeld != isHeld else { return }
        isShiftControlHeld = isHeld
        if !isShowingGameControls { updateCursorReveal() }
    }

    private func updateCursorReveal() {
        let revealed = isCursorTemporarilyRevealed
        if revealed { touchControls.releaseAll() }
        applyTouchControlsState()
        // Toggle native OS cursor visibility, WKWebView scroll/pan, JS native-event guard & raw mouse capture
        setNeedsUpdateOfPrefersPointerLocked()
        webView.scrollView.isScrollEnabled = revealed
        webView.scrollView.panGestureRecognizer.isEnabled = revealed
        mouseManager.setActive(!revealed)
        pointerLockBridge.setCursorPeek(revealed, in: webView)

        if isShowingGameControls {
            hideHUDToast()
        } else if revealed {
            // Brighten floating exit pill so the user can click it easily while cursor is revealed
            pillDimWorkItem?.cancel()
            UIView.animate(withDuration: 0.15) {
                if !self.floatingBar.isHidden {
                    self.floatingBar.alpha = 0.96
                }
            }
            showHUDToast(
                text: "Cursor Visible — Release Shift+Ctrl to hide & resume lock",
                accentColor: UIColor(red: 0.39, green: 0.56, blue: 0.98, alpha: 0.85),
                duration: nil
            )
        } else {
            hideHUDToast()
            schedulePillDimmingIfNeeded()
            focusWebViewForKeyboardInput()
        }
    }

    @objc private func handlePointerLockStateDidChange(_ notification: Notification) {
        // Ignore OS unlock transitions caused intentionally by holding Shift+Ctrl to show cursor.
        guard !isCursorTemporarilyRevealed else { return }

        let osLocked = view.window?.windowScene?.pointerLockState?.isLocked ?? false
        if !osLocked && isPointerLocked {
            // OS unlocked the pointer (e.g. Esc key or multitasking): immediately sync back to JS.
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
    }

    @objc private func handleApplicationWillResignActive() {
        touchControls.releaseAll()
        isShiftControlHeld = false
        keyboardManager.reset()
        endPlaySession()
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
    }

    @objc private func handleApplicationDidBecomeActive() {
        if !isShowingHome, let url = webView.url?.absoluteString {
            beginPlaySession(urlString: url, countsAsLaunch: false)
        }
    }

    // MARK: - Play Session Tracking

    /// Starts timing playtime for the current page. Launch counting is skipped on resume.
    private func beginPlaySession(urlString: String, countsAsLaunch: Bool = true) {
        endPlaySession()
        playSessionURL = urlString
        playSessionStart = Date()
        if countsAsLaunch {
            PlayStatsStore.shared.recordLaunch(urlString: urlString)
        }
    }

    private func endPlaySession() {
        guard let urlString = playSessionURL, let start = playSessionStart else { return }
        PlayStatsStore.shared.recordPlaytime(urlString: urlString, seconds: Date().timeIntervalSince(start))
        playSessionURL = nil
        playSessionStart = nil
    }

    // MARK: - Navigation, Desktop Mode & Full Screen

    func openURLString(_ rawInput: String) {
        guard let url = resolveURL(from: rawInput) else { return }

        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }

        isShowingHome = false
        isFullscreenMode = false
        hasLoadedAnyPage = true
        applyTouchControlsState()
        beginPlaySession(urlString: url.absoluteString)

        homeHostingController?.view.isHidden = true
        webView.isHidden = false
        topBar.updateURLText(url.absoluteString)

        var request = URLRequest(url: url)
        request.cachePolicy = .useProtocolCachePolicy
        webView.load(request)

        refreshNavigationButtons()
        updateChromeState(animated: true)
        focusWebViewForKeyboardInput()
    }

    private func showHome() {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }

        isShowingHome = true
        isFullscreenMode = false
        applyTouchControlsState()
        endPlaySession()

        topBar.urlField.resignFirstResponder()
        topBar.updateURLText("")
        // Hiding the web view does not stop its audio, so unload the game document.
        webView.stopLoading()
        webView.loadHTMLString("", baseURL: nil)
        webView.isHidden = true
        homeHostingController?.view.isHidden = false

        refreshNavigationButtons()
        updateChromeState(animated: true)
    }

    private func setFullscreenMode(_ fullscreen: Bool) {
        guard !isShowingHome else { return }
        isFullscreenMode = fullscreen
        topBar.urlField.resignFirstResponder()
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        updateChromeState(animated: true)

        if fullscreen {
            focusWebViewForKeyboardInput()
        }
    }

    private func applyDesktopSitePreference(_ isDesktop: Bool, showToast: Bool) {
        topBar.updateDesktopMode(isDesktop: isDesktop)
        webView.configuration.defaultWebpagePreferences.preferredContentMode = isDesktop ? .desktop : .mobile
        webView.customUserAgent = isDesktop ? PointerLockBridge.desktopUserAgent : nil

        if hasLoadedAnyPage && !isShowingHome {
            webView.reload()
            if showToast {
                showHUDToast(
                    text: isDesktop ? "Desktop Version Requested" : "Mobile Version Requested",
                    accentColor: UIColor(red: 0.39, green: 0.56, blue: 0.98, alpha: 0.80),
                    duration: 2.0
                )
            }
        }
    }

    private func resolveURL(from input: String) -> URL? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        if let explicitURL = URL(string: trimmed),
           let scheme = explicitURL.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            return explicitURL
        }

        let looksLikeHost = (!trimmed.contains(" ") && trimmed.contains("."))
            || trimmed.lowercased().hasPrefix("localhost")

        if looksLikeHost, let httpsURL = URL(string: "https://\(trimmed)") {
            return httpsURL
        }

        return settings.searchEngine.searchURL(for: trimmed)
    }

    private func reinstallUserScripts(forceDesktopInput: Bool) {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        for script in pointerLockBridge.makeUserScripts(forceDesktopInput: forceDesktopInput) {
            controller.addUserScript(script)
        }
        if hasLoadedAnyPage && !isShowingHome {
            webView.reload()
        }
    }

    private func focusWebViewForKeyboardInput() {
        guard !isShowingHome, !isShowingGameControls, !topBar.urlField.isFirstResponder else { return }
        if !webView.isFirstResponder {
            webView.becomeFirstResponder()
        }
    }

    // MARK: - Chrome Visibility & HUD

    private func updateChromeState(animated: Bool) {
        let shouldHideTopBar = !isShowingHome && (isPointerLocked || isFullscreenMode)
        isTopBarCurrentlyHidden = shouldHideTopBar

        let barHeight = max(topBar.bounds.height, 56 + view.safeAreaInsets.top)
        topBarTopConstraint.constant = shouldHideTopBar ? -barHeight : 0

        if shouldHideTopBar {
            webViewTopToBarConstraint.isActive = false
            webViewTopToSuperviewConstraint.isActive = true
        } else {
            webViewTopToSuperviewConstraint.isActive = false
            webViewTopToBarConstraint.isActive = true
        }

        let showPill = shouldHideTopBar && !isShowingHome
        if showPill {
            floatingBar.isHidden = false
            updateExitPillAppearance()
        }

        let animations = {
            self.topBar.alpha = shouldHideTopBar ? 0 : 1
            self.floatingBar.alpha = showPill ? 0.92 : 0
            self.view.layoutIfNeeded()
        }

        let completion: (Bool) -> Void = { _ in
            guard showPill == self.isTopBarCurrentlyHidden else { return }
            if !showPill {
                self.floatingBar.isHidden = true
                self.pillDimWorkItem?.cancel()
            } else {
                self.schedulePillDimmingIfNeeded()
            }
        }

        if animated {
            UIView.animate(
                withDuration: 0.24,
                delay: 0,
                options: [.curveEaseInOut, .allowUserInteraction],
                animations: animations,
                completion: completion
            )
        } else {
            animations()
            completion(true)
        }

        refreshNavigationButtons()
    }

    private func updateExitPillAppearance() {
        var config = exitFullscreenPill.configuration ?? UIButton.Configuration.filled()
        if isFullscreenMode {
            config.image = UIImage(
                systemName: "arrow.down.right.and.arrow.up.left",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .bold)
            )
            config.title = "Exit Full Screen"
            config.baseForegroundColor = UIColor.white.withAlphaComponent(0.95)
            exitFullscreenPill.accessibilityLabel = "Exit Full Screen"
        } else {
            config.image = UIImage(
                systemName: "chevron.down",
                withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .bold)
            )
            config.title = isPointerLocked ? "Unlock & Show Bar" : "Show Bar"
            config.baseForegroundColor = isPointerLocked
                ? UIColor(red: 0.35, green: 0.94, blue: 0.68, alpha: 0.96)
                : UIColor.white.withAlphaComponent(0.88)
            exitFullscreenPill.accessibilityLabel = "Show Browser Toolbar"
        }

        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = .systemFont(ofSize: 11, weight: .semibold)
            return out
        }
        exitFullscreenPill.configuration = config
    }

    private func schedulePillDimmingIfNeeded() {
        pillDimWorkItem?.cancel()
        guard !floatingBar.isHidden, !isCursorTemporarilyRevealed else { return }

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, !self.floatingBar.isHidden, !self.isCursorTemporarilyRevealed else { return }
            UIView.animate(withDuration: 0.45) {
                self.floatingBar.alpha = 0.68
            }
        }
        pillDimWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0, execute: workItem)
    }

    private func refreshNavigationButtons() {
        topBar.updateNavigation(
            canGoBack: webView.canGoBack,
            canGoForward: webView.canGoForward,
            isShowingHome: isShowingHome
        )
        refreshBookmarkState()
    }

    private func refreshBookmarkState() {
        guard !isShowingHome, let currentURL = webView.url?.absoluteString, !currentURL.isEmpty else {
            topBar.updateBookmarkState(isBookmarked: false)
            return
        }
        topBar.updateBookmarkState(isBookmarked: bookmarkStore.isBookmarked(urlString: currentURL))
    }

    private func showHUDToast(text: String, accentColor: UIColor, duration: TimeInterval?) {
        hudDismissWorkItem?.cancel()
        hudToastLabel.text = text
        hudToastContainer.layer.borderColor = accentColor.cgColor

        UIView.animate(withDuration: 0.2) {
            self.hudToastContainer.alpha = 1
        }

        if let duration {
            let workItem = DispatchWorkItem { [weak self] in
                self?.hideHUDToast()
            }
            hudDismissWorkItem = workItem
            DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: workItem)
        }
    }

    private func hideHUDToast() {
        hudDismissWorkItem?.cancel()
        UIView.animate(withDuration: 0.2) {
            self.hudToastContainer.alpha = 0
        }
    }

    // MARK: - Actions & Keyboard Shortcuts

    @objc private func handleExitFullscreenOrRevealBar() {
        isFullscreenMode = false
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        } else {
            updateChromeState(animated: true)
        }
    }

    @objc private func handleFocusURLShortcut() {
        isFullscreenMode = false
        setNeedsUpdateOfScreenEdgesDeferringSystemGestures()
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        } else if isTopBarCurrentlyHidden {
            updateChromeState(animated: true)
        }
        DispatchQueue.main.async { [weak self] in
            self?.topBar.focusURLField()
        }
    }

    @objc private func handleReloadShortcut() {
        guard !isShowingHome else { return }
        webView.reload()
    }

    @objc private func handleToggleFullscreenShortcut() {
        guard !isShowingHome else { return }
        setFullscreenMode(!isFullscreenMode)
    }

    @objc private func handleEscapeShortcut() {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
    }

    private func presentBookmarkSheetForCurrentPage() {
        guard !isShowingHome,
              let currentURL = webView.url?.absoluteString,
              !currentURL.isEmpty else {
            return
        }

        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }

        let existing = bookmarkStore.bookmark(matching: currentURL)
        let defaultTitle = (webView.title?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
            ? (webView.title ?? "")
            : (webView.url?.host?.replacingOccurrences(of: "www.", with: "") ?? "")

        let sheet = AddBookmarkSheet(
            initialTitle: existing?.title ?? defaultTitle,
            initialURL: existing?.urlString ?? currentURL,
            initialSubtitle: existing?.subtitle ?? "",
            isEditing: existing != nil,
            onSave: { [weak self] title, rawURL, subtitle in
                guard let self else { return }
                if let existing {
                    self.bookmarkStore.updateBookmark(
                        id: existing.id,
                        title: title,
                        rawURL: rawURL,
                        subtitle: subtitle
                    )
                    self.showHUDToast(
                        text: "Bookmark Updated",
                        accentColor: UIColor(red: 0.98, green: 0.75, blue: 0.15, alpha: 0.85),
                        duration: 2.0
                    )
                } else {
                    self.bookmarkStore.addBookmark(title: title, rawURL: rawURL, subtitle: subtitle)
                    self.showHUDToast(
                        text: "Saved to Custom URLs",
                        accentColor: UIColor(red: 0.98, green: 0.75, blue: 0.15, alpha: 0.85),
                        duration: 2.0
                    )
                }
            },
            onDelete: existing.map { item in
                { [weak self] in
                    self?.bookmarkStore.deleteBookmark(id: item.id)
                    self?.showHUDToast(
                        text: "Removed from Bookmarks",
                        accentColor: UIColor.white.withAlphaComponent(0.35),
                        duration: 2.0
                    )
                }
            }
        )

        let hosting = UIHostingController(rootView: sheet)
        hosting.modalPresentationStyle = .pageSheet
        if let presentation = hosting.sheetPresentationController {
            presentation.detents = [.medium()]
            presentation.prefersGrabberVisible = true
        }
        hosting.overrideUserInterfaceStyle = .dark
        present(hosting, animated: true)
    }

    @objc private func presentGameControls() {
        guard !isShowingHome, !isShowingGameControls, presentedViewController == nil else { return }
        topBar.urlField.resignFirstResponder()
        touchControls.releaseAll()
        keyboardManager.releaseAllPressedKeys()
        isShowingGameControls = true
        if isPointerLocked { updateCursorReveal() }

        let controls = SettingsView(
            settings: settings,
            isBrowsing: true,
            gameControlsOnly: true,
            siteHost: webView.url?.host
        )
        .onDisappear { [weak self] in
            guard let self else { return }
            self.isShowingGameControls = false
            if self.isPointerLocked { self.updateCursorReveal() }
            self.focusWebViewForKeyboardInput()
        }
        let hosting = UIHostingController(rootView: controls)
        hosting.modalPresentationStyle = .pageSheet
        hosting.sheetPresentationController?.detents = [.medium(), .large()]
        hosting.sheetPresentationController?.selectedDetentIdentifier = .large
        hosting.sheetPresentationController?.prefersGrabberVisible = true
        hosting.overrideUserInterfaceStyle = .dark
        present(hosting, animated: true)
    }

    private func presentSettingsSheet() {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
        let settingsView = SettingsView(
            settings: settings,
            isBrowsing: !isShowingHome,
            siteHost: isShowingHome ? nil : webView.url?.host,
            isFullscreen: isFullscreenMode,
            onToggleFullscreen: { [weak self] in
                guard let self else { return }
                self.setFullscreenMode(!self.isFullscreenMode)
            }
        )
        let hosting = UIHostingController(rootView: settingsView)
        hosting.modalPresentationStyle = .formSheet
        hosting.overrideUserInterfaceStyle = .dark
        present(hosting, animated: true)
    }
}

// MARK: - UIPointerInteractionDelegate

extension GameBrowserViewController: UIPointerInteractionDelegate {

    func pointerInteraction(
        _ interaction: UIPointerInteraction,
        styleFor region: UIPointerRegion
    ) -> UIPointerStyle? {
        if isPointerLocked && !isCursorTemporarilyRevealed {
            return UIPointerStyle.hidden()
        }
        return nil
    }
}

// MARK: - PointerLockBridgeDelegate

extension GameBrowserViewController: PointerLockBridgeDelegate {

    func pointerLockBridgeDidRequestLock(from frame: WKFrameInfo) {
        DispatchQueue.main.async { [weak self] in
            guard let self, !self.isShowingHome else { return }
            self.pointerLockBridge.setTargetFrame(frame)
            self.setPointerLocked(true, notifyWeb: true)
        }
    }

    func pointerLockBridgeDidRequestUnlock(from frame: WKFrameInfo) {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.setPointerLocked(false, notifyWeb: true, showToast: false)
        }
    }

    func pointerLockBridgeDidFocusFrame(_ frame: WKFrameInfo) {
        applyKeyboardForwardingState()
        applyVirtualGamepadState()
    }

    func pointerLockBridgeDidChangeTextInputFocus(_ isFocused: Bool) {
        isTextInputFocused = isFocused
        // Release held game keys so they don't stay stuck when the user starts typing.
        if isFocused {
            keyboardManager.releaseAllPressedKeys()
        }
    }
}

// MARK: - BrowserTopBarDelegate

extension GameBrowserViewController: BrowserTopBarDelegate {

    func topBarDidTapHome(_ topBar: BrowserTopBarView) {
        showHome()
    }

    func topBarDidTapBack(_ topBar: BrowserTopBarView) {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func topBarDidTapForward(_ topBar: BrowserTopBarView) {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func topBarDidTapReloadOrStop(_ topBar: BrowserTopBarView) {
        if webView.isLoading {
            webView.stopLoading()
        } else {
            webView.reload()
        }
    }

    func topBar(_ topBar: BrowserTopBarView, didSubmitInput text: String) {
        openURLString(text)
    }

    func topBarDidTapBookmark(_ topBar: BrowserTopBarView) {
        presentBookmarkSheetForCurrentPage()
    }

    func topBarDidTapPointerLockToggle(_ topBar: BrowserTopBarView) {
        guard !isShowingHome else { return }
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        } else {
            // Manual lock fallback targets main frame (JS polyfill selects largest canvas)
            pointerLockBridge.clearTargetFrame()
            setPointerLocked(true, notifyWeb: true, manual: true)
        }
    }

    func topBarDidTapDesktopModeToggle(_ topBar: BrowserTopBarView) {
        settings.requestDesktopSite.toggle()
    }

    func topBarDidTapTouchControls(_ topBar: BrowserTopBarView) {
        presentGameControls()
    }

    func topBarDidTapFullscreen(_ topBar: BrowserTopBarView) {
        setFullscreenMode(true)
    }

    func topBarDidTapSettings(_ topBar: BrowserTopBarView) {
        presentSettingsSheet()
    }

    func topBar(_ topBar: BrowserTopBarView, didSelectSearchEngine engine: SearchEngine) {
        settings.searchEngine = engine
    }

    func topBarDidEndEditingURL(_ topBar: BrowserTopBarView) {
        focusWebViewForKeyboardInput()
    }
}

// MARK: - WKNavigationDelegate

extension GameBrowserViewController: WKNavigationDelegate {

    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        preferences.preferredContentMode = settings.requestDesktopSite ? .desktop : .mobile
        preferences.allowsContentJavaScript = true
        decisionHandler(.allow, preferences)
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
        touchControls.releaseAll()
        pointerLockBridge.clearAllFrames()
        isTextInputFocused = false
        refreshNavigationButtons()
        applyTouchControlsState()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        refreshNavigationButtons()
        // Polyfill state is per-document, so re-apply input modes after every load.
        applyKeyboardForwardingState()
        applyVirtualGamepadState()
        if !isShowingHome {
            topBar.updateURLText(webView.url?.absoluteString ?? "")
            focusWebViewForKeyboardInput()
        }
    }
}

// MARK: - WKUIDelegate

extension GameBrowserViewController: WKUIDelegate {

    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            webView.load(URLRequest(url: url))
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler() })
        present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in completionHandler(true) })
        present(alert, animated: true)
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        if isPointerLocked {
            setPointerLocked(false, notifyWeb: true, showToast: false)
        }
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
            completionHandler(alert.textFields?.first?.text)
        })
        present(alert, animated: true)
    }
}
