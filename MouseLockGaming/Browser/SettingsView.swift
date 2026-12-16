import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var settings: AppSettings

    var isBrowsing: Bool = false
    var gameControlsOnly = false
    /// Host of the page being played, used to remember an on-screen layout per site.
    var siteHost: String? = nil
    var isFullscreen: Bool = false
    var onToggleFullscreen: (() -> Void)? = nil

    @State private var didClearCache = false

    private let sensitivityPresets: [Double] = [0.5, 1.0, 1.5, 2.0, 2.5]

    var body: some View {
        NavigationStack {
            Form {
                if !gameControlsOnly {
                    hardwareStatusSection
                    cursorVisibilityNoteSection
                    mouseControlsSection
                    keyboardInputSection
                }
                touchControlsSection
                touchCompatibilitySection
                if gameControlsOnly {
                    virtualGamepadToggle
                } else {
                    searchEngineSection
                    browserDisplaySection
                    iphoneAssistiveTouchTipSection
                    keyboardShortcutsSection
                    maintenanceSection
                }
            }
            .navigationTitle(gameControlsOnly ? "Game Controls" : "Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    // MARK: - Sections

    private var hardwareStatusSection: some View {
        Section {
            HStack(spacing: 12) {
                Image(systemName: settings.isMouseConnected ? "computermouse.fill" : "computermouse")
                    .font(.title3)
                    .foregroundStyle(settings.isMouseConnected ? Color(hex: "22C55E") : .secondary)

                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.isMouseConnected ? "Hardware Mouse Connected" : "No Hardware Mouse Detected")
                        .font(.subheadline.weight(.semibold))

                    Text(
                        settings.isMouseConnected
                            ? (settings.connectedMouseName ?? "Ready for native Pointer Lock")
                            : "Pair a Bluetooth or USB mouse to capture raw look deltas."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)

            HStack(spacing: 12) {
                Image(systemName: "keyboard")
                    .font(.title3)
                    .foregroundStyle(settings.isKeyboardConnected ? Color(hex: "22C55E") : .secondary)
                VStack(alignment: .leading, spacing: 2) {
                    Text(settings.isKeyboardConnected ? "Hardware Keyboard Connected" : "No Hardware Keyboard Detected")
                        .font(.subheadline.weight(.semibold))
                    Text("Connect a Bluetooth or USB keyboard for hardware controls.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        } header: {
            Text("Input Device")
        }
    }

    private var keyboardInputSection: some View {
        Section {
            Toggle(isOn: $settings.keyboardCompatibilityMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Keyboard Compatibility Mode")
                    Text("Try this if a game does not respond to the default keyboard input.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Keyboard")
        } footer: {
            Text("The default uses WebKit's native keyboard events. Compatibility mode forwards simulated events, which some games may reject. Tap the game to focus it after changing modes.")
        }
    }

    private var cursorVisibilityNoteSection: some View {
        Section {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "cursorarrow.slash")
                    .font(.title3)
                    .foregroundStyle(Color(hex: "6385F7"))
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Cursor Hidden While Mouse Locked")
                        .font(.subheadline.weight(.semibold))

                    Text(
                        "The cursor automatically hides during Mouse Lock so it never blocks your aim. Hold Shift + Ctrl at any time to temporarily show the cursor, and release Shift + Ctrl to hide it again."
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.vertical, 4)
        } header: {
            Text("Cursor Behavior")
        }
    }

    private var mouseControlsSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Mouse Sensitivity")
                    Spacer()

                    HStack(spacing: 8) {
                        Button {
                            settings.mouseSensitivity = max(0.2, (settings.mouseSensitivity - 0.05).roundedToTwoDecimals)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)

                        Text(String(format: "%.2fx", settings.mouseSensitivity))
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(Color(hex: "6385F7"))
                            .frame(minWidth: 46)

                        Button {
                            settings.mouseSensitivity = min(3.0, (settings.mouseSensitivity + 0.05).roundedToTwoDecimals)
                        } label: {
                            Image(systemName: "plus.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.white.opacity(0.65))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Slider(
                    value: $settings.mouseSensitivity,
                    in: 0.2...3.0,
                    step: 0.05
                ) {
                    Text("Mouse Sensitivity")
                } minimumValueLabel: {
                    Text("0.2x").font(.caption2).foregroundStyle(.secondary)
                } maximumValueLabel: {
                    Text("3.0x").font(.caption2).foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    ForEach(sensitivityPresets, id: \.self) { preset in
                        let isSelected = abs(settings.mouseSensitivity - preset) < 0.01
                        Button {
                            settings.mouseSensitivity = preset
                        } label: {
                            Text(String(format: "%.1fx", preset))
                                .font(.caption.monospacedDigit().weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 6)
                                .background(
                                    isSelected ? Color(hex: "4F46E5") : Color.white.opacity(0.08),
                                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                )
                                .foregroundStyle(isSelected ? .white : .secondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)

            Toggle("Invert Y-Axis", isOn: $settings.invertY)
            Toggle("Invert Scroll", isOn: $settings.invertScroll)
        } header: {
            Text("Pointer Lock & Mouse")
        } footer: {
            Text("Your mouse sensitivity and inversion settings are saved automatically and remembered for future sessions.")
        }
    }

    private var touchControlsSection: some View {
        Section {
            Toggle(isOn: $settings.touchControlsEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show On-Screen Controls")
                    Text(gameControlsOnly && !settings.touchControlsEnabled
                        ? "Choosing a layout turns controls on."
                        : "Floating joysticks and buttons over the game")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            TouchLayoutGrid(selection: layoutBinding, mirrored: settings.touchControlsMirrored, appearance: settings.gamepadAppearance)
                .listRowInsets(EdgeInsets(top: 12, leading: 10, bottom: 12, trailing: 10))

            Picker("Gamepad Style", selection: $settings.gamepadAppearance) {
                ForEach(GamepadAppearance.allCases) { appearance in
                    Text(appearance.name).tag(appearance)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(effectiveLayout.summary)
                if effectiveLayout == .moveAndLook && settings.touchLookOutput == .mouse {
                    Text("The camera stick activates Mouse Lock. Tap the button at the top to unlock.")
                }
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if let siteHost {
                Toggle(isOn: siteLayoutBinding(for: siteHost)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Remember Layout for This Site")
                        Text(siteHost)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Size")
                    Spacer()
                    Text(String(format: "%.0f%%", settings.touchControlsScale * 100))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.touchControlsScale, in: 0.7...1.5, step: 0.05)
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Opacity")
                    Spacer()
                    Text(String(format: "%.0f%%", settings.touchControlsOpacity * 100))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.touchControlsOpacity, in: 0.25...1.0, step: 0.05)
            }

            Toggle("Left-Handed (Swap Sides)", isOn: $settings.touchControlsMirrored)
            Toggle("Haptic Feedback", isOn: $settings.touchHaptics)

            NavigationLink {
                TouchButtonBindingsView(settings: settings, layout: effectiveLayout)
            } label: {
                Label("Customize Buttons", systemImage: "slider.horizontal.3")
            }
        } header: {
            Text("On-Screen Controls")
        } footer: {
            Text("Tap the gamepad in the toolbar or beside the full-screen button to change controls while playing. In Shooter, lock the mouse and drag on the look area to move the camera.")
        }
    }

    private var touchCompatibilitySection: some View {
        Section {
            Picker("Movement Output", selection: $settings.touchMoveOutput) {
                ForEach(TouchMoveOutput.allCases) { output in
                    Text(output.displayName).tag(output)
                }
            }
            Text(settings.touchMoveOutput.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Look Output", selection: $settings.touchLookOutput) {
                ForEach(TouchLookOutput.allCases) { output in
                    Text(output.displayName).tag(output)
                }
            }
            Text(settings.touchLookOutput.summary)
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Look Speed")
                    Spacer()
                    Text(String(format: "%.2fx", settings.touchLookSpeed))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Slider(value: $settings.touchLookSpeed, in: 0.3...3.0, step: 0.05)
            }
        } header: {
            Text("On-Screen Controls Compatibility")
        } footer: {
            Text("If a game ignores the controls, try another Movement Output: WASD + Arrow Keys covers most keyboard games, and Gamepad Stick is for games that support controllers. Gamepad outputs turn on the virtual gamepad automatically. Remap any button with Customize Buttons if a game uses different keys.")
        }
    }

    private var effectiveLayout: TouchControlsLayout {
        settings.touchLayout(forHost: siteHost)
    }

    private var layoutBinding: Binding<TouchControlsLayout> {
        Binding(
            get: { effectiveLayout },
            set: { newLayout in
                if gameControlsOnly { settings.touchControlsEnabled = true }
                if let siteHost, settings.touchSiteLayouts[siteHost] != nil {
                    settings.touchSiteLayouts[siteHost] = newLayout.rawValue
                } else {
                    settings.touchControlsLayout = newLayout
                }
            }
        )
    }

    private func siteLayoutBinding(for host: String) -> Binding<Bool> {
        Binding(
            get: { settings.touchSiteLayouts[host] != nil },
            set: { remember in
                if remember {
                    settings.touchSiteLayouts[host] = effectiveLayout.rawValue
                } else {
                    settings.touchSiteLayouts.removeValue(forKey: host)
                }
            }
        )
    }

    private var searchEngineSection: some View {
        Section {
            SearchEnginePicker(settings: settings)
        } header: {
            Text("Search")
        } footer: {
            Text("Used when you type something that isn't a web address in the URL bar. Your choice is remembered.")
        }
    }

    private var virtualGamepadToggle: some View {
        Toggle(isOn: $settings.virtualGamepadMode) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Virtual Gamepad")
                Text("Exposes a standard gamepad mapped from WASD, Space, Shift, E/F and mouse buttons")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var browserDisplaySection: some View {
        Section {
            Toggle(isOn: $settings.requestDesktopSite) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Request Desktop Version")
                    Text("Loads desktop web apps using desktop mode & macOS Safari user agent")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Toggle(isOn: $settings.forceDesktopInput) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Force Desktop Input")
                    Text("Spoofs maxTouchPoints = 0 and fine pointer queries")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            virtualGamepadToggle

            if isBrowsing, let onToggleFullscreen {
                Button {
                    dismiss()
                    onToggleFullscreen()
                } label: {
                    Label(
                        isFullscreen ? "Exit Full Screen" : "Enter Full Screen",
                        systemImage: isFullscreen
                            ? "arrow.down.right.and.arrow.up.left"
                            : "arrow.up.left.and.arrow.down.right"
                    )
                }
            }
        } header: {
            Text("Desktop Mode & Display")
        } footer: {
            Text("You can also toggle Desktop Version or Full Screen directly from the browser toolbar. Toggling desktop options reloads the current page.")
        }
    }

    private var iphoneAssistiveTouchTipSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                Label("iPhone Cursor Tip (AssistiveTouch)", systemImage: "iphone.gen3")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color(hex: "F59E0B"))

                Text(
                    "If the iOS cursor remains visible on iPhone while playing, open Settings > Accessibility > Touch > AssistiveTouch, turn AssistiveTouch ON, and turn both \"Always Show Menu\" and \"Perform Touch Gestures\" OFF."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
        } header: {
            Text("iPhone Setup Note")
        }
    }

    private var keyboardShortcutsSection: some View {
        Section {
            shortcutRow(keys: "Hold ⇧ ⌃", description: "Show cursor while mouse locked")
            shortcutRow(keys: "Esc", description: "Unlock mouse pointer")
            shortcutRow(keys: "⌘ ⇧ F", description: "Enter / Exit Full Screen")
            shortcutRow(keys: "⌘ L", description: "Reveal toolbar & focus URL bar")
            shortcutRow(keys: "⌘ R", description: "Reload current page")
        } header: {
            Text("Keyboard Shortcuts")
        }
    }

    private var maintenanceSection: some View {
        Section {
            Button {
                Task {
                    await ThumbnailService.shared.clearCache()
                    didClearCache = true
                }
            } label: {
                HStack {
                    Text("Clear Cached Thumbnails")
                    Spacer()
                    if didClearCache {
                        Text("Cleared")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }

            Button(role: .destructive) {
                settings.resetDefaults()
            } label: {
                Text("Reset Settings to Defaults")
            }
        }
    }

    private func shortcutRow(keys: String, description: String) -> some View {
        HStack {
            Text(description)
                .font(.subheadline)
            Spacer()
            Text(keys)
                .font(.caption.monospaced().weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }
}

private extension Double {
    var roundedToTwoDecimals: Double {
        (self * 100).rounded() / 100
    }
}

/// Lets each floating button of a layout be reassigned to any key or mouse button.
struct TouchButtonBindingsView: View {
    @ObservedObject var settings: AppSettings
    let layout: TouchControlsLayout

    var body: some View {
        Form {
            Section {
                ForEach(layout.remappableButtons, id: \.index) { button in
                    Picker(button.title, selection: bindingID(for: button.index, default: button.defaultAction)) {
                        ForEach(TouchBinding.groups, id: \.self) { group in
                            Section(group) {
                                ForEach(TouchBinding.bindings(in: group)) { binding in
                                    Text(binding.displayName).tag(binding.id)
                                }
                            }
                        }
                    }
                }
            } footer: {
                Text("Changes apply to the \(layout.displayName) layout. If a game doesn't react to a button, assign the key that game uses.")
            }

            Section {
                Button(role: .destructive) {
                    let prefix = "\(layout.rawValue)."
                    settings.touchBindings = settings.touchBindings.filter { !$0.key.hasPrefix(prefix) }
                } label: {
                    Text("Reset Buttons to Defaults")
                }
            }
        }
        .navigationTitle("\(layout.displayName) Buttons")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bindingID(for index: Int, default defaultAction: TouchAction) -> Binding<String> {
        let storageKey = "\(layout.rawValue).\(index)"
        let defaultID = TouchBinding.id(for: defaultAction)
        return Binding(
            get: { settings.touchBindings[storageKey] ?? defaultID },
            set: { newID in
                if newID == defaultID {
                    settings.touchBindings.removeValue(forKey: storageKey)
                } else {
                    settings.touchBindings[storageKey] = newID
                }
            }
        )
    }
}

struct SearchEnginePicker: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        Picker("Search Engine", selection: $settings.searchEngine) {
            Section("Web") {
                ForEach(SearchEngine.allCases.filter { !$0.isGameSearch }) { engine in
                    Text(engine.displayName).tag(engine)
                }
            }
            Section("Browser Games") {
                ForEach(SearchEngine.allCases.filter { $0.isGameSearch }) { engine in
                    Text(engine.displayName).tag(engine)
                }
            }
        }
    }
}
