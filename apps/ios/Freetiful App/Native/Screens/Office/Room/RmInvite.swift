import Observation
import SwiftUI

/// 초대하기 = 사내 계정 — 프리티풀 회원을 사내에 넣고 빼기 · 권한 · 임원 직함(웹 StaffAdmin). 바꾸는 것은 최종 관리자만(서버가 다시 막는다)
@MainActor
@Observable
final class RmStaffModel {
    struct Member: Identifiable, Hashable {
        let id, login, name: String
        let root, chat, calendar, admin: Bool
        let photo, role, exec: String?
        init(_ j: J) {
            id = j.id.str; login = j.login_id.str; name = j.nickname.text ?? j.login_id.str; root = j.is_root.bool
            chat = !j.perms.chat.exists || j.perms.chat.bool; calendar = !j.perms.calendar.exists || j.perms.calendar.bool
            admin = j.perms.admin.bool   // 어드민만은 켜 준 사람만
            photo = j.profile_image.text; role = RmStaffModel.roles[j.role.str]; exec = j.exec_role.text
        }
        var allowed: Int { (chat ? 1 : 0) + (calendar ? 1 : 0) + (admin ? 1 : 0) }
    }
    static let roles = ["pro": "사회자", "business": "업체", "general": "일반", "admin": "관리자"]
    static let execs = ["CEO", "COO", "CSO", "CTO", "CMO", "CPO", "CFO", "본부장"]

    let roomId: String
    private(set) var members: [Member]?
    private(set) var isRoot = false
    private(set) var me = ""
    private(set) var failed: String?
    private(set) var busy = false
    init(_ roomId: String) { self.roomId = roomId }

    func load() async {
        let r = await OfficeAPI.call("staff_list", timeout: 15)
        guard !r.cancelled else { return }
        withAnimation(.ftSnappy) {
            guard let j = r.j else { failed = r.fail?.say("불러오지 못했어요") ?? "불러오지 못했어요"; return }
            failed = nil
            isRoot = j.me.is_root.bool
            me = j.me.id.str
            members = j.members.arr.map(Member.init)
        }
    }
    func retry() { failed = nil; Task { await load() } }
    @discardableResult
    func run(_ action: String, _ body: [String: Any], done: String) async -> Bool {
        guard !busy else { return false }
        busy = true
        defer { busy = false }
        let r = await OfficeAPI.call(action, body, timeout: 15)
        guard r.j != nil else { if !r.cancelled { ofToast(r.fail?.say("실패했어요") ?? "실패했어요", error: true) }; return false }
        FTHaptic.success()
        ofToast(done)
        await load()
        // 방의 대화상대 수 · 이름도 새로
        await OtStore.shared.loadDetail(roomId)
        return true
    }
}

struct RmInviteScreen: View {
    @State private var model: RmStaffModel
    @State private var opened: String?
    @State private var adding = false
    init(roomId: String) { _model = State(initialValue: RmStaffModel(roomId)) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                Text("사내 채팅 · 스케줄을 쓰는 멤버 · 권한").ft(14.5, .regular, .ftSub, ls: -0.2).padding(.horizontal, 4).padding(.bottom, 4)
                if let failed = model.failed { FTErrorView(message: failed) { model.retry() }.padding(.vertical, 40).background(Color.white).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) }
                else if let members = model.members {
                    if !model.isRoot {
                        Text("최종 관리자만 멤버를 넣고 뺄 수 있어요. 지금은 보기만 할 수 있어요.").ft(13.5, .regular, .ftInk3, lh: 1.5)
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 16).padding(.vertical, 12).background(.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    ForEach(Array(members.enumerated()), id: \.element.id) { i, m in
                        RmStaffCard(m: m, model: model, open: opened == m.id) {
                            withAnimation(.ftSnappy) { opened = opened == m.id ? nil : m.id }
                        }
                        .ftRise(Double(min(i, 10)) * 0.03, distance: 8)
                    }
                } else { ForEach(0..<4, id: \.self) { _ in FTShimmer().frame(height: 70).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)) } }
            }
            .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32).ftReadable()
        }
        .rmGray()
        .ftBar("사내 계정", items: model.isRoot ? [FTBarItem("add", .icon("of-plus"), "사내 멤버 추가") { adding = true }] : [])
        .ftSheet(isPresented: $adding, large: true) { RmStaffAdd(model: model) }
        .task { await model.load() }
    }
}

