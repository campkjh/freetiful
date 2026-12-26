import SwiftUI

/// 오간 말 하나(GET /admin/chat-connections/:id/messages)
struct DealMessage: Identifiable {
    let id: String
    let fromPro: Bool
    let type: String
    let content: String?
    let fileName: String?
    let at: Date
    init?(_ j: J) {
        guard let id = j.id.text, let at = j.createdAt.date else { return nil }
        self.id = id; self.at = at; fromPro = j.fromPro.bool; type = j.type.text ?? "text"; content = j.content.s; fileName = j.fileName.text
    }
    /// 사진 주소가 온전할 때만 사진으로
    var photo: String? { type == "image" ? content.flatMap { $0.range(of: "^((https?:)?//|/)", options: .regularExpression) != nil ? $0 : nil } : nil }
}

/// 대화 — 누구와 누구 · 어떤 행사 · 답장 속도 · 견적 · 결제, 그리고 오간 말 전부(읽기만)
struct ChatDetail: View {
    let id: String
    let list: AdList<DealChat>
    @Environment(\.ftNav) private var nav
    @State private var messages: [DealMessage]?
    @State private var names: (customer: String?, pro: String?) = (nil, nil)
    @State private var error: String?

    private var customer: String { list[id]?.user ?? names.customer ?? "고객" }
    private var pro: String { list[id]?.pro ?? names.pro ?? "사회자" }

    var body: some View {
        let r = list[id]
        if let r, r.userId != nil || r.proId != nil {
            AdDetail("대화") { content(r) } foot: {
                if let id = r.proId { FTButton("사회자 보기", r.userId == nil ? .primary : .secondary) { nav.push("/admin/pros?open=\(DealText.q(id))") } }
                if let id = r.userId { FTButton("고객 보기") { nav.push("/admin/users?open=\(DealText.q(id))") } }
            }
            .task(id: id) { await load() }
        } else {
            // 목록 첫 쪽에 없는 방을 링크로 바로 연 때 — 대화만
            AdDetail("대화") { content(r) }.task(id: id) { await load() }
        }
    }

    @ViewBuilder private func content(_ r: DealChat?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                Text(customer).ft(22, .bold, .ftInk)
                Image(systemName: "arrow.left.arrow.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ftMute).accessibilityLabel("와")
                Text(pro).ft(22, .bold, .ftInk)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            if let r {
                let event = [r.eventWhen.isEmpty ? nil : r.eventWhen, r.kind, r.place].compactMap { $0 }.joined(separator: " · ")
                if !event.isEmpty { Text(event).ft(14, .medium, .ftSub, lh: 1.43) }
            }
        }
        if let r {
            VStack(spacing: 0) {
                AdInfo([.init("문의", r.kindTag.text, tone: r.kindTag.tone)]).overlay(alignment: .trailing) { AdHelp(DealChat.kindHelp) }
                AdInfo([
                    r.contact.map { $0.contains("@") ? .init("고객 연락처", $0) : .phone("고객 연락처", $0) },
                    .init("들어온 곳", r.source), .init("요청한 때", AdText.time(r.askedAt)), .time("첫 답장", r.repliedAt),
                ])
                AdInfo([.init("답장 속도", r.response.text, tone: r.response.tone)]).overlay(alignment: .trailing) { AdHelp(DealChat.gradeHelp) }
                AdInfo([
                    .init("견적", r.quoteName.map { [$0, r.quoteAmount > 0 ? AdText.won(r.quoteAmount) : nil].compactMap { $0 }.joined(separator: " · ") }),
                    r.paid ? .init("결제", "결제 완료 — 결제 보기") { nav.push("/admin/payments?q=\(DealText.q(r.user))") } : nil,
                ])
            }
        }
        AdSec("대화", count: messages.map { $0.count.comma }) {
            if let messages { DealChatLog(messages: messages, customer: customer, pro: pro) }
            else if let error {
                FTEmpty(error, button: "다시 시도", paper: 0) { Task { await load() } }.padding(.vertical, 24)
            } else { DealChatSkeleton() }
        }
    }

    private func load() async {
        error = nil
        do {
            let j = try await AdAPI.get("/chat-connections/\(FTRoutes.escape(id))/messages")
            names = (j.customerName.text, j.proName.text)
            messages = j.messages.arr.compactMap(DealMessage.init)
        } catch { if messages == nil, let text = DealText.load(error, "대화를") { self.error = text } }
    }
}

// MARK: - 대화 그리기(앱 채팅방과 같은 말풍선)

/// 사회자 말 = 오른쪽 파랑, 고객 말 = 왼쪽 회색 + 묶음 첫 줄에 사진. 3분 안에 이어 보낸 말은 한 묶음(꼬리는 마지막에만),
/// 시각은 같은 분의 마지막 줄에만, 하루 바뀌면 날짜 줄
struct DealChatLog: View {
    let messages: [DealMessage]
    let customer: String
    let pro: String

    private struct Line: Identifiable {
        let m: DealMessage
        let newDay: Bool, start: Bool, tail: Bool, time: Bool
        var id: String { m.id }
    }
    private static let kinds = ["image": "사진", "video": "동영상", "file": "파일", "audio": "음성", "voice": "음성", "location": "위치"]

