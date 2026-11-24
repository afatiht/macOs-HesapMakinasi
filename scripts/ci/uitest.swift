// CI duman testi: çalışan uygulamayı gerçek klavye ve fare olaylarıyla kullanır,
// her adımda ekran görüntüsü alır ve beklenen sonucu panodan doğrular.
//
// Kullanım: swift scripts/ci/uitest.swift <çıktı klasörü>
// Uygulamanın önceden başlatılmış olması gerekir. Erişilebilirlik izni olan bir
// ortamda (GitHub Actions macOS koşucuları) çalışmak üzere yazılmıştır.
import AppKit
import CoreGraphics

let outputDirectory = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "build/ui-test"
let bundleIdentifier = "com.afatiht.hesapmakinasi"

// Uygulamadaki ölçüler (Theme.swift › Metrics ile aynı). "Boyut" ayarına göre ölçeklenir;
// ölçek, panel penceresinin yüksekliğinden bulunur: (484 + 2×24) × ölçek.
var ui: CGFloat = 1
var margin: CGFloat { 24 * ui }
var calcWidth: CGFloat { 316 * ui }
var calcHeight: CGFloat { 484 * ui }
var tapeSpace: CGFloat { 218 * ui }

var failures = 0

let debugLogPath = "/tmp/hesap-debug.log"

/// Uygulamanın geliştirici günlüğüne, olayların arasına işaret satırı ekler.
func marker(_ text: String) {
    let stamp = String(format: "%07.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
    guard let data = "\(stamp) TEST \(text)\n".data(using: .utf8) else { return }
    if let handle = FileHandle(forWritingAtPath: debugLogPath) {
        handle.seekToEndOfFile()
        handle.write(data)
        handle.closeFile()
    } else {
        FileManager.default.createFile(atPath: debugLogPath, contents: data)
    }
}

func log(_ message: String) {
    print("UITEST: " + message)
    fflush(stdout)
    marker(message)
}

func pause(_ seconds: Double) {
    RunLoop.current.run(until: Date().addingTimeInterval(seconds))
}

func check(_ name: String, _ condition: Bool, _ detail: String = "") {
    if condition {
        log("GEÇTİ  \(name) \(detail)")
    } else {
        failures += 1
        log("KALDI  \(name) \(detail)")
    }
}

func shot(_ name: String) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
    process.arguments = ["-x", "\(outputDirectory)/\(name).png"]
    try? process.run()
    process.waitUntilExit()
}

// MARK: Pencereler

struct AppWindow {
    let layer: Int
    let bounds: CGRect
}

func appWindows() -> [AppWindow] {
    guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier).first else {
        return []
    }
    let pid = Int(app.processIdentifier)
    guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] else {
        return []
    }
    return list.compactMap { info -> AppWindow? in
        guard (info[kCGWindowOwnerPID as String] as? Int) == pid else { return nil }
        guard let dictionary = info[kCGWindowBounds as String] as? NSDictionary,
              let bounds = CGRect(dictionaryRepresentation: dictionary as CFDictionary) else { return nil }
        return AppWindow(layer: info[kCGWindowLayer as String] as? Int ?? 0, bounds: bounds)
    }
}

/// Hesap makinesi paneli (kayan pencere düzeyi).
func panel() -> AppWindow? {
    appWindows().first { $0.layer == 3 }
}

/// Menü çubuğu simgesi.
func statusItem() -> AppWindow? {
    appWindows().first { $0.layer == 25 }
}

func describe(_ window: AppWindow?) -> String {
    guard let window else { return "yok" }
    let b = window.bounds
    return "x=\(Int(b.minX)) y=\(Int(b.minY)) g=\(Int(b.width)) y=\(Int(b.height))"
}

/// Gövdenin sol üst köşesi. Fiş solda olduğundan gövde pencerenin sağ kenarına yaslıdır.
func calcOrigin(_ window: AppWindow) -> CGPoint {
    CGPoint(x: window.bounds.maxX - margin - calcWidth, y: window.bounds.minY + margin)
}

func isClose(_ a: CGPoint?, _ b: CGPoint?) -> Bool {
    guard let a, let b else { return false }
    return abs(a.x - b.x) < 1 && abs(a.y - b.y) < 1
}

// MARK: Olaylar

