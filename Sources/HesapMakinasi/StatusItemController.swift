import AppKit
import Combine
import HesapCore
import ServiceManagement

/// Kapanış bloğuyla çalışan menü satırı.
final class ActionMenuItem: NSMenuItem {
    private var handler: (() -> Void)?

    convenience init(_ title: String, checked: Bool = false, key: String = "", handler: @escaping () -> Void) {
        self.init(title: title, action: #selector(runHandler), keyEquivalent: key)
        self.target = self
        self.handler = handler
        self.state = checked ? .on : .off
    }

    @objc private func runHandler() {
        handler?()
    }
}

/// Menü çubuğundaki simgeyi, ayarlar menüsünü ve genel kısayolu yönetir.
final class StatusItemController: NSObject {
    private let model: CalculatorModel
    private let settings: AppSettings
    private let panelController: PanelController
    private let statusItem: NSStatusItem
    private let updater: Updater
    private var cancellables = Set<AnyCancellable>()

    private static let firstLaunchKey = "hasLaunchedBefore"
    private static let lastVersionKey = "lastRunVersion"

    init(model: CalculatorModel) {
        self.model = model
        self.settings = model.settings
        self.panelController = PanelController(model: model)
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.updater = Updater(settings: model.settings)
        super.init()

        statusItem.autosaveName = "HesapMakinasi"
        if let button = statusItem.button {
            button.image = StatusIcon.make()
            button.imagePosition = .imageLeading
            button.font = NSFont.monospacedDigitSystemFont(ofSize: 12.5, weight: .medium)
            button.target = self
            button.action = #selector(statusItemClicked(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.toolTip = "Hesap Makinası  ·  Sağ tık: ayarlar"
        }

        panelController.anchorProvider = { [weak self] in
            self?.statusItem.button?.window?.frame
        }
        model.onRequestMenu = { [weak self] in
            self?.popUp(menu: self?.buildMenu())
        }
        model.onRequestTaxMenu = { [weak self] in
            self?.popUp(menu: self?.buildTaxMenu())
        }
        model.onRequestClose = { [weak self] in
            self?.panelController.hide()
        }

        HotKeyCenter.shared.handler = { [weak self] in
            self?.panelController.focusOrToggle()
        }
        settings.$hotKey
            .sink { choice in
                HotKeyCenter.shared.register(choice)
            }
            .store(in: &cancellables)

        // Menü çubuğundaki sayı, modeldeki her değişiklikten sonra güncellenir.
        model.objectWillChange
            .sink { [weak self] _ in
                DispatchQueue.main.async {
                    self?.updateTitle()
                }
            }
            .store(in: &cancellables)
        updateTitle()

        // Güncelleme, hesap makinesi kullanılırken araya girmez: panel kapalıyken ya da
        // birkaç dakikadır tuşa basılmamışken kurulur.
        updater.isBusy = { [weak self] in
            guard let self = self, self.panelController.isVisible else { return false }
            return Date().timeIntervalSince(self.model.lastInteraction) < 180
        }
        updater.onUserCheckResult = { [weak self] state in
            self?.showUpdateResult(state)
        }
        noteVersionChange()
        updater.start()
    }

    /// Uygulama yeni bir sürümle açıldıysa bir sonraki açılışta ekranda bildirilir.
    private func noteVersionChange() {
        let defaults = settings.defaults
        let current = updater.currentVersion
        if let previous = defaults.string(forKey: Self.lastVersionKey), previous != current {
            model.pendingNotice = "\(current) sürümüne güncellendi"
        }
        defaults.set(current, forKey: Self.lastVersionKey)
    }

    // MARK: Panel

    func showPanel() {
        if !panelController.isVisible {
            panelController.show()
        }
    }

    /// İlk açılışta (ve panel sabitlenmişse her açılışta) hesap makinesini gösterir.
    func showOnLaunchIfNeeded() {
        let defaults = settings.defaults
        let firstLaunch = !defaults.bool(forKey: Self.firstLaunchKey)
        defaults.set(true, forKey: Self.firstLaunchKey)
        guard firstLaunch || settings.pinned else { return }
        // Simgenin menü çubuğuna yerleşmesi için kısa bir süre beklenir.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.showPanel()
        }
    }

    @objc private func statusItemClicked(_ sender: Any?) {
        let event = NSApp.currentEvent
        let isSecondary = event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true
        if isSecondary {
            let menu = buildMenu()
            statusItem.menu = menu
            statusItem.button?.performClick(nil)
            statusItem.menu = nil
        } else {
            panelController.toggle()
        }
    }

