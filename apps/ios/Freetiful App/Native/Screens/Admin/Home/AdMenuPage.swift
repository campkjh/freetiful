import SwiftUI

/// '전체' 칸 — 어드민의 모든 화면. 맨 위 유리 찾기 칸은 회원 · 사회자 · 결제 · 화면을 한 번에 찾는다
struct AdMenuPage: View {
    @Environment(\.adWide) private var wide
    @Environment(\.adTop) private var top
    @Environment(\.adTab) private var tab
    @Environment(\.ftNav) private var nav

    var body: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Color.clear.frame(height: 0).id("위")
                    ForEach(AdMenu.sections, id: \.title) { section in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(section.title).ft(14, .semibold, .ftSub).padding(.horizontal, 8)
                            let rows = section.groups.flatMap(rows)
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: wide ? 2 : 1), spacing: 0) {
                                ForEach(rows, id: \.item.path) { row($0.item, $0.badge) }
                            }
                            .modifier(AdPanel())
                        }
                    }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 4).padding(.bottom, 32)
            }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
        .adTopBar {
            Button { nav.push("/admin/search") } label: {
                HStack(spacing: 8) { FTIcon("ic-Search", 18, .ftSub); Text("회원 이름 · 번호, 결제, 화면 이름").ft(16, .medium, .ftHint); Spacer() }
                    .padding(.horizontal, 14).frame(height: 44).ftGlass(Capsule(), interactive: true).contentShape(Capsule())
            }
            .buttonStyle(.plain).padding(.horizontal, FT.gutter).padding(.top, 2).padding(.bottom, 8)
        }
        .adBar("전체", items: [.bell(dot: AdIssues.shared.unseen > 0) { nav.push("/admin/issues") }])
    }

    /// 회원 · 거래 · TM 은 칸마다 한 줄, 나머지는 묶음마다 한 줄
    private func rows(_ group: AdGroup) -> [(item: AdItem, badge: String?)] {
        if ["members", "deals", "tm"].contains(group.id) {
            return group.items.map { item in (item, item.path == "/admin/pros" && AdBadge.shared.pendingPros > 0 ? "승인 \(AdBadge.shared.pendingPros)" : item.path == "/admin/users" && AdBadge.shared.todayUsers > 0 ? "+\(AdBadge.shared.todayUsers)" : nil) }
        }
        let first = group.items[0]
        return [(AdItem(first.path, group.title, icon: first.icon, desc: first.desc), AdBadge.shared.text(group))]
    }

    private func row(_ item: AdItem, _ badge: String?) -> some View {
        Button { nav.push(item.path) } label: {
            HStack(spacing: 14) {
                FTIcon(item.icon, 22, .ftInk3).frame(width: 26)
                Text(item.title).ft(16, .semibold, .ftInk).lineLimit(1)
                if let badge { AdTag(badge, badge.hasPrefix("+") ? .blue : .orange) }
                Spacer(minLength: 8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
            }
            .padding(.horizontal, 18).frame(height: 54).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }
}

// MARK: - 전체 찾기

struct AdHit: Identifiable { let id: String; let title: String; var sub: String?; var photo: String?; var right: String?; let path: String }

/// 화면 이름 · 회원 · 사회자 · 결제를 한 번에(아이폰의 찾기 화면과 맥의 ⌘K 창이 같이 쓴다)
enum AdFinder {
    @MainActor static func screens(_ query: String) -> [AdHit] {
        let all = AdMenu.sections.flatMap { s in s.groups.flatMap { g in g.items.map { (s.title, g, $0) } } }
        let key = query.replacingOccurrences(of: " ", with: "")
        if key.isEmpty {
            let recent = FTStore.list("ad-recent")
            return recent.compactMap { path in all.first { $0.2.path == path } }.map { AdHit(id: "s" + $0.2.path, title: $0.2.title, right: $0.1.title, path: $0.2.path) }
        }
        return all.filter { "\($0.0)\($0.1.title)\($0.2.title)".replacingOccurrences(of: " ", with: "").localizedCaseInsensitiveContains(key) }
            .prefix(6).map { AdHit(id: "s" + $0.2.path, title: $0.2.title, right: $0.1.title, path: $0.2.path) }
    }
    /// 그새 글이 바뀌었으면 nil
    @MainActor static func people(_ query: String) async -> [(title: String, hits: [AdHit])]? {
        // 번호처럼 생겼으면 저장된 모양대로 숫자만
        let digits = query.allSatisfy { $0.isNumber || " +-".contains($0) } ? FTPhone.digits(query) : ""
        let phone = digits.count >= 4, q = phone ? digits : query
        async let a = try? await (phone ? AdAPI.get("/planner-sales/users", ["q": q]) : AdAPI.get("/users", ["page": 1, "limit": 6, "search": q]))
        async let b = try? await AdAPI.get("/pros", ["page": 1, "limit": 4, "search": q])
        async let c = try? await AdAPI.get("/payments", ["page": 1, "limit": 5, "search": q])
        let (users, pros, pays) = await (a, b, c)
        guard !Task.isCancelled else { return nil }
        let people = (users?["data"].isArray == true ? users?["data"].arr : users?.users.arr) ?? []
        var out: [(String, [AdHit])] = []
        out.append(("회원", people.prefix(6).map { u in AdHit(id: "u" + u.id.str, title: u.name.text ?? "이름 없음", sub: [u.phone.text.map(AdText.phone), u.email.text].compactMap { $0 }.joined(separator: " · "), photo: u.profileImageUrl.text ?? u.image.text, path: "/admin/users?open=\(u.id.str)") }))
        out.append(("사회자", (pros?.rows ?? []).map { p in AdHit(id: "p" + p.id.str, title: p.name.text ?? "이름 없음", sub: p.email.text, photo: p.image.text, path: "/admin/pros?open=\(p.id.str)") }))
        out.append(("결제", (pays?.rows ?? []).map { p in AdHit(id: "m" + p.id.str, title: "\(p.userName.text ?? "고객") → \(p.proName.text ?? "사회자")", sub: [p.event.title.text, p.event["date"].text].compactMap { $0 }.joined(separator: " · "), right: AdText.won(p.amount.int), path: "/admin/payments?open=\(p.id.str)") }))
        return out.filter { !$0.1.isEmpty }.map { (title: $0.0, hits: $0.1) }
    }
}

struct AdSearchScreen: View {
    private typealias Hit = AdHit
    @State private var query = ""
    @State private var found: [(title: String, hits: [Hit])] = []
    @State private var busy = false
    @Environment(\.ftNav) private var nav

    private var screens: [Hit] { AdFinder.screens(query) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if !screens.isEmpty { panel(query.isEmpty ? "최근 본 화면" : "화면", screens) }
                ForEach(found, id: \.title) { panel($0.title, $0.hits) }
                if !query.isEmpty, !busy, screens.isEmpty, found.isEmpty {
                    FTEmpty("찾은 게 없어요", "이름은 두 글자, 전화번호는 네 자리부터 찾아요").frame(maxWidth: .infinity, minHeight: 260)
                }
            }
            .padding(.horizontal, FT.gutter).padding(.vertical, 8)
            .opacity(busy && !found.isEmpty ? 0.5 : 1)
        }
        .scrollDismissesKeyboard(.immediately)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.adBack.ignoresSafeArea())
        .adTopBar { AdSearchBar("회원 이름 · 번호, 결제, 화면 이름", $query, autofocus: true).padding(.top, 2).padding(.bottom, 8) }
        .ftBar("전체 찾기")
        .task(id: query) { await search() }
    }

    private func panel(_ title: String, _ hits: [Hit]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).ft(14, .semibold, .ftSub).padding(.horizontal, 8)
            VStack(spacing: 0) {
                ForEach(hits) { hit in
                    Button { nav.push(hit.path) } label: {
                        HStack(spacing: 12) {
                            if !hit.id.hasPrefix("s") { FTAvatar(hit.photo, seed: hit.title, size: 40) }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(hit.title).ft(16, .semibold, .ftInk).lineLimit(1)
                                if let sub = hit.sub, !sub.isEmpty { Text(sub).ft(13, .medium, .ftHint).lineLimit(1) }
                            }
                            Spacer(minLength: 8)
                            if let right = hit.right { Text(right).ft(14, .medium, .ftHint).lineLimit(1) }
                        }
                        .padding(.horizontal, 18).padding(.vertical, 10).frame(minHeight: 52).contentShape(Rectangle())
                    }
                    .buttonStyle(FTRowPress())
                }
            }
            .modifier(AdPanel())
        }
    }

    private func search() async {
        guard query.count >= 2 else { found = []; busy = false; return }
        busy = true
        guard let out = await AdFinder.people(query) else { return }
        withAnimation(.easeOut(duration: 0.18)) { found = out }
        busy = false
    }
}

