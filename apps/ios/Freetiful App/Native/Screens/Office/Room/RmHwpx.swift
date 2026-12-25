import Compression
import Foundation

/// 한글 문서(hwpx)에서 글과 표만 읽는다 — 시스템 미리보기가 그리지 못하는 형식(웹 file-preview.ts 의 parseHwpx)
enum RmHwpx {
    struct Cell { var text: String; var span: Int }
    enum Block { case text(String), table([[Cell]]) }
    private static let most = 3000

    static func read(_ data: Data) -> (blocks: [Block], more: Bool)? {
        guard let zip = RmZip(data) else { return nil }
        let parts = zip.names.compactMap { name in name.firstMatch(of: /^Contents\/section(\d+)\.xml$/.ignoresCase()).map { (name, Int($0.1) ?? 0) } }.sorted { $0.1 < $1.1 }
        guard !parts.isEmpty else { return nil }
        let reader = Reader(most)
        for (name, _) in parts {
            guard let xml = zip.read(name) else { return nil }
            let p = XMLParser(data: xml)
            p.shouldProcessNamespaces = true
            p.shouldResolveExternalEntities = false
            p.delegate = reader
            if !p.parse(), !reader.full { return nil }
            if reader.full { break }
        }
        var blocks = reader.blocks
        while case .text(let t)? = blocks.last, t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { blocks.removeLast() }
        return (blocks, reader.full)
    }

    /// p = 문단, t = 글, tbl > tr > tc = 표. 표 안의 표는 바깥 칸의 글로 들어간다
    private final class Reader: NSObject, XMLParserDelegate {
        private(set) var blocks: [Block] = []
        private(set) var full = false
        private let most: Int
        private var paras = 0, tables = 0, inText = false
        private var own = "", hadTable = false, waiting: [[[Cell]]] = []
        private var rows: [[Cell]] = [], cell = Cell(text: "", span: 1), cellParas = 0
        init(_ most: Int) { self.most = most }

        func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes a: [String: String]) {
            switch name {
            case "p":
                paras += 1
                if tables > 0 { if cellParas > 0 { cell.text += "\n" }; cellParas += 1 } else if paras == 1 { own = ""; waiting = []; hadTable = false }
            case "tbl":
                tables += 1
                if tables == 1 { rows = []; hadTable = true }
            case "tr" where tables == 1: rows.append([])
            case "tc" where tables == 1: cell = Cell(text: "", span: 1); cellParas = 0
            case "cellSpan" where tables == 1: cell.span = max(1, min(40, Int(a["colSpan"] ?? "") ?? 1))
            case "t": inText = true
            case "lineBreak": add("\n")
            case "tab": add("\t")
            default: break
            }
        }
        func parser(_ parser: XMLParser, foundCharacters s: String) { if inText { add(s) } }
        private func add(_ s: String) { if tables > 0 { cell.text += s } else if paras > 0 { own += s } }
        func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
            switch name {
            case "t": inText = false
            case "tc" where tables == 1: if !rows.isEmpty, rows[rows.count - 1].count < 40 { rows[rows.count - 1].append(cell) }
            case "tbl":
                if tables == 1, rows.contains(where: { !$0.isEmpty }) { waiting.append(Array(rows.prefix(500))) }
                tables -= 1
            case "p":
                paras -= 1
                guard paras == 0 else { return }
                if !own.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !hadTable { blocks.append(.text(own)) }
                blocks += waiting.map(Block.table)
                if blocks.count >= most { full = true; parser.abortParsing() }
            default: break
            }
        }
    }
}

/// 압축 파일 속 한 파일 꺼내기(저장 · deflate) — 풀린 크기를 막아 둔다
struct RmZip {
    private struct Entry { let method: Int, packed: Int, size: Int, at: Int }
    private let data: Data
    private var entries: [String: Entry] = [:]
    var names: [String] { Array(entries.keys) }
    private static let most = 40 << 20

    init?(_ raw: Data) {
        data = Data(raw)
        guard data.count > 22 else { return nil }
        // 끝에서부터 목차 자리 찾기
        var end = data.count - 22
        let stop = max(0, data.count - 22 - 65_535)
        while end >= stop, u32(end) != 0x0605_4B50 { end -= 1 }
        guard end >= stop else { return nil }
        var at = u32(end + 16)
        for _ in 0..<u16(end + 10) {
            guard at + 46 <= data.count, u32(at) == 0x0201_4B50 else { break }
            let n = u16(at + 28), extra = u16(at + 30), note = u16(at + 32)
            guard at + 46 + n <= data.count else { break }
            let name = String(decoding: data[(at + 46)..<(at + 46 + n)], as: UTF8.self)
            entries[name] = Entry(method: u16(at + 10), packed: u32(at + 20), size: u32(at + 24), at: u32(at + 42))
            at += 46 + n + extra + note
        }
        guard !entries.isEmpty else { return nil }
    }
    private func u16(_ i: Int) -> Int { i + 2 <= data.count ? Int(data[i]) | Int(data[i + 1]) << 8 : 0 }
    private func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }

    func read(_ name: String) -> Data? {
        guard let e = entries[name], e.size <= Self.most, u32(e.at) == 0x0403_4B50 else { return nil }
        let from = e.at + 30 + u16(e.at + 26) + u16(e.at + 28)
        guard from + e.packed <= data.count else { return nil }
        let body = data[from..<(from + e.packed)]
        if e.method == 0 { return Data(body) }
        guard e.method == 8, e.size > 0 else { return nil }
        var out = Data(count: e.size)
        let n = out.withUnsafeMutableBytes { dst in
            body.withUnsafeBytes { src in
                compression_decode_buffer(dst.bindMemory(to: UInt8.self).baseAddress!, e.size, src.bindMemory(to: UInt8.self).baseAddress!, body.count, nil, COMPRESSION_ZLIB)
            }
        }
        return n == e.size ? out : nil
    }
}
