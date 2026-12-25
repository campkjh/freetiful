import SwiftUI

/// 아래쪽 구획(연혁 · 자료실 · 오시는길) 머리 — 작은 눈썹 + 큰 제목(줄마다 흐림이 풀리며) + 설명
struct BizLowerHead: View {
    let eyebrow: String, lines: [String]
    var lead: String?
    /// 반쪽 칸에 들어가는가(제목을 한 단계 작게)
    var half: CGFloat?
    @Environment(\.bizBox) private var box
    static let ink = Color(ft: 0x1C1F25), soft = Color(ft: 0x4E535C)
    var body: some View {
        let wide = box.wide, base: CGFloat = wide ? (half == nil ? 48 : 40) : 34
        let size = half.map { BZ.fit(lines, base: base, ls: -0.02 * base, width: $0) } ?? base
        BizInView { on in
            VStack(alignment: .leading, spacing: 0) {
                Text(eyebrow).ft(wide ? 16 : 14, .medium, Self.soft, lh: 1.6, ls: wide ? -0.32 : -0.28).bizRise(on)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                        Text(l).ft(size, .bold, Self.ink, lh: 1.294, ls: -0.021 * size).bizRise(on, blur: 16, delay: 0.08 + Double(i) * 0.1)
                    }
                }
                .padding(.top, 12)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                if let lead {
                    Text(BZ.keep(lead)).ft(wide ? 17 : 16, .regular, Self.soft, lh: 1.6, ls: -0.32).frame(maxWidth: 560, alignment: .leading)
                        .bizRise(on, blur: 16, delay: 0.12 + Double(lines.count) * 0.1).padding(.top, 20)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - 연혁

/// 스크롤하면 왼쪽 선이 읽는 자리(화면 62%)까지 파랗게 차오르고, 지나간 기록이 차례로 밝아진다
struct BizHistoryScene: View {
    @State private var track = BizTrack()
    /// 지금 읽는 해
    @State private var year = 0
    @State private var height: CGFloat = 1
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    fileprivate static let space = "biz-history"

    var body: some View {
        let wide = box.wide, side: CGFloat = wide ? 48 : 20
        VStack(alignment: .leading, spacing: 0) {
            if wide {
                HStack(alignment: .top, spacing: 48) {
                    BizSticky(top: 8 + (box.h + 56) * 0.12) { aside }.frame(width: (box.w - side * 2 - 48) / 2)
                    list.padding(.top, 8)
                }
                // 왼쪽 칸이 오른쪽 길이만큼 늘어나야 따라 내려올 자리가 생긴다
                .fixedSize(horizontal: false, vertical: true)
            } else {
                head(nil)
                list.padding(.top, 56)
            }
            BizRoadmap()
        }
        .padding(.horizontal, side).padding(.top, wide ? 180 : 120)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Color.white.ftUnderRail() }
    }

    private func head(_ half: CGFloat?) -> some View { BizLowerHead(eyebrow: BizCopy.History.eyebrow.now, lines: BizCopy.History.title.map(\.now), lead: BizCopy.History.lead.now, half: half) }

    /// 넓은 화면 왼쪽 — 지금 읽는 해가 크게 굴러 바뀐다
    private var aside: some View {
        let n = BizCopy.years[year].events.count
        return VStack(alignment: .leading, spacing: 0) {
            head((box.w - 144) / 2)
            ZStack(alignment: .topLeading) {
                ForEach(BizCopy.years.indices, id: \.self) { i in
                    let off: CGFloat = i == year ? 0 : i < year ? -0.7 : 0.7
                    // 공용 글자 모양(.ft)은 단색만 받아 여기서만 직접 칠한다
                    Text(BizCopy.years[i].year).font(.ft(96, .bold)).tracking(-4.8).monospacedDigit()
                        .foregroundStyle(LinearGradient(stops: [.init(color: .ftBlue, location: 0.16), .init(color: Color(ft: 0x8EC0FF), location: 0.92)], startPoint: .top, endPoint: .bottom))
                        .frame(height: 96)
                        .opacity(off == 0 ? 1 : 0).blur(radius: off == 0 ? 0 : 8).offset(y: off * 96)
                        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.9), value: year)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 100, alignment: .top).clipped().padding(.top, 56)
            Text(bt("\(n)개의 기록", "\(n) \(n > 1 ? "milestones" : "milestone")", "\(n)件の記録", "\(n) 项记录")).ft(15, .regular, .ftHint, lh: 1.6).contentTransition(.numericText()).animation(.ftSnappy, value: year).padding(.top, 18)
        }
        .accessibilityHidden(true)
    }

    private var list: some View {
        let wide = box.wide, h = box.h, height = height, still = still
        let tip: (CGFloat) -> CGFloat = { still ? height : min(height, max(0, $0 + 0.62 * (h + 56) - 56)) }
        return VStack(alignment: .leading, spacing: wide ? 64 : 44) {
            ForEach(BizCopy.years.indices, id: \.self) { g in
                VStack(alignment: .leading, spacing: 14) {
                    Mark(track: track, tip: tip, big: true, inset: wide ? 36 : 30) { on in
                        if on { year = max(year, g) } else if year >= g { year = max(0, g - 1) }
                    } label: { on in
                        Text(BizCopy.years[g].year).ft(wide ? 36 : 30, .bold, on ? .ftInk : Color(ft: 0xC4CAD1), lh: 1.333, ls: wide ? -1.44 : -1.2).monospacedDigit()
                    }
                    VStack(alignment: .leading, spacing: wide ? 18 : 16) {
                        ForEach(BizCopy.years[g].events, id: \.self) { e in
                            let part = Self.month(e.now)
                            Mark(track: track, tip: tip, big: false, inset: wide ? 36 : 30) { on in
                                HStack(alignment: .firstTextBaseline, spacing: 12) {
                                    Text(part.0).ft(wide ? 15 : 14, .semibold, on ? .ftBlue : .ftMute, lh: wide ? 2 : 1.714).monospacedDigit().frame(minWidth: wide ? 52 : 44, alignment: .leading)
                                    Text(BZ.keep(part.1)).ft(wide ? 19 : 17, .semibold, on ? .ftInk : .ftHint, lh: wide ? 1.579 : 1.588, ls: -0.34).frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, wide ? 36 : 30)
        .background(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 1).fill(Color.ftLine).frame(width: 2)
                .overlay(alignment: .top) { Fill(track: track, tip: tip) }
                .offset(x: 5)
        }
        .coordinateSpace(.named(Self.space))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { self.height = $0 }
        .bizTrack(track)
    }

    /// '01월 프리티풀…' · 'Jan · Official…' · '1月 Freetiful…' → (달, 내용)
    private static func month(_ s: String) -> (String, String) {
        guard let cut = s.firstIndex(of: " ") else { return ("", s) }
        let rest = s[cut...].drop { $0 == " " }
        return (String(s[..<cut]), rest.hasPrefix("· ") ? String(rest.dropFirst(2)) : String(rest))
    }

    private struct Fill: View {
        let track: BizTrack, tip: (CGFloat) -> CGFloat
        var body: some View {
            RoundedRectangle(cornerRadius: 1).fill(LinearGradient(colors: [Color(ft: 0x8EC0FF), .ftBlue], startPoint: .top, endPoint: .bottom)).frame(width: 2, height: tip(track.rel))
        }
    }

    /// 선 위의 표식 하나 — 선 끝이 지나가면 켜진다
    private struct Mark<Label: View>: View {
        let track: BizTrack, tip: (CGFloat) -> CGFloat, big: Bool, inset: CGFloat
        var changed: (Bool) -> Void = { _ in }
        @ViewBuilder let label: (Bool) -> Label
        @State private var mid: CGFloat = .infinity
        @State private var on = false
        var body: some View {
            let size: CGFloat = big ? 14 : 12
            label(on)
                .animation(.easeInOut(duration: big ? 0.45 : 0.4), value: on)
                .overlay(alignment: .leading) {
                    Circle().fill(on ? Color.ftBlue : .white).strokeBorder(on ? Color.ftBlue : .ftDash, lineWidth: 2)
                        .background { Circle().fill(Color.ftBlue.opacity(0.14)).padding(-5).opacity(on ? 1 : 0) }
                        .frame(width: size, height: size).scaleEffect(on ? 1.08 : 1)
                        .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.45), value: on)
                        .offset(x: 6 - inset - size / 2)
                }
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(BizHistoryScene.space)).midY } action: { mid = $0 }
                .background { BizCue(track: track, value: { [mid] in tip($0) >= mid - 1 }) { v in on = v; changed(v) } }
        }
    }
}

/// 옆 칸이 길 때 따라 내려오는 칸(웹 position: sticky) — top = 머리줄 아래로 띄울 길이
struct BizSticky<Content: View>: View {
    let top: CGFloat
    @ViewBuilder let content: () -> Content
    @State private var room: CGFloat = 0
    @State private var own: CGFloat = 0
    var body: some View {
        let travel = max(0, room - own)
        Color.clear.frame(maxHeight: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { room = $0 }
            .overlay(alignment: .top) {
                content()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { own = $0 }
                    .visualEffect { [top] v, g in v.offset(y: min(max(0, top - g.frame(in: .scrollView(axis: .vertical)).minY), travel)) }
            }
    }
}

// MARK: - 로드맵

/// 카드 셋이 아래에서 차례로 떠오르고, 단계 막대가 왼쪽부터 찬다
private struct BizRoadmap: View {
    @Environment(\.bizBox) private var box
    private typealias C = BizCopy.Roadmap
    var body: some View {
        let wide = box.wide, row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(spacing: 12))
        VStack(alignment: .leading, spacing: 32) {
            BizInView { on in
                VStack(alignment: .leading, spacing: 12) {
                    Text(C.eyebrow.now).ft(wide ? 16 : 14, .medium, BizLowerHead.soft, lh: 1.6, ls: wide ? -0.32 : -0.28).bizRise(on)
                    Text(C.title.now).ft(wide ? 32 : 26, .bold, BizLowerHead.ink, lh: 1.385, ls: -0.52).bizRise(on, blur: 16, delay: 0.1).accessibilityAddTraits(.isHeader)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            BizInView(0.1, shift: 80) { on in
                row { ForEach(0..<3, id: \.self) { card($0, on, wide) } }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.top, wide ? 160 : 120)
    }
    private func card(_ i: Int, _ on: Bool, _ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Text("0\(i + 1)").ft(14, .bold, .ftBlue, lh: 1.43).monospacedDigit()
                Capsule().fill(Color.ftBlue.opacity(0.12)).frame(height: 2).overlay {
                    Capsule().fill(Color.ftBlue).scaleEffect(x: on ? 1 : 0, anchor: .leading).animation(.timingCurve(0.22, 1, 0.36, 1, duration: 1.2).delay(0.3 + Double(i) * 0.16), value: on)
                }
            }
            Text(BZ.keep(C.steps[i].title.now)).ft(21, .bold, .ftInk, lh: 1.43, ls: -0.42).fixedSize(horizontal: false, vertical: true).padding(.top, 22).accessibilityAddTraits(.isHeader)
            Text(BZ.keep(C.steps[i].desc.now)).ft(15, .regular, .ftSub, lh: 1.6, ls: -0.3).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
        }
        .padding(.top, 28).padding(.horizontal, 26).padding(.bottom, 30)
        .frame(maxWidth: .infinity, maxHeight: wide ? .infinity : nil, alignment: .topLeading)
        .background(Color(ft: 0xF7F8FA), in: .rect(cornerRadius: 28, style: .continuous))
        .bizRise(on, y: 80, .timingCurve(0.22, 1, 0.36, 1, duration: 1.1), delay: Double(i) * 0.12)
    }
}
