import SwiftUI

/// Nyx's look (she's the avatar; Nines levels up). Encoded into a short string so Live Activities
/// can draw the same Nyx.
struct HeroLook: Codable, Hashable, Sendable {
    var skin: Int = 1          // 0...3
    var hair: String = "long"  // long | bob | twintails | ponytail | spacebuns | pixie
    var hairColor: Int = 0     // 0...5
    var outfit: Int = 0        // 0...5 (colour)
    var top: String = "dress"  // dress | jacket | hoodie
    var gear: [String] = ["star"]

    static let hairStyles = ["long", "bob", "twintails", "ponytail", "spacebuns", "pixie"]
    static let tops = ["dress", "jacket", "hoodie"]
    /// Always-available accessories (no unlock needed).
    static let freeGear = ["star", "headphones", "glasses"]
    static let allGear = ["star", "headphones", "glasses", "scarf", "book", "dumbbell", "guitar", "cape", "crown"]
    static let nyx = HeroLook()

    var code: String { "hero:\(skin)|\(hair)|\(hairColor)|\(outfit)|\(gear.joined(separator: ","))|\(top)" }

    init(skin: Int = 1, hair: String = "long", hairColor: Int = 0, outfit: Int = 0, top: String = "dress", gear: [String] = ["star"]) {
        self.skin = skin; self.hair = hair; self.hairColor = hairColor; self.outfit = outfit; self.top = top; self.gear = gear
    }

    init?(code: String) {
        guard code.hasPrefix("hero:") else { return nil }
        let p = code.dropFirst(5).split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard p.count >= 4 else { return nil }
        self.init(skin: Int(p[0]) ?? 1, hair: p[1], hairColor: Int(p[2]) ?? 0, outfit: Int(p[3]) ?? 0,
                  top: p.count > 5 && !p[5].isEmpty ? p[5] : "dress",
                  gear: p.count > 4 ? p[4].split(separator: ",").map(String.init) : [])
    }

    enum CodingKeys: String, CodingKey { case skin, hair, hairColor, outfit, top, gear }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        skin = try c.decodeIfPresent(Int.self, forKey: .skin) ?? 1
        hair = try c.decodeIfPresent(String.self, forKey: .hair) ?? "long"
        hairColor = try c.decodeIfPresent(Int.self, forKey: .hairColor) ?? 0
        outfit = try c.decodeIfPresent(Int.self, forKey: .outfit) ?? 0
        top = try c.decodeIfPresent(String.self, forKey: .top) ?? "dress"
        gear = try c.decodeIfPresent([String].self, forKey: .gear) ?? ["star"]
    }
}

/// Procedural 26×30 pixel Nyx: back hair, body + outfit, front hair, accessories, auto outline.
enum HeroSprite {
    static let width = 26, height = 30

