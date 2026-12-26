import SwiftUI

/// TM 알림톡(웹 /admin/tm/alimtalk) — 발송(카카오 · 이메일 기록) | 템플릿
struct TmAlimtalkPage: View {
    @State private var feed = TmFeed("alimtalk")
    @State private var list = AdList<TmRow>()
    @State private var t: String
    @State private var review: String
    @State private var use: String
    @State private var alone = false
    /// 맥 — 종류를 고를 때마다 발송 기록으로 내려간다
    @State private var down = 0
    @Environment(\.adTop) private var top
    private let opening: String

    init(_ open: AdOpen) {
        _t = State(initialValue: open["t"] == "tpl" ? "tpl" : ""); _review = State(initialValue: open.or("rv", "all")); _use = State(initialValue: open.or("use", "all"))
        _feed = State(initialValue: TmFeed("alimtalk", kind: open["t"] == "tpl" ? "" : open["kind"]))
        opening = open["open"]
    }
    static func tone(_ review: String) -> AdTone { review == "승인" ? .green : review == "심사중" ? .blue : .orange }

    var body: some View {
        TmPage("알림톡", feed) { if t == "tpl" { templates } else if AdLook.desk { desk } else { sent } }
            .tmTabs("/admin/tm/alimtalk", t, $alone) { t = $0 }
    }
    private var tabs: [FTBarItem] { TmTab.items(alone, "/admin/tm/alimtalk", t) { t = $0 } }
    private var desk: some View {
        AdDeskSplit(title: "알림톡", items: tabs, jump: down == 0 ? nil : "기록\(down % 2)", refresh: { await feed.pull() }) { EmptyView() } content: {
            TmFail(feed: feed, what: "알림톡을")
            if feed.data != nil || feed.error == nil { TmSent(feed: feed) { down += 1 } }
        }
    }
    private static let reviewHelp = "‘승인’은 2026-12-01에 솔라피에서 조회한 상태, ‘심사중’은 2026-12-22에 카카오 심사를 요청한 것, ‘미등록’은 아직 솔라피에 올리지 않은 초안이에요."
    private static let useHelp = "‘사용’은 우리 서비스에서 쓰기로 한 것, ‘미사용’은 쓰지 않기로 한 것이에요."
    private var segment: some View { TmSegment($t, [("", "발송"), ("tpl", "템플릿")]) }

    private var sent: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    TmFail(feed: feed, what: "알림톡을").id("위")
                    if feed.data != nil || feed.error == nil {
                        TmSent(feed: feed) { withAnimation(.ftSlide()) { reader.scrollTo("기록", anchor: .top) } }
                    }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .ftRefresh { await feed.pull() }
            .adTopBar { segment }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
        .adBar("알림톡", items: [.more(TmAccount.menu())])
    }

    private var templates: some View {
        let all = feed.data?.templates.arr
        func n(_ f: (J) -> Bool) -> Int? { all?.filter(f).count }
        func label(_ s: String, _ f: (J) -> Bool) -> String { n(f).map { "\(s) \($0)" } ?? s }
        return AdListPage("알림톡", list: list, key: "\(review)|\(use)",
                          fetch: AdList.local(feed, "알림톡을") { d in
                              d.templates.arr.filter { (review == "all" || $0.review.str == review) && (use == "all" || $0.used.bool == (use == "on")) }.map { TmRow($0, id: $0.name.str) }
                          },
                          unit: "종", open: t == "tpl" ? opening : "", menu: TmAccount.menu(), items: tabs, empty: "여기에 맞는 템플릿이 없어요",
                          blank: AdLook.desk ? FTEmpty("여기에 맞는 템플릿이 없어요", button: "모두 보기") { review = "all"; use = "all" } : nil, cols: AdLook.desk ? TmCols.templates : []) {
            VStack(spacing: 0) {
                segment
                AdFilterBar {
                    AdMenuChip("솔라피 심사", $review, [("all", label(AdLook.desk ? "전체" : "전체 심사") { _ in true })] + ["승인", "심사중", "미등록"].map { r in (r, label(r) { $0.review.str == r }) }, help: Self.reviewHelp)
                    AdMenuChip("사용", $use, [("all", label("전체") { _ in true }), ("on", label("사용") { $0.used.bool }), ("off", label("미사용") { !$0.used.bool })], help: Self.useHelp)
                }
            }
        } summary: {
            // 맥은 도움말이 조절 칸 제목에 있다
            TmStats(feed, "알림톡을", [
                AdStat("전체", n { _ in true }, unit: "종"),
                AdStat("승인", n { $0.review.str == "승인" }, unit: "종", sub: "솔라피 등록 · 승인", help: AdLook.desk ? nil : Self.reviewHelp),
                AdStat("심사중", n { $0.review.str == "심사중" }, unit: "종", sub: "카카오 심사 대기"),
                AdStat("미등록", n { $0.review.str == "미등록" }, unit: "종", sub: "솔라피 등록 전"),
                AdStat("사용", n { $0.used.bool }, unit: "종", help: AdLook.desk ? nil : Self.useHelp),
                AdStat("미사용", n { !$0.used.bool }, unit: "종"),
            ], columns: 3, grid: true)
        } row: { x in
            AdRow(x.id, tags: [AdTag(x.j.review.str, Self.tone(x.j.review.str))], lines: [x.j.when.str, "\(x.j.to.str)에게 · \(x.j.linked.bool ? "코드 연결됨" : "코드 연결 없음")"], right: "\(x.j["sent"].int.comma)건", rightSub: x.j.used.bool ? "사용" : "미사용", off: !x.j.used.bool)
        } detail: { id in TmTemplateDetail(name: id, feed: feed) }
        .tmFresh(feed, list)
    }
}

