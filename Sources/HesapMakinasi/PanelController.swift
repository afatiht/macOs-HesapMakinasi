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
final class PanelController: NSObject {
    private enum Keys {
        static let originX = "panelOriginX"
        static let originY = "panelOriginY"
        static let tapeOnLeft = "panelTapeOnLeft"
    }

    private let model: CalculatorModel
    private let panel: CalculatorPanel
    private var keyMonitor: Any?
    private var clickMonitor: Any?
    private var lastAutoHide = Date.distantPast
    private var isPositioning = false
    private var cancellables = Set<AnyCancellable>()

    /// Menü çubuğu simgesinin ekran koordinatlarındaki çerçevesi.
    var anchorProvider: (() -> NSRect?)?
    /// Menü ya da iletişim kutusu açıkken otomatik kapanmayı durdurur.
    var suppressAutoHide = false

    init(model: CalculatorModel) {
        self.model = model
        let size = Metrics.windowSize
        panel = CalculatorPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        super.init()

        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.isMovableByWindowBackground = false
        panel.animationBehavior = .none

        let host = FirstMouseHostingView(rootView: RootView(model: model))
        host.frame = NSRect(origin: .zero, size: size)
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

        // Sabitleme açıldığında pencerenin o anki yeri hatırlanır.
        model.settings.$pinned
            .dropFirst()
            .sink { [weak self] pinned in
                guard let self = self, pinned, self.panel.isVisible else { return }
                self.saveOrigin()
            }
            .store(in: &cancellables)
    }

    deinit {
        if let keyMonitor { NSEvent.removeMonitor(keyMonitor) }
        if let clickMonitor { NSEvent.removeMonitor(clickMonitor) }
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
        autoHide()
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

    private func position() {
        isPositioning = true
        defer { isPositioning = false }

        if model.settings.pinned, let saved = savedOrigin() {
            model.tapeOnLeft = model.settings.defaults.bool(forKey: Keys.tapeOnLeft)
            panel.setFrameOrigin(saved)
            return
        }

        let anchor = anchorProvider?() ?? .zero
        let screen = NSScreen.screens.first(where: { $0.frame.intersects(anchor) }) ?? NSScreen.main
        guard let visible = screen?.visibleFrame, anchor.width > 0 else {
            panel.center()
            return
        }

        // Hesap makinesi simgenin tam altında, ekran kenarlarına taşmadan durur.
        var calcX = anchor.midX - Metrics.calcWidth / 2
        calcX = min(calcX, visible.maxX - Metrics.calcWidth - 8)
        calcX = max(calcX, visible.minX + 8)
        let calcTop = min(anchor.minY, visible.maxY) - 5

        // Fiş için solda yer yoksa sağa açılır.
        let tapeSpace = Metrics.tapeWidth - Metrics.tapeOverlap
        let onLeft = calcX - tapeSpace >= visible.minX + 4
        model.tapeOnLeft = onLeft

        let originX = onLeft ? calcX - tapeSpace - Metrics.margin : calcX - Metrics.margin
        let originY = calcTop - Metrics.calcHeight - Metrics.margin
        panel.setFrameOrigin(NSPoint(x: originX.rounded(), y: originY.rounded()))
    }

    /// Hesap makinesi gövdesinin ekran koordinatlarındaki çerçevesi.
    private func calculatorFrame(forOrigin origin: NSPoint, tapeOnLeft: Bool) -> NSRect {
        let tapeSpace = Metrics.tapeWidth - Metrics.tapeOverlap
        return NSRect(
            x: origin.x + Metrics.margin + (tapeOnLeft ? tapeSpace : 0),
            y: origin.y + Metrics.margin,
            width: Metrics.calcWidth,
            height: Metrics.calcHeight
        )
    }

    private func savedOrigin() -> NSPoint? {
        let defaults = model.settings.defaults
        guard defaults.object(forKey: Keys.originX) != nil, defaults.object(forKey: Keys.originY) != nil else {
            return nil
        }
        let origin = NSPoint(x: defaults.double(forKey: Keys.originX), y: defaults.double(forKey: Keys.originY))
        let frame = calculatorFrame(forOrigin: origin, tapeOnLeft: defaults.bool(forKey: Keys.tapeOnLeft))
        // Kayıtlı konum artık görünür bir ekranda değilse (ör. harici ekran çıkarıldıysa) yok sayılır.
        let reachable = NSScreen.screens.contains { screen in
            let overlap = screen.visibleFrame.intersection(frame)
            return overlap.width >= 120 && overlap.height >= 120
        }
        return reachable ? origin : nil
    }

    private func saveOrigin() {
        let defaults = model.settings.defaults
        defaults.set(Double(panel.frame.origin.x), forKey: Keys.originX)
        defaults.set(Double(panel.frame.origin.y), forKey: Keys.originY)
        defaults.set(model.tapeOnLeft, forKey: Keys.tapeOnLeft)
    }

    @objc private func panelDidMove(_ notification: Notification) {
        guard !isPositioning, model.settings.pinned, panel.isVisible else { return }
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