// MARK: - 운영 이슈

/// 결제 완료 · 대기 · 실패, 정산 대기, 승인 대기 — 웹 어드민의 종과 같은 다섯 가지를 한 줄로 모은다
@MainActor @Observable
final class AdIssues {
    static let shared = AdIssues()
    struct Issue: Identifiable { let id: String; let kind: String; let title: String; let body: String; let path: String; let at: Date? }
    private(set) var rows: [Issue] = []
    private(set) var loaded = false
    private(set) var failed = false
    private(set) var seen = Set(FTStore.list("ad-issue-seen"))
    var unseen: Int { rows.filter { !seen.contains($0.id) }.count }

    private static let sources: [(kind: String, path: String, query: AdAPI.Query, make: (J) -> (String, String, String)?)] = [
        // 0원 결제는 '관리자 리뷰 등록'용이라 뺀다
        ("payment", "/payments", ["page": 1, "limit": 5, "status": "completed"], { r in r.amount.int > 0 ? ("\(AdText.won(r.amount.int)) 결제 완료", "\(r.userName.text ?? "고객") → \(r.proName.text ?? "사회자")", "/admin/payments?open=\(r.id.str)") : nil }),
        ("payment-pending", "/payments", ["page": 1, "limit": 3, "status": "pending"], { r in ("\(AdText.won(r.amount.int)) 결제 대기", "\(r.userName.text ?? "고객") 고객의 결제가 아직 안 끝났어요", "/admin/payments?status=pending&open=\(r.id.str)") }),
        ("payment-failed", "/payments", ["page": 1, "limit": 3, "status": "failed"], { r in ("\(AdText.won(r.amount.int)) 결제 실패", "\(r.userName.text ?? "고객") 고객이 결제하지 못했어요", "/admin/payments?status=failed&open=\(r.id.str)") }),
        ("settlement", "/settlements", ["page": 1, "limit": 5, "status": "pending"], { r in ("\(AdText.won(r.netAmount.int)) 정산 대기", "\(r.proProfile.user.name.text ?? "사회자") 사회자에게 보낼 금액이에요", "/admin/settlements?open=\(r.id.str)") }),
        ("pro", "/pros", ["page": 1, "limit": 5, "status": "pending"], { r in ("\(r.name.text ?? "사회자") 승인 대기", "신청 내용을 확인해 주세요", "/admin/pros?status=pending&open=\(r.id.str)") }),
    ]
    /// 떠 있는 동안 15초마다
    func watch() async { while !Task.isCancelled { await load(); try? await Task.sleep(for: .seconds(15)) } }
    func load() async {
        var got: [String: [Issue]] = [:]
        await withTaskGroup(of: (String, J?).self) { group in
            for s in Self.sources { group.addTask { (s.kind, try? await AdAPI.get(s.path, s.query)) } }
            for await (kind, j) in group {
                guard let j, let make = Self.sources.first(where: { $0.kind == kind })?.make else { continue }
                got[kind] = j.rows.compactMap { r in make(r).map { Issue(id: "\(kind)-\(r.id.str)", kind: kind, title: $0.0, body: $0.1, path: $0.2, at: r.createdAt.date) } }
            }
        }
        if Task.isCancelled { return }
        failed = got.isEmpty
        guard !got.isEmpty else { return }
        // 이번에 못 받은 종류는 앞에 받아 둔 것을 그대로 둔다
        let list = got.values.flatMap { $0 } + rows.filter { got[$0.kind] == nil }
        rows = Array(list.sorted { ($0.at ?? .distantPast) > ($1.at ?? .distantPast) }.prefix(12))
        loaded = true
    }
    func markSeen() {
        seen.formUnion(rows.map(\.id))
        FTStore.set("ad-issue-seen", Array(seen.suffix(400)))
    }
}

