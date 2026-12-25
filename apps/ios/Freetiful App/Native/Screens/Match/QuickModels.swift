import Observation
import SwiftUI

/// 퀵매칭 단계 — 한 화면에 한 질문(웹 app/quick-match)
enum QuickStep: Int {
    case date, region, venue, mood, part, gender, searching, results, contact, phone, done

    static let total = 5
    /// 머리의 'N / 5' 와 막대 끝 — 예식 장소는 권역 · 예식장 두 화면이 한 단계라 막대만 반 칸씩 찬다. 성별(5) 다음이 바로 매칭
    var progress: (at: Int, fill: Double)? {
        switch self {
        case .date: (1, 1)
        case .region: (2, 1.5)
        case .venue: (2, 2)
        case .mood: (3, 3)
        case .part: (4, 4)
        case .gender: (5, 5)
        default: nil
        }
    }
}

/// 고르는 칸 하나
struct QuickOption: Identifiable {
    let id: String
    let label: String
    var icon = ""
    var hint = ""
    /// 고르면 아래에 펼쳐지는 안내
    var note: (title: String, body: String)?
    /// 권역에 드는 활동 지역 이름
    var match: [String] = []

    static let regions: [QuickOption] = [
        .init(id: "sudogwon", label: "수도권", match: ["수도권(서울/인천/경기)"]),
        .init(id: "gangwon", label: "강원권", match: ["강원도"]),
        .init(id: "chungcheong", label: "충청권", match: ["충청권"]),
        .init(id: "jeolla", label: "전라권", match: ["전라권"]),
        .init(id: "gyeongsang", label: "경상권", match: ["경상권"]),
        .init(id: "jeju", label: "제주", match: ["제주"]),
    ]
    static let moods: [QuickOption] = [
        .init(id: "진중하고 격식있게", label: "진중하고 격식있게", icon: "qm-crown", hint: "차분하고 우아한 분위기로"),
        .init(id: "유쾌하고 밝게", label: "유쾌하고 밝게", icon: "qm-smile", hint: "웃음이 넘치는 즐거운 예식으로"),
        .init(id: "위트있고 센스있게", label: "위트있고 센스있게", icon: "qm-sparkle", hint: "지루하지 않은 재치있는 진행으로"),
        .init(id: "감동적이고 따뜻하게", label: "감동적이고 따뜻하게", icon: "qm-heart", hint: "진심이 전해지는 뭉클한 예식으로"),
    ]
    static let parts: [QuickOption] = [
        .init(id: "1부 (본식)", label: "1부 (본식)"),
        .init(id: "2부 (피로연)", label: "2부 (피로연)", note: (
            "2부는 진행 스타일이 본식과 달라요",
            "2부는 게임·이벤트 등 캐주얼한 진행이 많아요. 2부 전문 진행이 가능한 사회자를 우선 보여드릴게요.")),
        .init(id: "둘 다 (1부·2부)", label: "둘 다 (1부·2부)", note: (
            "1부·2부는 필요한 진행 톤이 달라요",
            "본식은 격식 있게, 2부는 유쾌하게. 두 분위기를 모두 잘 소화하는 사회자를 추천해드릴게요.")),
    ]
    static let genders: [QuickOption] = [
        .init(id: "female", label: "여자 사회자"),
        .init(id: "male", label: "남자 사회자"),
        .init(id: "any", label: "상관없어요"),
    ]
    static let contacts: [QuickOption] = [
        .init(id: "전화", label: "전화", icon: "qm-call", hint: "사회자가 직접 전화드려요"),
        .init(id: "문자", label: "문자", icon: "qm-message", hint: "문자로 편하게 상담받아요"),
        .init(id: "프리티풀 채팅", label: "프리티풀 채팅", icon: "qm-chat", hint: "앱에서 실시간으로 채팅해요"),
    ]
}

