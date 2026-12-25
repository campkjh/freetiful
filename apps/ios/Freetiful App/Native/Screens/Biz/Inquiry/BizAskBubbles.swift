import SwiftUI

/// 말풍선 윤곽 — 묶음의 마지막 말이면 아래 바깥 모서리에 꼬리(프리티풀 채팅과 같은 도형)가 맞물린다
struct BizAskBubbleShape: Shape {
    let mine: Bool, tail: Bool
    func path(in r: CGRect) -> Path {
        let round = min(20, r.height / 2), sharp: CGFloat = tail ? 8 : round
        let p = UnevenRoundedRectangle(topLeadingRadius: round, bottomLeadingRadius: mine ? round : sharp, bottomTrailingRadius: mine ? sharp : round, topTrailingRadius: round, style: .continuous).path(in: r)
        guard tail else { return p }
        // 꼬리 좌표 (6,14) 가 말풍선 아래 모서리
        let place = mine ? CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: r.maxX + 6, ty: r.maxY - 14) : CGAffineTransform(translationX: r.minX - 6, y: r.maxY - 14)
        // 뒤집은 꼬리는 도는 방향이 반대라 그냥 더하면 겹친 자리가 비어 보인다 — 한 도형으로 합친다
        return p.union(Self.tailPath.applying(place))
    }
    private static let tailPath = Path { p in
        p.move(to: CGPoint(x: 1.184, y: 17.338))
        p.addCurve(to: CGPoint(x: 0.736, y: 15.369), control1: CGPoint(x: -0.112, y: 17.338), control2: CGPoint(x: -0.465, y: 15.798))
        p.addCurve(to: CGPoint(x: 6, y: 8.608), control1: CGPoint(x: 3.856, y: 14.268), control2: CGPoint(x: 5.976, y: 11.576))
        p.addLine(to: CGPoint(x: 6, y: 0))
        p.addLine(to: CGPoint(x: 8.413, y: 0))
        p.addLine(to: CGPoint(x: 8.413, y: 0.908))
        p.addCurve(to: CGPoint(x: 14.854, y: 12.442), control1: CGPoint(x: 8.413, y: 5.507), control2: CGPoint(x: 10.827, y: 9.75))
        p.addCurve(to: CGPoint(x: 15.301, y: 13.309), control1: CGPoint(x: 15.16, y: 12.646), control2: CGPoint(x: 15.337, y: 12.973))
        p.addCurve(to: CGPoint(x: 14.724, y: 14.125), control1: CGPoint(x: 15.278, y: 13.646), control2: CGPoint(x: 15.066, y: 13.952))
        p.addCurve(to: CGPoint(x: 1.184, y: 17.338), control1: CGPoint(x: 10.709, y: 16.175), control2: CGPoint(x: 5.976, y: 17.317))
        p.closeSubpath()
    }
}

/// 상대 프로필(프리티풀 f 마크)
struct BizAskAvatar: View {
    var size: CGFloat = 40
    var body: some View {
        Image("bizp-mark").resizable().frame(width: size, height: size)
            .background(.white, in: Circle())
            .overlay { Circle().strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1) }
            .accessibilityHidden(true)
    }
}

/// 한 줄 — 상대는 왼쪽(묶음 첫 줄에 프로필), 나는 오른쪽. 새로 나온 말풍선은 꼬리 쪽 모서리에서 커지며 올라온다
struct BizAskRow: View {
    let ask: BizAsk
    let message: BizAsk.Message
    let first: Bool, last: Bool, showsTime: Bool
    /// 대화 칸 폭
    let width: CGFloat

