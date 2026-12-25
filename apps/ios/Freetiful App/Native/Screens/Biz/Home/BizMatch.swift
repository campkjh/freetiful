import SwiftUI

/// ② 매칭(웹 SceneMatch) — 제목 · 알약 세 개가 낀 부제 · 저절로 시연하는 카드 셋
struct BizMatchScene: View {
    @State private var head = false
    @State private var sub = false
    @State private var cards = false
    /// 넓은 화면: 알약이 글 사이를 벌리며 들어왔나
    @State private var split = false
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias M = BizCopy.Match

    var body: some View {
        let wide = box.wide, size: CGFloat = wide ? 48 : 36
        VStack(spacing: 0) {
            BizWords(lines: M.title.map(\.now), on: head || still, size: size, ls: -0.02 * size, align: .center, step: wide ? 0.1 : 0.067, gap: wide ? 0 : 0.266, restart: !wide,
                     animation: wide ? .timingCurve(0.4, 0.3, 0, 1, duration: 1) : .bizEase())
                .bizSeen(0.5) { head = true }
            VStack(spacing: wide ? 60 : 32) {
                subtitle(wide).bizSeen(wide ? 0.48 : 0.44) { sub = true }.bizSeen(0.7) { split = true }
                row(wide).bizSeen(wide ? 0.34 : 0.27) { cards = true }
            }
            .padding(.top, wide ? 80 : 60)
        }
        .padding(.horizontal, wide ? 48 : 20).padding(.top, wide ? 200 : 160)
        .frame(maxWidth: .infinity)
        .background { Color.white.ftUnderRail() }
        .bizAnchor("dock-match")
    }

    // MARK: 부제

    @ViewBuilder private func subtitle(_ wide: Bool) -> some View {
        let on = sub || still, prefix = M.subPrefix.now, suffix = M.subSuffix.now, words = M.subPills.map(\.now)
        if wide {
            // 한 줄 — 칸보다 길면 글자를 같이 줄인다
            let pillW = words.reduce(0) { $0 + Self.wide($1, 23, -0.575) + 24 } - 23
            let whole = Self.wide(prefix, 32, -0.64) + Self.wide(suffix, 32, -0.64) + pillW + 12, k = min(1, (box.w - 96) / whole)
            let open = split || still, shift = open ? 0 : (pillW * k + 4) / 2
            HStack(spacing: 4) {
                if !prefix.isEmpty { Text(prefix).ft(32 * k, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.64 * k).fixedSize().offset(x: shift) }
                pills(words, 23 * k, h: 11 * k, v: 5.5).opacity(open ? 1 : 0).scaleEffect(open ? 1 : 0.7)
                Text(suffix).ft(32 * k, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.64 * k).fixedSize().offset(x: -shift)
            }
            .animation(.timingCurve(0.2, 0, 0.25, 1, duration: 0.68), value: split)
            .bizRise(on, y: 40, .timingCurve(0.2, 0, 0.25, 1, duration: 0.68))
        } else {
            BizFlow(space: 4, align: .center) {
                if !prefix.isEmpty { Text(prefix).ft(28, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.56) }
                pills(words, 22, h: 10, v: 4)
                Text(BZ.keep(suffix)).ft(28, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.56).multilineTextAlignment(.center)
            }
            .bizRise(on, y: 40, .bizEase(0.7))
        }
    }
    private static func wide(_ s: String, _ size: CGFloat, _ ls: CGFloat) -> CGFloat { s.isEmpty ? 0 : (s as NSString).size(withAttributes: [.font: UIFont.ft(size, .bold), .kern: ls]).width }
    /// 알약은 글자 반 칸씩 겹친다. 좁은 칸(긴 언어)에서는 두 줄로 접힌다
    private func pills(_ words: [String], _ size: CGFloat, h: CGFloat, v: CGFloat) -> some View {
        BizFlow(space: -size / 2, align: .center) {
            ForEach(Array(words.enumerated()), id: \.offset) { _, w in
                Text(w).ft(size, .bold, Color(ft: 0x181F2B, 0.77), lh: 1.4, ls: -0.025 * size).fixedSize()
                    .padding(.horizontal, h).padding(.vertical, v)
                    .background(Color(ft: 0x07194C, 0.05), in: .capsule).overlay { Capsule().strokeBorder(Color(ft: 0xF2F3F6), lineWidth: 1) }
            }
        }
    }

