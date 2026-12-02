<p align="center"><img src="Resources/icon-1024.png" width="160" alt="WhatsLock simgesi"></p>

# WhatsLock

Mac için gizlilik odaklı WhatsApp istemcisi. WhatsApp Web kendi penceresinde çalışır; iki şey ekler:

- **Öğe bazlı gizlilik bulanıklığı (WhatsApp Web gizlilik eklentileri gibi):** Mesaj balonları, son mesaj önizlemeleri, medya, kişi/grup adları ve profil fotoğrafları **sayfanın içinde, öğelerin kendisinde** CSS ile bulanıklaşır. Bu yüzden kaydırırken içerikle birlikte hareket eder, hiç kaymaz. Fareyle üzerine geldiğin öğe açılır; ⌃ Control basılı tutunca hepsi görünür.
- **Kilit:** Şifre ya da Touch ID ile açılan kilit ekranı. Başka uygulamaya geçince, hareketsizlikte, uykuda ve ekran kilidinde otomatik kilitlenir.

**Telefon bildirimleri:** WhatsApp, bağlı bir cihaz aktifken telefona bildirim göndermez. WhatsLock penceresi arka plandayken, küçültülmüşken, kapalıyken ya da kilitliyken sayfa WhatsApp'a "görünmüyorum" sinyali verir; bu sırada bildirimler telefonuna düşer. Pencereye döndüğünde yeniden aktif olursun.

**Yerel WhatsApp uygulaması etkilenmez.** İstersen Ayarlar → "Yerel WhatsApp uygulamasını da kilitle" seçeneğiyle onu da kilit kapsamına alabilirsin (varsayılan: kapalı).

## Kurulum

```bash
./install.sh
```

- Uygulama `~/Applications/WhatsLock.app` konumuna kurulur. Oturum açılışında başlatan bir LaunchAgent eklenir.
- İlk açılışta bir WhatsLock şifresi belirlersin. Kaydederken Mac şifren veya Touch ID ile onay istenir.
- WhatsApp Web penceresinde telefondan **WhatsApp → Ayarlar → Bağlı cihazlar → Cihaz bağla** ile QR kodu okut. Oturum kalıcıdır.
- Kaldırmak için `./uninstall.sh` (şifre kaydını ve ayarları da silmek için `./uninstall.sh --purge`).

Yalnızca derlemek için `./build.sh` yeterli; çıktısı `build/WhatsLock.app` olur. Xcode Command Line Tools gerekir. Mac'te bir "Apple Development" sertifikası varsa uygulama onunla imzalanır, yoksa ad-hoc imzalanır. Simgeyi yeniden üretmek için `swift tools/make-icon.swift Resources` çalıştır.

## Kullanım

| | |
|---|---|
| WhatsApp Web penceresi | Dock simgesi, menü çubuğu → "WhatsApp Web'i Aç" veya ⌘0 |
| Hemen kilitle | **⌃⌥⌘L** |
| Bulanıklığı aç/kapat | **⌃⌥⌘B** |
| Tümünü göster | **⌃ Control** basılı tut |
| Kilidi aç | Kilit ekranında şifre veya Touch ID |
| Şifreyi unuttum | Kilit ekranı → "Şifremi unuttum" → Mac şifresi veya Touch ID ile sıfırla |

### Neyin bulanıklaşacağını seçme (Ayarlar → Sohbet gizliliği)

- Sohbetteki mesajlar
- Son mesaj önizlemeleri
- Medya (fotoğraf, video, sesli mesaj, belge küçük resmi)
- Kişi ve grup adları (sohbet listesi ve sohbet başlığı)
- Profil fotoğrafları
- Mesaj yazma alanı
- Bulanıklık miktarı (2 ile 20 piksel arası)
- Üzerine gelince göster, gecikmesiz göster, fare pencere üzerindeyken tümünü göster, ⌃ ile tümünü göster

Seçiciler, WhatsApp Web'in kalıcı `data-testid` niteliklerine (`msg-container`, `cell-frame-title`, `last-msg-status`, `conversation-header-avatar` vb.) dayanır. Ek olarak, eski sürümler için [Privacy Extension for WhatsApp Web](https://github.com/LukasLen/Privacy-Extension-For-WhatsApp-Web) projesinin seçicileri de kullanılır (MIT, © 2024 Lukas Lenhardt).

### Web penceresinde desteklenenler

Dosya/fotoğraf gönderme, indirme (İndirilenler klasörüne), sesli mesaj ve aramalar (mikrofon/kamera izni ilk kullanımda sorulur), tam ekran, yakınlaştırma. Mesajlardaki bağlantılar varsayılan tarayıcında açılır.

## Güvenlik notları

- Şifre düz metin saklanmaz. PBKDF2-HMAC-SHA256 (310.000 tur, rastgele tuz) özeti macOS Anahtar Zinciri'nde tutulur. Karşılaştırma sabit zamanlıdır.
- 5 hatalı denemeden sonra 30 sn bekleme uygulanır. Süre her hatada ikiye katlanır (en fazla 15 dk).
- Şifre belirlemek veya sıfırlamak her zaman Mac sahibi doğrulaması ister.
- Kilitliyken sayfa CSS ile tamamen bulanıklaşır, tıklamalar ve klavye (Tab ile odak kaydırma, kısayollar dahil) WhatsApp'a ulaşmaz.
- Menüden çıkmak şifre ister. Uygulama zorla kapatılırsa LaunchAgent onu birkaç saniye içinde yeniden açar ve kilitli başlatır.

**Sınırlar:** WhatsLock bir görsel kalkandır, WhatsApp verilerini şifrelemez. Mac oturumuna ve Terminal'e erişimi olan biri LaunchAgent'ı durdurabilir; asıl koruma için Mac oturumunu da kilitle. Web penceresi macOS bildirimi göstermez (bildirimler telefona ya da yerel WhatsApp uygulamasına gelir). WhatsApp Web arayüzünü büyük ölçüde değiştirirse bazı seçicilerin güncellenmesi gerekebilir.

## Yapı

```
Sources/
  AppDelegate.swift     menü çubuğu, ana menü, kısayollar, pencereler
  WebWindow.swift       WhatsApp Web penceresi (WKWebView), kilit ekranı, görünürlük/bildirim yönetimi
  PrivacyCSS.swift      öğe bazlı bulanıklık CSS'i ve sayfa betiği
  LockController.swift  kilit durumu ve otomatik kilit tetikleyicileri (+ isteğe bağlı yerel uygulama kilidi)
  OverlayPanel.swift    kilit kartı (şifre / Touch ID)
  WhatsApp.swift        yerel WhatsApp sürecini ve pencerelerini bulma
  PasswordStore.swift   PBKDF2 + Anahtar Zinciri
  Biometrics.swift      Touch ID / Mac sahibi doğrulaması
  Backdrop.swift        pencere sunucusu bulanıklığı (yerel uygulama kilidi için)
  HotKey.swift          global kısayollar (Carbon)
  DebugDump.swift       yalnızca tanılama derlemesi (SWIFT_FLAGS="-D WHATSLOCK_DEBUG")
  Prefs.swift, Views.swift
tools/make-icon.swift   uygulama simgesini çizer
```
