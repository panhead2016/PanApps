import SwiftUI

// MARK: - Pixel art data
//
// Each design is an array of equal-length strings, one character per pixel.
// "." is transparent (skipped). Every other character is looked up in the
// design's palette. Shared palette keys:
//   K = dark outline, W = playfield glass, G = leg grey
//   A / B / C = per-machine scheme colours

struct PixelDesign {
    let rows: [String]
    let palette: [Character: Color]

    var columns: Int { rows.map(\.count).max() ?? 0 }
    var rowCount: Int { rows.count }
}

enum PixelArt {
    private static let outline = Color(red: 0.05, green: 0.05, blue: 0.10)
    private static let glass = Color(red: 0.90, green: 0.94, blue: 1.00)
    private static let leg = Color(red: 0.35, green: 0.38, blue: 0.45)

    private static func palette(a: Color, b: Color, c: Color) -> [Character: Color] {
        ["K": outline, "W": glass, "G": leg, "A": a, "B": b, "C": c]
    }

    /// The big tappable machine on the Arcade tab. 16 x 18.
    static let hero = PixelDesign(
        rows: [
            "..KKKKKKKKKKKK..",
            ".KAAAAAAAAAAAAK.",
            ".KCAAACAAACAACK.",
            ".KACAAACAAACAAK.",
            ".KAACCCCCCCCAAK.",
            "KKKKKKKKKKKKKKKK",
            "KWWWWWWWWWWWWWWK",
            "KWWAAWWWWWWBBWWK",
            "KWWKWWKWWKWWKWWK",
            "KWWWWWWAAWWWWWWK",
            "KWWBWWWWWWWWBWWK",
            "KWWKWWWWWWWWKWWK",
            "KKKKKKKKKKKKKKKK",
            "..KKKKKKKKKKKK..",
            "...GG......GG...",
            "...GG......GG...",
            "...GG......GG...",
            "...GG......GG..."
        ],
        palette: palette(
            a: Color(red: 0.80, green: 0.15, blue: 0.70),
            b: Color(red: 0.10, green: 0.90, blue: 0.95),
            c: Color(red: 1.00, green: 0.85, blue: 0.20)
        )
    )