extension FTPro {
    /// 퀵매칭 카드 소개 — 한 줄 소개가 없으면 대표 경력
    var quickIntro: String { intro.isEmpty ? experience : intro }
}

/// 예식 일시 표기
enum QuickDate {
    /// '2026-12-13' → '2026년 12월 13일 (일)'
    static func day(_ value: String) -> String {
        FTDate.parse(value + "T00:00:00+09:00").map { FTDate.text($0, "yyyy년 M월 d일 (E)") } ?? ""
    }
    /// '13:30' → '오후 1:30'
    static func clock(_ value: String) -> String {
        let p = value.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return "" }
        return "\(p[0] < 12 ? "오전" : "오후") \(p[0] % 12 == 0 ? 12 : p[0] % 12):\(String(format: "%02d", p[1]))"
    }
}

/// 퀵매칭 한 번의 답 · 후보 · 신청
@MainActor
@Observable
final class QuickFlow {
    private(set) var step = QuickStep.date
    /// 앞으로 가는 중인가 — 새 질문이 들어오는 쪽을 정한다
    private(set) var forward = true

    var date = ""
    var time = ""
    var region = ""
    var venue = ""
    /// 고른 순서대로
    var moods: [String] = []
    var part = ""
    var gender = ""
    var contact = ""
    /// 숫자만
    var phone = ""

    /// 지정 사회자(첫 화면) — 이 사람들에게만 고객 번호가 간다
    private(set) var featured: [FTPro] = []
    /// 나머지(다른 사회자 보기) — 번호 없이 프리티풀 채팅으로만
    private(set) var rest: [FTPro] = []
    private(set) var ready = false
    private(set) var failed = false
    private(set) var rerolled = false
    private(set) var picked: [String] = []
    /// 전체선택 연출 중(카드 줄이 넘어가며 차례로 체크)
    private(set) var running = false
    private(set) var submitting = false
    /// 서버가 테스트 신청으로 받아 사회자에게 안 보냈는가
    private(set) var suppressed = false
    /// 비로그인인데 이미 가입된 번호 — 서버가 토큰을 안 주므로 '그 계정으로 로그인' 을 안내한다
    private(set) var needsLogin = false
    /// 로그인한 채 내 계정에 없는 번호로 신청했다 — 완료 화면을 떠난 뒤 '합칠까요?' 를 묻는다
    @ObservationIgnored private(set) var mergePhone: String?
    let slider = QuickSlider()

    @ObservationIgnored private var lastAdvance = Date.distantPast
    /// 테스트 계정 로그인이 신청하다 풀렸다 — 다시 누르면 번호 경로로 실제 사회자에게 가므로 막는다
    @ObservationIgnored private var testLocked = false

    var group: QuickOption? { QuickOption.regions.first { $0.id == region } }
    var place: String { [group?.label ?? "", venue.trimmingCharacters(in: .whitespacesAndNewlines)].filter { !$0.isEmpty }.joined(separator: " ") }
    /// 첫 화면 = 지정 사회자 전원, 다른 사회자 보기 = 나머지 5명(지정 명단을 못 받았으면 나머지에서 5명씩)
    var shown: [FTPro] {
        if !rerolled { return featured.isEmpty ? Array(rest.prefix(5)) : featured }
        return featured.isEmpty ? Array(rest.dropFirst(5).prefix(5)) : Array(rest.prefix(5))
    }
    var canReroll: Bool { !rerolled && (featured.isEmpty ? rest.count > 5 : !rest.isEmpty) }
    /// 번호가 사회자에게 가는 신청인가 — 아니면 연락 방식을 묻지 않고 프리티풀 채팅으로
    var phoneShared: Bool { !featured.isEmpty && !rerolled }

    // MARK: 단계

