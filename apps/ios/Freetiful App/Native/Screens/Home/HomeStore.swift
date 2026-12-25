import Observation
import SwiftUI

struct HomePartnerSection: Identifiable, Equatable {
    let category: String
    let items: [FTPartner]
    var id: String { category }
}

/// 홈이 보여 줄 값과 고르는 규칙 — 웹 (main)/main/page.tsx 와 같다
@MainActor
@Observable
final class HomeStore {
    static let shared = HomeStore()

    let pros = FTResource<[FTPro]>("home.pros.v1", fetch: {
        try await FTAPI.get("/discovery/pros", ["limit": 41, "sort": "reviews", "withTotal": false, "realtime": true], fresh: true)
    }, map: FTPro.list)

    /// 웹이 다듬어 준 웨딩파트너 섹션(분류마다 8곳까지)
    let partners = FTResource<[HomePartnerSection]>("home.partners.v1", fetch: {
        try await FTAPI.get("/api/app/partners", ["view": "home"])
    }, map: { j in
        j.sections.arr.map { s in HomePartnerSection(category: s.category.str, items: s["items"].arr.map(FTPartner.init).filter { !$0.images.isEmpty }) }.filter { !$0.items.isEmpty }
    })

    /// BEST 결혼식 사회자 — 어드민 랭킹 먼저, 나머지는 평점순(리뷰 3개 이상 먼저)
    private(set) var best: [FTPro] = []
    private(set) var more: [FTPro] = []
    private(set) var event: [FTPro] = []
    @ObservationIgnored private let seed = UUID().uuidString
    /// 손가락이 스크롤 중인가(안내 창이 끼어들지 않게)
    @ObservationIgnored var isTouching = false

    private init() { arrange() }

    func load(force: Bool = false) async {
        let partners = partners
        let extra = Task { @MainActor in await partners.load(force: force, fresh: 300) }
        await pros.load(force: force)
        arrange()
        await extra.value
    }

    private func arrange() {
        let all = (pros.value ?? []).sorted { ($0.career, $1.name) > ($1.career, $0.name) }
        guard !all.isEmpty else { return }

        let wedding = all.filter { p in p.categories.isEmpty || p.categories.contains { $0.contains("결혼식") || $0.contains("사회자") || $0.lowercased().contains("mc") } }
        let base = wedding.isEmpty ? all : wedding
        let byRating: (FTPro, FTPro) -> Bool = { ($0.rating, $0.reviews) > ($1.rating, $1.reviews) }
        let ranked = base.filter { $0.rankOrder != nil }.sorted { ($0.rankOrder ?? 0) < ($1.rankOrder ?? 0) }
        let free = base.filter { $0.rankOrder == nil }
        let nextBest = ranked + free.filter { $0.reviews >= 3 }.sorted(by: byRating) + free.filter { $0.reviews < 3 }.sorted(by: byRating)

        func has(_ p: FTPro, _ words: [String]) -> Bool {
            (p.tags + p.categories).contains { word in words.contains { word.localizedCaseInsensitiveContains($0) } }
        }
        func first(_ words: [String], enough: Int) -> [FTPro] {
            let hit = all.filter { has($0, words) }
            return hit.count >= enough ? hit : hit + all.filter { !has($0, words) }
        }
        let nextMore = shuffled(first(["결혼식"], enough: 12), seed)
        let nextEvent = shuffled(first(["행사", "기업", "컨퍼런스", "컨벤션", "쇼호스트", "event"], enough: .max), seed + ":event")
        if best != nextBest { best = nextBest }
        if more != nextMore { more = nextMore }
        if event != nextEvent { event = nextEvent }
    }

    /// 켜져 있는 동안 순서가 흔들리지 않는 섞기(FNV-1a)
    private func shuffled(_ list: [FTPro], _ seed: String) -> [FTPro] {
        func hash(_ text: String) -> UInt32 { text.utf16.reduce(2_166_136_261) { ($0 ^ UInt32($1)) &* 16_777_619 } }
        return list.map { ($0, hash("\(seed):\($0.id):\($0.name)")) }.sorted { $0.1 < $1.1 }.map(\.0)
    }
}

/// 홈 위 네 칸
enum HomeTab: Int, CaseIterable, Identifiable, Hashable {
    case all, male, female, foreign
    var id: Int { rawValue }
    var title: String {
        switch self { case .all: "전체"; case .male: "남성사회자"; case .female: "여성사회자"; case .foreign: "외국어사회자" }
    }
    func pick(_ list: [FTPro]) -> [FTPro] {
        switch self {
        case .all: list
        case .male: list.filter { $0.isGender(true) }
        case .female: list.filter { $0.isGender(false) }
        case .foreign: list.filter { !$0.languages.isEmpty }
        }
    }
}
