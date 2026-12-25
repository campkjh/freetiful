import SwiftUI

/// 신규가입 5,000원 미션 상태(GET /mission/welcome) — 웹 lib/api/mission.api.ts 와 같은 값
struct FTMissionStatus {
    struct Step: Equatable {
        var count: Int
        var required: Int
        var done: Bool { count >= required }
    }
    enum ClaimState: String { case none, pending, paid, rejected }
    let eligible: Bool
    let reward: Int
    let today: String
    let role: String
    let attendance: Step
    let checkedToday: Bool
    let post: Step
    let quote: Step
    let minChars: Int
    let completed: Bool
    let claim: ClaimState
    let secretEntry: String?
    let raw: J

    init(_ j: J) {
        raw = j
        eligible = j.eligible.bool
        reward = j.reward.i ?? 5000
        today = j.today.text ?? FTMission.today
        role = j.role.text ?? "general"
        attendance = Step(count: j.attendance["count"].int, required: j.attendance.required.i ?? 2)
        checkedToday = j.attendance.checkedToday.bool
        post = Step(count: j.post["count"].int, required: j.post.required.i ?? 1)
        quote = Step(count: j.quote["count"].int, required: j.quote.required.i ?? 1)
        minChars = j.post.minChars.i ?? 30
        completed = j.completed.bool
        claim = j.claim.isObject ? ClaimState(rawValue: j.claim.status.str) ?? .pending : .none
        secretEntry = j.secret.entry.isObject ? j.secret.entry.status.text : nil
    }
    /// 이미 상금을 신청했나(반려는 다시 할 수 있다)
    var claimed: Bool { claim == .pending || claim == .paid }
    /// 채운 칸 수(출석 1·2일차 · 글쓰기 · 견적)
    var steps: Int { min(attendance.count, attendance.required) + (post.done ? 1 : 0) + (quote.done ? 1 : 0) }
    /// 시크릿 미션이 열렸고 아직 응모 전인가
    var secretReady: Bool { eligible && completed && (secretEntry == nil || secretEntry == "rejected") }
}

/// 미션 — 홈 첫 방문 출석 · 첫 글 · 첫 견적 때 뜨는 창과 시크릿 미션
@MainActor
enum FTMission {
    enum Kind: String { case post, quote }

    /// KST 'YYYY-MM-DD'
    nonisolated static var today: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = TimeZone(identifier: "Asia/Seoul"); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
    static func key(_ name: String, _ rest: String) -> String { "mission.\(name).v3.\(rest)" }

    // MARK: 홈 출석

    struct Checkin { let guest: Bool; let preview: Bool; let status: FTMissionStatus? }

    /// 오늘 띄울 출석 창이 있나 — 회원은 하루 첫 방문에 실제로 출석하고, 비로그인 · 관리자는 하루 한 번 안내만
    static func homeCheckin() async -> Checkin? {
        let me = FTSession.shared.user
        let today = today
        if let me, me.role != "admin" {
            let k = key("checkin", me.id)
            let saved = FTStore.string(k)
            guard saved != today, saved != "no" else { return nil }
            guard let j = try? await FTAPI.post("/mission/welcome/checkin") else { return nil }
            let st = FTMissionStatus(j)
            FTStore.set(k, st.eligible ? st.today : "no")
            guard j.justCheckedIn.bool, st.eligible, !st.claimed, st.attendance.count <= st.attendance.required else { return nil }
            return Checkin(guest: false, preview: false, status: st)
        }
        guard FTStore.string(key("ov", me?.id ?? "guest")) != today else { return nil }
        return Checkin(guest: me == nil, preview: me != nil, status: nil)
    }

    static func show(_ c: Checkin) {
        let st = c.status
        FTOverlay.present { close in
            FTCheckinOverlay(from: max(0, (st?.attendance.count ?? 1) - 1), to: st?.attendance.count ?? 1, unit: "일째",
                             sub: c.guest ? "가입하면 5,000원 미션 시작" : "5,000원 미션 출석 완료",
                             steps: steps(st, focus: nil), go: c.guest ? "가입하고 시작하기" : "진행상황") { goOn in
                if c.status == nil { FTStore.set(key("ov", FTSession.shared.user?.id ?? "guest"), today) }
                close {
                    if goOn { FTNav.shared.push("/my/mission") } else if let st { revealSecretOnce(st, after: 0.25) }
                }
            }
        }
    }

