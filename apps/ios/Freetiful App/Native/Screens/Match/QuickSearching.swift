import Observation
import SwiftUI

/// 찾는 중의 시간표 — 자료가 오기 전엔 0~2% 에서 기다리고, 오면 5.4초 동안 100% 까지. 다 차면 '찾았어요' 를 잠깐 보이고 차례로 사라진다
@MainActor
@Observable
final class QuickClock {
    enum Phase { case run, found, out }
    private(set) var pct = 0
    private(set) var phase = Phase.run
    @ObservationIgnored private var began = Date()
    @ObservationIgnored private var counted: Date?
    @ObservationIgnored private var length = 5.4
    private static let intro = 0.65

    func value(_ now: Date) -> Double {
        guard let counted else { return min(2, max(0, now.timeIntervalSince(began)) / Self.intro * 2) }
        return 2 + 98 * min(1, max(0, now.timeIntervalSince(counted) / length))
    }
    func run(_ flow: QuickFlow, still: Bool) async {
        began = Date()
        length = still ? 1.2 : 5.4
        while !Task.isCancelled {
            let now = Date()
            if counted == nil {
                // 못 받았으면 얼른 끝내고 결과 화면이 안내한다
                if flow.failed { counted = now.addingTimeInterval(-length * 0.9) } else if flow.ready, now.timeIntervalSince(began) >= Self.intro { counted = now }
            }
            let v = value(now)
            if Int(v) != pct { pct = Int(v) }
            if v >= 100 { break }
            try? await Task.sleep(for: .milliseconds(16))
        }
        guard !Task.isCancelled else { return }
        phase = .found
        try? await Task.sleep(for: .milliseconds(900))
        guard !Task.isCancelled else { return }
        phase = .out
        try? await Task.sleep(for: .milliseconds(600))
        guard !Task.isCancelled, flow.step == .searching else { return }
        flow.go(.results)
    }
}

/// 사회자 찾는 중 — 링이 차오르고, 살펴본 사회자가 하나씩 제 순위에 끼어든다
struct QuickSearching: View {
    let flow: QuickFlow
    @State private var clock = QuickClock()
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let out = clock.phase == .out
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                headline.modifier(QuickLeave(on: out, order: 0))
                QuickRing(clock: clock).frame(maxWidth: .infinity).padding(.top, 30).modifier(QuickLeave(on: out, order: 0))
                QuickFound(flow: flow, pct: clock.pct, out: out)
            }
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .task { await clock.run(flow, still: still) }
    }

    // MARK: 제목 — 옛 제목은 짧게 사라지고 새 제목은 흐렸다 또렷하게

    private enum Stage { case intro, count, safe, check, almost, found }
    private var total: Int { flow.featured.count + flow.rest.count }
    private var stage: Stage {
        let pct = clock.pct
        if clock.phase != .run { return .found }
        if !flow.ready || pct < 3 || total == 0 { return .intro }
        return pct < 52 ? .count : pct < 63 ? .safe : pct < 76 ? .check : .almost
    }
    private var words: String {
        switch stage {
        case .intro: "고객님의\n사회자 매칭을 시작할게요"
        case .count: "\(total)명 중\n\(min(total, max(1, Int((Double(total) * min(1, Double(clock.pct) / 46)).rounded()))))명의 사회자를 살펴봤어요"
        case .safe: "연락처는 걱정 마세요\n고른 사회자에게만 전달돼요"
        case .check: "예식일과 분위기에 맞는지도\n함께 확인할게요"
        case .almost: "거의 다 됐어요\n곧 매칭이 완료돼요"
        case .found: "조건에 딱 맞는\n사회자를 찾았어요!"
        }
    }
    private var headline: some View {
        ZStack(alignment: .topLeading) {
            Text(words).ft(22, .semibold, .ftInk, lh: 1.42, ls: -0.4).monospacedDigit()
                .id(stage)
                .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 5)).animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.34).delay(0.08)),
                                        removal: .opacity.animation(.easeOut(duration: 0.16))))
        }
        .frame(maxWidth: .infinity, minHeight: 62, alignment: .topLeading)
        .animation(.easeOut(duration: 0.34), value: stage)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 끝나고 사라질 때 — 위에서부터 차례로
private struct QuickLeave: ViewModifier {
    let on: Bool
    let order: Int
    func body(content: Content) -> some View {
        content.opacity(on ? 0 : 1).animation(on ? .easeInOut(duration: 0.48).delay(Double(order) * 0.045) : nil, value: on)
    }
}

