import SwiftUI

/// Pencerenin tamamı: hesap makinesi ve yanından çıkan fiş.
/// Gövde pencerenin bir kenarına yaslanır; fiş gövdenin arkasından dışarı doğru kayar.
/// Pencerenin boyutunu `PanelController` fişin durumuna ve boyut ayarına göre belirler.
struct RootView: View {
    @ObservedObject var model: CalculatorModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let m = Metrics(scale: model.settings.size.scale)
        let showTape = model.settings.showTape
        let onLeft = model.tapeOnLeft
        // Fiş ve gövde aynı kenara hizalıdır; açıkken fiş gövdenin dışına doğru kaydırılır.
        let shownOffset = (m.calcWidth - m.tapeOverlap) * (onLeft ? -1 : 1)

        ZStack(alignment: onLeft ? .trailing : .leading) {
            TapeView()
                .offset(x: showTape ? shownOffset : 0)
                .opacity(showTape ? 1 : 0)
                .allowsHitTesting(showTape)
            CalculatorView()
        }
        .padding(m.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: onLeft ? .trailing : .leading)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: showTape)
        .environment(\.metrics, m)
        .environment(\.theme, Theme.resolve(model.settings.theme, scheme: colorScheme))
        .environmentObject(model)
    }
}
