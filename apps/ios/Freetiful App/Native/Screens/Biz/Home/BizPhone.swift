import SwiftUI

// 비즈 홈 장면 속 휴대폰 — 틀 · 상태줄 · 채팅 화면(웹 SceneIntro.parts.tsx). 치수는 화면 332×745 기준

/// 글 말풍선 폭 — 한 줄이면 글만큼, 넘치면 max 까지(CSS max-width)
struct BizCap: Layout {
    let max: CGFloat
    private func width(_ v: LayoutSubview, _ p: ProposedViewSize) -> CGFloat { min(v.sizeThatFits(.unspecified).width.rounded(.up), Swift.min(max, p.width ?? max)) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let v = subviews.first else { return .zero }
        let w = width(v, proposal)
        return CGSize(width: w, height: v.sizeThatFits(ProposedViewSize(width: w, height: nil)).height)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: b.origin, proposal: ProposedViewSize(width: b.width, height: nil))
    }
}

// MARK: - 틀

enum BizPhoneFrame {
    static let size = CGSize(width: 352, height: 775), screen = CGSize(width: 332, height: 745)
    static let rim = LinearGradient(stops: [.init(color: .white, location: 0), .init(color: Color(ft: 0xC9D2DF), location: 0.18), .init(color: Color(ft: 0xF1F4F8), location: 0.42), .init(color: Color(ft: 0xA7B2C4), location: 0.7), .init(color: Color(ft: 0xE6EAF0), location: 1)],
                                    startPoint: BZ.css(160, 355, 768).0, endPoint: BZ.css(160, 355, 768).1)
    /// 기운 폰(넓은 화면) — rotateX 21 · rotateY -2 · rotateZ 11.5 · scaleY 1.03 을 화면에 비춘 값
    static let tilt: CGAffineTransform = {
        let a = 0.979328, b = 0.17387, c = -0.205224, d = 0.944852, ox = 176.0, oy = 387.5
        return CGAffineTransform(a: a, b: b, c: c, d: d, tx: ox + 153.3 - (a * ox + c * oy), ty: oy + 28.5 - (b * ox + d * oy))
    }()
    private static let band: [(CGFloat, SIMD3<Double>)] = [(0, [246, 248, 252]), (0.1, [196, 205, 220]), (0.32, [156, 168, 188]), (0.62, [136, 149, 171]), (0.86, [112, 125, 147]), (1, [74, 84, 103])]
    /// 옆면 색 — 앞(밝은 은색) → 뒤(어두운 회청색)
    static func side(_ f: CGFloat) -> Color {
        var i = 0
        while i < band.count - 2, f > band[i + 1].0 { i += 1 }
        let a = band[i], b = band[i + 1], k = Double((f - a.0) / (b.0 - a.0)), c = (a.1 + (b.1 - a.1) * k) / 255
        return Color(red: c.x, green: c.y, blue: c.z)
    }
}

/// 옆면 두께 — 같은 모양을 (u, v)쪽으로 층층이 밀어 쌓는다
struct BizPhoneSide: View {
    let u: CGFloat, v: CGFloat, layers: Int
    var body: some View {
        Canvas { c, _ in
            for i in stride(from: layers, through: 1, by: -1) {
                let f = CGFloat(i) / CGFloat(layers)
                c.fill(Path(roundedRect: CGRect(x: 20 - 1.5 + u * f, y: 20 + 3.5 + v * f, width: 355, height: 768), cornerRadius: 60, style: .circular), with: .color(BizPhoneFrame.side(f)))
            }
        }
        .frame(width: 352 + 40, height: 775 + 40)
        .frame(width: 352, height: 775)
    }
}

/// 앞면 — 금속 테 · 검은 베젤 · 화면 · 아일랜드(352×775 칸)
struct BizPhoneFace<Screen: View>: View {
    var paper: Color = .white
    @ViewBuilder let screen: () -> Screen
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 60, style: .circular).fill(BizPhoneFrame.rim).frame(width: 355, height: 768).offset(x: -1.5, y: 3.5)
            RoundedRectangle(cornerRadius: 58, style: .circular).fill(Color(ft: 0x08090C)).strokeBorder(Color(ft: 0x30353E), lineWidth: 1.2).frame(width: 351, height: 764).offset(x: 0.5, y: 5.5)
            screen()
                .frame(width: 332, height: 745)
                .background(paper)
                .overlay(alignment: .top) { Capsule().fill(Color(ft: 0x050608)).frame(width: 98, height: 27).padding(.top, 9) }
                .clipShape(.rect(cornerRadius: 48, style: .circular))
                .offset(x: 10, y: 15)
        }
        .frame(width: 352, height: 775, alignment: .topLeading)
    }
}

