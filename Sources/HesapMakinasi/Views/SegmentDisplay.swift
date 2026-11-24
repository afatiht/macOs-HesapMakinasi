import SwiftUI

/// Masaüstü hesap makinelerindeki 7 parçalı LCD rakamları çizer.
/// Binlik ayırıcı nokta ve ondalık virgül, rakamların arasındaki boşluğa yerleşir.
struct SegmentDisplay: View {
    let text: String
    let ink: Color
    let ghostOpacity: Double

    var body: some View {
        Canvas { context, size in
            let paths = SegmentRenderer.paths(for: text, in: size)
            context.fill(paths.ghost, with: .color(ink.opacity(ghostOpacity)))
            context.fill(paths.solid, with: .color(ink))
        }
        .accessibilityLabel(Text(text))
    }
}

enum SegmentRenderer {
    /// Bir hücredeki karakter ve ardından gelen ayırıcı.
    struct Cell {
        var character: Character
        var separator: Character?
    }

    /// En az gösterilen hane sayısı (boş haneler silik görünür).
    static let minimumSlots = 12

    private static let segmentMap: [Character: String] = [
        "0": "abcdef", "1": "bc", "2": "abged", "3": "abgcd", "4": "fgbc",
        "5": "afgcd", "6": "afgedc", "7": "abcf", "8": "abcdefg", "9": "abcdfg",
        "-": "g", "−": "g", "E": "afged", " ": "",
    ]

    static func cells(for text: String) -> [Cell] {
        var cells: [Cell] = []
        for character in text {
            if character == "." || character == ",", !cells.isEmpty {
                cells[cells.count - 1].separator = character
            } else {
                cells.append(Cell(character: character, separator: nil))
            }
        }
        return cells
    }

    /// Yatay parça: uçları sivri altıgen.
    private static func horizontal(_ left: CGFloat, _ right: CGFloat, _ centerY: CGFloat, _ thickness: CGFloat) -> [CGPoint] {
        let half = thickness / 2
        return [
            CGPoint(x: left, y: centerY),
            CGPoint(x: left + half, y: centerY - half),
            CGPoint(x: right - half, y: centerY - half),
            CGPoint(x: right, y: centerY),
            CGPoint(x: right - half, y: centerY + half),
            CGPoint(x: left + half, y: centerY + half),
        ]
    }

    /// Dikey parça.
    private static func vertical(_ centerX: CGFloat, _ top: CGFloat, _ bottom: CGFloat, _ thickness: CGFloat) -> [CGPoint] {
        let half = thickness / 2
        return [
            CGPoint(x: centerX, y: top),
            CGPoint(x: centerX + half, y: top + half),
            CGPoint(x: centerX + half, y: bottom - half),
            CGPoint(x: centerX, y: bottom),
            CGPoint(x: centerX - half, y: bottom - half),
            CGPoint(x: centerX - half, y: top + half),
        ]
    }

    private static func segments(
        x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat, thickness: CGFloat, gap: CGFloat
    ) -> [Character: [CGPoint]] {
        let left = x + thickness / 2 + gap
        let right = x + width - thickness / 2 - gap
        let top = y + thickness / 2
        let middle = y + height / 2
        let bottom = y + height - thickness / 2
        let leftX = x + thickness / 2
        let rightX = x + width - thickness / 2
        return [
            "a": horizontal(left, right, top, thickness),
            "g": horizontal(left, right, middle, thickness),
            "d": horizontal(left, right, bottom, thickness),
            "f": vertical(leftX, top + gap, middle - gap, thickness),
            "b": vertical(rightX, top + gap, middle - gap, thickness),
            "e": vertical(leftX, middle + gap, bottom - gap, thickness),
            "c": vertical(rightX, middle + gap, bottom - gap, thickness),
        ]
    }

    /// Noktaları hafifçe sağa yatırıp (italik LCD görünümü) kapalı bir yol olarak ekler.
    private static func add(_ points: [CGPoint], to path: inout Path, baseline: CGFloat, slant: CGFloat) {
        guard let first = points.first else { return }
        func skewed(_ point: CGPoint) -> CGPoint {
            CGPoint(x: point.x + (baseline - point.y) * slant, y: point.y)
        }
        path.move(to: skewed(first))
        for point in points.dropFirst() {
            path.addLine(to: skewed(point))
        }
        path.closeSubpath()
    }

    static func paths(for text: String, in size: CGSize) -> (ghost: Path, solid: Path) {
        var ghost = Path()
        var solid = Path()
        guard size.width > 0, size.height > 0 else { return (ghost, solid) }

        let glyphs = cells(for: text)
        let slots = max(minimumSlots, glyphs.count)
        let slotCount = CGFloat(slots)
        let slant: CGFloat = 0.09
        // Virgülün kuyruğu için altta bırakılan pay (yüksekliğe oranlı).
        let tailRoom = size.height * 0.12

        var height = size.height - tailRoom
        var width = height * 0.5
        var spacing = width * 0.38
        let needed = slotCount * width + (slotCount - 1) * spacing + height * slant + 4
        if needed > size.width {
            let scale = size.width / needed
            height *= scale
            width *= scale
            spacing *= scale
        }

        let thickness = width * 0.2
        let gap = thickness * 0.14
        let originY = size.height - tailRoom - height
        let baseline = originY + height
        let startX = size.width - (slotCount * width + (slotCount - 1) * spacing) - 2 - spacing * 0.45

        for slot in 0..<slots {
            let x = startX + CGFloat(slot) * (width + spacing)
            let parts = segments(x: x, y: originY, width: width, height: height, thickness: thickness, gap: gap)
            for points in parts.values {
                add(points, to: &ghost, baseline: baseline, slant: slant)
            }

            let index = slot - (slots - glyphs.count)
            guard index >= 0 else { continue }
            let cell = glyphs[index]
            for name in segmentMap[cell.character] ?? "" {
                if let points = parts[name] {
                    add(points, to: &solid, baseline: baseline, slant: slant)
                }
            }

            guard let separator = cell.separator else { continue }
            let dot = thickness * 1.15
            let dotX = x + width + spacing * 0.5 - dot * 0.5
            let dotY = originY + height - dot
            add(
                [
                    CGPoint(x: dotX, y: dotY),
                    CGPoint(x: dotX + dot, y: dotY),
                    CGPoint(x: dotX + dot, y: dotY + dot),
                    CGPoint(x: dotX, y: dotY + dot),
                ],
                to: &solid, baseline: baseline, slant: slant
            )
            if separator == "," {
                // Virgülün kuyruğu.
                add(
                    [
                        CGPoint(x: dotX + dot, y: dotY + dot * 0.4),
                        CGPoint(x: dotX + dot, y: dotY + dot),
                        CGPoint(x: dotX + dot * 0.15, y: dotY + dot * 2.1),
                        CGPoint(x: dotX + dot * 0.45, y: dotY + dot),
                    ],
                    to: &solid, baseline: baseline, slant: slant
                )
            }
        }
        return (ghost, solid)
    }
}
