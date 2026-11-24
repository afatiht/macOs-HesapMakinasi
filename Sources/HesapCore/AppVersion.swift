import Foundation

/// Sürüm numarası karşılaştırması ("v1.1.42" biçimindeki etiketler için).
public enum AppVersion {
    /// "v1.2.10" → [1, 2, 10]. Sayı olmayan ekler yok sayılır.
    public static func components(_ text: String) -> [Int] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = trimmed.hasPrefix("v") || trimmed.hasPrefix("V") ? String(trimmed.dropFirst()) : trimmed
        return body.split(separator: ".").map { part in
            Int(part.prefix(while: { $0.isASCII && $0.isNumber })) ?? 0
        }
    }

    /// `candidate`, `current` sürümünden yeni mi.
    public static func isNewer(_ candidate: String, than current: String) -> Bool {
        let left = components(candidate)
        let right = components(current)
        guard !left.isEmpty else { return false }
        for index in 0..<max(left.count, right.count) {
            let a = index < left.count ? left[index] : 0
            let b = index < right.count ? right[index] : 0
            if a != b { return a > b }
        }
        return false
    }
}
