import XCTest
@testable import HesapCore

/// Tuş dizisini kısaca yazmak için: rakamlar, "," ondalık, "+-*/" işlemler, "=" eşittir,
/// "%" yüzde, "n" işaret, "<" sil, "C" temizle, "d" 00, "u" MU,
/// "P" M+, "N" M−, "R" MR, "X" MC, "k" KDV+, "K" KDV−, "v" VEK, "V" VEK (tevkifatlı).
private func keys(_ text: String) -> [CalcKey] {
    text.compactMap { character -> CalcKey? in
        switch character {
        case "0"..."9": return .digit(Int(String(character))!)
        case ",": return .decimal
        case "+": return .op(.add)
        case "-": return .op(.subtract)
        case "*": return .op(.multiply)
        case "/": return .op(.divide)
        case "=": return .equals
        case "%": return .percent
        case "n": return .toggleSign
        case "<": return .backspace
        case "C": return .clear
        case "d": return .doubleZero
        case "u": return .markUp
        case "P": return .memoryAdd
        case "N": return .memorySubtract
        case "R": return .memoryRecall
        case "X": return .memoryClear
        case "k": return .taxAdd
        case "K": return .taxRemove
        case "v": return .vekalet(tevkifat: false)
        case "V": return .vekalet(tevkifat: true)
        case " ": return nil
        default:
            XCTFail("Bilinmeyen tuş: \(character)")
            return nil
        }
    }
}

@discardableResult
private func feed(_ text: String, on engine: inout CalculatorEngine) -> [TapeLine] {
    var lines: [TapeLine] = []
    for key in keys(text) {
        lines.append(contentsOf: engine.press(key).lines)
    }
    return lines
}

private func display(_ text: String, mode: DecimalMode = .float, taxRate: Decimal = 20) -> String {
    var engine = CalculatorEngine()
    engine.decimalMode = mode
    engine.taxRate = taxRate
    feed(text, on: &engine)
    return engine.error != nil ? "HATA" : engine.displayText(minus: "-")
}

private func tape(_ lines: [TapeLine]) -> [String] {
    lines.map { line in
        if line.kind == .note { return "# " + line.label }
        var text = line.symbol
        if !line.label.isEmpty { text += "[" + line.label + "]" }
        let number = line.formattedValue(minus: "-")
        return text.isEmpty ? number : text + " " + number
    }
}

final class EngineTests: XCTestCase {
    // MARK: Giriş

    func testTypingAndGrouping() {
        XCTAssertEqual(display(""), "0")
        XCTAssertEqual(display("1234567"), "1.234.567")
        XCTAssertEqual(display("1234,50"), "1.234,50")
        XCTAssertEqual(display(","), "0,")
        XCTAssertEqual(display(",5"), "0,5")
        XCTAssertEqual(display("12,"), "12,")
        XCTAssertEqual(display("12,,5"), "12,5")
        XCTAssertEqual(display("0005"), "5")
        XCTAssertEqual(display("d"), "0")
        XCTAssertEqual(display("5d"), "500")
        XCTAssertEqual(display("12n"), "-12")
        XCTAssertEqual(display("12nn"), "12")
    }

    func testEntryLimitIsTwelveDigits() {
        XCTAssertEqual(display("1234567890123456"), "123.456.789.012")
        XCTAssertEqual(display("1234567890,123456"), "1.234.567.890,12")
        var engine = CalculatorEngine()
        feed("123456789012", on: &engine)
        XCTAssertTrue(engine.press(.digit(3)).rejected)
        XCTAssertTrue(engine.press(.decimal).rejected)
    }

    func testBackspace() {
        XCTAssertEqual(display("123<"), "12")
        XCTAssertEqual(display("12,5<"), "12,")
        XCTAssertEqual(display("12,5<<"), "12")
        XCTAssertEqual(display("1<"), "0")
        XCTAssertEqual(display("1<<5"), "5")
        XCTAssertEqual(display("5+3=<"), "8")
    }

    // MARK: Dört işlem

    func testBasicOperations() {
        XCTAssertEqual(display("2+3="), "5")
        XCTAssertEqual(display("10-4="), "6")
        XCTAssertEqual(display("4-10="), "-6")
        XCTAssertEqual(display("6*7="), "42")
        XCTAssertEqual(display("1/8="), "0,125")
        XCTAssertEqual(display("1250,5+350,25="), "1.600,75")
    }

    func testChainIsEvaluatedInOrder() {
        XCTAssertEqual(display("2+3*4="), "20")
        XCTAssertEqual(display("2+3*"), "5")
        XCTAssertEqual(display("100-20/4+5="), "25")
    }

