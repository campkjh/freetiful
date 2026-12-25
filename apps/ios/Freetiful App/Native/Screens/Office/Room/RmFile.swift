import SwiftUI

/// 파일을 무엇으로 열까 — 종류 판정은 OtFileKind(웹 file-kind.ts), 여기는 아이폰에서 여는 길만
enum RmFile {
    /// 아이폰 미리보기(QuickLook)는 옛 오피스 · iWork 도 그린다 — 웹은 못 그려 안내만 하던 것
    private static let office: Set = ["xls", "ppt", "pps", "doc", "key", "numbers", "pages", "rtf"]
    static func quickLook(_ name: String, _ mime: String) -> Bool {
        switch OtFileKind(name: name, mime: mime) { case .pdf, .xlsx, .pptx, .docx: true; default: office.contains(OtFileKind.ext(name)) }
    }

    private static let activeExt: Set = ["html", "htm", "svg", "svgz", "xml", "xhtml", "js", "mjs"]
    private static let activeMime = #/^(text\/html|application\/xhtml\+xml|image\/svg\+xml|text\/xml|application\/xml|[a-z]+\/[\w.+-]*\+xml|text\/javascript|application\/(x-)?javascript|application\/ecmascript|text\/ecmascript|multipart\/)/#
    /// '사파리에서 크게 보기' 주소 — 스크립트가 도는 꼴은 늘 받기 주소, 사파리가 그리는 것은 바로 보기(서버가 안전하다고 한 때만), 나머지는 받기
    static func external(_ name: String, _ mime: String, inline: String?, download: String?, safe: Bool) -> String? {
        let e = OtFileKind.ext(name), bare = mime.split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces).lowercased() } ?? ""
        if activeExt.contains(e) || bare.firstMatch(of: activeMime) != nil { return download }
        let shows = switch OtFileKind(name: name, mime: mime) {
        case .card, .hwpx: ["xls", "ppt", "doc", "key", "numbers", "pages"].contains(e)
        default: true
        }
        let open = safe ? inline : nil
        return (shows ? open : nil) ?? download ?? open
    }
}
