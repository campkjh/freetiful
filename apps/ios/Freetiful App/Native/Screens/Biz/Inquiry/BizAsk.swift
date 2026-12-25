import Observation
import SwiftUI

/// 비즈 상담의 말 · 답 · 단계(웹 BizInquiryChat)
@MainActor
@Observable
final class BizAsk {
    enum Kind: String, Codable, CaseIterable {
        case hall = "wedding-hall", enterprise, festival, wedding, partnership, other
        /// 유형 다음에 사회자를 고른다
        var picksPros: Bool { self == .enterprise || self == .wedding || self == .festival }
        /// 회사가 당연히 있는 유형 — '개인 문의예요'로 건너뛸 수 없다
        var needsCompany: Bool { self == .hall || self == .enterprise }
        var label: BizText {
            switch self {
            case .hall: BizAskKindCopy.hall
            case .enterprise: BizAskKindCopy.enterprise
            case .festival: BizAskKindCopy.festival
            case .wedding: BizAskKindCopy.wedding
            case .partnership: BizAskKindCopy.partnership
            case .other: BizAskKindCopy.other
            }
        }
    }
    enum Step: String, Codable, CaseIterable {
        case type, pros, company, name, phone, message, file
        var isText: Bool { self == .company || self == .name || self == .phone || self == .message }
    }
    /// unsure = 보내는 중에 앱이 꺼졌다 — 이미 접수됐을 수 있어 그냥 다시 묻지 않는다
    enum Phase: String, Codable {
        case type, pros, company, name, phone, message, file, sending, failed, unsure, done
        var step: Step? { Step(rawValue: rawValue) }
        init(_ step: Step) { self = Phase(rawValue: step.rawValue) ?? .type }
    }
    enum Say: String, Codable { case greet, type, pros, company, name, phone, message, file, fileTooBig, failed, unsure, done }
    struct Pro: Codable, Equatable, Identifiable { let id: String, name: String }
    struct Message: Codable, Identifiable {
        var id = UUID().uuidString
        var at = Date()
        /// 상대 말이면 say, 내 답이면 step
        var say: Say?
        var step: Step?
        /// 그 질문을 할 때의 유형 — 나중에 유형을 고쳐도 지나간 질문이 바뀌지 않게
        var kind: Kind?
        var offline: Bool?
        var fileName: String?
        var fileSize: Int?
        var mine: Bool { step != nil }
    }
    struct Answers: Codable {
        var type: Kind?
        var pros: [Pro] = []
        var prosSkipped = false
        var company = ""
        var companySkipped = false
        var name = ""
        var phone = ""
        var message = ""
    }

    private(set) var messages: [Message] = [] { didSet { saveSoon() } }
    private(set) var answers = Answers() { didSet { saveSoon() } }
    private(set) var phase = Phase.type { didSet { saveSoon() } }
    /// 사회자 줄에서 고르는 중인 사람
    private(set) var pick: [Pro] = [] { didSet { saveSoon() } }
    private(set) var editing: Step? { didSet { saveSoon() } }
    /// 상대 '입력 중' 점 3개
    private(set) var typing = false
    /// 상대가 다음 말을 준비하는 중 — 답 보내기만 막는다(입력 칸은 열어 둬 자판이 내려가지 않게)
    private(set) var busy = true
    var draft = "" { didSet { if error != nil, draft != oldValue { error = nil } } }
    private(set) var error: BizText?
    private(set) var errorTick = 0
    /// 고친 답 말풍선을 한 번 톡
    private(set) var pulse: [Step: Int] = [:]
    /// 1씩 늘면 입력 칸에 커서를 넣는다
    private(set) var focusTick = 0
    /// 이 뒤에 생긴 말풍선만 커지며 나온다(되살린 대화는 그냥 보인다)
    private(set) var openedAt = Date()
    /// 사회자 줄을 주르륵 흘려 넣을지 — 질문이 방금 나왔거나 다시 고를 때만
    private(set) var prosRush = false

    @ObservationIgnored private var seq = 0
    @ObservationIgnored private var stash = ""
    @ObservationIgnored private var sending = false
    /// 접수 번호 — 처음 보낼 때 만들고 다시 보내기 · 앱을 다시 켠 뒤에도 그대로(서버가 같은 번호는 한 번만 받는다). 다시 문의하기에서만 새로
    @ObservationIgnored private var rid = ""
    @ObservationIgnored private var file: BizAskFile?
    @ObservationIgnored private var savedAt = Date()
    @ObservationIgnored private var saving = false

