import SwiftUI

// 푸리링(프리티풀 AI) — 어드민 판 오른쪽 아래의 구슬. 누르면 오늘 하루 요약이 뜬다(웹 AdminDailyBriefing · AdminAiOrb · AdminAiAnnouncement 와 같은 모양).
// 2시간마다 서버가 새로 정리한다(응답의 expiresAt)

@MainActor @Observable
final class MacBrief {
    static let shared = MacBrief()
    enum Hint { case off, on }
    private(set) var open = false
    private(set) var data: J?
    private(set) var loading = false
    private(set) var failed = false
    /// 첫인사 풍선 — 닫거나 열어 보면 다시 안 뜬다
    private(set) var hint = Hint.off
    @ObservationIgnored private var timer: Task<Void, Never>?
    private var seenKey: String { "ft-admin-puriring-v1:\(FTSession.shared.user?.id ?? "")" }

    func toggle() { open ? close() : show() }
    func show() {
        dropHint()
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.4)) { open = true }
        keep()
    }
    func close() {
        guard open else { return }
        timer?.cancel(); timer = nil
        withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.3)) { open = false }
    }
    /// 열려 있는 동안 — 오래됐으면 새로 받고, 다음 정리 시각에 다시 받는다
    private func keep() {
        timer?.cancel()
        timer = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.open else { return }
                if (self.data?.expiresAt.date ?? .distantPast) <= Date() { await self.load() }
                let wait = max(30, (self.data?.expiresAt.date ?? .distantPast).timeIntervalSinceNow + 2)
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }
    func load() async {
        guard !loading else { return }
        loading = true; failed = false
        defer { loading = false }
        do {
            let j = try await AdAPI.get("/daily-briefing")
            guard j.summary.text != nil, j.today.isObject else { failed = true; return }
            data = j
        } catch { failed = true }
    }
    func waitHint() async {
        guard hint == .off, !open, !UserDefaults.standard.bool(forKey: seenKey) else { return }
        try? await Task.sleep(for: .seconds(1.2))
        guard !Task.isCancelled, !open, !UserDefaults.standard.bool(forKey: seenKey) else { return }
        withAnimation(.spring(response: 0.42, dampingFraction: 0.74)) { hint = .on }
    }
    func dropHint() {
        UserDefaults.standard.set(true, forKey: seenKey)
        guard hint == .on else { return }
        withAnimation(.easeIn(duration: 0.18)) { hint = .off }
    }
    func reset() { timer?.cancel(); timer = nil; open = false; data = nil; failed = false; hint = .off }
}

/// 어드민 판 위에 얹는 층 — 구슬 · 풍선 · 판이 있는 자리만 누름을 받고 나머지는 아래 화면으로 흘린다
final class MacBriefHost: UIView, UIGestureRecognizerDelegate {
    private let host = UIHostingController(rootView: AnyView(EmptyView()))
    private var spots: [String: CGRect] = [:]
    init(in parent: UIViewController) {
        super.init(frame: .zero)
        host.rootView = AnyView(MacBriefLayer { [weak self] id, r in self?.spots[id] = r })
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        parent.addChild(host)
        addSubview(host.view)
        host.didMove(toParent: parent)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); host.view.frame = bounds }
    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        let p = convert(point, to: nil)   // 자리는 창 기준으로 적힌다
        return !isHidden && !gone && spots.values.contains { $0.contains(p) }
    }
    private var gone: Bool { MacBriefLayer.gone }
    /// 판 바깥을 누르면 닫는다(누른 것은 그대로 아래 화면에 닿는다)
    private lazy var outside: UITapGestureRecognizer = {
        let t = UITapGestureRecognizer(target: self, action: #selector(leave))
        t.cancelsTouchesInView = false; t.delaysTouchesEnded = false; t.delegate = self
        return t
    }()
    override func didMoveToWindow() { super.didMoveToWindow(); outside.view?.removeGestureRecognizer(outside); window?.addGestureRecognizer(outside) }
    @objc private func leave() { MacBrief.shared.close() }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { MacBrief.shared.open && !self.point(inside: touch.location(in: self), with: nil) }
    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }
}