    // MARK: 카드

    @ViewBuilder private func row(_ wide: Bool) -> some View {
        let w = wide ? (min(box.w - 96, 1500) / 3).rounded(.down) : min(350, box.w - 40), on = cards || still
        let stack = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 0)) : AnyLayout(VStackLayout(spacing: 60))
        stack {
            ForEach(0..<3, id: \.self) { i in
                // 폰은 카드마다 제 차례에 — 셋이 한 줄이 아니라 세로로 쌓여 있다
                BizMatchCard(index: i, width: w, wide: wide, on: on)
                    .bizRise(on, y: 120, wide ? .timingCurve(0.3, 0.2, 0.3, 1, duration: 0.78) : .bizEase(0.8), delay: (wide ? 0.2 : 0) + Double(i) * 0.2)
            }
        }
    }
}

private struct BizMatchCard: View {
    let index: Int, width: CGFloat, wide: Bool, on: Bool
    /// 화면 안에 있다
    @State private var live = false
    /// 결과 상태(분석 중 ↔ 결과를 저절로 오간다)
    @State private var done = false
    @State private var orb = false
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    private typealias C = BizCopy.Match.Cards

    var body: some View {
        let cta = [C.Match.cta, C.Orb.cta, C.Report.cta][index].now, lines = [C.Match.caption, C.Orb.caption, C.Report.caption][index].map(\.now)
        VStack(alignment: .leading, spacing: wide ? 20 : 18) {
            ZStack { ground; demo }
                .frame(width: width, height: width * 1.2)
                .clipShape(.rect(cornerRadius: wide ? 0 : 32, style: .continuous))
                .overlay(alignment: .bottomTrailing) { BizArrowButton(label: cta) { nav.push("/pros") }.padding(32) }
            Button { FTHaptic.tap(); nav.push("/pros") } label: {
                VStack(alignment: .leading, spacing: 8) {
                    VStack(alignment: .leading, spacing: 0) { ForEach(Array(lines.enumerated()), id: \.offset) { Text($1).ft(wide ? 20 : 18, wide ? .bold : .semibold, Color(ft: 0x333840), lh: 1.48, ls: wide ? -0.4 : -0.36) } }
                    Text(cta).ft(16, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.32)
                }
                .multilineTextAlignment(.leading).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        .frame(width: width)
        .bizLive($live, margin: 0.1)
        .task(id: live) {
            guard live, index != 1, !still else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(1800 + index * 300))
                if Task.isCancelled { return }
                done = true
                try? await Task.sleep(for: .milliseconds(3600))
                if Task.isCancelled { return }
                done = false
            }
        }
        .task(id: on && live) {
            guard index == 1, on, live, !orb else { return }
            if !still { try? await Task.sleep(for: .milliseconds(450)) }
            if !Task.isCancelled { orb = true }
        }
    }

    @ViewBuilder private var demo: some View {
        if index == 1 {
            ZStack(alignment: .top) {
                BizGlow(center: UnitPoint(x: 0.5, y: 0.34), rx: 0.9, ry: 0.7, stops: [.init(color: .white.opacity(0.96), location: 0), .init(color: .white.opacity(0.9), location: 0.55), .init(color: .white.opacity(0.66), location: 1)])
                    .clipShape(.rect(topLeadingRadius: 28, topTrailingRadius: 28))
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0.62), .init(color: .black.opacity(0.55), location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    .padding(.horizontal, width * 0.06).padding(.top, width * 0.06)
                BizKeywordOrb(width: min(width * 0.88 - 16, width * 1.107 - 89), on: orb, live: live).padding(.top, width * 0.06 + 8)
            }
            .accessibilityHidden(true)
        } else {
            // 500×600 무대를 카드 폭에 맞춰 통째로 줄인다
            Group { if index == 0 { BizFitDemo(done: done || still, live: live) } else { BizReportDemo(done: done || still, live: live) } }
                .frame(width: 400, height: 510, alignment: .top).padding(.leading, 50).padding(.top, 90)
                .frame(width: 500, height: 600, alignment: .topLeading)
                .scaleEffect(wide ? width / 500 : width * 0.645 / 350)
                .frame(width: width, height: width * 1.2)
                .accessibilityHidden(true)
        }
    }