    static func grid(_ look: HeroLook) -> [[Character]] {
        var g = Array(repeating: Array(repeating: Character("."), count: width), count: height)
        func put(_ x: Int, _ y: Int, _ c: Character) { if x >= 0, x < width, y >= 0, y < height { g[y][x] = c } }
        func rect(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: Character) {
            guard x1 >= x0, y1 >= y0 else { return }
            for y in y0...y1 { for x in x0...x1 { put(x, y, c) } }
        }
        func spans(_ s: [(Int, Int, Int)], _ c: Character) { for (x0, x1, y) in s { rect(x0, y, x1, y, c) } }
        let gear = Set(look.gear)
        let style = HeroLook.hairStyles.contains(look.hair) ? look.hair : "pixie"

        if gear.contains("cape") {
            for y in 15..<28 { for x in 5..<21 where abs(Double(x) - 12.5) < 6 + Double(y - 15) * 0.35 { put(x, y, x < 13 ? "a" : "A") } }
        }
        // Back hair (behind the body)
        switch style {
        case "long":
            for y in 6...20 { let w = y < 18 ? 0 : y - 17; rect(5 + w, y, 20 - w, y, "H") }
        case "ponytail":
            spans([(19, 21, 5), (20, 22, 6), (20, 22, 7)] + (8...14).map { (21, 23, $0) } + [(21, 22, 15), (21, 22, 16), (22, 22, 17)], "H")
        case "twintails":
            for y in 6...18 { let w = y > 15 ? 1 : 0; rect(2 + w, y, 4, y, "h"); rect(21, y, 23 - w, y, "H") }
            put(4, 6, "k"); put(21, 6, "k")
        case "spacebuns":
            spans([(6, 9, 0), (5, 10, 1), (5, 10, 2), (6, 9, 3)], "h"); spans([(16, 19, 0), (15, 20, 1), (15, 20, 2), (16, 19, 3)], "H")
        default: break
        }
        // Body
        spans([(8, 17, 4), (7, 18, 5), (6, 19, 6), (6, 19, 7), (6, 19, 8), (6, 19, 9), (6, 19, 10), (6, 19, 11), (7, 18, 12), (9, 16, 13)], "s")
        for y in 6...11 { put(19, y, "S") }
        put(18, 12, "S"); put(16, 13, "S")
        rect(9, 8, 10, 10, "e"); rect(15, 8, 16, 10, "e")
        put(9, 8, "w"); put(15, 8, "w"); put(10, 10, "i"); put(16, 10, "i")
        put(8, 8, "e"); put(17, 8, "e")
        put(8, 11, "r"); put(17, 11, "r")
        put(12, 12, "m"); put(13, 12, "m")
        rect(11, 14, 14, 14, "S")
        if look.top == "dress" {
            rect(9, 15, 16, 19, "c"); rect(15, 16, 16, 19, "C"); rect(10, 15, 15, 15, "t")
            put(12, 17, "t"); put(13, 17, "t")
            spans([(9, 16, 20), (8, 17, 21), (8, 17, 22), (7, 18, 23)], "c")
            for y in 20...23 { put(y < 23 ? 17 : 18, y, "C"); put(16, y, "C") }
            rect(7, 23, 18, 23, "t")
            rect(6, 16, 7, 19, "c"); rect(18, 16, 19, 19, "C"); rect(6, 20, 7, 20, "s"); rect(18, 20, 19, 20, "S")
            rect(10, 24, 11, 25, "p"); rect(14, 24, 15, 25, "P")
            rect(9, 26, 11, 26, "b"); rect(14, 26, 16, 26, "B"); put(10, 26, "l")
        } else {
            rect(9, 15, 16, 21, "c"); rect(15, 16, 16, 21, "C")
            if look.top == "jacket" {
                rect(11, 15, 14, 21, "z"); put(12, 17, "t"); put(13, 17, "t")
            } else {
                rect(10, 15, 15, 15, "t")
                for y in 16...20 { put(12, y, "z") }
            }
            rect(9, 21, 16, 21, "t")
            rect(6, 16, 7, 20, "c"); rect(18, 16, 19, 20, "C"); rect(6, 21, 7, 21, "s"); rect(18, 21, 19, 21, "S")
            rect(9, 22, 11, 25, "p"); rect(14, 22, 16, 25, "P")
            rect(8, 26, 11, 26, "b"); rect(14, 26, 17, 26, "B"); put(9, 26, "l")
        }
        // Front hair
        let front: [(Int, Int, Int)] = switch style {
        case "long": [(8, 17, 2), (6, 19, 3), (5, 20, 4), (5, 20, 5), (5, 13, 6), (17, 20, 6), (5, 8, 7), (18, 20, 7)]
            + (8...14).flatMap { [(5, 6, $0), (19, 20, $0)] }
        case "bob": [(8, 17, 2), (6, 19, 3), (5, 20, 4), (5, 20, 5), (5, 13, 6), (17, 20, 6), (5, 8, 7), (18, 20, 7)]
            + (8...12).flatMap { [(4, 7, $0), (18, 21, $0)] } + [(5, 7, 13), (18, 20, 13)]
        case "ponytail": [(8, 17, 2), (6, 19, 3), (5, 20, 4), (5, 20, 5), (5, 11, 6), (17, 20, 6), (5, 7, 7), (19, 20, 7), (5, 6, 8), (19, 20, 8), (5, 5, 9), (20, 20, 9)]
        case "twintails": [(8, 17, 2), (6, 19, 3), (5, 20, 4), (5, 20, 5), (5, 12, 6), (16, 20, 6), (5, 7, 7), (18, 20, 7), (5, 6, 8), (19, 20, 8)]
        case "spacebuns": [(8, 17, 3), (6, 19, 4), (5, 20, 5), (5, 12, 6), (16, 20, 6), (5, 7, 7), (18, 20, 7), (5, 6, 8), (19, 20, 8)]
        default: [(8, 17, 3), (6, 19, 4), (5, 20, 5), (5, 11, 6), (15, 20, 6), (5, 7, 7), (19, 20, 7), (5, 5, 8), (20, 20, 8)]
        }
        for (x0, x1, y) in front { for x in x0...x1 { put(x, y, x >= 16 ? "H" : "h") } }
        if let top = front.map({ $0.2 }).min() {
            for x in 8...10 { put(x, top + 1, "L") }
            put(11, top + 2, "L")
        }
        // Accessories
        if gear.contains("star") { put(18, 3, "g"); put(17, 4, "g"); put(18, 4, "G"); put(19, 4, "g"); put(18, 5, "g") }
        if gear.contains("headphones") {
            spans([(7, 18, 1), (6, 7, 2), (18, 19, 2), (5, 6, 3), (19, 20, 3)], "d")
            rect(3, 7, 4, 10, "D"); rect(21, 7, 22, 10, "D")
        }
        if gear.contains("crown") {
            spans([(9, 16, 1)], "g"); for x in [9, 12, 13, 16] { put(x, 0, "g") }; put(12, 1, "G"); put(13, 1, "G")
        }
        if gear.contains("glasses") {
            rect(8, 7, 11, 11, "x"); rect(14, 7, 17, 11, "x"); rect(9, 8, 10, 10, "e"); rect(15, 8, 16, 10, "e")
            put(9, 8, "w"); put(15, 8, "w"); rect(12, 9, 13, 9, "x")
        }
        if gear.contains("scarf") { rect(9, 14, 16, 15, "f"); rect(15, 16, 16, 18, "F") }
        if gear.contains("dumbbell") {
            rect(20, 19, 24, 19, "y"); rect(20, 18, 20, 20, "K"); rect(24, 18, 24, 20, "K"); rect(19, 18, 19, 20, "K"); rect(25, 18, 25, 20, "K")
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
    static let hairColors: [(UInt32, UInt32, UInt32)] = [(0x5C4096, 0x3C2A68, 0x9B7FD6), (0x231A2E, 0x140E1C, 0x5A5078),
                                                          (0xE8718F, 0xA83A55, 0xF6B3C4), (0xF4C24F, 0xC98F2E, 0xFFF1A8),
                                                          (0x5F95E0, 0x3C4B91, 0x9FD2F5), (0xCFC6E2, 0x9B7FD6, 0xFFFFFF)]
    static let outfits: [(UInt32, UInt32)] = [(0x9B7FD6, 0x6D55B0), (0x5F95E0, 0x3C4B91), (0xE8718F, 0xA83A55),
                                               (0x74C77F, 0x3F8A5C), (0x3A2E4A, 0x231A2E), (0xF6A05A, 0xD67650)]

    static func rgb(_ ch: Character, _ look: HeroLook) -> UInt32? {
        let skin = skins[max(0, min(skins.count - 1, look.skin))]
        let hair = hairColors[max(0, min(hairColors.count - 1, look.hairColor))]
        let outfit = outfits[max(0, min(outfits.count - 1, look.outfit))]
        switch ch {
        case "o", "e", "x", "N", "U": return 0x231A2E
        case "w": return 0xFFFFFF
        case "i": return 0x6D55B0
        case "m": return 0xE8718F
        case "r": return 0xF6B3C4
        case "s": return skin.0
        case "S": return skin.1
        case "c": return outfit.0
        case "C": return outfit.1
        case "t": return 0xFFD97D
        case "z": return 0xFFF4E0
        case "p": return 0x3A2E4A
        case "P": return 0x231A2E
        case "b": return 0x5F3B2C
        case "B": return 0x3A2418
        case "l": return 0x9A6440
        case "h": return hair.0
        case "H": return hair.1
        case "L": return hair.2
        case "q": return outfit.0
        case "Q": return outfit.1
        case "d": return 0x231A2E
        case "D": return 0xE8718F
        case "g": return 0xF4C24F
        case "G": return 0xFFF1A8
        case "f": return 0xE0525E
        case "F": return 0xA83A55
        case "k": return 0xE8718F
        case "y": return 0x9C97A8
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