    static func steps(_ st: FTMissionStatus?, focus: Kind?) -> [FTCheckinOverlay.Step] {
        let count = st?.attendance.count ?? 1, need = st?.attendance.required ?? 2
        let days = (0..<need).map { i in
            FTCheckinOverlay.Step(id: "d\(i)", title: "\(i + 1)일차", icon: "ms-IcCheck", isDay: true, now: focus == nil && i == count - 1, done: focus == nil ? i < count - 1 : i < count)
        }
        return days + [
            FTCheckinOverlay.Step(id: "post", title: "글쓰기", icon: "ms-IcPencil", isDay: false, now: focus == .post, done: focus != .post && (st?.post.done ?? false)),
            FTCheckinOverlay.Step(id: "quote", title: "견적", icon: "ms-IcDoc", isDay: false, now: focus == .quote, done: focus != .quote && (st?.quote.done ?? false)),
        ]
    }

    // MARK: 첫 글 · 첫 견적

    /// FTAPI 가 성공한 요청마다 부른다 — 미션 칸이 될 일이면 '첫 번째'인지 보고 창을 띄운다
    nonisolated static func sent(_ method: String, _ path: String) {
        guard method == "POST" else { return }
        let kind: Kind
        switch path.split(separator: "?").first.map(String.init) ?? path {
        case "/match/request", "/match/quick-request", "/quotation": kind = .quote
        case "/community/posts": kind = .post
        default: return
        }
        Task { @MainActor in
            // 문의하면서 간이 가입한 사람은 응답 뒤에 로그인된다
            for _ in 0..<3 where !FTSession.shared.isLoggedIn { try? await Task.sleep(for: .milliseconds(700)) }
            await celebrate(kind)
        }
    }
    private static var checking = Set<String>()

    private static func celebrate(_ kind: Kind) async {
        guard let me = FTSession.shared.user, checking.insert(kind.rawValue).inserted else { return }
        defer { checking.remove(kind.rawValue) }
        let k = key("task", "\(me.id):\(kind.rawValue)")
        if me.role == "admin" {
            // 관리자는 하루 한 번 미리보기
            guard FTStore.string(k) != today else { return }
            FTStore.set(k, today)
            let sample: [String: Any] = ["eligible": true, "role": "general", "attendance": ["count": 1, "required": 2],
                                         "post": ["count": kind == .post ? 1 : 0, "required": 1], "quote": ["count": kind == .quote ? 1 : 0, "required": 1]]
            await present(kind, FTMissionStatus(J(sample)))
            return
        }
        guard FTStore.string(k) == nil, let j = try? await FTAPI.get("/mission/welcome", fresh: true) else { return }
        let st = FTMissionStatus(j)
        let step = kind == .post ? st.post : st.quote
        guard st.eligible, step.count == step.required, !st.claimed else { return }
        FTStore.set(k, "1")
        await present(kind, st)
    }

    private static func present(_ kind: Kind, _ st: FTMissionStatus) async {
        // 보낸 화면이 닫히거나 시트가 내려가는 중이면 잠깐 기다렸다가
        for _ in 0..<12 {
            let what = kind == .post ? "웨딩숲 글쓰기" : st.role == "pro" ? "견적서 보내기" : "견적 요청"
            let reward = "\(st.reward.comma)원"
            let ok = FTOverlay.present { close in
                FTCheckinOverlay(from: max(0, st.steps - 1), to: st.steps, unit: "/\(st.attendance.required + 2)",
                                 sub: st.completed ? "미션 완료! \(reward) 받을 수 있어요" : "\(what) 미션 완료",
                                 steps: steps(st, focus: kind), go: st.completed ? "\(reward) 받기" : "진행상황") { goOn in
                    close { if goOn { FTNav.shared.push("/my/mission") } else { revealSecretOnce(st, after: 0.25) } }
                }
            }
            if ok { return }
            try? await Task.sleep(for: .milliseconds(400))
        }
    }

    // MARK: 시크릿 미션

    /// 기기에서 하루 한 번
    static func revealSecretOnce(_ st: FTMissionStatus, after delay: Double = 0) {
        guard st.secretReady else { return }
        let k = key("secret", "\(FTSession.shared.user?.id ?? "guest"):\(st.today)")
        guard !FTStore.bool(k) else { return }
        FTStore.set(k, true)
        Task {
            try? await Task.sleep(for: .seconds(delay))
            revealSecret()
        }
    }
    static func revealSecret() {
        FTOverlay.present { close in
            FTSecretReveal { go in close { if go { FTNav.shared.push("/my/mission/secret") } } }
        }
    }
}