    /// One design per machine in GameCatalog.machines, same order. Each 12 x 14.
    static let machines: [PixelDesign] = [
        // 0 - Rusty Rookie: rust orange / dark red / tan
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KACAAAAAACAK",
            "KAAAAAAAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWAAWWWWBBWK",
            "KWKWWKWWKWWK",
            "KWWWWAAWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.55, green: 0.32, blue: 0.12),
            b: Color(red: 0.60, green: 0.22, blue: 0.12),
            c: Color(red: 0.85, green: 0.62, blue: 0.35)
        )),
        // 1 - Pixel Plunger: red / blue / yellow
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KABABABABABK",
            "KAAAAAAAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWBBWWWWAAWK",
            "KWKWWKWWKWWK",
            "KWWWWBBWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.85, green: 0.15, blue: 0.20),
            b: Color(red: 0.15, green: 0.35, blue: 0.90),
            c: Color(red: 1.00, green: 0.80, blue: 0.15)
        )),
        // 2 - Neon Knights: magenta / cyan / pale pink
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KABBAABBAABK",
            "KAACCCCCAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWBBWWWWBBWK",
            "KWKWWKWWKWWK",
            "KWWWWBBWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.85, green: 0.15, blue: 0.75),
            b: Color(red: 0.10, green: 0.90, blue: 0.95),
            c: Color(red: 1.00, green: 0.75, blue: 0.95)
        )),
        // 3 - Dragon's Hoard: deep green / gold / light green
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KAAABBBAAAAK",
            "KAAAAAAAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWBBWWWWBBWK",
            "KWKWWKWWKWWK",
            "KWWWWBBWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.10, green: 0.45, blue: 0.20),
            b: Color(red: 0.95, green: 0.70, blue: 0.10),
            c: Color(red: 0.45, green: 0.90, blue: 0.45)
        )),
        // 4 - Space Cadet '86: indigo / teal / orange
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KACAAAAAAACK",
            "KAAAAAAAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWCCWWWWBBWK",
            "KWKWWKWWKWWK",
            "KWWWWCCWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.20, green: 0.20, blue: 0.55),
            b: Color(red: 0.10, green: 0.70, blue: 0.70),
            c: Color(red: 1.00, green: 0.50, blue: 0.15)
        )),
        // 5 - Haunted Mansion: dark purple / ghost pale / slime green
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KAABBBBBAAAK",
            "KAAABBBBAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWBBWWWWCCWK",
            "KWKWWKWWKWWK",
            "KWWWWBBWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.30, green: 0.15, blue: 0.45),
            b: Color(red: 0.88, green: 0.92, blue: 0.88),
            c: Color(red: 0.45, green: 0.95, blue: 0.30)
        )),
        // 6 - Turbo Taxi: taxi yellow / near-black / orange
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KABABABABABK",
            "KBABABABABAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWAAWWWWAAWK",
            "KWKWWKWWKWWK",
            "KWWWWAAWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 1.00, green: 0.78, blue: 0.10),
            b: Color(red: 0.15, green: 0.15, blue: 0.18),
            c: Color(red: 1.00, green: 0.45, blue: 0.10)
        )),
        // 7 - Wizard's Tower: royal purple / blue / gold
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KAAAACCAAAAK",
            "KAAAACCAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWCCWWWWBBWK",
            "KWKWWKWWKWWK",
            "KWWWWCCWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.40, green: 0.20, blue: 0.70),
            b: Color(red: 0.20, green: 0.40, blue: 0.95),
            c: Color(red: 0.95, green: 0.75, blue: 0.20)
        )),
        // 8 - Galaxy Defender: deep blue / cyan / red
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KACAAACAAACK",
            "KAAAAKKAAAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWBBWWWWCCWK",
            "KWKWWKWWKWWK",
            "KWWWWBBWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.10, green: 0.15, blue: 0.45),
            b: Color(red: 0.15, green: 0.85, blue: 0.95),
            c: Color(red: 0.95, green: 0.25, blue: 0.25)
        )),
        // 9 - Chrome Champion: steel / cyan / gold
        PixelDesign(rows: [
            ".KKKKKKKKKK.",
            "KAAAAAAAAAAK",
            "KACCCCCCCCAK",
            "KACACACACAAK",
            "KKKKKKKKKKKK",
            "KWWWWWWWWWWK",
            "KWCCWWWWCCWK",
            "KWKWWKWWKWWK",
            "KWWWWCCWWWWK",
            "KWKWWWWWWKWK",
            "KKKKKKKKKKKK",
            ".GG......GG.",
            ".GG......GG.",
            ".GG......GG."
        ], palette: palette(
            a: Color(red: 0.70, green: 0.75, blue: 0.82),
            b: Color(red: 0.20, green: 0.85, blue: 0.95),
            c: Color(red: 0.98, green: 0.78, blue: 0.25)
        ))
    ]
}

// MARK: - Renderer

/// Draws a PixelDesign as hard-edged rectangles. No smoothing, no interpolation.
struct PixelArtView: View {
    let design: PixelDesign

    var body: some View {
        Canvas { context, size in
            let cols = design.columns
            let rows = design.rowCount
            guard cols > 0, rows > 0 else { return }
            let side = min(size.width / CGFloat(cols), size.height / CGFloat(rows))
            guard side > 0 else { return }
            for (r, row) in design.rows.enumerated() {
                for (c, ch) in row.enumerated() {
                    guard let color = design.palette[ch] else { continue }
                    // +0.5 overlap so adjacent pixels never show hairline gaps.
                    let rect = CGRect(
                        x: CGFloat(c) * side,
                        y: CGFloat(r) * side,
                        width: side + 0.5,
                        height: side + 0.5
                    )
                    context.fill(Path(rect), with: .color(color))
                }
            }
        }
        .aspectRatio(CGFloat(design.columns) / CGFloat(design.rowCount), contentMode: .fit)
    }
}
