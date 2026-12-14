import UIKit

protocol BrowserTopBarDelegate: AnyObject {
    func topBarDidTapHome(_ topBar: BrowserTopBarView)
    func topBarDidTapBack(_ topBar: BrowserTopBarView)
    func topBarDidTapForward(_ topBar: BrowserTopBarView)
    func topBarDidTapReloadOrStop(_ topBar: BrowserTopBarView)
    func topBar(_ topBar: BrowserTopBarView, didSubmitInput text: String)
    func topBarDidTapBookmark(_ topBar: BrowserTopBarView)
    func topBarDidTapPointerLockToggle(_ topBar: BrowserTopBarView)
    func topBarDidTapDesktopModeToggle(_ topBar: BrowserTopBarView)
    func topBarDidTapFullscreen(_ topBar: BrowserTopBarView)
    func topBarDidTapSettings(_ topBar: BrowserTopBarView)
    func topBarDidEndEditingURL(_ topBar: BrowserTopBarView)
}

/// Sleek, collapsible dark gaming browser toolbar with navigation controls,
/// URL/search bar, live Pointer Lock status/toggle, Desktop/Mobile site toggle,
/// Full Screen toggle, live sensitivity pill (iPad), and Settings button.
final class BrowserTopBarView: UIView, UITextFieldDelegate {

    weak var delegate: BrowserTopBarDelegate?

