import HesapCore
import SwiftUI

/// Hesap makinesinin gövdesi: üstte koyu ekran çerçevesi, altta tuş takımı.
struct CalculatorView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
        VStack(spacing: 0) {
            BezelView()
                .frame(height: Metrics.bezelHeight)
            KeypadView()
                .frame(height: Metrics.padHeight)
        }
        .frame(width: Metrics.calcWidth, height: Metrics.calcHeight)
        .clipShape(shape)
        .overlay(
            shape
                .inset(by: 1)
                .strokeBorder(
                    LinearGradient(
                        colors: [Color.white.opacity(0.3), Color.white.opacity(0.04)],
                        startPoint: .top,
                        endPoint: .bottom
                    ),
                    lineWidth: 1
                )
        )
        .overlay(shape.strokeBorder(theme.edge, lineWidth: 1))
        .shadow(color: Color.black.opacity(0.32), radius: 14, x: 0, y: 12)
        .shadow(color: Color.black.opacity(0.28), radius: 2.5, x: 0, y: 2)
    }
}

// MARK: - Üst bölüm

struct BezelView: View {
    @Environment(\.theme) private var theme

    var body: some View {
        VStack(spacing: 8) {
            ToolbarView()
                .frame(height: 26)
            DisplayView()
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .background(
            ZStack {
                LinearGradient(colors: [theme.bezelTop, theme.bezelBottom], startPoint: .top, endPoint: .bottom)
                WindowDragArea()
            }
        )
    }
}

struct ToolbarView: View {
    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.theme) private var theme

    var body: some View {
        HStack(spacing: 4) {
            Text("HESAP")
                .font(.system(size: 11, weight: .heavy))
                .kerning(2.6)
                .foregroundColor(theme.brand)
                .allowsHitTesting(false)
            Text("TR-12")
                .font(.system(size: 9, weight: .semibold))
                .kerning(1)
                .foregroundColor(theme.brandSub)
                .padding(.leading, 3)
                .allowsHitTesting(false)
            Spacer(minLength: 0)
            ToolButton(
                symbol: "scroll",
                active: model.settings.showTape,
                help: "Fişi göster / gizle  ( ⌘T )"
            ) {
                model.toggleTape()
            }
            ToolButton(
                symbol: model.settings.pinned ? "pin.fill" : "pin",
                active: model.settings.pinned,
                help: "Sabitle: tüm pencerelerin üstünde tut  ( ⌘P )"
            ) {
                model.togglePin()
            }
            ToolButton(symbol: "ellipsis", active: false, help: "Ayarlar") {
                model.onRequestMenu?()
            }
        }
    }
}

/// Üst çubuktaki küçük simge düğmesi.
struct ToolButton: View {
    let symbol: String
    let active: Bool
    let help: String
    let action: () -> Void

    @Environment(\.theme) private var theme
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundColor(active ? theme.toolActive : theme.toolIcon)
                .frame(width: 27, height: 22)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color.white.opacity(active ? 0.15 : (hovering ? 0.09 : 0)))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .help(help)
    }
}

// MARK: - Tuş takımı

struct KeypadView: View {
    @Environment(\.theme) private var theme

    private static let leftWidth = Metrics.keyWidth * 4 + Metrics.keySpacing * 3

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.keySpacing) {
            VStack(spacing: Metrics.keySpacing) {
                HStack(spacing: Metrics.keySpacing) {
                    RateChip()
                    KeyButton(spec: .taxRemove, height: Metrics.smallKeyHeight)
                    KeyButton(spec: .taxAdd, height: Metrics.smallKeyHeight)
                    KeyButton(spec: .percent, height: Metrics.smallKeyHeight)
                }
                ForEach(0..<KeySpec.rows.count, id: \.self) { index in
                    KeyRow(specs: KeySpec.rows[index])
                }
            }
            .frame(width: Self.leftWidth)

            VStack(spacing: Metrics.keySpacing) {
                KeyButton(spec: .markUp, height: Metrics.smallKeyHeight)
                KeyButton(spec: .divide)
                KeyButton(spec: .multiply)
                KeyButton(spec: .subtract)
                KeyButton(spec: .add, height: Metrics.keyHeight * 2 + Metrics.keySpacing)
            }
            .frame(width: Metrics.keyWidth)
        }
        .padding(.horizontal, Metrics.padInset)
        .padding(.top, 14)
        .padding(.bottom, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(
            ZStack {
                LinearGradient(colors: [theme.bodyTop, theme.bodyBottom], startPoint: .top, endPoint: .bottom)
                BrushedTexture()
                WindowDragArea()
            }
        )
    }
}

struct KeyRow: View {
    let specs: [KeySpec]

    var body: some View {
        HStack(spacing: Metrics.keySpacing) {
            ForEach(0..<specs.count, id: \.self) { index in
                KeyButton(spec: specs[index])
            }
        }
    }
}

/// Fırçalanmış metal hissi veren çok ince dikey çizgiler.
struct BrushedTexture: View {
    var body: some View {
        Canvas { context, size in
            var light = Path()
            var dark = Path()
            var x: CGFloat = 0
            while x < size.width {
                light.addRect(CGRect(x: x, y: 0, width: 1, height: size.height))
                dark.addRect(CGRect(x: x + 1, y: 0, width: 1, height: size.height))
                x += 2
            }
            context.fill(light, with: .color(Color.white.opacity(0.035)))
            context.fill(dark, with: .color(Color.black.opacity(0.02)))
        }
        .allowsHitTesting(false)
    }
}
