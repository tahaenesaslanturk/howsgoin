# WhatsLock

macOS'taki yerel **WhatsApp** uygulaması için menü çubuğu yardımcısı:

- **Kilit:** WhatsApp pencerelerini güçlü bir bulanıklıkla kaplar. Kilidi açmak için WhatsLock şifresi ya da Touch ID gerekir.
- **Sohbet gizliliği (WhatsApp Web gizlilik eklentileri gibi):** Kilit açıkken her mesaj balonu, kişi/grup adı, profil fotoğrafı ve son mesaj önizlemesi **tek tek** bulanıklaşır. Fareyle üzerine geldiğin öğe açılır. ⌃ Control basılı tutunca hepsi görünür. Tıklamalar WhatsApp'a geçer, uygulamayı normal kullanırsın.

WhatsApp'ın kendisine dokunmaz, enjeksiyon ya da yama yapmaz. Öğelerin yerleri macOS **Erişilebilirlik** arayüzünden okunur; metin içerikleri okunmaz, yalnızca konumlar alınır. Bulanıklık, pencere sunucusunun gerçek Gauss bulanıklığıdır (CSS `backdrop-filter: blur` gibi). Ekran görüntüsü alınmaz, **Ekran Kaydı izni gerekmez**.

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

### Neyin bulanıklaşacağını seçme

Ayarlar → **Sohbet gizliliği**:

- Sohbetteki mesajlar (her balon ayrı)
- Son mesaj önizlemeleri
- Kişi ve grup adları (sohbet başlığı dahil)
- Profil fotoğrafları
- Mesaj yazma alanı (varsayılan olarak açık, yazdığını görebilmen için)
- Bulanıklık miktarı (4 ile 40 arası)
- Fareyle üzerine gelince o öğeyi göster / fare WhatsApp üzerindeyken tümünü göster / ⌃ Control ile tümünü göster

WhatsApp'ın yarı saydam üst ve alt çubuklarının altından geçen içerik de bulanık kalır. Başlık, arama kutusu ve düğmeler ise net ve kullanılabilir kalır. Kaydırırken ve sohbet değiştirirken, öğe konumları güncellenene kadar ilgili alanın tamamı kısa süre bulanık tutulur.

**İzin:** Öğe bazlı bulanıklık için Sistem Ayarları → Gizlilik ve Güvenlik → **Erişilebilirlik** bölümünde WhatsLock'u aç. İzin yokken ya da WhatsApp'ın yapısı tanınmazsa güvenli tarafta kalınır ve pencerenin tamamı bulanıklaşır.

**Performans:** Tarama sakinken saniyede yaklaşık bir kez yapılır. Kaydırma ve tıklamadan sonra kısa süre hızlanır; WhatsApp yeni içerik bildirdiğinde de hemen yapılır. Ölçülen ek yük: WhatsLock yaklaşık %3, WhatsApp'a yaklaşık %3-4.

## Güvenlik notları

- Şifre düz metin saklanmaz. PBKDF2-HMAC-SHA256 (310.000 tur, rastgele tuz) özeti macOS Anahtar Zinciri'nde tutulur ("yalnızca bu cihaz, kilit açıkken"). Karşılaştırma sabit zamanlıdır.
- 5 hatalı denemeden sonra 30 sn bekleme uygulanır. Süre her hatada ikiye katlanır (en fazla 15 dk).
- Şifre belirlemek veya sıfırlamak her zaman Mac sahibi doğrulaması ister.
- Menüden çıkmak şifre ister. Uygulama zorla kapatılırsa LaunchAgent onu birkaç saniye içinde yeniden açar ve kilitli başlatır.
- Kilit ekranı WhatsApp öndeyken klavye odağını alır, şifreyi hemen yazabilirsin.

**Sınırlar:** WhatsLock bir görsel kalkandır, WhatsApp verilerini şifrelemez. Mac oturumuna ve Terminal'e erişimi olan biri LaunchAgent'ı durdurabilir. Asıl koruma için Mac oturumunu da kilitle. Bildirim önizlemeleri macOS Bildirim Merkezi'nden geldiği için kapsanmaz: WhatsApp → Ayarlar → Bildirimler → "Önizlemeyi göster" seçeneğini kapat. Öğe tanıma WhatsApp'ın arayüz kimliklerine dayanır (`WAMessageBubbleTableViewCell`, `ChatListView_TableView` vb.). Büyük bir WhatsApp güncellemesi bunları değiştirirse pencerenin tamamı bulanıklaşır; içerik açığa çıkmaz.

## Yapı

```
Sources/
  AppDelegate.swift     menü çubuğu, kısayollar, pencereler
  LockController.swift  kilit durumu, otomatik kilit tetikleyicileri, pencere takibi
  OverlayPanel.swift    kilit ekranı (bulanıklık + şifre/Touch ID)
  ElementScanner.swift  Erişilebilirlik ağacından mesaj/isim/foto/önizleme konumları
  PrivacyPanel.swift    öğe başına bulanıklık pencerelerini taşıyan katman
  Backdrop.swift        pencere sunucusu Gauss bulanıklığı
  Permissions.swift     Erişilebilirlik izni
  DebugDump.swift       yalnızca tanılama derlemesi (SWIFT_FLAGS="-D WHATSLOCK_DEBUG")
  WhatsApp.swift        WhatsApp sürecini ve pencerelerini bulma
  PasswordStore.swift   PBKDF2 + Anahtar Zinciri
  Biometrics.swift      Touch ID / Mac sahibi doğrulaması
  HotKey.swift          global kısayollar (Carbon)
  Prefs.swift, Views.swift
```