    private let blurView: UIVisualEffectView = {
        let effect = UIBlurEffect(style: .systemChromeMaterialDark)
        let view = UIVisualEffectView(effect: effect)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let tintOverlay: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor(red: 0.06, green: 0.075, blue: 0.11, alpha: 0.80)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let bottomHairline: UIView = {
        let view = UIView()
        view.backgroundColor = UIColor.white.withAlphaComponent(0.09)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    private let progressBar: UIProgressView = {
        let bar = UIProgressView(progressViewStyle: .bar)
        bar.trackTintColor = .clear
        bar.progressTintColor = UIColor(red: 0.39, green: 0.52, blue: 0.97, alpha: 1.0)
        bar.alpha = 0
        bar.translatesAutoresizingMaskIntoConstraints = false
        return bar
    }()

    private let contentStack: UIStackView = {
        let stack = UIStackView()
        stack.axis = .horizontal
        stack.alignment = .center
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        return stack
    }()

    private lazy var homeButton = makeIconButton(
        symbol: "house.fill",
        accessibilityLabel: "Home",
        action: #selector(handleHome)
    )

    private lazy var backButton = makeIconButton(
        symbol: "chevron.left",
        accessibilityLabel: "Back",
        action: #selector(handleBack)
    )

    private lazy var forwardButton = makeIconButton(
        symbol: "chevron.right",
        accessibilityLabel: "Forward",
        action: #selector(handleForward)
    )

    private lazy var reloadButton = makeIconButton(
        symbol: "arrow.clockwise",
        accessibilityLabel: "Reload",
        action: #selector(handleReload)
    )

    private lazy var desktopModeButton = makeIconButton(
        symbol: "desktopcomputer",
        accessibilityLabel: "Request Desktop Site",
        action: #selector(handleDesktopMode)
    )

    private lazy var fullscreenButton = makeIconButton(
        symbol: "arrow.up.left.and.arrow.down.right",
        accessibilityLabel: "Enter Full Screen",
        action: #selector(handleFullscreen)
    )

    private lazy var sensitivityBadgeButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 5, leading: 9, bottom: 5, trailing: 9)
        config.imagePadding = 4
        config.baseBackgroundColor = UIColor.white.withAlphaComponent(0.09)
        config.baseForegroundColor = UIColor.white.withAlphaComponent(0.88)
        config.image = UIImage(
            systemName: "computermouse.fill",
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        )

        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.addTarget(self, action: #selector(handleSettings), for: .touchUpInside)
        button.accessibilityLabel = "Adjust Mouse Sensitivity"
        return button
    }()

    private lazy var settingsButton = makeIconButton(
        symbol: "gearshape.fill",
        accessibilityLabel: "Settings",
        action: #selector(handleSettings)
    )

    private lazy var pointerLockButton: UIButton = {
        var config = UIButton.Configuration.filled()
        config.cornerStyle = .capsule
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 10, bottom: 6, trailing: 10)
        config.imagePadding = 5
        config.baseBackgroundColor = UIColor.white.withAlphaComponent(0.10)
        config.baseForegroundColor = UIColor.white.withAlphaComponent(0.9)
        config.preferredSymbolConfigurationForImage = UIImage.SymbolConfiguration(pointSize: 12, weight: .semibold)

        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.setContentHuggingPriority(.required, for: .horizontal)
        button.setContentCompressionResistancePriority(.required, for: .horizontal)
        button.addTarget(self, action: #selector(handlePointerLock), for: .touchUpInside)
        button.accessibilityLabel = "Toggle Pointer Lock"
        return button
    }()

    private lazy var bookmarkButton: UIButton = {
        let button = UIButton(type: .system)
        button.frame = CGRect(x: 0, y: 0, width: 34, height: 34)
        button.addTarget(self, action: #selector(handleBookmark), for: .touchUpInside)
        button.accessibilityLabel = "Add Page to Bookmarks"
        return button
    }()

    let urlField: UITextField = {
        let field = UITextField()
        field.translatesAutoresizingMaskIntoConstraints = false
        field.backgroundColor = UIColor.white.withAlphaComponent(0.08)
        field.textColor = .white
        field.tintColor = UIColor(red: 0.45, green: 0.58, blue: 1.0, alpha: 1.0)
        field.font = .systemFont(ofSize: 14, weight: .medium)
        field.attributedPlaceholder = NSAttributedString(
            string: "Search or enter game URL",
            attributes: [.foregroundColor: UIColor.white.withAlphaComponent(0.42)]
        )
        field.layer.cornerRadius = 10
        field.layer.borderWidth = 1
        field.layer.borderColor = UIColor.white.withAlphaComponent(0.10).cgColor
        field.autocapitalizationType = .none
        field.autocorrectionType = .no
        field.spellCheckingType = .no
        field.keyboardType = .webSearch
        field.returnKeyType = .go
        field.clearButtonMode = .whileEditing
        field.leftView = UIView(frame: CGRect(x: 0, y: 0, width: 10, height: 1))
        field.leftViewMode = .always
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return field
    }()

    private var isShowingHome: Bool = true
    private var isLockedState: Bool = false
    private var isLoadingState: Bool = false
    private var isDesktopModeState: Bool = true
    private var isBookmarkedState: Bool = false
    private var sensitivityValue: Double = 1.0

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupView()
        updatePointerLockButton()
        updateDesktopModeButton()
        updateBookmarkButton()
        updateSensitivityBadge()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.horizontalSizeClass != traitCollection.horizontalSizeClass {
            updatePointerLockButton()
            updateCompactVisibility()
        }
    }

    // MARK: - Setup

    private func setupView() {
        backgroundColor = .clear
        urlField.delegate = self
        urlField.rightView = bookmarkButton
        urlField.rightViewMode = .never

        addSubview(blurView)
        addSubview(tintOverlay)
        addSubview(contentStack)
        addSubview(bottomHairline)
        addSubview(progressBar)

        [
            homeButton,
            backButton,
            forwardButton,
            reloadButton,
            urlField,
            pointerLockButton,
            desktopModeButton,
            fullscreenButton,
            sensitivityBadgeButton,
            settingsButton
        ].forEach { contentStack.addArrangedSubview($0) }

        NSLayoutConstraint.activate([
            blurView.topAnchor.constraint(equalTo: topAnchor),
            blurView.leadingAnchor.constraint(equalTo: leadingAnchor),
            blurView.trailingAnchor.constraint(equalTo: trailingAnchor),
            blurView.bottomAnchor.constraint(equalTo: bottomAnchor),

            tintOverlay.topAnchor.constraint(equalTo: topAnchor),
            tintOverlay.leadingAnchor.constraint(equalTo: leadingAnchor),
            tintOverlay.trailingAnchor.constraint(equalTo: trailingAnchor),
            tintOverlay.bottomAnchor.constraint(equalTo: bottomAnchor),

            contentStack.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 6),
            contentStack.leadingAnchor.constraint(equalTo: safeAreaLayoutGuide.leadingAnchor, constant: 10),
            contentStack.trailingAnchor.constraint(equalTo: safeAreaLayoutGuide.trailingAnchor, constant: -10),
            contentStack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8),

            urlField.heightAnchor.constraint(equalToConstant: 36),
            pointerLockButton.heightAnchor.constraint(equalToConstant: 34),
            sensitivityBadgeButton.heightAnchor.constraint(equalToConstant: 32),

            bottomHairline.leadingAnchor.constraint(equalTo: leadingAnchor),
            bottomHairline.trailingAnchor.constraint(equalTo: trailingAnchor),
            bottomHairline.bottomAnchor.constraint(equalTo: bottomAnchor),
            bottomHairline.heightAnchor.constraint(equalToConstant: 1.0 / UIScreen.main.scale),

            progressBar.leadingAnchor.constraint(equalTo: leadingAnchor),
            progressBar.trailingAnchor.constraint(equalTo: trailingAnchor),
            progressBar.bottomAnchor.constraint(equalTo: bottomAnchor),
            progressBar.heightAnchor.constraint(equalToConstant: 2)
        ])

