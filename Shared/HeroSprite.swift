import SwiftUI

/// The hero's look. Encoded into a short string so Live Activities can draw the same hero.
struct HeroLook: Codable, Hashable, Sendable {
    var skin: Int = 1          // 0...3
    var hair: String = "spiky" // short | spiky | long | bun | cap
    var hairColor: Int = 0     // 0...5
    var outfit: Int = 0        // 0...5
    var gear: [String] = []    // headphones, crown, glasses, scarf, dumbbell, book, cape, guitar

    static let hairStyles = ["short", "spiky", "long", "bun", "cap"]
    static let allGear = ["headphones", "glasses", "scarf", "book", "dumbbell", "guitar", "cape", "crown"]

    var code: String { "hero:\(skin)|\(hair)|\(hairColor)|\(outfit)|\(gear.joined(separator: ","))" }

    init(skin: Int = 1, hair: String = "spiky", hairColor: Int = 0, outfit: Int = 0, gear: [String] = []) {
        self.skin = skin; self.hair = hair; self.hairColor = hairColor; self.outfit = outfit; self.gear = gear
    }

    init?(code: String) {
        guard code.hasPrefix("hero:") else { return nil }
        let p = code.dropFirst(5).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard p.count >= 4 else { return nil }
        self.init(skin: Int(p[0]) ?? 1, hair: p[1], hairColor: Int(p[2]) ?? 0, outfit: Int(p[3]) ?? 0,
                  gear: p.count > 4 ? p[4].split(separator: ",").map(String.init) : [])
    }
}

/// Procedural 26×30 pixel hero: base body + hair style + gear overlays + auto outline.
enum HeroSprite {
    static let width = 26, height = 30

    static func grid(_ look: HeroLook) -> [[Character]] {
        var g = Array(repeating: Array(repeating: Character("."), count: width), count: height)
        func put(_ x: Int, _ y: Int, _ c: Character) { if x >= 0, x < width, y >= 0, y < height { g[y][x] = c } }
        func rect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: Character) { for y in y0...y1 { for x in x0...x1 { put(x, y, c) } } }
        func spans(_ s: [(Int, Int, Int)], _ c: Character) { for (x0, x1, y) in s { rect(x0, y, x1, y, c) } }

