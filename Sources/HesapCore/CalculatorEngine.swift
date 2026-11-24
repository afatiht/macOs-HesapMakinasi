import Foundation

public enum Op: String, Codable, CaseIterable, Sendable {
    case add, subtract, multiply, divide

    public var symbol: String {
        switch self {
        case .add: return "+"
        case .subtract: return "−"
        case .multiply: return "×"
        case .divide: return "÷"
        }
    }
}

public enum CalcKey: Hashable, Sendable {
    case digit(Int)
    case doubleZero
    case decimal
    case op(Op)
    case equals
    case percent
    case markUp
    case toggleSign
    case backspace
    case clear
    case memoryClear
    case memoryRecall
    case memoryAdd
    case memorySubtract
    case taxAdd
    case taxRemove
    /// Vekâlet ücreti: KDV dâhil tutardan hesaba yatacak net tahsilat (KDV tevkifatlı ya da tevkifatsız).
    case vekalet(tevkifat: Bool)
}

public enum DecimalMode: Equatable, Sendable {
    /// Serbest: sonuç 12 haneye sığacak kadar ondalıkla gösterilir.
    case float
    /// Sabit: sonuçlar verilen haneye yuvarlanır (5/4).
    case fixed(Int)
}

public enum CalcError: String, Sendable {
    case divideByZero
    case overflow

    public var message: String {
        switch self {
        case .divideByZero: return "Sıfıra bölünemez"
        case .overflow: return "Sayı çok büyük"
        }
    }
}

public struct PressResult {
    /// Bu tuşla fişe eklenen satırlar.
    public var lines: [TapeLine] = []
    /// Tuş bu durumda geçersizdi (hata kilidi, hane sınırı vb.).
    public var rejected = false
}

/// Masaüstü tipi hesap makinesi mantığı: işlemler girildiği sırayla yapılır
/// (2 + 3 × 4 = 20), "=" tekrarlandıkça son işlem yinelenir.
public struct CalculatorEngine {
    public enum Phase: Equatable, Sendable {
        /// Temiz başlangıç: ekranda 0.
        case start
        /// Rakam yazılıyor.
        case typing
        /// Ekranda yazılmamış bir işlenen var (bellekten çağrıldı, yapıştırıldı, işareti değişti).
        case operand
        /// İşlem tuşuna yeni basıldı, ikinci sayı bekleniyor.
        case afterOperator
        /// Sonuç gösteriliyor.
        case result
    }

    /// Yazarken girilebilecek en fazla hane.
    public static let maxEntryDigits = 12
    /// Sonuçta izin verilen en fazla tam sayı hanesi.
    public static let maxIntegerDigits = 15

    // MARK: Ayarlar

    public var decimalMode: DecimalMode = .float
    /// KDV oranı (yüzde).
    public var taxRate: Decimal = 20
    /// Serbest meslek makbuzundaki gelir vergisi stopajı (yüzde). 0 ise stopaj uygulanmaz.
    public var stopajRate: Decimal = 20

    // MARK: Durum

    public private(set) var phase: Phase = .start
    public private(set) var entry = ""
    public private(set) var entryNegative = false
    public private(set) var value: Decimal = 0
    public private(set) var valueIsResult = false
    public private(set) var accumulator: Decimal?
    public private(set) var pending: Op?
    public private(set) var memory: Decimal = 0
    public private(set) var error: CalcError?

    private var repeatOp: (op: Op, operand: Decimal)?
    private var percentBase: (base: Decimal, amount: Decimal)?
    private var blockParts: [String] = []
    private var blockClosed = false

    public init() {}

    // MARK: Okuma

    public var isTyping: Bool { phase == .typing }
    public var hasMemory: Bool { memory != 0 }

    /// Hiçbir şey girilmemiş, temizlenecek bir şey yok.
    public var isPristine: Bool {
        phase == .start && pending == nil && error == nil && value == 0
    }