        updateCompactVisibility()
    }

    private func makeIconButton(symbol: String, accessibilityLabel: String, action: Selector) -> UIButton {
        var config = UIButton.Configuration.plain()
        config.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        config.baseForegroundColor = UIColor.white.withAlphaComponent(0.9)
        config.contentInsets = NSDirectionalEdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6)

        let button = UIButton(configuration: config)
        button.translatesAutoresizingMaskIntoConstraints = false
        button.widthAnchor.constraint(equalToConstant: 34).isActive = true
        button.heightAnchor.constraint(equalToConstant: 34).isActive = true
        button.addTarget(self, action: action, for: .touchUpInside)
        button.accessibilityLabel = accessibilityLabel
        return button
    }

    private func updateCompactVisibility() {
        let isCompact = traitCollection.horizontalSizeClass == .compact
        sensitivityBadgeButton.isHidden = isCompact
    }

    // MARK: - Public Updates

    func updateNavigation(canGoBack: Bool, canGoForward: Bool, isShowingHome: Bool) {
        self.isShowingHome = isShowingHome
        backButton.isEnabled = !isShowingHome && canGoBack
        forwardButton.isEnabled = !isShowingHome && canGoForward
        reloadButton.isEnabled = !isShowingHome
        fullscreenButton.isHidden = isShowingHome
        pointerLockButton.isHidden = isShowingHome
        desktopModeButton.isHidden = isShowingHome
        urlField.rightViewMode = isShowingHome ? .never : .unlessEditing

        backButton.alpha = backButton.isEnabled ? 1.0 : 0.35
        forwardButton.alpha = forwardButton.isEnabled ? 1.0 : 0.35
        reloadButton.alpha = reloadButton.isEnabled ? 1.0 : 0.35

        var homeConfig = homeButton.configuration
        homeConfig?.baseForegroundColor = isShowingHome
            ? UIColor(red: 0.45, green: 0.60, blue: 1.0, alpha: 1.0)
            : UIColor.white.withAlphaComponent(0.9)
        homeButton.configuration = homeConfig
    }

    func updateURLText(_ text: String) {
        guard !urlField.isFirstResponder else { return }
        urlField.text = text
    }

    func updateLoading(isLoading: Bool, progress: Float) {
        self.isLoadingState = isLoading
        let symbolName = isLoading ? "xmark" : "arrow.clockwise"
        var config = reloadButton.configuration
        config?.image = UIImage(
            systemName: symbolName,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        reloadButton.configuration = config

        if isLoading {
            progressBar.alpha = 1
            progressBar.setProgress(max(progress, 0.08), animated: true)
        } else {
            progressBar.setProgress(1.0, animated: true)
            UIView.animate(withDuration: 0.25, delay: 0.15) {
                self.progressBar.alpha = 0
            } completion: { _ in
                if !self.isLoadingState {
                    self.progressBar.progress = 0
                }
            }
        }
    }

    func updatePointerLock(isLocked: Bool) {
        isLockedState = isLocked
        updatePointerLockButton()
    }

    func updateDesktopMode(isDesktop: Bool) {
        isDesktopModeState = isDesktop
        updateDesktopModeButton()
    }

    func updateBookmarkState(isBookmarked: Bool) {
        isBookmarkedState = isBookmarked
        updateBookmarkButton()
    }

    func updateSensitivity(_ sensitivity: Double) {
        sensitivityValue = sensitivity
        updateSensitivityBadge()
    }

    func focusURLField() {
        urlField.becomeFirstResponder()
        urlField.selectAll(nil)
    }

    private func updateDesktopModeButton() {
        var config = desktopModeButton.configuration
        let symbol = isDesktopModeState ? "desktopcomputer" : "iphone"
        config?.image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
        )
        config?.baseForegroundColor = isDesktopModeState
            ? UIColor(red: 0.45, green: 0.66, blue: 1.0, alpha: 1.0)
            : UIColor.white.withAlphaComponent(0.75)
        desktopModeButton.configuration = config
        desktopModeButton.accessibilityLabel = isDesktopModeState
            ? "Desktop Version Active (Tap for Mobile)"
            : "Mobile Version Active (Tap for Desktop)"
    }

    private func updateBookmarkButton() {
        let symbol = isBookmarkedState ? "star.fill" : "star"
        let image = UIImage(
            systemName: symbol,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 14, weight: .semibold)
        )
        bookmarkButton.setImage(image, for: .normal)
        bookmarkButton.tintColor = isBookmarkedState
            ? UIColor(red: 0.98, green: 0.75, blue: 0.15, alpha: 1.0)
            : UIColor.white.withAlphaComponent(0.62)
        bookmarkButton.accessibilityLabel = isBookmarkedState
            ? "Edit or Remove Bookmark"
            : "Add Page to Bookmarks"
    }

    private func updateSensitivityBadge() {
        var config = sensitivityBadgeButton.configuration
        config?.title = String(format: "%.2fx", sensitivityValue)
        config?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
            return out
        }
        sensitivityBadgeButton.configuration = config
    }

    private func updatePointerLockButton() {
        let isCompact = traitCollection.horizontalSizeClass == .compact
        var config = pointerLockButton.configuration ?? UIButton.Configuration.filled()

        if isLockedState {
            config.image = UIImage(systemName: "lock.fill")
            config.title = isCompact ? "Locked" : "Mouse Locked"
            config.baseBackgroundColor = UIColor(red: 0.10, green: 0.64, blue: 0.42, alpha: 1.0)
            config.baseForegroundColor = .white
        } else {
            config.image = UIImage(systemName: "cursorarrow.motionlines")
            config.title = isCompact ? "Lock" : "Lock Mouse"
            config.baseBackgroundColor = UIColor.white.withAlphaComponent(0.12)
            config.baseForegroundColor = UIColor.white.withAlphaComponent(0.92)
        }

        config.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { incoming in
            var out = incoming
            out.font = .systemFont(ofSize: 12, weight: .semibold)
            return out
        }

        pointerLockButton.configuration = config
    }

    // MARK: - Actions

    @objc private func handleHome() { delegate?.topBarDidTapHome(self) }
    @objc private func handleBack() { delegate?.topBarDidTapBack(self) }
    @objc private func handleForward() { delegate?.topBarDidTapForward(self) }
    @objc private func handleReload() { delegate?.topBarDidTapReloadOrStop(self) }
    @objc private func handleBookmark() { delegate?.topBarDidTapBookmark(self) }
    @objc private func handlePointerLock() { delegate?.topBarDidTapPointerLockToggle(self) }
    @objc private func handleDesktopMode() { delegate?.topBarDidTapDesktopModeToggle(self) }
    @objc private func handleFullscreen() { delegate?.topBarDidTapFullscreen(self) }
    @objc private func handleSettings() { delegate?.topBarDidTapSettings(self) }

    // MARK: - UITextFieldDelegate

    func textFieldDidBeginEditing(_ textField: UITextField) {
        urlField.layer.borderColor = UIColor(red: 0.45, green: 0.58, blue: 1.0, alpha: 0.85).cgColor
        DispatchQueue.main.async {
            textField.selectAll(nil)
        }
    }

    func textFieldDidEndEditing(_ textField: UITextField) {
        urlField.layer.borderColor = UIColor.white.withAlphaComponent(0.10).cgColor
        delegate?.topBarDidEndEditingURL(self)
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        let text = textField.text ?? ""
        textField.resignFirstResponder()
        delegate?.topBar(self, didSubmitInput: text)
        return true
    }
}
