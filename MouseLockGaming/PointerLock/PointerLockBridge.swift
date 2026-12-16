import Foundation
import WebKit

protocol PointerLockBridgeDelegate: AnyObject {
    func pointerLockBridgeDidRequestLock(from frame: WKFrameInfo)
    func pointerLockBridgeDidRequestUnlock(from frame: WKFrameInfo)
    func pointerLockBridgeDidFocusFrame(_ frame: WKFrameInfo)
    func pointerLockBridgeDidChangeTextInputFocus(_ isFocused: Bool)
}

/// Manages WKUserScript injection (Pointer Lock polyfill + desktop input spoofing)
/// and bidirectional JS <-> Swift communication for mouse, hardware keyboard, and virtual gamepad.
final class PointerLockBridge: NSObject, WKScriptMessageHandler {

    nonisolated static let messageHandlerName = "pointerLock"

    nonisolated static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    weak var delegate: PointerLockBridgeDelegate?

    /// The frame that currently owns Pointer Lock (supports WebGL games embedded inside iframes).
    private var lockedFrame: WKFrameInfo?

    /// The most recently focused/interacted frame (or frame hosting a game canvas) so hardware
    /// keyboard events reach embedded game iframes even before Pointer Lock engages.
    private var activeFrame: WKFrameInfo?
    private var activeFrameID: String?
    private var lockedFrameID: String?
    private var hasFrameInteraction = false

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    // MARK: - User Scripts

