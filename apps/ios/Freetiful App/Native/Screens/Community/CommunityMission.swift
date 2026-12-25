import Observation
import SwiftUI

/// 첫 웨딩숲 글(신규가입 미션 글쓰기 칸이 아직 빈 사람) — 입력칸을 처음 누르면 규칙 시트, 쓰는 동안 글자 수 줄
@MainActor
@Observable
final class CommunityFirstPost {
    private(set) var active = false
    private(set) var reward = 5000
    private(set) var minChars = 30
    var rulesOpen = false

    func load() async {
        guard let me = FTSession.shared.user, me.role != "admin" else { active = false; return }
        guard let j = try? await FTAPI.get("/mission/welcome") else { return }
        let st = FTMissionStatus(j)
        reward = st.reward; minChars = st.minChars
        withAnimation(.ftSnappy) { active = st.eligible && !st.post.done && !st.claimed }
    }
    /// 입력칸에 들어왔다 — 계정 · 기기마다 하루 한 번 규칙을 보여 준다. 띄웠으면 true
    func entered() -> Bool {
        guard active, !rulesOpen, let me = FTSession.shared.user else { return false }
        let key = FTMission.key("rules", me.id)
        guard FTStore.string(key) != FTMission.today else { return false }
        FTStore.set(key, FTMission.today)
        rulesOpen = true
        return true
    }

    struct Check { let length: Int; let ok: Bool; let spam: Bool }

    /// 웹 missionPostCheck · 서버 isWelcomeMissionPost 와 같은 계산 — 문장부호 · 낱자 · 이모지는 세지 않고, 같은 글자 반복은 둘까지만
    nonisolated static func check(_ content: String, _ minChars: Int) -> Check {
        var out: [Unicode.Scalar] = []
        for s in content.replacing(#/https?:\/\/\S+/#, with: "").unicodeScalars {
            if (0x3131...0x314E).contains(s.value) || (0x314F...0x3163).contains(s.value) { continue }
            switch s.properties.generalCategory {
            case .connectorPunctuation, .dashPunctuation, .openPunctuation, .closePunctuation, .initialPunctuation, .finalPunctuation, .otherPunctuation,
                 .mathSymbol, .currencySymbol, .modifierSymbol, .otherSymbol, .nonspacingMark, .spacingMark, .enclosingMark,
                 .control, .format, .surrogate, .privateUse, .unassigned: continue
            default: out.append(s)
            }
        }
        var text: [Unicode.Scalar] = []
        for s in out {
            if s.properties.isWhitespace {
                if text.last != " " { text.append(" ") }
            } else if text.count >= 2, text[text.count - 1] == s, text[text.count - 2] == s { continue }
            else { text.append(s) }
        }
        if text.first == " " { text.removeFirst() }
        if text.last == " " { text.removeLast() }
        guard text.count >= minChars else { return Check(length: text.count, ok: false, spam: false) }
        let head = Array(text.filter { $0 != " " }.prefix(100))
        let pairs = Set(zip(head, head.dropFirst()).map { "\($0)\($1)" }).count, kinds = Set(head).count
        let ok = kinds >= 12 && Double(kinds) / Double(head.count) >= 0.3 && Double(pairs) / Double(max(1, head.count - 1)) >= 0.5
        return Check(length: text.count, ok: ok, spam: !ok)
    }
}

/// 글자 수 줄 — 얇은 선이 빨강 → 주황(절반) → 초록(완료)으로 차오르고, 다 차면 빛이 한 번 지나간다
struct CommunityMissionMeter: View {
    let mission: CommunityFirstPost
    let content: String
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        if mission.active {
            let c = CommunityFirstPost.check(content, mission.minChars)
            let p = c.spam ? 1 : min(1, Double(c.length) / Double(mission.minChars))
            let tone: Color = c.spam ? .ftRed : c.ok ? .ftGreen : p >= 0.5 ? Color(ft: 0xF57800) : .ftRed
            let left = max(1, mission.minChars - c.length)
            VStack(alignment: .leading, spacing: 8) {
                Color.ftFill
                    .overlay(alignment: .leading) { tone.scaleEffect(x: p, anchor: .leading) }
                    .overlay {
                        GeometryReader { box in
                            LinearGradient(colors: [.white.opacity(0), .white.opacity(0.9), .white.opacity(0)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: box.size.width * 0.4)
                                .keyframeAnimator(initialValue: -0.5, trigger: c.ok) { view, x in view.offset(x: box.size.width * x) } keyframes: { _ in
                                    CubicKeyframe(-0.5, duration: 0.01)
                                    CubicKeyframe(c.ok && !still ? 1.2 : -0.5, duration: 0.8)
                                }
                        }
                    }
                    .frame(height: 2)
                    .clipShape(Capsule())
                    .keyframeAnimator(initialValue: 1.0, trigger: c.ok) { view, y in view.scaleEffect(y: y) } keyframes: { _ in
                        CubicKeyframe(c.ok && !still ? 2.2 : 1, duration: 0.22)
                        CubicKeyframe(1, duration: 0.28)
                    }
                Group {
                    if c.spam { Text("같은 글자 반복은 인정되지 않아요") }
                    else if c.ok {
                        HStack(spacing: 3) {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).transition(.scale(scale: 0.1))
                            Text("미션 완료")
                        }
                    } else {
                        (Text("미션까지 ") + Text("\(left)").font(.ft(13, .bold)) + Text("자")).monospacedDigit().contentTransition(.numericText(value: Double(left)))
                    }
                }
                .ft(13, .semibold, tone)
                .frame(height: 18)
                .transition(.opacity.combined(with: .offset(y: 6)))
                .id(c.spam ? 0 : c.ok ? 1 : 2)
            }
            .animation(still ? nil : .spring(response: 0.4, dampingFraction: 0.9), value: c.length)
            .onChange(of: c.ok) { _, ok in if ok { FTHaptic.success() } }
            .accessibilityElement(children: .combine)
        }
    }
}

/// 첫 글 리워드 규칙
struct CommunityMissionRules: View {
    let mission: CommunityFirstPost
    @Environment(\.ftDismissSheet) private var dismiss

    var body: some View {
        let reward = "\(mission.reward.comma)원"
        let rules = [
            "띄어쓰기 포함 \(mission.minChars)자 이상 써 주세요. 문장부호 · 이모지 · ㅋㅋ 같은 글자는 세지 않아요.",
            "같은 글자를 되풀이하거나 뜻 없는 글은 인정되지 않아요.",
            "공개된 글만 인정돼요. 숨겨지거나 블라인드된 글은 빠져요.",
            "미션으로 인정된 글은 삭제할 수 없어요.",
            "출석 2번 · 웨딩숲 글 1번 · 견적 1번을 마치면 계좌로 \(reward)을 보내 드려요.",
        ]
        FTSheet("첫 글 쓰고\n\(reward) 받아요", desc: "이렇게 쓰면 미션으로 인정돼요.") {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(rules.enumerated()), id: \.offset) { i, rule in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").ft(12, .bold, .ftBlue).frame(width: 22, height: 22).background(Color.ftBlueSoft, in: Circle()).padding(.top, 1)
                        Text(rule).ft(15, .regular, .ftInk2, lh: 1.55)
                    }
                    .ftRise(0.08 + Double(i) * 0.045, distance: 10)
                }
            }
        } footer: {
            FTButton("확인했어요") { dismiss() }
        }
    }
}