    private var lines: [Line] {
        messages.enumerated().map { i, m in
            let prev = i > 0 ? messages[i - 1] : nil, next = i + 1 < messages.count ? messages[i + 1] : nil
            func same(_ x: DealMessage?) -> DealMessage? { x.flatMap { $0.type != "system" && $0.fromPro == m.fromPro ? $0 : nil } }
            func day(_ x: DealMessage) -> String { AdText.ymd(x.at) }
            func minute(_ x: DealMessage) -> String { FTDate.text(x.at, "yyyy-MM-dd HH:mm") }
            let newDay = prev.map { day($0) != day(m) } ?? true
            let start = newDay || same(prev).map { m.at.timeIntervalSince($0.at) > 180 } ?? true
            let end = same(next).map { day($0) != day(m) || $0.at.timeIntervalSince(m.at) > 180 } ?? true
            return Line(m: m, newDay: newDay, start: start, tail: end && m.photo == nil && m.type != "video", time: same(next).map { minute($0) != minute(m) } ?? true)
        }
    }

    var body: some View {
        if messages.isEmpty { FTEmpty("아직 오간 대화가 없어요").padding(.vertical, 28) } else {
            LazyVStack(spacing: 0) {
                ForEach(lines) { line in
                    if line.newDay {
                        Text(FTDate.text(line.m.at, "yyyy년 M월 d일")).ft(13, .medium, .ftHint).frame(maxWidth: .infinity).padding(.top, 18).padding(.bottom, 8)
                    }
                    if line.m.type == "system" {
                        Text(line.m.content ?? "").ft(13, .medium, .ftSub, lh: 1.5).multilineTextAlignment(.center)
                            .padding(.horizontal, 14).padding(.vertical, 8).background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                    } else { bubble(line) }
                }
            }
        }
    }

    private func bubble(_ line: Line) -> some View {
        let mine = line.m.fromPro
        return VStack(alignment: mine ? .trailing : .leading, spacing: 4) {
            // 관리자는 두 사람을 다 보므로 묶음 첫 줄 위에 보낸 사람 이름
            if line.start { Text(mine ? pro : customer).ft(13, .semibold, .ftSub).padding(.leading, mine ? 0 : 48) }
            HStack(alignment: .bottom, spacing: 6) {
                if mine { Spacer(minLength: 44); if line.time { clock(line.m) } }
                else {
                    Group { if line.start { Image(uiImage: ChatFace.blank).resizable().clipShape(Circle()).frame(width: 40, height: 40).accessibilityHidden(true) } else { Color.clear.frame(width: 40, height: 1) } }
                        .frame(maxHeight: .infinity, alignment: .top).padding(.trailing, 2)
                }
                talk(line)
                if !mine { if line.time { clock(line.m) }; Spacer(minLength: 24) }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: mine ? .trailing : .leading)
        .padding(.top, line.start ? 12 : 4)
        .padding(.trailing, mine ? 6 : 0)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func talk(_ line: Line) -> some View {
        let m = line.m, mine = m.fromPro
        if let src = m.photo {
            Button { FTPhotoViewer.show([src]) } label: {
                FTImage(src, side: 280).frame(width: 200, height: 240).clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            }
            .buttonStyle(.plain).accessibilityLabel("보낸 사진")
        } else {
            Group {
                if m.type == "text" { Text(m.content ?? "").ft(16, .regular, mine ? .white : .ftInk, lh: 1.4) }
                else { Text([Self.kinds[m.type] ?? m.type, m.fileName].compactMap { $0 }.joined(separator: " ")).ft(16, .bold, mine ? .white : .ftInk, lh: 1.4) }
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 14).padding(.vertical, 9)
            .frame(minHeight: 40)
            .background(DealBubble(mine: mine, tail: line.tail).fill(mine ? Color.ftPrimary : Color(ft: 0xF2F3F5)))
            .contentShape(.contextMenuPreview, DealBubble(mine: mine, tail: line.tail))
            .contextMenu { if m.type == "text", let text = m.content { Button("복사", systemImage: "doc.on.doc") { DealText.copy(text, "복사했어요") } } }
        }
    }
    private func clock(_ m: DealMessage) -> some View { Text(FTDate.text(m.at, "a h:mm")).ft(11, .medium, .ftHint).fixedSize().padding(.bottom, 2) }
}

/// 앱 채팅방 말풍선 윤곽을 그대로 빌려 온 모양
struct DealBubble: Shape {
    let mine: Bool
    let tail: Bool
    func path(in r: CGRect) -> Path { Path(ChatBubblePath.make(r.size, mine: mine, tail: tail).cgPath) }
}

private struct DealChatSkeleton: View {
    var body: some View {
        VStack(spacing: 14) {
            ForEach(Array([210, 150, 236, 130, 190].enumerated()), id: \.offset) { i, w in
                FTSkeleton(CGFloat(w), 42, radius: 20).frame(maxWidth: .infinity, alignment: i % 2 == 1 ? .trailing : .leading)
            }
        }
        .padding(.top, 8).accessibilityLabel("대화를 불러오는 중")
    }
}