/// 발송 — 숫자 · 종류별 도착 · 못 받은 이유 · 발송 기록 · 이메일
private struct TmSent: View {
    let feed: TmFeed
    /// 종류를 고르면 발송 기록으로 내려간다
    let toLog: () -> Void
    @State private var mail = ""
    @Environment(\.adWide) private var wide
    @Environment(\.ftNav) private var nav
    @Environment(\.daWidth) private var room

    var body: some View { if AdLook.desk { desk } else { phone } }
    private var stats: [AdStat] {
        let d = feed.data
        return [
            AdStat("보낸 알림톡", d?["sent"].int, unit: "건", sub: d?.range.str),
            AdStat("카카오톡 도착", d?.ok.int, unit: "건", sub: d.map { "도착률 \($0.rate.str)%" }, tone: (d?["sent"].int ?? 0) > 0 ? AdTone.green.fg : .ftInk),
            AdStat("못 받음", d?.bad.int, unit: "건", sub: d.map { x in x.reasons[0].title.text.map { "가장 많은 이유 · \($0)" } ?? "못 받은 알림톡이 없어요" }, tone: (d?.bad.int ?? 0) > 0 ? AdTone.red.fg : .ftInk),
            AdStat("확인 중", d?.waiting.int, unit: "건", help: "카카오 결과를 기다리는 중이에요. 근무시간 밖에 들어온 신청의 알림도 여기에 남아요.", tone: (d?.waiting.int ?? 0) > 0 ? AdTone.orange.fg : .ftInk),
        ]
    }

    // MARK: 맥 — 웹과 같은 배치

