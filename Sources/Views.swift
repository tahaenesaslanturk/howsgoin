import SwiftUI

struct PasswordView: View {
    enum Mode { case create, change, reset }

    let mode: Mode
    var onDone: () -> Void

    @State private var current = ""
    @State private var newPassword = ""
    @State private var confirm = ""
    @State private var error: String?

    private var title: String {
        switch mode {
        case .create: "WhatsLock şifresi belirle"
        case .change: "Şifreyi değiştir"
        case .reset: "Yeni şifre belirle"
        }
    }

    private var explanation: String {
        switch mode {
        case .create: "WhatsApp kilidini açmak için kullanılacak. Kaydederken Mac şifreniz veya Touch ID ile onay istenir."
        case .change: "Önce mevcut WhatsLock şifrenizi girin."
        case .reset: "Mac kimliğiniz doğrulandı. Yeni bir WhatsLock şifresi belirleyin."
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.bold())
            Text(explanation).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if mode == .change {
                SecureField("Mevcut şifre", text: $current)
            }
            SecureField("Yeni şifre (en az 4 karakter)", text: $newPassword)
            SecureField("Yeni şifre (tekrar)", text: $confirm)
            if let error {
                Text(error).foregroundStyle(.red).font(.callout)
            }
            HStack {
                if mode == .change {
                    Button("Şifremi unuttum") { forgot() }.buttonStyle(.link)
                }
                Spacer()
                Button("Vazgeç") { onDone() }.keyboardShortcut(.cancelAction)
                Button("Kaydet") { save() }.keyboardShortcut(.defaultAction)
            }
        }
        .textFieldStyle(.roundedBorder)
        .padding(24)
        .frame(width: 400)
    }

    private func save() {
        error = nil
        guard newPassword.count >= 4 else { error = "Şifre en az 4 karakter olmalı."; return }
        guard newPassword == confirm else { error = "Şifreler eşleşmiyor."; return }
        switch mode {
        case .change:
            switch LockController.shared.checkPassword(current) {
            case .success, .noPassword: store()
            case .wrong: error = "Mevcut şifre hatalı."
            case .lockedOut(let s): error = "Çok fazla hatalı deneme. \(Int(s.rounded(.up))) sn bekleyin."
            }
        case .create:
            Biometrics.macOwner(reason: "WhatsLock şifresini kaydetmek için") { ok in
                if ok { store() } else { error = "Mac kimlik doğrulaması başarısız." }
            }
        case .reset:
            store()
        }
    }

    private func forgot() {
        Biometrics.macOwner(reason: "WhatsLock şifresini sıfırlamak için") { ok in
            if ok { store() } else { error = "Mac kimlik doğrulaması başarısız." }
        }
    }

    private func store() {
        do {
            try PasswordStore.set(newPassword)
            onDone()
        } catch {
            self.error = "Şifre kaydedilemedi: \(error)"
        }
    }
}

struct SettingsView: View {
    @AppStorage(Prefs.Key.lockOnFocusLoss) private var lockOnFocusLoss = true
    @AppStorage(Prefs.Key.focusLossDelay) private var focusLossDelay = 10
    @AppStorage(Prefs.Key.idleMinutes) private var idleMinutes = 5
    @AppStorage(Prefs.Key.lockOnSleep) private var lockOnSleep = true
    @AppStorage(Prefs.Key.useTouchID) private var useTouchID = true
    @AppStorage(Prefs.Key.autoTouchID) private var autoTouchID = true
    @AppStorage(Prefs.Key.hideWhenLocked) private var hideWhenLocked = false
    @AppStorage(Prefs.Key.dimAmount) private var dimAmount = 0.25
    @AppStorage(Prefs.Key.privacyBlur) private var privacyBlur = true
    @AppStorage(Prefs.Key.blurMessages) private var blurMessages = true
    @AppStorage(Prefs.Key.blurPreviews) private var blurPreviews = true
    @AppStorage(Prefs.Key.blurNames) private var blurNames = true
    @AppStorage(Prefs.Key.blurPhotos) private var blurPhotos = true
    @AppStorage(Prefs.Key.blurComposer) private var blurComposer = false
    @AppStorage(Prefs.Key.blurMedia) private var blurMedia = true
    @AppStorage(Prefs.Key.noDelay) private var noDelay = false
    @AppStorage(Prefs.Key.openWebOnLaunch) private var openWebOnLaunch = true
    @AppStorage(Prefs.Key.lockNativeApp) private var lockNativeApp = false
    @AppStorage(Prefs.Key.blurRadius) private var blurRadius = 8.0
    @AppStorage(Prefs.Key.revealOnHover) private var revealOnHover = true
    @AppStorage(Prefs.Key.revealAllOnAppHover) private var revealAllOnAppHover = false
    @AppStorage(Prefs.Key.revealWithControl) private var revealWithControl = true

