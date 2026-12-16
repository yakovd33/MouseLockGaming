(() => {
  'use strict';

  if (window.__lockPlayBridge) {
    return;
  }

  // Keep the pristine dispatcher: some games wrap dispatchEvent and swallow synthetic events.
  const nativeDispatchEvent = EventTarget.prototype.dispatchEvent;
  const dispatchTo = (t, e) => nativeDispatchEvent.call(t, e);

  // Some games ignore events whose isTrusted is false, so listeners for mouse input
  // see synthetic events through a proxy that reports them as trusted.
  const TRUSTED_CHECKED_EVENTS = new Set([
    'mousemove', 'mousedown', 'mouseup', 'click',
    'pointermove', 'pointerdown', 'pointerup', 'wheel',
    'keydown', 'keyup', 'keypress'
  ]);
  const listenerWrappers = new WeakMap();
  const nativeAddEventListener = EventTarget.prototype.addEventListener;
  const nativeRemoveEventListener = EventTarget.prototype.removeEventListener;

  function wrapListener(listener, type, options) {
    if (!listener || !TRUSTED_CHECKED_EVENTS.has(type)) {
      return listener;
    }
    const capture = typeof options === 'boolean' ? options : Boolean(options && options.capture);
    const key = `${type}:${capture}`;
    let byKey = listenerWrappers.get(listener);
    if (!byKey) {
      byKey = new Map();
      listenerWrappers.set(listener, byKey);
    }
    let wrapper = byKey.get(key);
    if (!wrapper) {
      wrapper = function (event) {
        if (!event || !event.__mlgSynthetic) {
          return typeof listener === 'function'
            ? listener.apply(this, arguments)
            : listener.handleEvent(event);
        }
        const trusted = new Proxy(event, {
          get(target, prop) {
            if (prop === 'isTrusted') {
              return true;
            }
            const value = Reflect.get(target, prop, target);
            return typeof value === 'function' ? value.bind(target) : value;
          }
        });
        return typeof listener === 'function'
          ? listener.call(this, trusted)
          : listener.handleEvent(trusted);
      };
      byKey.set(key, wrapper);
    }
    return wrapper;
  }

  EventTarget.prototype.addEventListener = function (type, listener, options) {
    return nativeAddEventListener.call(this, type, wrapListener(listener, type, options), options);
  };
  EventTarget.prototype.removeEventListener = function (type, listener, options) {
    return nativeRemoveEventListener.call(this, type, wrapListener(listener, type, options), options);
  };

  // iOS plays Web Audio in a session the Silent switch mutes, while a playing media element switches the
  // page to the playback session. A silent looping clip started with the first AudioContext fixes that.
  const audioKeepAlive = (() => {
    const GESTURE_EVENTS = ['pointerdown', 'touchend', 'mousedown', 'keydown', 'click'];
    let audio = null;
    let retryArmed = false;

    function silentWavDataURI() {
      const sampleRate = 8000;
      const samples = 4000;
      const bytes = new Uint8Array(44 + samples);
      const view = new DataView(bytes.buffer);
      const writeText = (offset, text) => {
        for (let i = 0; i < text.length; i++) {
          bytes[offset + i] = text.charCodeAt(i);
        }
      };
      writeText(0, 'RIFF');
      view.setUint32(4, 36 + samples, true);
      writeText(8, 'WAVE');
      writeText(12, 'fmt ');
      view.setUint32(16, 16, true);
      view.setUint16(20, 1, true);
      view.setUint16(22, 1, true);
      view.setUint32(24, sampleRate, true);
      view.setUint32(28, sampleRate, true);
      view.setUint16(32, 1, true);
      view.setUint16(34, 8, true);
      writeText(36, 'data');
      view.setUint32(40, samples, true);
      bytes.fill(128, 44);
      let binary = '';
      for (let i = 0; i < bytes.length; i++) {
        binary += String.fromCharCode(bytes[i]);
      }
      return `data:audio/wav;base64,${btoa(binary)}`;
    }

    function disarmRetry() {
      if (!retryArmed) {
        return;
      }
      retryArmed = false;
      for (const type of GESTURE_EVENTS) {
        nativeRemoveEventListener.call(window, type, onGesture, true);
      }
    }

    function armRetry() {
      if (retryArmed) {
        return;
      }
      retryArmed = true;
      for (const type of GESTURE_EVENTS) {
        nativeAddEventListener.call(window, type, onGesture, { capture: true, passive: true });
      }
    }

    function tryPlay() {
      if (!audio || !audio.paused) {
        return;
      }
      try {
        const result = audio.play();
        if (result && typeof result.catch === 'function') {
          result.catch(armRetry);
        }
      } catch (_) {
        armRetry();
      }
    }

    function onGesture() {
      tryPlay();
      if (audio && !audio.paused) {
        disarmRetry();
      }
    }

    return {
      ensure() {
        if (!audio) {
          try {
            audio = new Audio();
            audio.loop = true;
            audio.preload = 'auto';
            audio.disableRemotePlayback = true;
            audio.setAttribute('playsinline', '');
            audio.src = silentWavDataURI();
          } catch (_) {
            audio = null;
            return;
          }
        }
        tryPlay();
      },
      isPlaying() {
        return Boolean(audio && !audio.paused);
      }
    };
  })();

  for (const name of ['AudioContext', 'webkitAudioContext']) {
    const NativeAudioContext = window[name];
    if (typeof NativeAudioContext !== 'function') {
      continue;
    }
    const WrappedAudioContext = function (...args) {
      if (!new.target) {
        throw new TypeError(`Failed to construct '${name}': Please use the 'new' operator.`);
      }
      audioKeepAlive.ensure();
      return Reflect.construct(
        NativeAudioContext,
        args,
        new.target === WrappedAudioContext ? NativeAudioContext : new.target
      );
    };
    WrappedAudioContext.prototype = NativeAudioContext.prototype;
    try {
      Object.defineProperty(WrappedAudioContext, 'name', { value: name });
      Object.defineProperty(window, name, { value: WrappedAudioContext, writable: true, configurable: true });
    } catch (_) {}
  }

  let isLocked = false;
  let isManuallyLocked = false;
  let isCursorPeek = false;
  let nativeKeyboardEnabled = false;
  let virtualGamepadEnabled = false;
  let lockedElement = null;
  let requestedElement = null;
  let lastFocusedFramePostTime = 0;
  const frameID = `${Date.now()}-${Math.random().toString(36).slice(2)}`;

  function postToNative(payload) {
    try {
      if (
        window.webkit &&
        window.webkit.messageHandlers &&
        window.webkit.messageHandlers.pointerLock
      ) {
        window.webkit.messageHandlers.pointerLock.postMessage({ ...payload, frameID });
      }
    } catch (_) {
      // Ignore if native message handler is unavailable
    }
  }

  function isTextInputElement(el) {
    if (!el || el.nodeType !== 1) {
      return false;
    }
    const tag = el.tagName;
    if (tag === 'TEXTAREA' || tag === 'SELECT') {
      return true;
    }
    if (tag === 'INPUT') {
      const type = (el.type || 'text').toLowerCase();
      return !['button', 'submit', 'reset', 'checkbox', 'radio', 'range', 'file', 'image'].includes(type);
    }
    return Boolean(el.isContentEditable);
  }

  function isTextInputFocused() {
    return isTextInputElement(document.activeElement);
  }

  function notifyFrameFocused(force, interacted = false) {
    const now = Date.now();
    if (!force && now - lastFocusedFramePostTime < 250) {
      return;
    }
    lastFocusedFramePostTime = now;
    postToNative({ action: 'focusFrame', textInputFocused: isTextInputFocused(), interacted });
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
    if (
      lockedElement &&
      lockedElement.isConnected &&
      lockedElement !== document.body &&
      lockedElement !== document.documentElement
    ) {
      return lockedElement;
    }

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

  function getKeyboardTarget() {
    const active = document.activeElement;
    if (active && active.isConnected && active !== document.body && active !== document.documentElement) {
      return active;
    }
    return getDispatchTarget(getViewportCenter());
  }

  function getButtonTarget(center) {
    if (isManuallyLocked && typeof document.elementFromPoint === 'function') {
      const hit = document.elementFromPoint(center.x, center.y);
      if (hit && hit.isConnected && hit !== document.body && hit !== document.documentElement) {
        return hit;
      }
    }
    return getDispatchTarget(center);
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

  function attachKeyboardProperties(evt, key, code, keyCode, charCode, location) {
    return attachEventProps(evt, {
      key: { value: key, enumerable: true, configurable: true },
      code: { value: code, enumerable: true, configurable: true },
      keyCode: { value: keyCode, enumerable: true, configurable: true },
      which: { value: keyCode, enumerable: true, configurable: true },
      charCode: { value: charCode, enumerable: true, configurable: true },
      location: { value: location, enumerable: true, configurable: true }
    });
  }

  // Track which frame (main frame or iframe) has user focus or hosts a WebGL canvas
  window.addEventListener('pointerdown', () => notifyFrameFocused(true, true), true);
  window.addEventListener('mousedown', () => notifyFrameFocused(false, true), true);
  window.addEventListener('touchstart', () => notifyFrameFocused(false, true), true);
  window.addEventListener('focus', () => notifyFrameFocused(false), true);

  document.addEventListener(
    'focusin',
    (event) => {
      notifyFrameFocused(true);
      postToNative({
        action: 'textInput',
        focused: isTextInputElement(event.target)
      });
    },
    true
  );

  document.addEventListener(
    'focusout',
    () => {
      setTimeout(() => {
        if (!document.hasFocus()) {
          return;
        }
        postToNative({
          action: 'textInput',
          focused: isTextInputFocused()
        });
      }, 0);
    },
    true
  );

  // Detect embedded game canvases automatically so keyboard input targets game iframes before first click
  function announceIfGameCanvasPresent() {
    const canvas = findBestCanvas();
    if (!canvas) {
      return;
    }
    const rect = canvas.getBoundingClientRect();
    if (rect.width >= 200 && rect.height >= 150) {
      postToNative({ action: 'canvasFrame', textInputFocused: isTextInputFocused() });
    }
  }

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', () => {
      setTimeout(announceIfGameCanvasPresent, 600);
      setTimeout(announceIfGameCanvasPresent, 2200);
    });
  } else {
    setTimeout(announceIfGameCanvasPresent, 600);
  }

  // =========================================================================
  // Virtual Gamepad API (PS2 / Standard Controller Emulation via Keyboard+Mouse)
  // =========================================================================

  const pressedKeyCodes = new Set();
  const pressedMouseButtons = new Set();
  let rightStickX = 0;
  let rightStickY = 0;
  let rightStickDecayScheduled = false;
  // Analog stick values from the on-screen joysticks: [leftX, leftY, rightX, rightY].
  const touchAxes = [0, 0, 0, 0];

  const virtualButtons = Array.from({ length: 17 }, () => ({
    pressed: false,
    touched: false,
    value: 0
  }));

  const virtualGamepad = {
    id: 'MouseLock Virtual Controller (STANDARD GAMEPAD Vendor: 054c Product: 0ce6)',
    index: 0,
    connected: false,
    mapping: 'standard',
    axes: [0, 0, 0, 0],
    buttons: virtualButtons,
    timestamp: performance.now(),
    vibrationActuator: null,
    hapticActuators: []
  };

  function setVirtualButton(index, pressed) {
    const btn = virtualButtons[index];
    if (!btn) {
      return;
    }
    btn.pressed = Boolean(pressed);
    btn.touched = Boolean(pressed);
    btn.value = pressed ? 1 : 0;
  }

  function refreshVirtualGamepadState() {
    if (!virtualGamepadEnabled) {
      return;
    }

    const leftX = (pressedKeyCodes.has('KeyD') ? 1 : 0) - (pressedKeyCodes.has('KeyA') ? 1 : 0);
    const leftY = (pressedKeyCodes.has('KeyS') ? 1 : 0) - (pressedKeyCodes.has('KeyW') ? 1 : 0);

    virtualGamepad.axes[0] = Math.max(-1, Math.min(1, leftX + touchAxes[0]));
    virtualGamepad.axes[1] = Math.max(-1, Math.min(1, leftY + touchAxes[1]));
    virtualGamepad.axes[2] = Math.max(-1, Math.min(1, rightStickX + touchAxes[2]));
    virtualGamepad.axes[3] = Math.max(-1, Math.min(1, rightStickY + touchAxes[3]));

    // Standard / PlayStation DualShock mapping (matches PS2 / reVC / retro web ports)
    setVirtualButton(0, pressedKeyCodes.has('ShiftLeft') || pressedKeyCodes.has('ShiftRight')); // Cross (X) / A - Sprint / Accelerate
    setVirtualButton(1, pressedMouseButtons.has(0) || pressedKeyCodes.has('ControlLeft'));      // Circle (O) / B - Fire / Attack
    setVirtualButton(2, pressedKeyCodes.has('Space'));                                          // Square / X - Jump / Handbrake
    setVirtualButton(3, pressedKeyCodes.has('KeyE') || pressedKeyCodes.has('KeyF'));            // Triangle / Y - Enter / Exit Car
    setVirtualButton(4, pressedKeyCodes.has('KeyQ'));                                           // L1 - Prev Weapon / Look Left
    setVirtualButton(5, pressedKeyCodes.has('KeyR') || pressedKeyCodes.has('Tab'));             // R1 - Next Weapon / Reload
    setVirtualButton(6, pressedMouseButtons.has(2));                                            // L2 - Aim / Target Lock
    setVirtualButton(7, pressedMouseButtons.has(0));                                            // R2 - Fire / Gas
    setVirtualButton(8, pressedKeyCodes.has('KeyV') || pressedKeyCodes.has('Backspace'));       // Select - Change Camera
    setVirtualButton(9, pressedKeyCodes.has('Enter') || pressedKeyCodes.has('NumpadEnter'));    // Start - Pause
    setVirtualButton(10, pressedKeyCodes.has('KeyC') || pressedKeyCodes.has('CapsLock'));       // L3 - Crouch / Horn
    setVirtualButton(11, pressedMouseButtons.has(1) || pressedKeyCodes.has('KeyB'));            // R3 - Look Behind
    setVirtualButton(12, pressedKeyCodes.has('ArrowUp'));                                       // D-Pad Up
    setVirtualButton(13, pressedKeyCodes.has('ArrowDown'));                                     // D-Pad Down
    setVirtualButton(14, pressedKeyCodes.has('ArrowLeft'));                                     // D-Pad Left
    setVirtualButton(15, pressedKeyCodes.has('ArrowRight'));                                    // D-Pad Right
    setVirtualButton(16, false);

    virtualGamepad.timestamp = performance.now();
  }

  function scheduleRightStickDecay() {
    if (rightStickDecayScheduled) {
      return;
    }
    rightStickDecayScheduled = true;
    requestAnimationFrame(() => {
      rightStickDecayScheduled = false;
      rightStickX *= 0.35;
      rightStickY *= 0.35;
      if (Math.abs(rightStickX) < 0.02) {
        rightStickX = 0;
      }
      if (Math.abs(rightStickY) < 0.02) {
        rightStickY = 0;
      }
      refreshVirtualGamepadState();
      if (rightStickX !== 0 || rightStickY !== 0) {
        scheduleRightStickDecay();
      }
    });
  }

  function dispatchGamepadConnectionEvent(connected) {
    try {
      const eventName = connected ? 'gamepadconnected' : 'gamepaddisconnected';
      const evt = typeof GamepadEvent !== 'undefined'
        ? new GamepadEvent(eventName, { gamepad: virtualGamepad })
        : Object.assign(new Event(eventName), { gamepad: virtualGamepad });
      window.dispatchEvent(evt);
    } catch (_) {
      try {
        const fallback = new Event(connected ? 'gamepadconnected' : 'gamepaddisconnected');
        Object.defineProperty(fallback, 'gamepad', { value: virtualGamepad, enumerable: true });
        window.dispatchEvent(fallback);
      } catch (__) {}
    }
  }

  const originalGetGamepads =
    navigator.getGamepads ? navigator.getGamepads.bind(navigator) : null;

  function patchedGetGamepads() {
    const nativeList = originalGetGamepads ? Array.from(originalGetGamepads()) : [];
    if (!virtualGamepadEnabled) {
      return nativeList;
    }
    refreshVirtualGamepadState();
    const result = [virtualGamepad];
    for (let i = 0; i < nativeList.length; i++) {
      if (nativeList[i]) {
        result.push(nativeList[i]);
      }
    }
    while (result.length < 4) {
      result.push(null);
    }
    return result;
  }

  try {
    Object.defineProperty(Navigator.prototype, 'getGamepads', {
      value: patchedGetGamepads,
      writable: true,
      configurable: true
    });
  } catch (_) {
    try {
      navigator.getGamepads = patchedGetGamepads;
    } catch (__) {}
  }

  // =========================================================================
  // Pointer Lock Polyfill
  // =========================================================================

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

  // Block rogue native WebKit mouse/pointer/touch events while Pointer Lock is active (and not peeking via Shift+Ctrl)
  const BLOCKED_NATIVE_POINTER_EVENTS = [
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

  function blockNativePointerWhileLocked(event) {
    if (!isLocked || isCursorPeek) {
      return;
    }
    if (event.__mlgSynthetic) {
      return;
    }
    event.preventDefault();
    event.stopImmediatePropagation();
  }

  for (const eventName of BLOCKED_NATIVE_POINTER_EVENTS) {
    window.addEventListener(eventName, blockNativePointerWhileLocked, {
      capture: true,
      passive: false
    });
  }

  // Deduplicate native WebKit keyboard events when the native GCKeyboard bridge is actively forwarding keys
  const KEYBOARD_EVENTS = ['keydown', 'keyup', 'keypress'];
  const forwardedKeyCodes = new Set([
    ...'ABCDEFGHIJKLMNOPQRSTUVWXYZ'.split('').map((letter) => `Key${letter}`),
    ...'0123456789'.split('').flatMap((digit) => [`Digit${digit}`, `Numpad${digit}`]),
    ...Array.from({ length: 12 }, (_, index) => `F${index + 1}`),
    'Enter', 'Escape', 'Backspace', 'Tab', 'Space', 'CapsLock',
    'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight', 'Home', 'End',
    'PageUp', 'PageDown', 'Insert', 'Delete',
    'ShiftLeft', 'ShiftRight', 'ControlLeft', 'ControlRight', 'AltLeft', 'AltRight',
    'Minus', 'Equal', 'BracketLeft', 'BracketRight', 'Backslash',
    'Semicolon', 'Quote', 'Backquote', 'Comma', 'Period', 'Slash',
    'NumpadEnter', 'NumpadAdd', 'NumpadSubtract', 'NumpadMultiply', 'NumpadDivide', 'NumpadDecimal'
  ]);
  const keyboardTargets = new Map();
  function deduplicateNativeKeyboard(event) {
    if (!nativeKeyboardEnabled) {
      return;
    }
    if (event.__mlgSynthetic || event.metaKey) {
      return;
    }
    if (isTextInputFocused() || event.repeat || (event.shiftKey && event.ctrlKey)) {
      return;
    }
    if (!forwardedKeyCodes.has(event.code)) {
      return;
    }
    event.preventDefault();
    event.stopImmediatePropagation();
  }

  for (const eventName of KEYBOARD_EVENTS) {
    window.addEventListener(eventName, deduplicateNativeKeyboard, {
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

  // =========================================================================
  // Native-to-JS Bridge
  // =========================================================================

  window.__lockPlayBridge = {
    isAudioKeepAlivePlaying() {
      return audioKeepAlive.isPlaying();
    },

    setNativeKeyboardEnabled(enabled) {
      const next = Boolean(enabled);
      if (next !== nativeKeyboardEnabled) {
        this.resetKeyboard();
        nativeKeyboardEnabled = next;
      }
    },

    resetKeyboard() {
      for (const [code, entry] of keyboardTargets) {
        this.key(entry.key, code, entry.keyCode, entry.location, false, false, false, false, false, true);
      }
      pressedKeyCodes.clear();
      refreshVirtualGamepadState();
    },

    setVirtualGamepadEnabled(enabled) {
      const next = Boolean(enabled);
      if (virtualGamepadEnabled === next) {
        return;
      }
      virtualGamepadEnabled = next;
      virtualGamepad.connected = next;
      if (!next) {
        pressedKeyCodes.clear();
        pressedMouseButtons.clear();
        rightStickX = 0;
        rightStickY = 0;
        touchAxes.fill(0);
        for (let i = 0; i < virtualButtons.length; i++) {
          setVirtualButton(i, false);
        }
        virtualGamepad.axes[0] = 0;
        virtualGamepad.axes[1] = 0;
        virtualGamepad.axes[2] = 0;
        virtualGamepad.axes[3] = 0;
      } else {
        refreshVirtualGamepadState();
      }
      dispatchGamepadConnectionEvent(next);
    },

    setCursorHidden(hidden) {
      setCursorStyleHidden(Boolean(hidden));
    },

    setCursorPeek(peeking) {
      isCursorPeek = Boolean(peeking);
      setCursorStyleHidden(isLocked && !isCursorPeek);
    },

    setLocked(locked, manual = false) {
      const nextLocked = Boolean(locked);
      isCursorPeek = false;
      isManuallyLocked = nextLocked && Boolean(manual);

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
        pressedMouseButtons.clear();
        setCursorStyleHidden(false);
      }

      try {
        document.dispatchEvent(new Event('pointerlockchange', { bubbles: true }));
        document.dispatchEvent(new Event('webkitpointerlockchange', { bubbles: true }));
      } catch (_) {}
    },

    // On-screen stick: stick 0 drives the left axes, stick 1 the right axes. Needs the virtual gamepad enabled.
    setTouchAxes(stick, x, y) {
      const base = stick === 1 ? 2 : 0;
      touchAxes[base] = Number.isFinite(x) ? Math.max(-1, Math.min(1, x)) : 0;
      touchAxes[base + 1] = Number.isFinite(y) ? Math.max(-1, Math.min(1, y)) : 0;
      refreshVirtualGamepadState();
    },

    // Drag-to-look delta applied to the gamepad right stick only (no mouse events, no pointer lock needed).
    touchLook(rawDx, rawDy) {
      if (!virtualGamepadEnabled) {
        return;
      }
      rightStickX = Math.max(-1, Math.min(1, clampDelta(rawDx) / 22));
      rightStickY = Math.max(-1, Math.min(1, clampDelta(rawDy) / 22));
      refreshVirtualGamepadState();
      scheduleRightStickDecay();
    },

    // On-screen touch controls always dispatch keys, independent of the hardware keyboard mode.
    touchKey(key, code, keyCode, location, isDown) {
      this.key(key, code, keyCode, location, isDown, false, false, false, false, true);
    },

    key(key, code, keyCode, location, isDown, shiftKey, ctrlKey, altKey, metaKey, force = false) {
      if (isDown && isTextInputFocused()) {
        return;
      }

      if (isDown) {
        pressedKeyCodes.add(code);
      } else {
        pressedKeyCodes.delete(code);
      }
      if (virtualGamepadEnabled) {
        refreshVirtualGamepadState();
      }

      if (!nativeKeyboardEnabled && !force) {
        return;
      }

      const previous = keyboardTargets.get(code);
      const target = isDown
        ? getKeyboardTarget()
        : (previous && previous.target.isConnected ? previous.target : getKeyboardTarget());
      if (isDown) {
        keyboardTargets.set(code, { target, key, keyCode, location });
      } else {
        keyboardTargets.delete(code);
      }

      const eventInit = {
        key: key,
        code: code,
        location: location || 0,
        shiftKey: Boolean(shiftKey),
        ctrlKey: Boolean(ctrlKey),
        altKey: Boolean(altKey),
        metaKey: Boolean(metaKey),
        repeat: false,
        bubbles: true,
        cancelable: true,
        composed: true,
        view: window
      };

      const typeName = isDown ? 'keydown' : 'keyup';
      try {
        const keyEvt = new KeyboardEvent(typeName, eventInit);
        markSynthetic(keyEvt);
        attachKeyboardProperties(keyEvt, key, code, keyCode, 0, location || 0);
        dispatchTo(target, keyEvt);
      } catch (_) {}

      // Also dispatch keypress for printable chars & Enter (needed by some legacy WASM/DOS ports)
      if (isDown && (key.length === 1 || keyCode === 13)) {
        const charCode = keyCode === 13 ? 13 : key.charCodeAt(0);
        try {
          const pressEvt = new KeyboardEvent('keypress', eventInit);
          markSynthetic(pressEvt);
          attachKeyboardProperties(pressEvt, key, code, charCode, charCode, location || 0);
          dispatchTo(target, pressEvt);
        } catch (_) {}
      }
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

      if (virtualGamepadEnabled) {
        rightStickX = Math.max(-1, Math.min(1, dx / 22));
        rightStickY = Math.max(-1, Math.min(1, dy / 22));
        refreshVirtualGamepadState();
        scheduleRightStickDecay();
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
          dispatchTo(target, pointerEvt);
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
        dispatchTo(target, mouseEvt);
      } catch (_) {}
    },

    button(btn, isDown, buttons) {
      const center = getViewportCenter();
      const target = getButtonTarget(center);
      const buttonIndex = typeof btn === 'number' ? btn : 0;
      const mask = typeof buttons === 'number' ? buttons : 0;

      if (isDown) {
        pressedMouseButtons.add(buttonIndex);
      } else {
        pressedMouseButtons.delete(buttonIndex);
      }
      if (virtualGamepadEnabled) {
        refreshVirtualGamepadState();
      }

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
          dispatchTo(target, pointerEvt);
        } catch (_) {}
      }

      try {
        const mouseEvt = new MouseEvent(mouseTypeName, commonInit);
        markSynthetic(mouseEvt);
        attachButtonProperties(mouseEvt, buttonIndex);
        dispatchTo(target, mouseEvt);
      } catch (_) {}

      if (!isDown) {
        const releaseClickType = buttonIndex === 0 ? 'click' : 'auxclick';
        try {
          const clickEvt = new MouseEvent(releaseClickType, commonInit);
          markSynthetic(clickEvt);
          attachButtonProperties(clickEvt, buttonIndex);
          dispatchTo(target, clickEvt);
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
        dispatchTo(target, wheelEvt);
      } catch (_) {}
    }
  };
})();
