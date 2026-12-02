import Foundation

/// WhatsApp Web için öğe bazlı gizlilik CSS'i. Bulanıklık doğrudan öğelerin kendisine uygulanır
/// (`filter: blur`), bu yüzden kaydırırken içerikle birlikte hareket eder.
///
/// Seçicilerin bir kısmı "Privacy Extension for WhatsApp Web" projesinden alınmıştır:
/// Copyright (c) 2024 Lukas Lenhardt — MIT lisansı — https://github.com/LukasLen/Privacy-Extension-For-WhatsApp-Web
/// Onlara ek olarak, WhatsApp sürüm değiştirdikçe bozulmasın diye kalıcı nitelik/sınıf seçicileri de kullanılır.
enum PrivacyCSS {
    struct Category {
        let key: String
        let selectors: [String]
    }

    static let categories: [Category] = [
        Category(key: "msg", selectors: [
            // WhatsApp Web 2026: kalıcı data-testid nitelikleri
            "[data-testid=\"msg-container\"]",
            // eklenti (eski sürümler)
            "div._amk4 > ._amk6",
            "div._amk4 ._am2s",
        ]),
        Category(key: "preview", selectors: [
            "[data-testid=\"last-msg-status\"]",
            "[data-testid=\"cell-frame-secondary\"] > div:first-child",
            "div._ak8k",
        ]),
        Category(key: "name", selectors: [
            "[data-testid=\"cell-frame-title\"]",
            "[data-testid=\"conversation-info-header-content\"]",
            "[data-testid=\"msg-container\"] [data-testid*=\"author\"]",
            "div[role=\"listitem\"] ._ak8q",
            "div[role=\"dialog\"] ._ak8q",
            "div[role=\"dialog\"] div.copyable-text",
            "div._ahxj",
        ]),
        Category(key: "photo", selectors: [
            "[data-testid=\"cell-frame-container\"] > div:first-child",
            "[data-testid=\"conversation-header-avatar\"]",
            "[data-testid*=\"avatar\"]",
            "div[role=\"listitem\"] ._ak8h",
            "div[role=\"dialog\"] ._ak8h",
        ]),
        Category(key: "input", selectors: [
            "[data-testid=\"compose-box\"] [contenteditable=\"true\"]",
            "footer div[contenteditable=\"true\"]",
        ]),
        Category(key: "media", selectors: [
            "[data-testid=\"msg-container\"] :is(img:not(.emoji), video, canvas)",
            "[data-testid*=\"thumb\"]",
            "[data-testid*=\"audio\"]",
            "[data-testid*=\"ptt\"]",
            "div._ajuf._ajuh._ajug > div",
        ]),
    ]

    /// Tüm kurallar `<html data-wl="…">` niteliğine bağlıdır; WhatsApp'ın kendi sınıflarına dokunulmaz.
    static let stylesheet: String = {
        var css = """
        :root { --wl-blur: 8px; --wl-delay: 0.3s; }
        :root[data-wl~="nodelay"] { --wl-delay: 0s; }
        /* Kilitliyken sayfanın tamamı */
        :root[data-wl~="locked"] #app { filter: blur(40px) grayscale(0.5) !important; pointer-events: none !important; }

        """
        var all: [String] = []
        for c in categories {
            let list = c.selectors.joined(separator: ",\n  ")
            all += c.selectors
            css += """
            :root[data-wl~="on"][data-wl~="\(c.key)"] :is(
              \(list)
            ) {
              filter: blur(var(--wl-blur)) grayscale(1);
              transition: filter 0.15s ease;
              transition-delay: 0s;
            }
            :root[data-wl~="on"][data-wl~="\(c.key)"][data-wl~="hover"] :is(
              \(list)
            ):hover {
              filter: none;
              transition-delay: var(--wl-delay);
            }

            """
        }
        let everything = all.joined(separator: ",\n  ")
        css += """
        /* ⌃ Control basılı ya da fare pencere üzerindeyken tümünü göster */
        :root[data-wl~="reveal"] :is(
          \(everything)
        ),
        :root[data-wl~="apphover"] body:hover :is(
          \(everything)
        ) {
          filter: none !important;
          transition-delay: 0s !important;
        }
        /* Bulanıklığın kenarlardan kırpılmaması */
        [data-testid="cell-frame-title"], [data-testid="cell-frame-secondary"] > div:first-child { overflow: visible !important; }

        """
        return css
    }()

