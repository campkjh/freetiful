import SwiftUI

// 닉네임 바꾸기 — 창(글 · 댓글 · 신고의 연필)과 닉네임 탭의 상세가 같은 칸을 쓴다

struct CnNickInfo {
    let userId: String
    let nickname: String
    let autoNickname: String
    let source: CnNickSource
    let role: String
    let avatar: String?
    init?(_ j: J) {
        guard let id = j.userId.text else { return nil }
        userId = id; nickname = j.nickname.str; autoNickname = j.autoNickname.str; source = CnNickSource(rawValue: j.source.str) ?? .auto; role = j.role.str; avatar = j.avatar.text
    }
}

@MainActor @Observable
final class CnNickForm {
    let userId: String
    private(set) var info: CnNickInfo?
    private(set) var error: String?
    private(set) var suggest: [String] = []
    private(set) var busy = false
    var value = ""
    var reason = ""
    init(_ userId: String) { self.userId = userId }

    var nick: String { CnText.squeeze(value) }
    var ok: Bool { nick.count >= 2 && nick != info?.nickname }

    private static func path(_ id: String) -> String { "/community/members/\(FTRoutes.escape(id))/nickname" }
    func load() async {
        do {
            let j = try await AdAPI.get(Self.path(userId))
            guard let next = CnNickInfo(j) else { error = "회원 정보를 불러오지 못했어요"; return }
            info = next; error = nil
        } catch { if let text = CnText.fail(error, "회원 정보를 불러오지 못했어요") { self.error = text } }
    }
    func more() async { suggest = (try? await AdAPI.get("/community/nickname-suggestions"))?.items.strings ?? [] }

    private static func put(_ id: String, _ nickname: String, _ why: String) async throws -> J {
        try await AdAPI.put(path(id), why.isEmpty ? ["nickname": nickname] : ["nickname": nickname, "reason": why])
    }
    private static func reset(_ id: String, _ why: String) async throws -> J {
        try await AdAPI.delete(path(id) + (why.isEmpty ? "" : "?reason=\(FTRoutes.escape(why))"))
    }

    /// 됐으면 true
    func save() async -> Bool {
        guard ok, let info else { return false }
        let name = nick, why = CnText.trim(reason)
        return await run(same: "지금 닉네임과 같아요", name: name) { try await Self.put(info.userId, name, why) } done: { "‘\($0)’ 이름으로 바꿨어요" }
    }
    func restore() async -> Bool {
        guard let info else { return false }
        let why = CnText.trim(reason)
        return await run(same: "이미 원래 닉네임이에요", name: info.autoNickname) { try await Self.reset(info.userId, why) } done: { "원래 이름 ‘\($0)’\(CnText.ro($0)) 돌렸어요" }
    }
    private func run(same: String, name: String, _ job: () async throws -> J, done: (String) -> String) async -> Bool {
        guard let was = info, !busy else { return false }
        busy = true
        defer { busy = false }
        do {
            let r = try await job()
            if r.changed.bool {
                let now = r.nickname.text ?? name
                CnUndo.show(done(now)) { await Self.back(to: was) }
                CnNews.tell(.nick(was.userId, now))
            } else { FTToast.show(same) }
            value = ""; reason = ""
            return true
        } catch { CnText.oops(error, "바꾸지 못했어요. 잠시 뒤 다시 눌러 주세요"); return false }
    }
    /// 바꾸기 전 이름으로 — 자동 · 실명이던 사람은 정한 닉네임을 지워야 제자리다
    private static func back(to was: CnNickInfo) async {
        do {
            let r = was.source.own ? try await put(was.userId, was.nickname, "되돌리기") : try await reset(was.userId, "되돌리기")
            CnNews.tell(.nick(was.userId, r.nickname.text ?? was.nickname))
            FTToast.show("‘\(was.nickname)’ 이름으로 되돌렸어요")
        } catch { CnText.oops(error, "되돌리지 못했어요") }
    }
}