    private var mine: Bool { message.mine }
    /// 고른 뒤 섭외가 아닌 유형으로 바꿨으면 희망 사회자는 접수에 안 붙는다
    private var unused: Bool { message.step == .pros && ask.answers.type?.picksPros != true }
    private var editable: Bool { ask.canEdit && message.step != .file && !unused }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !mine {
                Group { if first { BizAskAvatar() } else { Color.clear.frame(height: 1) } }
                    .frame(width: 40).frame(maxHeight: .infinity, alignment: .top)
            }
            // 말풍선과 시간이 한 묶음으로 줄의 78% 안에 — 시간은 늘 말풍선 바로 옆
            HStack(alignment: .bottom, spacing: 6) {
                if mine { time }
                bubble
                if !mine { time }
            }
            .frame(maxWidth: max(160, width * 0.78), alignment: mine ? .trailing : .leading)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
    }

    @ViewBuilder private var time: some View {
        if showsTime { Text(BizAskClock.time(message.at)).ft(12, .regular, .ftHint, ls: 0).monospacedDigit().fixedSize().padding(.bottom, 3) }
    }

    @ViewBuilder private var bubble: some View {
        let shape = BizAskBubbleShape(mine: mine, tail: last)
        Group {
            if let say = message.say {
                words(BizAskClock.words(say, message).now, .ftInk)
                    .background { shape.fill(.white).shadow(color: Color(ft: 0x0F172A, 0.05), radius: 1, y: 1) }
                    .textSelection(.disabled)
            } else if let step = message.step {
                Button { FTHaptic.tap(); ask.edit(step) } label: {
                    answer(step).background { shape.fill(Color.ftPrimary) }
                        .overlay {
                            if ask.editing == step { RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(Color.ftPrimary.opacity(0.4), lineWidth: 2).padding(-4) }
                        }
                }
                .buttonStyle(BizAskPlain())
                .allowsHitTesting(editable)
                // 사회자 답은 글 자체에 '희망 사회자:' 가 있다
                .accessibilityLabel(editable ? "\(step == .pros ? "" : ask.field(step).now + ": ")\(ask.answerText(step)) · \(BizAskCopy.editAria.now)" : ask.answerText(step))
                .opacity(unused ? 0.4 : 1)
                .animation(.easeOut(duration: 0.3), value: unused)
                .keyframeAnimator(initialValue: 1.0, trigger: ask.pulse[step] ?? 0) { view, k in view.scaleEffect(k) } keyframes: { _ in
                    CubicKeyframe(1.06, duration: 0.17)
                    CubicKeyframe(1, duration: 0.25)
                }
            }
        }
        .modifier(BizAskGrow(on: message.at >= ask.openedAt, mine: mine))
    }

    private func words(_ text: String, _ color: Color) -> some View {
        Text(text).ft(16, .regular, color, lh: 1.4, ls: 0).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 16).padding(.vertical, 10)
    }
    @ViewBuilder private func answer(_ step: BizAsk.Step) -> some View {
        if step == .file, let name = message.fileName {
            HStack(spacing: 8) {
                FTIcon("chat-Document", 18, .white)
                Text(name).ft(15, .regular, .white, lh: 1.4, ls: 0).multilineTextAlignment(.leading)
                if let size = message.fileSize { Text(BizAskFile.size(size)).ft(12, .semibold, .white.opacity(0.8), ls: 0).monospacedDigit().fixedSize() }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        } else {
            words(ask.answerText(step), .white)
        }
    }
}

/// 말풍선은 눌러도 줄지 않는다
struct BizAskPlain: ButtonStyle { func makeBody(configuration: Configuration) -> some View { configuration.label.contentShape(.rect) } }

/// 꼬리 쪽 아래 모서리에서 작게 시작해 살짝 올라오며 커진다
struct BizAskGrow: ViewModifier {
    let on: Bool, mine: Bool
    @State private var shown: Bool
    @Environment(\.accessibilityReduceMotion) private var still
    init(on: Bool, mine: Bool) { self.on = on; self.mine = mine; _shown = State(initialValue: !on) }
    func body(content: Content) -> some View {
        content
            .scaleEffect(shown || still ? 1 : 0.62, anchor: mine ? .bottomTrailing : .bottomLeading)
            .offset(y: shown || still ? 0 : 10)
            .opacity(shown || still ? 1 : 0)
            .onAppear { if !shown { withAnimation(.timingCurve(0.2, 0.9, 0.3, 1, duration: 0.42)) { shown = true } } }
    }
}

/// 상대 '입력 중' 점 3개
struct BizAskTyping: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: still)) { clock in
            HStack(spacing: 5) {
                ForEach(0..<3, id: \.self) { i in
                    let k = up(clock.date.timeIntervalSinceReferenceDate - Double(i) * 0.16)
                    Circle().fill(Color(ft: 0xA4ABBA)).frame(width: 7, height: 7).opacity(0.35 + 0.65 * k).offset(y: -3 * k)
                }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background { Capsule().fill(.white).shadow(color: Color(ft: 0x0F172A, 0.05), radius: 1, y: 1) }
        .accessibilityElement()
        .accessibilityLabel(BizAskCopy.typingAria.now)
    }
    /// 1.1초에 한 번 — 30% 까지 올라갔다 60% 에 내려온다
    private func up(_ t: Double) -> Double {
        let p = t.truncatingRemainder(dividingBy: 1.1) / 1.1
        let x = p < 0.3 ? p / 0.3 : p < 0.6 ? (0.6 - p) / 0.3 : 0
        return x * x * (3 - 2 * x)
    }
}