    func makeUserScripts(forceDesktopInput: Bool) -> [WKUserScript] {
        var scripts: [WKUserScript] = []

        if let polyfillSource = Self.loadPolyfillScript() {
            let polyfillScript = WKUserScript(
                source: polyfillSource,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            scripts.append(polyfillScript)
        }

        if forceDesktopInput {
            let spoofScript = WKUserScript(
                source: Self.desktopInputSpoofSource,
                injectionTime: .atDocumentStart,
                forMainFrameOnly: false
            )
            scripts.append(spoofScript)
        }

        return scripts
    }

    private static func loadPolyfillScript() -> String? {
        guard let url = Bundle.main.url(forResource: "PointerLockPolyfill", withExtension: "js") else {
            return nil
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    /// Prevents games from detecting a touch device and loading mobile virtual joysticks.
    private static let desktopInputSpoofSource: String = """
    (() => {
      'use strict';
      if (window.__lockPlayDesktopSpoofInstalled) { return; }
      window.__lockPlayDesktopSpoofInstalled = true;

      try {
        Object.defineProperty(Navigator.prototype, 'maxTouchPoints', {
          get: () => 0,
          enumerable: true,
          configurable: true
        });
      } catch (_) {
        try {
          Object.defineProperty(navigator, 'maxTouchPoints', {
            get: () => 0,
            enumerable: true,
            configurable: true
          });
        } catch (__) {}
      }

      const originalMatchMedia = window.matchMedia ? window.matchMedia.bind(window) : null;
      if (originalMatchMedia) {
        window.matchMedia = function(query) {
          const mql = originalMatchMedia(query);
          if (typeof query !== 'string') { return mql; }
          const normalized = query.toLowerCase().replace(/\\s+/g, '');

          let spoofedMatches = null;
          if (
            normalized.includes('(pointer:fine)') ||
            normalized.includes('(any-pointer:fine)') ||
            normalized.includes('(hover:hover)') ||
            normalized.includes('(any-hover:hover)')
          ) {
            spoofedMatches = true;
          } else if (
            normalized.includes('(pointer:coarse)') ||
            normalized.includes('(any-pointer:coarse)') ||
            normalized.includes('(hover:none)') ||
            normalized.includes('(any-hover:none)')
          ) {
            spoofedMatches = false;
          }

          if (spoofedMatches === null) {
            return mql;
          }

          return new Proxy(mql, {
            get(target, prop, receiver) {
              if (prop === 'matches') {
                return spoofedMatches;
              }
              const value = Reflect.get(target, prop, target);
              return typeof value === 'function' ? value.bind(target) : value;
            }
          });
        };
      }
    })();
    """

    // MARK: - WKScriptMessageHandler

    func userContentController(
        _ userContentController: WKUserContentController,
        didReceive message: WKScriptMessage
    ) {
        guard message.name == Self.messageHandlerName else { return }
        guard let body = message.body as? [String: Any],
              let action = body["action"] as? String,
              let frameID = body["frameID"] as? String else {
            return
        }

        switch action {
        case "lock":
            updateActiveFrame(message.frameInfo, id: frameID, in: message.webView)
            lockedFrame = message.frameInfo
            lockedFrameID = frameID
            delegate?.pointerLockBridgeDidFocusFrame(message.frameInfo)
            delegate?.pointerLockBridgeDidRequestLock(from: message.frameInfo)
        case "unlock":
            delegate?.pointerLockBridgeDidRequestUnlock(from: message.frameInfo)
        case "focusFrame", "canvasFrame":
            if let lockedFrameID, lockedFrameID != frameID { return }
            if action == "canvasFrame", hasFrameInteraction, activeFrameID != frameID { return }
            if (body["interacted"] as? Bool) == true {
                hasFrameInteraction = true
            }
            updateActiveFrame(message.frameInfo, id: frameID, in: message.webView)
            delegate?.pointerLockBridgeDidChangeTextInputFocus((body["textInputFocused"] as? Bool) ?? false)
            delegate?.pointerLockBridgeDidFocusFrame(message.frameInfo)
        case "textInput":
            guard frameID == (lockedFrameID ?? activeFrameID) else { return }
            let isFocused = (body["focused"] as? Bool) ?? false
            delegate?.pointerLockBridgeDidChangeTextInputFocus(isFocused)
        default:
            break
        }
    }

    // MARK: - Frame Tracking

    private func updateActiveFrame(_ frame: WKFrameInfo, id: String, in webView: WKWebView?) {
        if activeFrameID != id, lockedFrame == nil, let webView {
            let script = "if (window.__lockPlayBridge) { window.__lockPlayBridge.resetKeyboard(); window.__lockPlayBridge.setNativeKeyboardEnabled(false); }"
            if let activeFrame {
                webView.evaluateJavaScript(script, in: activeFrame, in: .page) { result in
                    if case .failure(let error) = result {
                        NSLog("MouseLock: could not reset the previous keyboard frame: %@", error.localizedDescription)
                    }
                }
            } else {
                webView.evaluateJavaScript(script) { _, error in
                    if let error {
                        NSLog("MouseLock: could not reset the previous keyboard frame: %@", error.localizedDescription)
                    }
                }
            }
        }
        activeFrame = frame
        activeFrameID = id
    }

    func clearTargetFrame() {
        lockedFrame = nil
        lockedFrameID = nil
    }

    func clearAllFrames() {
        lockedFrame = nil
        activeFrame = nil
        lockedFrameID = nil
        activeFrameID = nil
        hasFrameInteraction = false
    }

    func setTargetFrame(_ frame: WKFrameInfo?) {
        lockedFrame = frame
        if let frame {
            activeFrame = frame
        }
    }

    // MARK: - Swift -> JS Forwarding

    func notifyLockState(_ locked: Bool, manual: Bool = false, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setLocked(\(locked ? "true" : "false"),\(manual ? "true" : "false"));"
        evaluateInPreferredFrame(js, in: webView)
        setCursorHidden(locked, in: webView)
        if !locked {
            lockedFrame = nil
            lockedFrameID = nil
        }
    }

    func setCursorHidden(_ hidden: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setCursorHidden(\(hidden ? "true" : "false"));"
        evaluateInMainAndActiveFrames(js, in: webView)
    }

    func setCursorPeek(_ peeking: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setCursorPeek(\(peeking ? "true" : "false"));"
        evaluateInMainAndActiveFrames(js, in: webView)
    }

    func setNativeKeyboardEnabled(_ enabled: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setNativeKeyboardEnabled(\(enabled ? "true" : "false"));"
        evaluateInPreferredFrame(js, in: webView)
    }

    func setVirtualGamepadEnabled(_ enabled: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setVirtualGamepadEnabled(\(enabled ? "true" : "false"));"
        evaluateInMainAndActiveFrames(js, in: webView)
    }

    func sendKeyEvent(_ event: HardwareKeyEvent, in webView: WKWebView) {
        let escapedKey = Self.jsStringLiteral(event.key)
        let escapedCode = Self.jsStringLiteral(event.code)
        let js = """
        window.__lockPlayBridge && window.__lockPlayBridge.key(\(escapedKey),\(escapedCode),\(event.keyCode),\(event.location),\(event.isDown ? "true" : "false"),\(event.shiftKey ? "true" : "false"),\(event.ctrlKey ? "true" : "false"),\(event.altKey ? "true" : "false"),\(event.metaKey ? "true" : "false"));
        """
        evaluateInPreferredFrame(js, in: webView)
    }

    /// Sends an on-screen control key press, which is always forwarded regardless of keyboard compatibility mode.
    func sendTouchKey(_ key: TouchKey, isDown: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.touchKey(\(Self.jsStringLiteral(key.key)),\(Self.jsStringLiteral(key.code)),\(key.keyCode),\(key.location),\(isDown ? "true" : "false"));"
        evaluateInPreferredFrame(js, in: webView)
    }

    func sendTouchAxes(_ axis: StickAxis, x: Double, y: Double, in webView: WKWebView) {
        guard x.isFinite && y.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.setTouchAxes(%d,%.4f,%.4f);",
            locale: Self.posixLocale,
            axis.rawValue, x, y
        )
        evaluateInPreferredFrame(js, in: webView)
    }

    func sendTouchLook(dx: Double, dy: Double, in webView: WKWebView) {
        guard dx.isFinite && dy.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.touchLook(%.4f,%.4f);",
            locale: Self.posixLocale,
            dx, dy
        )
        evaluateInPreferredFrame(js, in: webView)
    }

    func sendMouseMove(dx: Double, dy: Double, buttons: Int, in webView: WKWebView) {
        guard dx.isFinite && dy.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.move(%.4f,%.4f,%d);",
            locale: Self.posixLocale,
            dx, dy, buttons
        )
        evaluateInPreferredFrame(js, in: webView)
    }