/// 상태줄(9:41 · 신호 · 와이파이 · 배터리)
struct BizPhoneBar: View {
    var tone: Color = .ftInk
    var body: some View {
        HStack(spacing: 0) {
            Text("9:41").ft(12.5, .semibold, tone, ls: -0.2)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                Canvas { c, _ in
                    for (i, h) in [3.6, 5.6, 7.7, 10].enumerated() { c.fill(Path(roundedRect: CGRect(x: 4.1 * Double(i), y: 10 - h, width: 2.5, height: h), cornerRadius: 0.6), with: .color(tone)) }
                }
                .frame(width: 15, height: 10)
                BizSVG("M7 2.1c2.1 0 4 .8 5.4 2.2l1.1-1.1A9.1 9.1 0 0 0 7 .5 9.1 9.1 0 0 0 .5 3.2l1.1 1.1A7.6 7.6 0 0 1 7 2.1Zm0 3c1.2 0 2.4.5 3.2 1.3l1.1-1.1A6.1 6.1 0 0 0 7 3.6 6.1 6.1 0 0 0 2.7 5.3l1.1 1.1C4.6 5.6 5.8 5.1 7 5.1Zm0 3c.4 0 .8.2 1.1.4L7 9.6 5.9 8.5c.3-.2.7-.4 1.1-.4Z", 14, 10).fill(tone).frame(width: 14, height: 10)
                Canvas { c, _ in
                    c.stroke(Path(roundedRect: CGRect(x: 0.5, y: 0.5, width: 19, height: 10), cornerRadius: 3), with: .color(tone.opacity(0.38)), lineWidth: 1)
                    c.fill(Path(roundedRect: CGRect(x: 2, y: 2, width: 16, height: 7), cornerRadius: 1.7), with: .color(tone))
                    c.fill(BizSVG.parsed("M21 3.8v3.4c.7-.2 1.1-.9 1.1-1.7S21.7 4 21 3.8Z"), with: .color(tone.opacity(0.4)))
                }
                .frame(width: 23, height: 11)
            }
        }
        .padding(.horizontal, 26).padding(.top, 3)
        .frame(height: 30)
    }
}

// MARK: - 자주 쓰는 작은 그림

struct BizCalendarIcon: View {
    var size: CGFloat = 16
    var color: Color = .white
    var body: some View {
        Canvas { c, s in
            c.scaleBy(x: s.width / 16, y: s.height / 16)
            let line = StrokeStyle(lineWidth: 1.5, lineCap: .round)
            c.stroke(Path(roundedRect: CGRect(x: 2.2, y: 3.2, width: 11.6, height: 10.6), cornerRadius: 2.2), with: .color(color), style: line)
            c.stroke(BizSVG.parsed("M2.6 6.6h10.8M5.4 1.8v2.6M10.6 1.8v2.6"), with: .color(color), style: line)
            for x in [5.6, 8, 10.4] { c.fill(Path(ellipseIn: CGRect(x: x - 0.95, y: 9.6 - 0.95, width: 1.9, height: 1.9)), with: .color(color)) }
        }
        .frame(width: size, height: size)
    }
}

/// 파란 동그라미 체크
struct BizCheckDot: View {
    var size: CGFloat = 14
    var color: Color = Color(ft: 0x3180F7)
    var line: CGFloat = 1.7
    var mark: CGFloat = 0.62
    var body: some View {
        BizGlyph(d: "m2.4 5.2 1.8 1.8 3.5-3.7", box: 10, size: size * mark, line: line).frame(width: size, height: size).background(color, in: .circle)
    }
}

/// 프리티풀 비즈 얼굴 — 로고 앞 글자만 동그라미 안에
struct BizAvatar: View {
    let size: CGFloat
    var body: some View {
        let h = (size * 0.56).rounded()
        Image("web-logo-prettyful").resizable().scaledToFit().frame(height: h).fixedSize()
            .frame(width: h * 0.485, alignment: .leading).clipped().padding(.leading, 1)
            .frame(width: size, height: size).background(.white, in: .circle).overlay { Circle().strokeBorder(Color.ftLine, lineWidth: 1) }
    }
}

// MARK: - 채팅 화면