// Not: Olayların "flags" alanı her seferinde açıkça verilir; aksi hâlde önceki ⌘ kısayolunun
// değiştirici tuşu sonraki olaylara da bulaşır.
func mouse(_ type: CGEventType, _ point: CGPoint, _ button: CGMouseButton = .left) {
    let event = CGEvent(mouseEventSource: nil, mouseType: type, mouseCursorPosition: point, mouseButton: button)
    event?.flags = []
    event?.post(tap: .cghidEventTap)
}

func click(_ point: CGPoint) {
    mouse(.mouseMoved, point)
    pause(0.15)
    mouse(.leftMouseDown, point)
    pause(0.06)
    mouse(.leftMouseUp, point)
    pause(0.35)
}

func rightClick(_ point: CGPoint) {
    mouse(.mouseMoved, point)
    pause(0.15)
    mouse(.rightMouseDown, point, .right)
    pause(0.06)
    mouse(.rightMouseUp, point, .right)
    pause(0.35)
}

/// Karakterleri klavye düzeninden bağımsız olarak yazar.
func typeText(_ text: String) {
    for character in text {
        let units = Array(String(character).utf16)
        for keyDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: keyDown)
            event?.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            event?.flags = []
            event?.post(tap: .cghidEventTap)
            pause(0.03)
        }
        pause(0.07)
    }
    pause(0.3)
}

func key(_ code: CGKeyCode, flags: CGEventFlags = []) {
    for keyDown in [true, false] {
        let event = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: keyDown)
        event?.flags = flags
        event?.post(tap: .cghidEventTap)
        pause(0.04)
    }
    pause(0.35)
}

func pasteboard() -> String {
    NSPasteboard.general.string(forType: .string) ?? ""
}

/// Ekrana tıklayıp (kopyalama) panodaki değeri okur.
func copyDisplay() -> String {
    NSPasteboard.general.clearContents()
    guard let window = panel() else { return "<panel yok>" }
    let origin = calcOrigin(window)
    click(CGPoint(x: origin.x + 158 * ui, y: origin.y + 92 * ui))
    pause(0.3)
    return pasteboard()
}

/// Gövde içindeki bir noktaya (gövdenin sol üst köşesine göre) tıklar.
func clickKey(_ x: CGFloat, _ y: CGFloat) {
    guard let window = panel() else { return }
    let origin = calcOrigin(window)
    click(CGPoint(x: origin.x + x * ui, y: origin.y + y * ui))
}

// Tuş merkezleri (gövdenin sol üst köşesine göre).
let column: [CGFloat] = [41.2, 99.6, 158, 216.4, 274.8]
let row: [CGFloat] = [183, 229, 283, 337, 391, 445]

// MARK: Senaryo

try? FileManager.default.createDirectory(atPath: outputDirectory, withIntermediateDirectories: true)
log("Erişilebilirlik izni: \(AXIsProcessTrusted())")
if let screen = NSScreen.main {
    log("Ekran: \(Int(screen.frame.width))×\(Int(screen.frame.height))")
}

// 1. İlk açılışta panel kendiliğinden görünmeli.
var first: AppWindow?
for _ in 0..<40 {
    first = panel()
    if first != nil { break }
    pause(0.25)
}
pause(0.8)
if let window = panel() {
    ui = window.bounds.height / 532
}
log("Panel: \(describe(panel()))  ·  Menü çubuğu simgesi: \(describe(statusItem()))  ·  ölçek: \(String(format: "%.2f", ui))")
check("varsayılan boyut kompakt", abs(ui - 0.78) < 0.01, String(format: "ölçek=%.3f", ui))
check("ilk açılışta panel görünür", panel() != nil)
check("menü çubuğu simgesi var", statusItem() != nil)
shot("01-ilk-acilis")

// 2. Klavye girişi (panel odağı kendisi almış olmalı).
typeText("12+30=")
check("klavye ile 12 + 30 = 42", copyDisplay() == "42", "pano=\(pasteboard())")
shot("02-klavye")

// 3. Fare ile tuşlar: 7 + 7 =
key(53) // Esc: temizle
clickKey(column[1], row[2]) // 7
clickKey(column[4], 418) // +
clickKey(column[1], row[2]) // 7
clickKey(column[3], row[5]) // =
check("fare ile 7 + 7 = 14", copyDisplay() == "14", "pano=\(pasteboard())")

