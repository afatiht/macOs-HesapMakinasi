import HesapCore
import SwiftUI

/// Geçersiz tuşta ekranı sağa sola sallar.
struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 5 * sin(animatableData * .pi * 3), y: 0))
    }
}

/// LCD ekran: üstte işlem özeti, ortada sayı, altta durum bilgisi.
/// Tıklayınca ekrandaki değeri kopyalar; sağ tık diğer biçimleri sunar.
struct DisplayView: View {
    @EnvironmentObject private var model: CalculatorModel
    @Environment(\.theme) private var theme
    @Environment(\.metrics) private var m
    @State private var hovering = false

    var body: some View {
        ZStack(alignment: .top) {
            panel
            content
            toastLayer
        }
        .frame(height: m(96))
        .contentShape(Rectangle())
        .onTapGesture {
            model.copy()
        }
        .onHover { hovering = $0 }
        .contextMenu { copyMenu }
        .modifier(ShakeEffect(animatableData: CGFloat(model.shakeCount)))
        .animation(.easeOut(duration: 0.36), value: model.shakeCount)
        .help("Kopyalamak için tıklayın  ( ⌘C )  ·  Diğer biçimler için sağ tıklayın")
    }

    // MARK: Zemin

    private var panel: some View {
        let shape = RoundedRectangle(cornerRadius: m(9), style: .continuous)
        return shape
            .fill(LinearGradient(colors: [theme.lcdTop, theme.lcdBottom], startPoint: .top, endPoint: .bottom))
            .overlay(
                // İç gölge: ekran gövdeye gömülü görünsün.
                shape
                    .stroke(Color.black.opacity(0.4), lineWidth: 3)
                    .blur(radius: 2.5)
                    .offset(y: 1.5)
                    .mask(shape)
            )
            .overlay(shape.strokeBorder(Color.black.opacity(0.3), lineWidth: 1))
    }

    // MARK: İçerik

    private var content: some View {
        VStack(spacing: 0) {
            topRow
                .frame(height: m.font(16))
            number
                .padding(.vertical, m(2))
                .frame(maxHeight: .infinity)
            bottomRow
                .frame(height: m.font(12))
        }
        .foregroundColor(theme.lcdInk)
        .padding(.horizontal, m(10))
        .padding(.vertical, m(7))
    }

    private var topRow: some View {
        HStack(alignment: .center, spacing: m(6)) {
            // Bellek göstergesi: tıklanınca bellekteki değeri çağırır (MR).
            Button {
                model.press(.memoryRecall)
            } label: {
                Text("M")
                    .font(.system(size: m.font(10), weight: .heavy))
                    .padding(.horizontal, m(3))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusable(false)
            .opacity(model.engine.hasMemory ? 1 : 0)
            .allowsHitTesting(model.engine.hasMemory)
            .help("Bellekte: " + model.memoryText + "  ·  Tıkla: çağır ( R )  ·  Silmek için ⇧R")
            Text("E")
                .font(.system(size: m.font(10), weight: .heavy))
                .opacity(model.engine.error != nil ? 1 : 0)
            Spacer(minLength: m(8))
            Text(model.expressionText)
                .font(Font.system(size: m.font(11.5), weight: .medium).monospacedDigit())
                .lineLimit(1)
                .truncationMode(.head)
                // Bildirim ("Kopyalandı") görünürken üst satır onunla çakışmasın.
                .opacity(model.toast == nil ? 0.62 : 0)
        }
    }

    @ViewBuilder
    private var number: some View {
        if model.settings.lcdDigits {
            SegmentDisplay(text: model.segmentText, ink: theme.lcdInk, ghostOpacity: theme.lcdGhostOpacity)
        } else {
            Text(model.engine.error != nil ? "Hata" : model.displayText)
                .font(Font.system(size: m(40), weight: .medium, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.35)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private var bottomRow: some View {
        HStack(alignment: .center, spacing: m(8)) {
            Text(statusText)
                .font(.system(size: m.font(8.5), weight: .bold))
                .kerning(0.6)
                .lineLimit(1)
                .fixedSize()
                .opacity(0.55)
            Spacer(minLength: m(4))
            Text(detailText)
                .font(.system(size: m.font(9.5), weight: .medium))
                .lineLimit(1)
                .truncationMode(.middle)
                .minimumScaleFactor(0.75)
                .opacity(0.75)
        }
    }

    /// Sol alt: KDV oranı ve ondalık kipi; üzerine gelince kopyalama ipucu.
    private var statusText: String {
        if hovering, model.engine.error == nil {
            return "TIKLA: KOPYALA"
        }
        var text = "KDV " + model.taxRateText
        if model.settings.decimals >= 0 {
            text += "  ·  OND " + String(model.settings.decimals)
        }
        return text
    }

    /// Sağ alt: hata açıklaması ya da tutarın yazıyla hâli.
    private var detailText: String {
        if let error = model.errorText {
            return error + "  ·  C/AC"
        }
        if model.settings.showWords, model.engine.copyValue != 0 {
            return model.wordsText
        }
        return ""
    }

    // MARK: Bildirim

    @ViewBuilder
    private var toastLayer: some View {
        if let toast = model.toast {
            HStack(spacing: m(4)) {
                Image(systemName: toast.isError ? "exclamationmark.triangle.fill" : "checkmark")
                    .font(.system(size: m.font(9), weight: .heavy))
                Text(toast.text)
                    .font(.system(size: m.font(10.5), weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundColor(.white)
            .padding(.horizontal, m(9))
            .padding(.vertical, m(4))
            .background(Capsule().fill(Color.black.opacity(0.78)))
            .padding(.top, m(5))
            .padding(.leading, m(6))
            .frame(maxWidth: .infinity, alignment: .leading)
            .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .leading)))
            .allowsHitTesting(false)
        }
    }

    // MARK: Kopyalama menüsü

    @ViewBuilder
    private var copyMenu: some View {
        ForEach(CopyFormat.allCases, id: \.self) { format in
            Button(menuTitle(for: format)) {
                model.copy(format)
            }
        }
        Divider()
        Button("Yapıştır") {
            model.paste()
        }
        if model.engine.hasMemory {
            Divider()
            Button("Belleği Çağır (MR):  " + model.memoryText) {
                model.press(.memoryRecall)
            }
            Button("Belleği Sil (MC)") {
                model.press(.memoryClear)
            }
        }
    }

    private func menuTitle(for format: CopyFormat) -> String {
        guard model.engine.error == nil else { return format.title }
        var preview = model.string(for: format)
        if preview.count > 46 {
            preview = String(preview.prefix(45)) + "…"
        }
        return format.title + ":  " + preview
    }
}
