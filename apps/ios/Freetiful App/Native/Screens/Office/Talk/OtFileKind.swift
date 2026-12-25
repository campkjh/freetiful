import SwiftUI

/// 파일 종류 — 표지(색 + 짧은 글자) · 종류 이름 · 미리보기를 못 하는 까닭(웹 lib/office-chat/file-kind.ts)
enum OtFileKind: String {
    case image, video, audio, text, csv, pdf, xlsx, pptx, docx, hwpx, card

    static func ext(_ name: String) -> String {
        guard let dot = name.lastIndex(of: ".") else { return "" }
        let e = name[name.index(after: dot)...].trimmingCharacters(in: .whitespaces).lowercased()
        return (1...8).contains(e.count) && e.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } ? e : ""
    }
    private static let texts: Set<String> = ["txt", "json", "md", "markdown", "log", "xml", "yml", "yaml", "ini", "conf", "cfg", "sql", "js", "mjs", "ts", "tsx", "jsx", "css",
                                             "html", "htm", "py", "java", "kt", "swift", "sh", "srt", "vtt", "env", "toml", "rtf", "svgz"]
    private static let zips: Set<String> = ["zip", "7z", "rar", "tar", "gz", "alz", "egg"]

    init(name: String, mime: String = "") {
        let e = Self.ext(name), m = mime.lowercased()
        self = switch e {
        case "pdf": .pdf
        case _ where m == "application/pdf": .pdf
        case "xlsx", "xlsm", "xltx", "xltm": .xlsx
        case "pptx", "pptm", "ppsx", "ppsm", "potx": .pptx
        case "docx", "docm", "dotx": .docx
        case "hwpx": .hwpx
        case "csv", "tsv": .csv
        case _ where m == "text/csv": .csv
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "heif", "bmp", "avif", "ico": .image
        case "mp4", "mov", "m4v", "webm": .video
        case "m4a", "mp3", "wav", "aac", "ogg", "oga", "opus", "flac", "caf": .audio
        case _ where Self.texts.contains(e): .text
        case "": m.hasPrefix("image/") ? .image : m.hasPrefix("video/") ? .video : m.hasPrefix("audio/") ? .audio : m.hasPrefix("text/") || m == "application/json" ? .text : .card
        default: .card
        }
    }

    struct Badge: Hashable { var text: String; var hex: UInt32; var color: Color { Color(ft: hex) } }
    static func badge(_ name: String, _ mime: String = "") -> Badge {
        let e = ext(name), k = OtFileKind(name: name, mime: mime), short = !e.isEmpty && e.count <= 4 ? e.uppercased() : nil
        if k == .pdf { return Badge(text: "PDF", hex: 0xF04452) }
        if k == .xlsx || ["xls", "csv", "tsv", "numbers"].contains(e) { return Badge(text: e == "csv" || e == "tsv" ? e.uppercased() : "XLS", hex: 0x1F9D55) }
        if k == .pptx || ["ppt", "pps", "key"].contains(e) { return Badge(text: e == "key" ? "KEY" : "PPT", hex: 0xF06A2B) }
        if k == .docx || ["doc", "pages", "rtf"].contains(e) { return Badge(text: "DOC", hex: 0x2F6FE4) }
        if k == .hwpx || e == "hwp" { return Badge(text: "HWP", hex: 0x1E9BD7) }
        if zips.contains(e) { return Badge(text: "ZIP", hex: 0x9A7B4F) }
        switch k {
        case .video: return Badge(text: "MOV", hex: 0x7C5CFF)
        case .audio: return Badge(text: "AUD", hex: 0xE64980)
        case .image: return Badge(text: "IMG", hex: 0x14B87A)
        case .text: return Badge(text: short ?? "TXT", hex: 0x6B7684)
        default: return Badge(text: short ?? "FILE", hex: 0x8B95A1)
        }
    }
    static func label(_ name: String, _ mime: String = "") -> String {
        let e = ext(name)
        switch OtFileKind(name: name, mime: mime) {
        case .pdf: return "PDF 문서"
        case .xlsx: return "Excel 통합 문서"
        case .pptx: return "PowerPoint 프레젠테이션"
        case .docx: return "Word 문서"
        case .hwpx: return "한글 문서"
        case .csv: return e == "tsv" ? "TSV 표" : "CSV 표"
        case .image: return "이미지"
        case .video: return "동영상"
        case .audio: return "음성 파일"
        case .text: return "텍스트"
        case .card:
            if e == "xls" { return "Excel 97-2003 통합 문서" }
            if e == "ppt" { return "PowerPoint 97-2003 프레젠테이션" }
            if e == "doc" { return "Word 97-2003 문서" }
            if e == "hwp" { return "한글 문서" }
            if zips.contains(e) { return "압축 파일" }
            return e.isEmpty ? "파일" : e.uppercased() + " 파일"
        }
    }
    /// 미리보기를 못 하는 까닭
    static func unsupported(_ name: String) -> String {
        let e = ext(name)
        if e == "xls" { return "옛 엑셀 형식(.xls)은 미리보기를 지원하지 않아요" }
        if e == "ppt" || e == "pps" { return "옛 파워포인트 형식(.ppt)은 미리보기를 지원하지 않아요" }
        if e == "doc" { return "옛 워드 형식(.doc)은 미리보기를 지원하지 않아요" }
        if e == "hwp" { return "한글(.hwp) 파일은 미리보기를 지원하지 않아요" }
        if e == "svg" || e == "svgz" { return "그림(SVG) 파일은 미리보기를 지원하지 않아요" }
        if zips.contains(e) { return "압축 파일은 미리보기를 지원하지 않아요" }
        return "이 형식은 미리보기를 지원하지 않아요"
    }
}
