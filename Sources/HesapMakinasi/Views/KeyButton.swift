import HesapCore
import SwiftUI

/// Bir tuşun tanımı: hangi işlemi yaptığı ve nasıl göründüğü.
struct KeySpec {
    enum Style {
        case digit
        case function
        case op
        case accent
        case tax
    }

    let key: CalcKey
    let label: String
    /// Etiketin altında küçük yazılan ek ("tev").
    var sublabel: String?
    /// Etiket yerine gösterilecek SF Symbol.
    var symbol: String?
    let style: Style
    let help: String

    static func digit(_ number: Int) -> KeySpec {
        KeySpec(key: .digit(number), label: String(number), style: .digit, help: "")
    }

    static let doubleZero = KeySpec(key: .doubleZero, label: "00", style: .digit, help: "Çift sıfır")
    static let decimal = KeySpec(key: .decimal, label: ",", style: .digit, help: "Ondalık virgül  ( , ya da . )")

    static let add = KeySpec(key: .op(.add), label: "+", style: .op, help: "Topla  ( + )")
    static let subtract = KeySpec(key: .op(.subtract), label: "−", style: .op, help: "Çıkar  ( - )")
    static let multiply = KeySpec(key: .op(.multiply), label: "×", style: .op, help: "Çarp  ( * ya da x )")
    static let divide = KeySpec(key: .op(.divide), label: "÷", style: .op, help: "Böl  ( / )")
    static let equals = KeySpec(key: .equals, label: "=", style: .op, help: "Eşittir  ( ↩ ya da = )  ·  Tekrar basınca son işlemi yineler")

    static let percent = KeySpec(key: .percent, label: "%", style: .function, help: "Yüzde  ( % )  ·  200 + 10 % = 220")
    static let markUp = KeySpec(key: .markUp, label: "MU", style: .function, help: "Kâr marjı  ·  Maliyet ÷ Marj MU = Satış fiyatı")
    static let toggleSign = KeySpec(key: .toggleSign, label: "+/−", style: .function, help: "İşaret değiştir  ( ⌥- )")
    static let backspace = KeySpec(
        key: .backspace, label: "▶", symbol: "arrowtriangle.right.fill", style: .function, help: "Son rakamı sil  ( ⌫ )"
    )
    static let clear = KeySpec(key: .clear, label: "C/AC", style: .accent, help: "Girişi sil, tekrar basınca tümünü sil  ( Esc )")

    static let memorySubtract = KeySpec(
        key: .memorySubtract, label: "M−", style: .function,
        help: "Bellekten çıkar  ·  Çağırmak için ekrandaki M'ye tıklayın ( R ), silmek için ⇧R"
    )
    static let memoryAdd = KeySpec(
        key: .memoryAdd, label: "M+", style: .function,
        help: "Belleğe ekle  ·  Çağırmak için ekrandaki M'ye tıklayın ( R ), silmek için ⇧R"
    )

    static let taxAdd = KeySpec(key: .taxAdd, label: "KDV+", style: .tax, help: "KDV ekle  ( K )")
    static let taxRemove = KeySpec(key: .taxRemove, label: "KDV−", style: .tax, help: "KDV dâhil tutardan KDV'yi ayır  ( ⇧K )")

    static let vekaletTevkifatli = KeySpec(
        key: .vekalet(tevkifat: true), label: "VEK", sublabel: "tev", style: .tax,
        help: "Vekâlet ücreti (KDV tevkifatlı): KDV dâhil tutardan stopaj ve 5/10 KDV tevkifatı düşülür, hesaba yatacak net kalır  ( ⇧V )"
    )
    static let vekalet = KeySpec(
        key: .vekalet(tevkifat: false), label: "VEK", style: .tax,
        help: "Vekâlet ücreti (tevkifatsız): KDV dâhil tutardan stopaj düşülür, hesaba yatacak net kalır  ( V )"
    )

    /// Vekâlet/bellek satırından "0 00 , =" satırına kadar soldaki dört sütun.
    static let rows: [[KeySpec]] = [
        [.vekaletTevkifatli, .vekalet, .memorySubtract, .memoryAdd],
        [.toggleSign, .digit(7), .digit(8), .digit(9)],
        [.backspace, .digit(4), .digit(5), .digit(6)],
        [.clear, .digit(1), .digit(2), .digit(3)],
        [.digit(0), .doubleZero, .decimal, .equals],
    ]

