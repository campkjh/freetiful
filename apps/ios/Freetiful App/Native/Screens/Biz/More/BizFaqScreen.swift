import SwiftUI

/// 비즈 자주 묻는 질문 — 웹 biz/faq. 검색 · 묶음 칩(머리줄 아래 붙음) · 접었다 펴는 질문 카드
struct BizFaqScreen: View {
    @State private var category = "all"
    @State private var query = ""
    @State private var open: String? = "hall"
    /// 칩 줄이 머리줄 아래 붙었는가
    @State private var pinned = false
    @FocusState private var typing: Bool
    @Environment(\.ftNav) private var nav

    private struct Item: Identifiable { let id: String, question: String, answer: String }
    /// 지금 언어의 글자로 거른다
    private var items: [Item] {
        let word = query.trimmingCharacters(in: .whitespaces).lowercased()
        return BizFaqCopy.items.filter { category == "all" || $0.category == category }
            .map { Item(id: $0.id, question: $0.q.now, answer: $0.a.now) }
            .filter { word.isEmpty || $0.question.lowercased().contains(word) || $0.answer.lowercased().contains(word) }
    }

    var body: some View {
        let word = query.trimmingCharacters(in: .whitespaces)
        ScrollViewReader { proxy in
            BizSubPage(title: BizFaqCopy.eyebrow.now, current: "faq") {
                VStack(spacing: 0) {
                    BizSubHead(eyebrow: BizFaqCopy.eyebrow.now, title: BizFaqCopy.title.now, lead: BizFaqCopy.lead.now, leadWidth: 800).padding(.bottom, -8)
                    search.padding(.horizontal, BizWidth.roomy ? 32 : 24).bizSubRise(24, 0.24)
                }
                .frame(maxWidth: 880)
                .padding(.bottom, 20)

                Section {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("faq-list")
                        list(word)
                            .padding(.horizontal, BizWidth.gutter)
                            .id("\(category)|\(word.isEmpty)")
                        ask.padding(.horizontal, BizWidth.gutter).padding(.top, BizWidth.pick(56, 80))
                    }
                    .frame(maxWidth: 880)
                    .padding(.top, 4)
                } header: { chips { proxy.scrollTo("faq-list", anchor: UnitPoint(x: 0.5, y: 0.1)) } }
            }
        }
    }

    private var search: some View {
        HStack(spacing: 10) {
            FTIcon("lu-Search", 20, .ftHint)
            TextField("", text: $query, prompt: Text(BizFaqCopy.searchHint.now).foregroundStyle(Color.ftHint))
                .font(.ft(16, .medium)).foregroundStyle(Color.ftInk)
                .autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search)
                .focused($typing)
                .accessibilityLabel(BizFaqCopy.searchLabel.now)
            if !query.isEmpty {
                Button { query = "" } label: { FTIcon("lu-X", 16, .ftHint).frame(width: 32, height: 32).contentShape(.rect) }
                    .buttonStyle(FTPress(scale: 0.9)).accessibilityLabel(BizFaqCopy.clear.now).transition(.opacity)
            }
        }
        .padding(.leading, 16).padding(.trailing, 10)
        .frame(height: BizWidth.pick(56, 60))
        .background(Color.ftFill, in: .rect(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.ftBlue, lineWidth: 2).opacity(typing ? 1 : 0))
        .contentShape(.rect)
        .onTapGesture { typing = true }
        .animation(.easeOut(duration: 0.15), value: typing)
        .animation(.easeOut(duration: 0.15), value: query.isEmpty)
    }

    /// 묶음 칩 — 붙어 있을 때 고르면 목록 맨 위가 칩 줄 바로 아래로 온다
    private func chips(_ toList: @escaping () -> Void) -> some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(BizFaqCopy.categories, id: \.id) { c in
                        let on = c.id == category
                        Button {
                            guard !on else { return }
                            FTHaptic.select()
                            category = c.id
                            open = nil
                            withAnimation(.ftOut(0.4)) { row.scrollTo(c.id, anchor: .center) }
                            if pinned { withAnimation(.ftOut(0.45)) { toList() } }
                        } label: {
                            Text(c.label.now).ft(15, .semibold, on ? .white : .ftInk3, ls: -0.2).lineLimit(1)
                                .padding(.horizontal, 16).frame(height: 40)
                                .ftButtonGlass(on ? Color.ftInk : .ftFill, in: .capsule)
                                .animation(.easeOut(duration: 0.2), value: on)
                        }
                        .buttonStyle(FTPress(scale: 0.96))
                        .accessibilityAddTraits(on ? .isSelected : [])
                        .id(c.id)
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, BizWidth.roomy ? 32 : 24)
                .padding(.vertical, 12)
            }
            .ftChipScroll()
        }
        .frame(maxWidth: 880)
        .frame(maxWidth: .infinity)
        .background(alignment: .bottom) { Color.white.frame(height: pinned ? 260 : nil) }   // 붙으면 머리줄 뒤까지 흰 바탕
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).minY < 1 } action: { pinned = $0 }
    }

    @ViewBuilder private func list(_ word: String) -> some View {
        let items = items
        if items.isEmpty {
            VStack(spacing: 6) {
                Text(BizFaqCopy.emptyTitle.now).ft(17, .semibold, .ftInk, lh: 1.5)
                Text(BizFaqCopy.emptyDesc.now).ft(15, .regular, .ftHint, lh: 1.5)
            }
            .multilineTextAlignment(.center)
            .padding(.horizontal, 24).padding(.vertical, 52)
            .frame(maxWidth: .infinity)
            .background(Color.ftFillSoft, in: .rect(cornerRadius: 24, style: .continuous))
            .mySlide(0, from: 0)
        } else {
            VStack(spacing: 12) {
                ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                    BizFaqCard(question: item.question, answer: item.answer, word: word, open: open == item.id) {
                        withAnimation(.ftSlide(0.38)) { open = open == item.id ? nil : item.id }
                    }
                    .mySlide(min(i, 8), from: 0, step: 0.045)
                }
            }
        }
    }

    private var ask: some View {
        let wide = BizWidth.wide
        let layout = wide ? AnyLayout(HStackLayout(spacing: 32)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 28))
        return layout {
            VStack(alignment: .leading, spacing: 8) {
                Text(BizFaqCopy.askTitle.now).ft(wide ? 28 : 22, .bold, .ftInk, lh: 1.4, ls: -0.5)
                Text(BizFaqCopy.askDesc.now).ft(wide ? 17 : 15, .medium, .ftInk3, lh: 1.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            BizPairButtons(second: BizFaqCopy.mail.now, first: BizFaqCopy.ask.now, onSecond: { nav.open("mailto:freetiful2025@gmail.com") }, onFirst: { nav.push("/biz/inquiry") })
                .frame(maxWidth: wide ? 320 : .infinity)
        }
        .padding(.horizontal, wide ? 40 : 24).padding(.vertical, wide ? 44 : 34)
        .background(Color(ft: 0xF2F7FF), in: .rect(cornerRadius: 28, style: .continuous))
        .bizSubRise(32)
    }
}