private struct MacBriefLayer: View {
    let spot: (String, CGRect) -> Void
    @State private var over = false
    @State private var size = CGSize.zero
    private let brief = MacBrief.shared
    /// 상세 판을 열었거나 손님 화면을 고치는 중 · 상담 채팅에서는 단추를 가리지 않게 비켜난다
    static var gone: Bool { AdKeys.shared.hand(on: FTNav.shared.root?.adminTop?.model) != nil || MacAdmin.shared.deep != nil || MacAdmin.shared.path == "/admin/tm/chat" }
    private var gone: Bool { Self.gone }
    private var away: Bool { DAOrb.shared.away && !brief.open && brief.hint == .off }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Color.clear
            if brief.open, !gone {
                MacBriefPanel(limit: min(720, size.height - 110)).spot("panel", spot)
                    .padding(.trailing, 4).padding(.bottom, 92)
                    .transition(.scale(scale: 0.94, anchor: UnitPoint(x: 0.92, y: 1.05)).combined(with: .opacity).combined(with: .offset(y: 20)))
            }
            if brief.hint == .on, !brief.open, !gone {
                MacBriefHint().frame(width: 340).spot("hint", spot)
                    .padding(.bottom, 74)
                    .transition(.asymmetric(insertion: .scale(scale: 0.5, anchor: UnitPoint(x: 0.88, y: 1)).combined(with: .opacity), removal: .scale(scale: 0.8, anchor: UnitPoint(x: 0.88, y: 1)).combined(with: .opacity)))
            }
            launch
        }
        .padding(.trailing, 7).padding(.bottom, 5)
        .opacity(gone ? 0 : 1).allowsHitTesting(!gone)
        .animation(.easeInOut(duration: 0.25), value: gone)
        .onChange(of: gone) { _, on in if on { brief.close() } }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .task(id: gone) { if !gone { await brief.waitHint() } }
    }
    private var launch: some View {
        Button { brief.toggle() } label: {
            FTPuriOrb(size: 80, live: !gone && !away, busy: brief.loading).contentShape(Circle())
        }
        .buttonStyle(FTPress(scale: 0.94))
        .scaleEffect(over ? 1.05 : 1).offset(y: over ? -2 : 0)
        .overlay(alignment: .leading) {
            Text("푸리링에게 오늘 요약 듣기").ft(12.5, .medium, .white).fixedSize().padding(.horizontal, 11).padding(.vertical, 7)
                .background(DA.dark, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                .alignmentGuide(.leading) { $0.width + 4 }
                .opacity(over && brief.hint == .off && !brief.open ? 1 : 0).offset(x: over ? 0 : 5).allowsHitTesting(false)
        }
        .onHover { over = $0 }
        .spot("orb", spot)
        .offset(y: away ? 130 : 0)
        .animation(DA.ease, value: over).animation(DA.ease, value: away)
        .accessibilityLabel("푸리링 · 오늘 하루 요약")
    }
}
private extension View {
    /// 이 자리만 누름을 받는다(사라지면 비운다)
    func spot(_ id: String, _ put: @escaping (String, CGRect) -> Void) -> some View {
        onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { put(id, $0) }.onDisappear { put(id, .zero) }
    }
}