enum BizThread {
    enum Item { case msg(Int), timetable, schedule, program }
    static let items: [Item] = [.msg(0), .timetable, .msg(1), .schedule, .msg(2), .program, .msg(3)]
    static let times = ["10:02", "10:02", "10:05", "10:08", "10:11", "10:11", "10:13"]
    /// 단계: 말풍선이 하나씩 — 프리티풀 답장 앞에만 입력 중 점
    static let steps: [(show: Int, typing: Bool)] = [(1, false), (2, false), (2, true), (3, false), (3, true), (4, false), (5, false), (6, false), (6, true), (7, false)]
    static func mine(_ i: Int) -> Bool {
        switch items[i] {
        case .msg(let n): BizCopy.Intro.chatMessages[n].me
        case .schedule: false
        default: true
        }
    }
}

/// 새 말풍선 — 아래 모서리에서 커지며 톡
private struct BizPop: ViewModifier {
    let on: Bool, anchor: UnitPoint
    func body(content: Content) -> some View { content.scaleEffect(on ? 1 : 0.62, anchor: anchor).offset(y: on ? 0 : 10).opacity(on ? 1 : 0) }
}
/// 나타나는 순간 스스로 움직이는 것(줄 · 체크)
private struct BizEnter: ViewModifier {
    var y: CGFloat = 0, scale: CGFloat = 1, fade = true
    let animation: Animation
    let still: Bool
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var calm
    func body(content: Content) -> some View {
        let show = on || still || calm
        content.scaleEffect(show ? 1 : scale).offset(y: show ? 0 : y).opacity(show || !fade ? 1 : 0)
            .onAppear { withAnimation(animation) { on = true } }
    }
}
extension View {
    func bizEnter(y: CGFloat = 0, scale: CGFloat = 1, fade: Bool = true, _ animation: Animation, still: Bool = false) -> some View { modifier(BizEnter(y: y, scale: scale, fade: fade, animation: animation, still: still)) }
    /// 줄이 차례로(si-slot)
    func bizSlot(_ i: Int, still: Bool = false) -> some View { bizEnter(y: 6, .timingCurve(0.2, 0.9, 0.3, 1, duration: 0.4).delay(0.24 + Double(i) * 0.11), still: still) }
    /// 체크가 톡(si-ck)
    func bizCheckPop(_ i: Int, still: Bool = false) -> some View { bizEnter(scale: 0, fade: false, .spring(duration: 0.36, bounce: 0.42).delay(0.33 + Double(i) * 0.11), still: still) }
}

struct BizChatScreen: View {
    let step: Int
    /// 대화 칸 높이를 묶는다(카드 제목 뒤로 새 말이 숨지 않게)
    var listMax: CGFloat?
    @State private var tall: CGFloat = 0
    private static let me = Color(ft: 0x3180F7), other = Color(ft: 0xF2F3F5)

