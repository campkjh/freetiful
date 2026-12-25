import Observation
import SwiftUI

/// 웨딩파트너 목록 — 분류마다 24개씩 이어 받는다. 첫 쪽은 기억해 두고 다시 열 때 바로 보인다
@MainActor
@Observable
final class PartnerStore {
    static let shared = PartnerStore()
    static let all = "전체"
    static let categories = [all] + FTPartnerKind.all
    private static let size = 24

    struct List { var items: [FTPartner]; var total: Int; var page = 1 }
    private(set) var lists: [String: List] = [:]
    private(set) var errors: [String: String] = [:]
    /// 이어 받는 중인 분류
    private(set) var loadingMore: Set<String> = []
    private(set) var banners: [PartnerBanner] = FTCache.shared.read("partner.banners").map { PartnerBanner.list($0.j) } ?? []
    @ObservationIgnored private var loadedAt: [String: Date] = [:]

    func list(_ category: String) -> List? { lists[category] }
    func hasMore(_ category: String) -> Bool { lists[category].map { $0.total > $0.items.count } ?? false }

    /// 기억해 둔 첫 쪽을 먼저 놓는다(그리기 전에 부른다)
    func warm(_ category: String) {
        guard lists[category] == nil, let hit = FTCache.shared.read("partners." + category) else { return }
        lists[category] = Self.first(hit.j)
    }

    func load(_ category: String, fresh: TimeInterval = 60) async {
        warm(category)
        if let at = loadedAt[category], Date().timeIntervalSince(at) < fresh { return }
        do {
            let j = try await fetch(category, 1)
            let next = Self.first(j)
            // 이미 여러 쪽을 이어 받은 자리면 앞쪽만 새 값으로 바꾸고 뒤는 그대로 둔다(보던 자리가 튀지 않게)
            if var now = lists[category], now.page > 1 {
                let ids = Set(next.items.map(\.id))
                now.items = next.items + now.items.dropFirst(next.items.count).filter { !ids.contains($0.id) }
                now.total = next.total
                lists[category] = now
            } else { lists[category] = next }
            errors[category] = nil
            loadedAt[category] = Date()
            FTCache.shared.write("partners." + category, j)
        } catch { if let text = error.ftMessage, lists[category] == nil { errors[category] = text } }
    }

    func more(_ category: String) async {
        guard let now = lists[category], now.total > now.items.count, !loadingMore.contains(category) else { return }
        loadingMore.insert(category)
        defer { loadingMore.remove(category) }
        do {
            let j = try await fetch(category, now.page + 1)
            guard var list = lists[category], list.page == now.page else { return }
            let have = Set(list.items.map(\.id))
            let items = j["items"].arr.map(FTPartner.init).filter { !have.contains($0.id) && !$0.images.isEmpty }
            list.items += items
            list.page += 1
            // 마지막 쪽을 지나면 받은 만큼을 전체로 — 걸러진 업체 때문에 끝없이 다시 묻지 않게
            list.total = j["items"].arr.isEmpty ? list.items.count : max(j.total.int, 0)
            lists[category] = list
        } catch { if error.ftMessage != nil { FTToast.show("목록을 더 불러오지 못했습니다", error: true); stop(category) } }
    }
    /// 못 받은 뒤 저절로 다시 묻기를 멈춘다(당겨서 새로고침하면 다시)
    private func stop(_ category: String) { lists[category]?.total = lists[category]?.items.count ?? 0; loadedAt[category] = nil }

    func loadBanners() async {
        guard let j = try? await FTAPI.get("/banners", ["placement": "businesses"]) else { return }
        FTCache.shared.write("partner.banners", j)
        let next = PartnerBanner.list(j)
        if next != banners { withAnimation(.ftOut(0.4)) { banners = next } }
    }

    private func fetch(_ category: String, _ page: Int) async throws -> J {
        try await FTAPI.send("GET", "/api/app/partners", query: ["category": category == Self.all ? nil : category, "page": page, "limit": Self.size], auth: false)
    }
    private static func first(_ j: J) -> List {
        let items = j["items"].arr.map(FTPartner.init).filter { !$0.images.isEmpty }
        return List(items: items, total: max(j.total.int, items.count))
    }
}