private struct RmStaffFace: View {
    let name: String
    let photo: String?
    var body: some View {
        Group {
            if let photo, photo.hasPrefix("https://") { FTImage(photo, side: 40) } else {
                Text(String(name.prefix(1)).ofNil ?? "?").ft(16, .bold, .ftBlue).frame(width: 40, height: 40).background(Color.ftBlueSoft)
            }
        }
        .frame(width: 40, height: 40).clipShape(Circle())
    }
}
private struct RmStaffTag: View {
    let text: String
    var fg: Color = .ftInk3
    var bg: Color = .ftFill
    init(_ text: String, fg: Color = .ftInk3, bg: Color = .ftFill) { self.text = text; self.fg = fg; self.bg = bg }
    var body: some View { Text(text).ft(11.5, .bold, fg, ls: 0).padding(.horizontal, 6).frame(height: 20).background(bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous)).fixedSize() }
}

private struct RmStaffCard: View {
    let m: RmStaffModel.Member
    let model: RmStaffModel
    let open: Bool
    let toggle: () -> Void
    @State private var chat = true
    @State private var calendar = true
    @State private var admin = false
    @State private var armed = false
    private var manageable: Bool { model.isRoot && !m.root && m.id != model.me }
    private var changed: Bool { chat != m.chat || calendar != m.calendar || admin != m.admin }

    var body: some View {
        VStack(spacing: 0) {
            Button { FTHaptic.tap(); toggle() } label: {
                HStack(spacing: 12) {
                    RmStaffFace(name: m.name, photo: m.photo)
                    VStack(alignment: .leading, spacing: 3) {
                        // 꼬리표가 많으면 다음 줄로 — 이름이 잘리지 않게
                        FTFlow(gap: 5, lineGap: 4) {
                            Text(m.name).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1)
                            if let exec = m.exec { RmStaffTag(exec, fg: .white, bg: .ftInk) }
                            if m.root { RmStaffTag("최종 관리자", fg: .ftBlue, bg: .ftBlueSoft) } else if m.admin { RmStaffTag("어드민", fg: .ftBlue, bg: .ftBlueSoft) }
                            if let role = m.role { RmStaffTag(role) }
                            if m.id == model.me { RmStaffTag("나") }
                        }
                        Text("\(m.login) · 권한 \(m.root ? "전부" : "\(m.allowed)개")").ft(13, .regular, .ftHint, ls: 0).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    OfIcon("arrowDown", 16, .ftMute).rotationEffect(.degrees(open ? 180 : 0))
                }
                .padding(.horizontal, 16).padding(.vertical, 14)
            }
            .buttonStyle(FTRowPress()).accessibilityValue(open ? "펼침" : "접힘")
            if open { detail.padding(.horizontal, 16).padding(.bottom, 16).transition(.opacity.combined(with: .offset(y: -8))) }
        }
        .background(.white).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .onChange(of: open, initial: true) { chat = m.root || m.chat; calendar = m.root || m.calendar; admin = m.root || m.admin; armed = false }
    }
    private var detail: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !manageable {
                Text(m.root ? "최종 관리자는 늘 모든 권한이고 바꿀 수 없어요." : m.id == model.me ? "내 계정 권한은 최종 관리자가 바꿔요." : "최종 관리자만 바꿀 수 있어요.").ft(13, .regular, .ftHint, lh: 1.5).padding(.bottom, 12)
            }
            head("사내")
            VStack(spacing: 0) {
                perm("사내 채팅", "사내 채팅방 · 1:1 · 푸리링 정리", $chat)
                RmRule(inset: 16)
                perm("캘린더", "사내 캘린더 보기 · 일정 등록", $calendar)
                RmRule(inset: 16)
                perm("어드민", "회원 · 결제 · 정산 · 결제 링크까지 모두", $admin)
            }
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1))
            .disabled(!manageable).opacity(manageable ? 1 : 0.5)
            if model.isRoot {
                head("임원 직함").padding(.top, 14)
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(RmStaffModel.execs, id: \.self) { e in
                        RmChip(title: e, on: m.exec == e, off: .ftFill) {
                            let next = m.exec == e ? "" : e
                            Task { await model.run("staff_set_role", ["id": m.id, "exec_role": next], done: next.isEmpty ? "직함을 뺐어요" : "\(next)(으)로 정했어요") }
                        }
                    }
                }
                .disabled(model.busy)
            }
            if manageable {
                HStack(spacing: FT.buttonGap) {
                    FTButton(armed ? "한 번 더 누르면 빼요" : "사내에서 빼기", .secondary, enabled: !model.busy) {
                        guard armed else { withAnimation(.ftSnappy) { armed = true }; return }
                        armed = false
                        Task { await model.run("staff_remove", ["id": m.id], done: "사내에서 뺐어요") }
                    }
                    FTButton("권한 저장", enabled: changed && !model.busy) {
                        Task { await model.run("staff_set_perms", ["id": m.id, "perms": ["chat": chat, "calendar": calendar, "admin": admin]], done: "권한을 저장했어요") }
                    }
                }
                .padding(.top, 16)
            }
        }
    }
    private func head(_ text: String) -> some View { Text(text).ft(13, .semibold, .ftHint, ls: -0.2).padding(.bottom, 7) }
    private func perm(_ title: String, _ desc: String, _ on: Binding<Bool>) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).ft(15, .semibold, .ftInk, ls: -0.2)
                Text(desc).ft(12.5, .regular, .ftHint, ls: -0.2).lineLimit(1)
            }
            Spacer(minLength: 0)
            FTToggle(isOn: on).accessibilityLabel(title)
        }
        .padding(.horizontal, 16).frame(minHeight: 56)
    }
}

