import SwiftUI

/// 목록 한 줄 — 위: 이름 · 단계 · 새 메시지 N … 시각 / 아래: 내가 한 마지막 말(굵게) · 상대가 한 마지막 말
struct ChatListRow: View {
    let room: ChatRoom
    var typing = false
    var pinned = false
    var term = ""
    var hit: ChatSearch.Hit?

    private var unread: Bool { room.unread > 0 }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ChatAvatar(src: room.image)
            VStack(alignment: .leading, spacing: 0) {
                head
                if let hit { found(hit) } else { talk }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 20)
        .padding(.trailing, 42)
        .padding(.vertical, 18)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("대화방 열기")
    }

    /// 아주 좁은 화면(화면 확대를 켠 작은 아이폰)에서는 단계가 비켜 이름이 사라지지 않게
    private var head: some View {
        ViewThatFits(in: .horizontal) { head(room.stage); head(nil) }
            .frame(minHeight: 23)
            .animation(.ftSnappy, value: room.unread)
    }
    private func head(_ stage: String?) -> some View {
        HStack(spacing: 6) {
            Text(ChatMark.text(room.name, term, size: 16, base: .bold)).ft(16, .bold).lineLimit(1).frame(idealWidth: 46).layoutPriority(-1)
            if room.muted { FTIcon("icon-chat-kr-bell-off", 15, .ftMute).accessibilityLabel("알림 꺼짐") }
            if let stage {
                let tone = ChatStage.colors(stage)
                Text(stage).ft(12, .semibold, tone.fg).lineLimit(1).fixedSize()
                    .padding(.horizontal, 6).padding(.vertical, 3)
                    .background(tone.bg, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            if unread {
                Rectangle().fill(Color.ftLine).frame(width: 1, height: 12)
                Text("새 메시지 \(room.unread)").ft(14, .semibold, .ftBlue).lineLimit(1).fixedSize().contentTransition(.numericText())
            }
            Spacer(minLength: 8)
            TimelineView(.periodic(from: .now, by: 30)) { _ in Text(ChatText.time(room.lastAt)).ft(13, .regular, .ftHint).lineLimit(1).fixedSize() }
            if pinned { Image("lu-Pin").resizable().scaledToFit().frame(width: 13, height: 13).foregroundStyle(Color.ftPrimary).accessibilityLabel("고정됨") }
        }
    }

    @ViewBuilder
    private var talk: some View {
        let mine = room.mine?.preview, theirs = room.theirs?.preview
        if let mine { Text(mine).ft(15, .bold, .ftInk, lh: 1.45).lineLimit(1).padding(.top, 6) }
        if typing {
            HStack(spacing: 8) {
                ChatDots().padding(.horizontal, 10).padding(.vertical, 7).background(Color(ft: 0xF2F3F5), in: Capsule())
                Text("입력 중").ft(13.5, .regular, .ftHint)
            }
            .padding(.top, mine == nil ? 6 : 4)
            .transition(.opacity)
        } else if let theirs {
            Text(theirs).ft(14.5, .regular, unread ? .ftInk2 : .ftSub, lh: 1.5).lineLimit(2).multilineTextAlignment(.leading).padding(.top, mine == nil ? 6 : 2)
        } else if mine == nil {
            Text(room.last?.preview ?? "아직 대화가 없어요").ft(14, .regular, .ftHint).lineLimit(1).padding(.top, 6)
        }
    }

    private func found(_ hit: ChatSearch.Hit) -> some View {
        var text = ChatMark.text(hit.snippet, term, size: 14.5, base: .regular)
        if hit.count > 1 {
            var more = AttributedString("  외 \(hit.count - 1)건")
            more.font = .ft(13)
            more.foregroundColor = .ftHint
            text += more
        }
        return Text(text).ft(14.5, .regular, .ftInk3, lh: 1.5).lineLimit(2).multilineTextAlignment(.leading).padding(.top, 6)
    }
}

/// 첫 로딩 뼈대
struct ChatListSkeleton: View {
    var body: some View {
        GeometryReader { box in
            VStack(spacing: 0) {
                ForEach(0..<5, id: \.self) { i in
                    HStack(spacing: 12) {
                        FTSkeleton(48, 48, radius: 20)
                        VStack(alignment: .leading, spacing: 8) {
                            FTSkeleton(96, 16, radius: 8)
                            FTSkeleton(max(60, (box.size.width - 170) * (0.6 + Double(i) * 0.1)), 12, radius: 6)
                        }
                        Spacer(minLength: 0)
                        FTSkeleton(40, 12, radius: 6)
                    }
                    .padding(.horizontal, 20).padding(.vertical, 16)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityLabel("채팅을 불러오는 중")
    }
}
