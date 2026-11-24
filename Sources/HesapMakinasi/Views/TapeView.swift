import HesapCore
import SwiftUI

/// Üst ve alt kenarı tırtıklı fiş kâğıdı.
struct PaperShape: Shape {
    var tooth: CGFloat = 7

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let count = max(1, Int((rect.width / tooth).rounded()))
        let step = rect.width / CGFloat(count)
        let depth = tooth * 0.5

        path.move(to: CGPoint(x: rect.minX, y: rect.minY + depth))
        for index in 0..<count {
            let x = rect.minX + CGFloat(index) * step
            path.addLine(to: CGPoint(x: x + step / 2, y: rect.minY))
            path.addLine(to: CGPoint(x: x + step, y: rect.minY + depth))
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - depth))
        for index in 0..<count {
            let x = rect.maxX - CGFloat(index) * step
            path.addLine(to: CGPoint(x: x - step / 2, y: rect.maxY))
            path.addLine(to: CGPoint(x: x - step, y: rect.maxY - depth))
        }
        path.closeSubpath()
        return path
    }
}

private enum Paper {
    static let ink = Color(hex: 0x2B2B2B)
    static let faint = Color(hex: 0x8B877C)
    static let symbol = Color(hex: 0x77736A)
    static let rule = Color(hex: 0xCFCABD)
    static let negative = Color(hex: 0xC0392B)
    static let light = Color(hex: 0xFDFCF8)
    static let base = Color(hex: 0xFBFAF4)
    static let shade = Color(hex: 0xE9E6DB)
}

/// Hesap fişi: yapılan işlemler yazarkasa fişi gibi alttan yukarı doğru birikir.
struct TapeView: View {
    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.metrics) private var m

    private static let bottomID = "fis-sonu"

    var body: some View {
        ZStack {
            PaperShape(tooth: m(7))
                .fill(paperGradient)
            VStack(spacing: 0) {
                header
                DashedRule()
                    .padding(.top, m(4))
                list
            }
            .padding(.leading, model.tapeOnLeft ? m(14) : m(14) + m.tapeOverlap)
            .padding(.trailing, model.tapeOnLeft ? m(14) + m.tapeOverlap : m(14))
            .padding(.top, m(13))
            .padding(.bottom, m(12))
        }
        .frame(width: m.tapeWidth, height: m.tapeHeight)
        .compositingGroup()
        .shadow(color: Color.black.opacity(0.26), radius: m(9), x: 0, y: m(7))
    }

    /// Kâğıdın hesap makinesinin altına giren kenarı hafif gölgelidir.
    private var paperGradient: LinearGradient {
        let stops: [Gradient.Stop]
        if model.tapeOnLeft {
            stops = [
                Gradient.Stop(color: Paper.base, location: 0),
                Gradient.Stop(color: Paper.light, location: 0.62),
                Gradient.Stop(color: Paper.shade, location: 1),
            ]
        } else {
            stops = [
                Gradient.Stop(color: Paper.shade, location: 0),
                Gradient.Stop(color: Paper.light, location: 0.38),
                Gradient.Stop(color: Paper.base, location: 1),
            ]
        }
        return LinearGradient(gradient: Gradient(stops: stops), startPoint: .leading, endPoint: .trailing)
    }

    private var header: some View {
        HStack(spacing: m(2)) {
            Text("FİŞ")
                .font(.system(size: m.font(9.5), weight: .heavy))
                .kerning(m(2.4))
                .foregroundColor(Paper.faint)
            Spacer(minLength: 0)
            if !model.tape.isEmpty {
                PaperButton(symbol: "doc.on.doc", help: "Fişin tamamını kopyala") {
                    model.copyTape()
                }
                PaperButton(symbol: "trash", help: "Fişi temizle  ( ⌘K )") {
                    model.clearTape()
                }
            }
        }
        .frame(height: m.font(20))
    }

    private var list: some View {
        GeometryReader { geometry in
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(spacing: 0) {
                        ForEach(model.tape) { line in
                            TapeRow(line: line, copied: model.copiedLineID == line.id)
                                .id(line.id)
                                .transition(
                                    .asymmetric(
                                        insertion: .move(edge: .bottom).combined(with: .opacity),
                                        removal: .opacity
                                    )
                                )
                        }
                        Color.clear
                            .frame(height: m(4))
                            .id(Self.bottomID)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height, alignment: .bottom)
                }
                .onAppear {
                    proxy.scrollTo(Self.bottomID, anchor: .bottom)
                }
                .onChange(of: model.tape.count) { _ in
                    withAnimation(.easeOut(duration: 0.25)) {
                        proxy.scrollTo(Self.bottomID, anchor: .bottom)
                    }
                }
            }
        }
        .overlay(emptyState)
    }

    @ViewBuilder
    private var emptyState: some View {
        if model.tape.isEmpty {
            VStack(spacing: m(6)) {
                Image(systemName: "scroll")
                    .font(.system(size: m.font(22), weight: .light))
                Text("Henüz işlem yok")
                    .font(.system(size: m.font(11.5), weight: .semibold))
                Text("Hesaplarınız burada\nfiş gibi birikir.")
                    .font(.system(size: m.font(10.5)))
                    .multilineTextAlignment(.center)
            }
            .foregroundColor(Paper.faint)
            .allowsHitTesting(false)
        }
    }
}

