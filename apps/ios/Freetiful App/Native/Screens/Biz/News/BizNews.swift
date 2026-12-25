import SwiftUI
import UIKit

/// 비즈 뉴스 기사(웹 lib/biz/news.ts) — tools/ios/gen-biz-pages.cjs 가 뽑아 둔 데이터 에셋에서 읽는다
@MainActor
enum BizNews {
    struct Art: Decodable { let src: String, bg: UInt32, at: [Double], veil: [Double]?, ratio: Double?, caption: BizText?, description: BizText? }
    /// 본문 속 사진 · 영상(poster 가 있으면 영상)
    struct Media: Decodable, Identifiable {
        let src: String, caption: BizText, description: BizText?, ratio: Double, poster: String?
        var id: String { src }
    }
    struct Source: Decodable, Identifiable {
        let title: BizText, href: String, note: BizText?
        var id: String { href }
    }
    struct Link: Decodable { let label: BizText, href: String }
    struct Tag: Decodable, Identifiable { let id: String, label: BizText }
    struct Item: Decodable, Identifiable {
        let id: String, date: String, tag: String, title: BizText, lead: BizText
        let points: [BizText]?, body: BizText?, image: Art, photos: [Media]?, videos: [Media]?
        let sources: [Source]?, sourceNote: BizText?, video: String?, cta: Link?, milestone: BizText?
        @MainActor var tagName: String { BizNews.tags.first { $0.id == tag }?.label.now ?? "" }
        var anchor: UnitPoint { UnitPoint(x: image.at[0], y: image.at[1]) }
        var cardArt: FTNewsArt {
            var art = FTNewsArt(src: image.src, bg: image.bg, position: anchor)
            if let veil = image.veil { art.veilMid = veil[0]; art.veilEnd = veil[1] }
            return art
        }
    }
    private struct File: Decodable { let tags: [Tag], items: [Item] }
    private static let file: File = {
        guard let data = NSDataAsset(name: "bizp-news")?.data, let file = try? JSONDecoder().decode(File.self, from: data) else { return File(tags: [], items: []) }
        return file
    }()
    static var tags: [Tag] { file.tags }
    /// 최신순
    static var items: [Item] { file.items }
    static func item(_ id: String) -> Item? { items.first { $0.id == id } }
    /// 연혁 기사 — 오래된 순
    static var milestones: [Item] { items.filter { $0.milestone != nil }.reversed() }

    /// 고른 칩 — 다른 화면에 갔다 와도 그대로(앱을 다시 켜면 전체)
    static var filter = "all"
    /// `/biz/news#기사id` 로 들어왔을 때 — 목록이 보이면 이 기사를 연다
    static var pending: String?
    static func open(from path: String) {
        guard let hash = path.split(separator: "#", maxSplits: 1).dropFirst().first else { return }
        let id = String(hash).removingPercentEncoding ?? String(hash)
        if item(id) != nil { pending = id }
    }
}
