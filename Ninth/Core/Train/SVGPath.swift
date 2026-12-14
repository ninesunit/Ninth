import CoreGraphics
import SwiftUI

/// Minimal SVG path-data parser (M L H V C S Q T A Z, absolute + relative) → SwiftUI Path.
/// Arcs are drawn as straight segments to their end point (they're tiny in the anatomy art).
enum SVGPath {
    static func parse(_ d: String) -> Path {
        var path = Path()
        let chars = Array(d.utf8)
        var i = 0
        var cmd: UInt8 = 0
        var cur = CGPoint.zero, start = CGPoint.zero
        var lastCtrl: CGPoint?
        var lastCmd: UInt8 = 0

        func isCmd(_ c: UInt8) -> Bool { (c >= 65 && c <= 90 || c >= 97 && c <= 122) && c != 101 && c != 69 }
        func skipSep() { while i < chars.count, chars[i] == 32 || chars[i] == 44 || chars[i] == 10 || chars[i] == 9 || chars[i] == 13 { i += 1 } }
        func number() -> CGFloat? {
            skipSep()
            guard i < chars.count else { return nil }
            let s = i
            if chars[i] == 43 || chars[i] == 45 { i += 1 }
            var dot = false, digits = false
            while i < chars.count {
                let c = chars[i]
                if c >= 48 && c <= 57 { digits = true; i += 1 }
                else if c == 46 && !dot { dot = true; i += 1 }
                else if (c == 101 || c == 69) && digits {
                    i += 1
                    if i < chars.count, chars[i] == 43 || chars[i] == 45 { i += 1 }
                } else { break }
            }
            guard digits, let v = Double(String(decoding: chars[s..<i], as: UTF8.self)) else { i = s; return nil }
            return CGFloat(v)
        }
        func flag() -> CGFloat? {   // arc flags may be packed: "012.89"
            skipSep()
            guard i < chars.count, chars[i] == 48 || chars[i] == 49 else { return number() }
            let v = CGFloat(chars[i] - 48); i += 1
            return v
        }

        while i < chars.count {
            skipSep()
            guard i < chars.count else { break }
            if isCmd(chars[i]) { cmd = chars[i]; i += 1 }
            let rel = cmd >= 97
            let upper = rel ? cmd - 32 : cmd
            func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { rel ? CGPoint(x: cur.x + x, y: cur.y + y) : CGPoint(x: x, y: y) }
            switch upper {
            case 77: // M
                guard let x = number(), let y = number() else { i += 1; continue }
                cur = pt(x, y); start = cur; path.move(to: cur)
                cmd = rel ? 108 : 76   // subsequent pairs are line-tos
                lastCtrl = nil
            case 76: // L
                guard let x = number(), let y = number() else { i += 1; continue }
                cur = pt(x, y); path.addLine(to: cur); lastCtrl = nil
            case 72: // H
                guard let x = number() else { i += 1; continue }
                cur = CGPoint(x: rel ? cur.x + x : x, y: cur.y); path.addLine(to: cur); lastCtrl = nil
            case 86: // V
                guard let y = number() else { i += 1; continue }
                cur = CGPoint(x: cur.x, y: rel ? cur.y + y : y); path.addLine(to: cur); lastCtrl = nil
            case 67: // C
                guard let x1 = number(), let y1 = number(), let x2 = number(), let y2 = number(), let x = number(), let y = number() else { i += 1; continue }
                let c1 = pt(x1, y1), c2 = pt(x2, y2), e = pt(x, y)
                path.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtrl = c2
            case 83: // S
                guard let x2 = number(), let y2 = number(), let x = number(), let y = number() else { i += 1; continue }
                let c1 = (lastCmd == 67 || lastCmd == 83) ? CGPoint(x: 2 * cur.x - (lastCtrl?.x ?? cur.x), y: 2 * cur.y - (lastCtrl?.y ?? cur.y)) : cur
                let c2 = pt(x2, y2), e = pt(x, y)
                path.addCurve(to: e, control1: c1, control2: c2); cur = e; lastCtrl = c2
            case 81: // Q
                guard let x1 = number(), let y1 = number(), let x = number(), let y = number() else { i += 1; continue }
                let c = pt(x1, y1), e = pt(x, y)
                path.addQuadCurve(to: e, control: c); cur = e; lastCtrl = c
            case 84: // T
                guard let x = number(), let y = number() else { i += 1; continue }
                let c = (lastCmd == 81 || lastCmd == 84) ? CGPoint(x: 2 * cur.x - (lastCtrl?.x ?? cur.x), y: 2 * cur.y - (lastCtrl?.y ?? cur.y)) : cur
                let e = pt(x, y)
                path.addQuadCurve(to: e, control: c); cur = e; lastCtrl = c
            case 65: // A
                guard number() != nil, number() != nil, number() != nil, flag() != nil, flag() != nil, let x = number(), let y = number() else { i += 1; continue }
                cur = pt(x, y); path.addLine(to: cur); lastCtrl = nil
            case 90: // Z
                path.closeSubpath(); cur = start; lastCtrl = nil
                cmd = 0   // a number after Z without a command letter is junk: skip it
            default:
                i += 1
            }
            lastCmd = upper
        }
        return path
    }
}
