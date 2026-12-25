import SwiftUI

// 고객센터 · 약관 및 정책 · 자주 묻는 질문

// MARK: - 고객센터

struct MySupportScreen: View {
    @Environment(\.ftNav) private var nav

    var body: some View {
        MyPage("고객센터", "궁금한 점을 편하게 물어보세요") {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 6) {
                        FTIcon("ic-Clock", 16, .ftBlue)
                        Text("운영시간").ft(14, .bold, Color(ft: 0x2B313D))
                    }
                    Text("평일 09:00 ~ 18:00").ft(15, .medium, .ftInk3).padding(.top, 8)
                    Text("점심 12:00 ~ 13:00 · 주말 및 공휴일 휴무").ft(13, .regular, .ftHint).padding(.top, 3)
                }
                .padding(20)
                .frame(maxWidth: .infinity, alignment: .leading)
                .myCard()
                .mySlide(0)

                VStack(alignment: .leading, spacing: 0) {
                    MySectionTitle("문의하기")
                    VStack(spacing: 10) {
                        MyLink(title: "전화 문의", hint: "02-765-8882") { nav.open("tel:02-765-8882") } icon: { phone }
                        MyLink(title: "이메일 문의", hint: "freetiful2025@gmail.com") { nav.open("mailto:freetiful2025@gmail.com") } icon: { mail }
                        MyLink(title: "카카오톡 문의", hint: "프리티풀 카카오톡 채널") { nav.open("https://pf.kakao.com/_axbJmn/chat") } icon: { FTIcon("icon-brand-kakao-talk", 24) }
                    }
                }
                .mySlide(1)

                VStack(alignment: .leading, spacing: 0) {
                    MySectionTitle("자주 찾는 안내")
                    VStack(spacing: 10) {
                        MyLink("자주 묻는 질문 (FAQ)") { nav.push("/my/faq") }
                        MyLink("공지사항") { nav.push("/my/announcements") }
                        MyLink("플랫폼 환불 규정") { nav.push("/terms/refund") }
                    }
                }
                .mySlide(2)
            }
        }
    }

    private var phone: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(Color.ftBlue).frame(width: 13, height: 19)
            .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 1).fill(.white.opacity(0.3)).frame(width: 7.5, height: 8.5).padding(.top, 2.8) }
            .overlay(alignment: .bottom) { Capsule().fill(.white.opacity(0.6)).frame(width: 5.6, height: 1.4).padding(.bottom, 3.2) }
    }
    private var mail: some View {
        RoundedRectangle(cornerRadius: 3.5, style: .continuous).fill(Color(ft: 0xF59E0B)).frame(width: 20, height: 14)
            .overlay {
                Path { p in p.move(to: CGPoint(x: 1, y: 3)); p.addLine(to: CGPoint(x: 10, y: 8.6)); p.addLine(to: CGPoint(x: 19, y: 3)) }
                    .stroke(.white.opacity(0.75), style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
            }
    }
}

// MARK: - 약관 및 정책

struct MyTermsScreen: View {
    struct Item: Identifiable { let id: String, title: String, date: String }
    /// 서버가 비어 있을 때 보일 기본 목록(웹 lib/policies/default-policies)
    private static let base = [
        Item(id: "service", title: "서비스 이용약관", date: "2026.03.22"), Item(id: "refund", title: "플랫폼 환불 규정", date: "2026.08.23"),
        Item(id: "privacy", title: "개인정보 수집 및 이용약관", date: "2026.03.22"), Item(id: "third-party", title: "개인정보 제3자 제공 동의서", date: "2026.03.22"),
        Item(id: "electronic-finance", title: "전자금융거래 이용약관", date: "2026.03.22"), Item(id: "marketing", title: "마케팅 정보 수신 동의", date: "2026.03.22"),
        Item(id: "meta-ads", title: "META 광고 데이터 처리 약관", date: "2026.03.22"),
    ]
    @Environment(\.ftNav) private var nav
    @State private var data = FTResource<[Item]>("policies", fetch: { try await FTAPI.get("/policies") }, map: { j in
        j.rows.compactMap { p in p.slug.text.map { Item(id: $0, title: p.title.str, date: FTDate.text(p.effectiveDate.date, "yyyy.MM.dd")) } }
    })

