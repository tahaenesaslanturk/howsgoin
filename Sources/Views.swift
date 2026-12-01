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
    @AppStorage(Prefs.Key.blurChatList) private var blurChatList = true
    @AppStorage(Prefs.Key.blurHeader) private var blurHeader = true
    @AppStorage(Prefs.Key.blurMessages) private var blurMessages = true
    @AppStorage(Prefs.Key.blurComposer) private var blurComposer = false
    @AppStorage(Prefs.Key.revealOnHover) private var revealOnHover = true
    @AppStorage(Prefs.Key.revealSize) private var revealSize = 1
    @AppStorage(Prefs.Key.revealWithControl) private var revealWithControl = true
    @AppStorage(Prefs.Key.splitX) private var splitX = 430.0
    @AppStorage(Prefs.Key.headerHeight) private var headerHeight = 64.0
    @AppStorage(Prefs.Key.composerHeight) private var composerHeight = 64.0

    var onChangePassword: () -> Void

    var body: some View {
        Form {
            Section {
                Toggle("Kilit açıkken sohbetleri ve mesajları bulanıklaştır", isOn: $privacyBlur)
                Group {
                    Toggle("Sohbet listesi (kişiler, son mesaj önizlemeleri)", isOn: $blurChatList)
                    Toggle("Sohbet başlığı (kişi adı ve fotoğrafı)", isOn: $blurHeader)
                    Toggle("Mesajlar", isOn: $blurMessages)
                    Toggle("Mesaj yazma alanı", isOn: $blurComposer)
                }
                .padding(.leading, 16)
                .disabled(!privacyBlur)
                Toggle("Fareyle üzerine gelince o kısmı göster", isOn: $revealOnHover)
                    .disabled(!privacyBlur)
                Picker("Gösterilen alan", selection: $revealSize) {
                    Text("Küçük").tag(0)
                    Text("Orta").tag(1)
                    Text("Büyük").tag(2)
                }
                .pickerStyle(.segmented)
                .disabled(!privacyBlur || !revealOnHover)
                Toggle("⌃ Control basılıyken tamamını göster", isOn: $revealWithControl)
                    .disabled(!privacyBlur)
            } header: {
                Text("Sohbet gizliliği")
            } footer: {
                Text("Kısayol ⌃⌥⌘B ile hızlıca aç/kapat. Tıklamalar WhatsApp'a geçer, uygulamayı normal kullanırsın.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section {
                LabeledContent("Sohbet listesi genişliği") {
                    Slider(value: $splitX, in: 0...1000, step: 2)
                    Text("\(Int(splitX)) pt").monospacedDigit().frame(width: 56, alignment: .trailing)
                }
                LabeledContent("Başlık yüksekliği") {
                    Slider(value: $headerHeight, in: 0...200, step: 1)
                    Text("\(Int(headerHeight)) pt").monospacedDigit().frame(width: 56, alignment: .trailing)
                }
                LabeledContent("Yazma alanı yüksekliği") {
                    Slider(value: $composerHeight, in: 0...200, step: 1)
                    Text("\(Int(composerHeight)) pt").monospacedDigit().frame(width: 56, alignment: .trailing)
                }
                Button("Varsayılana döndür") { splitX = 430; headerHeight = 64; composerHeight = 64 }
            } header: {
                Text("Bölge sınırları")
            } footer: {
                Text("Bu pencere açıkken bölgeler WhatsApp üzerinde yeşil çizgilerle gösterilir; kaydırıcılarla WhatsApp'ın yerleşimine hizala.")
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
                Toggle("Kilitlenince WhatsApp'ı gizle (Mission Control'de görünmez)", isOn: $hideWhenLocked)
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
                    Text("Ek karartma")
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