    private static var last: BizAsk?
    /// 하던 대화가 있으면 이어서(보내는 중에 화면을 나갔다 와도 같은 대화)
    static func open() -> BizAsk {
        if let last, last.sending || Date().timeIntervalSince(last.savedAt) < life {
            last.openedAt = Date()
            return last
        }
        let next = BizAsk()
        last = next
        return next
    }

    private init() {
        guard let saved = Self.read() else { say([.greet, .type]); return }
        messages = saved.messages
        answers = saved.answers
        rid = saved.rid
        pick = saved.pick
        let said = saved.messages.last?.say
        switch saved.phase {
        case .done:
            phase = .done
            busy = false
        case .sending, .unsure:
            phase = .unsure
            if said == .unsure { busy = false } else { say([.unsure]) }
        default:
            // 고른 파일은 되살릴 수 없어 실패에서 다시 켜면 첨부부터
            var step = saved.phase.step ?? .file
            if step == .pros, answers.type?.picksPros != true { step = .company }
            if saved.editingPros { editing = .pros }
            phase = Phase(step)
            if said?.rawValue == step.rawValue { busy = false } else { prosRush = step == .pros; say([Say(rawValue: step.rawValue) ?? .file]) }
        }
    }

    // MARK: 지금 모습

    var step: Step? { editing ?? phase.step }
    var textStep: Step? { step.flatMap { $0.isText ? $0 : nil } }
    var canSend: Bool { textStep != nil && !draft.bizTrimmed.isEmpty && (!busy || editing != nil) }
    var canEdit: Bool { phase != .sending && phase != .done }
    var prosOpen: Bool { editing == .pros || (editing == nil && !busy && phase == .pros) }
    /// 회사명을 꼭 받아야 하는데 비어 있는 채로 고치는 중 — '취소'로 빠져나갈 수 없다
    var companyForced: Bool { editing == .company && answers.type?.needsCompany == true && noCompany }
    /// 유형을 사회자 섭외가 아닌 것으로 바꾼 뒤 다시 고를 때 — 그 질문을 할 때의 유형으로 줄을 보인다
    var prosKind: Kind {
        if let now = answers.type, now.picksPros { return now }
        let asked = messages.last { $0.say == .pros }?.kind
        return asked?.picksPros == true ? asked! : .enterprise
    }
    func answered(_ step: Step) -> Bool { messages.contains { $0.step == step } }
    private var noCompany: Bool { answers.companySkipped || answers.company.bizTrimmed.isEmpty }
    /// 회사명을 건너뛴 뒤 웨딩홀 · 기업행사로 바꿔 회사명을 다시 받아야 하는가
    private var companyMissing: Bool { answers.type?.needsCompany == true && noCompany && answered(.company) }
    private var companyError: BizText { answers.type == .hall ? BizAskCopy.errHall : BizAskCopy.errCompany }
    private func flow(_ kind: Kind?) -> [Step] { Step.allCases.filter { $0 != .pros || kind?.picksPros == true } }

    // MARK: 상대 말