/// 질문 카드 — 닫힘은 옅은 회색, 펴면 흰 카드로 떠오른다
private struct BizFaqCard: View {
    let question: String
    let answer: String
    /// 찾는 말(옅은 파랑으로 칠한다)
    let word: String
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        let wide = BizWidth.wide
        VStack(alignment: .leading, spacing: 0) {
            Button { FTHaptic.tap(); toggle() } label: {
                HStack(alignment: .firstTextBaseline, spacing: wide ? 16 : 12) {
                    Text("Q").ft(wide ? 19 : 17, .bold, open ? .ftBlue : .ftMute, lh: 1.5).accessibilityHidden(true)
                    Text(marked(question)).ft(wide ? 19 : 17, .semibold, .ftInk, lh: 1.5, ls: -0.3).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.down").font(.system(size: 14, weight: .semibold)).foregroundStyle(open ? Color.ftBlue : .ftMute)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, wide ? 28 : 20).padding(.vertical, wide ? 22 : 18)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(open ? bt("펼침", "Expanded", "展開", "已展开") : bt("접힘", "Collapsed", "折りたたみ", "已收起"))
            if open {
                Text(marked(answer)).ft(wide ? 17 : 16, .medium, .ftInk3, lh: 1.75, ls: -0.2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, wide ? 60 : 46).padding(.trailing, wide ? 28 : 20).padding(.bottom, wide ? 24 : 20)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(open ? Color.white : .ftFillSoft)
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white)
                .shadow(color: Color(ft: 0x001B37, open ? 0.1 : 0), radius: 14, y: 10)
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.ftLine, lineWidth: 1.5).opacity(open ? 1 : 0))
    }

    private func marked(_ text: String) -> AttributedString {
        var out = AttributedString(text)
        guard !word.isEmpty else { return out }
        var from = out.startIndex
        while from < out.endIndex, let hit = out[from...].range(of: word, options: .caseInsensitive) {
            out[hit].backgroundColor = Color.ftBlueSoft
            out[hit].foregroundColor = Color(ft: 0x1B64DA)
            from = hit.upperBound
        }
        return out
    }
}