/// 굵은 도넛 링 — 위에서 시계 방향으로, 머리 뒤 160° 쯤에서 바탕색까지 옅어지는 꼬리
private struct QuickRing: View {
    let clock: QuickClock
    private static let blue = Color(red: 61 / 255, green: 132 / 255, blue: 247 / 255)

    var body: some View {
        ZStack(alignment: .top) {
            TimelineView(.animation(paused: clock.phase != .run)) { time in ring(clock.phase == .run ? clock.value(time.date) : 100) }
                .frame(width: 178, height: 178)
            HStack(alignment: .center, spacing: 1) {
                Text("\(min(100, clock.pct))").font(.ft(46, .bold)).tracking(-1.6).monospacedDigit().foregroundStyle(Color.ftBlue)
                if clock.pct < 100 { Text("%").font(.ft(21, .semibold)).foregroundStyle(Color(ft: 0xA6C8FA)).padding(.top, 8) }
            }
            .padding(.bottom, 4)
            .frame(width: 178, height: 178)
            EllipticalGradient(colors: [Color(red: 120 / 255, green: 150 / 255, blue: 210 / 255).opacity(0.22), .clear], center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5)
                .frame(width: 120, height: 14).padding(.top, 192)
            Image(decorative: "web-category-icons-wedding-mc-icon").resizable().scaledToFit().frame(width: 58, height: 58)
                .shadow(color: Color(red: 70 / 255, green: 100 / 255, blue: 160 / 255).opacity(0.18), radius: 3, y: 4)
                .padding(.top, 143)
        }
        .frame(width: 178, height: 206, alignment: .top)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("사회자 찾는 중 \(min(100, clock.pct))%")
    }

    private func ring(_ value: Double) -> some View {
        let head = value / 100 * 360, tail = max(0, head - 160)
        // 짧을 땐 머리도 옅다. 0% 땐 아예 숨긴다(시작선이 머리카락처럼 보이지 않게)
        let strength = head < 1 ? 0 : min(1, 0.36 + head / 180)
        return Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2), radius = size.width / 2 - 19
            let base = Color(ft: 0xF4F7FE)
            context.stroke(Path(ellipseIn: CGRect(x: 19, y: 19, width: radius * 2, height: radius * 2)), with: .color(base), lineWidth: 38)
            guard strength > 0 else { return }
            var arc = Path()
            arc.addArc(center: center, radius: radius, startAngle: .degrees(tail - 90), endAngle: .degrees(head - 90), clockwise: false)
            let shade = Gradient(stops: [.init(color: Self.blue.opacity(0), location: 0), .init(color: Self.blue.opacity(strength), location: (head - tail) / 360), .init(color: Self.blue.opacity(strength), location: 1)])
            context.stroke(arc, with: .conicGradient(shade, center: center, angle: .degrees(tail - 90)), lineWidth: 38)
            let turn = head * .pi / 180
            let cap = Path(ellipseIn: CGRect(x: center.x + radius * sin(turn) - 19, y: center.y - radius * cos(turn) - 19, width: 38, height: 38))
            context.fill(cap, with: .color(base))
            context.fill(cap, with: .color(Self.blue.opacity(strength)))
        }
    }
}

/// 탭 + 살펴본 사회자 목록 — 들어온 줄은 제 순위로 바로 가서 그 자리에서 커지고, 다른 줄은 미끄러져 비킨다
private struct QuickFound: View {
    let flow: QuickFlow
    let pct: Int
    let out: Bool
    @State private var byReviews = false
    /// 들어오는 순서 — 화면 순서와 다르게 섞는다(위에서부터 채우면 '조회' 가 아니라 '목록' 처럼 보인다)
    @State private var arrival: [String] = []
    private static let rowHeight: CGFloat = 70

    var body: some View {
        VStack(spacing: 0) {
            tabs.padding(.top, 22).modifier(QuickLeave(on: out, order: 1))
            list.padding(.top, 10)
        }
        .onChange(of: flow.ready, initial: true) { _, ready in if ready { arrival = rows.map(\.id).shuffled() } }
    }

    private var rows: [FTPro] { Array((flow.featured + flow.rest).prefix(10)) }

