import XCTest
@testable import HesapCore

private func dec(_ text: String) -> Decimal {
    Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))!
}

final class TRNumberTests: XCTestCase {
    func testFormat() {
        XCTAssertEqual(TRNumber.format(dec("0")), "0")
        XCTAssertEqual(TRNumber.format(dec("1234567.89")), "1.234.567,89")
        XCTAssertEqual(TRNumber.format(dec("-1234.5")), "-1.234,5")
        XCTAssertEqual(TRNumber.format(dec("-1234.5"), minus: "−"), "−1.234,5")
        XCTAssertEqual(TRNumber.format(dec("999")), "999")
        XCTAssertEqual(TRNumber.format(dec("1000")), "1.000")
        XCTAssertEqual(TRNumber.format(dec("1234.5"), minFraction: 2, maxFraction: 2), "1.234,50")
        XCTAssertEqual(TRNumber.format(dec("1234.565"), minFraction: 2, maxFraction: 2), "1.234,57")
        XCTAssertEqual(TRNumber.format(dec("1234.564"), minFraction: 2, maxFraction: 2), "1.234,56")
        XCTAssertEqual(TRNumber.format(dec("-0.004"), minFraction: 2, maxFraction: 2), "0,00")
        XCTAssertEqual(TRNumber.format(dec("1234567.89"), grouping: false), "1234567,89")
        XCTAssertEqual(TRNumber.format(dec("0.5")), "0,5")
        XCTAssertEqual(TRNumber.format(dec("1.50")), "1,5")
    }

    func testFormatFloat() {
        XCTAssertEqual(TRNumber.formatFloat(dec("0.333333333333333333")), "0,33333333333")
        XCTAssertEqual(TRNumber.formatFloat(dec("123456789012.345")), "123.456.789.012,35")
        XCTAssertEqual(TRNumber.formatFloat(dec("9.99999999999999999999")), "10")
        XCTAssertEqual(TRNumber.formatFloat(dec("-0.00000000000000001")), "0")
    }

    func testCanonicalRoundTrip() {
        for text in ["0", "1234.56", "-0.001", "999999999999999", "0.33333333333333333333"] {
            XCTAssertEqual(TRNumber.canonical(dec(text)), text)
            XCTAssertEqual(TRNumber.decimal(from: TRNumber.canonical(dec(text))), dec(text))
        }
    }

    func testFormatEntry() {
        XCTAssertEqual(TRNumber.formatEntry("", negative: false), "0")
        XCTAssertEqual(TRNumber.formatEntry("1234", negative: false), "1.234")
        XCTAssertEqual(TRNumber.formatEntry("1234.", negative: false), "1.234,")
        XCTAssertEqual(TRNumber.formatEntry("1234.500", negative: true), "-1.234,500")
        XCTAssertEqual(TRNumber.formatEntry("0.05", negative: false), "0,05")
    }

