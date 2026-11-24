import AppKit
import Combine
import HesapCore
import SwiftUI

/// Arayüzün bağlandığı durum: hesap motoru, fiş, pano işlemleri ve kalıcılık.
final class CalculatorModel: ObservableObject {
    struct Toast: Equatable {
        let id = UUID()
        let text: String
        let isError: Bool
    }

    static let tapeLimit = 400

    let settings: AppSettings

    @Published private(set) var engine = CalculatorEngine()
    @Published private(set) var tape: [TapeLine] = []
    /// Klavyeden basılan tuş (ekrandaki tuşu kısa süre basılı gösterir).
    @Published private(set) var activeKey: CalcKey?
    @Published private(set) var toast: Toast?
    /// Geçersiz tuşta ekranı sallamak için artan sayaç.
    @Published private(set) var shakeCount = 0
    @Published private(set) var copiedLineID: UUID?
    /// Fiş hesap makinesinin solunda mı (ekran kenarına göre belirlenir).
    @Published var tapeOnLeft = true

    /// Son tuş basımının zamanı (güncelleme, kullanım sırasında araya girmesin diye).
    private(set) var lastInteraction = Date.distantPast
    /// Panel bir sonraki açılışta göstereceği bildirim (ör. "1.1.42 sürümüne güncellendi").
    var pendingNotice: String?

    /// Ayarlar menüsünü aç.
    var onRequestMenu: (() -> Void)?
    /// KDV oranı menüsünü aç.
    var onRequestTaxMenu: (() -> Void)?
    /// Paneli kapat.
    var onRequestClose: (() -> Void)?

    private let persist: Bool
    private var cancellables = Set<AnyCancellable>()
    private var saveScheduled = false

    init(settings: AppSettings, persist: Bool = true) {
        self.settings = settings
        self.persist = persist

        if persist { loadState() }

        settings.$decimals
            .sink { [weak self] value in
                self?.engine.decimalMode = value < 0 ? .float : .fixed(value)
            }
            .store(in: &cancellables)
        settings.$taxRate
            .sink { [weak self] value in
                self?.engine.taxRate = value
            }
            .store(in: &cancellables)
        settings.$stopajRate
            .sink { [weak self] value in
                self?.engine.stopajRate = value
            }
            .store(in: &cancellables)
        settings.objectWillChange
            .sink { [weak self] _ in
                self?.objectWillChange.send()
            }
            .store(in: &cancellables)
    }

    // MARK: Ekran

    /// Ekrandaki sayı ("−1.234,56").
    var displayText: String {
        engine.displayText()
    }

    /// 7 parçalı ekran için metin; hata durumunda "E … 0".
    var segmentText: String {
        engine.error != nil ? "E          0" : engine.displayText()
    }

    var expressionText: String {
        engine.expression
    }

    var errorText: String? {
        engine.error?.message
    }

    var wordsText: String {
        guard engine.error == nil else { return "" }
        return TRWords.lira(engine.copyValue)
    }

    var taxRateText: String {
        "%" + TRNumber.formatFloat(settings.taxRate)
    }

    var memoryText: String {
        TRNumber.formatFloat(engine.memory, minus: "−")
    }

    /// Menü çubuğunda gösterilecek kısa metin.
    var menuBarText: String {
        engine.error != nil ? "Hata" : engine.displayText()
    }

    // MARK: Tuşlar

    func press(_ key: CalcKey, flash: Bool = false) {
        if flash { flashKey(key) }
        DebugLog.write("tuş \(key)")
        lastInteraction = Date()
        let memoryBefore = engine.memory
        let result = engine.press(key)
        if result.rejected {
            shakeCount += 1
        }
        if !result.lines.isEmpty {
            withAnimation(.spring(response: 0.32, dampingFraction: 0.86)) {
                tape.append(contentsOf: result.lines)
                if tape.count > Self.tapeLimit {
                    tape.removeFirst(tape.count - Self.tapeLimit)
                }
            }
            if settings.autoCopy, result.lines.last?.kind == .result {
                copy(showToast: false)
            }
        }
        if !result.lines.isEmpty || engine.memory != memoryBefore {
            scheduleSave()
        }
    }

    /// Esc: önce girişi, sonra hesabı temizler; temizlenecek bir şey yoksa paneli kapatır.
    func escape() {
        if engine.isPristine {
            onRequestClose?()
        } else {
            press(.clear, flash: true)
        }
    }

