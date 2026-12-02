<p align="center"><img src="Resources/icon-1024.png" width="160" alt="HowsGoin simgesi"></p>

<h1 align="center">HowsGoin</h1>

<p align="center">WhatsApp Web için gizlilik bulanıklığı ve kilit — macOS ve Windows<br><a href="https://howsgoin.vercel.app">howsgoin.vercel.app</a></p>

<p align="center">
  <a href="https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS.zip">macOS (evrensel)</a> ·
  <a href="https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS-AppleSilicon.zip">Apple Silicon</a> ·
  <a href="https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS-Intel.zip">Intel</a> ·
  <a href="https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-Windows-x64.exe">Windows (x64)</a> ·
  <a href="https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-Windows-arm64.exe">Windows (ARM64)</a>
</p>

> HowsGoin bağımsız bir açık kaynak projedir; WhatsApp LLC veya Meta Platforms, Inc. ile bağlantılı değildir ve onlar tarafından desteklenmemektedir. "WhatsApp" WhatsApp LLC'nin ticari markasıdır.

HowsGoin, WhatsApp Web'i kendi penceresinde açar ve iki şey ekler:

- **Öğe bazlı gizlilik bulanıklığı:** Mesaj balonları, son mesaj önizlemeleri, medya, kişi/grup adları ve profil fotoğrafları **sayfanın içinde, öğelerin kendisinde** CSS ile bulanıklaşır. Bu yüzden kaydırırken içerikle birlikte hareket eder, kaymaz. Fareyle üzerine geldiğin öğe açılır; Ctrl (Mac'te ⌃ Control) basılı tutunca hepsi görünür.
- **Kilit:** Şifre, Touch ID (Mac) veya Windows Hello ile açılan kilit ekranı. Başka uygulamaya geçince, hareketsizlikte, uykuda ve ekran kilidinde otomatik kilitlenir.

**Telefon bildirimleri:** WhatsApp, bağlı bir cihaz aktifken telefona bildirim göndermez. HowsGoin penceresi arka plandayken, küçültülmüşken, kapalıyken ya da kilitliyken sayfa WhatsApp'a "görünmüyorum" sinyali verir; bu sırada bildirimler telefonuna düşer.

## Kurulum

### macOS (13 Ventura ve sonrası)

1. [HowsGoin-macOS.zip](https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS.zip) dosyasını indir (evrensel: Apple Silicon + Intel; ayrı dosyalar: [Apple Silicon](https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS-AppleSilicon.zip), [Intel](https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-macOS-Intel.zip)), aç ve `HowsGoin.app`'i **Uygulamalar** klasörüne taşı.
2. İlk açılışta macOS "doğrulanamayan geliştirici" uyarısı verirse: **Sistem Ayarları → Gizlilik ve Güvenlik → Yine de Aç**.
3. Bir HowsGoin şifresi belirle (Mac şifren veya Touch ID ile onaylanır).
4. Telefonda **WhatsApp → Ayarlar → Bağlı cihazlar → Cihaz bağla** ile QR kodu okut.

Kaynaktan kurmak (oturum açılışında başlatan LaunchAgent ile):

```bash
./install.sh
```

### Windows (10 2004 ve sonrası, 11)

1. [HowsGoin-Windows-x64.exe](https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-Windows-x64.exe) dosyasını indir (ARM işlemcili cihazlar için [ARM64](https://github.com/tahaenesaslanturk/howsgoin/releases/latest/download/HowsGoin-Windows-arm64.exe)). Kurulum gerekmez; tek dosya.
2. SmartScreen uyarı verirse: **Ek bilgi → Yine de çalıştır** (uygulama imzasızdır).
3. Bir HowsGoin şifresi belirle (Windows Hello veya Windows şifrenle onaylanır) ve QR kodu okut.

Microsoft Edge WebView2 Runtime gerekir; Windows 10/11'de zaten yüklüdür.

## Kullanım

| | macOS | Windows |
|---|---|---|
| Hemen kilitle | ⌃⌥⌘L | Ctrl+Alt+Shift+L |
| Bulanıklığı aç/kapat | ⌃⌥⌘B | Ctrl+Alt+Shift+B |
| Tümünü göster | ⌃ Control basılı | Ctrl basılı |
| Pencere | Dock / menü çubuğu | Tepsi simgesi |
| Kilidi aç | Şifre veya Touch ID | Şifre veya Windows Hello |
| Şifremi unuttum | Mac şifresi / Touch ID ile sıfırla | Windows Hello / Windows şifresi ile sıfırla |

### Neyin bulanıklaşacağını seçme (Ayarlar → Sohbet gizliliği)

Sohbetteki mesajlar · son mesaj önizlemeleri · medya · kişi ve grup adları · profil fotoğrafları · mesaj yazma alanı · bulanıklık miktarı (2–20 px) · üzerine gelince göster · gecikmesiz göster · fare pencere üzerindeyken tümünü göster.

Seçiciler WhatsApp Web'in kalıcı `data-testid` niteliklerine dayanır ve iki platformun ortak kullandığı tek bir dosyadadır: [`shared/web/selectors.json`](shared/web/selectors.json). WhatsApp arayüzünü değiştirirse yalnızca bu dosyanın güncellenmesi yeterlidir.

## Güvenlik

- Şifre düz metin saklanmaz: PBKDF2-HMAC-SHA256 (310.000 tur, rastgele tuz). Özet macOS'ta Anahtar Zinciri'nde, Windows'ta DPAPI ile şifrelenmiş dosyada tutulur. Karşılaştırma sabit zamanlıdır.
- 5 hatalı denemeden sonra artan bekleme uygulanır (30 sn'den başlar, en fazla 15 dk).
- Şifre belirlemek veya sıfırlamak her zaman bilgisayar sahibi doğrulaması ister.
- Kilitliyken sayfa CSS ile tamamen bulanıklaşır, tıklama ve klavye WhatsApp'a ulaşmaz.
- Menüden çıkmak şifre ister.

**Sınırlar:** HowsGoin bir görsel kalkandır, WhatsApp verilerini şifrelemez. Bilgisayar oturumuna erişimi olan biri uygulamayı kapatabilir; asıl koruma için oturumunu da kilitle. Uygulama penceresi sistem bildirimi göstermez (bildirimler telefona gelir).

## Geliştirme

```
Sources/              macOS (Swift, AppKit + WKWebView)
windows/HowsGoin/     Windows (C#, WinForms + WebView2)
shared/web/           ortak sayfa betiği (bootstrap.js) ve seçiciler (selectors.json)
tools/                simge üreticileri (make-icon.swift, make-ico.py)
```

- macOS: `./build.sh` → `build/HowsGoin.app` (Xcode Command Line Tools). Varsayılan evrensel; tek mimari için `ARCHS=arm64` ya da `ARCHS=x86_64`. İmza için `SIGN_IDENTITY` verilebilir; yoksa varsa "Apple Development" sertifikası, o da yoksa ad-hoc. Sürüm dosyaları (evrensel + Apple Silicon + Intel): `./release-mac.sh` → `dist/`.
- Windows: `dotnet publish windows/HowsGoin -c Release -r win-x64 --self-contained -p:PublishSingleFile=true` (.NET 8 SDK; macOS/Linux'ta da derlenir).
- Her push'ta GitHub Actions iki platformu derler ve Windows sürümünü gerçek bir Windows makinesinde açıp çalıştığını doğrular.

## Lisans

[MIT](LICENSE). Üçüncü taraf bileşenler için [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md). Futuretea adı ve "F" işareti Futuretea'ye aittir ve lisans kapsamında değildir.
