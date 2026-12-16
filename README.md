<p align="center">
  <img src="MouseLockGaming/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png" alt="MouseLock Gaming App Icon" width="140" height="140" />
</p>

<h1 align="center">MouseLock Gaming</h1>

<p align="center">
  <strong>True native Mouse Pointer Lock &amp; hardware keyboard support for WebGL and HTML5 browser games on iPhone and iPad.</strong>
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/Platform-iOS%20%7C%20iPadOS%2016%2B-0EA5E9?style=for-the-badge" />
  <img alt="Swift" src="https://img.shields.io/badge/Swift-UIKit%20%2B%20SwiftUI-4F46E5?style=for-the-badge" />
  <img alt="Dependencies" src="https://img.shields.io/badge/Dependencies-Zero%20SPM-10B981?style=for-the-badge" />
</p>

---

## Why MouseLock Gaming?

Apple's WebKit on iOS and iPadOS does **not** implement the W3C Pointer Lock API (`Element.requestPointerLock()`). As a result, browser-based FPS games, 3D WebGL titles, and WebAssembly ports of classic PC games (like *Krunker.io*, *Deadshot.io*, *GTA: Vice City*, *Counter-Strike 1.6*, *DOOM*, and *Quake*) cannot lock the mouse cursor or deliver continuous 360° camera look deltas in Safari.

**MouseLock Gaming** solves this natively by bridging Apple's `UIViewController.prefersPointerLocked`, `GameController` (`GCMouse` + `GCKeyboard`), and `WKWebView` with an injected JavaScript Pointer Lock polyfill—giving you desktop-grade mouse aim and hardware keyboard (`WASD`, `Space`, `Shift`, `R`, etc.) gameplay directly on your iPad or iPhone.

---

## Key Features

### Scrolling, search and game controls

- Mouse-wheel scrolling eases to a stop in the catalog, settings and unlocked pages. Touch and trackpad scrolling stay native. Reduce Motion disables the extra animation. A locked game receives wheel input directly.
- Tap the engine name in either search bar to change providers. Home filters the catalog as you type. Press Search or tap the arrow to submit a query or open a URL.
- Tap the gamepad in the toolbar or beside the full-screen exit button to change layouts, remap buttons or adjust the joysticks. With the mouse locked, hold **Shift + Ctrl** to reach the button with the cursor. Choosing a layout turns on the controls. Enable **Remember Layout for This Site** to keep a separate choice for that host.
- Choose **Move & Look** in the layout grid for a blue movement stick and an amber camera stick. Hold the camera stick off-center to keep turning. Mouse output locks automatically on first deflection. For controller games, choose **Gamepad Right Stick** under Look Output. **Dual Stick** keeps its original keyboard controls (WASD and arrow keys).
- On narrow screens, the **More** menu holds browser actions including Lock Mouse, Full Screen and Settings.

### Native Pointer Lock & Precision Mouse Engine
- **True Hardware Mouse Capture (`GCMouse`)**: Captures raw relative `deltaX` / `deltaY` (with automatic Y-axis negation for WebKit), left/right/middle buttons with web `buttons` bitmask (`1`, `2`, `4`), and scroll wheel deltas.
- **High-Polling-Rate Batching (`CADisplayLink`)**: Accumulates 500Hz–1000Hz gaming mouse packets lock-free (`OSAllocatedUnfairLock`) and flushes once per display refresh frame (up to **120Hz ProMotion**) so WebKit never stalls.
- **Anti-Spike & Left-Click Protection**: Filters out iOS/Bluetooth single-packet teleport spikes, blocks rogue native WebKit touch/mouse leaks while locked, disables `WKWebView` scroll/pan hijacking on left-click hold, and populates `PointerEvent.pressure` + `MouseEvent.which` for modern WebGL and SDL2/Emscripten ports.
- **Hidden Cursor with `Hold Shift + Ctrl` Peek**: Automatically hides the OS and CSS cursor during Mouse Lock. Hold **`Shift + Ctrl`** at any time to temporarily reveal the cursor and interact with UI, then release to hide and resume lock seamlessly.
- **Iframe-Aware Polyfill**: Injected at `.atDocumentStart` across main frames and iframes (`forMainFrameOnly: false`), tracking the requesting `WKFrameInfo` so games hosted inside embedded iframes work cleanly.