    @ViewBuilder private var desk: some View {
        AdStats(stats).padding(.bottom, 20)
        if let d = feed.data {
            DACols {
                DABlock("종류별 도착", help: "누르면 아래 발송 기록을 그 종류만 봐요.") {
                    if d.kinds.arr.isEmpty { TmNone("보낸 알림톡이 없어요") } else {
                        VStack(spacing: 0) { ForEach(d.kinds.arr.map { TmRow($0, id: $0.kind.str) }) { k in TmKindRow(k: k.j, on: feed.ask.kind == k.id) { pick(k.id) } } }
                    }
                }
            } b: { DABlock("못 받은 이유", help: Self.reasonHelp) { deskReasons(d) } }
            deskLog(d)
            deskMails(d)
        } else { FTSkeleton(nil, 220, radius: 14).padding(.bottom, 30); FTSkeleton(nil, 300, radius: 14) }
    }
    private func pick(_ kind: String) {
        let on = feed.ask.kind == kind
        FTHaptic.select(); feed.ask.kind = on ? "" : kind
        if !on { toLog() }
    }
    @ViewBuilder private func deskReasons(_ d: J) -> some View {
        if d.reasons.arr.isEmpty { TmNone("못 받은 알림톡이 없어요") } else {
            TmLines {
                ForEach(Array(d.reasons.arr.enumerated()), id: \.offset) { _, r in
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) { Text(r.title.str).ft(14, .semibold, DA.ink, lh: 1.45); Text(r.help.str).ft(12.5, .regular, DA.mute, lh: 1.45).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
                        VStack(alignment: .trailing, spacing: 2) { Text("\(r.count.int.comma)건").ft(14, .semibold, DA.ink, lh: 1.45); Text(r.percent.str).ft(12.5, .regular, DA.mute, lh: 1.45) }.monospacedDigit().fixedSize()
                    }
                    .padding(.vertical, 10)
                }
            }
        }
    }
    private func deskLog(_ d: J) -> some View {
        let kind = feed.ask.kind
        return DABlock("발송 기록", note: kind.isEmpty ? nil : kind, help: "최근 60건이에요. ‘열기’를 누르면 고객이 받은 링크가 새 창으로 열려요.") {
            if !kind.isEmpty { DAButton("전체 보기", small: true) { feed.ask.kind = "" } }
        } content: {
            TmTable(rows: d["log"].arr.map { TmRow($0) }, cols: TmCols.sent { a in if a.chat.bool { nav.push("/admin/tm/chat") } else { FTNav.shared.openExternal(a.url.str) } },
                    empty: kind.isEmpty ? "아직 보낸 알림톡이 없어요" : "이 종류로 보낸 기록이 없어요", button: kind.isEmpty ? nil : "전체 보기", action: { feed.ask.kind = "" }, stale: !feed.fresh)
        }
        // 이 자리로 내려올 때 제목이 화면 위쪽에 오게 — 가운데 맞춤이라 화면만 한 빈 칸을 겹쳐 둔다
        .background(alignment: .top) { Color.clear.frame(height: 640).id("기록0") }
        .background(alignment: .top) { Color.clear.frame(height: 640).id("기록1") }
    }
    private func deskMails(_ d: J) -> some View {
        DABlock("이메일 발송 기록", help: Self.mailHelp(d)) {
            VStack(alignment: .leading, spacing: 14) {
                if room > 620 { HStack(alignment: .top, spacing: 12) { mailField(d, 0); mailField(d, 1) } } else { mailField(d, 0); mailField(d, 1) }
                if d.mails.arr.isEmpty { TmNone("아직 보낸 이메일이 없어요") } else {
                    TmLines { ForEach(d.mails.arr.map { TmRow($0) }) { m in TmMailRow(m: m.j, open: mail == m.id) { FTHaptic.select(); withAnimation(DA.ease) { mail = mail == m.id ? "" : m.id } } } }
                }
            }
        }
    }
    private func mailField(_ d: J, _ i: Int) -> some View {
        TmSaveField(label: "새 신청을 받을 어드민 이메일 \(i + 1)", placeholder: "admin\(i + 1)@example.com", value: d.mailAdmins[i].str, keyboard: .emailAddress) { mail in
            await feed.act(["action": "mailAdmin", "index": i, "email": mail], ok: mail.isEmpty ? "받을 이메일을 비웠어요" : "받을 이메일을 저장했어요") != nil
        }
    }
    private static let reasonHelp = "대행사 · 카카오가 알려 준 실패 사유예요. 비율은 보낸 알림톡 전체에서 차지하는 몫이에요."
    private static func mailHelp(_ d: J) -> String { "보내는 사람은 \(d.mailFrom.str)(Gmail)이에요. TM 서비스가 아직 실제로 보내지는 않고 기록만 남겨요. 고객은 신청서에 이메일을 적었을 때만 받아요. 최근 40건이에요." }

    // MARK: 아이폰

    @ViewBuilder private var phone: some View {
        AdCard { AdStats(stats, columns: wide ? 4 : 2) }
        if let d = feed.data {
            if wide { HStack(alignment: .top, spacing: 12) { kinds(d); reasons(d) } } else { kinds(d); reasons(d) }
            log(d).id("기록")
            mails(d)
        } else { AdCardSkeleton(220); AdCardSkeleton(300) }
    }

    private func kinds(_ d: J) -> some View {
        AdCard("종류별 도착", help: "누르면 아래 발송 기록을 그 종류만 봐요.", inset: 0) {
            if d.kinds.arr.isEmpty { TmNone("보낸 알림톡이 없어요").padding(.horizontal, 18) } else {
                VStack(spacing: 0) {
                    ForEach(d.kinds.arr.map { TmRow($0, id: $0.kind.str) }) { k in
                        let on = feed.ask.kind == k.id, bad = k.j.bad.int, count = k.j.count.int, ok = k.j.ok.int
                        Button { FTHaptic.select(); feed.ask.kind = on ? "" : k.id; if !on { toLog() } } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(alignment: .firstTextBaseline, spacing: 8) {
                                    VStack(alignment: .leading, spacing: 2) { Text(k.id).ft(15, .semibold, on ? .ftBlueDeep : .ftInk).lineLimit(1); Text("\(k.j.to.str) · Solapi").ft(13, .medium, .ftHint) }
                                    Spacer(minLength: 8)
                                    VStack(alignment: .trailing, spacing: 2) {
                                        Text("\(count.comma)건").ft(15, .semibold, .ftInk).monospacedDigit()
                                        Text(bad > 0 ? "못 받음 \(bad.comma)" : ok == count ? "모두 도착" : "확인 중 \((count - ok).comma)").ft(13, .medium, bad > 0 ? AdTone.red.fg : .ftHint)
                                    }
                                }
                                GeometryReader { box in
                                    Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(Color.ftBlue).frame(width: count > 0 ? box.size.width * CGFloat(ok) / CGFloat(count) : 0) }
                                }
                                .frame(height: 6)
                            }
                            .padding(.horizontal, 18).padding(.vertical, 10)
                            .background(on ? Color.ftBlueSoft.opacity(0.6) : .clear).contentShape(Rectangle())
                        }
                        .buttonStyle(FTRowPress()).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }
    private func reasons(_ d: J) -> some View {
        AdCard("못 받은 이유", help: Self.reasonHelp) {
            if d.reasons.arr.isEmpty { TmNone("못 받은 알림톡이 없어요") } else {
                VStack(spacing: 14) {
                    ForEach(Array(d.reasons.arr.enumerated()), id: \.offset) { _, r in
                        HStack(alignment: .top, spacing: 10) {
                            VStack(alignment: .leading, spacing: 3) { Text(r.title.str).ft(15, .semibold, .ftInk); Text(r.help.str).ft(13.5, .medium, .ftSub, lh: 1.45).fixedSize(horizontal: false, vertical: true) }.frame(maxWidth: .infinity, alignment: .leading)
                            VStack(alignment: .trailing, spacing: 2) { Text("\(r.count.int.comma)건").ft(15, .semibold, .ftInk).monospacedDigit(); Text(r.percent.str).ft(13, .medium, .ftHint) }
                        }
                    }
                }
            }
        }
    }
    private func log(_ d: J) -> some View {
        let kind = feed.ask.kind, rows = d["log"].arr
        return AdCard("발송 기록", note: kind.isEmpty ? nil : kind, help: "최근 60건이에요. 줄을 누르면 고객이 받은 링크가 열려요.") {
            if !kind.isEmpty { FTPill(title: "전체 보기") { feed.ask.kind = "" } }
        } content: {
            if rows.isEmpty { TmNone(kind.isEmpty ? "아직 보낸 알림톡이 없어요" : "이 종류로 보낸 기록이 없어요") } else {
                LazyVStack(spacing: 0) {
                    ForEach(rows.map { TmRow($0) }) { a in
                        TmLine(a.j.kind.str, ["\(a.j.to.str) · \(TmText.when(a.j.at))"], tags: [AdTag(tm: a.j.result)],
                               action: a.j.chat.bool ? { nav.push("/admin/tm/chat") } : a.j.url.text.map { url in { nav.open(url) } })
                    }
                }
                .opacity(feed.fresh ? 1 : 0.45).animation(.easeOut(duration: 0.18), value: feed.fresh)
            }
        }
    }
    private func mails(_ d: J) -> some View {
        AdCard("이메일 발송 기록", help: Self.mailHelp(d)) {
            VStack(alignment: .leading, spacing: 14) {
                ForEach([0, 1], id: \.self) { i in mailField(d, i) }
                if d.mails.arr.isEmpty { TmNone("아직 보낸 이메일이 없어요") } else {
                    LazyVStack(spacing: 0) {
                        ForEach(d.mails.arr.map { TmRow($0) }) { m in
                            VStack(alignment: .leading, spacing: 0) {
                                Button { FTHaptic.select(); withAnimation(.ftSpring) { mail = mail == m.id ? "" : m.id } } label: {
                                    TmLine(m.j.subject.str, ["\(m.j.to.str) · \(m.j.kind.str) · \(TmText.when(m.j.at))"], tags: [AdTag(tm: m.j.result)])
                                }
                                .buttonStyle(FTPress(scale: 0.985)).accessibilityValue(mail == m.id ? "펼침" : "접힘")
                                if mail == m.id { AdNote(m.j["body"].str).padding(.bottom, 10).transition(.opacity) }
                            }
                        }
                    }
                }
            }
        }
    }
}