/// 풍선 — 몸통은 앱의 말풍선과 같은 윤곽이고 꼬리가 아래(구슬)로 난다
private struct MacBriefHint: View {
    var body: some View {
        let shape = FTBubbleShape(tail: .top(300))
        Button { MacBrief.shared.show() } label: {
            HStack(spacing: 12) {
                FTAiIcon(size: 26, tile: false)
                VStack(alignment: .leading, spacing: 3) {
                    Text("안녕하세요, AI 푸리링이에요").font(.ft(14, .bold)).foregroundStyle(LinearGradient(stops: FTBubbleTitle.blue, startPoint: .leading, endPoint: .trailing))
                    Text("오늘의 매출과 운영 흐름을 정리해 드려요").ft(12, .medium, DA.sub)
                }
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 20).padding(.vertical, 16).padding(.bottom, FTBubbleShape.tailHeight)
            .background {
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(LinearGradient(stops: [.init(color: Color(ft: 0xFAFCFF, 0.72), location: 0), .init(color: Color(ft: 0xFCFDFF, 0.9), location: 0.27), .init(color: Color(ft: 0xFEFEFF), location: 0.45)], startPoint: .top, endPoint: .bottom))
                }
                .scaleEffect(y: -1)
            }
            .compositingGroup().shadow(color: Color(ft: 0x162648, 0.14), radius: 14, y: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
        .overlay(alignment: .trailing) {
            Button { MacBrief.shared.dropHint() } label: {
                Mo("x", 10, Color(ft: 0x9398A3)).frame(width: 20, height: 20).background(Color(ft: 0xE9EBF0), in: Circle()).padding(10).contentShape(Rectangle())
            }
            .buttonStyle(.plain).padding(.trailing, 10).padding(.bottom, FTBubbleShape.tailHeight).accessibilityLabel("푸리링 안내 말풍선 닫기")
        }
    }
}

private struct MacBriefPanel: View {
    let limit: CGFloat
    @State private var tall: CGFloat = 0
    private let brief = MacBrief.shared
    private static let metrics = [("revenue", "완료 매출", "원"), ("payments", "완료 결제", "건"), ("requests", "견적 의뢰", "건"), ("connected", "사회자 연결", "건"), ("visits", "방문 세션", "회"), ("signups", "신규 가입", "명")]
    private static func clock(_ d: Date?) -> String { d.map { FTDate.text($0, "HH:mm") } ?? "" }