    private func flashKey(_ key: CalcKey) {
        activeKey = key
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11) { [weak self] in
            guard let self = self, self.activeKey == key else { return }
            self.activeKey = nil
        }
    }

    // MARK: Pano

    /// Ekrandaki değerin istenen biçimdeki metni.
    func string(for format: CopyFormat) -> String {
        let value = engine.copyValue
        switch format {
        case .formatted:
            return trimmedDisplay(grouping: true)
        case .plain:
            return trimmedDisplay(grouping: false)
        case .liraSuffix:
            return TRNumber.format(value, minFraction: 2, maxFraction: 2) + " TL"
        case .liraSymbol:
            let magnitude = value < 0 ? -value : value
            let text = "₺" + TRNumber.format(magnitude, minFraction: 2, maxFraction: 2)
            return value < 0 && TRNumber.rounded(value, scale: 2) != 0 ? "-" + text : text
        case .words:
            return TRWords.lira(value)
        case .wordsJoined:
            return TRWords.lira(value, joined: true)
        case .figuresAndWords:
            return TRWords.liraWithFigures(value)
        }
    }

    private func trimmedDisplay(grouping: Bool) -> String {
        var text = engine.displayText(grouping: grouping, minus: "-")
        if text.hasSuffix(",") { text.removeLast() }
        return text
    }

    func copy(_ format: CopyFormat? = nil, showToast: Bool = true) {
        guard engine.error == nil else {
            shakeCount += 1
            return
        }
        writeToPasteboard(string(for: format ?? settings.copyFormat))
        if showToast { show(toast: "Kopyalandı") }
    }

    func copy(line: TapeLine) {
        guard line.kind != .note else { return }
        let grouping = settings.copyFormat != .plain
        writeToPasteboard(line.formattedValue(grouping: grouping, minus: "-", includeSuffix: false))
        copiedLineID = line.id
        let id = line.id
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) { [weak self] in
            guard let self = self, self.copiedLineID == id else { return }
            self.copiedLineID = nil
        }
    }

    func copyTape() {
        guard !tape.isEmpty else { return }
        writeToPasteboard(TapeText.plain(tape))
        show(toast: "Fiş kopyalandı")
    }

    func paste() {
        guard let text = NSPasteboard.general.string(forType: .string), let value = TRNumber.parse(text) else {
            shakeCount += 1
            show(toast: "Panoda sayı yok", isError: true)
            return
        }
        place(value, toast: "Yapıştırıldı")
    }

    /// Fişteki bir satırın değerini ekrana alır.
    func recall(line: TapeLine) {
        guard line.kind != .note else { return }
        place(line.value, toast: "Ekrana alındı")
    }

    private func place(_ value: Decimal, toast text: String) {
        if engine.setOperand(value) {
            show(toast: text)
        } else {
            shakeCount += 1
        }
    }

    private func writeToPasteboard(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Bekleyen bildirimi (varsa) ekranda gösterir.
    func showPendingNotice() {
        guard let notice = pendingNotice else { return }
        pendingNotice = nil
        show(toast: notice, duration: 3)
    }

    private func show(toast text: String, isError: Bool = false, duration: TimeInterval = 1.2) {
        let item = Toast(text: text, isError: isError)
        withAnimation(.easeOut(duration: 0.15)) {
            toast = item
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard let self = self, self.toast?.id == item.id else { return }
            withAnimation(.easeIn(duration: 0.2)) {
                self.toast = nil
            }
        }
    }

    // MARK: Fiş

    func clearTape() {
        guard !tape.isEmpty else { return }
        withAnimation(.easeIn(duration: 0.22)) {
            tape.removeAll()
        }
        scheduleSave()
    }

    func remove(line: TapeLine) {
        withAnimation(.easeOut(duration: 0.2)) {
            tape.removeAll { $0.id == line.id }
        }
        scheduleSave()
    }

    func toggleTape() {
        settings.showTape.toggle()
    }

    func togglePin() {
        settings.pinned.toggle()
    }

    // MARK: Kalıcılık

    private struct SavedState: Codable {
        var tape: [TapeLine]
        var memory: String
    }

    private static var stateURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("HesapMakinasi", isDirectory: true).appendingPathComponent("durum.json")
    }

    private func loadState() {
        guard let url = Self.stateURL, let data = try? Data(contentsOf: url) else { return }
        guard let state = try? JSONDecoder().decode(SavedState.self, from: data) else { return }
        tape = Array(state.tape.suffix(Self.tapeLimit))
        if let memory = TRNumber.decimal(from: state.memory) {
            engine.restoreMemory(memory)
        }
    }

    private func scheduleSave() {
        guard persist, !saveScheduled else { return }
        saveScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.saveNow()
        }
    }

    func saveNow() {
        saveScheduled = false
        guard persist, let url = Self.stateURL else { return }
        let state = SavedState(tape: tape, memory: TRNumber.canonical(engine.memory))
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
