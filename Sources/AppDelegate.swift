import AppKit
import Carbon.HIToolbox
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var statusItem: NSStatusItem!
    private var hotKey: HotKey?
    private var blurHotKey: HotKey?
    private var settingsWindow: NSWindow?
    private var passwordWindow: NSWindow?
    private let lock = LockController.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.register()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        lock.onStateChange = { [weak self] in self?.refreshIcon() }
        lock.onNeedsPasswordWindow = { [weak self] mode in self?.showPasswordWindow(mode) }
        lock.start()
        refreshIcon()

        hotKey = HotKey(keyCode: kVK_ANSI_L, modifiers: cmdKey | optionKey | controlKey, id: 1) { [weak self] in
            self?.lock.lock(.manual)
        }
        blurHotKey = HotKey(keyCode: kVK_ANSI_B, modifiers: cmdKey | optionKey | controlKey, id: 2) { [weak self] in
            self?.lock.togglePrivacyBlur()
        }

        if !PasswordStore.hasPassword { showPasswordWindow(.create) }
    }

    private func refreshIcon() {
        let locked = lock.isLocked
        let img = NSImage(systemSymbolName: locked ? "lock.fill" : "lock.open",
                          accessibilityDescription: locked ? "WhatsApp kilitli" : "WhatsApp açık")
        img?.isTemplate = true
        statusItem.button?.image = img
        statusItem.button?.toolTip = locked ? "WhatsLock: WhatsApp kilitli" : "WhatsLock: WhatsApp açık"
    }

    // MARK: - Menü

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let hasPassword = PasswordStore.hasPassword
        let running = WhatsApp.find() != nil

        var status = !hasPassword ? "Şifre belirlenmedi" : (lock.isLocked ? "WhatsApp kilitli" : "WhatsApp açık")
        if !running { status += " · WhatsApp çalışmıyor" }
        let statusItem = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        menu.addItem(statusItem)
        menu.addItem(.separator())

        if !hasPassword {
            menu.addItem(item("Şifre Belirle…", #selector(createPassword)))
        } else {
            if lock.isLocked {
                menu.addItem(item("Kilidi Aç…", #selector(unlockFromMenu)))
            } else {
                let l = item("Şimdi Kilitle", #selector(lockNow), key: "l")
                l.keyEquivalentModifierMask = [.command, .option, .control]
                menu.addItem(l)
            }
            let blur = item("Sohbetleri Bulanıklaştır", #selector(toggleBlur), key: "b")
            blur.keyEquivalentModifierMask = [.command, .option, .control]
            blur.state = Prefs.privacyBlur ? .on : .off
            menu.addItem(blur)
            menu.addItem(item("Şifreyi Değiştir…", #selector(changePassword)))
        }
        menu.addItem(item("Ayarlar…", #selector(openSettings), key: ","))
        menu.addItem(.separator())
        menu.addItem(item("WhatsLock'tan Çık", #selector(quit)))
    }

    private func item(_ title: String, _ action: Selector, key: String = "") -> NSMenuItem {
        let i = NSMenuItem(title: title, action: action, keyEquivalent: key)
        i.target = self
        return i
    }

    @objc private func toggleBlur() { lock.togglePrivacyBlur() }
    @objc private func lockNow() { lock.lock(.manual) }
    @objc private func createPassword() { showPasswordWindow(.create) }
    @objc private func changePassword() { showPasswordWindow(.change) }

    @objc private func unlockFromMenu() {
        lock.requireAuth(reason: "WhatsApp kilidini açmak için") { [weak self] ok in
            if ok { self?.lock.unlock() }
        }
    }

    @objc private func openSettings() {
        guard lock.isLocked else { showSettings(); return }
        lock.requireAuth(reason: "WhatsLock ayarlarını açmak için") { [weak self] ok in
            if ok { self?.showSettings() }
        }
    }

    @objc private func quit() {
        lock.requireAuth(reason: "WhatsLock'u kapatmak için") { ok in
            if ok { NSApp.terminate(nil) }
        }
    }

    // MARK: - Pencereler

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(onChangePassword: { [weak self] in self?.showPasswordWindow(.change) })
            let w = makeWindow(title: "WhatsLock Ayarları", content: view)
            w.level = .normal
            NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: w, queue: .main) { _ in
                MainActor.assumeIsolated { LockController.shared.showGuides = false }
            }
            settingsWindow = w
        }
        lock.showGuides = true
        present(settingsWindow!)
    }

    private func showPasswordWindow(_ mode: PasswordView.Mode) {
        passwordWindow?.close()
        let view = PasswordView(mode: mode) { [weak self] in
            self?.passwordWindow?.close()
            self?.passwordWindow = nil
            self?.refreshIcon()
        }
        passwordWindow = makeWindow(title: "WhatsLock", content: view)
        present(passwordWindow!)
    }

    private func makeWindow<V: View>(title: String, content: V) -> NSWindow {
        let w = NSWindow(contentViewController: NSHostingController(rootView: content))
        w.title = title
        w.styleMask = [.titled, .closable]
        w.isReleasedWhenClosed = false
        w.level = .modalPanel
        w.center()
        return w
    }

    private func present(_ w: NSWindow) {
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        w.orderFrontRegardless()
    }
}