    var isMemoryKey: Bool {
        key == .memoryAdd || key == .memorySubtract
    }
}

/// Hafif kabartmalı, basıldığında çöken tuş görünümü.
struct KeycapStyle: ButtonStyle {
    let palette: KeyPalette
    let height: CGFloat
    let cornerRadius: CGFloat
    var forcedPressed = false

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed || forcedPressed
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return configuration.label
            .foregroundColor(palette.text)
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .background(
                ZStack {
                    shape.fill(LinearGradient(colors: [palette.top, palette.bottom], startPoint: .top, endPoint: .bottom))
                    shape.fill(Color.black.opacity(pressed ? 0.2 : 0))
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.26), Color.white.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                }
            )
            .overlay(shape.strokeBorder(Color.black.opacity(0.45), lineWidth: 0.5))
            .shadow(color: Color.black.opacity(0.38), radius: pressed ? 0.5 : 1.4, x: 0, y: pressed ? 0.5 : 2)
            .scaleEffect(pressed ? 0.965 : 1)
            .offset(y: pressed ? 1 : 0)
            .contentShape(shape)
            .animation(.easeOut(duration: 0.09), value: pressed)
    }
}

struct KeyButton: View {
    let spec: KeySpec
    /// Küçük (üst sıra) tuş mu.
    var small = false
    /// İki satır yüksekliğinde mi (uzun "+" tuşu).
    var tall = false

    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var m

    var body: some View {
        if spec.isMemoryKey {
            button.contextMenu {
                Button("Belleği Çağır (MR)") {
                    model.press(.memoryRecall)
                }
                Button("Belleği Sil (MC)") {
                    model.press(.memoryClear)
                }
            }
        } else {
            button
        }
    }

    private var height: CGFloat {
        if small { return m.smallKeyHeight }
        if tall { return m.keyHeight * 2 + m.keySpacing }
        return m.keyHeight
    }

    private var button: some View {
        Button {
            model.press(spec.key)
        } label: {
            label
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .padding(.horizontal, m(2))
        }
        .buttonStyle(
            KeycapStyle(
                palette: palette,
                height: height,
                cornerRadius: m(small ? 8 : 10),
                forcedPressed: model.activeKey == spec.key
            )
        )
        .focusable(false)
        .help(spec.help)
    }

    @ViewBuilder
    private var label: some View {
        if let symbol = spec.symbol {
            Image(systemName: symbol)
                .font(.system(size: m.font(12), weight: .bold))
        } else if let sublabel = spec.sublabel {
            VStack(spacing: -m(1)) {
                Text(spec.label)
                    .font(.system(size: m.font(12.5), weight: .bold, design: .rounded))
                Text(sublabel)
                    .font(.system(size: m.font(9), weight: .semibold, design: .rounded))
                    .opacity(0.75)
            }
        } else {
            Text(spec.label)
                .font(font)
        }
    }

    private var palette: KeyPalette {
        switch spec.style {
        case .digit: return theme.digit
        case .function, .op: return theme.function
        case .accent: return theme.accent
        case .tax: return theme.tax
        }
    }

    private var font: Font {
        switch spec.style {
        case .digit:
            return .system(size: m.font(21), weight: .semibold, design: .rounded)
        case .op:
            return .system(size: m.font(23), weight: .medium, design: .rounded)
        case .function:
            return .system(size: m.font(small ? 12 : 13.5), weight: .bold, design: .rounded)
        case .accent:
            return .system(size: m.font(13), weight: .heavy, design: .rounded)
        case .tax:
            return .system(size: m.font(small ? 11.5 : 13), weight: .bold, design: .rounded)
        }
    }
}

/// KDV oranını gösteren ve değiştirme menüsünü açan çerçeveli tuş.
struct RateChip: View {
    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var m
    @State private var hovering = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: m(8), style: .continuous)
        Button {
            model.onRequestTaxMenu?()
        } label: {
            Text(model.taxRateText)
                .font(.system(size: m.font(11.5), weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundColor(theme.rateText)
                .padding(.horizontal, m(3))
                .frame(maxWidth: .infinity)
                .frame(height: m.smallKeyHeight)
                .background(shape.fill(Color.primary.opacity(hovering ? 0.08 : 0)))
                .overlay(shape.strokeBorder(theme.rateBorder, lineWidth: 1.2))
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .help("KDV oranı  ·  Değiştirmek için tıklayın")
    }
}