    /// 잠깐 쉬고 점 3개 → 말풍선. 여러 개면 차례로, 새 말이 시작되면 앞 순서는 버린다
    private func say(_ items: [Say], offline: Bool? = nil) {
        seq += 1
        let my = seq, still = UIAccessibility.isReduceMotionEnabled
        busy = true
        Task {
            for (i, item) in items.enumerated() {
                await Self.wait(still ? 0 : i == 0 ? 0.28 : 0.18)
                guard seq == my else { return }
                typing = true
                await Self.wait(still ? 0.12 : item == .greet ? 0.9 : 0.68)
                guard seq == my else { return }
                typing = false
                messages.append(Message(say: item, kind: answers.type, offline: offline))
            }
            busy = false
        }
    }
    private static func wait(_ seconds: Double) async { if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) } }

    // MARK: 답

    private func fail(_ text: BizText) {
        error = text
        errorTick += 1
        FTHaptic.error()
    }
    private func go(_ next: Step) {
        if next == .pros { prosRush = true }
        phase = Phase(next)
        say([Say(rawValue: next.rawValue) ?? .file])
    }
    /// 아직 답하지 않은 첫 단계 — 없으면 첨부
    private func resume(_ kind: Kind?, skip: Step? = nil) -> Step {
        flow(kind).first { $0 != .type && $0 != skip && !answered($0) } ?? .file
    }
    private func answer(_ step: Step, next: Step? = nil) {
        messages.append(Message(step: step))
        if step != .pros { draft = "" }   // 사회자 고르기는 칩으로 답해 쓰던 글을 지우지 않는다
        error = nil
        let order = flow(answers.type)
        go(next ?? order[min((order.firstIndex(of: step) ?? 0) + 1, order.count - 1)])
    }
    private func endEdit(_ step: Step) {
        editing = nil
        draft = stash
        error = nil
        pulse[step, default: 0] += 1
    }

    func choose(_ kind: Kind) {
        FTHaptic.select()
        guard editing == .type else {
            guard phase == .type, !busy else { return }
            answers.type = kind
            if kind.picksPros { BizAskPool.shared.warm(kind) }
            answer(.type)
            return
        }
        answers.type = kind
        endEdit(.type)
        if kind.picksPros, !answered(.pros), phase != .pros, phase != .type {
            // 섭외가 아닌 유형으로 시작했다가 섭외로 바꿨다 — 사회자 질문을 지금 끼워 넣고, 고르면 하던 단계로 돌아간다
            pick = []
            go(.pros)
        } else if kind.needsCompany, answers.companySkipped, answered(.company) {
            edit(.company, keep: true)
        } else if phase == .pros, !kind.picksPros {
            pick = []
            go(resume(kind))
        }
    }

    func toggle(_ pro: Pro) {
        guard prosOpen else { return }
        FTHaptic.select()
        if let i = pick.firstIndex(where: { $0.id == pro.id }) { pick.remove(at: i) } else { pick.append(pro) }
    }
    func confirmPros() { if prosOpen, !pick.isEmpty { finishPros(pick) } }
    func skipPros() {
        guard prosOpen else { return }
        pick = []
        finishPros([])
    }
    private func finishPros(_ pros: [Pro]) {
        FTHaptic.select()
        answers.pros = pros
        answers.prosSkipped = pros.isEmpty
        prosRush = false
        if editing == .pros { endEdit(.pros); return }
        answer(.pros, next: resume(answers.type, skip: .pros))
        if companyMissing { edit(.company, keep: true) }
    }

    func skipCompany() {
        guard editing == .company || (phase == .company && !busy) else { return }
        FTHaptic.select()
        answers.company = ""
        answers.companySkipped = true
        if editing == .company { endEdit(.company) } else { answer(.company) }
    }

    func submitText() {
        guard let step = textStep, !busy || editing != nil else { return }
        let raw = draft.bizTrimmed
        let text = step == .message ? raw : raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        switch step {
        case .company:
            if text.isEmpty {
                if answers.type?.needsCompany == true { fail(companyError) } else { skipCompany() }
                return
            }
            answers.company = String(text.prefix(60))
            answers.companySkipped = false
        case .name:
            guard !text.isEmpty else { fail(BizAskCopy.errName); return }
            answers.name = String(text.prefix(30))
        case .phone:
            let phone = BizAskPhone.format(text)
            guard BizAskPhone.isValid(phone) else { fail(BizAskCopy.errPhone); return }
            answers.phone = phone
        default:
            guard !text.isEmpty else { fail(BizAskCopy.errMessage); return }
            answers.message = String(text.prefix(2000))
        }
        FTHaptic.tap()
        if editing != nil { endEdit(step) } else { answer(step) }
    }

    // MARK: 고치기

    /// 보낸 답 말풍선을 누르면 다시 입력(보내기 전까지). 고치던 것을 다시 누르면 취소
    func edit(_ step: Step, keep: Bool = false) {
        guard canEdit, step != .file else { return }
        if editing == step { cancelEdit(); return }
        if editing == nil, !keep { stash = draft }
        if editing == .pros { pick = answers.pros }
        editing = step
        switch step {
        case .company: draft = answers.companySkipped ? "" : answers.company
        case .name: draft = answers.name
        case .phone: draft = answers.phone
        case .message: draft = answers.message
        case .pros:
            draft = ""
            pick = answers.pros
            prosRush = true
        default: draft = ""
        }
        error = nil
        if step.isText { focusTick += 1 }
    }
    func cancelEdit() {
        if companyForced { fail(companyError); focusTick += 1; return }
        if editing == .pros { pick = answers.pros; prosRush = false }
        editing = nil
        draft = stash
        error = nil
    }
    /// 보내기 직전 — 회사명이 비었으면 보내지 않고 회사명 입력으로('개인 문의'로 접수되지 않게)
    private var blocked: Bool {
        guard companyMissing else { return false }
        edit(.company)
        fail(companyError)
        return true
    }

    // MARK: 접수

    /// 첨부를 고를 수 있는 때인가(누르기 전 확인)
    func canAttach() -> Bool { phase == .file && !busy && editing == nil && !sending && !blocked }
    func attach(_ picked: BizAskFile) {
        guard phase == .file, !busy, editing == nil, !sending else { return }
        guard !picked.tooBig else { say([.fileTooBig]); return }
        messages.append(Message(step: .file, fileName: picked.name, fileSize: picked.data.count))
        submit(picked)
    }
    func noFile() {
        guard canAttach() else { return }
        messages.append(Message(step: .file))
        submit(nil)
    }
    func retry() {
        guard phase == .failed, !busy, editing == nil, !blocked else { return }
        submit(file)
    }
    /// '접수됐을 수 있어요' 뒤 다시 보내기 — 첨부 질문부터(접수 번호는 그대로)
    func resendUnsure() { if phase == .unsure, !busy, editing == nil { go(.file) } }

    private func submit(_ picked: BizAskFile?) {
        guard phase != .done, !sending else { return }
        sending = true
        file = picked
        if rid.isEmpty { rid = "biz-" + UUID().uuidString.lowercased() }
        seq += 1
        let still = UIAccessibility.isReduceMotionEnabled, sent = answers, number = rid
        phase = .sending
        busy = true
        editing = nil
        error = nil
        draft = ""
        // 보내는 중에 앱을 내려도 접수는 마친다
        let background = UIApplication.shared.beginBackgroundTask()
        Task {
            await Self.wait(still ? 0 : 0.28)
            typing = true
            let began = Date()
            var status: Int?
            do { try await Self.post(sent, picked, number) } catch { status = (error as? FTAPI.Failure)?.status ?? 0 }
            await Self.wait((still ? 0.15 : 1.1) - Date().timeIntervalSince(began))
            typing = false
            sending = false
            switch status {
            case nil:
                messages.append(Message(say: .done, kind: sent.type))
                phase = .done
                FTHaptic.success()
            case 413:
                messages.append(Message(say: .fileTooBig, kind: sent.type))
                phase = .file
            default:
                messages.append(Message(say: .failed, kind: sent.type, offline: status == 0))
                phase = .failed
                FTHaptic.error()
            }
            busy = false
            UIApplication.shared.endBackgroundTask(background)
        }
    }
    private static func post(_ a: Answers, _ file: BizAskFile?, _ number: String) async throws {
        guard !FTAPI.isMock else { return }   // 시험 서버에서는 진짜 메일이 나가지 않게
        // 희망 사회자는 문의 내용 맨 앞 줄로 — 섭외 유형일 때만(어드민 · 메일이 읽는 줄이라 늘 한국어)
        let wish = a.type?.picksPros == true && !a.pros.isEmpty ? "[희망 사회자] " + a.pros.map { "\($0.name)(\($0.id))" }.joined(separator: ", ") + "\n\n" : ""
        _ = try await FTAPI.form(FTAPI.webBase + "/api/inquiry", fields: [
            "company": a.companySkipped ? "" : a.company, "name": a.name, "phone": a.phone, "email": "", "type": (a.type ?? .other).rawValue, "message": wish + a.message, "requestId": number,
        ], file: file.map { ($0.data, $0.name, $0.mime) })
    }

    func restart() {
        seq += 1
        rid = ""
        file = nil
        stash = ""
        openedAt = Date()
        messages = []
        answers = Answers()
        pick = []
        editing = nil
        draft = ""
        error = nil
        typing = false
        phase = .type
        say([.greet, .type])
    }

    // MARK: 저장 — 하다가 나갔다 와도(앱이 꺼져도) 30분 안이면 이어서

    private struct Saved: Codable { let at: Date, messages: [Message], answers: Answers, phase: Phase, rid: String, pick: [Pro], editingPros: Bool }
    private static let key = "biz.ask.v1", life: TimeInterval = 30 * 60

    private static func read() -> Saved? {
        guard let text = FTStore.string(key), let saved = try? JSONDecoder().decode(Saved.self, from: Data(text.utf8)) else { return nil }
        guard Date().timeIntervalSince(saved.at) < life, !saved.messages.isEmpty else { FTStore.set(key, nil); return nil }
        return saved
    }
    /// 한 번 누를 때 여러 값이 같이 바뀐다 — 한 번에 모아 적는다
    private func saveSoon() {
        savedAt = Date()
        guard !saving else { return }
        saving = true
        Task {
            saving = false
            guard !messages.isEmpty else { FTStore.set(Self.key, nil); return }
            let saved = Saved(at: savedAt, messages: messages, answers: answers, phase: phase, rid: rid, pick: pick, editingPros: editing == .pros)
            if let data = try? JSONEncoder().encode(saved) { FTStore.set(Self.key, String(decoding: data, as: UTF8.self)) }
        }
    }
}
