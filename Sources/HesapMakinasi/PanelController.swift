import AppKit
import Combine
import HesapCore
import SwiftUI

/// Kenarlıksız, uygulamayı öne getirmeden klavye odağı alabilen panel.
final class CalculatorPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

/// Panel odakta değilken (ör. sabitlenmiş ve başka bir uygulamada çalışılırken) yapılan ilk
/// tıklamanın boşa gitmeden doğrudan tuşa ulaşmasını sağlar.
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }
}

/// Hesap makinesi penceresini yönetir: menü çubuğu simgesinin altında açma,
/// sabitleme (her zaman üstte), dışarı tıklanınca kapanma ve klavye girişi.
///
/// Pencere, hesap makinesi gövdesi ile çevresindeki gölge payından oluşur; fiş açıkken
/// fişin sığacağı kadar genişler. Konum hesapları hep gövdenin sol alt köşesi üzerinden yapılır,
/// böylece fiş açılıp kapanırken gövde ekranda yerinden oynamaz.
final class PanelController: NSObject {
    private enum Keys {
        static let calcX = "calculatorOriginX"
        static let calcY = "calculatorOriginY"
        static let tapeOnLeft = "tapeOnLeft"
    }

    private static let tapeSpace = Metrics.tapeWidth - Metrics.tapeOverlap

    private let model: CalculatorModel
    private let panel: CalculatorPanel
    private var keyMonitor: Any?
    private var clickMonitor: Any?
    private var debugMonitor: Any?
    private var lastAutoHide = Date.distantPast
    /// Pencerenin şu anki genişliği fiş alanını içeriyor mu.
    private var windowHasTape: Bool
    private var cancellables = Set<AnyCancellable>()

    /// Menü çubuğu simgesinin ekran koordinatlarındaki çerçevesi.
    var anchorProvider: (() -> NSRect?)?
    /// Menü ya da iletişim kutusu açıkken otomatik kapanmayı durdurur.
    var suppressAutoHide = false

