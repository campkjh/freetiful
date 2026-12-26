import SwiftUI

/// 고객 ↔ 사회자 채팅방 하나(GET /admin/chat-connections)
struct DealChat: Identifiable {
    let id: String
    let userId: String?
    let user: String
    /// 전화번호, 없으면 이메일
    let contact: String?
    let proId: String?
    let pro: String
    let multi: Bool
    let source: String?
    let eventDay: String?
    let eventTime: String?
    let kind: String?
    let place: String?
    let messages: Int
    let twoWay: Bool
    let quote: String?
    let quoteAmount: Int
    let paid: Bool
    let askedAt: Date?
    let repliedAt: Date?
    let declined: Bool
    let responseMs: Double?

    init?(_ j: J) {
        guard let id = j.id.text else { return nil }
        self.id = id; userId = j.userId.text; user = j.userName.text ?? "고객"; contact = j.userContact.text; proId = j.proProfileId.text; pro = j.proName.text ?? "사회자"
        multi = j.matchType.str == "multi"; source = j.landingSource.label.text
        // 날짜만 있는 칸 — 글자 그대로 읽어야 하루가 밀리지 않는다
        eventDay = j.eventDate.text.map { String($0.prefix(10)) }.flatMap(AdText.date).map(AdText.day)
        eventTime = j.eventTime.text.flatMap(Self.clock)
        kind = j.eventLabel.text; place = j.eventLocation.text; messages = j.messageCount.int; twoWay = j.twoWay.bool
        quote = j.quotationStatus.text; quoteAmount = j.quotationAmount.int; paid = j.paid.bool
        askedAt = j.firstCustomerAt.date ?? j.createdAt.date; repliedAt = j.firstProReplyAt.date
        declined = j.matchStatus.str == "declined"; responseMs = j.responseMs.d
    }
    /// 1970-01-01T11:00:00.000Z · 11:00 → 11:00
    private static func clock(_ s: String) -> String? {
        let t = s.contains("T") ? String(s.split(separator: "T").last ?? "") : s
        return t.range(of: "^\\d{1,2}:\\d{2}", options: .regularExpression).map { String(t[$0]) }
    }

    static let quotes = ["pending": "견적 대기", "accepted": "수락", "paid": "결제 완료", "cancelled": "취소", "refunded": "환불", "expired": "만료"]
    var quoteName: String? { quote.map { Self.quotes[$0] ?? $0 } }
    var kindTag: AdTag { AdTag(multi ? "모두에게" : "1:1 문의", multi ? .blue : .orange) }
    var eventWhen: String { [eventDay, eventTime].compactMap { $0 }.joined(separator: " ") }
    var eventLine: String? {
        guard eventDay != nil || kind != nil else { return nil }
        return [[eventDay ?? "날짜 미정", eventTime].compactMap { $0 }.joined(separator: " "), kind, place].compactMap { $0 }.joined(separator: " · ")
    }
    var quoteTag: AdTag? { paid ? AdTag("결제 완료", .green) : quoteName.map { AdTag($0) } }
    /// 답장한 때 — 요청과 같은 날이면 시각만
    var replyText: String {
        guard let repliedAt else { return "아직 답장 전" }
        let same = askedAt.map { AdText.ymd($0) == AdText.ymd(repliedAt) } ?? false
        return "답장 " + (same ? FTDate.text(repliedAt, "HH:mm") : AdText.day(repliedAt))
    }
    var response: AdTag {
        if let ms = responseMs { let g = Self.grade(ms); return AdTag("\(Self.span(ms)) · \(g.0)", g.1) }
        if declined { return AdTag("거절", .orange) }
        return AdTag(twoWay ? "—" : messages > 0 ? "답장 없음" : "대화 없음")
    }