// MARK: - 출석 창 — 웹 CheckinOverlay(home 판). 뒤 화면이 아래로 갈수록 옅은 회색에 씻기고, 숫자 · 칸 · 단추가 아래에 붙는다

struct FTCheckinOverlay: View {
    struct Step: Identifiable { let id: String; let title: String; let icon: String; let isDay: Bool; let now: Bool; let done: Bool }
    let from: Int
    let to: Int
    let unit: String
    let sub: String
    let steps: [Step]
    /// 파란 단추 글(없으면 [확인했어요] 하나 — 미션 화면 판: 바탕을 통째로 덮고 숫자가 가운데)
    var go: String?
    /// true = 진행상황 · false = 확인
    let onDone: (Bool) -> Void

    @State private var shown = false
    @State private var rolled = false
    @State private var out = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        ZStack(alignment: .bottom) {
            LinearGradient(stops: go == nil ? [.init(color: wash(1), location: 0), .init(color: wash(1), location: 1)] :
                                  [.init(color: wash(0), location: 0), .init(color: wash(0.14), location: 0.22), .init(color: wash(0.38), location: 0.38), .init(color: wash(0.72), location: 0.5),
                                   .init(color: wash(0.94), location: 0.58), .init(color: wash(1), location: 0.63), .init(color: wash(1), location: 1)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .opacity(shown && !out ? 1 : 0)
                .animation(.easeOut(duration: 0.22), value: shown)
                .animation(.easeOut(duration: 0.22), value: out)
                .contentShape(Rectangle())
                .onTapGesture { }
            VStack(spacing: 0) {
                VStack(spacing: 30) {
                    count
                    HStack(spacing: 26) { ForEach(Array(steps.enumerated()), id: \.element.id) { i, step in FTCheckinStep(step: step, rolled: rolled, delay: delay(i)) } }
                        .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 70)
                        .animation(still ? nil : .ftOut(0.48).delay(0.08), value: shown)
                }
                .offset(y: rolled || still ? 0 : 28)
                .animation(still ? nil : .ftOut(0.55), value: rolled)
                .frame(maxHeight: go == nil ? .infinity : nil)
                HStack(spacing: FT.buttonGap) {
                    FTButton(go == nil ? "확인했어요" : "확인", .secondary) { finish(false) }
                        .opacity(rolled ? 1 : 0).offset(y: rolled ? 0 : 26).animation(.ftOut(0.45).delay(0.35), value: rolled)
                    if let go {
                        FTButton(go) { finish(true) }
                            .opacity(rolled ? 1 : 0).offset(y: rolled ? 0 : 26).animation(.ftOut(0.45).delay(0.42), value: rolled)
                    }
                }
                .padding(.top, go == nil ? 24 : 47)
                .allowsHitTesting(rolled)
            }
            .frame(maxWidth: 440)
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            .opacity(out ? 0 : 1)
            .animation(.easeOut(duration: 0.2), value: out)
        }
        .accessibilityAddTraits(.isModal)
        .task {
            shown = true
            try? await Task.sleep(for: .milliseconds(still ? 100 : 800))
            rolled = true
            try? await Task.sleep(for: .milliseconds(420))
            FTHaptic.success()
        }
    }

    private func wash(_ a: Double) -> Color { Color(ft: 0xF2F4F6, a) }
    /// 점 → 동그라미 차례(지금 칸 다음부터 40ms 씩)
    private func delay(_ i: Int) -> Double { 0.06 + 0.04 * Double(steps[..<i].filter { !$0.now && !$0.done }.count) }

    private var count: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                ZStack {
                    Text("\(from)").foregroundStyle(Color(ft: 0xA7B0BA))
                        .scaleEffect(rolled ? 0.3 : 1, anchor: UnitPoint(x: 0.5, y: 0.8)).opacity(rolled ? 0 : 1)
                        .animation(.easeIn(duration: 0.3), value: rolled)
                    Text("\(to)").foregroundStyle(Color.ftBlue)
                        .scaleEffect(rolled ? 1 : 0.2, anchor: UnitPoint(x: 0.5, y: 0.8)).opacity(rolled ? 1 : 0)
                        .animation(.spring(response: 0.42, dampingFraction: 0.58).delay(0.12), value: rolled)
                }
                .font(.ft(62, .bold)).monospacedDigit().tracking(-1)
                Text(unit).font(.ft(36, .bold)).tracking(-1).foregroundStyle(rolled ? Color(ft: 0x90C2FF) : Color(ft: 0xA7B0BA))
                    .animation(.easeOut(duration: 0.3).delay(0.15), value: rolled)
            }
            .frame(height: 72)
            Text(sub).ft(17, .semibold, Color(ft: 0xA7ADB5), ls: -0.3)
        }
        .opacity(shown ? 1 : 0).offset(y: shown ? 0 : 22)
        .animation(still ? nil : .ftOut(0.38).delay(0.05), value: shown)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(to)\(unit), \(sub)")
    }

    private func finish(_ goOn: Bool) {
        guard rolled, !out else { return }
        out = true
        Task {
            try? await Task.sleep(for: .milliseconds(220))
            onDone(goOn)
        }
    }
}