    func testDecimalArithmeticIsExact() {
        XCTAssertEqual(display("0,1+0,2="), "0,3")
        XCTAssertEqual(display("1,1*1,1="), "1,21")
        XCTAssertEqual(display("10/3*3="), "10")
        XCTAssertEqual(display("1/3="), "0,33333333333")
        XCTAssertEqual(display("2/3="), "0,66666666667")
        XCTAssertEqual(display("100000/3="), "33.333,3333333")
    }

    func testOperatorCanBeChanged() {
        XCTAssertEqual(display("8+*2="), "16")
        XCTAssertEqual(display("8*-/2="), "4")
    }

    func testRepeatedEquals() {
        XCTAssertEqual(display("5+3=="), "11")
        XCTAssertEqual(display("5+3==="), "14")
        XCTAssertEqual(display("2*3=="), "18")
        XCTAssertEqual(display("5*="), "25")
        // Yeni sayı yazmak tekrarı sıfırlar.
        XCTAssertEqual(display("5+3=10="), "10")
    }

    func testContinueFromResult() {
        XCTAssertEqual(display("5+3=*2="), "16")
        XCTAssertEqual(display("5+3=7"), "7")
        XCTAssertEqual(display("5+3=7+1="), "8")
    }

    func testToggleSign() {
        XCTAssertEqual(display("5*3n="), "-15")
        XCTAssertEqual(display("5*n="), "-25")
        XCTAssertEqual(display("5+3=n"), "-8")
        XCTAssertEqual(display("5+3=n+10="), "2")
    }

    // MARK: Temizleme

    func testClearEntryThenAllClear() {
        XCTAssertEqual(display("5+3C"), "0")
        XCTAssertEqual(display("5+3C4="), "9")
        XCTAssertEqual(display("5+3CC4="), "4")
        XCTAssertEqual(display("5+3=C"), "0")
        var engine = CalculatorEngine()
        feed("5+3CC", on: &engine)
        XCTAssertTrue(engine.isPristine)
    }

    func testClearKeepsMemory() {
        var engine = CalculatorEngine()
        feed("7P CC", on: &engine)
        XCTAssertEqual(engine.memory, 7)
        XCTAssertTrue(engine.hasMemory)
    }

    // MARK: Yüzde

    func testPercent() {
        XCTAssertEqual(display("200+10%"), "220")
        XCTAssertEqual(display("200-10%"), "180")
        XCTAssertEqual(display("200*10%"), "20")
        XCTAssertEqual(display("30/60%"), "50")
        XCTAssertEqual(display("20%"), "0,2")
        XCTAssertEqual(display("1000+18%"), "1.180")
    }

    func testPercentAddOnAndDiscount() {
        // A × B % ardından + / −
        XCTAssertEqual(display("1000*20%+"), "1.200")
        XCTAssertEqual(display("1000*20%-"), "800")
        // Araya başka tuş girerse normal işlem sürer.
        XCTAssertEqual(display("1000*20%5+1="), "6")
        XCTAssertEqual(display("1000*20%*2="), "400")
    }

    // MARK: MU

    func testMarkUp() {
        XCTAssertEqual(display("480/25u"), "640")
        XCTAssertEqual(display("500*25u"), "625")
        XCTAssertEqual(display("180-150u"), "20")
        XCTAssertEqual(display("100+25u"), "500")
        XCTAssertEqual(display("480/100u"), "HATA")
    }

    // MARK: Bellek

    func testMemory() {
        XCTAssertEqual(display("5P 3P R"), "8")
        XCTAssertEqual(display("10P 4N R"), "6")
        XCTAssertEqual(display("2*3P R"), "6")
        XCTAssertEqual(display("2*3P 4*5P R"), "26")
        XCTAssertEqual(display("9P X R"), "0")
        XCTAssertEqual(display("5P 100-R="), "95")
        XCTAssertEqual(display("5P 7 R"), "5")
    }

    // MARK: KDV

    func testTax() {
        XCTAssertEqual(display("1000k"), "1.200")
        XCTAssertEqual(display("1200K"), "1.000")
        XCTAssertEqual(display("100K"), "83,33")
        XCTAssertEqual(display("99,99k"), "119,99")
        XCTAssertEqual(display("1000k", taxRate: 10), "1.100")
        XCTAssertEqual(display("1000k", taxRate: 1), "1.010")
        XCTAssertEqual(display("100+50k"), "180")
        XCTAssertEqual(display("1000k", mode: .fixed(2)), "1.200,00")
    }

