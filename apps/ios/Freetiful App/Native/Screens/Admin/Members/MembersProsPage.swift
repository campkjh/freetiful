import SwiftUI

/// 사회자 — 상태 · 프라임 · 등록한 날로 거르고, 줄을 누르면 프로필 요약과 보이기 스위치.
/// 프라임 사회자 = 퀵매칭 첫 화면에 지정한 사회자
struct MbProsPage: View {
    @State private var pros = MbPros()
    @State private var status: String
    @State private var prime: Bool
    @State private var range: AdRange
    @State private var query: String
    @Environment(\.ftNav) private var nav
    private let opening: String

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all"))
        _prime = State(initialValue: open["prime"] == "1")
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        opening = open["open"]
    }

    private var filters: AdAPI.Query {
        ["search": query.isEmpty ? nil : query, "status": status == "all" ? nil : status, "quickMatch": prime ? "1" : nil,
         "startDate": range.from.isEmpty ? nil : range.from, "endDate": range.to.isEmpty ? nil : range.to]
    }
    private var empty: String {
        !query.isEmpty ? "‘\(query)’에 맞는 사회자가 없어요" : prime ? "프라임 사회자가 없어요" : status == "pending" ? "승인을 기다리는 사회자가 없어요" : "여기에 맞는 사회자가 없어요"
    }

    var body: some View {
        let filters = filters, prime = prime
        AdListPage("사회자 관리", list: pros.list, key: [status, prime ? "1" : "", range.from, range.to, query].joined(separator: "|"),
                   fetch: { page, limit in try await pros.page(filters.merging(["page": page, "limit": limit]) { a, _ in a }, prime: prime) },
                   unit: "명", search: ("이름 · 이메일 · 연락처", $query), open: opening,
                   menu: [FTMenuItem("엑셀로 내려받기", symbol: "square.and.arrow.down") { Task { await excel() } }], empty: empty, cols: AdLook.desk ? MembersCols.pros(pros) { nav.push("/admin/pros/\($0)/edit") } : []) {
            AdFilterBar {
                AdMenuChip("상태", $status, [("all", "전체")] + MbText.proStates.map { ($0.0, $0.1) })
                AdToggleChip(pros.primeCount.map { "프라임만 (\($0.comma)명)" } ?? "프라임만", $prime, group: "프라임 사회자", help: MbProDetail.help.prime)
                AdRangeChip($range, name: "등록한 날")
            }
        } row: { p in
            // '프라임만' 보는 중에 끈 줄은 다음에 받을 때까지 그 자리에 옅게 둔다
            MbProRow(pro: p, off: prime && p.prime != true)
                .mbSwipe(p.id, swipes(p))
                .contextMenu { MbProMenu(pro: p, pros: pros) } preview: { MbProRow(pro: p, off: false).padding(16).frame(width: 340, alignment: .leading).background(Color.white) }
        } detail: { id in MbProDetail(id: id, pros: pros) }
        .dim { prime && $0.prime != true }
    }

    private func swipes(_ p: MbPro) -> [MbSwipeAction] {
        if p.status == "pending" {
            return [MbSwipeAction("반려", "xmark") { pros.askReject(p) }, MbSwipeAction("승인", "checkmark", strong: true) { Task { await pros.approve(p) } }]
        }
        return [MbSwipeAction(p.hidden ? "보이기" : "숨기기", p.hidden ? "eye" : "eye.slash") { Task { await pros.flip(p, .hidden, !p.hidden) } },
                MbSwipeAction("고치기", "pencil", strong: true) { nav.push("/admin/pros/\(p.id)/edit") }]
    }

    private func excel() async {
        FTToast.show("모두 모으고 있어요")
        guard let rows = try? await pros.list.all() else { FTToast.show("내려받지 못했어요", error: true); return }
        AdExcel.share("admin-pros", Array(rows.enumerated()), [
            .init("순번") { "\($0.offset + 1)" }, .init("사회자ID") { $0.element.id }, .init("이름") { $0.element.name }, .init("이메일") { $0.element.email },
            .init("상태") { $0.element.tag.text }, .init("평점") { "\($0.element.rating)" }, .init("리뷰수") { "\($0.element.reviews)" },
            .init("파트너로고 노출") { yes($0.element.logo) }, .init("추천 노출") { yes($0.element.featured) }, .init("프로필 숨김") { yes($0.element.hidden) }, .init("프라임 사회자") { yes($0.element.prime == true) },
        ])
    }
    private func yes(_ on: Bool) -> String { on ? "Y" : "N" }
}

