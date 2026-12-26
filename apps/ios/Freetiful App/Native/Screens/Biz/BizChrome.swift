import SwiftUI

/// 비즈 공통 머리줄 — 늘 불투명한 흰 줄(로고 · KO|EN · 비즈 · 프리티풀로). 내리면 아래 가는 금만 생긴다(웹 BizHeader)
struct BizHeader: View {
    static let height: CGFloat = 56
    /// 조금이라도 내렸는가
    var scrolled = false
    let onLogo: () -> Void
    @Environment(\.ftNav) private var nav

    var body: some View {
        HStack(spacing: 14) {
            Button { FTHaptic.tap(); onLogo() } label: {
                Image("web-logo-prettyful").resizable().scaledToFit().frame(height: 24).frame(maxHeight: .infinity).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(bt("프리티풀 비즈 홈", "Freetiful Biz home", "Freetiful Biz ホーム", "Freetiful Biz 首页"))
            Spacer(minLength: 0)
            BizLangPill()
            HStack(spacing: 16) {
                Button { FTHaptic.tap(); onLogo() } label: { word(bt("비즈", "Biz", "ビズ", "企业"), .bold, .ftInk) }
                Button { FTHaptic.tap(); nav.tab("home") } label: { word(bt("프리티풀로", "Freetiful", "Freetifulへ", "去Freetiful"), .semibold, .ftMute) }
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .frame(height: Self.height)
        .frame(maxWidth: 1100)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) {
            Color.white.ignoresSafeArea()
                .overlay(alignment: .bottom) { Color.ftLine.frame(height: 0.5).opacity(scrolled ? 1 : 0).ignoresSafeArea(edges: .horizontal) }
        }
        .animation(.easeOut(duration: 0.25), value: scrolled)
    }
    private func word(_ s: String, _ weight: FTWeight, _ color: Color) -> some View {
        Text(s).ft(16, weight, color, ls: -0.3).fixedSize().frame(maxHeight: .infinity).contentShape(.rect)
    }
}

/// KO | EN 알약 — 흰 칸이 미끄러져 옮겨 간다. 일본어 · 중국어는 길게 눌러 고른다
struct BizLangPill: View {
    @State private var language = BizLanguage.shared
    var body: some View {
        let index = language.now == .ko ? 0 : language.now == .en ? 1 : -1
        ZStack(alignment: .leading) {
            Capsule().fill(.white).shadow(color: Color(ft: 0x001733, 0.12), radius: 1.5, y: 1)
                .frame(width: 32, height: 24).offset(x: index == 1 ? 32 : 0).opacity(index < 0 ? 0 : 1)
            HStack(spacing: 0) {
                ForEach([BizLang.ko, .en], id: \.self) { lang in
                    Button { FTHaptic.select(); language.now = lang } label: {
                        Text(lang.rawValue.uppercased()).ft(12, language.now == lang ? .bold : .semibold, language.now == lang ? .ftInk : .ftHint, ls: -0.1)
                            .frame(width: 32, height: 24).contentShape(.rect.inset(by: -8))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.label)
                    .accessibilityAddTraits(language.now == lang ? .isSelected : [])
                }
            }
        }
        .padding(3)
        .ftButtonGlass(Color.ftFill, in: .capsule)
        .contextMenu {
            ForEach(BizLang.allCases, id: \.self) { lang in
                Button { language.now = lang } label: { if language.now == lang { Label(lang.label, systemImage: "checkmark") } else { Text(lang.label) } }
            }
        }
        .animation(.spring(duration: 0.38, bounce: 0.25), value: language.now)
    }
}

/// 비즈 하위 화면 맨 아래 — '더 알아보기' 카드 + 회사 한 줄(웹 BizPageFooter). current = 지금 화면(그 카드는 뺀다)
struct BizPageFooter: View {
    var current = ""
    @Environment(\.ftNav) private var nav
    @State private var width: CGFloat = 0

    private struct More: Identifiable { let id: String, path: String, icon: String, title: BizText, desc: BizText }
    private static let more: [More] = [
        More(id: "ceo", path: "/biz/ceo", icon: "lu-MessageSquareQuote", title: .init("CEO 인사말", "CEO's message", "CEO 挨拶", "CEO 致辞"),
             desc: .init("프리티풀이 웨딩홀과 기업행사에 전하는 이야기", "What Freetiful promises wedding halls and corporate events", "式場と企業イベントへの Freetiful の想い", "Freetiful 写给婚礼堂与企业活动的话")),
        More(id: "history", path: "/biz/history", icon: "lu-Milestone", title: .init("연혁", "Milestones", "沿革", "发展历程"),
             desc: .init("설립부터 웨딩홀 제휴까지 걸어온 길", "From our founding to wedding hall partnerships", "設立から式場提携までの歩み", "从成立到婚礼堂合作的历程")),
        More(id: "clients", path: "/biz/clients", icon: "lu-Building2", title: .init("고객사", "Clients", "取引先", "客户"),
             desc: .init("프리티풀 진행자와 함께한 기업 · 웨딩 파트너", "Companies and wedding partners we have worked with", "Freetiful の司会者と歩んだ企業・ウェディングパートナー", "与 Freetiful 主持人合作过的企业与婚礼伙伴")),
        More(id: "news", path: "/biz/news", icon: "lu-Newspaper", title: .init("뉴스·소식", "News", "ニュース", "新闻资讯"),
             desc: .init("프리티풀의 새 소식과 공지", "The latest news and announcements", "最新ニュースとお知らせ", "最新动态与公告")),
        More(id: "faq", path: "/biz/faq", icon: "lu-CircleHelp", title: .init("자주 묻는 질문", "FAQ", "よくある質問", "常见问题"),
             desc: .init("섭외 · 결제 · 환불까지 먼저 확인해 보세요", "Booking, payment and refunds at a glance", "依頼・決済・返金をまとめて確認", "预约、支付、退款一目了然")),
    ]

    var body: some View {
        let items = Array(Self.more.filter { $0.id != current }.prefix(4))
        VStack(alignment: .leading, spacing: 0) {
            Text(bt("프리티풀 비즈 더 알아보기", "More about Freetiful Biz", "Freetiful Biz をもっと知る", "进一步了解 Freetiful Biz")).ft(22, .bold, .ftInk, lh: 1.4, ls: -0.5)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: width >= 620 ? 2 : 1), spacing: 12) {
                ForEach(items) { card($0) }
            }
            .padding(.top, 24)
            Color.ftFill.frame(height: 1).padding(.top, 56)
            Image("web-logo-prettyful").resizable().scaledToFit().frame(height: 20).opacity(0.8).padding(.top, 32)
            Text(bt("서울시 중구 퇴계로36길 2, 충무로관 본관 130호", "Room 130, Chungmuro-gwan Main Building, 2 Toegye-ro 36-gil, Jung-gu, Seoul", "ソウル特別市中区退渓路36ギル2, 忠武路館本館130号", "首尔市中区退溪路36街2, 忠武路馆本馆130号") + "\nfreetiful2025@gmail.com")
                .ft(13, .regular, .ftHint, lh: 1.6).padding(.top, 12)
            HStack(spacing: 20) {
                link(bt("비즈 홈", "Biz home", "ビズ ホーム", "企业首页"), "/biz")
                link(bt("문의하기", "Contact", "お問合せ", "咨询"), "/biz/inquiry")
                link(bt("인재채용", "Careers", "採用情報", "人才招聘"), "/careers")
                Button { nav.tab("home") } label: { linkLabel(bt("프리티풀 홈", "Freetiful home", "Freetiful ホーム", "Freetiful 首页")) }.buttonStyle(.plain)
            }
            .padding(.top, 12)
            Text("Copyright © Freetiful. All rights reserved.").ft(12, .regular, .ftMute).padding(.top, 20)
        }
        .padding(.horizontal, 20).padding(.top, 80).padding(.bottom, 48)
        .frame(maxWidth: 1100, alignment: .leading)
        .frame(maxWidth: .infinity)
        .background(.white)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private func card(_ m: More) -> some View {
        Button { nav.push(m.path) } label: {
            HStack(spacing: 16) {
                Image(m.icon).resizable().renderingMode(.template).scaledToFit().frame(width: 22, height: 22).foregroundStyle(Color.ftBlue)
                    .frame(width: 44, height: 44).background(.white, in: .rect(cornerRadius: 14, style: .continuous)).shadow(color: Color(ft: 0x001733, 0.06), radius: 1, y: 1)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(m.title.now).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.3)
                        Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .bold)).foregroundStyle(Color.ftMute)
                    }
                    Text(m.desc.now).ft(14, .medium, .ftHint, lh: 1.5)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(20)
            .frame(maxHeight: .infinity)
            .background(Color.ftFillSoft, in: .rect(cornerRadius: 24, style: .continuous))
        }
        .buttonStyle(FTPress())
    }
    private func link(_ text: String, _ path: String) -> some View { Button { nav.push(path) } label: { linkLabel(text) }.buttonStyle(.plain) }
    private func linkLabel(_ text: String) -> some View { Text(text).ft(13, .semibold, .ftSub).padding(.vertical, 8).contentShape(.rect) }
}