// 4. Türkçe biçim ve KDV: 1.250,5 + 349,5 = 1.600 ; KDV+ → 1.920
typeText("1250,5+349,5=")
check("ondalık virgül ve binlik nokta", copyDisplay() == "1.600", "pano=\(pasteboard())")
clickKey(column[2], row[0]) // KDV+
check("KDV+ %20", copyDisplay() == "1.920", "pano=\(pasteboard())")

// Vekâlet neti: KDV dâhil 12.000 → VEK 10.000 (stopaj), VEK tev 9.000 (stopaj + 5/10 KDV tevkifatı)
key(53)
typeText("12000")
clickKey(column[1], row[1]) // VEK
check("VEK: 12.000 → 10.000", copyDisplay() == "10.000", "pano=\(pasteboard())")
key(53)
typeText("12000")
clickKey(column[0], row[1]) // VEK tev
check("VEK tev: 12.000 → 9.000", copyDisplay() == "9.000", "pano=\(pasteboard())")
key(53)
typeText("54000V")
check("klavye ⇧V: 54.000 → 40.500", copyDisplay() == "40.500", "pano=\(pasteboard())")
shot("03-vek-ve-fis")

// Bellek: MC/MR tuşları kalktı; M+ ile eklenir, R ile çağrılır, ⇧R ile silinir.
key(53)
typeText("7")
clickKey(column[3], row[1]) // M+
key(53)
typeText("r")
check("bellek: M+ sonra R ile çağır", copyDisplay() == "7", "pano=\(pasteboard())")
typeText("R")
key(53)
typeText("r")
check("bellek: ⇧R ile sil", copyDisplay() == "0", "pano=\(pasteboard())")

// 5. Yapıştırma ve kopyalama biçimleri.
NSPasteboard.general.clearContents()
NSPasteboard.general.setString("₺2.500,75", forType: .string)
key(9, flags: .maskCommand) // ⌘V
typeText("*2=")
check("yapıştır ₺2.500,75 × 2", copyDisplay() == "5.001,5", "pano=\(pasteboard())")
key(8, flags: [.maskCommand, .maskShift]) // ⇧⌘C
check("⇧⌘C sade kopyalar", pasteboard() == "5001,5", "pano=\(pasteboard())")
key(8, flags: [.maskCommand, .maskAlternate]) // ⌥⌘C
check("⌥⌘C TL ile kopyalar", pasteboard() == "5.001,50 TL", "pano=\(pasteboard())")

// 6. Fişi kapat / aç: pencere daralıp genişlemeli, gövde yerinde kalmalı.
let withTape = panel()
let originBefore = withTape.map(calcOrigin)
key(17, flags: .maskCommand) // ⌘T
pause(1.2)
let withoutTape = panel()
log("Fiş kapalıyken panel: \(describe(withoutTape))")
check("fiş kapanınca pencere daralır", (withoutTape?.bounds.width ?? 0) < (withTape?.bounds.width ?? 0) - 100)
check("gövde yerinde kalır", isClose(withoutTape.map(calcOrigin), originBefore))
shot("04-fis-kapali")
key(17, flags: .maskCommand)
pause(0.8)
check("fiş açılınca pencere genişler", (panel()?.bounds.width ?? 0) == (withTape?.bounds.width ?? -1))

// 7. Esc: önce hesabı temizler, temizken paneli kapatır.
key(53)
key(53)
pause(0.5)
check("temizken Esc paneli kapatır", panel() == nil, describe(panel()))

// 8. Genel kısayol (⌃⌥H) açar ve kapatır.
key(4, flags: [.maskControl, .maskAlternate])
pause(0.7)
check("genel kısayol paneli açar", panel() != nil)
typeText("9*9=")
check("kısayolla açılınca klavye çalışır", copyDisplay() == "81", "pano=\(pasteboard())")
key(4, flags: [.maskControl, .maskAlternate])
pause(0.6)
check("genel kısayol paneli kapatır", panel() == nil)