    static func span(_ ms: Double) -> String {
        let sec = Int((ms / 1000).rounded())
        if sec < 60 { return "바로" }
        let min = Int((Double(sec) / 60).rounded())
        if min < 60 { return "\(min)분" }
        let hr = min / 60
        if hr < 24 { return min % 60 > 0 ? "\(hr)시간 \(min % 60)분" : "\(hr)시간" }
        return hr % 24 > 0 ? "\(hr / 24)일 \(hr % 24)시간" : "\(hr / 24)일"
    }
    /// 응답 등급(통상 시간 기준 · 사장 결정)
    static func grade(_ ms: Double) -> (String, AdTone) {
        let min = ms / 60_000
        if min < 5 { return ("최고", .green) }
        if min < 20 { return ("양호", .blue) }
        if min < 30 { return ("관심", .gray) }
        if min < 60 { return ("유저이탈", .orange) }
        if min < 120 { return ("주의", .red) }
        return ("단도리", .red)
    }
    static let gradeHelp = "고객이 묻고 사회자가 처음 답하기까지 걸린 시간이에요.\n5분 안 최고 · 20분 안 양호 · 30분 안 관심 · 1시간 안 유저이탈 · 2시간 안 주의 · 그 뒤 단도리"
    static let kindHelp = "모두에게 = 견적 요청 한 번으로 여러 사회자에게, 1:1 문의 = 고른 사회자에게만 보낸 거예요."
}

/// 채팅 매칭 — 숫자 → 사회자별 응답 현황 → 대화 목록. 줄을 누르면 오간 대화
///   주소: ?q=이름 · ?mr=퀵매칭 요청 하나 · ?open=방
struct ChatPage: View {
    @State private var list = AdList<DealChat>(limit: 20)
    @State private var answers = DealAnswers()
    @State private var status: String
    @State private var range: AdRange
    @State private var query: String
    @State private var match: String
    private let opening: String
    @Environment(\.ftNav) private var nav

    init(_ open: AdOpen) {
        _status = State(initialValue: open.or("status", "all"))
        _range = State(initialValue: AdRange(from: open["from"], to: open["to"]))
        _query = State(initialValue: open["q"])
        _match = State(initialValue: open["mr"])
        opening = open["open"]
    }

    private var filters: AdAPI.Query {
        let one = match.range(of: "^[0-9a-zA-Z-]{8,40}$", options: .regularExpression) != nil ? match : nil
        return ["search": query.isEmpty ? nil : query, "status": status == "all" ? nil : status, "startDate": range.from.isEmpty ? nil : range.from,
                "endDate": range.to.isEmpty ? nil : range.to, "matchRequestId": one]
    }
    private var filtered: Bool { status != "all" || !range.isAll || !query.isEmpty || !match.isEmpty }
    private func reset() { status = "all"; range = .all; query = ""; match = "" }

    var body: some View {
        let filters = filters
        let none = list.loaded && list.rows.isEmpty
        AdListPage("채팅 매칭", list: list, key: [status, query, range.from, range.to, match].joined(separator: "|"),
                   fetch: { page, limit in
                       let j = try await DealText.ask("대화를") { try await AdAPI.get("/chat-connections", filters.merging(["page": page, "limit": limit]) { a, _ in a }) }
                       return AdPart(rows: j.data.arr.compactMap(DealChat.init), total: j.total.i ?? j.data.arr.count, extra: j.stats)
                   },
                   search: ("고객 이름 · 연락처 · 사회자", $query), open: opening, empty: filtered ? "여기에 맞는 대화가 없어요" : "아직 이어진 대화가 없어요", cols: AdLook.desk ? DealCols.chats : []) {
            AdFilterBar {
                if !match.isEmpty { DealClearChip("퀵매칭 한 건만") { match = "" } }
                AdMenuChip("상태", $status, [("all", "전체"), ("chatted", "대화함"), ("quoted", "견적 보냄"), ("paid", "결제 완료")])
                AdRangeChip($range, name: "요청한 날", help: "기간을 바꾸면 위 숫자도 같이 바뀌어요.")
            }
        } summary: {
            VStack(spacing: AdLook.desk ? 24 : 12) {
                if !match.isEmpty { AdNote("한 번의 견적 요청에서 생긴 대화만 모아 보고 있어요.", .blue) }
                stats
                DealAnswersCard(data: answers, picked: query) { name in query = query == name ? "" : name }
            }
        } row: { r in
            DealChatRow(r: r)
                .dealActs([r.proId.map { id in DealAct("사회자 보기", "person.wave.2") { nav.push("/admin/pros?open=\(DealText.q(id))") } },
                           r.userId.map { id in DealAct("고객 보기", "person", tint: .ftHint) { nav.push("/admin/users?open=\(DealText.q(id))") } }].compactMap { $0 })
        } detail: { id in ChatDetail(id: id, list: list) }
        .dealSwipes()
        .dealReset(none && filtered ? DealReset(text: "거르기를 풀면 모두 볼 수 있어요") { reset() } : nil)
        .task { await answers.load() }
    }