struct AdIssuesScreen: View {
    @State private var kind = "all"
    @State private var fresh: Set<String> = []
    @Environment(\.ftNav) private var nav
    private let issues = AdIssues.shared
    private var rows: [AdIssues.Issue] { issues.rows.filter { kind == "all" || $0.kind.hasPrefix(kind) } }
    private static let icon = ["payment": "icon-toss-pay-card", "payment-pending": "icon-toss-calendar-check", "payment-failed": "icon-toss-user-blocked", "settlement": "icon-toss-check-circle", "pro": "icon-toss-user"]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if !issues.loaded, !issues.failed { ForEach(0..<6, id: \.self) { _ in AdRowSkeleton() } } else if issues.failed, issues.rows.isEmpty {
                    FTErrorView(message: "이슈를 불러오지 못했어요") { Task { await issues.load() } }.frame(minHeight: 320)
                } else if rows.isEmpty { FTEmpty("확인할 이슈가 없어요").frame(maxWidth: .infinity, minHeight: 320) } else {
                    ForEach(Array(rows.enumerated()), id: \.element.id) { i, row in
                        Button { nav.push(row.path) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                FTIcon(Self.icon[row.kind] ?? "icon-toss-user", 24, .ftBlue).frame(width: 42, height: 42).background(Color.ftFill, in: Circle())
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(row.title).ft(16, .semibold, .ftInk)
                                    Text(row.body).ft(14, .medium, .ftSub, lh: 1.43)
                                }
                                Spacer(minLength: 8)
                                Text(FTDate.relative(row.at)).ft(12, .medium, .ftHint)
                            }
                            .padding(.horizontal, 20).padding(.vertical, 14)
                            .background(fresh.contains(row.id) ? Color(ft: 0xF2F6FC) : .clear).contentShape(Rectangle())
                        }
                        .buttonStyle(FTRowPress()).ftRise(0.03 * Double(min(i, 8)))
                    }
                }
            }
        }
        .ftRefresh { await issues.load() }
        .adTopBar { AdFilterBar { ForEach([("all", "전체"), ("payment", "결제"), ("settlement", "정산"), ("pro", "사회자 승인")], id: \.0) { id, name in
            Button { FTHaptic.select(); withAnimation(.easeOut(duration: 0.18)) { kind = id } } label: { AdChipLabel(text: name, on: kind == id) }.buttonStyle(.plain)
        } } }
        .ftBar("운영 이슈")
        .task { await issues.watch() }
        .onChange(of: issues.unseen, initial: true) { _, _ in fresh.formUnion(issues.rows.map(\.id).filter { !issues.seen.contains($0) }); issues.markSeen() }
    }
}
