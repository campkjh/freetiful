import SwiftUI

/// 검색 — 웹 (main)/search. 돋보기가 벌어지듯 칸이 열리고, 결과는 기기에 있는 목록에서 바로 → 서버 결과를 뒤에서 더한다
struct SearchScreen: View {
    static let words = ["결혼식", "기업행사", "돌잔치", "송년회", "컨퍼런스", "레크리에이션", "체육대회", "팀빌딩", "쇼호스트", "영어"]
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var text: String
    @State private var recent = FTStore.list("search.recent")
    @State private var remote: [FTPro] = []
    @State private var asking = false
    @State private var open = false
    @State private var scrolled = false
    @State private var width: CGFloat = 0
    @FocusState private var typing: Bool
    private static let limit = 30

    init(_ c: FTRoutes.Context) { _text = State(initialValue: c["q"]) }

    private var q: String { text.trimmingCharacters(in: .whitespaces).lowercased() }
    private var results: [FTPro] {
        guard !q.isEmpty else { return [] }
        var seen = Set<String>()
        return Array((Self.local(FTPro.feed.value ?? [], q) + remote).filter { seen.insert($0.id).inserted }.prefix(Self.limit))
    }

    var body: some View {
        let list = results
        VStack(spacing: 0) {
            head
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        if q.isEmpty { start } else if !list.isEmpty { found(list) } else if asking { waiting } else { nothing }
                    }
                    .padding(.bottom, 48)
                    .ftReadable(width >= 760 ? 940 : 720)
                }
                .scrollDismissesKeyboard(.immediately)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 4 } action: { _, next in withAnimation(.easeOut(duration: 0.3)) { scrolled = next } }
                .onChange(of: q) { _, _ in proxy.scrollTo("top", anchor: .top) }
                .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
            }
        }
        .background(Color.white.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .ftBar("검색", style: .hidden)
        .task { await FTPro.feed.load(fresh: 120) }
        .task(id: q) { await ask() }
        .onAppear {
            guard !open else { return }
            withAnimation(.ftOut(0.62)) { open = true }
            if text.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { typing = true } }
        }
    }

    // MARK: 머리

    private var head: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                if !FTLayout.shared.hasRail {
                    Button { FTHaptic.tap(); nav.pop() } label: { Image(systemName: "chevron.left").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ftInk).frame(width: 44, height: 44).ftGlass(Circle(), interactive: true) }
                        .buttonStyle(FTPress())
                        .accessibilityLabel("뒤로")
                }
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    field.frame(maxWidth: open ? .infinity : 48)
                }
            }
            .padding(.leading, FTLayout.shared.hasRail ? 16 : 12).padding(.trailing, 16)
            .frame(height: 60)
            .frame(maxWidth: width >= 760 ? 940 : 720)
            .frame(maxWidth: .infinity)
            Rectangle().fill(Color.ftFill).frame(height: 1).opacity(scrolled ? 1 : 0)
        }
    }

    private var field: some View {
        HStack(spacing: 10) {
            FTIcon("ic-Search", 19, .ftHint)
            TextField("", text: $text, prompt: Text("이름, 행사, 지역으로 검색").font(.ft(17)).foregroundStyle(Color.ftHint))
                .font(.ft(17, .medium)).foregroundStyle(Color.ftInk)
                .autocorrectionDisabled().textInputAutocapitalization(.never)
                .submitLabel(.search)
                .focused($typing)
                .onSubmit { remember(text) }
                .opacity(open ? 1 : 0)
            if !text.isEmpty {
                Button { FTHaptic.tap(); text = ""; typing = true } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 20)).foregroundStyle(Color(ft: 0xC9CED6)).frame(width: 32, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("검색어 지우기")
                    .transition(.scale(scale: 0.4).combined(with: .opacity))
            }
        }
        .padding(.leading, 14).padding(.trailing, text.isEmpty ? 14 : 6)
        .frame(height: 48)
        .background(typing ? Color(ft: 0xEDEFF2) : .ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture { typing = true }
        .animation(.spring(duration: 0.3, bounce: 0.3), value: text.isEmpty)
    }

    // MARK: 처음 — 최근 · 추천

    private var start: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("최근 검색").ft(18, .bold, .ftInk)
                Spacer()
                if !recent.isEmpty {
                    Button { FTHaptic.tap(); withAnimation(.ftOut(0.24)) { recent = [] }; FTStore.set("search.recent", nil) } label: { Text("전체 삭제").ft(14, .regular, .ftHint).padding(.vertical, 6).contentShape(Rectangle()) }
                        .buttonStyle(FTPress())
                }
            }
            .padding(.horizontal, 20).frame(minHeight: 32)
            if recent.isEmpty {
                Text("최근에 검색한 기록이 없어요").ft(15, .regular, .ftHint).padding(.horizontal, 20).padding(.top, 10).transition(.opacity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Array(recent.enumerated()), id: \.element) { i, word in
                            HStack(spacing: 0) {
                                Button { pick(word) } label: {
                                    HStack(spacing: 6) {
                                        FTIcon("ic-Clock", 15, .ftMute)
                                        Text(word).ft(15, .medium, .ftInk3).lineLimit(1).frame(maxWidth: 160).fixedSize()
                                    }
                                    .padding(.leading, 14).padding(.trailing, 4).frame(height: 40).contentShape(Rectangle())
                                }
                                Button { FTHaptic.tap(); forget(word) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.ftMute).padding(.leading, 5).padding(.trailing, 13).frame(height: 40).contentShape(Rectangle()) }
                                    .accessibilityLabel("최근 검색어 \(word) 지우기")
                            }
                            .buttonStyle(.plain)
                            .overlay(Capsule().strokeBorder(Color.ftLine))
                            .modifier(FromRight(delay: 0.14 + Double(i) * 0.045))
                            .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.top, 10)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Text("추천 검색어").ft(18, .bold, .ftInk).padding(.horizontal, 20).padding(.top, 36)
            FTFlow(gap: 8, lineGap: 8) {
                ForEach(Array(Self.words.enumerated()), id: \.element) { i, word in
                    chip(word).modifier(FromRight(delay: 0.24 + Double(i) * 0.04))
                }
            }
            .padding(.horizontal, 20).padding(.top, 12)
        }
        .padding(.top, 18)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ word: String, line: Bool = false) -> some View {
        Button { pick(word) } label: {
            Text(word).ft(15, .medium, .ftInk3).padding(.horizontal, 16).frame(height: 40)
                .background(line ? Color.white : .ftFill, in: Capsule()).overlay { if line { Capsule().strokeBorder(Color.ftLine) } }
        }
        .buttonStyle(FTPress(scale: 0.95))
    }

    // MARK: 결과

    private func found(_ list: [FTPro]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            (Text("사회자 ") + Text("\(list.count)").font(.ft(15, .bold)).foregroundStyle(Color.ftBlue) + Text("명")).font(.ft(15)).foregroundStyle(Color.ftSub)
                .contentTransition(.numericText(value: Double(list.count))).animation(.ftSnappy, value: list.count)
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: width >= 760 ? 2 : 1), spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, pro in
                    Button {
                        FTHaptic.tap()
                        remember(text)
                        nav.push("/pros/\(pro.id)", zoom: "search-\(pro.id)", seed: pro)
                    } label: { SearchRow(pro: pro, q: q) }
                        .buttonStyle(FTRowPress())
                        .modifier(FromRight(delay: Double(min(i, 8)) * 0.045))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var waiting: some View {
        VStack(spacing: 0) {
            ForEach(0..<3, id: \.self) { _ in
                HStack(alignment: .top, spacing: 16) {
                    FTSkeleton(72, 92, radius: 14)
                    VStack(alignment: .leading, spacing: 10) {
                        FTSkeleton(112, 18, radius: 6)
                        FTSkeleton(160, 14, radius: 6)
                        HStack(spacing: 4) { FTSkeleton(56, 22, radius: 6); FTSkeleton(64, 22, radius: 6) }
                    }
                    .padding(.top, 4)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 14)
            }
        }
        .padding(.horizontal, 20).padding(.top, 20)
    }

    private var nothing: some View {
        VStack(spacing: 0) {
            Pop { Image("co-EmptySearch").resizable().scaledToFit().frame(width: 72, height: 72) }
            Text("‘\(text.trimmingCharacters(in: .whitespaces))’ 검색 결과가 없어요").ft(18, .bold, .ftInk).multilineTextAlignment(.center).padding(.top, 20).ftRise(0.05)
            Text("이름·행사·지역으로 다시 찾아보세요").ft(15, .regular, .ftHint).padding(.top, 6).ftRise(0.1)
            FTFlow(gap: 8, lineGap: 8, centered: true) { ForEach(Array(Self.words.prefix(6).enumerated()), id: \.element) { i, word in chip(word, line: true).modifier(FromRight(delay: 0.2 + Double(i) * 0.05)) } }
                .frame(maxWidth: 320).padding(.top, 28)
        }
        .padding(.horizontal, 32).padding(.top, 64).frame(maxWidth: .infinity)
    }

    // MARK: 하는 일

    private func ask() async {
        guard !q.isEmpty else { remote = []; asking = false; return }
        asking = true
        try? await Task.sleep(for: .milliseconds(160))
        guard !Task.isCancelled else { return }
        if let j = try? await FTAPI.get("/discovery/pros", ["search": q, "limit": Self.limit, "withTotal": false]), !Task.isCancelled { remote = FTPro.list(j) }
        if !Task.isCancelled { asking = false }
    }

    private func pick(_ word: String) {
        FTHaptic.select()
        typing = false
        withAnimation(.easeOut(duration: 0.2)) { text = word }
        remember(word)
    }
    private func remember(_ word: String) {
        let word = word.trimmingCharacters(in: .whitespaces)
        guard !word.isEmpty else { return }
        recent = Array(([word] + recent.filter { $0 != word }).prefix(10))
        FTStore.set("search.recent", recent)
    }
    private func forget(_ word: String) {
        withAnimation(.ftOut(0.28)) { recent.removeAll { $0 == word } }
        FTStore.set("search.recent", recent)
    }

    /// 기기에 있는 목록에서 점수순 — 이름 > 분류 > 태그 > 지역 > 소개
    static func local(_ pool: [FTPro], _ q: String) -> [FTPro] {
        pool.compactMap { pro -> (FTPro, Int)? in
            let name = pro.name.lowercased()
            func has(_ list: [String]) -> Bool { list.joined(separator: " ").lowercased().contains(q) }
            let score = name == q ? 100 : name.hasPrefix(q) ? 90 : name.contains(q) ? 80 : has(pro.categories) ? 70 : has(pro.tags) ? 65 : has(pro.regions) ? 55
                : has([pro.intro, pro.experience]) ? 45 : has(pro.languages) ? 1 : 0
            return score > 0 ? (pro, score) : nil
        }
        .sorted { ($0.1, $0.0.rating, $0.0.reviews) > ($1.1, $1.0.rating, $1.0.reviews) }
        .prefix(limit).map(\.0)
    }

    private struct Pop<Content: View>: View {
        @ViewBuilder let content: () -> Content
        @State private var on = false
        var body: some View { content().scaleEffect(on ? 1 : 0.5).opacity(on ? 1 : 0).onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.35)) { on = true } } }
    }
    /// 처음 나타날 때만 오른쪽에서 스르륵(이미 있던 줄은 타자를 쳐도 다시 움직이지 않는다)
    private struct FromRight: ViewModifier {
        let delay: Double
        @State private var on = false
        @Environment(\.accessibilityReduceMotion) private var still
        func body(content: Content) -> some View {
            content.opacity(on || still ? 1 : 0).offset(x: on || still ? 0 : 28).onAppear { withAnimation(.ftOut(0.44).delay(delay)) { on = true } }
        }
    }
}