    var onChangePassword: () -> Void

    var body: some View {
        Form {
            Section {
                Toggle("Bulanıklaştırmayı etkinleştir", isOn: $privacyBlur)
                Group {
                    Toggle("Sohbetteki mesajlar", isOn: $blurMessages)
                    Toggle("Son mesaj önizlemeleri", isOn: $blurPreviews)
                    Toggle("Medya (fotoğraf, video, sesli mesaj, bağlantı önizlemesi)", isOn: $blurMedia)
                    Toggle("Kişi ve grup adları", isOn: $blurNames)
                    Toggle("Profil fotoğrafları", isOn: $blurPhotos)
                    Toggle("Mesaj yazma alanı", isOn: $blurComposer)
                }
                .padding(.leading, 16)
                .disabled(!privacyBlur)
                LabeledContent("Bulanıklık miktarı") {
                    Slider(value: $blurRadius, in: 2...20, step: 1)
                    Text("\(Int(min(20, blurRadius))) px").monospacedDigit().frame(width: 44, alignment: .trailing)
                }
                .disabled(!privacyBlur)
                Toggle("Fareyle üzerine gelince o öğeyi göster", isOn: $revealOnHover)
                    .disabled(!privacyBlur)
                Toggle("Gecikmeden göster", isOn: $noDelay)
                    .disabled(!privacyBlur || !revealOnHover)
                Toggle("Fare pencere üzerindeyken tümünü göster", isOn: $revealAllOnAppHover)
                    .disabled(!privacyBlur)
                Toggle("⌃ Control basılıyken tümünü göster", isOn: $revealWithControl)
                    .disabled(!privacyBlur)
            } header: {
                Text("Sohbet gizliliği · WhatsApp Web penceresi")
            } footer: {
                Text("Bulanıklık sayfanın içinde öğelerin kendisine uygulanır; kaydırırken kaymaz. Kısayol ⌃⌥⌘B ile aç/kapat.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("WhatsApp Web penceresi") {
                Toggle("WhatsLock açılınca WhatsApp Web penceresini aç", isOn: $openWebOnLaunch)
                Text("İlk açılışta telefondaki WhatsApp → Bağlı cihazlar → Cihaz bağla ile QR kodu okut. Oturum kalıcıdır.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Otomatik kilit") {
                Toggle("Başka uygulamaya geçince kilitle", isOn: $lockOnFocusLoss)
                Picker("Bekleme süresi", selection: $focusLossDelay) {
                    Text("Hemen").tag(0)
                    Text("5 saniye").tag(5)
                    Text("10 saniye").tag(10)
                    Text("30 saniye").tag(30)
                    Text("1 dakika").tag(60)
                    Text("5 dakika").tag(300)
                }
                .disabled(!lockOnFocusLoss)
                Picker("Hareketsizlikte kilitle", selection: $idleMinutes) {
                    Text("Kapalı").tag(0)
                    Text("1 dakika").tag(1)
                    Text("2 dakika").tag(2)
                    Text("5 dakika").tag(5)
                    Text("10 dakika").tag(10)
                    Text("30 dakika").tag(30)
                }
                Toggle("Uyku, ekran kilidi ve ekran koruyucuda kilitle", isOn: $lockOnSleep)
                Toggle("Yerel WhatsApp uygulamasını da kilitle", isOn: $lockNativeApp)
                Toggle("Kilitlenince yerel WhatsApp uygulamasını gizle (Mission Control'de görünmez)", isOn: $hideWhenLocked)
                    .disabled(!lockNativeApp)
            }
            Section("Kimlik doğrulama") {
                Toggle("Touch ID ile açmaya izin ver", isOn: $useTouchID)
                    .disabled(!Biometrics.available)
                Toggle("WhatsApp öne gelince Touch ID'yi otomatik sor", isOn: $autoTouchID)
                    .disabled(!useTouchID || !Biometrics.available)
                Button("Şifreyi değiştir…", action: onChangePassword)
            }
            Section("Görünüm") {
                HStack {
                    Text("Kilit ekranı karartması")
                    Slider(value: $dimAmount, in: 0...0.95)
                    Text("%\(Int(dimAmount * 100))").monospacedDigit().frame(width: 40, alignment: .trailing)
                }
            }
            Section {
                LabeledContent("Hemen kilitle", value: "⌃⌥⌘L")
                LabeledContent("Sohbet bulanıklığını aç/kapat", value: "⌃⌥⌘B")
                LabeledContent("Oturum açılışında", value: "install.sh ile otomatik başlar")
            }
        }
        .formStyle(.grouped)
        .frame(width: 500, height: 720)

    }
}
