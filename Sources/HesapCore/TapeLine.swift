import Foundation

/// Hesap fişindeki tek bir satır.
public struct TapeLine: Identifiable, Codable, Equatable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// İşleme giren sayı (ilk sayı ya da "+ 350" gibi bir adım).
        case operand
        /// "=" ile elde edilen sonuç.
        case result
        /// Belleğe ekleme/çıkarma.
        case memory
        /// Açıklama satırı (iptal, hata).
        case note
        /// Bilgi satırı: hesaba girmeyen ara tutar (ör. VEK hesabındaki brüt ve KDV).
        case info
    }

    public var id: UUID
    public var kind: Kind
    /// Satırın başındaki işaret: "", "+", "−", "×", "÷", "=", "M+", "M−".
    public var symbol: String
    /// Değerin kayıpsız metin hâli ("1234.56").
    public var valueText: String
    /// Sayıdan sonra gelen ek ("%" gibi).
    public var suffix: String
    /// Açıklama ("KDV %20", "MU", not metni).
    public var label: String
    /// Sabit ondalık hane sayısı; `nil` ise serbest biçim.
    public var decimals: Int?
    /// Yeni bir hesabın ilk satırı mı.
    public var startsBlock: Bool
    public var date: Date

    public init(
        kind: Kind,
        symbol: String = "",
        value: Decimal = 0,
        suffix: String = "",
        label: String = "",
        decimals: Int? = nil,
        startsBlock: Bool = false,
        date: Date = Date()
    ) {
        self.id = UUID()
        self.kind = kind
        self.symbol = symbol
        self.valueText = TRNumber.canonical(value)
        self.suffix = suffix
        self.label = label
        self.decimals = decimals
        self.startsBlock = startsBlock
        self.date = date
    }

    public var value: Decimal {
        TRNumber.decimal(from: valueText) ?? 0
    }

    public var isNegative: Bool {
        kind != .note && value < 0
    }

    /// Satırdaki sayının Türkçe biçimli hâli.
    public func formattedValue(grouping: Bool = true, minus: String = "−", includeSuffix: Bool = true) -> String {
        guard kind != .note else { return "" }
        let number: String
        if let decimals {
            number = TRNumber.format(value, minFraction: decimals, maxFraction: decimals, grouping: grouping, minus: minus)
        } else {
            number = TRNumber.formatFloat(value, grouping: grouping, minus: minus)
        }
        return includeSuffix ? number + suffix : number
    }
}

public enum TapeText {
    /// Fişi hizalanmış düz metin olarak verir (panoya kopyalamak için).
    public static func plain(_ lines: [TapeLine]) -> String {
        guard !lines.isEmpty else { return "" }

        struct Row {
            var left: String
            var right: String
            var ruleBefore: Bool
            var gapBefore: Bool
        }

        var rows: [Row] = []
        for (index, line) in lines.enumerated() {
            var left = line.symbol
            if !line.label.isEmpty {
                left += left.isEmpty ? line.label : " " + line.label
            }
            rows.append(
                Row(
                    left: left,
                    right: line.formattedValue(minus: "-"),
                    ruleBefore: line.kind == .result,
                    gapBefore: index > 0 && (line.startsBlock || line.kind == .memory || lines[index - 1].kind == .result)
                )
            )
        }

        let leftWidth = rows.map { $0.left.count }.max() ?? 0
        let rightWidth = rows.map { $0.right.count }.max() ?? 0
        let width = leftWidth + 2 + rightWidth

        var output: [String] = []
        for row in rows {
            if row.gapBefore { output.append("") }
            if row.ruleBefore { output.append(String(repeating: "-", count: width)) }
            let left = row.left + String(repeating: " ", count: leftWidth - row.left.count)
            let right = String(repeating: " ", count: rightWidth - row.right.count) + row.right
            output.append(left + "  " + right)
        }
        return output.joined(separator: "\n")
    }
}