/// 어드민이 거는 목록 배너(1170×300)
struct PartnerBanner: Identifiable, Equatable {
    let id: String
    let title: String
    let subtitle: String
    let image: String?
    let link: String?
    let color: Color
    init(_ j: J) {
        id = j.id.str; title = j.title.str; subtitle = j.subtitle.str; image = j.imageUrl.text; link = j.linkUrl.text
        color = UInt32(j.bgColor.str.replacingOccurrences(of: "#", with: ""), radix: 16).map { Color(ft: $0) } ?? Color(ft: 0x2B313D)
    }
    static func list(_ j: J) -> [PartnerBanner] { j.arr.filter { $0.placement.str == "businesses" }.map(PartnerBanner.init) }
}

/// 목록 조건 — 받아 둔 업체 안에서 거른다(웹과 같은 규칙)
struct PartnerFilter: Equatable {
    enum Sort: String, CaseIterable, Identifiable {
        case popular, name, recent
        var id: Self { self }
        var title: String { switch self { case .popular: "추천순"; case .name: "이름순"; case .recent: "최근 등록순" } }
        var icon: String { switch self { case .popular: "icon-toss-medal-check"; case .name: "icon-toss-list"; case .recent: "icon-toss-clock" } }
    }
    struct Group: Identifiable { var id: String { title }; let title: String; let options: [String] }

    static let regions = ["전국", "경기", "서울", "부산", "인천", "대구", "충남/세종"]
    static let groups: [Group] = [
        Group(title: "지역 (시/도)", options: ["서울", "경기", "인천", "부산", "경남", "경북", "대구", "충남", "전북", "충북", "전남", "강원", "제주", "세종"]),
        Group(title: "지역 (시/군/구)", options: ["강남구", "영등포구", "중구", "서초구", "강서구", "송파구", "구로구", "마포구", "용산구", "종로구", "성동구", "광진구"]),
        Group(title: "홀타입", options: ["일반", "컨벤션", "호텔", "하우스", "레스토랑", "한옥", "교회/성당", "게스트하우스", "야외"]),
        Group(title: "홀컨셉", options: ["채플", "스몰", "야외/가든", "전통혼례"]),
        Group(title: "식사메뉴", options: ["뷔페", "양식", "한식", "중식", "퓨전"]),
        Group(title: "식대", options: ["3만9천원이하", "4만원~4만9천원", "5만원~5만9천원", "6만원~6만9천원", "7만원이상"]),
        Group(title: "보증인원", options: ["49명이하", "50~99명", "100~199명", "200~299명", "300~499명", "500명이상"]),
        Group(title: "홀사용시간", options: ["60분이하", "70~90분", "100~120분", "130~180분", "240분이상"]),
        Group(title: "예식형태", options: ["분리예식", "동시예식"]),
        Group(title: "노선별", options: ["1호선", "2호선", "3호선", "4호선", "5호선", "6호선", "7호선", "8호선", "9호선", "경의중앙선", "분당선", "신분당선"]),
        Group(title: "추천포인트", options: ["이벤트", "잔여타임", "긴버진로드", "높은천고", "역세권", "어두운홀", "신축홀", "단독홀", "주차편리"]),
    ]

    var sort: Sort = .popular
    var region = "전국"
    /// '묶음|값' — 같은 말('서울')이 다른 묶음에 있어도 따로 켜진다
    var picked: Set<String> = []
    var text = ""

    var isEmpty: Bool { region == "전국" && picked.isEmpty && text.trimmingCharacters(in: .whitespaces).isEmpty }
    /// 시트에서 바꾼 것의 수(정렬은 빼고)
    var count: Int { picked.count + (region == "전국" ? 0 : 1) }

    func apply(_ all: [FTPartner]) -> [FTPartner] {
        let query = text.trimmingCharacters(in: .whitespaces).lowercased()
        let words = picked.compactMap { $0.split(separator: "|", maxSplits: 1).last.map(String.init) }
        let list = isEmpty ? all : all.filter { p in
            if region != "전국", !p.location.contains(region) { return false }
            let target = "\(p.name) \(p.location) \(p.categories.joined(separator: " ")) \(p.tags.joined(separator: " "))"
            if !words.isEmpty, !words.contains(where: target.contains) { return false }
            return query.isEmpty || target.lowercased().contains(query)
        }
        // 받은 차례가 곧 순위다
        switch sort {
        case .popular: return list.filter(\.isPopular) + list.filter { !$0.isPopular }
        case .name: return list.sorted { $0.name.compare($1.name, options: [], range: nil, locale: Locale(identifier: "ko_KR")) == .orderedAscending }
        case .recent: return list.reversed()
        }
    }
}