    private var tabs: some View {
        HStack(spacing: 0) {
            tab("평점 높은 순", on: !byReviews) { byReviews = false }
            tab("리뷰 많은 순", on: byReviews) { byReviews = true }
        }
        .background {
            GeometryReader { box in
                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white).shadow(color: .black.opacity(0.08), radius: 2, y: 1)
                    .frame(width: box.size.width / 2).offset(x: byReviews ? box.size.width / 2 : 0)
            }
        }
        .padding(4)
        .frame(height: 46)
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .animation(.timingCurve(0.22, 0.61, 0.36, 1, duration: 0.32), value: byReviews)
        .sensoryFeedback(.selection, trigger: byReviews)
    }
    private func tab(_ title: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).ft(15, .semibold, on ? .ftInk : .ftHint).frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    @ViewBuilder private var list: some View {
        if !flow.ready {
            VStack(spacing: 0) {
                ForEach(0..<6, id: \.self) { _ in
                    HStack(spacing: 14) {
                        FTSkeleton(36, 36, radius: 18)
                        VStack(alignment: .leading, spacing: 8) { FTSkeleton(110, 13, radius: 7); FTSkeleton(168, 11, radius: 6) }
                        Spacer(minLength: 0)
                    }
                    .frame(height: Self.rowHeight)
                }
            }
            .transition(.opacity)
        } else {
            let rows = rows, n = rows.count
            // 6% 부터 하나씩(마지막 줄은 90% 남짓)
            let count = n == 0 ? 0 : max(0, min(n, Int((Double(pct - 6) / (84 / Double(n))).rounded(.down)) + 1))
            let come = Set(arrival.prefix(count)), fresh = count > 0 && count <= arrival.count ? arrival[count - 1] : nil
            let ranks = ranked(rows, come)
            ZStack(alignment: .top) {
                ForEach(rows) { r in
                    let rank = ranks[r.id] ?? 0
                    QuickFoundRow(pro: r, done: come.contains(r.id), waiting: pct < 35 ? "프로필을 살펴보고 있어요" : "리뷰를 확인하고 있어요")
                        .frame(height: Self.rowHeight)
                        .offset(y: CGFloat(rank) * Self.rowHeight)
                        .animation(fresh == r.id ? nil : .timingCurve(0.22, 0.61, 0.36, 1, duration: 0.38), value: rank)
                        .modifier(QuickLeave(on: out, order: 2 + rank))
                }
            }
            .frame(height: CGFloat(n) * Self.rowHeight, alignment: .top)
            .transition(.opacity)
        }
    }
    private func ranked(_ rows: [FTPro], _ come: Set<String>) -> [String: Int] {
        let key = { (r: FTPro) -> (Double, Double) in byReviews ? (Double(r.reviews), r.rating) : (r.rating, Double(r.reviews)) }
        let done = rows.enumerated().filter { come.contains($1.id) }.sorted { a, b in
            let x = key(a.element), y = key(b.element)
            return x == y ? a.offset < b.offset : x > y
        }.map(\.element)
        return Dictionary((done + rows.filter { !come.contains($0.id) }).enumerated().map { ($1.id, $0) }, uniquingKeysWith: { a, _ in a })
    }
}

private struct QuickFoundRow: View {
    let pro: FTPro
    let done: Bool
    let waiting: String
    private struct Pop { var scale = 1.0, alpha = 1.0, glow = 0.0 }

    var body: some View {
        let sub = [pro.career > 0 ? "경력 \(pro.career)년" : "", pro.region].filter { !$0.isEmpty }.joined(separator: " · ")
        HStack(spacing: 14) {
            FTImage(pro.photo, side: 60, anchor: UnitPoint(x: 0.5, y: 0.2)).frame(width: 36, height: 36).clipShape(Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(pro.name).ft(17, .semibold, Color(ft: 0x333D4B), lh: 1.4, ls: -0.3).lineLimit(1)
                Text(done ? (sub.isEmpty ? "프리티풀 사회자" : sub) : waiting).ft(13.5, .regular, done ? .ftHint : Color(ft: 0xB0B8C1), lh: 1.4).lineLimit(1)
            }
            Spacer(minLength: 0)
            if done {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(pro.reviews > 0 ? "★ \(String(format: "%.1f", pro.rating))" : "신규").ft(17, .semibold, .ftBlue, lh: 1.4, ls: -0.2)
                    Text("리뷰 \(pro.reviews)").ft(13.5, .regular, .ftHint, lh: 1.4)
                }
                .fixedSize()
            }
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .keyframeAnimator(initialValue: Pop(), trigger: done) { view, pop in
            view.background(Color(ft: 0xEAF2FE).opacity(pop.glow), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .scaleEffect(pop.scale).opacity(pop.alpha)
        } keyframes: { _ in
            KeyframeTrack(\.scale) { MoveKeyframe(0.9); CubicKeyframe(1, duration: 0.42) }
            KeyframeTrack(\.alpha) { MoveKeyframe(0.25); CubicKeyframe(1, duration: 0.42) }
            KeyframeTrack(\.glow) { MoveKeyframe(1); LinearKeyframe(1, duration: 0.44); LinearKeyframe(0, duration: 0.81) }
        }
        .padding(.horizontal, -12)
        .accessibilityElement(children: .combine)
    }
}