/// 칸 하나 — 지금 칸은 링이 돌고 파랗게 차오르며 체크, 남은 칸은 점이 동그라미로 커진다
private struct FTCheckinStep: View {
    let step: FTCheckinOverlay.Step
    let rolled: Bool
    let delay: Double
    @State private var ring: CGFloat = 0
    @State private var ringGone = false
    @State private var filled = false
    @State private var glow = false

    var body: some View {
        VStack(spacing: 13) {
            ZStack {
                if step.now {
                    Circle().fill(rolled ? Color(ft: 0xD6E8FF) : Color(ft: 0xE2E8EF)).frame(width: 36, height: 36)
                    Circle().trim(from: 0, to: ring).stroke(Color.ftBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                        .frame(width: 39, height: 39).opacity(ringGone ? 0 : 1)
                    Circle().fill(Color.ftBlue).frame(width: 36, height: 36)
                        .scaleEffect(filled ? 1 : 0.6).opacity(filled ? 1 : 0)
                        .background(Circle().fill(Color.ftBlue.opacity(0.4)).frame(width: glow ? 58 : 36, height: glow ? 58 : 36).blur(radius: 6).opacity(glow ? 1 : 0))
                        .overlay(Circle().stroke(Color.ftBlue.opacity(0.5), lineWidth: 3).frame(width: 39, height: 39).opacity(filled ? 1 : 0))
                    FTIcon(step.icon, 20, filled ? .white : Color(ft: 0xB3BECB))
                } else if step.done {
                    Circle().fill(Color.ftBlue).frame(width: 36, height: 36).overlay(Circle().stroke(Color.ftBlue.opacity(0.5), lineWidth: 3).frame(width: 39, height: 39))
                    FTIcon(step.icon, 20, .white)
                } else {
                    Circle().fill(rolled ? Color(ft: 0xE2E9F3) : Color(ft: 0xE1E6EC)).frame(width: rolled ? 36 : 8, height: rolled ? 36 : 8)
                        .animation(.spring(response: 0.32, dampingFraction: 0.66).delay(delay), value: rolled)
                    if !step.isDay {
                        FTIcon(step.icon, 20, Color(ft: 0xB3BECB)).opacity(rolled ? 1 : 0).animation(.easeOut(duration: 0.2).delay(delay + 0.18), value: rolled)
                    }
                }
            }
            .frame(width: 36, height: 36)
            Text(step.title).ft(14, step.now ? .bold : .medium, step.now ? .ftBlueDeep : Color(ft: 0xADB3BB), ls: -0.2).fixedSize()
        }
        .frame(width: 36)
        .onChange(of: rolled) { _, on in
            guard on, step.now else { return }
            withAnimation(.easeInOut(duration: 0.42)) { ring = 1 }
            withAnimation(.easeOut(duration: 0.12).delay(0.4)) { ringGone = true }
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.38)) { filled = true }
            withAnimation(.easeOut(duration: 0.26).delay(0.4)) { glow = true }
            withAnimation(.easeIn(duration: 0.4).delay(0.72)) { glow = false }
        }
        .accessibilityElement()
        .accessibilityLabel("\(step.title) \(step.now || step.done ? "완료" : "아직")")
    }
}

// MARK: - 시크릿 미션 열림 창 — 웹 SecretMissionReveal(사장 녹화에서 잰 값)

struct FTSecretReveal: View {
    let onDone: (_ go: Bool) -> Void
    @State private var veil = false
    @State private var title = false
    @State private var card = false
    @State private var later = false
    @State private var out = false
    @Environment(\.accessibilityReduceMotion) private var still
    private let rise = Animation.timingCurve(0.176, 0.907, 0.277, 1, duration: 0.712)