    /// Belge başında çalışan betik: stil öğesini ekler, `window.__wl` ile durumu günceller,
    /// WhatsApp stil öğesini kaldırırsa yeniden ekler.
    static func bootstrap(attributes: String, blur: Int, active: Bool) -> String {
        let cssJSON = jsonString(stylesheet)
        return """
        (function () {
          if (window.__wl) return;
          var css = \(cssJSON);

          // Görünürlük: WhatsLock penceresi öne değilken sayfa "gizli" görünür; WhatsApp seni aktif saymaz
          // ve bildirimleri telefona gönderir.
          var active = \(active ? "true" : "false");
          var origHasFocus = Document.prototype.hasFocus;
          try {
            Object.defineProperty(Document.prototype, 'hidden', { configurable: true, get: function () { return !active; } });
            Object.defineProperty(Document.prototype, 'visibilityState', { configurable: true, get: function () { return active ? 'visible' : 'hidden'; } });
            Document.prototype.hasFocus = function () { return active && origHasFocus.call(this); };
          } catch (e) {}
          function setActive(a) {
            if (a === active) return;
            active = a;
            document.dispatchEvent(new Event('visibilitychange'));
            window.dispatchEvent(new Event(a ? 'focus' : 'blur'));
            window.dispatchEvent(new PageTransitionEvent(a ? 'pageshow' : 'pagehide', { persisted: true }));
          }
          function ensure() {
            var el = document.getElementById('wl-style');
            if (!el) {
              el = document.createElement('style');
              el.id = 'wl-style';
              el.textContent = css;
              (document.head || document.documentElement).appendChild(el);
            }
          }
          window.__wl = {
            setActive: setActive,
            set: function (attrs, blur) {
              document.documentElement.setAttribute('data-wl', attrs);
              document.documentElement.style.setProperty('--wl-blur', blur + 'px');
              ensure();
            }
          };
          window.__wl.set(\(jsonString(attributes)), \(blur));
          new MutationObserver(ensure).observe(document.documentElement, { childList: true });
          document.addEventListener('DOMContentLoaded', function () {
            ensure();
            new MutationObserver(ensure).observe(document.head, { childList: true });
          });
        })();
        """
    }

    static func update(attributes: String, blur: Int) -> String {
        "window.__wl && window.__wl.set(\(jsonString(attributes)), \(blur));"
    }

    static func setActive(_ active: Bool) -> String {
        "window.__wl && window.__wl.setActive(\(active ? "true" : "false"));"
    }

    /// Hata ayıklama: her seçicinin kaç öğe yakaladığı (içerik okunmaz).
    static let countScript: String = {
        var js = "(function(){var r={};"
        for c in categories {
            for s in c.selectors {
                let key = jsonString(c.key + " | " + s)
                js += "try{r[\(key)]=document.querySelectorAll(\(jsonString(s))).length}catch(e){r[\(key)]='ERR'};"
            }
        }
        js += "r['_app']=!!document.getElementById('app');r['_pane']=!!document.getElementById('pane-side');r['_main']=!!document.getElementById('main');r['_style']=!!document.getElementById('wl-style');r['_attr']=document.documentElement.getAttribute('data-wl');r['_visibility']=document.visibilityState;r['_hasFocus']=document.hasFocus();return JSON.stringify(r);})()"
        return js
    }()

    private static func jsonString(_ s: String) -> String {
        let data = try! JSONSerialization.data(withJSONObject: [s], options: [])
        let str = String(data: data, encoding: .utf8)!
        return String(str.dropFirst().dropLast())
    }
}