/// 검색 결과 한 줄 — 맞는 글자는 파랑 굵게, 맞는 태그가 앞으로
private struct SearchRow: View {
    let pro: FTPro
    let q: String

    private var tags: [String] {
        var seen = Set<String>()
        let all = (pro.tags + pro.languages.filter { $0.range(of: "[가-힣]", options: .regularExpression) != nil }.map { "\($0) 진행" }).filter { !$0.isEmpty && seen.insert($0).inserted }
        return Array((all.filter(hit) + all.filter { !hit($0) }).prefix(3))
    }
    private func hit(_ s: String) -> Bool { s.lowercased().contains(q) }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            FTImage(pro.avatar.isEmpty ? pro.photo : pro.avatar, side: 92, anchor: UnitPoint(x: 0.5, y: 0.25)).frame(width: 72, height: 92).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .ftZoomSource("search-\(pro.id)", radius: 14)
            VStack(alignment: .leading, spacing: 0) {
                Text(Self.mark(pro.name, q)).ft(17, .bold, .ftInk).lineLimit(1)
                HStack(spacing: 4) {
                    if pro.reviews > 0 {
                        Image(systemName: "star.fill").font(.system(size: 12)).foregroundStyle(Color.ftStar)
                        Text(String(format: "%.1f", pro.rating)).ft(14, .semibold, .ftInk3)
                        Text("(\(pro.reviews))").ft(14, .regular, .ftHint)
                    } else { Text("새로 온 사회자").ft(14, .semibold, .ftBlue) }
                    if pro.career > 0 { dot; Text("경력 \(pro.career)년").ft(14, .regular, .ftHint) }
                    if !pro.region.isEmpty { dot; Text(Self.mark(pro.region == "전국가능" ? "전국" : pro.region, q)).ft(14, .regular, .ftHint) }
                }
                .lineLimit(1).padding(.top, 4)
                if !tags.isEmpty {
                    FTFlow(gap: 4, lineGap: 4, maxLines: 1) {
                        ForEach(tags, id: \.self) { tag in
                            Text(tag).ft(12.5, .semibold, hit(tag) ? .ftBlue : .ftSub).padding(.horizontal, 7).padding(.vertical, 4)
                                .background(hit(tag) ? Color.ftBlueSoft : .ftFill, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                    }
                    .padding(.top, 8)
                }
                if !pro.intro.isEmpty { Text(Self.mark(pro.intro, q)).ft(14.5, .regular, .ftSub).lineLimit(1).padding(.top, 6) }
            }
            .padding(.top, 2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 20).padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
    private var dot: some View { Text("·").ft(14, .regular, .ftDash) }

    static func mark(_ s: String, _ q: String) -> AttributedString {
        var out = AttributedString(s)
        var from = out.startIndex
        while !q.isEmpty, from < out.endIndex, let r = out[from...].range(of: q, options: .caseInsensitive) {
            out[r].foregroundColor = Color.ftBlue
            out[r].inlinePresentationIntent = .stronglyEmphasized
            from = r.upperBound
        }
        return out
    }
}
