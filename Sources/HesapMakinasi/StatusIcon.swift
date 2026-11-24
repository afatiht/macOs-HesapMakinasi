import AppKit

/// Menü çubuğu simgesi: küçük bir hesap makinesi silüeti (şablon görüntü, açık/koyu menü çubuğuna uyar).
enum StatusIcon {
    static func make() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let image = NSImage(size: size, flipped: false) { _ in
            NSColor.black.setFill()

            // Gövde
            NSBezierPath(roundedRect: NSRect(x: 3, y: 1, width: 12, height: 16), xRadius: 2.8, yRadius: 2.8).fill()

            // Ekran ve tuşlar gövdeden oyulur.
            NSGraphicsContext.current?.compositingOperation = .destinationOut
            NSBezierPath(roundedRect: NSRect(x: 5, y: 10.5, width: 8, height: 4.2), xRadius: 1, yRadius: 1).fill()
            for row in 0..<3 {
                for column in 0..<3 {
                    let rect = NSRect(
                        x: 5 + CGFloat(column) * 3,
                        y: 3 + CGFloat(row) * 2.4,
                        width: 2,
                        height: 1.5
                    )
                    NSBezierPath(roundedRect: rect, xRadius: 0.5, yRadius: 0.5).fill()
                }
            }
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Hesap Makinası"
        return image
    }
}
