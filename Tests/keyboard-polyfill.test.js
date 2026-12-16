const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(
  path.join(__dirname, '../MouseLockGaming/Resources/PointerLockPolyfill.js'),
  'utf8'
);

function createPage({ audio = false, blockAutoplay = false } = {}) {
  class TestEvent {
    constructor(type, options = {}) {
      this.type = type;
      Object.assign(this, options);
      this.defaultPrevented = false;
    }
    preventDefault() { this.defaultPrevented = true; }
    stopImmediatePropagation() { this.stopped = true; }
  }
  class EventTarget {
    constructor() {
      this.listeners = new Map();
      this.events = [];
    }
    addEventListener(type, handler) {
      const handlers = this.listeners.get(type) || [];
      handlers.push(handler);
      this.listeners.set(type, handlers);
    }
    removeEventListener() {}
    dispatchEvent(event) {
      this.events.push(event);
      for (const handler of this.listeners.get(event.type) || []) {
        handler(event);
        if (event.stopped) break;
      }
      return !event.defaultPrevented;
    }
  }
  class Element extends EventTarget {
    constructor(tagName) {
      super();
      this.nodeType = 1;
      this.tagName = tagName;
      this.isConnected = true;
    }
    getBoundingClientRect() { return { width: 300, height: 200 }; }
  }
  class Document extends EventTarget {
    constructor() {
      super();
      this.body = new Element('BODY');
      this.documentElement = new Element('HTML');
      this.activeElement = this.body;
      this.readyState = 'loading';
      this.canvas = new Element('CANVAS');
    }
    querySelectorAll() { return [this.canvas]; }
    hasFocus() { return true; }
  }
  class Navigator {}

  const document = new Document();
  const window = new EventTarget();
  const messages = [];
  window.innerWidth = 800;
  window.innerHeight = 600;
  window.webkit = { messageHandlers: { pointerLock: { postMessage: (message) => messages.push(message) } } };
  const navigator = new Navigator();
  const scheduled = [];
  const audioElements = [];
  const audioState = { blocked: blockAutoplay };
  class FakeAudioContext {}
  class FakeAudio {
    constructor() {
      this.paused = true;
      audioElements.push(this);
    }
    setAttribute() {}
    play() {
      if (audioState.blocked) {
        return Promise.reject(new Error('NotAllowedError'));
      }
      this.paused = false;
      return Promise.resolve();
    }
  }
  if (audio) {
    window.AudioContext = FakeAudioContext;
  }
  const context = {
    window, document, navigator, EventTarget, Element, Document, Navigator,
    Event: TestEvent, KeyboardEvent: TestEvent, MouseEvent: TestEvent, PointerEvent: TestEvent,
    performance: { now: () => 1 },
    btoa: (value) => Buffer.from(value, 'binary').toString('base64'),
    setTimeout: (callback) => scheduled.push(callback),
    requestAnimationFrame: () => {}
  };
  if (audio) {
    context.Audio = FakeAudio;
  }
  vm.runInNewContext(source, context);
  return { window, document, navigator, messages, scheduled, Event: TestEvent, audioElements, audioState, FakeAudioContext };
}

function key(bridge, code, isDown) {
  bridge.key('w', code, 87, 0, isDown, false, false, false, false);
}

test('default mode leaves native keyboard events alone while updating the virtual gamepad', () => {
  const { window, document, navigator, Event } = createPage();
  const bridge = window.__lockPlayBridge;
  bridge.setVirtualGamepadEnabled(true);
  const native = new Event('keydown', { code: 'KeyW' });
  window.dispatchEvent(native);
  assert.equal(native.defaultPrevented, false);
  key(bridge, 'KeyW', true);
  assert.equal(document.canvas.events.length, 0);
  assert.equal(navigator.getGamepads()[0].axes[1], -1);
  key(bridge, 'KeyW', false);
  assert.equal(navigator.getGamepads()[0].axes[1], 0);
});

test('compatibility mode forwards mapped keys to the focused element and preserves keyup on text focus', () => {
  const { window, document, Event } = createPage();
  const bridge = window.__lockPlayBridge;
  const game = new document.canvas.constructor('DIV');
  document.activeElement = game;
  bridge.setNativeKeyboardEnabled(true);

  const native = new Event('keydown', { code: 'KeyW' });
  window.dispatchEvent(native);
  assert.equal(native.defaultPrevented, true);
  key(bridge, 'KeyW', true);
  assert.deepEqual(game.events.map((event) => event.type), ['keydown', 'keypress']);
  assert.equal(game.events[0].keyCode, 87);

  document.activeElement = new document.canvas.constructor('INPUT');
  key(bridge, 'KeyW', false);
  assert.deepEqual(game.events.map((event) => event.type), ['keydown', 'keypress', 'keyup']);
  key(bridge, 'KeyW', true);
  assert.equal(game.events.length, 3);
  const textEvent = new Event('keydown', { code: 'KeyW' });
  window.dispatchEvent(textEvent);
  assert.equal(textEvent.defaultPrevented, false);
});