// 9. Simgeye tıklayınca açılır; dışarı tıklayınca kapanır; tekrar tıklayınca yine açılır.
let outside = CGPoint(x: 160, y: 520)
if let item = statusItem() {
    let center = CGPoint(x: item.bounds.midX, y: item.bounds.midY)
    click(center)
    pause(0.6)
    check("simgeye tıklayınca açılır", panel() != nil)
    typeText("5*5=")
    check("simgeden açılınca klavye çalışır", copyDisplay() == "25", "pano=\(pasteboard())")
    click(center)
    pause(0.6)
    check("simgeye tekrar tıklayınca kapanır", panel() == nil)
    click(center)
    pause(0.6)
    click(outside)
    pause(0.6)
    check("dışarı tıklayınca kapanır", panel() == nil, describe(panel()))
    shot("05-kapali")
    click(center)
    pause(0.6)
    check("kapandıktan sonra simgeyle yeniden açılır", panel() != nil)

    // 10. Sabitleme: dışarı tıklansa da açık kalır.
    key(35, flags: .maskCommand) // ⌘P
    pause(0.3)
    let panelBeforeDesktopClicks = panel()?.bounds
    click(outside)
    pause(0.6)
    check("sabitken dışarı tıklayınca açık kalır", panel() != nil)

    // Odak başka uygulamadayken ilk tıklama doğrudan tuşa ulaşmalı.
    clickKey(column[0], row[4]) // C/AC
    clickKey(column[1], row[4]) // 1
    clickKey(column[2], row[4]) // 2
    check("sabitken ilk tıklama tuşa ulaşır", copyDisplay() == "12", "pano=\(pasteboard())")
    shot("06-sabit")

    // A: Sabitken, odak başka uygulamadayken bir tuşa tıklayıp klavyeyle devam etmek.
    marker("--- A: tıkla ve klavyeyle devam et")
    clickKey(column[0], row[4]) // C/AC → 0
    click(outside)
    pause(0.8)
    // Masaüstüne art arda tıklamak macOS'in "masaüstünü göster" kipini açıp kapatır;
    // sabitlenmiş panel her iki durumda da yerinde kalmalı.
    check("masaüstüne yeniden tıklanınca sabit panel yerinde kalır", panel()?.bounds == panelBeforeDesktopClicks, describe(panel()))
    shot("06b-masaustu-tiklamasi")
    clickKey(column[1], row[4]) // 1 (odak dışarıdayken ilk tıklama)
    typeText("2")
    check("sabitken tıklayıp klavyeyle devam", copyDisplay() == "12", "pano=\(pasteboard())")

    // B: Gövdenin hemen dışındaki saydam kenar payına tıklamak hiçbir şeyi bozmamalı.
    marker("--- B: kenar payına tıklama")
    clickKey(column[0], row[4]) // C/AC → 0
    click(outside)
    if let window = panel() {
        let origin = calcOrigin(window)
        click(CGPoint(x: origin.x + calcWidth + 12 * ui, y: origin.y + 300 * ui))
        typeText("7")
        let shown = copyDisplay()
        log("BİLGİ  saydam kenar payı tıklamayı " + (shown == "0" ? "arkaya geçiriyor" : "yakalıyor (ekran=\(shown))"))
    }
    marker("--- C: kenar payından sonra tuşlar")
    clickKey(column[0], row[4]) // C/AC
    clickKey(column[1], row[4]) // 1
    clickKey(column[2], row[4]) // 2
    check("kenar payına tıklamadan sonra tuşlar çalışır", copyDisplay() == "12", "pano=\(pasteboard())")
    marker("--- D: kısayol")

    // Sabitken kısayol önce odağı verir, klavye yeniden hesap makinesine gider.
    click(outside)
    key(4, flags: [.maskControl, .maskAlternate])
    pause(0.5)
    check("sabitken kısayol paneli açık bırakır", panel() != nil)
    typeText("+8=")
    check("sabitken kısayol odağı verir", copyDisplay() == "20", "pano=\(pasteboard())")
    key(35, flags: .maskCommand) // sabitlemeyi kaldır
    pause(0.3)

    // 11. Sağ tık menüsü.
    rightClick(center)
    pause(0.8)
    shot("07-menu")
    key(53)
    pause(0.4)
} else {
    check("menü çubuğu simgesi bulunur", false)
}

shot("08-son")
log(failures == 0 ? "SONUÇ: tüm denetimler geçti" : "SONUÇ: \(failures) denetim kaldı")
exit(failures == 0 ? 0 : 1)