struct CnNickFields: View {
    @Bindable var form: CnNickForm
    /// 자판의 완료를 눌렀을 때
    let submit: () -> Void
    var body: some View {
        Group {
            if let info = form.info, AdLook.desk { desk(info) } else if let info = form.info {
                VStack(alignment: .leading, spacing: 22) {
                    CnAppBox {
                        CnAppPost(CnLook(name: form.nick.isEmpty ? info.nickname : form.nick, avatar: info.avatar, role: info.role == "pro" ? "사회자" : nil, group: "웨딩숲 글"), blank: true) {
                            AdTag(info.source.title, info.source.tone)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        CnLabel("새 닉네임", count: "\(form.value.count)/12", help: "한글 · 영문 · 숫자로 2~12자. 운영진이나 사회자처럼 보이는 말은 쓸 수 없어요. 바꾸면 예전 글과 댓글까지 새 이름으로 보여요.")
                        FTField(nil, info.autoNickname, text: $form.value, limit: 12, onSubmit: submit)
                        FTFlow(gap: 8, lineGap: 8) {
                            ForEach(form.suggest, id: \.self) { name in FTChip(title: name, on: form.value == name) { form.value = name } }
                            FTChip(title: "다른 추천", icon: "chat-Refresh") { Task { await form.more() } }
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        CnLabel("까닭", help: "변경 이력에만 남아요. 회원에게는 보이지 않아요.")
                        FTField(nil, "예: 욕설이 들어간 닉네임", text: $form.reason, limit: 200)
                    }
                }
            } else if let error = form.error {
                FTErrorView(message: error) { Task { await form.load() } }.frame(minHeight: 280)
            } else {
                VStack(spacing: 18) { FTSkeleton(nil, 190, radius: 20); FTSkeleton(nil, 52, radius: 14); FTSkeleton(nil, 52, radius: 14) }
            }
        }
        .task(id: form.userId) { async let names: Void = form.more(); await form.load(); await names }
        .onCnNews { news in if case .nick(let id, _) = news, id == form.userId { Task { await form.load() } } }
    }
    /// 맥 — 창과 상세 판이 같은 칸
    private func desk(_ info: CnNickInfo) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            CnAppBox {
                CnAppPost(CnLook(name: form.nick.isEmpty ? info.nickname : form.nick, avatar: info.avatar, role: info.role == "pro" ? "사회자" : nil, group: "웨딩숲 글"), blank: true) {
                    AdTag(info.source.title, info.source.tone)
                }
            }
            .padding(.bottom, 26)
            DAField("새 닉네임", help: "한글 · 영문 · 숫자로 2~12자. 운영진이나 사회자처럼 보이는 말은 쓸 수 없어요. 바꾸면 예전 글과 댓글까지 새 이름으로 보여요.", count: "\(form.value.count)/12") {
                CnLine(info.autoNickname, $form.value, limit: 12).onSubmit(submit)
            }
            FTFlow(gap: 6, lineGap: 6) {
                ForEach(form.suggest, id: \.self) { name in CnPickChip(title: name, on: form.value == name) { form.value = name } }
                CnPickChip(title: "다른 추천", faint: true) { Task { await form.more() } }
            }
            .padding(.top, 8).padding(.bottom, 18)
            DAField("까닭", help: "변경 이력에만 남아요. 회원에게는 보이지 않아요.") { CnLine("예: 욕설이 들어간 닉네임", $form.reason, limit: 200) }
        }
    }
}
struct CnNickFoot: View {
    let form: CnNickForm
    var done: () -> Void = {}
    var body: some View {
        HStack(spacing: FT.buttonGap) {
            if form.info?.source.own == true { FTButton("원래 이름으로", .secondary, enabled: !form.busy) { Task { if await form.restore() { done() } } } }
            FTButton("바꾸기", loading: form.busy, enabled: form.ok) { Task { if await form.save() { done() } } }
        }
    }
}

@MainActor
enum CnNick {
    /// 닉네임 바꾸기 창
    static func open(_ userId: String) { FTDialog.present { close in Sheet(form: CnNickForm(userId)) { close(nil) } } }
    /// 꾹 누르기 메뉴의 한 줄
    static func act(_ author: CnAuthor?) -> CnAct? {
        guard let author, author.canRename, let id = author.id else { return nil }
        return CnAct("닉네임 바꾸기", "pencil") { open(id) }
    }
    private struct Sheet: View {
        @State var form: CnNickForm
        let close: () -> Void
        var body: some View { if AdLook.desk { desk } else { phone } }
        /// 맥 — 제목 19 와 오른쪽 ✕
        private var desk: some View {
            FTSheet {
                VStack(alignment: .leading, spacing: 16) {
                    HStack { Text("웨딩숲 닉네임 바꾸기").ft(19, .bold, DA.ink, ls: -0.57); Spacer(minLength: 8); DAIcon("x", "닫기  Esc", size: 18) { close() }.padding(.trailing, -8) }
                    CnNickFields(form: form) { Task { if await form.save() { close() } } }
                }
                .padding(.top, -10)
            } footer: { CnNickFoot(form: form, done: close) }
        }
        private var phone: some View {
            FTSheet("웨딩숲 닉네임 바꾸기") {
                CnNickFields(form: form) { Task { if await form.save() { close() } } }
            } footer: { CnNickFoot(form: form, done: close) }
        }
    }
}