test('touch keys reach the game without compatibility mode and are released on reset', () => {
  const { window, document, navigator } = createPage();
  const bridge = window.__lockPlayBridge;
  const game = new document.canvas.constructor('DIV');
  document.activeElement = game;
  bridge.setVirtualGamepadEnabled(true);

  bridge.touchKey('w', 'KeyW', 87, 0, true);
  assert.deepEqual(game.events.map((event) => event.type), ['keydown', 'keypress']);
  assert.equal(game.events[0].code, 'KeyW');
  assert.equal(navigator.getGamepads()[0].axes[1], -1);

  bridge.resetKeyboard();
  assert.deepEqual(game.events.map((event) => event.type), ['keydown', 'keypress', 'keyup']);
  assert.equal(navigator.getGamepads()[0].axes[1], 0);

  bridge.touchKey('w', 'KeyW', 87, 0, true);
  bridge.touchKey('w', 'KeyW', 87, 0, false);
  assert.equal(game.events.at(-1).type, 'keyup');
});

test('touch sticks and look drive the virtual gamepad axes and release cleanly', () => {
  const { window, navigator } = createPage();
  const bridge = window.__lockPlayBridge;
  bridge.touchLook(22, -22);
  assert.equal(navigator.getGamepads().length, 0);

  bridge.setVirtualGamepadEnabled(true);
  bridge.setTouchAxes(0, 0.5, -1);
  bridge.setTouchAxes(1, -0.25, 0.75);
  assert.deepEqual(Array.from(navigator.getGamepads()[0].axes), [0.5, -1, -0.25, 0.75]);

  key(bridge, 'KeyW', true);
  bridge.setTouchAxes(0, 0, 0.5);
  assert.equal(navigator.getGamepads()[0].axes[1], -0.5);
  bridge.setTouchAxes(1, 0, 0);
  bridge.touchLook(11, 0);
  assert.equal(navigator.getGamepads()[0].axes[2], 0.5);
  bridge.setVirtualGamepadEnabled(false);
  bridge.setVirtualGamepadEnabled(true);
  assert.deepEqual(Array.from(navigator.getGamepads()[0].axes), [0, 0, 0, 0]);
});

test('games that require trusted key events see synthetic keys as trusted', () => {
  const { window, document } = createPage();
  const bridge = window.__lockPlayBridge;
  const game = new document.canvas.constructor('DIV');
  document.activeElement = game;
  const seen = [];
  game.addEventListener('keydown', (event) => seen.push(event.isTrusted));
  bridge.touchKey('w', 'KeyW', 87, 0, true);
  assert.deepEqual(seen, [true]);
});

test('creating an AudioContext starts a silent keep-alive clip, retrying after a blocked autoplay', async () => {
  const { window, audioElements, FakeAudioContext } = createPage({ audio: true });
  const bridge = window.__lockPlayBridge;
  assert.equal(audioElements.length, 0);

  const first = new window.AudioContext();
  assert.ok(first instanceof FakeAudioContext);
  assert.equal(audioElements.length, 1);
  assert.ok(audioElements[0].src.startsWith('data:audio/wav;base64,UklGR'));
  assert.equal(audioElements[0].loop, true);
  await Promise.resolve();
  assert.equal(bridge.isAudioKeepAlivePlaying(), true);
  new window.AudioContext();
  assert.equal(audioElements.length, 1);
  assert.throws(() => window.AudioContext(), /'new' operator/);

  const blocked = createPage({ audio: true, blockAutoplay: true });
  new blocked.window.AudioContext();
  await Promise.resolve();
  await Promise.resolve();
  assert.equal(blocked.window.__lockPlayBridge.isAudioKeepAlivePlaying(), false);
  blocked.audioState.blocked = false;
  blocked.window.dispatchEvent(new blocked.Event('pointerdown'));
  assert.equal(blocked.window.__lockPlayBridge.isAudioKeepAlivePlaying(), true);
});

test('compatibility mode leaves unmapped, repeated and command-modified native keys alone', () => {
  const { window, Event } = createPage();
  window.__lockPlayBridge.setNativeKeyboardEnabled(true);
  for (const options of [
    { code: 'F13' },
    { code: 'KeyW', repeat: true },
    { code: 'KeyW', metaKey: true }
  ]) {
    const event = new Event('keydown', options);
    window.dispatchEvent(event);
    assert.equal(event.defaultPrevented, false);
  }
});