    func sendMouseButton(button: Int, isDown: Bool, buttons: Int, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.button(\(button),\(isDown ? "true" : "false"),\(buttons));"
        evaluateInPreferredFrame(js, in: webView)
    }

    func sendMouseWheel(dx: Double, dy: Double, in webView: WKWebView) {
        guard dx.isFinite && dy.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.wheel(%.4f,%.4f);",
            locale: Self.posixLocale,
            dx, dy
        )
        evaluateInPreferredFrame(js, in: webView)
    }

    // MARK: - Frame Evaluation Helpers

    private func evaluateInPreferredFrame(_ script: String, in webView: WKWebView) {
        if let frame = lockedFrame ?? activeFrame {
            webView.evaluateJavaScript(script, in: frame, in: .page) { [weak self, weak webView] result in
                if case .failure = result {
                    if self?.lockedFrame === frame { self?.lockedFrame = nil }
                    if self?.activeFrame === frame { self?.activeFrame = nil }
                    webView?.evaluateJavaScript(script, completionHandler: nil)
                }
            }
        } else {
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }

    private func evaluateInMainAndActiveFrames(_ script: String, in webView: WKWebView) {
        webView.evaluateJavaScript(script, completionHandler: nil)
        if let frame = lockedFrame ?? activeFrame, !frame.isMainFrame {
            webView.evaluateJavaScript(script, in: frame, in: .page, completionHandler: nil)
        }
    }

    private static func jsStringLiteral(_ value: String) -> String {
        var escaped = value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
        escaped = "\"\(escaped)\""
        return escaped
    }
}
