import SwiftUI

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject var settings: AppSettings

    var isBrowsing: Bool = false
    var isFullscreen: Bool = false
    var onToggleFullscreen: (() -> Void)? = nil

    @State private var didClearCache = false

    private let sensitivityPresets: [Double] = [0.5, 1.0, 1.5, 2.0, 2.5]

    var body: some View {
        NavigationStack {
            Form {
                hardwareStatusSection
                cursorVisibilityNoteSection
                mouseControlsSection
                keyboardInputSection
                browserDisplaySection
                iphoneAssistiveTouchTipSection
                keyboardShortcutsSection
                maintenanceSection
            }
            .navigationTitle("Settings")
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

            Toggle(isOn: $settings.virtualGamepadMode) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Virtual Gamepad")
                    Text("Exposes a standard gamepad mapped from WASD, Space, Shift, E/F and mouse buttons")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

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
