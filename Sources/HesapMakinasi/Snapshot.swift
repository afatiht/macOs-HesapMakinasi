import AppKit
import HesapCore
import SwiftUI

/// Arayüzü pencere açmadan çizip PNG olarak kaydeder.
/// Kullanım: HesapMakinasi --snapshot <klasör>
enum Snapshot {
    private struct Shot {
        let name: String
        let theme: ThemeChoice
        var size: SizeChoice = .compact
        var lcdDigits = true
        var showTape = true
        var showWords = false
        var decimals = -1
        let keys: String
    }

    static func run(outputDirectory: String) {
        let application = NSApplication.shared
        application.setActivationPolicy(.accessory)

        let directory = URL(fileURLWithPath: outputDirectory, isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let sample = "12500+3750,5*2= 1000k 54000V"
        let scenes = [
            Shot(name: "gumus", theme: .silver, keys: sample),
            Shot(name: "grafit", theme: .graphite, showWords: true, decimals: 2, keys: sample),
            Shot(name: "orta", theme: .silver, size: .medium, keys: sample),
            Shot(name: "buyuk", theme: .graphite, size: .large, keys: sample),
            Shot(name: "modern-rakam", theme: .silver, lcdDigits: false, showTape: false, showWords: true, decimals: 2, keys: "1234567,89+1="),
            Shot(name: "bos", theme: .silver, keys: ""),
            Shot(name: "hata", theme: .graphite, keys: "7P 5/0="),
        ]
        for scene in scenes {
            render(scene, into: directory)
        }
        writeStatusIcon(into: directory)
    }

    private static func keys(_ text: String) -> [CalcKey] {
        text.compactMap { character -> CalcKey? in
            switch character {
            case "0", "1", "2", "3", "4", "5", "6", "7", "8", "9":
                return .digit(character.wholeNumberValue ?? 0)
            case ",": return .decimal
            case "+": return .op(.add)
            case "-": return .op(.subtract)
            case "*": return .op(.multiply)
            case "/": return .op(.divide)
            case "=": return .equals
            case "%": return .percent
            case "k": return .taxAdd
            case "K": return .taxRemove
            case "v": return .vekalet(tevkifat: false)
            case "V": return .vekalet(tevkifat: true)
            case "P": return .memoryAdd
            default: return nil
            }
        }
    }

    private static func render(_ scene: Shot, into directory: URL) {
        let suite = "hesapmakinasi.snapshot"
        UserDefaults.standard.removePersistentDomain(forName: suite)
        guard let defaults = UserDefaults(suiteName: suite) else { return }
        defaults.removePersistentDomain(forName: suite)

        let settings = AppSettings(defaults: defaults)
        settings.theme = scene.theme
        settings.size = scene.size
        settings.lcdDigits = scene.lcdDigits
        settings.showTape = scene.showTape
        settings.showWords = scene.showWords
        settings.decimals = scene.decimals
        settings.pinned = scene.name == "grafit"

        let model = CalculatorModel(settings: settings, persist: false)
        for key in keys(scene.keys) {
            model.press(key)
        }

        let size = Metrics(scale: scene.size.scale).windowSize(showTape: scene.showTape)
        let frame = NSRect(origin: .zero, size: size)
        let host = NSHostingView(rootView: RootView(model: model))
        host.frame = frame

        let window = NSWindow(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        window.backgroundColor = .clear
        window.isOpaque = false
        window.hasShadow = false
        window.contentView = host
        window.setFrameOrigin(NSPoint(x: 40, y: 40))
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()

        // Animasyonların ve kaydırmanın oturması için kısa bir süre olay döngüsü çalıştırılır.
        RunLoop.main.run(until: Date().addingTimeInterval(1.2))
        host.layoutSubtreeIfNeeded()

        let scale: CGFloat = 2
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: Int(size.width * scale),
            pixelsHigh: Int(size.height * scale),
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            window.orderOut(nil)
            return
        }
        bitmap.size = size
        host.cacheDisplay(in: host.bounds, to: bitmap)
        if let data = bitmap.representation(using: .png, properties: [:]) {
            try? data.write(to: directory.appendingPathComponent(scene.name + ".png"))
            print("Kaydedildi: \(scene.name).png")
        }
        window.orderOut(nil)
    }

    /// Menü çubuğu simgesini büyütülmüş olarak kaydeder.
    private static func writeStatusIcon(into directory: URL) {
        let icon = StatusIcon.make()
        let pixels = 144
        guard let bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixels,
            pixelsHigh: pixels,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else { return }
        bitmap.size = NSSize(width: 18, height: 18)
        guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        NSColor.white.setFill()
        NSRect(x: 0, y: 0, width: 18, height: 18).fill()
        icon.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18))
        NSGraphicsContext.restoreGraphicsState()
        if let data = bitmap.representation(using: .png, properties: [:]) {
            try? data.write(to: directory.appendingPathComponent("menu-cubugu-simgesi.png"))
        }
    }
}