/// 맥 — 종류 한 줄: 이름 · 받는 사람 … n건 · 못 받음, 아래 가는 막대
private struct TmKindRow: View {
    let k: J
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let count = k.count.int, ok = k.ok.int, bad = k.bad.int
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 1) { Text(k.kind.str).ft(14, .medium, DA.ink, lh: 1.45).lineLimit(1); Text("\(k.to.str) · Solapi").ft(12, .medium, DA.mute, lh: 1.4) }.frame(maxWidth: .infinity, alignment: .leading)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(count.comma)건").ft(14, .semibold, DA.ink, lh: 1.45)
                        Text(bad > 0 ? "못 받음 \(bad.comma)" : ok == count ? "모두 도착" : "확인 중 \((count - ok).comma)").ft(12, .medium, bad > 0 ? Color(ft: 0xE5484D) : DA.mute, lh: 1.4)
                    }
                    .monospacedDigit().fixedSize()
                }
                GeometryReader { box in
                    Capsule().fill(Color(ft: 0xF1F1F4)).overlay(alignment: .leading) { Capsule().fill(Color(ft: 0x35B47E)).frame(width: count > 0 ? box.size.width * CGFloat(ok) / CGFloat(count) : 0) }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 10).padding(.top, 9).padding(.bottom, 5)
            .background(on ? Color(ft: 0xF4F4F7) : over ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.padding(.horizontal, -10).accessibilityAddTraits(on ? .isSelected : [])
    }
}
/// 맥 — 이메일 한 줄, 누르면 본문이 펼쳐진다
private struct TmMailRow: View {
    let m: J
    let open: Bool
    let tap: () -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: tap) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) { Text(m.subject.str).ft(14, .medium, DA.ink, lh: 1.4); Text("\(m.to.str) · \(m.kind.str) · \(TmText.when(m.at))").ft(12.5, .regular, DA.mute, lh: 1.45).monospacedDigit() }
                        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    AdTag(tm: m.result).small()
                }
                .padding(.vertical, 10).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityValue(open ? "펼침" : "접힘")
            if open {
                Text(m["body"].str).ft(13.5, .regular, DA.text, lh: 1.6).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                    .background(Color(ft: 0xF8F8FA), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.bottom, 14).transition(.opacity)
            }
        }
    }
}

