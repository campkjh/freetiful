import SwiftUI
import UIKit

/// 비즈 고객사 — 웹 biz/clients. 흐르는 로고 띠 → 숫자 → 웨딩홀 → 기업행사 → 후기 → 마무리
struct BizClientsScreen: View {
    static let events = (0..<52).map { String(format: "bizp-logo-%02d", $0) }
    static let halls = (0..<18).map { String(format: "bizp-hall-%02d", $0) }
    static let partners = ["bizp-partner-0", "bizp-partner-1"]
    @Environment(\.ftNav) private var nav

    var body: some View {
        let wide = BizWidth.wide
        BizSubPage(title: BizClientsCopy.eyebrow.now, current: "clients") {
            BizSubHead(eyebrow: BizClientsCopy.eyebrow.now, title: BizClientsCopy.title.map(\.now).joined(separator: "\n"), lead: BizClientsCopy.lead.now, leadWidth: 620).frame(maxWidth: 1100)
            belts
            stats.padding(.horizontal, BizWidth.gutter).padding(.top, wide ? 88 : 56).frame(maxWidth: 1100)
            halls.padding(.horizontal, BizWidth.gutter).padding(.top, wide ? 128 : 88).frame(maxWidth: 1100)
            events.padding(.horizontal, BizWidth.gutter).padding(.top, wide ? 128 : 88).frame(maxWidth: 1100)
            reviews.padding(.top, wide ? 128 : 88).frame(maxWidth: 1100)
            closing.padding(.horizontal, BizWidth.gutter).padding(.top, wide ? 112 : 72).frame(maxWidth: 1100)
        }
    }