    /// Ekrandaki sayının değeri.
    public var displayedValue: Decimal {
        guard phase == .typing else { return value }
        var text = entry
        if text.hasSuffix(".") { text.removeLast() }
        let magnitude = TRNumber.decimal(from: text.isEmpty ? "0" : text) ?? 0
        return entryNegative ? -magnitude : magnitude
    }

    /// Sonuçlar için sabit ondalık hane sayısı (serbest kipte `nil`).
    public var resultDecimals: Int? {
        if case .fixed(let digits) = decimalMode { return digits }
        return nil
    }

    private var displayDecimals: Int? {
        valueIsResult ? resultDecimals : nil
    }

    /// Ekranda görünen sayı (Türkçe biçimli).
    public func displayText(grouping: Bool = true, minus: String = "−") -> String {
        if phase == .typing {
            if grouping {
                return TRNumber.formatEntry(entry, negative: entryNegative, minus: minus)
            }
            return (entryNegative ? minus : "") + entry.replacingOccurrences(of: ".", with: ",")
        }
        if let digits = displayDecimals {
            return TRNumber.format(value, minFraction: digits, maxFraction: digits, grouping: grouping, minus: minus)
        }
        return TRNumber.formatFloat(value, grouping: grouping, minus: minus)
    }

    /// Ekranda görünen değerin, göründüğü hassasiyete yuvarlanmış hâli (kopyalama için).
    public var copyValue: Decimal {
        if phase == .typing { return displayedValue }
        if let digits = displayDecimals { return TRNumber.rounded(value, scale: digits) }
        return TRNumber.rounded(value, scale: TRNumber.floatFractionDigits(for: value))
    }

    /// Ekranın üst satırında gösterilen işlem özeti: "1.250 + 350,5 ×".
    public var expression: String {
        var parts = blockParts
        if blockClosed {
            parts.append("=")
        } else if let pending {
            parts.append(pending.symbol)
        }
        return parts.joined(separator: " ")
    }

    // MARK: Dışarıdan değer verme

    /// Kayıtlı bellek değerini geri yükler.
    public mutating func restoreMemory(_ stored: Decimal) {
        if magnitudeOK(stored) { memory = stored }
    }

    /// Ekrana hazır bir sayı koyar (yapıştırma, fişten geri çağırma).
    @discardableResult
    public mutating func setOperand(_ newValue: Decimal) -> Bool {
        guard error == nil, !newValue.isNaN, magnitudeOK(newValue) else { return false }
        percentBase = nil
        placeOperand(newValue)
        return true
    }

    // MARK: Tuşlar

    @discardableResult
    public mutating func press(_ key: CalcKey) -> PressResult {
        var out = PressResult()
        let percentContext = percentBase
        percentBase = nil

        if error != nil {
            switch key {
            case .clear:
                allClear()
            case .memoryClear:
                memory = 0
            default:
                out.rejected = true
            }
            return out
        }

        switch key {
        case .digit(let digit):
            beginTyping()
            if !appendDigit(digit) { out.rejected = true }
        case .doubleZero:
            beginTyping()
            if !appendDigit(0) {
                out.rejected = true
            } else {
                _ = appendDigit(0)
            }
        case .decimal:
            beginTyping()
            if entry.isEmpty {
                entry = "0."
            } else if entry.contains(".") {
                out.rejected = true
            } else if entryDigitCount >= Self.maxEntryDigits {
                out.rejected = true
            } else {
                entry.append(".")
            }
        case .op(let op):
            pressOperator(op, percentContext: percentContext, &out)
        case .equals:
            _ = pressEquals(&out)
        case .percent:
            pressPercent(&out)
        case .markUp:
            pressMarkUp(&out)
        case .toggleSign:
            pressToggleSign(&out)
        case .backspace:
            pressBackspace(&out)
        case .clear:
            pressClear(&out)
        case .memoryClear:
            memory = 0
        case .memoryRecall:
            placeOperand(memory)
        case .memoryAdd:
            pressMemory(adding: true, &out)
        case .memorySubtract:
            pressMemory(adding: false, &out)
        case .taxAdd:
            pressTax(adding: true, &out)
        case .taxRemove:
            pressTax(adding: false, &out)
        case .vekalet(let tevkifat):
            pressVekalet(tevkifat: tevkifat, &out)
        }
        return out
    }

