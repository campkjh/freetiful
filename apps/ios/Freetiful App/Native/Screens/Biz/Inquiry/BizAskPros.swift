import Observation
import SwiftUI

/// 사회자 고르기 후보 — 홈 · /pros 와 같은 목록에서 매칭 제외 명단을 뺀다
@MainActor
@Observable
final class BizAskPool {
    static let shared = BizAskPool()
    private(set) var ready = false
    private(set) var failed = false
    @ObservationIgnored private var excluded: Set<String>?

    func load() async {
        failed = false
        async let list: Void = FTPro.feed.load()
        if excluded == nil, let j = try? await FTAPI.get("/match/quick-pool"), j.excluded.isArray { excluded = Set(j.excluded.strings) }
        await list
        ready = !(FTPro.feed.value ?? []).isEmpty
        failed = !ready
    }
    /// 유형을 고른 순간 앞 카드 사진을 미리 받는다 — 줄이 나올 때 빈 칸이 덜 보이게
    func warm(_ kind: BizAsk.Kind) {
        Task {
            await load()
            FTImageLoader.shared.prefetch(list(kind).0.prefix(4).compactMap { FTAPI.asset($0.photo) }, px: 492)
        }
    }

    /// 유형에 맞는 사람을 앞에, 남는 자리는 같은 순서의 나머지로 — (열두 명, 전체 수)
    func list(_ kind: BizAsk.Kind) -> ([FTPro], Int) {
        // 제외 명단을 못 받았으면 리뷰 없는 사회자를 뺀다(점검 계정이 섞이지 않게)
        let all = (FTPro.feed.value ?? []).filter { p in excluded.map { !$0.contains(p.id) } ?? (p.reviews > 0) }
        let rated = all.filter { $0.rankOrder == nil }.sorted { ($0.rating, $0.reviews) > ($1.rating, $1.reviews) }
        let best = all.filter { $0.rankOrder != nil }.sorted { ($0.rankOrder ?? 0) < ($1.rankOrder ?? 0) } + rated.filter { $0.reviews >= 3 } + rated.filter { $0.reviews < 3 }
        func has(_ p: FTPro, _ words: [String]) -> Bool { (p.categories + p.tags).contains { v in words.contains { v.lowercased().contains($0) } } }
        let event = ["행사", "기업", "컨퍼런스", "컨벤션", "쇼호스트", "event"]
        let front: [FTPro]
        switch kind {
        case .wedding: front = best.filter { p in p.categories.isEmpty || p.categories.contains { v in ["결혼식", "사회자", "mc"].contains { v.lowercased().contains($0) } } }
        case .festival:
            let party = best.filter { has($0, ["체육대회", "운동회", "축제", "페스티벌", "레크리에이션", "팀빌딩"]) }
            front = party + best.filter { p in !party.contains { $0.id == p.id } && has(p, event) }
        default: front = best.filter { has($0, event) }
        }
        let ids = Set(front.map(\.id))
        return (Array((front + best.filter { !ids.contains($0.id) }).prefix(12)), all.count)
    }
}

/// 사회자 카드 줄(웹 BizInquiryPros) — 누르면 고르고, '프로필 ›' · 길게 누르기는 사회자 상세
struct BizAskPros: View {
    let ask: BizAsk
    let kind: BizAsk.Kind
    /// 줄 폭
    let width: CGFloat
    @State private var list: [FTPro] = []
    @State private var total = 0
    @State private var rush: Bool
    @Environment(\.ftNav) private var nav
    private let pool = BizAskPool.shared

    init(ask: BizAsk, kind: BizAsk.Kind, width: CGFloat) {
        self.ask = ask; self.kind = kind; self.width = width
        _rush = State(initialValue: ask.prosRush)
    }

    /// 두 장 + 셋째가 살짝 — 넘길 게 있다는 표시
    private var card: CGFloat { min(164, max(120, (width - 84) / 2.2)) }