    func testTaxTape() {
        var engine = CalculatorEngine()
        XCTAssertEqual(tape(feed("100K", on: &engine)), ["100", "−[KDV %20] 16,67", "= 83,33"])
        engine = CalculatorEngine()
        engine.decimalMode = .fixed(2)
        XCTAssertEqual(tape(feed("1000k", on: &engine)), ["1.000,00", "+[KDV %20] 200,00", "= 1.200,00"])
    }

    // MARK: Vekâlet (VEK)

    func testVekaletNet() {
        // KDV dâhil 12.000: brüt 10.000, KDV 2.000, stopaj 2.000
        XCTAssertEqual(display("12000v"), "10.000")
        // Tevkifatlı: KDV'nin 5/10'u (1.000) daha düşülür.
        XCTAssertEqual(display("12000V"), "9.000")
        XCTAssertEqual(display("6000v"), "5.000")
        XCTAssertEqual(display("6000V"), "4.500")
        // Net tam hesaplanıp sonda yuvarlanır (kaynak depodaki formülle aynı sonuç).
        XCTAssertEqual(display("1000v"), "833,33")
        XCTAssertEqual(display("1000V"), "750")
        XCTAssertEqual(display("45000*1,2=V"), "40.500")
        XCTAssertEqual(display("12000v", mode: .fixed(2)), "10.000,00")
        // %10 KDV (çocuk mahkemeleri): brüt 10.000, KDV 1.000, stopaj 2.000
        XCTAssertEqual(display("11000v", taxRate: 10), "9.000")
        XCTAssertEqual(display("11000V", taxRate: 10), "8.500")
    }

    func testVekaletWithoutStopaj() {
        var engine = CalculatorEngine()
        engine.stopajRate = 0
        feed("12000v", on: &engine)
        XCTAssertEqual(engine.displayText(), "12.000")
        feed("C 12000V", on: &engine)
        XCTAssertEqual(engine.displayText(), "11.000")
    }

    func testVekaletTape() {
        var engine = CalculatorEngine()
        XCTAssertEqual(
            tape(feed("12000V", on: &engine)),
            ["12.000", "[Brüt] 10.000", "[KDV %20] 2.000", "−[Stopaj %20] 2.000", "−[Tevkifat 5/10] 1.000", "= 9.000"]
        )
        XCTAssertEqual(engine.expression, "12.000 − Stopaj − Tevkifat =")
        XCTAssertEqual(
            tape(feed("1000v", on: &engine)),
            ["1.000", "[Brüt] 833,33", "[KDV %20] 166,67", "−[Stopaj %20] 166,67", "= 833,33"]
        )
        engine.decimalMode = .fixed(2)
        XCTAssertEqual(
            tape(feed("C 12000V", on: &engine)),
            ["12.000,00", "[Brüt] 10.000,00", "[KDV %20] 2.000,00", "−[Stopaj %20] 2.000,00", "−[Tevkifat 5/10] 1.000,00", "= 9.000,00"]
        )
        engine.decimalMode = .float
        // Fişteki kalemler her zaman toplamı tutar: 1.000 − 166,67 − 83,33 = 750
        XCTAssertEqual(
            tape(feed("1000V", on: &engine)),
            ["1.000", "[Brüt] 833,33", "[KDV %20] 166,67", "−[Stopaj %20] 166,67", "−[Tevkifat 5/10] 83,33", "= 750"]
        )
    }

    // MARK: Ondalık kipi

    func testFixedDecimals() {
        XCTAssertEqual(display("10/3=", mode: .fixed(2)), "3,33")
        XCTAssertEqual(display("2/3=", mode: .fixed(2)), "0,67")
        XCTAssertEqual(display("5+3=", mode: .fixed(2)), "8,00")
        XCTAssertEqual(display("10/3=", mode: .fixed(0)), "3")
        XCTAssertEqual(display("1/8=", mode: .fixed(4)), "0,1250")
        XCTAssertEqual(display("2,5*1=", mode: .fixed(0)), "3")
        XCTAssertEqual(display("0-2,5*1=", mode: .fixed(0)), "-3")
        // Ara sonuç yuvarlanmaz, yalnızca son sonuç yuvarlanır.
        XCTAssertEqual(display("10/3*3=", mode: .fixed(2)), "10,00")
        // Yazarken giriş olduğu gibi görünür.
        XCTAssertEqual(display("12,5", mode: .fixed(2)), "12,5")
    }

    // MARK: Hata

