import Foundation

/// Türkçe sayı biçimi: binlik ayırıcı nokta, ondalık ayırıcı virgül (1.234.567,89).
/// Sistem diline bağlı kalmamak için biçimlendirme elle yapılır.
public enum TRNumber {
    static let posix = Locale(identifier: "en_US_POSIX")

    /// Serbest (F) kipte ekranda gösterilen toplam hane sayısı.
    public static let floatDigits = 12

    // MARK: - Temel yardımcılar

    /// "1234.56" biçimindeki standart metinden Decimal üretir.
    public static func decimal(from canonical: String) -> Decimal? {
        Decimal(string: canonical, locale: posix)
    }

    /// Decimal'i "1234.56" biçiminde, kayıpsız saklanabilir metne çevirir.
    public static func canonical(_ value: Decimal) -> String {
        let parts = components(value)
        var text = parts.integer
        if !parts.fraction.isEmpty { text += "." + parts.fraction }
        return (parts.negative ? "-" : "") + text
    }

    /// Yarım yukarı (5/4) yuvarlama.
    public static func rounded(_ value: Decimal, scale: Int) -> Decimal {
        var input = value
        var output = Decimal()
        NSDecimalRound(&output, &input, scale, .plain)
        return output
    }

    /// Tam kısımdaki hane sayısı (0,5 için 1).
    public static func integerDigitCount(_ value: Decimal) -> Int {
        components(value).integer.count
    }

    /// Serbest kipte bir değer için gösterilecek en fazla ondalık hane.
    public static func floatFractionDigits(for value: Decimal) -> Int {
        max(2, floatDigits - integerDigitCount(value))
    }

    /// Değeri işaret, tam kısım ve (sondaki sıfırlar atılmış) ondalık kısım olarak ayırır.
    static func components(_ value: Decimal) -> (negative: Bool, integer: String, fraction: String) {
        if value.isNaN { return (false, "0", "") }
        let negative = value < 0
        let magnitude = negative ? -value : value
        let text = magnitude.description
        let pieces = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        var integer = pieces.first.map(String.init) ?? "0"
        var fraction = pieces.count > 1 ? String(pieces[1]) : ""
        integer = String(integer.drop(while: { $0 == "0" }))
        if integer.isEmpty { integer = "0" }
        while fraction.hasSuffix("0") { fraction.removeLast() }
        let isZero = integer == "0" && fraction.isEmpty
        return (negative && !isZero, integer, fraction)
    }

    static func group(_ digits: String) -> String {
        guard digits.count > 3 else { return digits }
        var result = ""
        var counter = 0
        for character in digits.reversed() {
            if counter == 3 {
                result.append(".")
                counter = 0
            }
            result.append(character)
            counter += 1
        }
        return String(result.reversed())
    }

    // MARK: - Biçimlendirme

    /// Sayıyı Türkçe biçimde yazar.
    /// - Parameters:
    ///   - minFraction: En az ondalık hane (eksikse sıfırla doldurulur).
    ///   - maxFraction: En fazla ondalık hane (fazlası yuvarlanır).
    ///   - grouping: Binlik ayırıcı kullanılsın mı.
    ///   - minus: Eksi işareti (ekranda "−", panoda "-").
    public static func format(
        _ value: Decimal,
        minFraction: Int = 0,
        maxFraction: Int = 10,
        grouping: Bool = true,
        minus: String = "-"
    ) -> String {
        let parts = components(rounded(value, scale: max(maxFraction, minFraction)))
        var fraction = parts.fraction
        while fraction.count < minFraction { fraction.append("0") }
        var text = grouping ? group(parts.integer) : parts.integer
        if !fraction.isEmpty { text += "," + fraction }
        return (parts.negative ? minus : "") + text
    }

    /// Serbest (F) kip: toplam 12 haneye sığacak kadar ondalık gösterir.
    public static func formatFloat(_ value: Decimal, grouping: Bool = true, minus: String = "-") -> String {
        format(value, minFraction: 0, maxFraction: floatFractionDigits(for: value), grouping: grouping, minus: minus)
    }

    /// Yazılmakta olan girişi ("1234.50", "12." gibi) olduğu gibi, gruplayarak gösterir.
    public static func formatEntry(_ entry: String, negative: Bool, minus: String = "-") -> String {
        let pieces = entry.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let integer = pieces.first.map(String.init) ?? ""
        var text = group(integer.isEmpty ? "0" : integer)
        if pieces.count > 1 { text += "," + pieces[1] }
        return (negative ? minus : "") + text
    }

    // MARK: - Ayrıştırma (yapıştırma)

    /// Panodan gelen metni sayıya çevirir. "1.234,56", "1234,56", "₺1.234,56",
    /// "1.234,56 TL", "1,234.56", "(1.234,56)", "1234.56" biçimlerini tanır.
    public static func parse(_ raw: String) -> Decimal? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 64 else { return nil }

        var negative = false
        if text.hasPrefix("("), text.hasSuffix(")") {
            negative = true
            text = String(text.dropFirst().dropLast())
        }
        for token in ["₺", "TRY", "TL", "$", "€", "£", "%", "\u{00A0}", "\u{202F}", "\u{2009}", " ", "\t", "'", "’"] {
            text = text.replacingOccurrences(of: token, with: "", options: .caseInsensitive)
        }
        text = text.replacingOccurrences(of: "−", with: "-")
        if text.hasSuffix("-") {
            negative.toggle()
            text.removeLast()
        }
        if text.hasPrefix("-") {
            negative.toggle()
            text.removeFirst()
        } else if text.hasPrefix("+") {
            text.removeFirst()
        }

        let allowed = Set("0123456789.,")
        guard !text.isEmpty, text.allSatisfy({ allowed.contains($0) }) else { return nil }
        guard text.contains(where: { $0 != "." && $0 != "," }) else { return nil }

        let dots = text.filter { $0 == "." }.count
        let commas = text.filter { $0 == "," }.count
        var decimalSeparator: Character?

        if dots > 0, commas > 0 {
            // İkisi de varsa en sonda duran ondalık ayırıcıdır.
            guard let lastDot = text.lastIndex(of: "."), let lastComma = text.lastIndex(of: ",") else { return nil }
            let candidate: Character = lastDot > lastComma ? "." : ","
            guard text.filter({ $0 == candidate }).count == 1 else { return nil }
            decimalSeparator = candidate
        } else if commas == 1 {
            decimalSeparator = ","
        } else if dots == 1 {
            // "1.234" Türkçede bin iki yüz otuz dörttür; "12.5" ise ondalıktır.
            let pieces = text.split(separator: ".", omittingEmptySubsequences: false)
            let before = pieces[0]
            let after = pieces[1]
            let looksGrouped = after.count == 3 && (1...3).contains(before.count) && before != "0"
            decimalSeparator = looksGrouped ? nil : "."
        }

        var integer = text
        var fraction = ""
        if let separator = decimalSeparator, let index = text.lastIndex(of: separator) {
            integer = String(text[..<index])
            fraction = String(text[text.index(after: index)...])
        }
        integer = integer.filter { $0 != "." && $0 != "," }
        guard fraction.allSatisfy({ $0 != "." && $0 != "," }) else { return nil }
        integer = String(integer.drop(while: { $0 == "0" }))
        if integer.isEmpty { integer = "0" }
        guard integer.count <= 15, fraction.count <= 20 else { return nil }

        let canonical = fraction.isEmpty ? integer : integer + "." + fraction
        guard let value = decimal(from: canonical) else { return nil }
        return negative ? -value : value
    }
}
