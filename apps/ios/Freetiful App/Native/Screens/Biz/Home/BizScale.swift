import SwiftUI

/// ⑦ 규모(웹 SceneScale) — 가운데 제목 아래로 점 지형이 흐르고, 글과 세 숫자가 이어진다
struct BizScaleScene: View {
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    private typealias C = BizCopy.Scale
    private static let ink = Color(ft: 0x1C1F25), soft = Color(ft: 0x4E535C)

    var body: some View {
        let wide = box.wide, w = box.w
        VStack(spacing: 0) {
            if wide { LinearGradient(colors: [Color(ft: 0xF5F5F5), Color(ft: 0xF3F3F3)], startPoint: .top, endPoint: .bottom).ftUnderRail().frame(height: min(250, box.h * 0.1)) }
            head.zIndex(1)
            BizTerrainView(size: CGSize(width: w, height: (w * (wide ? 0.62 : 1.75)).rounded()), bleed: CGRect(x: 0, y: 0, width: w + max(0, box.bleed.maxX - w), height: 1), wide: wide)
                .padding(.top, wide ? -0.2356 * w + 17 : -0.665 * w + 98)
            if wide { wideRow } else { phoneRow }
        }
        .background { Color(ft: 0xF3F3F3).ftUnderRail() }
        .bizAnchor("dock-scale")
    }

    private var head: some View {
        let wide = box.wide, size: CGFloat = wide ? 48 : 36
        return VStack(spacing: 20) {
            Text(BizCopy.dock[8].label.now).ft(wide ? 16 : 14, .regular, Self.soft, lh: 1.6, ls: wide ? -0.32 : -0.28)
            BizInView(wide ? 0 : 0.16, whole: wide) { on in
                VStack(spacing: 0) {
                    ForEach(Array(C.title.enumerated()), id: \.offset) { i, l in
                        Text(BZ.keep(l.now)).ft(size, .bold, Self.ink, lh: 1.28, ls: -0.02 * size).multilineTextAlignment(.center).bizRise(on, blur: 16, delay: Double(i) * (wide ? 0.1 : 0.067))
                    }
                }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20).padding(.top, wide ? min(280, box.h * 0.31) : 160)
        .allowsHitTesting(false)
    }

    private var phoneRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            BizInView(0.59) { on in Text(BZ.keep(C.leadTitle.now)).ft(28, .bold, Self.ink, lh: 1.4, ls: -0.56).bizRise(on, blur: 16) }
            BizInView(0.43) { on in Text(BZ.keep(C.leadDesc.now)).ft(16, .regular, Self.soft, lh: 1.6, ls: -0.32).bizRise(on, blur: 16, delay: 0.2) }.padding(.top, 24)
            BizInView(0.23) { on in
                VStack(spacing: 20) {
                    ForEach(C.stats.indices, id: \.self) { i in
                        HStack(alignment: .top, spacing: 16) {
                            BizCount(value: C.stats[i].value, suffix: C.stats[i].suffix.now, run: on, delay: Double(i) * 0.2, size: 18).frame(width: 132, alignment: .leading)
                            Text(C.stats[i].label.now).ft(16, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.32).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.top, 16).overlay(alignment: .top) { Color(ft: 0x031F3F, 0.09).frame(height: 1) }
                        .accessibilityElement(children: .combine)
                        .bizRise(on, delay: Double(i) * 0.2)
                    }
                }
            }
            .padding(.top, 60).padding(.bottom, 24)
            BizInView(0.1) { on in cta(14).bizRise(on) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20).padding(.top, 55)
    }

    private var wideRow: some View {
        // 웹 PC 처럼 반 칸에 한 줄로 — 많이 긴 언어만 접힌다
        let size = max(26, BZ.fit([C.leadTitle.now], base: 32, ls: -0.64, width: (box.w - 120) / 2))
        return BizInView(0, whole: true) { on in
            HStack(alignment: .top, spacing: 24) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(BZ.keep(C.leadTitle.now)).ft(size, .bold, Self.ink, lh: 1.4, ls: -0.02 * size).bizRise(on, blur: 16)
                    Text(BZ.keep(C.leadDesc.now)).ft(16, .regular, Self.soft, lh: 1.6, ls: -0.32).bizRise(on, blur: 16, delay: 0.2).padding(.top, 24)
                    cta(16).bizRise(on, delay: 0.4).padding(.top, 64)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                HStack(alignment: .top, spacing: 12) {
                    ForEach(C.stats.indices, id: \.self) { i in
                        VStack(alignment: .leading, spacing: 4) {
                            BizCount(value: C.stats[i].value, suffix: C.stats[i].suffix.now, run: on, delay: 0.1 + Double(i) * 0.2, size: 20)
                            Text(C.stats[i].label.now).ft(16, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.32)
                        }
                        .padding(.leading, 20).frame(maxWidth: .infinity, alignment: .leading)
                        .overlay(alignment: .leading) { Color(ft: 0x031F3F, 0.09).frame(width: 1) }
                        .accessibilityElement(children: .combine)
                        .bizRise(on, delay: 0.1 + Double(i) * 0.2)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, 48).padding(.bottom, 120)
    }
    private func cta(_ size: CGFloat) -> some View { BizPill(BizCopy.Intro.listItems[0].cta.now, size: size) { nav.push(BizCopy.Intro.listItems[0].href) } }
}

/// 0 에서 값까지 1초 동안 감속하며 세는 수
struct BizCount: View {
    let value: Double, suffix: String, run: Bool, delay: Double, size: CGFloat
    @State private var start: Date?
    @State private var done = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(paused: start == nil || done)) { line in
            let k = done || still ? 1 : start.map { min(1, max(0, line.date.timeIntervalSince($0) - delay)) } ?? 0
            Text(Int((value * (1 - pow(1 - k, 3))).rounded()).formatted(.number.locale(Locale(identifier: "en_US"))) + suffix)
                .ft(size, .semibold, .ftInk, lh: 1.48, ls: -0.02 * size).monospacedDigit().lineLimit(1).fixedSize()
        }
        .onChange(of: run, initial: true) { _, on in
            guard on, start == nil else { return }
            start = .now
            Task { try? await Task.sleep(for: .seconds(delay + 1.1)); done = true }
        }
        .accessibilityElement().accessibilityLabel(Int(value).formatted(.number.locale(Locale(identifier: "en_US"))) + suffix)
    }
}
