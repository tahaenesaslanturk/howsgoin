// HowsGoin — WhatsApp Web sayfa betiği (Mac ve Windows ortak).
// Belge başında çalışır. Yer tutucular (__WL_…__) yerel uygulama tarafından JSON değerlerle doldurulur.
(function () {
  if (window.__wl) return;
  var SELECTORS = __WL_SELECTORS__;
  var attrs = __WL_ATTRS__;
  var blur = __WL_BLUR__;
  var active = __WL_ACTIVE__;

  // ---- Gizlilik CSS'i: tüm kurallar <html data-wl="…"> niteliğine bağlı; WhatsApp'ın sınıflarına dokunulmaz.
  function buildCSS() {
    var css = ':root { --wl-blur: 8px; --wl-delay: 0.3s; }\n' +
      ':root[data-wl~="nodelay"] { --wl-delay: 0s; }\n' +
      ':root[data-wl~="locked"] #app { filter: blur(40px) grayscale(0.5) !important; pointer-events: none !important; }\n';
    var all = [];
    Object.keys(SELECTORS).forEach(function (key) {
      if (key.charAt(0) === '_') return;
      var list = SELECTORS[key].join(',\n  ');
      all = all.concat(SELECTORS[key]);
      css += ':root[data-wl~="on"][data-wl~="' + key + '"] :is(\n  ' + list + '\n) {\n' +
        '  filter: blur(var(--wl-blur)) grayscale(1); transition: filter 0.15s ease; transition-delay: 0s;\n}\n' +
        ':root[data-wl~="on"][data-wl~="' + key + '"][data-wl~="hover"] :is(\n  ' + list + '\n):hover {\n' +
        '  filter: none; transition-delay: var(--wl-delay);\n}\n';
    });
    var every = all.join(',\n  ');
    css += ':root[data-wl~="reveal"] :is(\n  ' + every + '\n),\n' +
      ':root[data-wl~="apphover"] body:hover :is(\n  ' + every + '\n) {\n' +
      '  filter: none !important; transition-delay: 0s !important;\n}\n' +
      '[data-testid="cell-frame-title"], [data-testid="cell-frame-secondary"] > div:first-child { overflow: visible !important; }\n';
    return css;
  }
  var css = buildCSS();

  // ---- Görünürlük: HowsGoin penceresi önde değilken sayfa "gizli" görünür; WhatsApp seni aktif saymaz
  // ve bildirimleri telefona gönderir. Arama sürerken sayfa her zaman "görünür" kalır, yoksa arama düşebilir.
  var inCall = false;
  function shown() { return active || inCall; }
  var origHasFocus = Document.prototype.hasFocus;
  try {
    Object.defineProperty(Document.prototype, 'hidden', { configurable: true, get: function () { return !shown(); } });
    Object.defineProperty(Document.prototype, 'visibilityState', { configurable: true, get: function () { return shown() ? 'visible' : 'hidden'; } });
    Document.prototype.hasFocus = function () { return shown() && origHasFocus.call(this); };
  } catch (e) {}
  function setActive(a) {
    if (a === active) return;
    var before = shown();
    active = a;
    if (shown() === before) return; // arama sürüyor: sayfaya hiçbir şey bildirilmez
    document.dispatchEvent(new Event('visibilitychange'));
    window.dispatchEvent(new Event(a ? 'focus' : 'blur'));
  }

  // ---- Arama algılama: mikrofon/kamera açık ya da WebRTC bağlantısı kuruluysa "aramada".
  // Yerel uygulamaya bildirilir; aramada otomatik kilit devreye girmez.
  var tracks = new Set(), pcs = new Set(), poll = null;
  function post(v) {
    try { window.webkit.messageHandlers.howsgoin.postMessage({ call: v }); } catch (e) {}
    try { window.chrome.webview.postMessage(JSON.stringify({ call: v })); } catch (e) {}
  }
  function checkCall() {
    tracks.forEach(function (t) { if (t.readyState !== 'live') tracks.delete(t); });
    var connected = false;
    pcs.forEach(function (pc) {
      var s = pc.connectionState || pc.iceConnectionState;
      if (s === 'closed' || s === 'failed' || pc.signalingState === 'closed') pcs.delete(pc);
      else if (s === 'connecting' || s === 'connected' || s === 'checking' || s === 'completed' || s === 'disconnected') connected = true;
    });
    var now = tracks.size > 0 || connected;
    if (tracks.size || pcs.size) { if (!poll) poll = setInterval(checkCall, 1500); }
    else if (poll) { clearInterval(poll); poll = null; }
    if (now === inCall) return;
    var before = shown();
    inCall = now;
    if (shown() !== before) document.dispatchEvent(new Event('visibilitychange'));
    post(now);
  }
  try {
    var md = navigator.mediaDevices;
    if (md && md.getUserMedia) {
      var origGUM = md.getUserMedia;
      md.getUserMedia = function () {
        return origGUM.apply(this, arguments).then(function (stream) {
          stream.getTracks().forEach(function (t) { tracks.add(t); t.addEventListener('ended', checkCall); });
          checkCall();
          return stream;
        });
      };
    }
    var NativePC = window.RTCPeerConnection;
    if (NativePC) {
      var PC = function RTCPeerConnection() {
        var pc = Reflect.construct(NativePC, arguments, new.target || NativePC);
        pcs.add(pc);
        pc.addEventListener('connectionstatechange', checkCall);
        pc.addEventListener('iceconnectionstatechange', checkCall);
        pc.addEventListener('signalingstatechange', checkCall);
        checkCall();
        return pc;
      };
      PC.prototype = NativePC.prototype;
      Object.setPrototypeOf(PC, NativePC);
      window.RTCPeerConnection = PC;
      if (window.webkitRTCPeerConnection) window.webkitRTCPeerConnection = PC;
    }
  } catch (e) {}

  // ---- Stil öğesi: WhatsApp kaldırırsa yeniden eklenir
  function ensure() {
    var el = document.getElementById('wl-style');
    if (!el) {
      el = document.createElement('style');
      el.id = 'wl-style';
      el.textContent = css;
      (document.head || document.documentElement).appendChild(el);
    }
  }

  // ---- ⌃ Ctrl basılıyken tümünü göster ("ctrlreveal" belirteci varsa sayfa içinde yönetilir)
  var revealHeld = false;
  function render() {
    var a = attrs;
    if (revealHeld && (' ' + attrs + ' ').indexOf(' ctrlreveal ') >= 0 && (' ' + attrs + ' ').indexOf(' locked ') < 0) a += ' reveal';
    document.documentElement.setAttribute('data-wl', a);
    document.documentElement.style.setProperty('--wl-blur', blur + 'px');
    ensure();
  }
  function onlyCtrl(e) { return e.ctrlKey && !e.altKey && !e.shiftKey && !e.metaKey; }
  window.addEventListener('keydown', function (e) { if (e.key === 'Control' && onlyCtrl(e) && !revealHeld) { revealHeld = true; render(); } }, true);
  window.addEventListener('keyup', function (e) { if (e.key === 'Control' && revealHeld) { revealHeld = false; render(); } }, true);
  window.addEventListener('keydown', function (e) { if (e.key !== 'Control' && revealHeld) { revealHeld = false; render(); } }, true);
  window.addEventListener('blur', function () { if (revealHeld) { revealHeld = false; render(); } });

  window.__wl = {
    set: function (a, b) { attrs = a; blur = b; render(); },
    setActive: setActive,
    inCall: function () { return inCall; },
    // Tanılama: her seçicinin kaç öğe yakaladığı (içerik okunmaz)
    count: function () {
      var r = {};
      Object.keys(SELECTORS).forEach(function (key) {
        if (key.charAt(0) === '_') return;
        SELECTORS[key].forEach(function (s) {
          try { r[key + ' | ' + s] = document.querySelectorAll(s).length; } catch (e) { r[key + ' | ' + s] = 'ERR'; }
        });
      });
      r._pane = !!document.getElementById('pane-side');
      r._main = !!document.getElementById('main');
      r._style = !!document.getElementById('wl-style');
      r._attr = document.documentElement.getAttribute('data-wl');
      r._visibility = document.visibilityState;
      r._inCall = inCall;
      return JSON.stringify(r);
    }
  };
  render();
  new MutationObserver(ensure).observe(document.documentElement, { childList: true });
  document.addEventListener('DOMContentLoaded', function () {
    ensure();
    new MutationObserver(ensure).observe(document.head, { childList: true });
  });
})();