    // MARK: Giriş

    private var entryDigitCount: Int {
        entry.reduce(0) { $0 + ($1 == "." ? 0 : 1) }
    }

    private mutating func beginTyping() {
        guard phase != .typing else { return }
        if pending == nil {
            // Yeni bir hesap başlıyor.
            repeatOp = nil
            accumulator = nil
            resetBlock()
        }
        entry = ""
        entryNegative = false
        valueIsResult = false
        phase = .typing
    }

    private mutating func appendDigit(_ digit: Int) -> Bool {
        let character = String(max(0, min(9, digit)))
        if entry.isEmpty || entry == "0" {
            entry = character
            return true
        }
        guard entryDigitCount < Self.maxEntryDigits else { return false }
        entry.append(character)
        return true
    }

    private mutating func placeOperand(_ newValue: Decimal) {
        if pending == nil {
            repeatOp = nil
            accumulator = nil
            resetBlock()
        }
        value = newValue
        entry = ""
        entryNegative = false
        valueIsResult = false
        phase = .operand
    }

    private mutating func commitEntry() {
        value = displayedValue
        entry = ""
        entryNegative = false
    }

    // MARK: İşlemler

    private mutating func pressOperator(
        _ op: Op,
        percentContext: (base: Decimal, amount: Decimal)?,
        _ out: inout PressResult
    ) {
        // "A × B %" sonucundan hemen sonra + / −: yüzdeyi tabana ekler ya da tabandan düşer.
        if phase == .result, let context = percentContext, op == .add || op == .subtract {
            let raw = op == .add ? context.base + context.amount : context.base - context.amount
            emitFirst(context.base, &out)
            emitOperand(op.symbol, context.amount, &out)
            guard let result = finalize(raw, &out) else { return }
            finish(result, &out)
            return
        }

        if phase == .afterOperator {
            // İşlem tuşu değiştirildi.
            pending = op
            return
        }

        let operand = displayedValue
        if let current = pending, let left = accumulator {
            emitOperand(current.symbol, operand, &out)
            guard let partial = apply(current, left, operand, &out) else { return }
            accumulator = partial
            value = partial
        } else {
            emitFirst(operand, &out)
            accumulator = operand
            value = operand
        }
        pending = op
        entry = ""
        entryNegative = false
        valueIsResult = false
        repeatOp = nil
        phase = .afterOperator
    }

    /// - Returns: İşlem hatasız tamamlandıysa `true`.
    private mutating func pressEquals(_ out: inout PressResult) -> Bool {
        if let current = pending, let left = accumulator {
            // "5 × =" → 25: ikinci sayı girilmediyse ilk sayı kullanılır.
            let operand = phase == .afterOperator ? left : displayedValue
            emitOperand(current.symbol, operand, &out)
            guard let raw = apply(current, left, operand, &out), let result = finalize(raw, &out) else { return false }
            finish(result, &out)
            repeatOp = (current, operand)
            return true
        }
        if phase == .result, let last = repeatOp {
            // "=" tekrarı: son işlemi sonuca yeniden uygular.
            let base = value
            emitFirst(base, &out)
            emitOperand(last.op.symbol, last.operand, &out)
            guard let raw = apply(last.op, base, last.operand, &out), let result = finalize(raw, &out) else { return false }
            finish(result, &out)
            repeatOp = last
            return true
        }
        if phase == .typing || phase == .operand {
            commitEntry()
            valueIsResult = false
            phase = .result
        }
        return true
    }

