import SwiftUI

/// ⑥ 행사 성격(웹 SceneEvents) — 폰은 유리 카드와 흰 카드가 옆으로 흐르고, 넓은 화면은 타이핑 제목 + 카드 시연 → 가로 이동
struct BizEventsScene: View {
    @Environment(\.bizBox) private var box
    var body: some View {
        Group { if box.wide { BizEventsWide() } else { BizEventsPhone() } }
            .frame(maxWidth: .infinity)
            .background {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.white, Color(ft: 0xF5F5F5)], startPoint: .top, endPoint: .bottom).frame(height: 80)
                    Color(ft: 0xF5F5F5)
                }
                .ftUnderRail()
            }
            .bizAnchor("dock-events")
    }
}

private struct BizEventsPhone: View {
    @State private var live = false
    @State private var near = false
    private typealias E = BizCopy.Events
    /// 유리 카드의 세로 어긋남
    private static let down: [CGFloat] = [42, 0, 56, 92, 50, 12]

    var body: some View {
        let n = CGFloat(E.cards.count)
        VStack(spacing: 0) {
            BizInView(0.14) { on in
                VStack(spacing: 18) {
                    VStack(spacing: 0) { ForEach(Array(E.typing.enumerated()), id: \.offset) { Text($1.now).ft(36, .bold, Color(ft: 0x3D3931), lh: 1.28, ls: -0.72) } }
                        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                        .bizRise(on, blur: 16)
                    Text(BZ.keep(E.sub.now)).ft(15, .regular, Color(ft: 0x181F2B, 0.77), lh: 1.6, ls: -0.16).bizRise(on, blur: 16, delay: 0.1)
                }
                .multilineTextAlignment(.center).padding(.horizontal, 24)
            }
            BizInView(0.2, shift: 48) { on in
                BizStrip(loop: n * 240, time: Double(n) * 3, live: live) {
                    HStack(alignment: .top, spacing: 18) {
                        ForEach(E.cards.indices, id: \.self) { i in
                            BizEventFace(index: i, load: near).scaleEffect(x: 0.881, y: 0.878, anchor: .topLeading).frame(width: 222, height: 324, alignment: .topLeading)
                                .modifier(BizEventGlass(radius: 22)).padding(.top, Self.down[i])
                        }
                    }
                    .padding(.trailing, 18)
                }
                .frame(height: 416).ftUnderRail()
                .bizRise(on, y: 48, .bizLift(1))
            }
            .padding(.top, 34)
            BizInView(0.14) { on in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(E.secondTitle.enumerated()), id: \.offset) { i, l in
                        BizFlow(space: 6) {
                            Text(BZ.keep(l.now)).ft(28, .bold, Color(ft: 0x1C1F25), lh: 1.4, ls: -0.56)
                            if i == E.secondTitle.count - 1 {
                                Text(E.tag.now).ft(10.5, .bold, Color(ft: 0x1A1F29, 0.89), ls: -0.3).padding(.horizontal, 6).frame(height: 17).background(Color(ft: 0xF0EDED, 0.6), in: .capsule).offset(y: -4)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                .bizRise(on, blur: 16)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 32).padding(.trailing, 24).padding(.top, 120)
            BizStrip(loop: n * 256, time: Double(n) * 256 / 36, live: live, lead: 24) {
                HStack(spacing: 16) {
                    ForEach(E.cards.indices, id: \.self) { i in
                        let c = E.cards[i]
                        VStack(alignment: .leading, spacing: 0) {
                            BizPicture(name: c.photo, side: 300, placeholder: Color(ft: 0xECECEC), load: near).frame(width: 216, height: 244).clipShape(.rect(cornerRadius: 32, style: .continuous)).padding(.bottom, 12)
                            Text(c.desc.now).ft(14, .regular, Color(ft: 0x727780), lh: 1.6, ls: -0.28).lineLimit(1).padding(.horizontal, 12)
                            Text(c.title.now).ft(17, .bold, .black, lh: 1.48, ls: -0.34).lineLimit(1).padding(.horizontal, 12)
                        }
                        .padding(12).frame(width: 240, height: 343, alignment: .topLeading)
                        .background(.white, in: .rect(cornerRadius: 32, style: .continuous))
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.trailing, 16)
            }
            .frame(height: 343).ftUnderRail().padding(.top, 38)
        }
        .padding(.top, 140)
        .bizLive($live).bizNear(1.2) { near = $0 }
    }
}

/// 끝없이 흐르는 카드 줄 — 움직임 줄이기면 손으로 넘기는 줄
struct BizStrip<Content: View>: View {
    let loop: CGFloat, time: Double, live: Bool
    var reverse = false
    var lead: CGFloat = 0
    @ViewBuilder let content: () -> Content
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        if still {
            ScrollView(.horizontal, showsIndicators: false) { content().padding(.leading, lead) }.scrollClipDisabled()
        } else {
            BizTicker(loop: loop, time: time, reverse: reverse, live: live, content: content).padding(.leading, lead)
        }
    }
}

/// 유리 카드 바탕 — 뒤가 민무늬라 흐림은 보이지 않는다(비친 색을 미리 섞어 그림자가 비쳐 나오지 않게)
struct BizEventGlass: ViewModifier {
    let radius: CGFloat
    var tone: UInt32 = 0xF9F9F9
    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Color(ft: tone)).strokeBorder(.white, lineWidth: 1).shadow(color: Color(ft: 0x022047, 0.05), radius: 14, y: 6)
        }
    }
}