    var body: some View {
        let items = data.value.flatMap { $0.isEmpty ? nil : $0 } ?? Self.base
        MyPage("약관 및 정책", "서비스 이용에 필요한 약관과 정책이에요") {
            VStack(spacing: 10) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    MyLink(item.title, hint: "시행일 \(item.date.isEmpty ? "-" : item.date)") { nav.push("/terms/\(item.id)") }.mySlide(i)
                }
                Text("프리티풀 | 대표 서나웅\n개인정보 보호책임자 김정훈 이사 (운영관리팀)\n고객문의 Jaicylab0110@gmail.com")
                    .ft(12, .regular, Color(ft: 0xA4ABBA), lh: 1.9).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 16)
                    .mySlide(items.count)
            }
        }
        .task { await data.load() }
    }
}

// MARK: - 자주 묻는 질문

struct MyFaqScreen: View {
    struct Item: Identifiable { let id: String, category: String, question: String, answer: String, order: Int }
    private static let order = ["서비스 이용", "퀵매칭·견적", "채팅·예약", "결제·환불", "웨딩숲(커뮤니티)", "사회자·파트너", "계정·알림"]

    @Environment(\.ftScreen) private var screen
    @State private var data = FTResource<[Item]>("faqs", fetch: { try await FTAPI.get("/faqs") }, map: { j in
        j.rows.map { Item(id: $0.id.str, category: $0.category.str, question: $0.question.str, answer: $0.answer.str, order: $0.displayOrder.int) }
    })
    @State private var search = ""
    @State private var category = ""
    @State private var openId: String?
    @Namespace private var pill

    private var groups: [(name: String, items: [Item])] {
        func rank(_ c: String) -> Int { Self.order.firstIndex(of: c) ?? Self.order.count }
        var names: [String] = []
        for f in data.value ?? [] where !names.contains(f.category) { names.append(f.category) }
        return names.enumerated().sorted { (rank($0.element), $0.offset) < (rank($1.element), $1.offset) }.map { _, name in
            (name, (data.value ?? []).filter { $0.category == name }.sorted { $0.order < $1.order })
        }
    }