    /// 두 줄이 서로 반대로 흐른다 — 1줄 = 기업 앞 절반, 2줄 = 뒤 절반 + 웨딩 파트너
    private var belts: some View {
        let wide = BizWidth.wide
        let half = (Self.events.count + 1) / 2
        let rows = [Array(Self.events[..<half]), Array(Self.events[half...]) + Self.partners + Self.halls]
        return VStack(spacing: wide ? 16 : 12) {
            ForEach(0..<2, id: \.self) { i in
                BizLogoBelt(logos: rows[i], back: i == 1, cell: wide ? CGSize(width: 184, height: 80) : CGSize(width: 148, height: 64), radius: wide ? 22 : 18, gap: wide ? 16 : 12)
                    .frame(height: wide ? 80 : 64)
                    .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.09), .init(color: .black, location: 0.91), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing))
            }
        }
        .bizSubRise(24, 0.22)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var stats: some View {
        let roomy = BizWidth.roomy, wide = BizWidth.wide
        let all = Array(BizClientsCopy.stats.enumerated())
        if roomy {
            HStack(spacing: wide ? 16 : 12) {
                ForEach(all, id: \.offset) { _, s in
                    VStack(alignment: .leading, spacing: wide ? 10 : 6) {
                        Text(s.label.now).ft(wide ? 16 : 15, .semibold, .ftHint, lh: 1.5)
                        BizSubCount(target: s.value, suffix: s.suffix.now, size: wide ? 48 : 38, tracking: wide ? -2 : -1.2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, wide ? 28 : 24).padding(.vertical, wide ? 34 : 28)
                    .background(Color.ftFillSoft, in: .rect(cornerRadius: wide ? 28 : 24, style: .continuous))
                }
            }
            .bizSubRise(28)
        } else {
            VStack(spacing: 0) {
                ForEach(all, id: \.offset) { i, s in
                    HStack(spacing: 12) {
                        Text(s.label.now).ft(15, .semibold, .ftSub, lh: 1.5)
                        Spacer(minLength: 0)
                        BizSubCount(target: s.value, suffix: s.suffix.now, size: 26)
                    }
                    .padding(.vertical, 16)
                    .overlay(alignment: .top) { if i > 0 { Color(ft: 0xEEF0F3).frame(height: 1) } }
                }
            }
            .padding(.horizontal, 24).padding(.vertical, 8)
            .background(Color.ftFillSoft, in: .rect(cornerRadius: 24, style: .continuous))
            .bizSubRise(28)
        }
    }

    private var halls: some View {
        let wide = BizWidth.wide, roomy = BizWidth.roomy
        let layout = roomy ? AnyLayout(HStackLayout(spacing: wide ? 16 : 12)) : AnyLayout(VStackLayout(spacing: 12))
        return VStack(spacing: 0) {
            BizSectionHead(eyebrow: BizClientsCopy.hallEyebrow.now, title: BizClientsCopy.hallTitle.now, desc: BizClientsCopy.hallDesc.now).padding(.horizontal, roomy ? 0 : 4)
            layout {
                ForEach(0..<2, id: \.self) { i in
                    VStack(spacing: 0) {
                        Image(Self.partners[i]).resizable().scaledToFit().frame(maxWidth: 300).padding(.horizontal, 24).padding(.vertical, 12)
                            .frame(maxWidth: .infinity).frame(height: wide ? 176 : 132)
                            .background(.white, in: .rect(cornerRadius: 22, style: .continuous)).accessibilityHidden(true)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 12) { partnerName(i); Spacer(minLength: 0); since }
                            VStack(alignment: .leading, spacing: 8) { partnerName(i); since }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 12).padding(.top, 16).padding(.bottom, 8)
                        .frame(maxHeight: .infinity, alignment: .top)
                    }
                    .padding(10)
                    .background(Color(ft: 0xF2F7FF), in: .rect(cornerRadius: 28, style: .continuous))
                    .bizSubRise(32, Double(i) * 0.1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, wide ? 44 : 30)
            BizLogoGrid(logos: Self.halls, columns: wide ? 6 : roomy ? 3 : 2, height: wide ? 92 : 76, logoHeight: wide ? 46 : 40, pad: 16, label: BizClientsCopy.hallLogos.now)
                .padding(.top, wide ? 16 : 12)
        }
    }
    private func partnerName(_ i: Int) -> some View { Text(BizClientsCopy.partnerNames[i].now).ft(BizWidth.pick(17, 19), .bold, .ftInk, ls: -0.3) }
    private var since: some View {
        Text(BizClientsCopy.since.now).ft(13, .semibold, .ftBlue).fixedSize().padding(.horizontal, 12).padding(.vertical, 5).background(.white, in: .capsule)
    }

    private var events: some View {
        let wide = BizWidth.wide, roomy = BizWidth.roomy
        return VStack(spacing: 0) {
            BizSectionHead(eyebrow: BizClientsCopy.eventEyebrow.now, title: BizClientsCopy.eventTitle.now, desc: BizClientsCopy.eventDesc.now).padding(.horizontal, roomy ? 0 : 4)
            BizLogoGrid(logos: Self.events, columns: wide ? 8 : roomy ? 4 : 3, height: wide ? 76 : 64, logoHeight: wide ? 32 : 28, pad: 12, label: BizClientsCopy.eventLogos.now)
                .padding(.top, wide ? 44 : 30)
        }
    }

    private var reviews: some View {
        let wide = BizWidth.wide, side: CGFloat = BizWidth.roomy ? 32 : 24
        return VStack(spacing: 0) {
            BizSectionHead(eyebrow: BizClientsCopy.reviewEyebrow.now, title: BizClientsCopy.reviewTitle.now).padding(.horizontal, side)
            Group {
                if wide {
                    HStack(alignment: .top, spacing: 16) { ForEach(0..<3, id: \.self) { review($0).frame(maxWidth: .infinity) } }.padding(.horizontal, 32)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(0..<3, id: \.self) { review($0).frame(width: min(360, FTLayout.shared.width * (BizWidth.roomy ? 0.6 : 0.84))) }
                        }
                        .scrollTargetLayout()
                    }
                    .contentMargins(.horizontal, BizWidth.gutter, for: .scrollContent)
                    .scrollTargetBehavior(.viewAligned)
                    .scrollClipDisabled()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, wide ? 44 : 30)
        }
    }
    private func review(_ i: Int) -> some View {
        let r = BizClientsCopy.reviews[i]
        return VStack(alignment: .leading, spacing: 0) {
            Text("\u{201C}").ft(44, .bold, Color(ft: 0xC9E2FF)).frame(height: 32, alignment: .top).accessibilityHidden(true)
            Text(r.quote.now).ft(BizWidth.pick(16, 17), .medium, .ftInk2, lh: 1.7).padding(.top, 10)
            Spacer(minLength: 22)
            HStack(spacing: 12) {
                Text(String(r.author.now.prefix(1))).ft(15, .bold, .ftBlue).frame(width: 40, height: 40).background(.white, in: .circle).shadow(color: Color(ft: 0x001733, 0.06), radius: 1, y: 1).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(r.author.now).ft(15, .bold, .ftInk)
                    Text(r.role.now).ft(13, .medium, .ftHint, lh: 1.4)
                }
            }
        }
        .padding(BizWidth.pick(28, 30))
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .background(Color.ftFillSoft, in: .rect(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .combine)
        .bizSubRise(32, Double(i) * 0.1)
    }

    private var closing: some View {
        let wide = BizWidth.wide
        return VStack(spacing: wide ? 36 : 30) {
            Text(BizClientsCopy.closing.map(\.now).joined(separator: "\n")).ft(wide ? 44 : 26, .bold, .white, lh: 1.4, ls: wide ? -1.5 : -0.7).multilineTextAlignment(.center)
            BizPairButtons(second: BizClientsCopy.about.now, first: BizClientsCopy.ask.now, onSecond: { nav.push("/biz/ceo") }, onFirst: { nav.push("/biz/inquiry") }).frame(maxWidth: 460)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 24).padding(.top, wide ? 72 : 44).padding(.bottom, wide ? 60 : 32)
        .background(alignment: .top) {
            EllipticalGradient(colors: [Color.ftBlue.opacity(0.34), Color.ftBlue.opacity(0)], center: .center).frame(width: 720, height: 420).offset(y: -230)
        }
        .background(Color.ftInk)
        .clipShape(.rect(cornerRadius: wide ? 32 : 28, style: .continuous))
        .bizSubRise(32)
    }
}

