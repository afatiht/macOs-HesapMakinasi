import Foundation

/// Tutarı Türkçe yazıya çevirir: 1.234,56 → "bin iki yüz otuz dört Türk lirası elli altı kuruş".
public enum TRWords {
    private static let ones = ["", "bir", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz"]
    private static let tens = ["", "on", "yirmi", "otuz", "kırk", "elli", "altmış", "yetmiş", "seksen", "doksan"]
    private static let scales = ["", "bin", "milyon", "milyar", "trilyon", "katrilyon", "kentilyon"]

    /// 0...999 arası bir grubu sözcüklere ayırır.
    private static func groupWords(_ number: Int) -> [String] {
        var words: [String] = []
        let hundreds = number / 100
        let remainder = number % 100
        if hundreds > 0 {
            if hundreds > 1 { words.append(ones[hundreds]) }
            words.append("yüz")
        }
        if remainder >= 10 { words.append(tens[remainder / 10]) }
        if remainder % 10 > 0 { words.append(ones[remainder % 10]) }
        return words
    }

    /// Yalnızca rakamlardan oluşan bir tam sayı metnini sözcüklere çevirir.
    public static func integerWords(_ digits: String) -> [String] {
        let trimmed = String(digits.drop(while: { $0 == "0" }))
        guard !trimmed.isEmpty else { return ["sıfır"] }

        var groups: [Int] = []
        var remaining = Substring(trimmed)
        while !remaining.isEmpty {
            let chunk = remaining.suffix(3)
            groups.append(Int(chunk) ?? 0)
            remaining = remaining.dropLast(chunk.count)
        }
        guard groups.count <= scales.count else { return [trimmed] }

        var words: [String] = []
        for index in stride(from: groups.count - 1, through: 0, by: -1) {
            let group = groups[index]
            guard group > 0 else { continue }
            // "bir bin" denmez, yalnızca "bin" denir.
            if !(index == 1 && group == 1) {
                words.append(contentsOf: groupWords(group))
            }
            if index > 0 { words.append(scales[index]) }
        }
        return words
    }

    /// Tutarı lira ve kuruş olarak yazıyla verir.
    /// - Parameter joined: `true` ise rakam sözcükleri bitişik yazılır (çek/senet ve
    ///   dilekçe usulü: "binikiyüzotuzdört Türk lirası ellialtı kuruş").
    public static func lira(_ value: Decimal, joined: Bool = false) -> String {
        let amount = TRNumber.rounded(value, scale: 2)
        let parts = TRNumber.components(amount)
        var kurusText = parts.fraction
        while kurusText.count < 2 { kurusText.append("0") }
        let kurus = Int(kurusText.prefix(2)) ?? 0
        let separator = joined ? "" : " "

        var pieces: [String] = []
        if parts.integer != "0" || kurus == 0 {
            pieces.append(integerWords(parts.integer).joined(separator: separator) + " Türk lirası")
        }
        if kurus > 0 {
            pieces.append(groupWords(kurus).joined(separator: separator) + " kuruş")
        }
        let text = pieces.joined(separator: " ")
        return parts.negative ? "eksi " + text : text
    }

    /// Hukuki metinlerde kullanılan biçim: "1.234,56 TL (binikiyüzotuzdört Türk lirası ellialtı kuruş)".
    public static func liraWithFigures(_ value: Decimal) -> String {
        let amount = TRNumber.rounded(value, scale: 2)
        let figures = TRNumber.format(amount, minFraction: 2, maxFraction: 2)
        return "\(figures) TL (\(lira(amount, joined: true)))"
    }
}