test('switching modes or frames releases held synthetic keys and virtual controls', () => {
  const { window, document, navigator } = createPage();
  const bridge = window.__lockPlayBridge;
  bridge.setVirtualGamepadEnabled(true);
  bridge.setNativeKeyboardEnabled(true);
  key(bridge, 'KeyW', true);
  assert.equal(navigator.getGamepads()[0].axes[1], -1);
  bridge.setNativeKeyboardEnabled(false);
  assert.deepEqual(document.canvas.events.map((event) => event.type), ['keydown', 'keypress', 'keyup']);
  assert.equal(navigator.getGamepads()[0].axes[1], 0);

  key(bridge, 'KeyW', true);
  assert.equal(navigator.getGamepads()[0].axes[1], -1);
  bridge.resetKeyboard();
  assert.equal(navigator.getGamepads()[0].axes[1], 0);
});

test('frame announcements distinguish canvas discovery from user interaction', () => {
  const { window, document, messages, scheduled, Event } = createPage();
  document.dispatchEvent(new Event('DOMContentLoaded'));
  scheduled.forEach((callback) => callback());
  window.dispatchEvent(new Event('pointerdown'));
  assert.equal(messages[0].action, 'canvasFrame');
  assert.equal(messages.at(-1).action, 'focusFrame');
  assert.equal(messages.at(-1).interacted, true);
  assert.equal(messages[0].frameID, messages.at(-1).frameID);
});

test('manual lock sends clicks to a centered menu overlay instead of the game canvas', () => {
  const { window, document } = createPage();
  const menu = new document.canvas.constructor('DIV');
  document.elementFromPoint = (x, y) => {
    assert.equal(x, 400);
    assert.equal(y, 300);
    return menu;
  };
  const bridge = window.__lockPlayBridge;
  bridge.setLocked(true, true);
  bridge.button(0, true, 1);
  bridge.button(0, false, 0);
  assert.deepEqual(menu.events.map((event) => event.type), [
    'pointerdown', 'mousedown', 'pointerup', 'mouseup', 'click'
  ]);
  assert.equal(document.canvas.events.length, 0);
});

test('game-requested lock and background hits keep routing clicks to the canvas', () => {
  const { window, document } = createPage();
  const menu = new document.canvas.constructor('DIV');
  document.elementFromPoint = () => menu;
  const bridge = window.__lockPlayBridge;
  bridge.setLocked(true, false);
  bridge.button(0, true, 1);
  assert.equal(document.canvas.events.at(-1).type, 'mousedown');
  assert.equal(menu.events.length, 0);

  document.canvas.events.length = 0;
  document.elementFromPoint = () => document.body;
  bridge.setLocked(true, true);
  bridge.button(0, true, 1);
  assert.equal(document.canvas.events.at(-1).type, 'mousedown');
});

test('games that require trusted mouse events see synthetic moves as trusted', () => {
  const { window, document } = createPage();
  const seen = [];
  const listener = (event) => seen.push(event.isTrusted);
  document.canvas.addEventListener('mousemove', listener);
  const bridge = window.__lockPlayBridge;
  bridge.setLocked(true, false);
  bridge.move(5, 3, 0);
  assert.deepEqual(seen, [true]);
});

test('Move & Look keeps movement held during camera turns and releases each stick independently', () => {
  const { window, document, navigator } = createPage();
  const bridge = window.__lockPlayBridge;
  document.activeElement = document.canvas;
  bridge.touchKey('w', 'KeyW', 87, 0, true);
  bridge.setLocked(true, true);
  bridge.move(12, -8, 0);
  bridge.move(12, -8, 0);
  bridge.setCursorPeek(true);
  bridge.move(12, -8, 0);
  bridge.touchKey('w', 'KeyW', 87, 0, false);
  const events = document.canvas.events.filter(e => ['keydown', 'mousemove', 'keyup'].includes(e.type));
  assert.deepEqual(events.map(e => e.type), ['keydown', 'mousemove', 'mousemove', 'keyup']);
  assert.equal(events[1].movementX, 12);
  assert.equal(events[1].movementY, -8);

  bridge.setLocked(false);
  bridge.setVirtualGamepadEnabled(true);
  bridge.setTouchAxes(0, 0, -1);
  bridge.setTouchAxes(1, 0.6, 0.2);
  bridge.setTouchAxes(0, 0, 0);
  assert.deepEqual(Array.from(navigator.getGamepads()[0].axes), [0, 0, 0.6, 0.2]);
  bridge.setTouchAxes(1, 0, 0);
  assert.deepEqual(Array.from(navigator.getGamepads()[0].axes), [0, 0, 0, 0]);
});