/// 로고 판 — 판이 보이면 칸들이 차례로 떠오른다
private struct BizLogoGrid: View {
    let logos: [String]
    let columns: Int
    let height: CGFloat
    let logoHeight: CGFloat
    let pad: CGFloat
    let label: String
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let on = shown || still
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            ForEach(Array(stride(from: 0, to: logos.count, by: columns)), id: \.self) { row in
                GridRow {
                    ForEach(row..<(row + columns), id: \.self) { i in
                        if i < logos.count {
                            Image(logos[i]).resizable().scaledToFit().frame(maxHeight: logoHeight).padding(.horizontal, pad)
                                .frame(maxWidth: .infinity).frame(height: height)
                                .background(.white, in: .rect(cornerRadius: height > 70 ? 18 : 16, style: .continuous))
                                .opacity(on ? 1 : 0).offset(y: on ? 0 : 18)
                                .animation(.ftSlide(0.7).delay(Double(min(i, 28)) * 0.022), value: on)
                        } else { Color.clear.frame(height: height) }
                    }
                }
            }
        }
        .padding(10)
        .background(Color.ftFillSoft, in: .rect(cornerRadius: 28, style: .continuous))
        .onScrollVisibilityChange(threshold: 0.08) { if $0 { shown = true } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }
}

/// 흐르는 로고 띠 — 회색으로 눌러 둔 칸을 시스템이 혼자 굴린다(화면 코드는 쉬고 있다)
private struct BizLogoBelt: UIViewRepresentable {
    let logos: [String]
    /// 오른쪽으로 흐르기
    let back: Bool
    let cell: CGSize
    let radius: CGFloat
    let gap: CGFloat