/// 접수증
struct BizAskReceipt: View {
    let ask: BizAsk
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    private var rows: [(BizAsk.Step, String)] {
        let a = ask.answers
        var out: [(BizAsk.Step, String)] = [(.type, a.type?.label.now ?? "-")]
        if a.type?.picksPros == true, !a.pros.isEmpty || ask.answered(.pros) { out.append((.pros, a.pros.isEmpty ? BizAskCopy.prosUnsure.now : a.pros.map(\.name).joined(separator: ", "))) }
        out.append((.company, a.companySkipped || a.company.isEmpty ? BizAskCopy.personal.now : a.company))
        out.append((.name, a.name))
        out.append((.phone, a.phone))
        out.append((.file, ask.messages.last { $0.step == .file }?.fileName ?? BizAskCopy.none.now))
        return out
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 28, height: 28).background(Color.ftBlue, in: Circle())
                    .scaleEffect(shown || still ? 1 : 0.4).opacity(shown || still ? 1 : 0)
                    .animation(.spring(response: 0.36, dampingFraction: 0.6).delay(0.18), value: shown)
                Text(BizAskCopy.receipt.now).ft(16, .bold, .ftInk)
            }
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows, id: \.0) { step, value in
                    HStack(alignment: .top, spacing: 12) {
                        Text(ask.field(step).now).ft(14, .regular, .ftHint, lh: 1.45).frame(width: 72, alignment: .leading)
                        Text(value).ft(14, .medium, .ftInk, lh: 1.45).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: 320, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1) }
        .shadow(color: Color(ft: 0x0F172A, 0.06), radius: 12, y: 6)
        .scaleEffect(shown || still ? 1 : 0.98).offset(y: shown || still ? 0 : 14).opacity(shown || still ? 1 : 0)
        .animation(.mySoft(0.5), value: shown)
        .onAppear { shown = true }
    }
}

extension BizAsk {
    func answerText(_ step: Step) -> String {
        switch step {
        case .type: answers.type?.label.now ?? ""
        case .pros: answers.pros.isEmpty ? BizAskCopy.prosUnsure.now : BizAskCopy.prosAnswer.now.replacingOccurrences(of: "{names}", with: answers.pros.map(\.name).joined(separator: ", "))
        case .company: answers.companySkipped ? BizAskCopy.skipCompany.now : answers.company
        case .name: answers.name
        case .phone: answers.phone
        case .message: answers.message
        case .file: BizAskCopy.noFile.now
        }
    }
    func field(_ step: Step) -> BizText {
        switch step {
        case .type: BizAskCopy.fType
        case .pros: BizAskCopy.fPros
        case .company: answers.type == .hall ? BizAskCopy.fHall : BizAskCopy.fCompany
        case .name: BizAskCopy.fName
        case .phone: BizAskCopy.fPhone
        case .message: BizAskCopy.fMessage
        case .file: BizAskCopy.fFile
        }
    }
    var placeholder: BizText {
        switch step {
        case .type: editing == .type ? BizAskCopy.phTypeEdit : busy ? BizAskCopy.phWait : BizAskCopy.phType
        case .pros: editing == nil && busy ? BizAskCopy.phWait : BizAskCopy.phPros
        case .company: answers.type == .hall ? BizAskCopy.phHall : BizAskCopy.phCompany
        case .name: BizAskCopy.phName
        case .phone: BizText("010-1234-5678")
        case .message: BizAskCopy.phMessage
        case .file: busy ? BizAskCopy.phWait : BizAskCopy.phFile
        case nil: phase == .sending ? BizAskCopy.phSending : phase == .done ? BizAskCopy.phWait : BizAskCopy.phFailed
        }
    }
}

@MainActor
enum BizAskClock {
    /// 상대 말
    static func words(_ say: BizAsk.Say, _ m: BizAsk.Message) -> BizText {
        switch say {
        case .greet: BizAskSayCopy.greet
        case .type: BizAskSayCopy.type
        case .pros: BizAskSayCopy.pros
        case .company: m.kind == .hall ? BizAskSayCopy.companyHall : m.kind?.needsCompany == true ? BizAskSayCopy.companyMust : BizAskSayCopy.company
        case .name: BizAskSayCopy.name
        case .phone: BizAskSayCopy.phone
        case .message:
            switch m.kind {
            case .hall: BizAskSayCopy.messageHall
            case .enterprise, .festival: BizAskSayCopy.messageEvent
            case .wedding: BizAskSayCopy.messageWedding
            default: BizAskSayCopy.message
            }
        case .file: BizAskSayCopy.file
        case .fileTooBig: BizAskSayCopy.fileTooBig
        case .failed: m.offline == true ? BizAskSayCopy.failedNet : BizAskSayCopy.failed
        case .unsure: BizAskSayCopy.unsure
        case .done: BizAskSayCopy.done
        }
    }
    private static let seoul = TimeZone(identifier: "Asia/Seoul") ?? .current
    private static var locale: Locale { Locale(identifier: ["ko": "ko_KR", "en": "en_US", "ja": "ja_JP", "zh": "zh_CN"][BizLanguage.shared.now.rawValue] ?? "ko_KR") }
    static func time(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, timeZone: seoul)) }
    static func day(_ date: Date) -> String { date.formatted(Date.FormatStyle(date: .long, time: .omitted, locale: locale, timeZone: seoul)) }
}