    private func updateTitle() {
        guard let button = statusItem.button else { return }
        let title = settings.showInMenuBar ? model.menuBarText : ""
        if button.title != title {
            button.title = title
        }
    }

    /// Menüyü fare imlecinin bulunduğu yerde açar (panel içindeki düğmeler için).
    private func popUp(menu: NSMenu?) {
        guard let menu else { return }
        panelController.suppressAutoHide = true
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
        panelController.suppressAutoHide = false
        panelController.restoreFocus()
    }

    // MARK: Menüler

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false

        menu.addItem(ActionMenuItem(panelController.isVisible ? "Hesap Makinasını Gizle" : "Hesap Makinasını Göster") { [weak self] in
            self?.panelController.toggle()
        })
        menu.addItem(.separator())

        menu.addItem(ActionMenuItem("Sabitle (Her Zaman Üstte)", checked: settings.pinned, key: "p") { [weak self] in
            self?.model.togglePin()
        })
        menu.addItem(ActionMenuItem("Fişi Göster", checked: settings.showTape, key: "t") { [weak self] in
            self?.model.toggleTape()
        })
        menu.addItem(.separator())

        menu.addItem(submenu("Ondalık Basamak", items: AppSettings.decimalChoices.map { choice in
            ActionMenuItem(AppSettings.title(forDecimals: choice), checked: settings.decimals == choice) { [weak self] in
                self?.settings.decimals = choice
            }
        }))
        let taxItem = NSMenuItem(title: "KDV Oranı", action: nil, keyEquivalent: "")
        taxItem.submenu = buildTaxMenu()
        menu.addItem(taxItem)
        menu.addItem(submenu("Vekâlet (VEK) Stopajı", items: [
            ActionMenuItem("%20 Stopaj", checked: settings.stopajRate == 20) { [weak self] in
                self?.settings.stopajRate = 20
            },
            ActionMenuItem("Stopaj Yok", checked: settings.stopajRate == 0) { [weak self] in
                self?.settings.stopajRate = 0
            },
        ]))
        menu.addItem(submenu("Kopyalama Biçimi", items: CopyFormat.selectable.map { format in
            ActionMenuItem(format.title + "    " + format.example, checked: settings.copyFormat == format) { [weak self] in
                self?.settings.copyFormat = format
            }
        }))
        menu.addItem(ActionMenuItem("“=” Sonrası Sonucu Otomatik Kopyala", checked: settings.autoCopy) { [weak self] in
            self?.settings.autoCopy.toggle()
        })
        menu.addItem(.separator())

        var appearance: [NSMenuItem] = SizeChoice.allCases.map { choice in
            ActionMenuItem("Boyut: " + choice.title, checked: settings.size == choice) { [weak self] in
                self?.settings.size = choice
            }
        }
        appearance.append(.separator())
        for choice in ThemeChoice.allCases {
            appearance.append(ActionMenuItem("Tema: " + choice.title, checked: settings.theme == choice) { [weak self] in
                self?.settings.theme = choice
            })
        }
        appearance.append(.separator())
        appearance.append(ActionMenuItem("Sabitken Odakta Değilse Saydamlaş", checked: settings.dimWhenInactive) { [weak self] in
            self?.settings.dimWhenInactive.toggle()
        })
        appearance.append(ActionMenuItem("LCD Rakamlar", checked: settings.lcdDigits) { [weak self] in
            self?.settings.lcdDigits.toggle()
        })
        appearance.append(ActionMenuItem("Tutarı Yazıyla Göster", checked: settings.showWords) { [weak self] in
            self?.settings.showWords.toggle()
        })
        appearance.append(ActionMenuItem("Sonucu Menü Çubuğunda Göster", checked: settings.showInMenuBar) { [weak self] in
            self?.settings.showInMenuBar.toggle()
        })
        menu.addItem(submenu("Görünüm", items: appearance))

        menu.addItem(submenu("Genel Kısayol", items: HotKeyChoice.allCases.map { choice in
            ActionMenuItem(choice.title, checked: settings.hotKey == choice) { [weak self] in
                self?.settings.hotKey = choice
            }
        }))
        menu.addItem(ActionMenuItem("Oturum Açılışında Başlat", checked: launchAtLoginEnabled) { [weak self] in
            self?.toggleLaunchAtLogin()
        })
        menu.addItem(submenu("Güncellemeler", items: updateMenuItems()))
        menu.addItem(.separator())