private struct MbProRow: View {
    let pro: MbPro
    let off: Bool
    var body: some View {
        AdRow(pro.name, photo: .some(pro.photo), tags: tags,
              lines: [pro.email, [pro.rating > 0 ? "평점 \(String(format: "%.1f", pro.rating))" : "평점 없음", "리뷰 \(pro.reviews.comma)", pro.primeNote].compactMap { $0 }.joined(separator: " · ")], off: off)
    }
    private var tags: [AdTag] {
        var out = [pro.tag]
        if pro.prime == true { out.append(AdTag("프라임", .blue)) }
        if pro.featured { out.append(AdTag("추천", .blue)) }
        if pro.logo { out.append(AdTag("로고")) }
        if pro.hidden { out.append(AdTag("숨김")) }
        return out
    }
}

/// 줄을 길게 누르면 — 상세를 열지 않고 바로 바꾸기
private struct MbProMenu: View {
    let pro: MbPro
    let pros: MbPros
    @Environment(\.ftNav) private var nav
    var body: some View {
        if pro.status != "approved" { Button("승인하기", systemImage: "checkmark") { Task { await pros.approve(pro) } } }
        if pro.status != "rejected" { Button("반려하기", systemImage: "xmark") { pros.askReject(pro) } }
        Divider()
        if let on = pro.prime {
            Toggle("프라임 사회자", isOn: Binding(get: { on }, set: { next in Task { await pros.setPrime(pro, next) { nav.push("/admin/pros/\(pro.id)/edit") } } })).disabled(!pros.primeEditable || pros.saving.contains(pro.id))
        }
        flag("추천", .featured)
        flag("파트너 로고", .logo)
        flag("프로필 숨김", .hidden)
        Divider()
        Button("프로필 고치기", systemImage: "pencil") { nav.push("/admin/pros/\(pro.id)/edit") }
        Button("공개 페이지", systemImage: "arrow.up.right.square") { nav.push("/pros/\(pro.id)") }
    }
    private func flag(_ title: String, _ flag: MbPro.Flag) -> some View {
        Toggle(title, isOn: Binding(get: { pro[flag] }, set: { next in Task { await pros.flip(pro, flag, next) } }))
    }
}

/// 사회자 한 사람 — 심사 · 보이기 · 프로필 · 사진 · 기록
struct MbProDetail: View {
    let id: String
    let pros: MbPros
    @Environment(\.ftNav) private var nav
    @State private var data: J?
    @State private var error: String?

    static let help = (
        prime: "퀵매칭 첫 화면에 나오고 고객에게 전화번호도 보여 주는 사회자예요.\n승인되고 숨기지 않은 프로필만 고객에게 보여요.",
        featured: "홈과 사회자 목록에서 추천 사회자로 먼저 보여요.",
        logo: "프로필에 파트너 로고를 달아요.",
        hidden: "켜면 홈, 베스트 사회자, 사회자 목록과 찾기에서 바로 빠져요."
    )
    private var edit: String { "/admin/pros/\(id)/edit" }

    var body: some View {
        AdDetail("사회자") {
            if let p = pros[id] {
                AdPersonHero(name: p.name, photo: p.photo, sub: p.email ?? "이메일 없음", tags: [p.tag])
                judge(p)
                shows(p)
                if let data { profile(data, p) } else if let error { retry(error) } else { AdDetailSkeleton() }
            } else if let error { retry(error) } else { AdDetailSkeleton() }
        } foot: {
            FTButton("공개 페이지", .secondary) { nav.push("/pros/\(id)") }
            FTButton("프로필 고치기") { nav.push(edit) }
        }
        .task { await load() }
        .onReceive(NotificationCenter.default.publisher(for: .mbProSaved)) { note in if note.object as? String == id { Task { await load(fresh: true) } } }
    }

    private func load(fresh: Bool = false) async {
        do {
            let j = try await AdAPI.get("/pros/\(id)")
            data = j; error = nil
            guard let now = MbPro(j) else { return }
            if fresh || pros[id] == nil { pros.keep(now); pros.patch(id) { p in let prime = p.prime; p = now; p.prime = prime } }
        } catch { if let text = MbText.fail(error, "사회자를 불러오지 못했어요") { self.error = text } }
    }
    private func retry(_ text: String) -> some View { FTErrorView(message: text) { Task { await load() } }.frame(minHeight: 260) }

