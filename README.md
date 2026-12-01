# WhatsLock

macOS'taki yerel **WhatsApp** uygulaması için menü çubuğu yardımcısı:

- **Kilit:** WhatsApp pencerelerini güçlü bir bulanıklıkla kaplar. Kilidi açmak için WhatsLock şifresi ya da Touch ID gerekir.
- **Sohbet gizliliği:** Kilit açıkken de seçtiğin bölgeler (sohbet listesi, sohbet başlığı, mesajlar, yazma alanı) bulanık kalır. Fareyle üzerine geldiğin kısım net görünür, ⌃ Control basılı tutunca pencerenin tamamı açılır. Tıklamalar WhatsApp'a geçer, uygulamayı normal kullanırsın.

WhatsApp'ın kendisine dokunmaz, enjeksiyon ya da yama yapmaz. Ekran Kaydı ve Erişilebilirlik izni de gerektirmez.

## Kurulum

```bash
./install.sh
```

- Uygulama `~/Applications/WhatsLock.app` konumuna kurulur. Oturum açılışında başlatan bir LaunchAgent eklenir.
- İlk açılışta bir WhatsLock şifresi belirlersin. Kaydederken Mac şifren veya Touch ID ile onay istenir.
- Kaldırmak için `./uninstall.sh` (şifre kaydını ve ayarları da silmek için `./uninstall.sh --purge`).

Yalnızca derlemek için `./build.sh` yeterli; çıktısı `build/WhatsLock.app` olur. Xcode Command Line Tools gerekir. Mac'te bir "Apple Development" sertifikası varsa uygulama onunla imzalanır, yoksa ad-hoc imzalanır. Ad-hoc imzada her yeniden kurulumda Anahtar Zinciri izni sorulabilir; "Her Zaman İzin Ver" demen yeterli.

## Kullanım

| | |
|---|---|
| Hemen kilitle | **⌃⌥⌘L** veya menü çubuğu → Şimdi Kilitle |
| Sohbet bulanıklığını aç/kapat | **⌃⌥⌘B** veya menü → Sohbetleri Bulanıklaştır |
| Bulanık bölgenin tamamını göster | **⌃ Control** basılı tut |
| Kilidi aç | Kilit ekranında şifre veya Touch ID |
| Şifreyi unuttum | Kilit ekranı → "Şifremi unuttum" → Mac şifresi/Touch ID ile sıfırla |

### Otomatik kilit (Ayarlar)

- Başka uygulamaya geçince (hemen, 5 sn ile 5 dk arası bekleme)
- Hareketsizlikte (1 ile 30 dk arası)
- Uyku, ekran kilidi, ekran koruyucu ve kullanıcı değiştirme
- WhatsApp açıldığında ve WhatsLock başladığında her zaman kilitli gelir
- İsteğe bağlı: kilitlenince WhatsApp'ı gizle (Mission Control ve Exposé önizlemelerinde de görünmez)

### Bulanıklaştırılacak bölgeleri ayarlama

Ayarlar → **Sohbet gizliliği** kısmından her bölgeyi ayrı ayrı açıp kapatabilirsin:

- Sohbet listesi (kişiler, son mesaj önizlemeleri)
- Sohbet başlığı (kişi adı ve fotoğrafı)
- Mesajlar
- Mesaj yazma alanı (varsayılan olarak açık, yazdığını görebilmen için)

Ayarlar penceresi açıkken bölgeler WhatsApp üzerinde yeşil kesik çizgilerle gösterilir. **Bölge sınırları** kaydırıcılarıyla (sohbet listesi genişliği, başlık ve yazma alanı yüksekliği) kendi WhatsApp yerleşimine hizalayabilirsin. Fareyle açılan alanın boyutu Küçük, Orta ya da Büyük olabilir. Açılan alan, imlecin bulunduğu bölgeyle sınırlıdır; sohbet listesindeyken mesajlar açılmaz.

## Güvenlik notları

- Şifre düz metin saklanmaz. PBKDF2-HMAC-SHA256 (310.000 tur, rastgele tuz) özeti macOS Anahtar Zinciri'nde tutulur ("yalnızca bu cihaz, kilit açıkken"). Karşılaştırma sabit zamanlıdır.
- 5 hatalı denemeden sonra 30 sn bekleme uygulanır. Süre her hatada ikiye katlanır (en fazla 15 dk).
- Şifre belirlemek veya sıfırlamak her zaman Mac sahibi doğrulaması ister.
- Menüden çıkmak şifre ister. Uygulama zorla kapatılırsa LaunchAgent onu birkaç saniye içinde yeniden açar ve kilitli başlatır.
- Kilit ekranı WhatsApp öndeyken klavye odağını alır, şifreyi hemen yazabilirsin.

**Sınırlar:** WhatsLock bir görsel kalkandır, WhatsApp verilerini şifrelemez. Mac oturumuna ve Terminal'e erişimi olan biri LaunchAgent'ı durdurabilir. Asıl koruma için Mac oturumunu da kilitle. Bildirim önizlemeleri macOS Bildirim Merkezi'nden geldiği için kapsanmaz: WhatsApp → Ayarlar → Bildirimler → "Önizlemeyi göster" seçeneğini kapat. Bölgeler pencere geometrisine göre tanımlıdır; WhatsApp yerleşimi değişirse sınırları ayarlardan yeniden hizala.

## Yapı

```
Sources/
  AppDelegate.swift     menü çubuğu, kısayollar, pencereler
  LockController.swift  kilit durumu, otomatik kilit tetikleyicileri, pencere takibi
  OverlayPanel.swift    kilit ekranı (bulanıklık + şifre/Touch ID)
  PrivacyPanel.swift    kilit açıkken bölge bulanıklığı + fareyle gösterme
  WhatsApp.swift        WhatsApp sürecini ve pencerelerini bulma
  PasswordStore.swift   PBKDF2 + Anahtar Zinciri
  Biometrics.swift      Touch ID / Mac sahibi doğrulaması
  HotKey.swift          global kısayollar (Carbon)
  Prefs.swift, Views.swift
```