    var body: some View {
        GeometryReader { box in
            VStack(spacing: 0) {
                (Text("5,000원 미션 완료!\n").foregroundStyle(Color(ft: 0x2F3135)) + Text("시크릿 미션").foregroundStyle(Color.ftBlue) + Text("이 열렸어요").foregroundStyle(Color(ft: 0x2F3135)))
                    .font(.ft(26, .bold)).lineSpacing(4).multilineTextAlignment(.center)
                    .opacity(title ? 1 : 0).offset(y: title ? 0 : 80)
                cardView(min(320, box.size.width - 48))
                    .padding(.top, box.size.height < 640 ? 24 : 40)
                    .scaleEffect(card ? 1 : 0.8).offset(y: card ? 0 : 100).opacity(card ? 1 : 0)
                Button { leave(false) } label: { Text("나중에").ft(17, .medium, Color(ft: 0x696C70), ls: 0).padding(.horizontal, 16).frame(height: 48).contentShape(Rectangle()) }
                    .buttonStyle(FTPress())
                    .padding(.top, 17)
                    .opacity(later ? 1 : 0).offset(y: later ? 0 : 80)
            }
            .frame(maxWidth: .infinity)
            .background(alignment: .top) {
                // 흰 막 — 제목 위 242 에서 투명 → 18 위에서 흰색
                VStack(spacing: 0) {
                    LinearGradient(stops: (0...8).map { i in .init(color: .white.opacity(pow(Double(i) / 8, 1.3)), location: Double(i) / 8) }, startPoint: .top, endPoint: .bottom).frame(height: 224)
                    Color.white.frame(height: box.size.height + 400)
                }
                .ftUnderRail()
                .offset(y: -242)
                .opacity(veil ? 1 : 0)
            }
            .padding(.bottom, box.size.height < 640 ? 24 : 75)
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .background(Color.black.opacity(0.001).ignoresSafeArea())
        .opacity(out ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: out)
        .accessibilityAddTraits(.isModal)
        .task {
            if still { veil = true; title = true; card = true; later = true; return }
            withAnimation(rise) { title = true }
            withAnimation(.easeOut(duration: 0.48).delay(0.12)) { veil = true }
            withAnimation(.interpolatingSpring(mass: 1, stiffness: 206, damping: 28.7).delay(0.101)) { card = true }
            withAnimation(rise.delay(0.25)) { later = true }
            try? await Task.sleep(for: .milliseconds(100))
            FTHaptic.success()
        }
    }

    private func cardView(_ width: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Text("화장품 세트").ft(35, .bold, .white, ls: 0)
            Text("4만원 상당 · 추첨으로 드려요\n인스타 스토리에 태그만 하면 돼요").ft(17, .medium, .white.opacity(0.73), lh: 1.5, ls: 0).lineLimit(2).minimumScaleFactor(0.8)
            Spacer(minLength: 0)
        }
        .padding(.top, 32).padding(.horizontal, 30)
        .frame(width: width, height: 330, alignment: .topLeading)
        .background {
            ZStack {
                LinearGradient(colors: [Color(ft: 0x2A95FC), Color(ft: 0x36A1FE)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(ft: 0x50CDFF, 0.64), Color(ft: 0x50CDFF, 0)], center: UnitPoint(x: 0.72, y: 0.77), startRadius: 0, endRadius: 170)
                RadialGradient(colors: [Color(ft: 0x246AE8), Color(ft: 0x246AE8, 0)], center: .bottomTrailing, startRadius: 0, endRadius: 111)
                pattern
            }
        }
        .overlay(alignment: .bottom) {
            Button { FTHaptic.tap(); leave(true) } label: {
                Text("참여하기").ft(17, .semibold, Color(ft: 0x295AB3), ls: 0).frame(maxWidth: .infinity).frame(height: 56)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(FTPress(scale: 0.96))
            .padding(14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
    }

    /// 비스듬한 아이콘 격자 — 오른쪽 아래가 진하고 왼쪽 위로 갈수록 사라진다
    private var pattern: some View {
        let icons = ["ms-IcCosmetics", "ms-IcGift", "ms-IcInstagram", "ms-IcCamera"]
        return VStack(spacing: 16) {
            ForEach(0..<9, id: \.self) { row in
                HStack(spacing: 16) { ForEach(0..<11, id: \.self) { col in FTIcon(icons[(col + row * 2) % 4], 24, .white) } }.offset(x: row % 2 == 0 ? 0 : 20)
            }
        }
        .rotationEffect(.degrees(-22))
        .opacity(0.25)
        .mask(RadialGradient(colors: [.black, .black, .clear], center: UnitPoint(x: 0.72, y: 0.72), startRadius: 20, endRadius: 210))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func leave(_ go: Bool) {
        guard !out else { return }
        out = true
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            onDone(go)
        }
    }
}
