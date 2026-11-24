import AppKit

// `--snapshot <klasör>`: arayüzü ekran dışı çizip PNG olarak kaydeder (CI'da görsel denetim ve README için).
let launchArguments = CommandLine.arguments
if let flagIndex = launchArguments.firstIndex(of: "--snapshot"), flagIndex + 1 < launchArguments.count {
    Snapshot.run(outputDirectory: launchArguments[flagIndex + 1])
    exit(0)
}

let application = NSApplication.shared
let appDelegate = AppDelegate()
application.delegate = appDelegate
// Yalnızca menü çubuğunda görünür; Dock'ta ve ⌘Tab listesinde yer almaz.
application.setActivationPolicy(.accessory)
application.run()