/// 회원 찾아 넣기 — 두 글자부터, 마지막에 쓴 것만
private struct RmStaffAdd: View {
    struct Found: Identifiable { let id, name, login: String; let role, photo: String?; var member: Bool }
    let model: RmStaffModel
    @State private var q = ""
    @State private var found: [Found]?
    @State private var searching = false
    var body: some View {
        FTSheet("사내 멤버 추가", desc: "프리티풀 회원을 찾아 사내에 넣어요", inset: 0) {
            VStack(spacing: 0) {
                FTSearchField("이름 · 이메일 · 전화번호", text: $q, autofocus: true).padding(.horizontal, 20)
                if searching, found == nil { ProgressView().padding(.vertical, 40) }
                else if let found {
                    if found.isEmpty { Text("찾는 회원이 없어요").ft(14.5, .regular, .ftHint).padding(.vertical, 40) }
                    LazyVStack(spacing: 0) { ForEach(found) { row($0) } }.padding(.top, 10).opacity(searching ? 0.5 : 1)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 320, alignment: .top)
        }
        .task(id: q) {
            let term = q.trimmingCharacters(in: .whitespacesAndNewlines)
            guard term.count >= 2 else { withAnimation(.ftSnappy) { found = nil }; searching = false; return }
            searching = true
            try? await Task.sleep(for: .milliseconds(280))
            guard !Task.isCancelled else { return }
            let r = await OfficeAPI.call("staff_search", ["q": term], timeout: 12)
            guard !Task.isCancelled, !r.cancelled else { return }
            searching = false
            guard let j = r.j else { ofToast(r.fail?.say("찾지 못했어요") ?? "찾지 못했어요", error: true); return }
            withAnimation(.ftSnappy) {
                found = j.users.arr.map { Found(id: $0.id.str, name: $0.name.str, login: $0.login.str, role: RmStaffModel.roles[$0.role.str], photo: $0.profile_image.text, member: $0.member.bool) }
            }
        }
    }
    private func row(_ u: Found) -> some View {
        HStack(spacing: 12) {
            RmStaffFace(name: u.name, photo: u.photo)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(u.name.ofNil ?? "이름 없음").ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1)
                    if let role = u.role { RmStaffTag(role) }
                }
                Text(u.login.ofNil ?? " ").ft(13, .regular, .ftHint, ls: 0).lineLimit(1)
            }
            Spacer(minLength: 0)
            if u.member { Text("사내 멤버").ft(13.5, .semibold, .ftHint, ls: -0.2).transition(.opacity) }
            else { FTPill(title: "넣기", height: 38) { FTHaptic.tap(); add(u) }.disabled(model.busy).transition(.opacity) }
        }
        .padding(.horizontal, 20).frame(height: 66)
    }
    private func add(_ u: Found) {
        Task {
            guard await model.run("staff_add", ["user_id": u.id], done: "\(u.name.ofNil ?? "회원")님을 사내에 넣었어요"), let i = found?.firstIndex(where: { $0.id == u.id }) else { return }
            withAnimation(.ftSnappy) { found?[i].member = true }
        }
    }
}
