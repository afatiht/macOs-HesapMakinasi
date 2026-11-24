import Carbon.HIToolbox
import Combine
import Foundation
import HesapCore

/// Panoya kopyalama biçimleri.
enum CopyFormat: String, CaseIterable {
    case formatted
    case plain
    case liraSuffix
    case liraSymbol
    case words
    case wordsJoined
    case figuresAndWords

    /// Varsayılan olarak seçilebilen biçimler.
    static let selectable: [CopyFormat] = [.formatted, .plain, .liraSuffix, .liraSymbol]

    var title: String {
        switch self {
        case .formatted: return "Biçimli"
        case .plain: return "Sade"
        case .liraSuffix: return "TL ile"
        case .liraSymbol: return "₺ ile"
        case .words: return "Yazıyla"
        case .wordsJoined: return "Yazıyla (bitişik)"
        case .figuresAndWords: return "Rakam ve yazıyla"
        }
    }

    var example: String {
        switch self {
        case .formatted: return "1.234,56"
        case .plain: return "1234,56"
        case .liraSuffix: return "1.234,56 TL"
        case .liraSymbol: return "₺1.234,56"
        case .words: return "bin iki yüz otuz dört Türk lirası…"
        case .wordsJoined: return "binikiyüzotuzdört Türk lirası…"
        case .figuresAndWords: return "1.234,56 TL (binikiyüzotuzdört…)"
        }
    }
}

enum ThemeChoice: String, CaseIterable {
    case system
    case silver
    case graphite

    var title: String {
        switch self {
        case .system: return "Sistemle Uyumlu"
        case .silver: return "Gümüş"
        case .graphite: return "Grafit"
        }
    }
}

/// Arayüz boyutu.
enum SizeChoice: String, CaseIterable {
    case compact
    case medium
    case large

    var title: String {
        switch self {
        case .compact: return "Kompakt"
        case .medium: return "Orta"
        case .large: return "Büyük"
        }
    }

    var scale: CGFloat {
        switch self {
        case .compact: return 0.78
        case .medium: return 0.89
        case .large: return 1
        }
    }
}

/// Hesap makinesini her yerden açıp kapatan genel kısayol seçenekleri.
enum HotKeyChoice: String, CaseIterable {
    case off
    case controlOptionH
    case controlOptionSpace
    case controlOptionCommandH

    var title: String {
        switch self {
        case .off: return "Kapalı"
        case .controlOptionH: return "⌃⌥H"
        case .controlOptionSpace: return "⌃⌥Boşluk"
        case .controlOptionCommandH: return "⌃⌥⌘H"
        }
    }

    var combo: (keyCode: UInt32, modifiers: UInt32)? {
        switch self {
        case .off:
            return nil
        case .controlOptionH:
            return (UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey))
        case .controlOptionSpace:
            return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        case .controlOptionCommandH:
            return (UInt32(kVK_ANSI_H), UInt32(controlKey | optionKey | cmdKey))
        }
    }
}

/// Kullanıcı tercihleri; her değişiklik anında UserDefaults'a yazılır.
final class AppSettings: ObservableObject {
    static let taxPresets: [Decimal] = [1, 10, 20]
    static let decimalChoices: [Int] = [-1, 0, 2, 3, 4]

    private enum Keys {
        static let pinned = "pinned"
        static let showTape = "showTape"
        static let decimals = "decimals"
        static let taxRate = "taxRate"
        static let copyFormat = "copyFormat"
        static let autoCopy = "autoCopy"
        static let theme = "theme"
        static let showWords = "showWords"
        static let showInMenuBar = "showInMenuBar"
        static let hotKey = "hotKey"
        static let lcdDigits = "lcdDigits"
        static let size = "size"
        static let dimWhenInactive = "dimWhenInactive"
        static let stopajRate = "stopajRate"
        static let autoUpdate = "autoUpdate"
    }

    let defaults: UserDefaults

