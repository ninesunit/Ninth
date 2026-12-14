import Foundation
import Compression
import PDFKit
import UIKit

/// Minimal ZIP reader (stored + deflate) for .docx / .pptx / .xlsx, built on Apple's
/// Compression framework (raw DEFLATE). Enough to pull out the XML parts.
struct ZipReader {
    let data: Data

    struct Entry { var name: String; var method: UInt16; var compressedSize: Int; var size: Int; var localOffset: Int }

    func entries() -> [Entry] {
        let bytes = [UInt8](data)
        guard bytes.count > 22 else { return [] }
        // End of central directory: search backwards for PK\x05\x06.
        var eocd = -1
        var i = bytes.count - 22
        while i >= max(0, bytes.count - 66_000) {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { return [] }
        let count = Int(u16(bytes, eocd + 10))
        var p = Int(u32(bytes, eocd + 16))
        var out: [Entry] = []
        for _ in 0..<count {
            guard p + 46 <= bytes.count, u32(bytes, p) == 0x0201_4B50 else { break }
            let method = u16(bytes, p + 10)
            let csize = Int(u32(bytes, p + 20)), size = Int(u32(bytes, p + 24))
            let nlen = Int(u16(bytes, p + 28)), xlen = Int(u16(bytes, p + 30)), clen = Int(u16(bytes, p + 32))
            let local = Int(u32(bytes, p + 42))
            guard p + 46 + nlen <= bytes.count else { break }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nlen)], as: UTF8.self)
            out.append(Entry(name: name, method: method, compressedSize: csize, size: size, localOffset: local))
            p += 46 + nlen + xlen + clen
        }
        return out
    }

    func read(_ entry: Entry) -> Data? {
        let bytes = [UInt8](data)
        let p = entry.localOffset
        guard p + 30 <= bytes.count, u32(bytes, p) == 0x0403_4B50 else { return nil }
        let start = p + 30 + Int(u16(bytes, p + 26)) + Int(u16(bytes, p + 28))
        guard start + entry.compressedSize <= bytes.count else { return nil }
        let raw = Data(bytes[start..<(start + entry.compressedSize)])
        switch entry.method {
        case 0: return raw
        case 8: return Self.inflate(raw, expected: entry.size)
        default: return nil
        }
    }

    func read(named name: String) -> Data? { entries().first { $0.name == name }.flatMap(read) }

    static func inflate(_ data: Data, expected: Int) -> Data? {
        let capacity = max(expected, data.count * 4) + 1024
        var out = Data(count: capacity)
        let n = out.withUnsafeMutableBytes { dst in
            data.withUnsafeBytes { src in
                compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, capacity,
                                          src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard n > 0 else { return nil }
        return out.prefix(n)
    }

    private func u16(_ b: [UInt8], _ i: Int) -> UInt16 { UInt16(b[i]) | UInt16(b[i + 1]) << 8 }
    private func u32(_ b: [UInt8], _ i: Int) -> UInt32 { UInt32(b[i]) | UInt32(b[i + 1]) << 8 | UInt32(b[i + 2]) << 16 | UInt32(b[i + 3]) << 24 }
}

/// Plain text out of the files uni hands out.
enum DocumentText {
    static let supported: Set<String> = ["pdf", "docx", "pptx", "xlsx", "txt", "md", "csv", "png", "jpg", "jpeg", "heic"]

    static func extract(from url: URL) async -> String? {
        let ext = url.pathExtension.lowercased()
        switch ext {
        case "pdf": return await pdfText(url)
        case "docx": return officeText(url, parts: { $0 == "word/document.xml" }, paragraphTag: "w:p", textTag: "w:t")
        case "pptx": return officeText(url, parts: { $0.hasPrefix("ppt/slides/slide") && $0.hasSuffix(".xml") }, paragraphTag: "a:p", textTag: "a:t")
        case "xlsx": return officeText(url, parts: { $0 == "xl/sharedStrings.xml" }, paragraphTag: "si", textTag: "t")
        case "txt", "md", "csv": return try? String(contentsOf: url, encoding: .utf8)
        case "png", "jpg", "jpeg", "heic":
            guard let image = UIImage(contentsOfFile: url.path) else { return nil }
            return await UniStore.recognizeLines(in: image).joined(separator: "\n")
        default: return nil
        }
    }

    static func pdfText(_ url: URL) async -> String? {
        guard let doc = PDFDocument(url: url) else { return nil }
        if let s = doc.string, s.trimmingCharacters(in: .whitespacesAndNewlines).count > 40 { return s }
        // Scanned PDF: OCR the first pages.
        var lines: [String] = []
        for i in 0..<min(doc.pageCount, 8) {
            guard let page = doc.page(at: i) else { continue }
            let img = page.thumbnail(of: CGSize(width: 1400, height: 1980), for: .mediaBox)
            lines += await UniStore.recognizeLines(in: img)
        }
        return lines.isEmpty ? nil : lines.joined(separator: "\n")
    }

    static func officeText(_ url: URL, parts: (String) -> Bool, paragraphTag: String, textTag: String) -> String? {
        guard let data = try? Data(contentsOf: url, options: .mappedIfSafe) else { return nil }
        let zip = ZipReader(data: data)
        let names = zip.entries().filter { parts($0.name) }.sorted { naturalLess($0.name, $1.name) }
        var out: [String] = []
        for e in names {
            guard let xml = zip.read(e).map({ String(decoding: $0, as: UTF8.self) }) else { continue }
            out.append(xmlText(xml, paragraphTag: paragraphTag, textTag: textTag))
        }
        let text = out.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// Joins the text runs of each paragraph; one paragraph per line.
    static func xmlText(_ xml: String, paragraphTag: String, textTag: String) -> String {
        let paragraphs = xml.components(separatedBy: "</\(paragraphTag)>")
        let runPattern = "<\(NSRegularExpression.escapedPattern(for: textTag))(?:\\s[^>]*)?>([^<]*)</\(NSRegularExpression.escapedPattern(for: textTag))>"
        guard let re = try? NSRegularExpression(pattern: runPattern) else { return "" }
        return paragraphs.compactMap { p in
            let runs = re.matches(in: p, range: NSRange(p.startIndex..., in: p)).compactMap { Range($0.range(at: 1), in: p).map { String(p[$0]) } }
            let line = decodeEntities(runs.joined())
            return line.trimmingCharacters(in: .whitespaces).isEmpty ? nil : line
        }.joined(separator: "\n")
    }

    static func decodeEntities(_ s: String) -> String {
        s.replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&quot;", with: "\"").replacingOccurrences(of: "&apos;", with: "'")
    }

    static func naturalLess(_ a: String, _ b: String) -> Bool { a.compare(b, options: .numeric) == .orderedAscending }
}