/// Fişteki tek satır. Tıklanınca değeri kopyalar.
struct TapeRow: View {
    let line: TapeLine
    let copied: Bool

    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.metrics) private var m
    @State private var hovering = false

    var body: some View {
        if line.kind == .note {
            note
        } else {
            entry
        }
    }

    private var isResult: Bool { line.kind == .result }
    /// Bilgi satırı (ör. VEK hesabındaki brüt ve KDV): hesaba girmez, soluk yazılır.
    private var isInfo: Bool { line.kind == .info }

    private var valueFont: Font {
        if isResult {
            return Font.system(size: m.font(13.5), weight: .bold, design: .monospaced)
        }
        return Font.system(size: m.font(isInfo ? 11.5 : 12.5), weight: .regular, design: .monospaced)
    }

    private var valueColor: Color {
        if line.isNegative { return Paper.negative }
        return isInfo ? Paper.symbol : Paper.ink
    }

    private var note: some View {
        Text("· " + line.label + " ·")
            .font(.system(size: m.font(10), weight: .medium))
            .italic()
            .foregroundColor(Paper.faint)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: m.font(20))
    }

    private var entry: some View {
        VStack(spacing: 0) {
            if isResult {
                Rectangle()
                    .fill(Paper.ink.opacity(0.25))
                    .frame(height: 1)
                    .padding(.top, m(2))
            }
            HStack(spacing: m(4)) {
                if !isInfo {
                    leading
                        .frame(width: m.font(22), alignment: .leading)
                }
                if !line.label.isEmpty {
                    Text(line.label)
                        .font(.system(size: m.font(9.5), weight: .semibold))
                        .foregroundColor(Paper.faint)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.leading, isInfo ? m.font(22) + m(4) : 0)
                }
                Spacer(minLength: m(4))
                Text(line.formattedValue())
                    .font(valueFont)
                    .foregroundColor(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
            .frame(height: m.font(isResult ? 24 : (isInfo ? 17 : 20)))
            .padding(.horizontal, m(4))
            .background(
                RoundedRectangle(cornerRadius: m(4), style: .continuous)
                    .fill(Color.black.opacity(copied ? 0.12 : (hovering ? 0.06 : 0)))
            )
        }
        .padding(.top, line.startsBlock || line.kind == .memory ? m.font(12) : 0)
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture {
            model.copy(line: line)
        }
        .contextMenu {
            Button("Kopyala") {
                model.copy(line: line)
            }
            Button("Ekrana Al") {
                model.recall(line: line)
            }
            Divider()
            Button("Satırı Sil") {
                model.remove(line: line)
            }
        }
        .help("Tıkla: kopyala  ·  Sağ tık: ekrana al")
    }

    @ViewBuilder
    private var leading: some View {
        if copied {
            Image(systemName: "checkmark")
                .font(.system(size: m.font(9), weight: .heavy))
                .foregroundColor(Paper.symbol)
        } else {
            Text(line.symbol)
                .font(.system(size: m.font(12.5), weight: .semibold, design: .monospaced))
                .foregroundColor(Paper.symbol)
                .lineLimit(1)
                .fixedSize()
        }
    }
}

private struct DashedRule: View {
    var body: some View {
        GeometryReader { geometry in
            Path { path in
                path.move(to: CGPoint(x: 0, y: 0.5))
                path.addLine(to: CGPoint(x: geometry.size.width, y: 0.5))
            }
            .stroke(Paper.rule, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        }
        .frame(height: 1)
    }
}

private struct PaperButton: View {
    let symbol: String
    let help: String
    let action: () -> Void

    @Environment(\.metrics) private var m
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: m.font(10.5), weight: .semibold))
                .foregroundColor(hovering ? Paper.ink : Paper.faint)
                .frame(width: m.font(22), height: m.font(20))
                .background(
                    RoundedRectangle(cornerRadius: m(5), style: .continuous)
                        .fill(Color.black.opacity(hovering ? 0.07 : 0))
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .onHover { hovering = $0 }
        .help(help)
    }
}