    func makeUIView(context: Context) -> Belt { Belt() }
    func updateUIView(_ view: Belt, context: Context) { view.show(self) }
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: Belt, context: Context) -> CGSize? { CGSize(width: proposal.width ?? 300, height: cell.height) }

    final class Belt: UIView {
        private let track = CALayer()
        private var key = ""
        private var travel: CGFloat = 0
        private var seconds = 0.0
        private var back = false

        func show(_ b: BizLogoBelt) {
            let next = "\(b.logos.count)|\(b.cell.width)|\(b.back)"
            guard next != key else { return }
            key = next
            clipsToBounds = true
            isUserInteractionEnabled = false
            if track.superlayer == nil { layer.addSublayer(track) }
            track.sublayers?.forEach { $0.removeFromSuperlayer() }
            let step = b.cell.width + b.gap
            var marks: [CALayer] = []
            for i in 0..<(b.logos.count * 2) {   // 한 바퀴 뒤에 똑같은 줄을 이어 붙여 끊김이 없다
                let box = CALayer()
                box.frame = CGRect(x: CGFloat(i) * step, y: 0, width: b.cell.width, height: b.cell.height)
                box.backgroundColor = UIColor(ft: 0xF9FAFB).cgColor
                box.cornerRadius = b.radius
                box.cornerCurve = .continuous
                let mark = CALayer()
                mark.contentsGravity = .resizeAspect
                mark.contentsScale = 3
                box.addSublayer(mark)
                track.addSublayer(box)
                marks.append(mark)
            }
            travel = CGFloat(b.logos.count) * step
            seconds = Double(b.logos.count) * 2.6
            back = b.back
            run()
            let logos = b.logos, cell = b.cell, room = CGSize(width: b.cell.width - 40, height: b.cell.height * 0.46)
            Task {
                let images = await Task.detached(priority: .userInitiated) { logos.map { Self.muted($0) } }.value
                guard key == next else { return }
                CATransaction.begin()
                CATransaction.setDisableActions(true)
                for (i, mark) in marks.enumerated() {
                    guard let image = images[i % images.count] else { continue }
                    let k = min(room.width / CGFloat(image.width), room.height / CGFloat(image.height))
                    let size = CGSize(width: CGFloat(image.width) * k, height: CGFloat(image.height) * k)
                    mark.frame = CGRect(x: (cell.width - size.width) / 2, y: (cell.height - size.height) / 2, width: size.width, height: size.height)
                    mark.contents = image
                }
                CATransaction.commit()
            }
        }

        override func didMoveToWindow() { super.didMoveToWindow(); run() }

        private func run() {
            track.removeAnimation(forKey: "flow")
            guard window != nil, travel > 0, !UIAccessibility.isReduceMotionEnabled else { return }
            let flow = CABasicAnimation(keyPath: "transform.translation.x")
            flow.fromValue = back ? -travel : 0
            flow.toValue = back ? 0 : -travel
            flow.duration = seconds
            flow.repeatCount = .infinity
            flow.isRemovedOnCompletion = false   // 앱을 나갔다 와도 이어 흐른다
            track.add(flow, forKey: "flow")
        }

        /// 흑백 · 옅게. 흰 바탕이 든 로고도 회색 칸에 스며들게 곱해 그린다
        nonisolated private static func muted(_ name: String) -> CGImage? {
            guard let image = UIImage(named: name)?.cgImage,
                  let c = CGContext(data: nil, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return nil }
            let box = CGRect(x: 0, y: 0, width: image.width, height: image.height)
            c.setFillColor(gray: 0.98, alpha: 1)
            c.fill(box)
            c.setAlpha(0.62)
            c.setBlendMode(.multiply)
            c.draw(image, in: box)
            return c.makeImage()
        }
    }
}