    var body: some View {
        let rail = FTLayout.shared.hasRail
        let all = groups
        let word = search.trimmingCharacters(in: .whitespaces).lowercased()
        let shown = all.filter { category.isEmpty || $0.name == category }.map { g in
            (name: g.name, items: word.isEmpty ? g.items : g.items.filter { $0.question.lowercased().contains(word) || $0.answer.lowercased().contains(word) })
        }.filter { !$0.items.isEmpty }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                    MyHead(title: "자주 묻는 질문", sub: "궁금한 내용을 먼저 찾아보세요")
                        .padding(.horizontal, 24).padding(.top, rail ? 20 : 4).padding(.bottom, 18).id("faq-top")
                    Section {
                        VStack(alignment: .leading, spacing: 24) {
                            if data.showsSkeleton { ForEach(0..<5, id: \.self) { _ in FTSkeleton(nil, 60, radius: 16) } }
                            else if data.value == nil { FTErrorView(message: data.error ?? "") { Task { await data.load(force: true) } }.frame(minHeight: 320) }
                            else if shown.isEmpty {
                                MyEmpty(title: data.value?.isEmpty == true ? "등록된 FAQ가 없습니다" : "검색 결과가 없습니다",
                                        message: data.value?.isEmpty == true ? "준비되는 대로 안내드릴게요." : "다른 검색어로 찾아보시거나 고객센터로 문의해 주세요.", icon: "co-EmptySearch")
                            }
                            ForEach(Array(shown.enumerated()), id: \.element.name) { i, group in
                                VStack(alignment: .leading, spacing: 0) {
                                    MySectionTitle(group.name)
                                    VStack(spacing: 10) { ForEach(group.items) { row($0) } }
                                }
                                .mySlide(i)
                            }
                        }
                        .padding(.horizontal, 24)
                        .padding(.top, 14)
                        .id(category)
                    } header: { finder(all.map(\.name)) }
                }
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("faq-top", anchor: .top) } }
        }
        .background(Color.white.ignoresSafeArea())
        .ftBar("자주 묻는 질문", style: rail ? .hidden : .clear)
        .task { await data.load() }
    }

    /// 검색칸 + 분류 — 밀어도 위에 붙어 있다
    private func finder(_ names: [String]) -> some View {
        VStack(spacing: 8) {
            FTSearchField("궁금한 내용을 검색해보세요", text: $search).padding(.horizontal, 24)
            if !names.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 4) {
                            ForEach([""] + names, id: \.self) { name in
                                let on = category == name
                                Button {
                                    FTHaptic.select()
                                    withAnimation(.ftSnappy) { category = name; openId = nil }
                                    withAnimation(.ftOut(0.3)) { proxy.scrollTo(name, anchor: .center) }
                                } label: {
                                    Text(name.isEmpty ? "전체" : name).ft(14, on ? .bold : .semibold, on ? Color(ft: 0x2B313D) : .ftHint)
                                        .padding(.horizontal, 13).frame(height: 36)
                                        .background {
                                            if on {
                                                RoundedRectangle(cornerRadius: 11, style: .continuous).fill(.white).shadow(color: .black.opacity(0.07), radius: 3, y: 1)
                                                    .matchedGeometryEffect(id: "faq-pill", in: pill)
                                            }
                                        }
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                .id(name)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(4)
                    }
                    .background(Color.ftFill)
                    .clipShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
                    .padding(.horizontal, 24)
                }
            }
        }
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(Color.white)
        .mySubIn()
    }

    private func row(_ item: Item) -> some View {
        let on = openId == item.id
        return VStack(alignment: .leading, spacing: 0) {
            Button {
                FTHaptic.tap()
                withAnimation(.ftOut(0.35)) { openId = on ? nil : item.id }
            } label: {
                HStack(spacing: 16) {
                    Text(item.question).ft(17, .semibold, on ? .ftInk : .ftInk2, lh: 1.4).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute).rotationEffect(.degrees(on ? 180 : 0))
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
                .frame(minHeight: 60)
                .contentShape(Rectangle())
            }
            .buttonStyle(FTRowPress(color: .ftFillSoft))
            if on {
                VStack(alignment: .leading, spacing: 14) {
                    Rectangle().fill(Color.ftFill).frame(height: 1)
                    MyFaqAnswer(text: item.answer)
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 18)
                .transition(.opacity)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .myCard()
        .accessibilityValue(on ? "펼쳐짐" : "접힘")
    }
}

/// 답 속 약관 이름은 눌러서 바로 연다
private struct MyFaqAnswer: View {
    let text: String
    private static let links: [(pattern: String, path: String)] = [
        ("플랫폼\\s?환불\\s?규정|환불\\s?규정", "/terms/refund"), ("서비스\\s?이용약관|이용약관", "/terms/service"),
        ("개인정보\\s?처리방침|개인정보\\s?수집\\s?및\\s?이용약관", "/terms/privacy"),
    ]
    var body: some View {
        Text(rich).font(.ft(15)).tracking(-0.2).lineSpacing(8).foregroundStyle(Color.ftInk3).tint(.ftBlue)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .environment(\.openURL, OpenURLAction { FTLinkText.open($0) })
    }
    private var rich: AttributedString {
        var out = FTLinkText.attributed(text, .ftBlue)
        // 긴 이름(개인정보 …)이 먼저 — 짧은 이름이 그 안을 덮지 않게
        for (pattern, path) in Self.links.reversed() {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            for m in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
                guard let r = Range(m.range, in: text), let a = AttributedString.Index(r.lowerBound, within: out), let b = AttributedString.Index(r.upperBound, within: out),
                      out[a..<b].runs.allSatisfy({ $0.link == nil }) else { continue }
                out[a..<b].link = URL(string: FTAPI.webBase + path)
                out[a..<b].foregroundColor = .ftBlue
                out[a..<b].font = .ft(15, .bold)
                out[a..<b].underlineStyle = .single
            }
        }
        return out
    }
}