    var body: some View {
        let st = step > 0 ? BizThread.steps[min(step, BizThread.steps.count) - 1] : (show: 0, typing: false)
        let room = listMax ?? 745 - 30 - 50 - 62
        VStack(spacing: 0) {
            BizPhoneBar()
            head
            // 넘치면 위로 밀린다
            thread(st.show, st.typing)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                .offset(y: -max(0, tall - room))
                .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.5), value: tall)
                .frame(height: room, alignment: .top)
                .clipped()
                .overlay(alignment: .top) { LinearGradient(stops: [.init(color: .white, location: 0.25), .init(color: .white.opacity(0), location: 1)], startPoint: .top, endPoint: .bottom).frame(height: 14) }
            Spacer(minLength: 0)
            input
        }
        .background(.white)
    }

    private var head: some View {
        HStack(spacing: 0) {
            BizGlyph(d: "M13.6 4.6 7.2 11l6.4 6.4", box: 22, size: 22, color: .ftInk, line: 2)
            HStack(spacing: 5) {
                Text(BizCopy.Intro.chatPartnerName.now).ft(15.5, .bold, .ftInk, ls: -0.3).lineLimit(1)
                ZStack {
                    BizGlyph(d: "M8 .9l1.8 1.3 2.2-.1.7 2.1 1.8 1.3-.7 2.1.7 2.1-1.8 1.3-.7 2.1-2.2-.1L8 15.1l-1.8-1.3-2.2.1-.7-2.1-1.8-1.3.7-2.1-.7-2.1 1.8-1.3.7-2.1 2.2.1Z", box: 16, size: 15, color: .ftBlue)
                    BizGlyph(d: "m5.3 8.1 1.8 1.8 3.6-3.7", box: 16, size: 15, line: 1.5)
                }
            }
            .padding(.leading, 8)
            Spacer(minLength: 0)
            VStack(spacing: 2.2) { ForEach(0..<3, id: \.self) { _ in Circle().fill(Color.ftInk).frame(width: 3.4, height: 3.4) } }.frame(width: 20, height: 20)
        }
        .padding(.horizontal, 12).frame(height: 50)
        .overlay(alignment: .bottom) { Color.ftFill.frame(height: 1) }
    }

    private func thread(_ show: Int, _ typing: Bool) -> some View {
        VStack(spacing: 0) {
            Text("2026.11.09").ft(11, .regular, .ftHint, ls: 0).padding(.top, 8).padding(.bottom, 2)
            ForEach(0..<min(show, BizThread.items.count), id: \.self) { i in
                let me = BizThread.mine(i), first = i == 0 || BizThread.mine(i - 1) != me
                let next: Bool? = i + 1 < show ? BizThread.mine(i + 1) : nil
                // 꼬리는 입력 중 점까지 한 묶음으로, 시각은 진짜 말풍선만 본다
                let tailed = (next ?? (typing ? false : nil)) != me
                row(me, first, next != me ? BizThread.times[i] : nil) { shell(me, tailed) { bubble(BizThread.items[i], me) } }
                    .transition(pop(me))
            }
            if typing {
                row(false, show == 0 || BizThread.mine(show - 1), nil) { shell(false, true) { BizTyping() } }.transition(pop(false))
            }
        }
        .padding(.horizontal, 12).padding(.top, 6).padding(.bottom, 14)
        .animation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.42), value: step)
    }
    private func pop(_ me: Bool) -> AnyTransition {
        .asymmetric(insertion: .modifier(active: BizPop(on: false, anchor: me ? .bottomTrailing : .bottomLeading), identity: BizPop(on: true, anchor: me ? .bottomTrailing : .bottomLeading)), removal: .opacity.animation(.easeOut(duration: 0.1)))
    }

    private func row<B: View>(_ me: Bool, _ first: Bool, _ time: String?, @ViewBuilder _ body: () -> B) -> some View {
        let stamp = Text(time ?? "").ft(10.5, .regular, .ftHint, ls: 0).monospacedDigit().fixedSize().padding(.bottom, 1)
        return HStack(alignment: .top, spacing: 7) {
            if !me { if first { BizAvatar(size: 30) } else { Color.clear.frame(width: 30, height: 1) } }
            HStack(alignment: .bottom, spacing: 6) {
                if me, time != nil { stamp }
                body()
                if !me, time != nil { stamp }
            }
        }
        .padding(me ? .trailing : .leading, 2)
        .frame(maxWidth: .infinity, alignment: me ? .trailing : .leading)
        .padding(.top, first ? 12 : 4)
    }

    private func shell<B: View>(_ me: Bool, _ tailed: Bool, @ViewBuilder _ body: () -> B) -> some View {
        let color = me ? Self.me : Self.other, r: CGFloat = 18, t: CGFloat = tailed ? 8 : 18
        return body()
            .background(color, in: UnevenRoundedRectangle(topLeadingRadius: r, bottomLeadingRadius: me ? r : t, bottomTrailingRadius: me ? t : r, topTrailingRadius: r, style: .circular))
            .overlay(alignment: me ? .bottomTrailing : .bottomLeading) {
                if tailed {
                    BizSVG("M1.18357 17.3377C-0.111638 17.3377 -0.464878 15.7977 0.736136 15.3694C3.85642 14.2679 5.97645 11.5755 6 8.60767V0H8.41321V0.90768C8.41321 5.50727 10.827 9.74992 14.8539 12.4424C15.1601 12.6463 15.3367 12.9727 15.3014 13.3092C15.2778 13.6458 15.0659 13.9518 14.7244 14.1251C10.7093 16.1751 5.97586 17.3173 1.18357 17.3377Z", 16, 18)
                        .fill(color).frame(width: 16, height: 18).scaleEffect(x: me ? -1 : 1).offset(x: me ? 6 : -6, y: 4)
                }
            }
    }

    @ViewBuilder private func bubble(_ item: BizThread.Item, _ me: Bool) -> some View {
        switch item {
        case .msg(let n):
            BizCap(max: me ? 212 : 196) {
                Text(BizCopy.Intro.chatMessages[n].text.now).ft(14, .regular, me ? .white : .ftInk, lh: 1.45, ls: -0.2).padding(.horizontal, 13).padding(.vertical, 9)
            }
        case .timetable: file(BizCopy.Intro.ChatTimetable.title.now, BizCopy.Intro.ChatTimetable.sub.now)
        case .program: file(BizCopy.Intro.ChatProgram.title.now, BizCopy.Intro.ChatProgram.sub.now)
        case .schedule: schedule
        }
    }
    private func file(_ title: String, _ sub: String) -> some View {
        BizCap(max: 214) {
            HStack(spacing: 9) {
                BizCalendarIcon().frame(width: 34, height: 34).background(.white.opacity(0.2), in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).ft(13.5, .bold, .white, lh: 1.35, ls: -0.2)
                    Text(sub).ft(11.5, .regular, .white.opacity(0.8), lh: 1.4, ls: -0.1)
                }
            }
            .padding(.vertical, 9).padding(.leading, 9).padding(.trailing, 13)
        }
    }
    private var schedule: some View {
        typealias C = BizCopy.Intro.ChatScheduleCard
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                BizCalendarIcon(size: 15).frame(width: 30, height: 30).background(Self.me, in: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(C.title.now).ft(13.5, .bold, .ftInk, lh: 1.3, ls: -0.2)
                    Text(C.sub.now).ft(11, .regular, .ftSub, lh: 1.35, ls: -0.1)
                }
            }
            .padding(.horizontal, 2)
            VStack(spacing: 0) {
                ForEach(Array(C.slots.enumerated()), id: \.offset) { i, slot in
                    HStack(spacing: 8) {
                        Text(slot).ft(11.5, .semibold, .ftInk, ls: -0.1).monospacedDigit().frame(width: 34, alignment: .leading)
                        Text("\(C.host.now) \(C.hosts[i])").ft(11.5, .regular, .ftInk3, ls: -0.1).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        BizCheckDot(size: 15, line: 1.6, mark: 0.6).bizCheckPop(i)
                    }
                    .frame(height: 26)
                    .overlay(alignment: .bottom) { if i < C.slots.count - 1 { Color.ftFill.frame(height: 1) } }
                    .bizSlot(i)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 3)
            .background(.white, in: .rect(cornerRadius: 12, style: .circular))
            .padding(.top, 9)
            Text(C.done.now).ft(11.5, .semibold, Self.me, lh: 1.35, ls: -0.1).padding(.horizontal, 2).padding(.top, 8).bizSlot(C.slots.count)
        }
        .padding(10).frame(width: 210, alignment: .leading)
    }

    private var input: some View {
        HStack(spacing: 8) {
            BizGlyph(d: "M11 4v14M4 11h14", box: 22, size: 22, color: .ftInk3, line: 1.8)
            HStack(spacing: 0) {
                Text(BizCopy.Intro.chatInputPlaceholder.now).ft(13, .regular, .ftMute, ls: 0).lineLimit(1)
                Spacer(minLength: 0)
                Canvas { c, _ in
                    c.fill(Path(ellipseIn: CGRect(x: 1.6, y: 1.6, width: 16.8, height: 16.8)), with: .color(.ftMute))
                    for x in [7.3, 12.7] { c.fill(Path(ellipseIn: CGRect(x: x - 1.1, y: 7.3, width: 2.2, height: 2.2)), with: .color(.white)) }
                    c.stroke(BizSVG.parsed("M6.6 11.6c.8 1.3 2 2 3.4 2s2.6-.7 3.4-2"), with: .color(.white), style: StrokeStyle(lineWidth: 1.3, lineCap: .round))
                }
                .frame(width: 20, height: 20)
            }
            .padding(.leading, 14).padding(.trailing, 8).frame(height: 38).background(Color.ftFill, in: .capsule)
            BizGlyph(d: "M3.2 10.2 18.6 3.4c.5-.2 1 .3.8.8L12.6 19.6c-.2.5-1 .5-1.1-.1l-1.4-6.2c0-.2-.2-.3-.4-.4L3.3 11.4c-.6-.1-.6-.9-.1-1.2Z", box: 22, size: 22, color: Color(ft: 0xC5CBD3))
        }
        .padding(.horizontal, 12).padding(.bottom, 6).frame(height: 62)
    }
}

/// 입력 중 점 세 개
private struct BizTyping: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.bizAwake) private var awake
    var body: some View {
        TimelineView(.animation(paused: still || !awake)) { line in
            let t = line.date.timeIntervalSinceReferenceDate
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { i in
                    let k = Self.wave((t - Double(i) * 0.16) / 1.1)
                    Circle().fill(Color.ftHint).frame(width: 6, height: 6).opacity(0.35 + 0.65 * k).offset(y: -3 * k)
                }
            }
        }
        .padding(.horizontal, 14).frame(height: 37)
    }
    /// 한 바퀴의 0 → 35% 에서 올라갔다 70% 까지 내려온다
    private static func wave(_ x: Double) -> Double {
        let p = x - x.rounded(.down), t = p < 0.35 ? p / 0.35 : p < 0.7 ? 1 - (p - 0.35) / 0.35 : 0
        return t * t * (3 - 2 * t)
    }
}