    private func judge(_ p: MbPro) -> some View {
        AdSec("심사") {
            HStack(spacing: 8) {
                if p.status != "approved" { FTPill(title: "승인하기", fg: .white, bg: .ftBlue, height: 38) { Task { await pros.approve(p) } } }
                if p.status != "rejected" { FTPill(title: "반려하기", height: 38) { pros.askReject(p) } }
            }
            .disabled(pros.judging.contains(id)).opacity(pros.judging.contains(id) ? 0.5 : 1)
        }
    }
    private func shows(_ p: MbPro) -> some View {
        AdSec("보이기") {
            VStack(spacing: 2) {
                if let on = p.prime {
                    MbSwitch(title: "프라임 사회자", help: Self.help.prime, on: on, enabled: pros.primeEditable, busy: pros.saving.contains(id)) { next in Task { await pros.setPrime(p, next) { nav.push(edit) } } }
                    if let note = p.primeNote { AdNote(note, .orange).padding(.bottom, 6).transition(.opacity) }
                }
                MbSwitch(title: "추천", help: Self.help.featured, on: p.featured) { next in Task { await pros.flip(p, .featured, next) } }
                MbSwitch(title: "파트너 로고", help: Self.help.logo, on: p.logo) { next in Task { await pros.flip(p, .logo, next) } }
                MbSwitch(title: "프로필 숨김", help: Self.help.hidden, on: p.hidden) { next in Task { await pros.flip(p, .hidden, next) } }
            }
            .animation(.ftSpring, value: p.primeNote)
        }
    }
    @ViewBuilder private func profile(_ d: J, _ p: MbPro) -> some View {
        let photos = d.images.arr.compactMap(\.imageUrl.text), rel = d.adminRelations
        let plans = d.services.arr.filter { $0.title.text != nil }.map { "\($0.title.str) \($0.basePrice.int > 0 ? AdText.won($0.basePrice.int) : "가격 없음")" }
        AdSec("프로필") {
            AdInfo([
                .phone("연락처", d.user.phone.text), .init("성별", d.gender.str == "male" ? "남성" : d.gender.str == "female" ? "여성" : "비어 있어요"),
                .init("경력", d.careerYears.int > 0 ? "\(d.careerYears.int)년" : nil), .init("한 줄 소개", d.shortIntro.text),
                .init("분야", d.categories.arr.compactMap(\.category.name.text).joined(separator: " · ")), .init("지역", d.regions.arr.compactMap(\.region.name.text).joined(separator: " · ")),
                .init("가격", plans.joined(separator: " · ")), .init("평점", "\(p.rating > 0 ? String(format: "%.1f", p.rating) : "아직 없음") · 리뷰 \(p.reviews.comma)"),
            ])
        }
        if !photos.isEmpty {
            AdSec("사진", count: "\(photos.count)") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(Array(photos.prefix(6).enumerated()), id: \.offset) { i, src in
                        Button { FTPhotoViewer.show(photos, at: i) { "mb-pic-\(id)-\($0)" } } label: {
                            Color.ftFill.aspectRatio(4 / 5, contentMode: .fit).overlay { FTImage(src, side: 160) }.clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(FTPress()).ftZoomSource("mb-pic-\(id)-\(i)")
                        .accessibilityLabel("\(p.name) 사진 \(i + 1)")
                    }
                }
            }
        }
        if rel.isObject {
            AdSec("기록") {
                AdInfo([.init("채팅", "\(rel.mbCount("chatRooms").comma)개"), .init("견적", "\(rel.mbCount("quotations").comma)건"), .init("결제", "\(rel.mbCount("payments").comma)건"),
                        .init("받은 매칭", "\(rel.mbCount("matchDeliveries").comma)번"), .init("정산", "\(rel.mbCount("settlementLogs").comma)건")])
            }
        }
    }
}

extension Notification.Name {
    /// 사회자 편집에서 저장했다(object = 사회자 번호) — 열려 있던 상세와 목록 줄이 새 값을 받는다
    static let mbProSaved = Notification.Name("mb-pro-saved")
}