    /// Panel tüm pencerelerin üstünde sabit kalsın.
    @Published var pinned: Bool { didSet { defaults.set(pinned, forKey: Keys.pinned) } }
    /// Hesap fişi görünsün.
    @Published var showTape: Bool { didSet { defaults.set(showTape, forKey: Keys.showTape) } }
    /// Sonuçlardaki ondalık hane; -1 serbest (F).
    @Published var decimals: Int { didSet { defaults.set(decimals, forKey: Keys.decimals) } }
    /// KDV oranı (yüzde).
    @Published var taxRate: Decimal { didSet { defaults.set(TRNumber.canonical(taxRate), forKey: Keys.taxRate) } }
    @Published var copyFormat: CopyFormat { didSet { defaults.set(copyFormat.rawValue, forKey: Keys.copyFormat) } }
    /// "=" sonrasında sonucu kendiliğinden panoya kopyala.
    @Published var autoCopy: Bool { didSet { defaults.set(autoCopy, forKey: Keys.autoCopy) } }
    @Published var theme: ThemeChoice { didSet { defaults.set(theme.rawValue, forKey: Keys.theme) } }
    /// Ekranda tutarı yazıyla da göster.
    @Published var showWords: Bool { didSet { defaults.set(showWords, forKey: Keys.showWords) } }
    /// Ekrandaki sayıyı menü çubuğunda da göster.
    @Published var showInMenuBar: Bool { didSet { defaults.set(showInMenuBar, forKey: Keys.showInMenuBar) } }
    @Published var hotKey: HotKeyChoice { didSet { defaults.set(hotKey.rawValue, forKey: Keys.hotKey) } }
    /// 7 parçalı LCD rakamlar (kapalıysa sistem yazı tipi).
    @Published var lcdDigits: Bool { didSet { defaults.set(lcdDigits, forKey: Keys.lcdDigits) } }
    @Published var size: SizeChoice { didSet { defaults.set(size.rawValue, forKey: Keys.size) } }
    /// Sabitken ve başka bir uygulamada çalışılırken panel yarı saydamlaşsın.
    @Published var dimWhenInactive: Bool { didSet { defaults.set(dimWhenInactive, forKey: Keys.dimWhenInactive) } }
    /// VEK tuşlarındaki gelir vergisi stopajı (yüzde); 0 ise stopaj uygulanmaz.
    @Published var stopajRate: Decimal { didSet { defaults.set(TRNumber.canonical(stopajRate), forKey: Keys.stopajRate) } }
    /// Yeni sürümler kendiliğinden indirilip kurulsun.
    @Published var autoUpdate: Bool { didSet { defaults.set(autoUpdate, forKey: Keys.autoUpdate) } }

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        defaults.register(defaults: [
            Keys.pinned: false,
            Keys.showTape: true,
            Keys.decimals: -1,
            Keys.taxRate: "20",
            Keys.copyFormat: CopyFormat.formatted.rawValue,
            Keys.autoCopy: false,
            Keys.theme: ThemeChoice.system.rawValue,
            Keys.showWords: false,
            Keys.showInMenuBar: false,
            Keys.hotKey: HotKeyChoice.controlOptionH.rawValue,
            Keys.lcdDigits: true,
            Keys.size: SizeChoice.compact.rawValue,
            Keys.dimWhenInactive: true,
            Keys.stopajRate: "20",
            Keys.autoUpdate: true,
        ])

        pinned = defaults.bool(forKey: Keys.pinned)
        showTape = defaults.bool(forKey: Keys.showTape)
        let storedDecimals = defaults.integer(forKey: Keys.decimals)
        decimals = Self.decimalChoices.contains(storedDecimals) ? storedDecimals : -1
        let storedRate = defaults.string(forKey: Keys.taxRate).flatMap { TRNumber.decimal(from: $0) }
        taxRate = storedRate ?? 20
        copyFormat = defaults.string(forKey: Keys.copyFormat).flatMap(CopyFormat.init(rawValue:)) ?? .formatted
        autoCopy = defaults.bool(forKey: Keys.autoCopy)
        theme = defaults.string(forKey: Keys.theme).flatMap(ThemeChoice.init(rawValue:)) ?? .system
        showWords = defaults.bool(forKey: Keys.showWords)
        showInMenuBar = defaults.bool(forKey: Keys.showInMenuBar)
        hotKey = defaults.string(forKey: Keys.hotKey).flatMap(HotKeyChoice.init(rawValue:)) ?? .controlOptionH
        lcdDigits = defaults.bool(forKey: Keys.lcdDigits)
        size = defaults.string(forKey: Keys.size).flatMap(SizeChoice.init(rawValue:)) ?? .compact
        dimWhenInactive = defaults.bool(forKey: Keys.dimWhenInactive)
        stopajRate = defaults.string(forKey: Keys.stopajRate).flatMap { TRNumber.decimal(from: $0) } ?? 20
        autoUpdate = defaults.bool(forKey: Keys.autoUpdate)
    }

    var decimalsTitle: String {
        Self.title(forDecimals: decimals)
    }

    static func title(forDecimals value: Int) -> String {
        switch value {
        case -1: return "Serbest (F)"
        case 0: return "0  →  1.235"
        case 2: return "2  →  1.234,57"
        case 3: return "3  →  1.234,568"
        case 4: return "4  →  1.234,5679"
        default: return String(value)
        }
    }
}