### Desktop Mode & Full Screen Browser
- **Request Desktop Version Toggle**: Switch any site between Desktop (macOS Safari User-Agent + `.desktop` content mode) and Mobile version with one tap in the toolbar or Settings.
- **Force Desktop Input Spoofing**: Overrides `navigator.maxTouchPoints = 0` and `(pointer: fine)` / `(pointer: coarse)` media queries so games load desktop mouse & keyboard controls instead of mobile touch joysticks.
- **True Full Screen with Easy Exit**: Collapse the browser chrome edge-to-edge (hiding status bar & home indicator and deferring screen-edge gestures) with a clear floating **`Exit Full Screen`** pill and `Cmd + Shift + F` shortcut.
- **Persistent Mouse Sensitivity**: Adjust sensitivity from `0.2x` to `3.0x` (with quick presets `0.5x`–`2.5x`, fine `±0.05x` steppers, Invert Y-Axis, and Invert Scroll) remembered automatically across launches.
- **Keyboard Compatibility Mode**: WebKit's native keyboard events are used by default. If a game does not respond, try enabling Keyboard Compatibility Mode in Settings and tap the game to focus it. Some games reject simulated events and may only work with the default mode.

### Console-Style Game Launcher & Bookmarks
- **My Custom URLs Top Slider**: Horizontally scrollable carousel at the top of the home screen for your personal bookmarks.
- **One-Tap In-Page Bookmarking**: Tap the **★** icon inside the address bar while on any page to save, rename, tag, or remove it immediately.
- **Curated Game Catalog & Port Directories**:
  - **Featured Browser Games**: *Black Rain: Last District*, *Krunker.io*, *Deadshot.io*, *Voxiom.io*, *Kirka.io*, *Shell Shockers*, *Slow Roads*, *1v1.LOL*
  - **Genre Collections**: Shooters & Battle Royale, Racing & Driving, Sandbox & Survival, and Puzzle & Party. Search includes games in every collection.
  - **Classic Browser Ports**: *GTA: Vice City* (Ported2Browser), *Counter-Strike 1.6*, *DOOM*, *Quake*, *Duke Nukem 3D*, *Wolfenstein 3D*, *Minecraft Classic*, *Tomb Raider (OpenLara)*
  - **Browser Port Directories & Retro Hubs**: *Ported2Browser*, *DOS.Zone*, *Emupedia*, *ClassicReload*, *PlayClassic.games*, *Internet Archive MS-DOS*, *PlayDOSGames*, *XT-DOS*
  - **Gaming Websites & Portals**: *CrazyGames*, *Poki*, *itch.io Web Games*, *GeForce NOW*
- **Automatic Thumbnail Caching**: Asynchronously fetches each site's `og:image` / `twitter:image` (with high-res favicon and stylized SF Symbol gradient fallbacks) and caches thumbnails to disk.

---

## Architecture Overview

```mermaid
flowchart LR
    A["Hardware Mouse & Keyboard<br/>(GCMouse + GCKeyboard)"] --> B["MouseManager<br/>(CADisplayLink 60-120Hz Batching<br/>+ Spike Filtering)"]
    B --> C["GameBrowserViewController<br/>(Root VC: prefersPointerLocked,<br/>Shift+Ctrl Peek, Full Screen)"]
    C <--> D["PointerLockBridge<br/>(WKScriptMessageHandler +<br/>WKFrameInfo Targeting)"]
    D <--> E["PointerLockPolyfill.js<br/>(requestPointerLock, movementX/Y,<br/>Native Leak Blocker, Cursor CSS)"]
    E --> F["WebGL / HTML5 / Wasm Game<br/>(Main Frame & Iframes)"]
```

### Project Layout