    var body: some View {
        Group {
            if pool.failed, list.isEmpty {
                HStack(spacing: 8) {
                    Text(BizAskProsCopy.failed.now).ft(13.5, .regular, .ftHint)
                    FTPill(title: BizAskProsCopy.retry.now, fg: .ftInk3, bg: .ftFill, height: 32) { Task { await pool.load(); fill() } }
                }
                .padding(.vertical, 8).padding(.leading, 60).padding(.trailing, 24)
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                row
            }
        }
        .task(id: kind) { fill(); await pool.load(); fill() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(BizAskProsCopy.group.now)
    }

    /// 이미 고른 사람이 줄에 없으면(유형을 바꿈) 맨 앞에 같이 보여 뺄 수 있게 한다
    private func fill() {
        guard pool.ready else { return }
        let (base, count) = pool.list(kind)
        let all = FTPro.feed.value ?? []
        let missing = ask.pick.filter { x in !base.contains { $0.id == x.id } }.map { x in all.first { $0.id == x.id } ?? FTPro(J(["id": x.id, "name": x.name])) }
        let next = missing + base
        if next.map(\.id) != list.map(\.id) { list = next }
        total = count
    }

    private var row: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: 10) {
                if list.isEmpty {
                    ForEach(0..<3, id: \.self) { _ in FTSkeleton(card, card * 1.25 + 76, radius: 18) }
                } else {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, pro in
                        BizAskProCard(pro: pro, kind: kind, width: card, on: ask.pick.contains { $0.id == pro.id }) {
                            ask.toggle(BizAsk.Pro(id: pro.id, name: pro.name))
                        } onOpen: {
                            FTHaptic.tap()
                            nav.push("/pros/\(pro.id)", zoom: "biz-ask-\(pro.id)", seed: pro)
                        }
                        .modifier(BizAskRush(i: i, on: rush))
                    }
                    more.modifier(BizAskRush(i: list.count, on: rush))
                }
            }
            .scrollTargetLayout()
            .padding(.top, 4).padding(.bottom, 6)
        }
        .contentMargins(.leading, 60, for: .scrollContent)
        .contentMargins(.trailing, 28, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
        .mask {
            HStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 18)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 24)
            }
        }
    }

    private var more: some View {
        Button {
            FTHaptic.tap()
            nav.push(FTRoutes.path("/pros", ["category": kind == .wedding ? "결혼식사회자" : "전문행사사회자"]))
        } label: {
            HStack(spacing: 4) {
                Text(BizAskProsCopy.more.now).ft(14.5, .bold, .ftInk, ls: -0.3)
                FTIcon("ic-ChevronRight", 16, .ftInk)
            }
            .fixedSize()
            .padding(.leading, 16).padding(.trailing, 12).frame(height: 44)
            .background(.white, in: Capsule())
            .overlay { Capsule().strokeBorder(Color(ft: 0x0F172A, 0.05), lineWidth: 1) }
            .shadow(color: Color(ft: 0x0F172A, 0.08), radius: 5, y: 2)
        }
        .buttonStyle(FTPress())
        .accessibilityLabel(total > 0 ? "\(BizAskProsCopy.more.now) · \(BizAskProsCopy.total.now.replacingOccurrences(of: "{n}", with: "\(total)"))" : BizAskProsCopy.more.now)
    }
}

private struct BizAskProCard: View {
    let pro: FTPro
    let kind: BizAsk.Kind
    let width: CGFloat
    let on: Bool
    let onToggle: () -> Void
    let onOpen: () -> Void
    /// 길게 눌러 상세를 연 뒤 따라오는 누름은 고르기로 새지 않게
    @State private var held = false

    private var tags: [String] {
        let first = kind == .wedding ? BizAskProsCopy.wedding : kind == .festival ? BizAskProsCopy.festival : BizAskProsCopy.enterprise
        let known = first.filter(pro.tags.contains) + pro.tags.filter { !first.contains($0) }
        return Array(known.compactMap { key in BizAskProsCopy.tags.first { $0.key == key }?.label.now }.prefix(2))
    }