    private mutating func pressPercent(_ out: inout PressResult) {
        guard phase != .afterOperator, phase != .start else {
            out.rejected = true
            return
        }
        let operand = displayedValue
        guard let current = pending, let left = accumulator else {
            // Tek başına: 20 % → 0,2
            emitFirst(operand, suffix: "%", &out)
            guard let result = finalize(operand / 100, &out) else { return }
            finish(result, &out)
            return
        }

        emitOperand(current.symbol, operand, suffix: "%", &out)
        let raw: Decimal
        switch current {
        case .add:
            raw = left + left * operand / 100
        case .subtract:
            raw = left - left * operand / 100
        case .multiply:
            raw = left * operand / 100
        case .divide:
            guard operand != 0 else {
                fail(.divideByZero, &out)
                return
            }
            raw = left * 100 / operand
        }
        guard let result = finalize(raw, &out) else { return }
        finish(result, &out)
        if current == .multiply {
            percentBase = (left, result)
        }
    }

    /// MU (kâr marjı) tuşu:
    /// A × B MU → A'ya %B ekler · A ÷ B MU → satış fiyatı (%B kâr marjıyla)
    /// A − B MU → B'den A'ya yüzde değişim · A + B MU → (A + B) / B yüzdesi
    private mutating func pressMarkUp(_ out: inout PressResult) {
        guard let current = pending, let left = accumulator, phase == .typing || phase == .operand else {
            out.rejected = true
            return
        }
        let operand = displayedValue
        emitOperand(
            current.symbol, operand, label: "MU",
            summary: current.symbol + " " + TRNumber.formatFloat(operand, minus: "−") + " MU", &out
        )
        let raw: Decimal
        switch current {
        case .multiply:
            raw = left * (1 + operand / 100)
        case .divide:
            let divisor = 1 - operand / 100
            guard divisor != 0 else {
                fail(.divideByZero, &out)
                return
            }
            raw = left / divisor
        case .subtract:
            guard operand != 0 else {
                fail(.divideByZero, &out)
                return
            }
            raw = (left - operand) / operand * 100
        case .add:
            guard operand != 0 else {
                fail(.divideByZero, &out)
                return
            }
            raw = (left + operand) / operand * 100
        }
        guard let result = finalize(raw, &out) else { return }
        finish(result, &out)
    }

    private mutating func pressToggleSign(_ out: inout PressResult) {
        switch phase {
        case .typing:
            entryNegative.toggle()
        case .afterOperator:
            value = -value
            phase = .operand
        case .operand, .result:
            value = -value
        case .start:
            out.rejected = true
        }
    }

    private mutating func pressBackspace(_ out: inout PressResult) {
        guard phase == .typing else {
            out.rejected = true
            return
        }
        entry.removeLast()
        if entry.isEmpty {
            clearEntry()
        }
    }

    private mutating func clearEntry() {
        entry = ""
        entryNegative = false
        value = 0
        valueIsResult = false
        if pending != nil {
            phase = .operand
        } else {
            phase = .start
            resetBlock()
        }
    }

    /// C/AC: yazarken yalnızca girişi siler (C), aksi hâlde her şeyi sıfırlar (AC).
    private mutating func pressClear(_ out: inout PressResult) {
        if phase == .typing {
            clearEntry()
            return
        }
        if pending != nil {
            out.lines.append(TapeLine(kind: .note, label: "iptal"))
        }
        allClear()
    }

    private mutating func allClear() {
        phase = .start
        entry = ""
        entryNegative = false
        value = 0
        valueIsResult = false
        accumulator = nil
        pending = nil
        error = nil
        repeatOp = nil
        percentBase = nil
        resetBlock()
    }

    private mutating func pressMemory(adding: Bool, _ out: inout PressResult) {
        if pending != nil {
            guard pressEquals(&out) else { return }
        } else if phase == .typing || phase == .operand {
            commitEntry()
        }
        let amount = value
        let updated = adding ? memory + amount : memory - amount
        guard magnitudeOK(updated) else {
            fail(.overflow, &out)
            return
        }
        memory = updated
        out.lines.append(
            TapeLine(kind: .memory, symbol: adding ? "M+" : "M−", value: amount, decimals: displayDecimals)
        )
        phase = .result
    }