    private var stats: some View {
        let s = list.extra, wait = !list.loaded
        func rate(_ j: J) -> (Double?, Int) { let v = j.d ?? 0; return (wait ? nil : v, v == v.rounded() ? 0 : 1) }
        let chat = rate(s.chatRate), quote = rate(s.quoteRate), paid = rate(s.paidRate)
        func sub(_ j: J) -> String? { wait ? nil : "\(j.int.comma)건" }
        return AdCard(help: nil) {
            AdStats([
                AdStat("전체 연결", wait ? nil : s.totalConnections.int, unit: "건", help: "고객과 사회자가 이어진 채팅방 수예요.\n기간을 바꾸면 이 숫자도 같이 바뀌어요."),
                AdStat("대화가 오감", chat.0, unit: "%", decimals: chat.1, sub: sub(s.chatted), tone: .ftBlueDeep),
                AdStat("견적까지", quote.0, unit: "%", decimals: quote.1, sub: sub(s.quoted)),
                AdStat("결제까지", paid.0, unit: "%", decimals: paid.1, sub: sub(s.paid), tone: AdTone.green.fg),
            ], columns: 2)
        }
    }
}

/// 목록 줄 — 고객 ↔ 사회자 / 행사 / 연락처 · 들어온 곳 / 요청 · 답장 / 이름표들
struct DealChatRow: View {
    let r: DealChat
    var body: some View {
        DealCell("\(r.user) ↔ \(r.pro)", right: r.quoteAmount > 0 ? AdText.won(r.quoteAmount) : nil,
                 lines: [r.eventLine ?? "행사 정보 없음", [contact, r.source ?? "들어온 곳 기록 없음"].compactMap { $0 }.joined(separator: " · "), "\(AdText.time(r.askedAt)) · \(r.replyText)"]) {
            HStack(spacing: 5) { r.kindTag; r.response; if let tag = r.quoteTag { tag } }
        }
    }
    private var contact: String? { r.contact.map { $0.contains("@") ? $0 : AdText.phone($0) } }
}

// MARK: - 사회자별 응답 현황

struct DealAnswer: Identifiable {
    let id: String
    let name: String
    let rooms: Int
    let replied: Int
    let median: Double?
    let category: String?
    init?(_ j: J) {
        guard let id = j.proProfileId.text else { return nil }
        self.id = id; name = j.proName.str; rooms = j.totalRooms.int; replied = j.repliedCount.int; median = j.medianSec.d; category = j.category.text
    }
    var good: Bool { category.map { $0 == "good" } ?? (median.map { $0 <= 300 } ?? false) }
    /// 요청만 받고 답장이 없는 사회자
    var silent: Bool { replied == 0 && rooms > 0 }
    var text: String { replied > 0 ? "보통 \(DealChat.span((median ?? 0) * 1000)) · \(replied)건" : rooms == 0 ? "요청 없음" : "요청 \(rooms)건" }
}

@MainActor @Observable
final class DealAnswers {
    private(set) var good: [DealAnswer] = []
    private(set) var attention: [DealAnswer] = []
    private(set) var silent: [DealAnswer] = []
    private(set) var loaded = false
    private(set) var error: String?

