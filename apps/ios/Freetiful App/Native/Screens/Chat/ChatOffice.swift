import Observation
import SwiftUI
import UIKit
import WebKit

/// 사내 멤버에게만 보이는 칸 — [채팅 | 사내 채팅 | 캘린더 | 워크스페이스]. 멤버 확인과 안 읽음 수만 여기서 맡고, 칸 속은 사내 묶음이 그린다
@MainActor
@Observable
final class ChatOffice {
    static let shared = ChatOffice()

    enum Section: String { case chat, office, schedule, workspace }
    struct Item: Identifiable, Equatable { let section: Section; let title: String; var badge = 0; var id: String { section.rawValue } }

    /// 사내 묶음이 칸 속 화면을 꽂는 자리 —  ChatOffice.content = { section, query in AnyView(…) }
    /// 비어 있으면 웹의 그 칸을 그대로 보여 준다
    static var content: ((_ section: Section, _ query: [String: String]) -> AnyView)?

    private(set) var me: J = .null
    var unread = 0
    var section: Section = .chat
    private(set) var query: [String: String] = [:]
    @ObservationIgnored private var userId = ""

    var isMember: Bool { me.isObject }
    private var root: Bool { me.is_root.bool }
    var canChat: Bool { root || me.perms.chat.bool }

    func items(chatUnread: Int) -> [Item] {
        guard isMember else { return [] }
        var list = [Item(section: .chat, title: "채팅", badge: chatUnread)]
        if canChat { list.append(Item(section: .office, title: "사내 채팅", badge: unread)) }
        if root || me.perms.calendar.bool { list.append(Item(section: .schedule, title: "캘린더")) }
        if root || me.exec_role.text != nil { list.append(Item(section: .workspace, title: "워크스페이스")) }
        return list.count > 1 ? list : []
    }

    /// 주소 ?office=chat|schedule|workspace
    func open(_ query: [String: String]) {
        self.query = query
        section = switch query["office"] { case "chat": .office; case "schedule": .schedule; case "workspace": .workspace; default: .chat }
    }
    func pick(_ next: Section) { query = [:]; section = next }

    func refresh() async {
        guard let user = FTSession.shared.user?.id else { reset(); return }
        if user != userId {
            // 막 켠 앱이면 주소로 고른 칸(?office=…)은 남긴다
            if !userId.isEmpty { reset() }
            userId = user
            if let hit = FTCache.shared.read("office.me", user: true) { me = hit.j }
        }
        // 못 받으면 마지막 값을 그대로 쓴다
        guard let j = try? await FTAPI.post("/office-chat", ["action": "office_me"], timeout: 10), j.ok.bool, user == FTSession.shared.user?.id else { return }
        me = j.member.bool ? j.me : .null
        if isMember { FTCache.shared.write("office.me", me, user: true) } else { FTCache.shared.remove("office.me", user: true); section = .chat }
        await refreshUnread()
    }
    func refreshUnread() async {
        guard isMember, canChat, let j = try? await FTAPI.post("/office-chat", ["action": "rooms"], timeout: 10), j.ok.bool else { return }
        unread = j.rooms.arr.reduce(0) { $0 + max(0, $1.unread.int) }
    }
    private func reset() { me = .null; unread = 0; section = .chat; userId = ""; query = [:] }
}

struct ChatSectionChips: View {
    let items: [ChatOffice.Item]
    @Binding var selection: ChatOffice.Section

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(items) { item in
                    let on = item.section == selection
                    Button {
                        guard !on else { return }
                        FTHaptic.select()
                        withAnimation(.ftSnappy) { selection = item.section }
                    } label: {
                        HStack(spacing: 6) {
                            Text(item.title).ft(16, on ? .bold : .semibold, on ? .white : .ftInk3, ls: -0.3)
                            if item.badge > 0 {
                                Text(item.badge > 999 ? "999+" : "\(item.badge)").ft(12.5, .bold, .white)
                                    .padding(.horizontal, 5.4).frame(minWidth: 21).frame(height: 21)
                                    .background(Color(ft: 0xF0573B), in: Capsule())
                                    .transition(.scale(scale: 0.6).combined(with: .opacity))
                            }
                        }
                        .fixedSize()   // 칸이 여럿이어도 글자를 줄이지 않고 옆으로 민다
                        .padding(.horizontal, 16).frame(height: 38)
                        .ftButtonGlass(on ? Color.ftInk : Color.ftFill, in: Capsule())
                    }
                    .buttonStyle(FTPress(scale: 0.96))
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .accessibilityValue(item.badge > 0 ? "안 읽음 \(item.badge)개" : "")
                }
            }
            .ftGlassGroup(4)
            .padding(.horizontal, FT.gutter)
            .animation(.ftSnappy, value: items)
        }
        .ftChipScroll()
    }
}

/// 사내 칸 — 꽂힌 화면이 없으면 웹의 그 칸. 웹 안에서 '채팅' 칩을 누르면 네이티브 목록으로 돌아온다
struct ChatOfficePane: View {
    let section: ChatOffice.Section
    let query: [String: String]

    var body: some View {
        if let make = ChatOffice.content { make(section, query) } else { Web(section: section, query: query).ignoresSafeArea().id(section) }
    }

    private struct Web: UIViewControllerRepresentable {
        let section: ChatOffice.Section
        let query: [String: String]
        func makeCoordinator() -> Watcher { Watcher() }
        func makeUIViewController(context: Context) -> FTWebController {
            var values = query
            values["office"] = section == .office ? "chat" : section.rawValue
            let web = FTWebController(path: FTRoutes.path("/chat", values), isTabRoot: true)
            context.coordinator.watch(web)
            return web
        }
        func updateUIViewController(_ c: FTWebController, context: Context) {}
    }

    @MainActor
    final class Watcher {
        private var token: NSKeyValueObservation?
        func watch(_ web: FTWebController) {
            DispatchQueue.main.async { [weak self, weak web] in
                guard let view = web?.view.subviews.compactMap({ $0 as? WKWebView }).first else { return }
                self?.token = view.observe(\.url, options: [.new]) { view, _ in
                    MainActor.assumeIsolated {
                        guard let url = view.url, url.path == "/chat" else { return }
                        let office = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "office" }?.value
                        if office == nil { withAnimation(.ftSnappy) { ChatOffice.shared.pick(.chat) } }
                    }
                }
            }
        }
    }
}
