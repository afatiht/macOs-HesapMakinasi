import AppKit

/// Geliştirici günlüğü. Yalnızca şu ayar verilmişse dosyaya yazar:
///   defaults write com.afatiht.hesapmakinasi debugLogPath /tmp/hesap.log
enum DebugLog {
    static let path: String? = UserDefaults.standard.string(forKey: "debugLogPath")

    static var isEnabled: Bool { path != nil }

    static func write(_ message: @autoclosure () -> String) {
        guard let path else { return }
        let stamp = String(format: "%07.3f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))
        guard let data = "\(stamp) APP  \(message())\n".data(using: .utf8) else { return }
        if let handle = FileHandle(forWritingAtPath: path) {
            handle.seekToEndOfFile()
            handle.write(data)
            handle.closeFile()
        } else {
            FileManager.default.createFile(atPath: path, contents: data)
        }
    }
}
