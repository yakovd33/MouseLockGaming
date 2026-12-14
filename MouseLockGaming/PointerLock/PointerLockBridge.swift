import Foundation
import WebKit

protocol PointerLockBridgeDelegate: AnyObject {
    func pointerLockBridgeDidRequestLock(from frame: WKFrameInfo)
    func pointerLockBridgeDidRequestUnlock(from frame: WKFrameInfo)
}

/// Manages WKUserScript injection (Pointer Lock polyfill + desktop input spoofing)
/// and bidirectional JS <-> Swift communication without retaining WKUserContentController cycles.
final class PointerLockBridge: NSObject, WKScriptMessageHandler {

    nonisolated static let messageHandlerName = "pointerLock"

    nonisolated static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"

    weak var delegate: PointerLockBridgeDelegate?

    /// The frame that requested Pointer Lock (supports WebGL games embedded inside iframes).
    private var targetFrame: WKFrameInfo?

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
              let action = body["action"] as? String else {
            return
        }

        switch action {
        case "lock":
            targetFrame = message.frameInfo
            delegate?.pointerLockBridgeDidRequestLock(from: message.frameInfo)
        case "unlock":
            delegate?.pointerLockBridgeDidRequestUnlock(from: message.frameInfo)
        default:
            break
        }
    }

    // MARK: - Swift -> JS Forwarding

    func clearTargetFrame() {
        targetFrame = nil
    }

    func setTargetFrame(_ frame: WKFrameInfo?) {
        targetFrame = frame
    }

    func notifyLockState(_ locked: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setLocked(\(locked ? "true" : "false"));"
        evaluate(js, in: webView)
        setCursorHidden(locked, in: webView)
        if !locked {
            targetFrame = nil
        }
    }

    func setCursorHidden(_ hidden: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setCursorHidden(\(hidden ? "true" : "false"));"
        // Apply to both main frame and locked iframe (if any) so no cursor leaks around iframes.
        webView.evaluateJavaScript(js, completionHandler: nil)
        if let frame = targetFrame, !frame.isMainFrame {
            webView.evaluateJavaScript(js, in: frame, in: .page, completionHandler: nil)
        }
    }

    func setCursorPeek(_ peeking: Bool, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.setCursorPeek(\(peeking ? "true" : "false"));"
        webView.evaluateJavaScript(js, completionHandler: nil)
        if let frame = targetFrame, !frame.isMainFrame {
            webView.evaluateJavaScript(js, in: frame, in: .page, completionHandler: nil)
        }
    }

    private static let posixLocale = Locale(identifier: "en_US_POSIX")

    func sendMouseMove(dx: Double, dy: Double, buttons: Int, in webView: WKWebView) {
        guard dx.isFinite && dy.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.move(%.4f,%.4f,%d);",
            locale: Self.posixLocale,
            dx, dy, buttons
        )
        evaluate(js, in: webView)
    }

    func sendMouseButton(button: Int, isDown: Bool, buttons: Int, in webView: WKWebView) {
        let js = "window.__lockPlayBridge && window.__lockPlayBridge.button(\(button),\(isDown ? "true" : "false"),\(buttons));"
        evaluate(js, in: webView)
    }

    func sendMouseWheel(dx: Double, dy: Double, in webView: WKWebView) {
        guard dx.isFinite && dy.isFinite else { return }
        let js = String(
            format: "window.__lockPlayBridge && window.__lockPlayBridge.wheel(%.4f,%.4f);",
            locale: Self.posixLocale,
            dx, dy
        )
        evaluate(js, in: webView)
    }

    private func evaluate(_ script: String, in webView: WKWebView) {
        if let frame = targetFrame {
            webView.evaluateJavaScript(script, in: frame, in: .page) { [weak self, weak webView] result in
                if case .failure = result {
                    // Frame may have been navigated or removed; fall back to main frame.
                    self?.targetFrame = nil
                    webView?.evaluateJavaScript(script, completionHandler: nil)
                }
            }
        } else {
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
    }
}