    var body: some View {
        let d = brief.data
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 11) {
                FTAiIcon(size: 36, spin: brief.loading).id(brief.loading).padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text("푸리링").ft(17, .bold, DA.ink)
                    Text(d.map { "\(FTDate.text($0.generatedAt.date, "M월 d일")) \(Self.clock($0.generatedAt.date))까지 정리했어요" } ?? "오늘의 운영 숫자를 살펴볼게요").ft(12.5, .regular, DA.mute)
                }
                Spacer(minLength: 0)
                DAIcon("x", "오늘 요약 닫기") { brief.close() }
            }
            .padding(EdgeInsets(top: 20, leading: 24, bottom: 10, trailing: 14))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { inside(d) }.frame(maxWidth: .infinity, alignment: .leading)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in withAnimation(DA.ease) { tall = h } }
            }
            .frame(height: min(tall, max(120, limit - 118)))
            VStack(spacing: 0) {
                DA.line.frame(height: 1)
                Text("AI가 쓴 요약이에요 · 2시간마다 새로 정리해요\(d.map { " · 다음 " + Self.clock($0.expiresAt.date) } ?? "")").ft(12.5, .regular, DA.dis).frame(maxWidth: .infinity, alignment: .leading).padding(EdgeInsets(top: 12, leading: 24, bottom: 14, trailing: 24))
            }
        }
        .frame(width: 400)
        .background(.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { FTPuriGlow(radius: 24, busy: brief.loading) }
        .shadow(color: Color(ft: 0x14183C, 0.14), radius: 32, y: 20).shadow(color: Color(ft: 0x14183C, 0.05), radius: 4, y: 2)
    }
    @ViewBuilder private func inside(_ d: J?) -> some View {
        if let d {
            VStack(alignment: .leading, spacing: 8) {
                title(d.source.str == "rule" ? "숫자로 정리한 오늘" : "푸리링이 정리한 오늘의 흐름")
                MacBriefWords(text: d.summary.str).id(d.generatedAt.str)
            }
            .padding(EdgeInsets(top: 8, leading: 24, bottom: 18, trailing: 24))
        } else if brief.loading {
            VStack(alignment: .leading, spacing: 8) { title("푸리링이 정리한 오늘의 흐름"); MacBriefWait() }.padding(EdgeInsets(top: 8, leading: 24, bottom: 18, trailing: 24))
        }
        if brief.failed {
            VStack(alignment: .leading, spacing: 10) {
                Text(d == nil ? "요약을 불러오지 못했어요" : "새 요약을 받지 못해서 앞의 요약을 보여 드려요").ft(13.5, .regular, DA.sub)
                DAButton("다시 받기", small: true, busy: brief.loading) { Task { await brief.load() } }
            }
            .padding(EdgeInsets(top: 6, leading: 24, bottom: 20, trailing: 24))
        }
        if let d {
            VStack(alignment: .leading, spacing: 0) {
                DA.line.frame(height: 1)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .topLeading), count: 3), alignment: .leading, spacing: 16) {
                    ForEach(Array(Self.metrics.enumerated()), id: \.offset) { i, m in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(m.1).ft(12.5, .regular, DA.mute)
                            (Text(d.today[m.0].int.comma).font(.ft(17, .bold)).foregroundStyle(DA.ink) + Text(" " + m.2).font(.ft(13, .medium)).foregroundStyle(DA.sub)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .modifier(MacBriefRise(wait: 0.25 + Double(i) * 0.045))
                    }
                }
                .padding(.vertical, 18)
                DA.line.frame(height: 1)
                let lines = d.insights.strings
                if !lines.isEmpty {
                    Text("확인할 흐름").ft(14, .semibold, DA.ink).padding(.top, 18).padding(.bottom, 4)
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        Text(line).ft(13.5, .regular, DA.text, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading)
                            .overlay(alignment: .top) { if i > 0 { DA.line.frame(height: 1) } }
                            .modifier(MacBriefRise(wait: 0.5 + Double(i) * 0.08))
                    }
                }
                HStack(spacing: 6) {
                    DAButton("응답 대기 \(d.today.unresponded.int.comma)건", small: true) { go("/admin/chat-connections") }
                    DAButton("승인 대기 \(d.pendingPros.int.comma)명", small: true) { go("/admin/pros?status=pending") }
                }
                .padding(.top, 12)
            }
            .padding(.horizontal, 24).padding(.bottom, 20)
        }
    }
    private func title(_ t: String) -> some View {
        HStack(spacing: 7) {
            FTAiIcon(size: 18, tile: false, spin: brief.loading)
            Text(t).font(.ft(14, .bold)).foregroundStyle(FTPuri.ink)
        }
    }
    private func go(_ path: String) { brief.close(); FTNav.shared.root?.travel(path) }
}
private struct MacBriefRise: ViewModifier {
    let wait: Double
    @State private var on = false
    func body(content: Content) -> some View { content.opacity(on ? 1 : 0).offset(y: on ? 0 : 8).onAppear { withAnimation(DA.ease.delay(wait)) { on = true } } }
}
private struct MacBriefWait: View {
    @State private var dim = false
    var body: some View { Text("매출과 의뢰 흐름을 살펴보고 있어요").ft(14, .medium, DA.sub, lh: 1.7).opacity(dim ? 0.45 : 1).animation(.easeInOut(duration: 0.7).repeatForever(autoreverses: true), value: dim).onAppear { dim = true } }
}
/// 요약 글 — 낱말마다 흐림에서 또렷하게 차례로
private struct MacBriefWords: View {
    let text: String
    @State private var began: Date?
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let words = text.split(whereSeparator: \.isWhitespace).map(String.init), end = 0.55 + Double(words.count) * 0.045 + 0.4
        TimelineView(.animation(minimumInterval: 1 / 30, paused: done || still)) { c in
            let t = done || still ? 99 : began.map { c.date.timeIntervalSince($0) } ?? 0
            words.enumerated().reduce(Text("")) { all, w in
                let p = min(1, max(0, (t - 0.3 - Double(w.offset) * 0.045) / 0.35))
                return all + Text((w.offset > 0 ? " " : "") + w.element).foregroundStyle(DA.text.opacity(p))
            }
            .font(.ft(14, .regular)).lineSpacing(6.5).fixedSize(horizontal: false, vertical: true)
        }
        .task { began = Date(); try? await Task.sleep(for: .seconds(end)); done = true }
    }
}