    var body: some View {
        FTToned(pro.photo, .portrait) { tone, learn in
            Button {
                if held { held = false } else { onToggle() }
            } label: {
                VStack(alignment: .leading, spacing: 0) {
                    FTImage(pro.photo.isEmpty ? "/images/default-profile.png" : pro.photo, side: 164, anchor: UnitPoint(x: 0.5, y: 0.2), placeholder: .black.opacity(0.03), fallback: "web-default-profile", onLoad: learn)
                        .frame(width: width, height: width * 1.25)
                        .mask { FTFade() }
                        .overlay(alignment: .topLeading) {
                            if pro.career > 0 { FTPhotoBadge(text: BizAskProsCopy.career.now.replacingOccurrences(of: "{n}", with: "\(pro.career)"), height: 22).padding(8) }
                        }
                        .overlay(alignment: .topTrailing) { BizAskCheck(on: on, color: tone.accent).padding(8) }
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Text(pro.name).ft(15, .bold, .ftInk, lh: 1.4, ls: -0.3).lineLimit(1)
                            if pro.isPartner { FTPartnerCheck(size: 13) }
                        }
                        HStack(spacing: 3) {
                            if pro.reviews > 0 {
                                Image(systemName: "star.fill").font(.system(size: 9.5))
                                Text(String(format: "%.1f (%d)", pro.rating, pro.reviews)).monospacedDigit()
                            } else {
                                Text(BizAskProsCopy.newPro.now)
                            }
                        }
                        .font(.ft(12.5)).tracking(-0.2).foregroundStyle(tone.subColor).lineLimit(1).frame(height: 19).padding(.top, 2)
                        FTFlow(gap: 4, lineGap: 4, maxLines: 1) {
                            ForEach(tags, id: \.self) { tag in
                                Text(tag).ft(11.5, .semibold, .ftInk2, ls: -0.2).lineLimit(1).padding(.horizontal, 6).frame(height: 22)
                                    .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                            }
                        }
                        .frame(maxWidth: .infinity, minHeight: 22, maxHeight: 22, alignment: .topLeading).clipped()
                        .padding(.top, 8)
                    }
                    .padding(.horizontal, 12).padding(.bottom, 12).padding(.top, -8)
                }
                .frame(width: width)
                .background(tone.bgColor)
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? tone.accent : tone.lineColor, lineWidth: on ? 2 : 1) }
                .animation(.easeInOut(duration: 0.3), value: on)
            }
            .buttonStyle(FTPress())
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.52).onEnded { _ in held = true; onOpen() })
            .ftZoomSource("biz-ask-\(pro.id)", radius: 18)
            .accessibilityLabel(spoken)
            .accessibilityAddTraits(on ? .isSelected : [])
            .overlay(alignment: .topLeading) {
                Button(action: onOpen) {
                    HStack(spacing: 1) {
                        Text(BizAskProsCopy.profile.now).ft(12, .semibold, .white, ls: -0.2)
                        Image(systemName: "chevron.right").font(.system(size: 8.5, weight: .heavy)).foregroundStyle(.white).frame(width: 13)
                    }
                    .padding(.leading, 10).padding(.trailing, 6).frame(height: 26)
                    .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.75) }
                    .background(Color.black.opacity(0.26), in: Capsule())
                    .overlay { Capsule().strokeBorder(.white.opacity(0.18), lineWidth: 0.5) }
                    .contentShape(.rect.inset(by: -6))
                }
                .buttonStyle(FTPress(scale: 0.95))
                .padding(.leading, 8).padding(.top, width * 1.25 - 42)
                .accessibilityLabel(BizAskProsCopy.profileOf.now.replacingOccurrences(of: "{name}", with: pro.name))
            }
        }
        .onAppear { held = false }
    }

    private var spoken: String {
        [pro.name, pro.career > 0 ? BizAskProsCopy.career.now.replacingOccurrences(of: "{n}", with: "\(pro.career)") : nil,
         pro.reviews > 0 ? String(format: "★ %.1f (%d)", pro.rating, pro.reviews) : BizAskProsCopy.newPro.now].compactMap(\.self).joined(separator: ", ")
    }
}

/// 고른 표시 — 빈 원은 흰 테두리 유리, 고르면 사진 색으로 차고 체크가 그려진다
private struct BizAskCheck: View {
    let on: Bool
    let color: Color
    var body: some View {
        Circle().fill(on ? color : .black.opacity(0.26))
            .overlay { Circle().strokeBorder(.white.opacity(on ? 0 : 0.85), lineWidth: 1.5) }
            .overlay {
                Path { p in p.move(to: CGPoint(x: 3.4, y: 8.3)); p.addLine(to: CGPoint(x: 6.65, y: 11.45)); p.addLine(to: CGPoint(x: 12.6, y: 4.9)) }
                    .trim(from: 0, to: on ? 1 : 0)
                    .stroke(.white, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                    .frame(width: 16, height: 16)
                    .animation(on ? .timingCurve(0.65, 0, 0.35, 1, duration: 0.34).delay(0.02) : nil, value: on)
            }
            .frame(width: 26, height: 26)
            .scaleEffect(on ? 1.06 : 1)
            .animation(.spring(response: 0.3, dampingFraction: 0.6), value: on)
    }
}

/// 주르륵 — 오른쪽에서 한 장씩 조금씩 늦게 흘러 들어온다
private struct BizAskRush: ViewModifier {
    let i: Int
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    init(i: Int, on: Bool) { self.i = i; _shown = State(initialValue: !on) }
    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || still ? 1 : 0.94).offset(x: shown || still ? 0 : 96).opacity(shown || still ? 1 : 0)
            .onAppear { if !shown { withAnimation(.mySoft(0.72).delay(0.06 + Double(min(i, 7)) * 0.085)) { shown = true } } }
    }
}