    func testDivideByZeroLocksUntilClear() {
        var engine = CalculatorEngine()
        feed("5/0=", on: &engine)
        XCTAssertEqual(engine.error, .divideByZero)
        XCTAssertTrue(engine.press(.digit(3)).rejected)
        XCTAssertNotNil(engine.error)
        engine.press(.clear)
        XCTAssertNil(engine.error)
        XCTAssertEqual(engine.displayText(), "0")
        feed("2+2=", on: &engine)
        XCTAssertEqual(engine.displayText(), "4")
    }

    func testOverflow() {
        XCTAssertEqual(display("999999999999*999999999999="), "HATA")
        XCTAssertEqual(display("999999999999*1000="), "999.999.999.999.000")
        XCTAssertEqual(display("150000000*12500="), "1.875.000.000.000")
    }

    // MARK: Fiş ve işlem özeti

    func testTapeLines() {
        var engine = CalculatorEngine()
        XCTAssertEqual(tape(feed("12+3*4=", on: &engine)), ["12", "+ 3", "× 4", "= 60"])
        XCTAssertEqual(tape(feed("+5=", on: &engine)), ["60", "+ 5", "= 65"])
        XCTAssertEqual(tape(feed("=", on: &engine)), ["65", "+ 5", "= 70"])
        XCTAssertEqual(tape(feed("200+10%", on: &engine)), ["200", "+ 10%", "= 220"])
        XCTAssertEqual(tape(feed("P", on: &engine)), ["M+ 220"])
        XCTAssertEqual(tape(feed("7+2C C", on: &engine)), ["7", "# iptal"])
        XCTAssertEqual(tape(feed("5/0=", on: &engine)), ["5", "÷ 0", "# Hata: Sıfıra bölünemez"])
    }

    func testTapeUsesFixedDecimalsForAmounts() {
        var engine = CalculatorEngine()
        engine.decimalMode = .fixed(2)
        XCTAssertEqual(tape(feed("12500+3750,5*2=", on: &engine)), ["12.500,00", "+ 3.750,50", "× 2", "= 32.501,00"])
        XCTAssertEqual(tape(feed("250000*18%", on: &engine)), ["250.000,00", "× 18%", "= 45.000,00"])
        // Seçili haneden daha hassas girilen sayı kırpılmaz.
        XCTAssertEqual(tape(feed("1,005-0,5=", on: &engine)), ["1,005", "− 0,50", "= 0,51"])
        XCTAssertEqual(engine.expression, "1,005 − 0,5 =")
    }

    func testTapeBlockMarkers() {
        var engine = CalculatorEngine()
        let lines = feed("1+2=", on: &engine)
        XCTAssertEqual(lines.map(\.startsBlock), [true, false, false])
        XCTAssertEqual(lines.map(\.kind), [.operand, .operand, .result])
    }

    func testExpression() {
        var engine = CalculatorEngine()
        XCTAssertEqual(engine.expression, "")
        feed("1250+350,5", on: &engine)
        XCTAssertEqual(engine.expression, "1.250 +")
        feed("*", on: &engine)
        XCTAssertEqual(engine.expression, "1.250 + 350,5 ×")
        feed("2=", on: &engine)
        XCTAssertEqual(engine.expression, "1.250 + 350,5 × 2 =")
        feed("7", on: &engine)
        XCTAssertEqual(engine.expression, "")

        feed("C 1000k", on: &engine)
        XCTAssertEqual(engine.expression, "1.000 + KDV %20 =")
        feed("K", on: &engine)
        XCTAssertEqual(engine.expression, "1.200 − KDV %20 =")
        feed("480/25u", on: &engine)
        XCTAssertEqual(engine.expression, "480 ÷ 25 MU =")
        feed("200+10%", on: &engine)
        XCTAssertEqual(engine.expression, "200 + 10% =")
    }

    // MARK: Yapıştırma ve kopyalama

    func testSetOperand() {
        var engine = CalculatorEngine()
        feed("100+", on: &engine)
        XCTAssertTrue(engine.setOperand(Decimal(string: "25.5")!))
        feed("=", on: &engine)
        XCTAssertEqual(engine.displayText(), "125,5")
        XCTAssertFalse(engine.setOperand(Decimal(string: "10000000000000000")!))
    }

    func testCopyValueMatchesDisplay() {
        var engine = CalculatorEngine()
        feed("2/3=", on: &engine)
        XCTAssertEqual(TRNumber.formatFloat(engine.copyValue), "0,66666666667")
        XCTAssertEqual(engine.displayText(grouping: false, minus: "-"), "0,66666666667")
        engine = CalculatorEngine()
        feed("1234,50", on: &engine)
        XCTAssertEqual(engine.displayText(grouping: false, minus: "-"), "1234,50")
        XCTAssertEqual(engine.copyValue, Decimal(string: "1234.5")!)
    }
}