    func testParseTurkishFormats() {
        XCTAssertEqual(TRNumber.parse("1.234,56"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("1234,56"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("₺1.234,56"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("1.234,56 TL"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("1.234,56 tl"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("  1.234.567  "), dec("1234567"))
        XCTAssertEqual(TRNumber.parse("1.234"), dec("1234"))
        XCTAssertEqual(TRNumber.parse("-1.234,5"), dec("-1234.5"))
        XCTAssertEqual(TRNumber.parse("−1.234,5"), dec("-1234.5"))
        XCTAssertEqual(TRNumber.parse("1.234,56-"), dec("-1234.56"))
        XCTAssertEqual(TRNumber.parse("(1.234,56)"), dec("-1234.56"))
        XCTAssertEqual(TRNumber.parse("0,5"), dec("0.5"))
        XCTAssertEqual(TRNumber.parse(",5"), dec("0.5"))
        XCTAssertEqual(TRNumber.parse("%20"), dec("20"))
        XCTAssertEqual(TRNumber.parse("1 234 567,89"), dec("1234567.89"))
    }

    func testParseForeignFormats() {
        XCTAssertEqual(TRNumber.parse("1,234.56"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("1,234,567"), dec("1234567"))
        XCTAssertEqual(TRNumber.parse("1234.56"), dec("1234.56"))
        XCTAssertEqual(TRNumber.parse("12.5"), dec("12.5"))
        XCTAssertEqual(TRNumber.parse("0.125"), dec("0.125"))
        XCTAssertEqual(TRNumber.parse("1234.567"), dec("1234.567"))
        XCTAssertEqual(TRNumber.parse("$1,234.56"), dec("1234.56"))
    }

    func testParseRejectsGarbage() {
        XCTAssertNil(TRNumber.parse(""))
        XCTAssertNil(TRNumber.parse("merhaba"))
        XCTAssertNil(TRNumber.parse("12a4"))
        XCTAssertNil(TRNumber.parse(","))
        XCTAssertNil(TRNumber.parse("1,2,3.4.5"))
        XCTAssertNil(TRNumber.parse("12345678901234567890"))
    }
}

final class TRWordsTests: XCTestCase {
    func testIntegers() {
        func words(_ digits: String) -> String { TRWords.integerWords(digits).joined(separator: " ") }
        XCTAssertEqual(words("0"), "sıfır")
        XCTAssertEqual(words("1"), "bir")
        XCTAssertEqual(words("10"), "on")
        XCTAssertEqual(words("11"), "on bir")
        XCTAssertEqual(words("100"), "yüz")
        XCTAssertEqual(words("101"), "yüz bir")
        XCTAssertEqual(words("200"), "iki yüz")
        XCTAssertEqual(words("1000"), "bin")
        XCTAssertEqual(words("1001"), "bin bir")
        XCTAssertEqual(words("2000"), "iki bin")
        XCTAssertEqual(words("21000"), "yirmi bir bin")
        XCTAssertEqual(words("100000"), "yüz bin")
        XCTAssertEqual(words("1000000"), "bir milyon")
        XCTAssertEqual(words("1001000"), "bir milyon bin")
        XCTAssertEqual(words("1234567"), "bir milyon iki yüz otuz dört bin beş yüz altmış yedi")
        XCTAssertEqual(words("1000000000"), "bir milyar")
        XCTAssertEqual(words("999999999999"),
                       "dokuz yüz doksan dokuz milyar dokuz yüz doksan dokuz milyon dokuz yüz doksan dokuz bin dokuz yüz doksan dokuz")
        XCTAssertEqual(words("1000000000000"), "bir trilyon")
    }

    func testLira() {
        XCTAssertEqual(TRWords.lira(dec("1234.56")), "bin iki yüz otuz dört Türk lirası elli altı kuruş")
        XCTAssertEqual(TRWords.lira(dec("1234.56"), joined: true), "binikiyüzotuzdört Türk lirası ellialtı kuruş")
        XCTAssertEqual(TRWords.lira(dec("1000")), "bin Türk lirası")
        XCTAssertEqual(TRWords.lira(dec("0")), "sıfır Türk lirası")
        XCTAssertEqual(TRWords.lira(dec("0.5")), "elli kuruş")
        XCTAssertEqual(TRWords.lira(dec("0.05")), "beş kuruş")
        XCTAssertEqual(TRWords.lira(dec("1.01")), "bir Türk lirası bir kuruş")
        XCTAssertEqual(TRWords.lira(dec("-250")), "eksi iki yüz elli Türk lirası")
        XCTAssertEqual(TRWords.lira(dec("19.999")), "yirmi Türk lirası")
        XCTAssertEqual(TRWords.lira(dec("150000000")), "yüz elli milyon Türk lirası")
    }

    func testLiraWithFigures() {
        XCTAssertEqual(TRWords.liraWithFigures(dec("1234.56")),
                       "1.234,56 TL (binikiyüzotuzdört Türk lirası ellialtı kuruş)")
        XCTAssertEqual(TRWords.liraWithFigures(dec("50000")), "50.000,00 TL (ellibin Türk lirası)")
    }
}

final class TapeTextTests: XCTestCase {
    func testPlainText() {
        let lines = [
            TapeLine(kind: .operand, value: dec("1250"), startsBlock: true),
            TapeLine(kind: .operand, symbol: "+", value: dec("350.5")),
            TapeLine(kind: .result, symbol: "=", value: dec("1600.5")),
            TapeLine(kind: .operand, value: dec("1000"), startsBlock: true),
            TapeLine(kind: .operand, symbol: "+", value: dec("200"), label: "KDV %20"),
            TapeLine(kind: .result, symbol: "=", value: dec("1200")),
        ]
        let expected = [
            "             1.250",
            "+            350,5",
            "------------------",
            "=          1.600,5",
            "",
            "             1.000",
            "+ KDV %20      200",
            "------------------",
            "=            1.200",
        ].joined(separator: "\n")
        XCTAssertEqual(TapeText.plain(lines), expected)
        XCTAssertEqual(TapeText.plain([]), "")
    }

    func testLineCodableRoundTrip() throws {
        let line = TapeLine(kind: .operand, symbol: "−", value: dec("-12.5"), suffix: "%", label: "MU", decimals: 2)
        let data = try JSONEncoder().encode([line])
        let decoded = try JSONDecoder().decode([TapeLine].self, from: data)
        XCTAssertEqual(decoded, [line])
        XCTAssertEqual(decoded[0].value, dec("-12.5"))
        XCTAssertEqual(decoded[0].formattedValue(), "−12,50%")
    }
}

final class AppVersionTests: XCTestCase {
    func testComponents() {
        XCTAssertEqual(AppVersion.components("v1.1.42"), [1, 1, 42])
        XCTAssertEqual(AppVersion.components("1.0.0"), [1, 0, 0])
        XCTAssertEqual(AppVersion.components(" V2.3-beta \n"), [2, 3])
        XCTAssertEqual(AppVersion.components(""), [])
    }

    func testIsNewer() {
        XCTAssertTrue(AppVersion.isNewer("v1.1.10", than: "1.1.9"))
        XCTAssertTrue(AppVersion.isNewer("v1.1.1", than: "1.0.0"))
        XCTAssertTrue(AppVersion.isNewer("2.0", than: "1.99.99"))
        XCTAssertTrue(AppVersion.isNewer("1.1.1", than: "1.1"))
        XCTAssertFalse(AppVersion.isNewer("v1.1.9", than: "1.1.9"))
        XCTAssertFalse(AppVersion.isNewer("v1.1", than: "1.1.0"))
        XCTAssertFalse(AppVersion.isNewer("v1.0.5", than: "1.1.0"))
        XCTAssertFalse(AppVersion.isNewer("", than: "1.0.0"))
        XCTAssertFalse(AppVersion.isNewer("latest", than: "1.0.0"))
    }
}
