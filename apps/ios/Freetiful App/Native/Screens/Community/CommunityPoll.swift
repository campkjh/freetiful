import SwiftUI

/// 투표 — 고르면 막대가 줄마다 조금씩 늦게 차오르고 숫자가 세어 올라간다. 다른 항목을 누르면 표를 옮긴다(피드 · 상세 공용)
struct CommunityPollView: View {
    let post: CommunityPost
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var filled: Bool
    @State private var popped: String?
    /// 처음 보일 때 한 번만 0부터 차오른다(스크롤로 다시 그려질 때마다 되풀이하지 않게)
    private static var seen: Set<String> = []

    init(post: CommunityPost) {
        self.post = post
        _filled = State(initialValue: Self.seen.contains(post.id))
    }

    var body: some View {
        if let poll = post.poll {
            let voted = poll.mine != nil
            let top = poll.options.map(\.votes).max() ?? 0
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(poll.options.enumerated()), id: \.element.id) { i, option in
                    row(option, i, percent: poll.percent(option.votes), voted: voted, mine: poll.mine == option.id, lead: voted && top > 0 && option.votes == top)
                }
                HStack(spacing: 4) {
                    Text("\(poll.total.comma)명 참여").contentTransition(.numericText(value: Double(poll.total)))
                    if voted { Text("· 다른 항목을 누르면 바꿀 수 있어요").transition(.opacity) }
                }
                .ft(13, .regular, .ftHint)
                .padding(.horizontal, 2)
                .animation(still ? nil : .easeOut(duration: 0.45), value: poll.total)
            }
            .frame(maxWidth: 528)
            .onAppear {
                guard !filled else { return }
                Self.seen.insert(post.id)
                filled = true
            }
        }
    }

    private func row(_ option: CommunityPoll.Option, _ index: Int, percent: Int, voted: Bool, mine: Bool, lead: Bool) -> some View {
        let shown = voted && filled ? percent : 0
        let ease: Animation? = still ? nil : .ftOut(0.85).delay(voted ? Double(index) * 0.07 : 0)
        return Button {
            guard !mine else { return }
            CommunityStore.shared.vote(post, option.id)
            if FTSession.shared.isLoggedIn { popped = option.id }
        } label: {
            HStack(spacing: 12) {
                HStack(spacing: mine ? 7 : 0) {
                    CommunityCheckShape().trim(from: 0, to: mine ? 1 : 0)
                        .stroke(Color.ftBlue, style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .frame(width: mine ? 18 : 0, height: 18).clipped()
                    Text(option.text).ft(15.5, lead || mine ? .bold : .semibold, lead || mine ? .ftInk : .ftInk2).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("\(shown)%").ft(15, lead ? .bold : .semibold, lead ? .ftBlue : .ftHint)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(shown)))
                    .opacity(voted ? 1 : 0)
                    .offset(x: voted ? 0 : 8)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                GeometryReader { box in
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .fill(mine ? Color(ft: 0xD6E7FF) : lead ? Color(ft: 0xE1EDFF) : Color(ft: 0xEDEFF2))
                        .frame(width: box.size.width * CGFloat(shown) / 100)
                }
                .background(voted ? Color.ftFillSoft : .white)
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(mine ? Color.ftBlue : voted ? .clear : .ftLine, lineWidth: mine ? 1.5 : 1)
            }
            .contentShape(Rectangle())
            .animation(ease, value: shown)
            .animation(still ? nil : .ftOut(0.35), value: mine)
        }
        .buttonStyle(FTPress(scale: 0.985))
        .keyframeAnimator(initialValue: 1.0, trigger: popped == option.id ? option.votes : 0) { view, scale in
            view.scaleEffect(still || popped != option.id ? 1 : scale)
        } keyframes: { _ in
            CubicKeyframe(0.965, duration: 0.06)
            CubicKeyframe(1.015, duration: 0.2)
            CubicKeyframe(1, duration: 0.28)
        }
        .accessibilityLabel(voted ? "\(option.text) \(percent)퍼센트" : option.text)
        .accessibilityAddTraits(mine ? .isSelected : [])
    }
}