/// 유리 카드 안쪽(252×369 기준) — 사진 · 한 줄 설명 · 큰 줄(고치는 칸) · 정보 세 줄
struct BizEventFace: View {
    enum Field { case idle, pre, focus }
    let index: Int
    /// 고치는 칸이 강조된 카드는 사진이 12 만큼 길다
    var down: CGFloat = 0
    var field: Field = .idle
    var caret = false
    /// 상태 목록이 열렸나 · 둘째 항목 위에 있나(nil = 목록이 없는 카드)
    var menu: (open: Bool, hover: Bool)?
    var load: Bool?
    private typealias E = BizCopy.Events

    var body: some View {
        let c = E.cards[index], ink = Color(ft: 0x727780), grey = index == 1 || index == 4
        ZStack(alignment: .topLeading) {
            BizPicture(name: c.photo, side: 300, placeholder: Color(ft: 0xECECEC), load: load).frame(width: 210, height: 190 + down).clipShape(.rect(cornerRadius: 16, style: .continuous)).offset(x: 20, y: 20)
            Text(c.desc.now).ft(13, .regular, Color(ft: 0x4E535C), lh: 1.6, ls: -0.26).lineLimit(1).frame(width: 210, alignment: .leading).offset(x: 20, y: 218 + down)
            HStack(spacing: 1) {
                Text(c.title.now).ft(20, .regular, Color(ft: 0x333840), ls: -0.4).lineLimit(1)
                Color(ft: 0x4396FB).frame(width: 1.5, height: 20).opacity(caret ? 1 : 0)
            }
            .padding(.horizontal, 7).frame(width: 227, height: 32, alignment: .leading)
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color(ft: 0x1A7AF9, field == .focus ? 0.09 : field == .pre ? 0.05 : 0))
                    .strokeBorder(field == .focus ? Color(ft: 0x4396FB) : field == .pre ? Color(ft: 0xDCECFE) : .clear, lineWidth: 1)
            }
            .animation(.easeInOut(duration: 0.2), value: field)
            .offset(x: 13, y: 242 + down)
            VStack(spacing: 2) {
                meta(E.metaHost.now) { Text(E.metaVerified.now).ft(12, .regular, Color(ft: 0x8F959E), ls: -0.24) }
                meta(E.metaPay.now) { Text(E.metaSafe.now).ft(12, .regular, Color(ft: 0x8F959E), ls: -0.24) }
                meta(E.status.now) {
                    Text(E.statuses[grey ? 1 : 0].now).ft(10, .medium, grey ? ink : Color(ft: 0x2972E8), ls: -0.2)
                        .padding(.horizontal, 6).frame(height: 18).background(grey ? Color(ft: 0x07194C, 0.05) : Color(ft: 0x1A7AF9, 0.09), in: .rect(cornerRadius: 5, style: .continuous))
                }
            }
            .frame(width: 210).offset(x: 20, y: 284 + down)
            if let menu { list(menu).offset(x: 252 - 21 - 82, y: 244) }
        }
        .frame(width: 252, height: 369 + down * 2, alignment: .topLeading)
        .accessibilityElement(children: .ignore).accessibilityLabel("\(c.title.now), \(c.desc.now)")
    }
    private func meta(_ label: String, @ViewBuilder _ value: () -> some View) -> some View {
        HStack(spacing: 0) { Text(label).ft(12, .regular, Color(ft: 0x727780), ls: -0.12); Spacer(minLength: 4); value() }.lineLimit(1).frame(height: 20)
    }
    private func list(_ m: (open: Bool, hover: Bool)) -> some View {
        VStack(spacing: 2) {
            ForEach(Array(E.statuses.enumerated()), id: \.offset) { i, s in
                Text(s.now).ft(10, .medium, Color(ft: 0x4E535C), ls: -0.16).lineLimit(1).padding(.horizontal, 7).frame(maxWidth: .infinity, alignment: .leading).frame(height: 21)
                    .background(Color(ft: 0x07194C, i == 1 && m.hover ? 0.05 : 0), in: .rect(cornerRadius: 6, style: .continuous))
            }
        }
        .padding(5).frame(width: 82)
        .background { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(.white).shadow(color: Color(ft: 0x022047, 0.14), radius: 8.5, y: 7) }
        .scaleEffect(m.open ? 1 : 0.96, anchor: .bottomTrailing).offset(y: m.open ? 0 : 4).opacity(m.open ? 1 : 0)
        .animation(.bizEase(0.18), value: m.open).animation(.bizEase(0.15), value: m.hover)
    }
}
