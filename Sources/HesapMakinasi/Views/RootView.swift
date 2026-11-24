import SwiftUI

/// Pencerenin tamamı: hesap makinesi ve yanından çıkan fiş.
/// Pencere sabit boyuttadır; fiş gizliyken o bölüm saydam kalır ve tıklamalar arkaya geçer.
struct RootView: View {
    @ObservedObject var model: CalculatorModel
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let showTape = model.settings.showTape
        let onLeft = model.tapeOnLeft
        let hiddenOffset = (Metrics.tapeWidth - Metrics.tapeOverlap) * (onLeft ? 1 : -1)

        ZStack(alignment: onLeft ? .leading : .trailing) {
            TapeView()
                .offset(x: showTape ? 0 : hiddenOffset)
                .opacity(showTape ? 1 : 0)
                .allowsHitTesting(showTape)
            CalculatorView()
                .frame(maxWidth: .infinity, alignment: onLeft ? .trailing : .leading)
        }
        .padding(Metrics.margin)
        .frame(width: Metrics.windowSize.width, height: Metrics.windowSize.height)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: showTape)
        .environment(\.theme, Theme.resolve(model.settings.theme, scheme: colorScheme))
        .environmentObject(model)
    }
}
