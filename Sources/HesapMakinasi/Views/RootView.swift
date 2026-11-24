import SwiftUI

/// Pencerenin tamamı: hesap makinesi ve yanından çıkan fiş.
/// Gövde pencerenin bir kenarına yaslanır; fiş gövdenin arkasından dışarı doğru kayar.
/// Pencerenin genişliğini `PanelController` fişin durumuna göre ayarlar.
struct RootView: View {
    @ObservedObject var model: CalculatorModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let showTape = model.settings.showTape
        let onLeft = model.tapeOnLeft
        // Fiş ve gövde aynı kenara hizalıdır; açıkken fiş gövdenin dışına doğru kaydırılır.
        let shownOffset = (Metrics.calcWidth - Metrics.tapeOverlap) * (onLeft ? -1 : 1)

        ZStack(alignment: onLeft ? .trailing : .leading) {
            TapeView()
                .offset(x: showTape ? shownOffset : 0)
                .opacity(showTape ? 1 : 0)
                .allowsHitTesting(showTape)
            CalculatorView()
        }
        .padding(Metrics.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: onLeft ? .trailing : .leading)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: showTape)
        .environment(\.theme, Theme.resolve(model.settings.theme, scheme: colorScheme))
        .environmentObject(model)
    }
}