    /// KDV+ ekrandaki tutara KDV ekler, KDV− KDV dâhil tutardan KDV'yi ayırır.
    /// Tutarlar kuruşa (sabit kipte seçili haneye) yuvarlanır.
    private mutating func pressTax(adding: Bool, _ out: inout PressResult) {
        if pending != nil {
            guard pressEquals(&out) else { return }
        } else if phase == .typing || phase == .operand {
            commitEntry()
        }
        let scale = resultDecimals ?? 2
        let base = value
        let label = "KDV %" + TRNumber.formatFloat(taxRate)

        if adding {
            let tax = TRNumber.rounded(base * taxRate / 100, scale: scale)
            emitFirst(base, &out)
            emitOperand("+", tax, label: label, decimals: resultDecimals, summary: "+ " + label, &out)
            guard let total = finalize(TRNumber.rounded(base + tax, scale: scale), &out) else { return }
            finish(total, &out)
        } else {
            let divisor = 1 + taxRate / 100
            emitFirst(base, &out)
            guard divisor != 0 else {
                fail(.divideByZero, &out)
                return
            }
            let net = TRNumber.rounded(base / divisor, scale: scale)
            emitOperand("−", base - net, label: label, decimals: resultDecimals, summary: "− " + label, &out)
            guard let result = finalize(net, &out) else { return }
            finish(result, &out)
        }
    }

    /// VEK tuşları: ekrandaki KDV dâhil vekâlet ücretinden hesaba yatacak net tahsilatı bulur.
    ///
    ///     Brüt      = Toplam ÷ (1 + KDV oranı)
    ///     KDV       = Toplam − Brüt
    ///     Stopaj    = Brüt × stopaj oranı (%20)
    ///     Tevkifat  = KDV × 5/10                (yalnızca tevkifatlı tuşta)
    ///     Net       = Brüt + KDV − Tevkifat − Stopaj
    ///
    /// Formül, serbest meslek makbuzu hesaplama aracındaki (makbuz-ve-faiz-hesaplama) ile aynıdır.
    private mutating func pressVekalet(tevkifat: Bool, _ out: inout PressResult) {
        if pending != nil {
            guard pressEquals(&out) else { return }
        } else if phase == .typing || phase == .operand {
            commitEntry()
        }
        let scale = resultDecimals ?? 2
        let total = value
        let divisor = 1 + taxRate / 100
        emitFirst(total, &out)
        guard divisor != 0 else {
            fail(.divideByZero, &out)
            return
        }

        let grossExact = total / divisor
        let vatExact = total - grossExact
        let stopajExact = grossExact * stopajRate / 100
        let tevkifatExact = tevkifat ? vatExact / 2 : 0

        // Net tutar tam hesaplanıp en sonda yuvarlanır; kalemler fişte toplamı tutacak şekilde yazılır.
        let net = TRNumber.rounded(total - stopajExact - tevkifatExact, scale: scale)
        let gross = TRNumber.rounded(grossExact, scale: scale)
        var stopaj = TRNumber.rounded(stopajExact, scale: scale)
        var tevkifatAmount: Decimal = 0
        if tevkifat {
            tevkifatAmount = total - stopaj - net
        } else {
            stopaj = total - net
        }

        let vatLabel = "KDV %" + TRNumber.formatFloat(taxRate)
        out.lines.append(TapeLine(kind: .info, value: gross, label: "Brüt", decimals: resultDecimals))
        out.lines.append(TapeLine(kind: .info, value: total - gross, label: vatLabel, decimals: resultDecimals))
        if stopajRate != 0 {
            emitOperand(
                "−", stopaj, label: "Stopaj %" + TRNumber.formatFloat(stopajRate),
                decimals: resultDecimals, summary: "− Stopaj", &out
            )
        }
        if tevkifat {
            emitOperand(
                "−", tevkifatAmount, label: "Tevkifat 5/10",
                decimals: resultDecimals, summary: "− Tevkifat", &out
            )
        }
        guard let result = finalize(net, &out) else { return }
        finish(result, &out)
    }