    @ViewBuilder private var ground: some View {
        let w = width, h = width * 1.2
        switch index {
        case 0:
            BizWash(glows: [.init(0.62, 0.42, 1, 0, 0xA2C0F3), .init(0.45, 0.3, 0.55, 0, 0xC3D5F1), .init(0.8, 0.48, 1, 1, 0xF8DCCE), .init(0.6, 0.34, 0, 1, 0xECE9F6), .init(0.34, 0.34, 0, 0.52, 0xB8CCEE), .init(0.48, 0.26, 0, 0, 0xE1ECEE), .init(0.5, 0.3, 0.75, 0.52, 0xDCDCE8)],
                    base: [(0xCFDDF1, 0), (0xD6E0EF, 0.38), (0xE2E0EA, 0.62), (0xF1E4E0, 1)])
            let p = BZ.css(100, w * 1.2, h * 1.2)
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0.22), .init(color: Color(ft: 0xF4F6FC, 0.55), location: 0.3), .init(color: Color(ft: 0xFCF4EC, 0.7), location: 0.36), .init(color: .white.opacity(0), location: 0.47)], startPoint: p.0, endPoint: p.1)
                .mask(LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black, location: 0.45)], startPoint: .top, endPoint: .bottom))
                .frame(width: w * 1.2, height: h * 1.2).blur(radius: 16).drawingGroup()
        case 1:
            BizWash(glows: [.init(0.58, 0.4, 1, 0, 0xE0D3F6), .init(0.6, 0.42, 0, 1, 0xF6CDBB), .init(0.46, 0.34, 1, 1, 0xF2D9E5), .init(0.44, 0.3, 0, 0, 0xDCE4F5)], base: [(0xEEE2EF, 0), (0xF3E1E4, 0.45), (0xF6E0D7, 1)])
            let p = BZ.css(205, w * 1.32, h * 0.94)
            BizGlow(center: UnitPoint(x: 0.3, y: 0.42), rx: 0.99, ry: 0.82, stops: [.init(color: Color(ft: 0xFFF7F3), location: 0), .init(color: Color(ft: 0xFCEEE9), location: 0.4), .init(color: Color(ft: 0xF9E6E0), location: 0.72), .init(color: Color(ft: 0xF7E1DA, 0.75), location: 1)])
                .clipShape(.ellipse).mask(LinearGradient(stops: [.init(color: .clear, location: 0.12), .init(color: .black, location: 0.42)], startPoint: p.0, endPoint: p.1))
                .frame(width: w * 1.32, height: h * 0.94).blur(radius: 7).drawingGroup().rotationEffect(.degrees(-8)).offset(x: w * 0.24, y: h * 0.2)
        default:
            BizWash(glows: [.init(0.6, 0.46, 1, 1, 0xB7CEF8), .init(0.7, 0.4, 0.45, 1, 0xC8D6F4), .init(0.48, 0.36, 0.12, 0.44, 0xD3E5F1), .init(0.55, 0.26, 0, 0, 0xE6E7F0)], base: [(0xEAE6EF, 0), (0xE1E6F0, 0.32), (0xD5DFF2, 0.66), (0xC6D6F5, 1)])
            BizGlow(center: UnitPoint(x: 0.62, y: 0.4), rx: 0.877, ry: 0.85, stops: [.init(color: Color(ft: 0xF1EAF8), location: 0), .init(color: Color(ft: 0xEDE6F7), location: 0.55), .init(color: Color(ft: 0xEAE4F6, 0.85), location: 1)])
                .clipShape(.ellipse).frame(width: w * 0.85, height: h * 0.55).blur(radius: 5).drawingGroup().rotationEffect(.degrees(12)).offset(x: w * 0.35, y: -h * 0.25)
        }
    }
}