```text
MouseLockGaming/
├── MouseLockGaming.xcodeproj/
├── MouseLockGaming/
│   ├── App/
│   │   ├── AppDelegate.swift
│   │   └── SceneDelegate.swift               # Mounts GameBrowserViewController as root VC
│   ├── Browser/
│   │   ├── GameBrowserViewController.swift   # Pointer lock lifecycle, Shift+Ctrl peek, fullscreen, WKWebView
│   │   ├── BrowserTopBarView.swift           # Collapsible bar, URL + ★ bookmark, lock, desktop & fullscreen buttons
│   │   └── SettingsView.swift                # Sensitivity slider/presets, inversion, desktop mode, shortcuts
│   ├── PointerLock/
│   │   ├── MouseManager.swift                # GCMouse capture, CADisplayLink batching, spike filter
│   │   ├── KeyboardModifierMonitor.swift     # GCKeyboard global Shift+Ctrl hold detection
│   │   └── PointerLockBridge.swift           # WKUserScript injection & frame-aware Swift <-> JS bridge
│   ├── Home/
│   │   ├── HomeView.swift                    # Dark console launcher + Custom URLs top slider
│   │   ├── GameCardView.swift                # 16:9 card with async cached thumbnails & gradient fallback
│   │   └── AddBookmarkSheet.swift            # Add/edit/remove custom URL bookmarks
│   ├── Services/
│   │   ├── AppSettings.swift                 # UserDefaults-persisted settings
│   │   ├── GameItem.swift                    # Curated game & portal catalog
│   │   ├── BookmarkStore.swift               # Persistent custom URL store with canonical matching
│   │   └── ThumbnailService.swift            # Async og:image / twitter:image / favicon loader & disk cache
│   └── Resources/
│       ├── PointerLockPolyfill.js            # W3C Pointer Lock polyfill & synthetic event dispatcher
│       ├── Info.plist                        # UIApplicationSupportsIndirectInputEvents = YES
│       └── Assets.xcassets/                  # AppIcon, AccentColor, LaunchBackground
└── README.md
```

---

## Controls & Keyboard Shortcuts

| Input / Shortcut | Action |
| --- | --- |
| **Hold `Shift + Ctrl`** | Temporarily reveal the hidden cursor while Mouse Lock is active (release to hide & resume lock) |
| **`Esc`** | Unlock mouse pointer |
| **`Cmd + Shift + F`** | Enter / Exit Full Screen (or tap the floating **Exit Full Screen** pill) |
| **`Cmd + L`** | Reveal toolbar & focus the address / search bar |
| **`Cmd + R`** | Reload the current page |
| **★ (in Address Bar)** | Save, edit, or remove the current page in **My Custom URLs** |
| **Desktop / Phone Icon** | Toggle between Request Desktop Version and Mobile Version |

---

## Building & Deploying to iPhone or iPad

### Requirements
- **Xcode 15+** on macOS
- **iPhone or iPad running iOS / iPadOS 16.0 or newer**
- **Zero external dependencies** (pure Swift, UIKit, SwiftUI, WebKit, GameController, CryptoKit)
- A Bluetooth or USB mouse & keyboard for full desktop-style gameplay

### Steps
1. Clone this repository:
   ```bash
   git clone https://github.com/yakovd33/MouseLockGaming.git
   cd MouseLockGaming
   open MouseLockGaming.xcodeproj
   ```
2. In Xcode, select the **MouseLockGaming** project in the navigator and open the **MouseLockGaming** target.
3. Go to **Signing & Capabilities**:
   - Enable **Automatically manage signing**.
   - Select your **Team** (a free personal Apple ID works for sideloading to your own devices).
   - Update **Bundle Identifier** from `com.mouselockgaming.app` to a unique reverse-domain identifier (e.g., `com.yourname.mouselockgaming`).
4. Connect your iPhone or iPad, select it as the run destination, and press **`Cmd + R`** to build and install.
5. *(Free Apple ID only)* On your iPhone/iPad, open **Settings > General > VPN & Device Management** and trust your developer certificate.

---

## iPhone Setup Tip (AssistiveTouch)

iPadOS natively hides the system pointer when `prefersPointerLocked` is active. On **iPhone**, iOS requires AssistiveTouch for mouse pointers—if the circular iOS cursor remains visible while playing:

1. Open **Settings > Accessibility > Touch > AssistiveTouch**.
2. Turn **AssistiveTouch** **ON**.
3. Turn **Always Show Menu** **OFF**.
4. Turn **Perform Touch Gestures** **OFF**.

---

## Notes & Troubleshooting

- **Manual Lock Toggle**: If a game doesn't automatically call `requestPointerLock()`, tap the **Lock Mouse** pill in the top toolbar to force-lock onto the active `<canvas>`.
- **Game Menus**: If a menu does not respond while locked, press **Esc** to unlock and click the game's play button normally. Games may reject simulated clicks; when possible, start the game before manually locking the mouse.
- **Bring-Your-Own-Assets Ports**: Some WebAssembly engine ports listed on external directories (such as *Half-Life* via WebXash or full *DOOM* WADs) may ask for your own legally owned game asset files in-browser.
- **External Games**: Availability, controls, and compatibility with iOS/iPadOS WebKit vary by game and can change over time.
- **Resetting Thumbnails or Settings**: Open **Settings** (gear icon) to clear cached thumbnails or reset all input preferences to defaults.
