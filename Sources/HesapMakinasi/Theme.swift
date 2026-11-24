import AppKit
import SwiftUI

extension Color {
    /// 0xRRGGBB biçiminden renk.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

struct KeyPalette {
    let top: Color
    let bottom: Color
    let text: Color
}

/// Hesap makinesinin renk takımı.
struct Theme {
    let bodyTop: Color
    let bodyBottom: Color
    let edge: Color
    let bezelTop: Color
    let bezelBottom: Color
    let brand: Color
    let brandSub: Color
    let toolIcon: Color
    let toolActive: Color
    let lcdTop: Color
    let lcdBottom: Color
    let lcdInk: Color
    let lcdGhostOpacity: Double
    let digit: KeyPalette
    let function: KeyPalette
    let tax: KeyPalette
    let accent: KeyPalette
    let rateBorder: Color
    let rateText: Color

    /// Gümüş gövde, siyah rakam tuşları, açık LCD.
    static let silver = Theme(
        bodyTop: Color(hex: 0xE6E7EA),
        bodyBottom: Color(hex: 0xC4C6CB),
        edge: Color.black.opacity(0.45),
        bezelTop: Color(hex: 0x34302E),
        bezelBottom: Color(hex: 0x1D1A19),
        brand: Color(hex: 0xD9D4CF),
        brandSub: Color(hex: 0x8C8580),
        toolIcon: Color(hex: 0xBDB6B0),
        toolActive: Color(hex: 0xFFB066),
        lcdTop: Color(hex: 0xDBE4DF),
        lcdBottom: Color(hex: 0xC3CEC7),
        lcdInk: Color(hex: 0x1D2622),
        lcdGhostOpacity: 0.055,
        digit: KeyPalette(top: Color(hex: 0x3A3A3D), bottom: Color(hex: 0x19191B), text: .white),
        function: KeyPalette(top: Color(hex: 0x6B6E74), bottom: Color(hex: 0x4B4E53), text: .white),
        tax: KeyPalette(top: Color(hex: 0xFBFBFC), bottom: Color(hex: 0xDFE1E5), text: Color(hex: 0x33363B)),
        accent: KeyPalette(top: Color(hex: 0xF08A3C), bottom: Color(hex: 0xDD6A1C), text: .white),
        rateBorder: Color.black.opacity(0.35),
        rateText: Color(hex: 0x3A3D42)
    )

    /// Koyu gövde, negatif (koyu zeminli) LCD.
    static let graphite = Theme(
        bodyTop: Color(hex: 0x3D3F44),
        bodyBottom: Color(hex: 0x2A2B2F),
        edge: Color.black.opacity(0.7),
        bezelTop: Color(hex: 0x262423),
        bezelBottom: Color(hex: 0x151312),
        brand: Color(hex: 0xD9D4CF),
        brandSub: Color(hex: 0x8C8580),
        toolIcon: Color(hex: 0xBDB6B0),
        toolActive: Color(hex: 0xFFB066),
        lcdTop: Color(hex: 0x26332D),
        lcdBottom: Color(hex: 0x1A2420),
        lcdInk: Color(hex: 0xC9F2DC),
        lcdGhostOpacity: 0.05,
        digit: KeyPalette(top: Color(hex: 0x1F2023), bottom: Color(hex: 0x101012), text: .white),
        function: KeyPalette(top: Color(hex: 0x5D6066), bottom: Color(hex: 0x45484D), text: .white),
        tax: KeyPalette(top: Color(hex: 0x70747B), bottom: Color(hex: 0x565A60), text: .white),
        accent: KeyPalette(top: Color(hex: 0xF08A3C), bottom: Color(hex: 0xDD6A1C), text: .white),
        rateBorder: Color.white.opacity(0.3),
        rateText: Color(hex: 0xD5D7DA)
    )

    static func resolve(_ choice: ThemeChoice, scheme: ColorScheme) -> Theme {
        switch choice {
        case .silver: return .silver
        case .graphite: return .graphite
        case .system: return scheme == .dark ? .graphite : .silver
        }
    }
}

private struct ThemeKey: EnvironmentKey {
    static let defaultValue = Theme.silver
}

extension EnvironmentValues {
    var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

/// Ölçüler (nokta cinsinden). Arayüz "Boyut" ayarına göre ölçeklenir: yerleşim `scale` ile
/// küçülür, yazılar okunaklı kalsın diye daha az küçülen `fontScale` ile.
///
///     @Environment(\.metrics) private var m
///     .padding(m(14))                       // yerleşim ölçüsü
///     .font(.system(size: m.font(13)))      // yazı boyutu
struct Metrics: Equatable {
    let scale: CGFloat

    init(scale: CGFloat = 1) {
        self.scale = scale
    }

    var fontScale: CGFloat { 0.5 + 0.5 * scale }

    /// Yerleşim ölçüsü (kenar boşluğu, tuş boyutu, köşe yarıçapı…).
    func callAsFunction(_ value: CGFloat) -> CGFloat {
        value * scale
    }

    /// Yazı boyutu.
    func font(_ value: CGFloat) -> CGFloat {
        value * fontScale
    }

    var calcWidth: CGFloat { 316 * scale }
    var bezelHeight: CGFloat { 154 * scale }
    var padHeight: CGFloat { 330 * scale }
    var calcHeight: CGFloat { 484 * scale }
    var cornerRadius: CGFloat { 20 * scale }

    var tapeWidth: CGFloat { 236 * scale }
    var tapeHeight: CGFloat { 456 * scale }
    /// Fişin hesap makinesinin altında kalan kısmı.
    var tapeOverlap: CGFloat { 18 * scale }
    /// Fişin gövdenin dışında kalan genişliği.
    var tapeSpace: CGFloat { tapeWidth - tapeOverlap }

    /// Gölgeler için pencere kenar payı.
    var margin: CGFloat { 24 * scale }

    var keySpacing: CGFloat { 8 * scale }
    var keyHeight: CGFloat { 46 * scale }
    var smallKeyHeight: CGFloat { 30 * scale }
    var padInset: CGFloat { 16 * scale }
    /// (316 − 2×16 − 4×8) / 5
    var keyWidth: CGFloat { 50.4 * scale }

    /// Pencere boyutu: gövde + gölge payı; fiş açıkken fişin dışarıda kalan kısmı kadar daha geniş.
    func windowSize(showTape: Bool) -> CGSize {
        // Kesirli ölçekte pencere tam piksele otursun diye yukarı yuvarlanır.
        CGSize(
            width: (margin * 2 + calcWidth + (showTape ? tapeSpace : 0)).rounded(.up),
            height: (margin * 2 + calcHeight).rounded(.up)
        )
    }
}

private struct MetricsKey: EnvironmentKey {
    static let defaultValue = Metrics()
}

extension EnvironmentValues {
    var metrics: Metrics {
        get { self[MetricsKey.self] }
        set { self[MetricsKey.self] = newValue }
    }
}

/// Ekrandaki boş bir alandan pencereyi sürüklemeyi sağlar.
struct WindowDragArea: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView {
        DragView()
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { false }

        override func mouseDown(with event: NSEvent) {
            window?.performDrag(with: event)
        }
    }
}