    init(model: CalculatorModel) {
        self.model = model
        windowHasTape = model.settings.showTape
        let size = Metrics.windowSize(showTape: model.settings.showTape)
        panel = CalculatorPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        super.init()

        panel.isFloatingPanel = true
        panel.level = .floating
        // Tüm masaüstlerinde ve tam ekran uygulamaların üzerinde görünür. `.stationary`: Mission Control
        // ya da "masaüstünü göster" (duvar kâğıdına tıklama) pencereleri kenara çekerken panel yerinde kalır.
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none

        let host = FirstMouseHostingView(rootView: RootView(model: model))
        host.sizingOptions = []
        host.frame = NSRect(origin: .zero, size: size)
        host.autoresizingMask = [.width, .height]
        panel.contentView = host

        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(panelDidResignKey(_:)), name: NSWindow.didResignKeyNotification, object: panel
        )
        center.addObserver(
            self, selector: #selector(panelDidMove(_:)), name: NSWindow.didMoveNotification, object: panel
        )

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, event.window === self.panel else { return event }
            return self.handleKeyDown(event) ? nil : event
        }

        if DebugLog.isEnabled {
            center.addObserver(
                self, selector: #selector(panelDidBecomeKey(_:)), name: NSWindow.didBecomeKeyNotification, object: panel
            )
            debugMonitor = NSEvent.addLocalMonitorForEvents(
                matching: [.leftMouseDown, .leftMouseUp, .rightMouseDown, .keyDown]
            ) { [weak self] event in
                self?.debugLog(event)
                return event
            }
        }

        // Sabitleme açıldığında pencerenin o anki yeri hatırlanır.
        model.settings.$pinned
            .dropFirst()
            .sink { [weak self] pinned in
                guard let self = self, pinned, self.panel.isVisible else { return }
                self.saveOrigin()
            }
            .store(in: &cancellables)

        // Fiş açılırken pencere önce genişler, kapanırken animasyon bittikten sonra daralır.
        model.settings.$showTape
            .dropFirst()
            .sink { [weak self] showTape in
                self?.tapeVisibilityWillChange(to: showTape)
            }
            .store(in: &cancellables)
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
        if let debugMonitor { NSEvent.removeMonitor(debugMonitor) }
        NotificationCenter.default.removeObserver(self)
    }

    // MARK: Göster / gizle

    var isVisible: Bool {
        panel.isVisible
    }

    func toggle() {
        if panel.isVisible {
            hide()
        } else if Date().timeIntervalSince(lastAutoHide) > 0.3 {
            // Simgeye tıklamak paneli zaten kapattıysa aynı tıklama yeniden açmasın.
            show()
        }
    }

    /// Genel kısayol: panel açık ama odakta değilse önce odağı ona verir, aksi hâlde açar/kapatır.
    func focusOrToggle() {
        if panel.isVisible, !panel.isKeyWindow {
            panel.makeKeyAndOrderFront(nil)
        } else {
            toggle()
        }
    }

    func show() {
        DebugLog.write("göster")
        position()
        panel.alphaValue = 0
        panel.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.14
            panel.animator().alphaValue = 1
        }
        installClickMonitor()
    }

    func hide() {
        guard panel.isVisible else { return }
        DebugLog.write("gizle")
        removeClickMonitor()
        panel.orderOut(nil)
        model.saveNow()
    }

    /// Menü ya da iletişim kutusu kapandıktan sonra odağı panele geri verir.
    func restoreFocus() {
        if panel.isVisible {
            panel.makeKey()
        }
    }

    private func autoHide() {
        guard panel.isVisible, !model.settings.pinned, !suppressAutoHide else { return }
        lastAutoHide = Date()
        hide()
    }

    @objc private func panelDidResignKey(_ notification: Notification) {
        DebugLog.write("panel odağı bıraktı (sabit=\(model.settings.pinned))")
        autoHide()
    }

    @objc private func panelDidBecomeKey(_ notification: Notification) {
        DebugLog.write("panel odağı aldı (uygulama etkin=\(NSApp.isActive))")
    }

    private func debugLog(_ event: NSEvent) {
        let inPanel = event.window === panel
        var text = "olay \(event.type.rawValue) panelde=\(inPanel) pencere=\(event.window.map { String(describing: type(of: $0)) } ?? "yok")"
        if event.type == .keyDown {
            text += " tuş=\(event.keyCode) karakter=\(event.characters ?? "")"
        } else {
            let point = event.locationInWindow
            text += " nokta=(\(Int(point.x)),\(Int(point.y))) tıklama=\(event.clickCount)"
            if inPanel, let hit = panel.contentView?.hitTest(point) {
                text += " isabet=\(String(describing: type(of: hit)))"
            } else if inPanel {
                text += " isabet=yok"
            }
        }
        text += " panelOdakta=\(panel.isKeyWindow)"
        DebugLog.write(text)
    }

    private func installClickMonitor() {
        guard clickMonitor == nil else { return }
        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.autoHide()
        }
    }

    private func removeClickMonitor() {
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
        }
        clickMonitor = nil
    }

    // MARK: Konum

    /// Gövdenin sol alt köşesi verildiğinde pencerenin çerçevesi.
    private func windowFrame(calculatorOrigin origin: NSPoint, showTape: Bool, tapeOnLeft: Bool) -> NSRect {
        let size = Metrics.windowSize(showTape: showTape)
        let tapeShift = showTape && tapeOnLeft ? Self.tapeSpace : 0
        return NSRect(
            x: origin.x - Metrics.margin - tapeShift,
            y: origin.y - Metrics.margin,
            width: size.width,
            height: size.height
        )
    }

    /// Gövdenin şu anki sol alt köşesi (ekran koordinatları).
    private var calculatorOrigin: NSPoint {
        let tapeShift = windowHasTape && model.tapeOnLeft ? Self.tapeSpace : 0
        return NSPoint(x: panel.frame.minX + Metrics.margin + tapeShift, y: panel.frame.minY + Metrics.margin)
    }

    private func place(calculatorOrigin origin: NSPoint) {
        windowHasTape = model.settings.showTape
        let frame = windowFrame(calculatorOrigin: origin, showTape: windowHasTape, tapeOnLeft: model.tapeOnLeft)
        panel.setFrame(frame, display: true)
    }

    private func position() {
        if model.settings.pinned, let saved = savedOrigin() {
            model.tapeOnLeft = model.settings.defaults.bool(forKey: Keys.tapeOnLeft)
            place(calculatorOrigin: saved)
            return
        }

        let anchor = anchorProvider?() ?? .zero
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        guard anchor.width > 0 else {
            // Simgenin yeri bilinmiyorsa ekranın sağ üst köşesine yakın açılır.
            model.tapeOnLeft = true
            place(calculatorOrigin: NSPoint(
                x: visible.maxX - Metrics.calcWidth - 16,
                y: visible.maxY - Metrics.calcHeight - 8
            ))
            return
        }

        // Hesap makinesi simgenin tam altında, ekran kenarlarına taşmadan durur.
        var calcX = anchor.midX - Metrics.calcWidth / 2
        calcX = min(calcX, visible.maxX - Metrics.calcWidth - 8)
        calcX = max(calcX, visible.minX + 8)
        let calcTop = min(anchor.minY, visible.maxY) - 5

        // Fiş için solda yer yoksa sağa açılır.
        model.tapeOnLeft = calcX - Self.tapeSpace >= visible.minX + 4
        place(calculatorOrigin: NSPoint(x: calcX.rounded(), y: (calcTop - Metrics.calcHeight).rounded()))
    }

    private func tapeVisibilityWillChange(to showTape: Bool) {
        if showTape {
            guard !windowHasTape else { return }
            let origin = calculatorOrigin
            windowHasTape = true
            panel.setFrame(
                windowFrame(calculatorOrigin: origin, showTape: true, tapeOnLeft: model.tapeOnLeft),
                display: true
            )
        } else {
            // Fişin içeri kayma animasyonu bitince pencere gövdeye göre daralır.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.55) { [weak self] in
                guard let self = self, self.windowHasTape, !self.model.settings.showTape else { return }
                let origin = self.calculatorOrigin
                self.windowHasTape = false
                self.panel.setFrame(
                    self.windowFrame(calculatorOrigin: origin, showTape: false, tapeOnLeft: self.model.tapeOnLeft),
                    display: true
                )
            }
        }
    }

    private func savedOrigin() -> NSPoint? {
        let defaults = model.settings.defaults
        guard defaults.object(forKey: Keys.calcX) != nil, defaults.object(forKey: Keys.calcY) != nil else {
            return nil
        }
        let origin = NSPoint(x: defaults.double(forKey: Keys.calcX), y: defaults.double(forKey: Keys.calcY))
        let frame = NSRect(x: origin.x, y: origin.y, width: Metrics.calcWidth, height: Metrics.calcHeight)
        // Kayıtlı konum artık görünür bir ekranda değilse (ör. harici ekran çıkarıldıysa) yok sayılır.
        let reachable = NSScreen.screens.contains { screen in
            let overlap = screen.visibleFrame.intersection(frame)
            return overlap.width >= 120 && overlap.height >= 120
        }
        return reachable ? origin : nil
    }

    private func saveOrigin() {
        let defaults = model.settings.defaults
        let origin = calculatorOrigin
        defaults.set(Double(origin.x), forKey: Keys.calcX)
        defaults.set(Double(origin.y), forKey: Keys.calcY)
        defaults.set(model.tapeOnLeft, forKey: Keys.tapeOnLeft)
    }

    @objc private func panelDidMove(_ notification: Notification) {
        guard model.settings.pinned, panel.isVisible else { return }
        saveOrigin()
    }

    // MARK: Klavye

    private func handleKeyDown(_ event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)

        if flags.contains(.command) {
            guard let character = event.charactersIgnoringModifiers?.lowercased() else { return false }
            switch character {
            case "c":
                if flags.contains(.shift) {
                    model.copy(.plain)
                } else if flags.contains(.option) {
                    model.copy(.liraSuffix)
                } else {
                    model.copy()
                }
            case "v":
                model.paste()
            case "p":
                model.togglePin()
            case "t":
                model.toggleTape()
            case "k":
                model.clearTape()
            case "w":
                hide()
            case ",":
                model.onRequestMenu?()
            case "q":
                NSApp.terminate(nil)
            default:
                return false
            }
            return true
        }
        if flags.contains(.control) {
            return false
        }

        switch event.keyCode {
        case 36, 76: // Return, Enter
            model.press(.equals, flash: true)
            return true
        case 51: // Sil (⌫)
            model.press(.backspace, flash: true)
            return true
        case 117, 71: // İleri sil, sayısal tuş takımı Clear
            model.press(.clear, flash: true)
            return true
        case 53: // Esc
            model.escape()
            return true
        default:
            break
        }

        if flags.contains(.option) {
            if event.charactersIgnoringModifiers == "-" {
                model.press(.toggleSign, flash: true)
                return true
            }
            return false
        }

        guard let character = event.characters?.first else { return false }
        let key: CalcKey
        switch character {
        case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9":
            key = .digit(character.wholeNumberValue ?? 0)
        case ",", ".":
            key = .decimal
        case "+":
            key = .op(.add)
        case "-", "−":
            key = .op(.subtract)
        case "*", "x", "X", "×":
            key = .op(.multiply)
        case "/", "÷", ":":
            key = .op(.divide)
        case "=":
            key = .equals
        case "%":
            key = .percent
        case "k":
            key = .taxAdd
        case "K":
            key = .taxRemove
        case "c", "C":
            key = .clear
        default:
            return false
        }
        model.press(key, flash: true)
        return true
    }
}
