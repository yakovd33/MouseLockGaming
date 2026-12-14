(() => {
  'use strict';

  if (window.__lockPlayBridge) {
    return;
  }

  let isLocked = false;
  let isCursorPeek = false;
  let lockedElement = null;
  let requestedElement = null;

  function postToNative(payload) {
    try {
      if (
        window.webkit &&
        window.webkit.messageHandlers &&
        window.webkit.messageHandlers.pointerLock
      ) {
        window.webkit.messageHandlers.pointerLock.postMessage(payload);
      }
    } catch (_) {
      // Ignore if native message handler is unavailable
    }
  }

  function findBestCanvas() {
    const canvases = Array.from(document.querySelectorAll('canvas'));
    if (canvases.length === 0) {
      return null;
    }
    let best = null;
    let bestArea = 0;
    for (const canvas of canvases) {
      const rect = canvas.getBoundingClientRect();
      const area = rect.width * rect.height;
      if (area > bestArea) {
        bestArea = area;
        best = canvas;
      }
    }
    return best || canvases[0];
  }

  function getViewportCenter() {
    return {
      x: Math.round((window.innerWidth || 0) / 2),
      y: Math.round((window.innerHeight || 0) / 2)
    };
  }

  function getDispatchTarget(center) {
    // If a specific element (like a <canvas>) requested lock, dispatch on it so events bubble to body/document/window.
    if (
      lockedElement &&
      lockedElement.isConnected &&
      lockedElement !== document.body &&
      lockedElement !== document.documentElement
    ) {
      return lockedElement;
    }

    // When body/documentElement is locked (common in FPS & Emscripten/SDL2 ports), prefer the canvas or center element
    // so both canvas-level and document/window-level mousedown/mousemove listeners fire cleanly.
    const bestCanvas = findBestCanvas();
    if (bestCanvas && bestCanvas.isConnected) {
      return bestCanvas;
    }

    if (typeof document.elementFromPoint === 'function') {
      const hit = document.elementFromPoint(center.x, center.y);
      if (hit && hit.isConnected) {
        return hit;
      }
    }

    if (lockedElement && lockedElement.isConnected) {
      return lockedElement;
    }
    return document.body || document.documentElement || document;
  }

  function markSynthetic(evt) {
    try {
      Object.defineProperty(evt, '__mlgSynthetic', {
        value: true,
        enumerable: false,
        configurable: true
      });
    } catch (_) {}
    return evt;
  }

  function attachEventProps(evt, props) {
    try {
      Object.defineProperties(evt, props);
    } catch (_) {
      for (const [key, descriptor] of Object.entries(props)) {
        try {
          Object.defineProperty(evt, key, descriptor);
        } catch (__) {}
      }
    }
    return evt;
  }

  function attachMovementProperties(evt, dx, dy) {
    return attachEventProps(evt, {
      movementX: { value: dx, enumerable: true, configurable: true },
      movementY: { value: dy, enumerable: true, configurable: true },
      webkitMovementX: { value: dx, enumerable: true, configurable: true },
      webkitMovementY: { value: dy, enumerable: true, configurable: true },
      mozMovementX: { value: dx, enumerable: true, configurable: true },
      mozMovementY: { value: dy, enumerable: true, configurable: true }
    });
  }

  function attachButtonProperties(evt, buttonIndex) {
    return attachEventProps(evt, {
      which: { value: buttonIndex + 1, enumerable: true, configurable: true },
      movementX: { value: 0, enumerable: true, configurable: true },
      movementY: { value: 0, enumerable: true, configurable: true },
      webkitMovementX: { value: 0, enumerable: true, configurable: true },
      webkitMovementY: { value: 0, enumerable: true, configurable: true }
    });
  }

  // Polyfill Element.prototype.requestPointerLock / webkitRequestPointerLock
  function requestPointerLockPolyfill(_options) {
    requestedElement = this;
    postToNative({ action: 'lock' });
    return Promise.resolve();
  }

  try {
    Object.defineProperty(Element.prototype, 'requestPointerLock', {
      value: requestPointerLockPolyfill,
      writable: true,
      configurable: true
    });
    Object.defineProperty(Element.prototype, 'webkitRequestPointerLock', {
      value: requestPointerLockPolyfill,
      writable: true,
      configurable: true
    });
  } catch (_) {
    Element.prototype.requestPointerLock = requestPointerLockPolyfill;
    Element.prototype.webkitRequestPointerLock = requestPointerLockPolyfill;
  }

  // Polyfill Document.prototype.exitPointerLock / webkitExitPointerLock
  function exitPointerLockPolyfill() {
    postToNative({ action: 'unlock' });
  }

  try {
    Object.defineProperty(Document.prototype, 'exitPointerLock', {
      value: exitPointerLockPolyfill,
      writable: true,
      configurable: true
    });
    Object.defineProperty(Document.prototype, 'webkitExitPointerLock', {
      value: exitPointerLockPolyfill,
      writable: true,
      configurable: true
    });
  } catch (_) {
    Document.prototype.exitPointerLock = exitPointerLockPolyfill;
    Document.prototype.webkitExitPointerLock = exitPointerLockPolyfill;
  }

  // Define pointerLockElement / webkitPointerLockElement getters
  const pointerLockElementDescriptor = {
    get: function () {
      if (!isLocked) {
        return null;
      }
      if (lockedElement && lockedElement.isConnected) {
        return lockedElement;
      }
      return null;
    },
    enumerable: true,
    configurable: true
  };

  try {
    Object.defineProperty(Document.prototype, 'pointerLockElement', pointerLockElementDescriptor);
    Object.defineProperty(Document.prototype, 'webkitPointerLockElement', pointerLockElementDescriptor);
  } catch (_) {}

  // Support document.onpointerlockchange / document.onwebkitpointerlockchange property assignment
  function installEventHandlerProperty(propName, eventName) {
    const listenerMap = new WeakMap();
    try {
      Object.defineProperty(Document.prototype, propName, {
        get: function () {
          return listenerMap.get(this) || null;
        },
        set: function (fn) {
          const prev = listenerMap.get(this);
          if (prev) {
            this.removeEventListener(eventName, prev);
          }
          if (typeof fn === 'function') {
            listenerMap.set(this, fn);
            this.addEventListener(eventName, fn);
          } else {
            listenerMap.delete(this);
          }
        },
        enumerable: true,
        configurable: true
      });
    } catch (_) {}
  }

  if (!('onpointerlockchange' in Document.prototype)) {
    installEventHandlerProperty('onpointerlockchange', 'pointerlockchange');
  }
  if (!('onwebkitpointerlockchange' in Document.prototype)) {
    installEventHandlerProperty('onwebkitpointerlockchange', 'webkitpointerlockchange');
  }

  // Block rogue native WebKit mouse/pointer/touch events while Pointer Lock is active (and not peeking via Shift+Ctrl).
  // On iOS/iPadOS (especially with AssistiveTouch or single left-click), WebKit can otherwise leak a native
  // touch/mousemove at the OS pointer coordinates, causing instant camera sky-snaps and broken/double left clicks.
  const BLOCKED_NATIVE_EVENTS = [
    'mousemove',
    'mousedown',
    'mouseup',
    'click',
    'auxclick',
    'dblclick',
    'pointermove',
    'pointerdown',
    'pointerup',
    'pointercancel',
    'touchstart',
    'touchmove',
    'touchend',
    'touchcancel',
    'wheel',
    'dragstart',
    'selectstart'
  ];

  function blockNativeInputWhileLocked(event) {
    if (!isLocked || isCursorPeek) {
      return;
    }
    if (event.__mlgSynthetic) {
      return;
    }
    event.preventDefault();
    event.stopImmediatePropagation();
  }

  for (const eventName of BLOCKED_NATIVE_EVENTS) {
    window.addEventListener(eventName, blockNativeInputWhileLocked, {
      capture: true,
      passive: false
    });
  }

  // Suppress context menu while pointer is locked so right-click aim/ADS works cleanly
  window.addEventListener(
    'contextmenu',
    (event) => {
      if (isLocked && !isCursorPeek) {
        event.preventDefault();
        event.stopImmediatePropagation();
      }
    },
    true
  );

  const CURSOR_STYLE_ID = '__mouselock-hide-cursor';

  function setCursorStyleHidden(hidden) {
    try {
      const existing = document.getElementById(CURSOR_STYLE_ID);
      if (hidden) {
        if (!existing) {
          const style = document.createElement('style');
          style.id = CURSOR_STYLE_ID;
          style.textContent =
            'html, body, *, *::before, *::after {' +
            ' cursor: none !important;' +
            ' user-select: none !important;' +
            ' -webkit-user-select: none !important;' +
            ' -webkit-touch-callout: none !important;' +
            ' touch-action: none !important;' +
            '}';
          (document.head || document.documentElement).appendChild(style);
        }
      } else if (existing) {
        existing.remove();
      }
    } catch (_) {}
  }

  function clampDelta(v) {
    if (!Number.isFinite(v)) {
      return 0;
    }
    return Math.max(-240, Math.min(240, v));
  }

  // Native-to-JS bridge exposed on window
  window.__lockPlayBridge = {
    setCursorHidden(hidden) {
      setCursorStyleHidden(Boolean(hidden));
    },

    setCursorPeek(peeking) {
      isCursorPeek = Boolean(peeking);
      setCursorStyleHidden(isLocked && !isCursorPeek);
    },

    setLocked(locked) {
      const nextLocked = Boolean(locked);
      isCursorPeek = false;

      if (nextLocked) {
        isLocked = true;
        if (requestedElement && requestedElement.isConnected) {
          lockedElement = requestedElement;
        } else {
          lockedElement = findBestCanvas() || document.body || document.documentElement;
        }
        setCursorStyleHidden(true);
        try {
          window.focus();
          const focusTarget =
            lockedElement && lockedElement.tagName === 'CANVAS'
              ? lockedElement
              : findBestCanvas() || lockedElement;
          if (focusTarget && typeof focusTarget.focus === 'function') {
            if (focusTarget.tabIndex < 0 && focusTarget.tagName === 'CANVAS') {
              focusTarget.tabIndex = 0;
            }
            focusTarget.focus({ preventScroll: true });
          }
        } catch (_) {}
      } else {
        isLocked = false;
        lockedElement = null;
        requestedElement = null;
        setCursorStyleHidden(false);
      }

      try {
        document.dispatchEvent(new Event('pointerlockchange', { bubbles: true }));
        document.dispatchEvent(new Event('webkitpointerlockchange', { bubbles: true }));
      } catch (_) {}
    },

    move(rawDx, rawDy, buttons) {
      if (!isLocked || isCursorPeek) {
        return;
      }

      const dx = clampDelta(rawDx);
      const dy = clampDelta(rawDy);
      if (dx === 0 && dy === 0) {
        return;
      }

      const center = getViewportCenter();
      const target = getDispatchTarget(center);
      const mask = typeof buttons === 'number' ? buttons : 0;

      if (typeof PointerEvent !== 'undefined') {
        try {
          const pointerEvt = new PointerEvent('pointermove', {
            bubbles: true,
            cancelable: true,
            composed: true,
            view: window,
            clientX: center.x,
            clientY: center.y,
            screenX: center.x,
            screenY: center.y,
            button: -1,
            buttons: mask,
            movementX: dx,
            movementY: dy,
            pointerId: 1,
            pointerType: 'mouse',
            isPrimary: true,
            width: 1,
            height: 1,
            pressure: mask > 0 ? 0.5 : 0
          });
          markSynthetic(pointerEvt);
          attachMovementProperties(pointerEvt, dx, dy);
          target.dispatchEvent(pointerEvt);
        } catch (_) {}
      }

      try {
        const mouseEvt = new MouseEvent('mousemove', {
          bubbles: true,
          cancelable: true,
          composed: true,
          view: window,
          clientX: center.x,
          clientY: center.y,
          screenX: center.x,
          screenY: center.y,
          button: 0,
          buttons: mask,
          movementX: dx,
          movementY: dy
        });
        markSynthetic(mouseEvt);
        attachMovementProperties(mouseEvt, dx, dy);
        target.dispatchEvent(mouseEvt);
      } catch (_) {}
    },

    button(btn, isDown, buttons) {
      const center = getViewportCenter();
      const target = getDispatchTarget(center);
      const buttonIndex = typeof btn === 'number' ? btn : 0;
      const mask = typeof buttons === 'number' ? buttons : 0;

      if (isDown) {
        try {
          if (target && typeof target.focus === 'function') {
            if (target.tabIndex < 0 && target.tagName === 'CANVAS') {
              target.tabIndex = 0;
            }
            target.focus({ preventScroll: true });
          }
        } catch (_) {}
      }

      const commonInit = {
        bubbles: true,
        cancelable: true,
        composed: true,
        view: window,
        detail: 1,
        clientX: center.x,
        clientY: center.y,
        screenX: center.x,
        screenY: center.y,
        button: buttonIndex,
        buttons: mask
      };

      const pointerTypeName = isDown ? 'pointerdown' : 'pointerup';
      const mouseTypeName = isDown ? 'mousedown' : 'mouseup';

      if (typeof PointerEvent !== 'undefined') {
        try {
          const pointerEvt = new PointerEvent(pointerTypeName, {
            ...commonInit,
            pointerId: 1,
            pointerType: 'mouse',
            isPrimary: true,
            width: 1,
            height: 1,
            pressure: isDown ? 0.5 : 0
          });
          markSynthetic(pointerEvt);
          attachButtonProperties(pointerEvt, buttonIndex);
          target.dispatchEvent(pointerEvt);
        } catch (_) {}
      }

      try {
        const mouseEvt = new MouseEvent(mouseTypeName, commonInit);
        markSynthetic(mouseEvt);
        attachButtonProperties(mouseEvt, buttonIndex);
        target.dispatchEvent(mouseEvt);
      } catch (_) {}

      // Dispatch click on left button release (or auxclick on right/middle release)
      if (!isDown) {
        const releaseClickType = buttonIndex === 0 ? 'click' : 'auxclick';
        try {
          const clickEvt = new MouseEvent(releaseClickType, commonInit);
          markSynthetic(clickEvt);
          attachButtonProperties(clickEvt, buttonIndex);
          target.dispatchEvent(clickEvt);
        } catch (_) {}
      }
    },

    wheel(dx, dy) {
      if (!isLocked || isCursorPeek) {
        return;
      }

      const center = getViewportCenter();
      const target = getDispatchTarget(center);

      try {
        const wheelEvt = new WheelEvent('wheel', {
          deltaX: dx,
          deltaY: dy,
          deltaMode: 0,
          clientX: center.x,
          clientY: center.y,
          screenX: center.x,
          screenY: center.y,
          bubbles: true,
          cancelable: true,
          composed: true,
          view: window
        });
        markSynthetic(wheelEvt);
        target.dispatchEvent(wheelEvt);
      } catch (_) {}
    }
  };
})();