/// 템플릿 하나 — 카카오톡에 보일 모양과 정보
private struct TmTemplateDetail: View {
    let name: String
    let feed: TmFeed
    @State private var raw = "sample"

    var body: some View {
        let x = feed.data?.templates.arr.first { $0.name.str == name }
        AdDetail("템플릿") {
            if let x {
                if AdLook.desk {
                    VStack(alignment: .leading, spacing: 0) {
                        TmHero(name) { Text(x.when.str).ft(13, .regular, DA.mute, lh: 1.5) }
                        DAFlow(gap: CGSize(width: 6, height: 6)) { tags(x) }.padding(.top, 18)
                        if let note = x.note.text { AdNote(note).padding(.top, 14) }
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(name).ft(22, .bold, .ftInk, lh: 1.35)
                        Text(x.when.str).ft(15, .medium, .ftSub, lh: 1.45)
                        FTFlow(gap: 6, lineGap: 6) { tags(x) }
                    }
                    if let note = x.note.text { AdNote(note) }
                }
                AdSec("카카오톡에 보일 모양", help: "미리보기예요. 실제 화면은 카카오 심사 · 승인 뒤에 정해져요.") {
                    VStack(alignment: .leading, spacing: 12) {
                        if AdLook.desk { DASeg(items: [("sample", "견본 값"), ("raw", "변수 그대로")], value: $raw); deskCard(x) } else {
                            Picker("미리보기 값", selection: $raw) { Text("견본 값").tag("sample"); Text("변수 그대로").tag("raw") }.pickerStyle(.segmented)
                            card(x)
                        }
                    }
                }
                AdSec("정보", help: AdLook.desk ? nil : "코드 연결은 지금 코드에서 발송 기록이 남는지예요.") {
                    AdInfo([
                        x.id.text.map { id in .init("템플릿 ID", id) { UIPasteboard.general.string = id; FTToast.show("템플릿 ID를 복사했어요") }.copying() } ?? .init("템플릿 ID", "ID 없음(미등록)"),
                        .init("변수", x.vars.arr.map { "#{\($0.name.str)}" }.joined(separator: " ")), .init("버튼", x.button.str),
                        .init("코드 연결", x.linked.bool ? "연결됨" : "없음"), .init("누적 발송", "\(x["sent"].int.comma)건"),
                    ])
                }
            } else if feed.data == nil { AdDetailSkeleton() } else { FTEmpty("이 템플릿이 이제 없어요").frame(minHeight: 260) }
        }
        .tmDetail(feed)
    }
    @ViewBuilder private func tags(_ x: J) -> some View {
        AdTag(x.to.str, .tm(x.toTone.str))
        AdTag("솔라피 \(x.review.str)", TmAlimtalkPage.tone(x.review.str))
        if !x.used.bool { AdTag("미사용") }
    }
    /// 맥 — 웹의 카카오톡 카드(하늘 바탕 · 노란 머리)
    private func deskCard(_ x: J) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("알림톡 도착").ft(13, .semibold, Color(ft: 0x3C1E1E)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 9).background(Color(ft: 0xFEE500))
                if let title = x.title.text { Text(title).ft(16, .bold, DA.ink, lh: 1.4).padding(.horizontal, 14).padding(.top, 14) }
                if let sub = x.subtitle.text { Text(sub).ft(13, .regular, Color(ft: 0x767676)).padding(.horizontal, 14).padding(.top, 4) }
                Text(words(x, 14)).ft(14, .regular, DA.ink, lh: 1.55).padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 16)
                if let button = x.button.text { Text(button).ft(14, .medium, DA.ink, lh: 1.45).frame(maxWidth: .infinity).padding(.vertical, 10).background(Color(ft: 0xF5F5F5), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).padding(.horizontal, 14).padding(.bottom, 14) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).frame(maxWidth: 300)
            Text(FTDate.text(Date(), "a h:mm")).ft(11.5, .regular, Color(ft: 0x5B6B79)).fixedSize()
        }
        .padding(.horizontal, 14).padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xBACEE0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func card(_ x: J) -> some View {
        HStack(alignment: .bottom, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text("알림톡 도착").ft(13, .semibold, Color(ft: 0x3C1E1E)).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).frame(height: 34).background(Color(ft: 0xFEE500))
                VStack(alignment: .leading, spacing: 8) {
                    if let title = x.title.text { Text(title).ft(18, .bold, .ftInk, lh: 1.35) }
                    if let sub = x.subtitle.text { Text(sub).ft(13, .medium, .ftHint) }
                    Text(words(x)).ft(15, .regular, .ftInk2, lh: 1.5)
                    if let button = x.button.text { Text(button).ft(14, .semibold, .ftInk2).frame(maxWidth: .infinity).frame(height: 40).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous)) }
                }
                .fixedSize(horizontal: false, vertical: true)
                .padding(14)
            }
            .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .frame(maxWidth: 300)
            Text(FTDate.text(Date(), "a h:mm")).ft(12, .regular, .ftSub).fixedSize()
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xDCE6F0), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    /// #{변수} 자리는 파랗게 — 견본 값이거나 변수 그대로
    private func words(_ x: J, _ size: CGFloat = 15) -> AttributedString {
        let sample = Dictionary(x.vars.arr.map { ($0.name.str, $0.sample.str) }, uniquingKeysWith: { a, _ in a })
        var out = AttributedString(), rest = Substring(x["body"].str)
        while let from = rest.range(of: "#{"), let to = rest[from.upperBound...].range(of: "}") {
            out += AttributedString(rest[..<from.lowerBound])
            let key = String(rest[from.upperBound..<to.lowerBound])
            var v = AttributedString(raw == "raw" ? "#{\(key)}" : sample[key].flatMap { $0.isEmpty ? nil : $0 } ?? "#{\(key)}")
            v.foregroundColor = .ftBlueDeep
            v.font = .ft(size, .semibold)
            out += v
            rest = rest[to.upperBound...]
        }
        return out + AttributedString(rest)
    }
}