        if look.gear.contains("cape") {
            for y in 15..<28 { for x in 5..<21 where abs(Double(x) - 12.5) < 6 + Double(y - 15) * 0.35 { put(x, y, x < 13 ? "a" : "A") } }
        }
        // Body
        spans([(8, 17, 4), (7, 18, 5), (6, 19, 6), (6, 19, 7), (6, 19, 8), (6, 19, 9), (6, 19, 10), (6, 19, 11), (7, 18, 12), (8, 17, 13)], "s")
        for y in 6...11 { put(19, y, "S") }
        put(18, 12, "S"); put(17, 13, "S")
        rect(9, 9, 10, 10, "e"); rect(15, 9, 16, 10, "e"); put(9, 9, "w"); put(15, 9, "w")
        put(8, 11, "r"); put(17, 11, "r")
        put(12, 12, "m"); put(13, 12, "m")
        rect(11, 14, 14, 14, "S")
        rect(9, 15, 16, 21, "c"); rect(15, 16, 16, 21, "C")
        rect(10, 15, 15, 15, "t")
        for y in 16...20 { put(12, y, "z") }
        rect(9, 21, 16, 21, "t")
        rect(6, 16, 7, 20, "c"); rect(18, 16, 19, 20, "C")
        rect(6, 21, 7, 21, "s"); rect(18, 21, 19, 21, "S")
        rect(9, 22, 11, 25, "p"); rect(14, 22, 16, 25, "P")
        rect(8, 26, 11, 26, "b"); rect(14, 26, 17, 26, "B"); put(9, 26, "l")
        // Hair
        let hairSpans: [(Int, Int, Int)] = switch look.hair {
        case "short": [(8, 17, 3), (6, 19, 4), (5, 20, 5), (5, 9, 6), (16, 20, 6), (5, 7, 7), (18, 20, 7), (5, 6, 8), (19, 20, 8)]
        case "long": [(8, 17, 3), (6, 19, 4), (5, 20, 5), (5, 9, 6), (16, 20, 6), (5, 7, 7), (18, 20, 7)]
            + (8...12).flatMap { [(5, 6, $0), (19, 20, $0)] } + [(5, 7, 13), (18, 20, 13), (6, 7, 14), (18, 19, 14)]
        case "bun": [(11, 14, 0), (10, 15, 1), (11, 14, 2), (8, 17, 3), (6, 19, 4), (5, 20, 5), (5, 9, 6), (16, 20, 6), (5, 6, 7), (19, 20, 7)]
        case "cap": [(7, 18, 2), (6, 19, 3), (6, 19, 4), (5, 23, 5)]
        default: [(7, 7, 1), (11, 11, 1), (15, 15, 1), (18, 18, 2), (6, 19, 2), (5, 20, 3), (5, 20, 4), (5, 20, 5), (5, 10, 6), (14, 20, 6), (5, 7, 7), (18, 20, 7), (5, 6, 8), (19, 20, 8)]
        }
        for (x0, x1, y) in hairSpans { for x in x0...x1 { put(x, y, look.hair == "cap" ? "q" : (x >= 16 ? "H" : "h")) } }
        if look.hair == "cap" {
            rect(19, 5, 23, 5, "Q"); rect(5, 6, 6, 8, "h"); rect(19, 6, 20, 8, "H")
        } else if let top = hairSpans.map({ $0.2 }).min() {
            for x in 8...10 { put(x, top + 1, "L") }
        }
        // Gear
        let gear = Set(look.gear)
        if gear.contains("headphones") {
            spans([(7, 18, 2), (6, 7, 3), (18, 19, 3), (5, 6, 4), (19, 20, 4)], "d")
            rect(4, 7, 5, 10, "D"); rect(20, 7, 21, 10, "D")
        }
        if gear.contains("crown") {
            spans([(9, 16, 1)], "g"); for x in [9, 12, 13, 16] { put(x, 0, "g") }; put(12, 1, "G"); put(13, 1, "G")
        }
        if gear.contains("glasses") {
            rect(8, 8, 11, 11, "x"); rect(14, 8, 17, 11, "x"); rect(9, 9, 10, 10, "e"); rect(15, 9, 16, 10, "e")
            put(9, 9, "w"); put(15, 9, "w"); rect(12, 9, 13, 9, "x")
        }
        if gear.contains("scarf") { rect(9, 14, 16, 15, "f"); rect(15, 16, 16, 18, "F") }
        if gear.contains("dumbbell") {
            rect(20, 19, 24, 19, "k"); rect(20, 18, 20, 20, "k"); rect(24, 18, 24, 20, "k"); rect(19, 18, 19, 20, "K"); rect(25, 18, 25, 20, "K")
        }
        if gear.contains("book") { rect(1, 18, 5, 22, "v"); rect(2, 19, 4, 21, "V") }
        if gear.contains("guitar") {
            for (x, y) in [(21, 14), (22, 13), (23, 12), (24, 11)] { put(x, y, "n") }
            put(25, 10, "N"); put(25, 11, "N")
            for y in 15..<23 { for x in 17..<23 where g[y][x] == "." && Double((x - 20) * (x - 20)) / 6 + Double((y - 19) * (y - 19)) / 12 < 1.2 { put(x, y, "u") } }
            put(20, 19, "U")
        }
        // Outline
        var out = g
        for y in 0..<height { for x in 0..<width where g[y][x] == "." {
            for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
                let xx = x + dx, yy = y + dy
                if xx >= 0, xx < width, yy >= 0, yy < height, g[yy][xx] != "." { out[y][x] = "o"; break }
            }
        } }
        return out
    }

    static let skins: [(UInt32, UInt32)] = [(0xFCE0C4, 0xE0B896), (0xF6C8A0, 0xD6A078), (0xD9A066, 0xB07A48), (0x9A6440, 0x75482C)]
    static let hairColors: [(UInt32, UInt32, UInt32)] = [(0x3A2E4A, 0x231A2E, 0x7D7695), (0x5F3B2C, 0x3A2418, 0x9A6440),
                                                          (0xF4C24F, 0xC98F2E, 0xFFF1A8), (0xE8718F, 0xA83A55, 0xF6B3C4),
                                                          (0x5F95E0, 0x3C4B91, 0x9FD2F5), (0xCFC6E2, 0x9B7FD6, 0xFFFFFF)]
    static let outfits: [(UInt32, UInt32)] = [(0x5F95E0, 0x3C4B91), (0xE0525E, 0xA83A55), (0x74C77F, 0x3F8A5C),
                                               (0x9B7FD6, 0x6D55B0), (0xF6A05A, 0xD67650), (0x3A2E4A, 0x231A2E)]

    static func rgb(_ ch: Character, _ look: HeroLook) -> UInt32? {
        let skin = skins[max(0, min(skins.count - 1, look.skin))]
        let hair = hairColors[max(0, min(hairColors.count - 1, look.hairColor))]
        let outfit = outfits[max(0, min(outfits.count - 1, look.outfit))]
        switch ch {
        case "o", "e", "x", "N", "U": return 0x231A2E
        case "w": return 0xFFFFFF
        case "m": return 0xA83A55
        case "r": return 0xF6B3C4
        case "s": return skin.0
        case "S": return skin.1
        case "c": return outfit.0
        case "C": return outfit.1
        case "t": return 0xFFD97D
        case "z": return 0xCFC6E2
        case "p": return 0x3A2E4A
        case "P": return 0x231A2E
        case "b": return 0x9A6440
        case "B": return 0x5F3B2C
        case "l": return 0xE0AA6E
        case "h": return hair.0
        case "H": return hair.1
        case "L": return hair.2
        case "q": return outfit.0
        case "Q": return outfit.1
        case "d": return 0xE8718F
        case "D": return 0xA83A55
        case "g": return 0xF4C24F
        case "G": return 0xFFF1A8
        case "f": return 0xE0525E
        case "F": return 0xA83A55
        case "k": return 0x9C97A8
        case "K": return 0x3A2E4A
        case "v": return 0x9B7FD6
        case "V": return 0xFFF4E0
        case "a": return 0xE0525E
        case "A": return 0xA83A55
        case "n": return 0x9A6440
        case "u": return 0xF6A05A
        default: return nil
        }
    }
}

/// Draws the hero crisply at any size (pixels snap to whole device pixels).
struct HeroSpriteView: View {
    var look: HeroLook
    var pixel: CGFloat = 4

    var body: some View {
        let grid = HeroSprite.grid(look)
        Canvas { ctx, _ in
            for (y, row) in grid.enumerated() {
                for (x, ch) in row.enumerated() {
                    guard let hex = HeroSprite.rgb(ch, look) else { continue }
                    let color = Color(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
                    ctx.fill(Path(CGRect(x: CGFloat(x) * pixel, y: CGFloat(y) * pixel, width: pixel + 0.01, height: pixel + 0.01)), with: .color(color))
                }
            }
        }
        .frame(width: CGFloat(HeroSprite.width) * pixel, height: CGFloat(HeroSprite.height) * pixel)
        .accessibilityHidden(true)
    }
}
