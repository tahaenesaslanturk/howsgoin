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
    private var web: WebWindowController?
    private let lock = LockController.shared

    func applicationDidFinishLaunching(_ notification: Notification) {
        Prefs.register()

        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        buildMainMenu()
        lock.onStateChange = { [weak self] in self?.refreshIcon(); self?.web?.apply() }
        lock.onNeedsPasswordWindow = { [weak self] mode in self?.showPasswordWindow(mode) }
        lock.webIsVisible = { [weak self] in self?.web?.isVisible ?? false }
        lock.webIsKey = { [weak self] in
            guard let w = self?.web else { return false }
            return NSApp.isActive && w.window.isKeyWindow
        }
        lock.start()
        refreshIcon()

        hotKey = HotKey(keyCode: kVK_ANSI_L, modifiers: cmdKey | optionKey | controlKey, id: 1) { [weak self] in
            self?.lock.lock(.manual)
        }
        blurHotKey = HotKey(keyCode: kVK_ANSI_B, modifiers: cmdKey | optionKey | controlKey, id: 2) { [weak self] in
            self?.lock.togglePrivacyBlur()
        }

        if Prefs.openWebOnLaunch { showWeb() }
        if !PasswordStore.hasPassword { showPasswordWindow(.create) }
        #if WHATSLOCK_DEBUG
        DebugDump.web = { [weak self] in self?.web }
        DebugDump.install()
        #endif
    }

    func applicationDidResignActive(_ notification: Notification) { web?.apply() }
    func applicationDidBecomeActive(_ notification: Notification) { web?.apply() }
    func applicationDidHide(_ notification: Notification) { web?.apply() }

    /// Dock simgesine tıklanınca WhatsApp Web penceresini aç.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showWeb()
        return true
    }

    @objc func showWeb() {
        if web == nil { web = WebWindowController(controller: lock) }
        web?.show()
    }

    @objc private func reloadWeb() { web?.reload() }

    /// Ana menü: Web penceresinde kopyala/yapıştır/geri al kısayollarının çalışması için gerekli.
    private func buildMainMenu() {
        let main = NSMenu()

        let appItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(item("WhatsLock Ayarları…", #selector(openSettings), key: ","))
        appMenu.addItem(.separator())
        let lockItem = item("Şimdi Kilitle", #selector(lockNow), key: "l")
        lockItem.keyEquivalentModifierMask = [.command, .option, .control]
        appMenu.addItem(lockItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: "WhatsLock'u Gizle", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(item("WhatsLock'tan Çık", #selector(quit), key: "q"))
        appItem.submenu = appMenu
        main.addItem(appItem)

        let editItem = NSMenuItem()
        let edit = NSMenu(title: "Düzen")
        edit.addItem(NSMenuItem(title: "Geri Al", action: Selector(("undo:")), keyEquivalent: "z"))
        let redo = NSMenuItem(title: "Yinele", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(redo)
        edit.addItem(.separator())
        edit.addItem(NSMenuItem(title: "Kes", action: #selector(NSText.cut(_:)), keyEquivalent: "x"))
        edit.addItem(NSMenuItem(title: "Kopyala", action: #selector(NSText.copy(_:)), keyEquivalent: "c"))
        edit.addItem(NSMenuItem(title: "Yapıştır", action: #selector(NSText.paste(_:)), keyEquivalent: "v"))
        edit.addItem(NSMenuItem(title: "Tümünü Seç", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a"))
        editItem.submenu = edit
        main.addItem(editItem)

        let viewItem = NSMenuItem()
        let view = NSMenu(title: "Görünüm")
        view.addItem(item("Yeniden Yükle", #selector(reloadWeb), key: "r"))
        let blur = item("Sohbetleri Bulanıklaştır", #selector(toggleBlur), key: "b")
        blur.keyEquivalentModifierMask = [.command, .option, .control]
        view.addItem(blur)
        view.addItem(.separator())
        view.addItem(NSMenuItem(title: "Tam Ekran", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f"))
        view.items.last?.keyEquivalentModifierMask = [.command, .control]
        viewItem.submenu = view
        main.addItem(viewItem)

        let windowItem = NSMenuItem()
        let win = NSMenu(title: "Pencere")
        win.addItem(item("WhatsApp Web", #selector(showWeb), key: "0"))
        win.addItem(NSMenuItem(title: "Küçült", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        win.addItem(NSMenuItem(title: "Kapat", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
        windowItem.submenu = win
        main.addItem(windowItem)
        NSApp.windowsMenu = win

        NSApp.mainMenu = main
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
        let status = !hasPassword ? "Şifre belirlenmedi" : (lock.isLocked ? "WhatsApp kilitli" : "WhatsApp açık")
        let statusItem = NSMenuItem(title: status, action: nil, keyEquivalent: "")
        statusItem.isEnabled = false
        menu.addItem(statusItem)
        menu.addItem(.separator())
        menu.addItem(item("WhatsApp Web'i Aç", #selector(showWeb)))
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
            settingsWindow = w
        }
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