    // MARK: Hesap yardımcıları

    private func magnitudeOK(_ number: Decimal) -> Bool {
        guard !number.isNaN else { return false }
        return TRNumber.integerDigitCount(number) <= Self.maxIntegerDigits
    }

    private mutating func apply(_ op: Op, _ left: Decimal, _ right: Decimal, _ out: inout PressResult) -> Decimal? {
        let raw: Decimal
        switch op {
        case .add:
            raw = left + right
        case .subtract:
            raw = left - right
        case .multiply:
            raw = left * right
        case .divide:
            guard right != 0 else {
                fail(.divideByZero, &out)
                return nil
            }
            raw = left / right
        }
        guard magnitudeOK(raw) else {
            fail(.overflow, &out)
            return nil
        }
        return raw
    }

    /// Sonucu seçili ondalık kipe göre yuvarlar.
    private mutating func finalize(_ raw: Decimal, _ out: inout PressResult) -> Decimal? {
        guard magnitudeOK(raw) else {
            fail(.overflow, &out)
            return nil
        }
        switch decimalMode {
        case .fixed(let digits):
            return TRNumber.rounded(raw, scale: digits)
        case .float:
            return TRNumber.rounded(raw, scale: 20)
        }
    }

    private mutating func finish(_ result: Decimal, _ out: inout PressResult) {
        out.lines.append(TapeLine(kind: .result, symbol: "=", value: result, decimals: resultDecimals))
        value = result
        entry = ""
        entryNegative = false
        accumulator = nil
        pending = nil
        repeatOp = nil
        valueIsResult = true
        blockClosed = true
        phase = .result
    }

    private mutating func fail(_ reason: CalcError, _ out: inout PressResult) {
        out.lines.append(TapeLine(kind: .note, label: "Hata: " + reason.message))
        allClear()
        error = reason
    }

    // MARK: Fiş satırları

    private mutating func resetBlock() {
        blockParts = []
        blockClosed = false
    }

    /// Sabit ondalık kipinde tutar satırları (ilk sayı, toplanan ve çıkarılan) fişte aynı
    /// haneyle yazılır; çarpan, bölen ve yüzdeler girildiği gibi kalır.
    private func amountDecimals(_ number: Decimal) -> Int? {
        guard case .fixed(let digits) = decimalMode else { return nil }
        return TRNumber.components(number).fraction.count <= digits ? digits : nil
    }

    private mutating func emitFirst(_ number: Decimal, suffix: String = "", _ out: inout PressResult) {
        blockParts = [TRNumber.formatFloat(number, minus: "−") + suffix]
        blockClosed = false
        out.lines.append(
            TapeLine(
                kind: .operand,
                value: number,
                suffix: suffix,
                decimals: suffix.isEmpty ? amountDecimals(number) : nil,
                startsBlock: true
            )
        )
    }

    private mutating func emitOperand(
        _ symbol: String,
        _ number: Decimal,
        suffix: String = "",
        label: String = "",
        decimals: Int? = nil,
        summary: String? = nil,
        _ out: inout PressResult
    ) {
        // İşlem özetinde gösterilecek parça ("+ 350,5", "× 18%", "+ KDV %20").
        blockParts.append(summary ?? symbol + " " + TRNumber.formatFloat(number, minus: "−") + suffix)

        var lineDecimals = decimals
        if lineDecimals == nil, suffix.isEmpty, label.isEmpty, symbol == Op.add.symbol || symbol == Op.subtract.symbol {
            lineDecimals = amountDecimals(number)
        }
        out.lines.append(
            TapeLine(kind: .operand, symbol: symbol, value: number, suffix: suffix, label: label, decimals: lineDecimals)
        )
    }
}