    func go(_ next: QuickStep) {
        forward = next.rawValue > step.rawValue
        if next == .results { running = false }
        step = next
    }
    /// 하나만 고르는 질문은 고르면 저절로 넘어간다(빠르게 두 번 눌러도 한 번만)
    func advance(_ next: QuickStep) {
        guard Date().timeIntervalSince(lastAdvance) > 0.35 else { return }
        lastAdvance = Date()
        let from = step
        Task {
            try? await Task.sleep(for: .milliseconds(200))
            if step == from { go(next) }
        }
    }
    /// 앞 질문으로(답은 그대로). 더 앞이 없으면 false
    func back() -> Bool {
        guard !submitting else { return true }
        lastAdvance = Date()
        switch step {
        case .date, .done: return false
        case .region: go(.date)
        case .venue: go(.region)
        case .mood: go(.venue)
        case .part: go(.mood)
        case .gender: go(.part)
        case .searching, .results: running = false; go(.gender)
        case .contact: go(.results)
        case .phone: go(phoneShared ? .contact : .results)
        }
        return true
    }

    // MARK: 후보

    func search() async {
        rerolled = false; picked = []; running = false; ready = false; failed = false
        slider.reset()
        let group = group, gender = gender.isEmpty ? "any" : gender
        do {
            async let list = FTAPI.get("/discovery/pros", ["limit": 500, "sort": "reviews", "withTotal": false])
            async let quick = try? FTAPI.get("/match/quick-pool")
            let j = try await list
            let pool = await quick ?? .null
            guard !Task.isCancelled else { return }
            let all = FTPro.list(j)
            let byId = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let near = { (list: [FTPro]) in list.filter { Self.covers($0, group) } + list.filter { !Self.covers($0, group) } }

            // 지정 사회자 — 성별은 명단 기준(프로필 성별 아님). 상관없음이면 여 · 남 번갈아, 권역이 맞는 사람 먼저
            let male = pool.featured.male.strings, female = pool.featured.female.strings
            let men = male.compactMap { byId[$0] }.shuffled(), women = female.compactMap { byId[$0] }.shuffled()
            let named = gender == "male" ? men : gender == "female" ? women
                : (0..<max(men.count, women.count)).flatMap { i in [women, men].compactMap { i < $0.count ? $0[i] : nil } }

            // 나머지 — 지정 · 매칭 제외를 빼고 고른 성별만, 최근 견적을 보낸 순(서버 순서)
            let skip = Set(male + female + pool.excluded.strings)
            let rank = Dictionary(pool.order.strings.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
            let others = all.enumerated()
                .filter { !skip.contains($1.id) && (gender == "any" || $1.isGender(gender == "male")) }
                .sorted { (rank[$0.element.id] ?? .max, $0.offset) < (rank[$1.element.id] ?? .max, $1.offset) }
                .map(\.element)
            featured = near(named)
            rest = near(others)
            FTImageLoader.shared.prefetch(shown.prefix(6).compactMap { FTAPI.asset($0.photo) }, px: 900)
        } catch {
            guard !Task.isCancelled else { return }
            failed = true; featured = []; rest = []
        }
        ready = true
    }
    private static func covers(_ pro: FTPro, _ group: QuickOption?) -> Bool {
        guard let group else { return true }
        return pro.isNationwide || pro.regions.contains("전국가능") || pro.regions.contains { group.match.contains($0) }
    }

    func toggle(_ id: String) {
        if let i = picked.firstIndex(of: id) { picked.remove(at: i) } else { picked.append(id) }
    }
    func reroll() {
        guard canReroll else { return }
        picked = []
        slider.reset()
        rerolled = true
    }
    /// 전체선택 — 고른 것을 비우고 카드 줄이 첫 장부터 쭉 넘어가며 하나씩 체크한다(QuickSlider.runAll)
    func pickAll() {
        guard !running, !shown.isEmpty, !failed else { return }
        picked = []
        running = true
        let list = shown.map(\.id)
        slider.runAll { [weak self] i in
            guard let self, self.running, i < list.count, !self.picked.contains(list[i]) else { return }
            self.picked.append(list[i])
        } done: { [weak self] in
            guard let self, self.running, self.step == .results else { return }
            self.running = false
            self.confirmPicked()
        }
    }
    func confirmPicked() {
        if phoneShared { go(.contact) } else { contact = "프리티풀 채팅"; go(.phone) }
    }

    // MARK: 번호 · 신청

    func press(_ key: String) {
        if key == "back" { phone = String(phone.dropLast()) } else if phone.count < 11 { phone += key }
    }
    /// 010-1234-5678(쓰는 중에도 3-4-4)
    var phoneText: String {
        let d = phone
        if d.count < 4 { return d }
        if d.count < 8 { return "\(d.prefix(3))-\(d.dropFirst(3))" }
        return "\(d.prefix(3))-\(d.dropFirst(3).prefix(4))-\(d.dropFirst(7))"
    }

    func submit() async {
        guard phone.count >= 10, !picked.isEmpty, !contact.isEmpty, !submitting else { return }
        submitting = true
        defer { submitting = false }
        // 서버는 토큰으로만 테스트 계정을 알아본다 — 토큰 없이 보내면 번호 경로라 실제 사회자에게 간다
        let before = FTSession.shared.user, test = QuickLead.isTest(before)
        let signed = await FTTokenBox.shared.access != nil
        if !signed, test || testLocked {
            _ = await FTDialog.ask("테스트 계정 로그인이 풀려 있어요.", "지금 신청하면 실제 사회자에게 가요. 다시 로그인한 뒤 신청해 주세요.", ok: "확인", cancel: nil)
            return
        }
        let body = QuickLead.body(self)
        var closed = false
        do {
            let result: J
            do {
                result = try await FTAPI.post("/match/quick-request", body)
            } catch {
                // 로그인이 끝나 있던 경우 — 실제 고객의 신청은 번호로 그대로 받고, 테스트 계정은 멈춘다
                guard signed, FTSession.shared.user == nil else { throw error }
                closed = true
                if test {
                    testLocked = true
                    await reopen()
                    _ = await FTDialog.ask("테스트 계정 로그인이 만료됐어요. 신청은 보내지 않았어요.", "다시 로그인한 뒤 신청해 주세요.", ok: "확인", cancel: nil)
                    return
                }
                result = try await FTAPI.post("/match/quick-request", body)
            }
            let after = FTSession.shared.user
            if after != nil { testLocked = false }
            if signed, let after, after.id == before?.id, after.role == "general", FTPhone.digits(after.phone ?? "") != phone { mergePhone = phone }
            suppressed = result.matchRequest.rawUserInput.suppressedAsTestLead.bool
            needsLogin = result.existingAccount.bool && after == nil
            if !suppressed, !test { QuickLead.convert() }
            QuickLead.sheet(self, name: after?.name ?? before?.name, requestId: result.matchRequest.id.str)
            FTHaptic.success()
            go(.done)
            if closed { await reopen() }
        } catch {
            guard let message = error.ftMessage else { return }
            FTHaptic.error()
            submitting = false
            if closed { await reopen() }
            _ = await FTDialog.ask("신청에 실패했어요.", "잠시 후 다시 시도해 주세요. \(message)", ok: "확인", cancel: nil)
        }
    }
    /// 로그인이 풀리면 뿌리가 화면을 모두 닫고 로그인 창을 띄운다 — 여기는 로그인 없이도 되는 화면이라 답하던 그대로 다시 올린다
    private func reopen() async {
        try? await Task.sleep(for: .milliseconds(700))   // 로그인 창이 다 올라온 뒤에 내린다
        FTNav.shared.push("/quick-match", seed: self)
        try? await Task.sleep(for: .milliseconds(700))
    }
    func names() -> [String] {
        let byId = Dictionary((featured + rest).map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        return picked.compactMap { byId[$0] }
    }
}