    func load() async {
        do {
            let all = try await AdAPI.get("/chat-response-stats", ["limit": 15]).data.arr.compactMap(DealAnswer.init)
            // 통상 답장이 빠른 사회자부터, 답장 기록이 없으면 맨 뒤
            func fast(_ a: DealAnswer, _ b: DealAnswer) -> Bool { let x = a.median ?? 1e9, y = b.median ?? 1e9; return x == y ? a.replied > b.replied : x < y }
            good = all.filter(\.good).sorted(by: fast)
            attention = all.filter { !$0.good && !$0.silent }.sorted(by: fast)
            silent = all.filter(\.silent).sorted { $0.rooms > $1.rooms }
            loaded = true; error = nil
        } catch { if !loaded, let text = DealText.load(error, "응답 현황을") { self.error = text } }
    }
}

struct DealAnswersCard: View {
    let data: DealAnswers
    let picked: String
    let pick: (String) -> Void
    @Environment(\.adWide) private var wide
    @State private var open = false

    @Environment(\.daWidth) private var room
    var body: some View {
        if AdLook.desk { desk } else { phone }
    }
    /// 맥 — 상자 없이 두 묶음을 나란히(좁으면 위아래)
    private var desk: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 5) { Text("사회자별 응답 현황").ft(16, .semibold, DA.ink); AdHelp(Self.help) }.frame(minHeight: 28)
            if let error = data.error { HStack(spacing: 10) { Text(error).ft(13, .medium, DA.sub); DAButton("다시 시도") { Task { await data.load() } } } }
            else if !data.loaded { HStack(spacing: 10) { FTSkeleton(nil, 120, radius: 16); FTSkeleton(nil, 120, radius: 16) } }
            else {
                let sides = room > 700 ? AnyLayout(HStackLayout(alignment: .top, spacing: 10)) : AnyLayout(VStackLayout(spacing: 10))
                sides {
                    panel("잘하고 있음", data.good, bg: 0xF1FAF5, fg: 0x0E8F63)
                    panel("단도리 필요", data.attention, bg: 0xFEF4F4, fg: 0xD83A3F)
                }
                .fixedSize(horizontal: false, vertical: true)
                if !data.silent.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Button { withAnimation(DA.ease) { open.toggle() } } label: {
                            HStack(spacing: 6) {
                                Text("갈리오<").ft(14, .semibold, DA.ink); Text("\(data.silent.count)명").ft(14, .semibold, DA.sub).monospacedDigit(); Text("요청 받고 답장 0").ft(12, .medium, DA.mute)
                                Spacer(minLength: 4); Mo("arrow-down", 16, DA.mute).rotationEffect(.degrees(open ? 180 : 0))
                            }
                            .padding(.horizontal, 2).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if open { deskCells(data.silent) }
                    }
                    .padding(14).background(Color(ft: 0xF7F7F9), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.top, -2)
                }
            }
        }
    }
    private func panel(_ title: String, _ rows: [DealAnswer], bg: UInt32, fg: UInt32) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) { Text(title).ft(14, .semibold, DA.ink); Text("\(rows.count)명").ft(14, .semibold, Color(ft: fg)).monospacedDigit() }.padding(.horizontal, 2)
            if rows.isEmpty { Text("아직 없어요").ft(13, .regular, DA.mute).padding(.vertical, 8).padding(.horizontal, 2) } else { deskCells(rows) }
        }
        .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(ft: bg), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func deskCells(_ rows: [DealAnswer]) -> some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 6)], spacing: 6) { ForEach(rows) { r in DAAnswer(r: r, on: picked == r.name) { pick(r.name) } } }
    }
    static let help = "최근 1주일 동안 견적 요청이 닿고 첫 답장까지 걸린 통상 시간(가운데 값)이에요.\n5분 안이면 잘하고 있음, 넘거나 요청이 없으면 단도리 필요예요."
    private var phone: some View {
        AdCard("사회자별 응답 현황", help: "최근 1주일 동안 견적 요청이 닿고 첫 답장까지 걸린 통상 시간(가운데 값)이에요.\n5분 안이면 잘하고 있음, 넘거나 요청이 없으면 단도리 필요예요.", inset: 12) {
            if let error = data.error {
                HStack(spacing: 10) {
                    Text(error).ft(14, .medium, .ftSub); Spacer(minLength: 8)
                    FTPill(title: "다시 시도") { Task { await data.load() } }
                }
                .padding(.horizontal, 6)
            } else if !data.loaded {
                VStack(spacing: 10) { FTSkeleton(nil, 128, radius: 16); FTSkeleton(nil, 128, radius: 16) }
            } else {
                VStack(spacing: 10) {
                    group("잘하고 있음", data.good, bg: 0xF1FAF5, fg: 0x0E8F63)
                    group("단도리 필요", data.attention, bg: 0xFEF4F4, fg: 0xD83A3F)
                    if !data.silent.isEmpty {
                        VStack(spacing: 10) {
                            Button { withAnimation(.ftSpring) { open.toggle() } } label: {
                                HStack(spacing: 6) {
                                    Text("갈리오<").ft(14, .semibold, .ftInk)
                                    Text("\(data.silent.count)명").ft(14, .semibold, .ftSub).monospacedDigit()
                                    Text("요청 받고 답장 0").ft(12, .medium, .ftHint)
                                    Spacer(minLength: 4)
                                    Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.ftHint).rotationEffect(.degrees(open ? 180 : 0))
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress(scale: 0.98)).accessibilityValue(open ? "펼침" : "접힘")
                            if open { cells(data.silent).transition(.opacity) }
                        }
                        .padding(14).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }

    private func group(_ title: String, _ rows: [DealAnswer], bg: UInt32, fg: UInt32) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(title).ft(14, .semibold, .ftInk)
                Text("\(rows.count)명").ft(14, .semibold, Color(ft: fg)).monospacedDigit().contentTransition(.numericText())
            }
            .padding(.horizontal, 14)
            if rows.isEmpty { Text("아직 없어요").ft(13, .medium, .ftHint).padding(.horizontal, 14) } else { cells(rows).padding(.horizontal, wide ? 14 : 0) }
        }
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: bg), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// 폰은 옆으로 미는 두 줄, 펼친 화면은 폭에 맞춘 칸
    @ViewBuilder private func cells(_ rows: [DealAnswer]) -> some View {
        if wide {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 116), spacing: 6)], spacing: 6) { ForEach(rows) { cell($0) } }
        } else {
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(50), spacing: 6), count: rows.count > 3 ? 2 : 1), spacing: 6) { ForEach(rows) { cell($0).frame(width: 124) } }
                    .padding(.horizontal, 14)
            }
        }
    }
    private func cell(_ r: DealAnswer) -> some View {
        let on = picked == r.name
        return Button { FTHaptic.select(); pick(r.name) } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(r.name).ft(13, .semibold, .ftInk)
                Text(r.text).ft(12, .medium, .ftSub).monospacedDigit().minimumScaleFactor(0.85)
            }
            .lineLimit(1)
            .padding(.horizontal, 11).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            .overlay { if on { RoundedRectangle(cornerRadius: 11, style: .continuous).strokeBorder(Color.ftBlue, lineWidth: 1.5) } }
        }
        .buttonStyle(FTPress(scale: 0.97))
        .accessibilityHint("\(r.name)님 대화만 보기").accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// 응답 현황 한 칸(맥)
private struct DAAnswer: View {
    let r: DealAnswer
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 5) { Text(r.name).ft(13, .semibold, DA.ink); Text(r.text).ft(12, .regular, DA.sub).monospacedDigit() }
                .lineLimit(1).padding(.horizontal, 11).padding(.top, 8).padding(.bottom, 9).frame(maxWidth: .infinity, alignment: .leading)
                .background(.white, in: shape).overlay { if on || over { shape.strokeBorder(on ? DA.dark : Color(ft: 0xDADAE1), lineWidth: 1) } }.contentShape(shape)
        }
        .buttonStyle(DAPress()).onHover { over = $0 }.help("\(r.name)님 대화만 보기").accessibilityAddTraits(on ? .isSelected : [])
    }
}