        let clearItem = ActionMenuItem("Fişi Temizle", key: "k") { [weak self] in
            self?.model.clearTape()
        }
        clearItem.isEnabled = !model.tape.isEmpty
        menu.addItem(clearItem)
        menu.addItem(ActionMenuItem("Klavye Kısayolları…") { [weak self] in
            self?.showShortcuts()
        })
        menu.addItem(ActionMenuItem("Hesap Makinası Hakkında") { [weak self] in
            self?.showAbout()
        })
        menu.addItem(.separator())
        menu.addItem(ActionMenuItem("Çıkış", key: "q") {
            NSApp.terminate(nil)
        })
        return menu
    }

    private func updateMenuItems() -> [NSMenuItem] {
        var items: [NSMenuItem] = []
        let versionItem = NSMenuItem(title: "Sürüm " + updater.currentVersion, action: nil, keyEquivalent: "")
        versionItem.isEnabled = false
        items.append(versionItem)
        let stateItem = NSMenuItem(title: updater.statusText, action: nil, keyEquivalent: "")
        stateItem.isEnabled = false
        items.append(stateItem)
        items.append(.separator())

        items.append(ActionMenuItem("Otomatik Güncelle", checked: settings.autoUpdate) { [weak self] in
            guard let self = self else { return }
            self.settings.autoUpdate.toggle()
            if self.settings.autoUpdate {
                self.updater.check(userInitiated: false)
            }
        })
        if let version = updater.readyVersion {
            items.append(ActionMenuItem("\(version) Sürümünü Şimdi Kur ve Yeniden Başlat") { [weak self] in
                self?.updater.installIfIdle(force: true)
            })
        } else {
            items.append(ActionMenuItem("Şimdi Denetle") { [weak self] in
                self?.updater.check(userInitiated: true)
            })
        }
        if case .manual = updater.state, let page = updater.releasePage {
            items.append(ActionMenuItem("İndirme Sayfasını Aç") {
                NSWorkspace.shared.open(page)
            })
        }
        items.append(.separator())
        let hasToken = UpdateToken.load() != nil
        items.append(ActionMenuItem("Özel Depo Erişim Anahtarı…", checked: hasToken) { [weak self] in
            self?.askUpdateToken()
        })
        return items
    }

    private func buildTaxMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for rate in AppSettings.taxPresets {
            menu.addItem(ActionMenuItem("%" + TRNumber.formatFloat(rate), checked: settings.taxRate == rate) { [weak self] in
                self?.settings.taxRate = rate
            })
        }
        menu.addItem(.separator())
        let isCustom = !AppSettings.taxPresets.contains(settings.taxRate)
        let title = isCustom ? "Özel: %" + TRNumber.formatFloat(settings.taxRate) + "…" : "Özel Oran…"
        menu.addItem(ActionMenuItem(title, checked: isCustom) { [weak self] in
            self?.askCustomTaxRate()
        })
        return menu
    }

    private func submenu(_ title: String, items: [NSMenuItem]) -> NSMenuItem {
        let parent = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        let menu = NSMenu(title: title)
        menu.autoenablesItems = false
        for item in items {
            menu.addItem(item)
        }
        parent.submenu = menu
        return parent
    }

    // MARK: İletişim kutuları

    /// Uygulamayı öne getirip bir iletişim kutusu gösterir; bu sırada panel kapanmaz.
    private func runModal(_ alert: NSAlert) -> NSApplication.ModalResponse {
        panelController.suppressAutoHide = true
        NSApp.activate(ignoringOtherApps: true)
        let response = alert.runModal()
        panelController.suppressAutoHide = false
        panelController.restoreFocus()
        return response
    }

    private func askCustomTaxRate() {
        let alert = NSAlert()
        alert.messageText = "Özel KDV Oranı"
        alert.informativeText = "Yüzde olarak girin (örnek: 8 ya da 18)."
        alert.addButton(withTitle: "Tamam")
        alert.addButton(withTitle: "Vazgeç")
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 220, height: 24))
        field.stringValue = TRNumber.formatFloat(settings.taxRate)
        field.alignment = .right
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard runModal(alert) == .alertFirstButtonReturn else { return }
        guard let rate = TRNumber.parse(field.stringValue), rate >= 0, rate <= 1000 else {
            NSSound.beep()
            return
        }
        settings.taxRate = rate
    }

    /// "Şimdi Denetle" sonucunu bildirir.
    private func showUpdateResult(_ state: Updater.State) {
        let alert = NSAlert()
        var page: URL?
        switch state {
        case .upToDate:
            alert.messageText = "Hesap Makinası güncel"
            alert.informativeText = "Kurulu sürüm: " + updater.currentVersion
        case .downloading(let version):
            alert.messageText = "Yeni sürüm bulundu: " + version
            alert.informativeText = "İndiriliyor. Hesap makinesi kullanılmadığı anda kendiliğinden kurulup yeniden başlayacak."
        case .manual(let version, let reason):
            alert.messageText = "Yeni sürüm var: " + version
            alert.informativeText = reason.prefix(1).uppercased() + String(reason.dropFirst()) + "."
            page = updater.releasePage
        case .failed(let message):
            alert.messageText = "Güncelleme denetlenemedi"
            alert.informativeText = message
        case .idle, .checking, .ready:
            return
        }
        alert.addButton(withTitle: "Tamam")
        if page != nil {
            alert.addButton(withTitle: "İndirme Sayfasını Aç")
        }
        if runModal(alert) == .alertSecondButtonReturn, let page {
            NSWorkspace.shared.open(page)
        }
    }

    /// Depo özel (private) ise güncellemeleri indirebilmek için salt okunur bir GitHub anahtarı gerekir.
    private func askUpdateToken() {
        let alert = NSAlert()
        alert.messageText = "Özel Depo Erişim Anahtarı"
        alert.informativeText = [
            "Depo herkese açıksa anahtar gerekmez; bu alanı boş bırakın.",
            "",
            "Depo özelse GitHub › Settings › Developer settings › Fine-grained tokens bölümünden, "
                + "yalnızca \(Updater.repository) deposu için “Contents: Read-only” yetkili bir anahtar "
                + "oluşturup buraya yapıştırın. Anahtar yalnızca bu Mac'te, sizin kullanıcı klasörünüzde saklanır.",
        ].joined(separator: "\n")
        alert.addButton(withTitle: "Kaydet")
        alert.addButton(withTitle: "Vazgeç")
        let field = NSSecureTextField(frame: NSRect(x: 0, y: 0, width: 320, height: 24))
        field.placeholderString = UpdateToken.load() == nil ? "github_pat_…" : "Kayıtlı (silmek için boş bırakıp kaydedin)"
        alert.accessoryView = field
        alert.window.initialFirstResponder = field

        guard runModal(alert) == .alertFirstButtonReturn else { return }
        UpdateToken.save(field.stringValue)
        updater.check(userInitiated: true)
    }

    private func showShortcuts() {
        let alert = NSAlert()
        alert.messageText = "Klavye Kısayolları"
        alert.informativeText = [
            "0–9  ,  .   —   Rakam ve ondalık virgül",
            "+  -  *  /   —   Dört işlem (x de çarpar)",
            "↩  ya da  =   —   Eşittir",
            "%   —   Yüzde",
            "⌫   —   Son rakamı sil",
            "Esc  ya da  C   —   Sil (C), tekrar basınca tümünü sil (AC)",
            "⌥ -   —   İşaret değiştir",
            "K  /  ⇧K   —   KDV ekle / KDV ayır",
            "V  /  ⇧V   —   Vekâlet neti (VEK) / tevkifatlı (VEK tev)",
            "R  /  ⇧R   —   Belleği çağır / belleği sil",
            "",
            "⌘C   —   Sonucu kopyala",
            "⇧⌘C   —   Sade kopyala (1234,56)",
            "⌥⌘C   —   TL ile kopyala (1.234,56 TL)",
            "⌘V   —   Panodaki sayıyı yapıştır",
            "⌘P   —   Sabitle / bırak",
            "⌘T   —   Fişi göster / gizle",
            "⌘K   —   Fişi temizle",
            "⌘W   —   Pencereyi kapat",
            "",
            "Genel kısayol (\(settings.hotKey.title)) hesap makinesini her yerden açıp kapatır.",
        ].joined(separator: "\n")
        alert.addButton(withTitle: "Tamam")
        _ = runModal(alert)
    }

    private func showAbout() {
        panelController.suppressAutoHide = true
        NSApp.activate(ignoringOtherApps: true)
        let credits = NSAttributedString(
            string: "Menü çubuğunda yaşayan, Türk lirası ve Türkçe sayı biçimine uygun masaüstü tipi hesap makinesi.",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11),
                .foregroundColor: NSColor.secondaryLabelColor,
            ]
        )
        NSApp.orderFrontStandardAboutPanel(options: [
            .applicationName: "Hesap Makinası",
            .credits: credits,
        ])
        panelController.suppressAutoHide = false
    }

    // MARK: Oturum açılışında başlatma

    private var launchAtLoginEnabled: Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func toggleLaunchAtLogin() {
        do {
            if launchAtLoginEnabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Oturum açılışında başlatma ayarlanamadı"
            alert.informativeText = "Uygulamayı Uygulamalar klasörüne taşıdıktan sonra yeniden deneyin.\n\n"
                + error.localizedDescription
            alert.addButton(withTitle: "Tamam")
            _ = runModal(alert)
        }
    }
}