/// 선으로 그어지는 체크(24 칸 기준 5,12.5 → 9.3,16.8 → 19,7.2)
struct CommunityCheckShape: Shape {
    func path(in r: CGRect) -> Path {
        let k = r.height / 24
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5 * k, y: r.minY + 12.5 * k))
        p.addLine(to: CGPoint(x: r.minX + 9.3 * k, y: r.minY + 16.8 * k))
        p.addLine(to: CGPoint(x: r.minX + 19 * k, y: r.minY + 7.2 * k))
        return p
    }
}

// MARK: - OX 퀴즈

/// 문제마다 O / X — 고르면 정답 · 오답과 응답 비율이 바로 보인다. 한 번 고른 답은 못 바꾼다(서버도 같은 규칙)
struct CommunityQuizView: View {
    let post: CommunityPost
    var big = false
    @State private var busy: String?

    var body: some View {
        if let quiz = post.quiz {
            VStack(alignment: .leading, spacing: big ? 14 : 12) {
                ForEach(quiz.questions) { q in question(q) }
                Text(quiz.solved > 0 ? "\(quiz.questions.count)문제 중 \(quiz.solved)문제 풀이 · \(quiz.correct)개 정답" : "\(quiz.questions.count)문제 · \(quiz.people)명 참여")
                    .ft(12.5, .bold, .ftHint)
            }
        }
    }

    private func question(_ q: CommunityQuiz.Question) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(q.text).ft(big ? 15 : 14.5, .semibold, .ftInk2, lh: 1.45)
            HStack(spacing: 6) {
                choice(q, true)
                choice(q, false)
                Group {
                    if let mine = q.mine {
                        let right = mine == q.correct
                        HStack(spacing: 6) {
                            HStack(spacing: 3) {
                                Image(right ? "icon-emoji-quiz-correct" : "icon-emoji-quiz-wrong").resizable().scaledToFit().frame(width: 17, height: 17)
                                Text(right ? "정답!" : "오답").ft(12.5, .bold, right ? .ftBlueDeep : Color(ft: 0xE42939))
                            }
                            Text("O \(q.percent(true))% · X \(q.percent(false))%").ft(12.5, .semibold, .ftHint)
                        }
                        .transition(.opacity.combined(with: .offset(x: -6)))
                    } else {
                        Text("O 또는 X를 골라보세요").ft(12.5, .semibold, .ftHint).transition(.opacity)
                    }
                }
                .padding(.leading, 2)
            }
        }
    }

    private func choice(_ q: CommunityQuiz.Question, _ value: Bool) -> some View {
        let side: CGFloat = big ? 48 : 44, solved = q.mine != nil, answer = solved && q.correct == value
        let color = value ? Color.ftBlueDeep : Color(ft: 0xE42939)
        let shape = RoundedRectangle(cornerRadius: big ? 14 : 13, style: .continuous)
        return Button {
            guard !solved, busy == nil else { return }
            busy = q.id
            Task { await CommunityStore.shared.answer(post, q.id, value); busy = nil }
        } label: {
            CommunityOXMark(o: value, color: color)
                .frame(width: 20, height: 20)
                .frame(width: side, height: side)
                .ftButtonGlass(value ? Color.ftBlue.opacity(0.16) : Color.ftRed.opacity(0.16), in: shape)
                .overlay { if answer { shape.strokeBorder(value ? Color.ftBlue : .ftRed, lineWidth: 2) } }
        }
        .buttonStyle(FTPress(scale: 0.9))
        .disabled(solved || busy == q.id)
        .opacity(solved && !answer ? (q.mine == value ? 0.55 : 0.32) : 1)
        .accessibilityLabel(value ? "O" : "X")
        .accessibilityValue(answer ? "정답" : q.mine == value ? "내가 고른 답" : "")
    }
}

/// O / X 는 글자가 아니라 도형 — 글꼴에 따라 모양이 달라지지 않게
struct CommunityOXMark: View {
    let o: Bool
    let color: Color
    var body: some View {
        GeometryReader { box in
            let k = box.size.width / 24
            if o {
                Circle().stroke(color, lineWidth: 3.2 * k).frame(width: 15.2 * k, height: 15.2 * k).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Path { p in
                    p.move(to: CGPoint(x: 6.2 * k, y: 6.2 * k)); p.addLine(to: CGPoint(x: 17.8 * k, y: 17.8 * k))
                    p.move(to: CGPoint(x: 17.8 * k, y: 6.2 * k)); p.addLine(to: CGPoint(x: 6.2 * k, y: 17.8 * k))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 3.2 * k, lineCap: .round))
            }
        }
    }
}
