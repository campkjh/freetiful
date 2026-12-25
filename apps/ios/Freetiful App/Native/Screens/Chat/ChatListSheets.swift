import SwiftUI

/// 읽음 표시 없이 마지막 글만 보는 시트
struct ChatPeekSheet: View {
    let room: ChatRoom
    @Environment(\.ftDismissSheet) private var dismiss

    var body: some View {
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    ChatAvatar(src: room.image, size: 40)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(room.role) \(room.name)님").ft(19, .bold, ls: -0.3).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 4) {
                            FTIcon("lu-EyeOff", 11, Color(ft: 0xD97706))
                            Text("몰래 보기 · 읽음 표시 안 됨").ft(11, .bold, Color(ft: 0xD97706))
                        }
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Color(ft: 0xFFFBEB), in: Capsule())
                    }
                }
                if let last = room.last {
                    Text(last.preview).ft(14, .regular, Color(ft: 0x2B313D), lh: 1.5)
                        .padding(.horizontal, 16).padding(.vertical, 8)
                        .background(Color(ft: 0xF2F3F5), in: UnevenRoundedRectangle(topLeadingRadius: 18, bottomLeadingRadius: 6, bottomTrailingRadius: 18, topTrailingRadius: 18, style: .continuous))
                        .padding(.trailing, 48)
                        .padding(.top, 20)
                }
                Text("읽음 표시 없이 메시지를 확인할 수 있습니다").ft(16, .regular, .ftSub, lh: 1.55).padding(.top, 12)
            }
        } footer: { FTButton("닫기", .secondary) { dismiss() } }
    }
}

struct ChatDeleteSheet: View {
    let room: ChatRoom
    @Environment(\.ftDismissSheet) private var dismiss
    @State private var busy = false

    var body: some View {
        FTSheet("채팅방 삭제", desc: "\(room.name)님과의 채팅방을 삭제할까요?") {
            Text("삭제하면 내 채팅 목록에서만 사라지고 상대방의 채팅방은 유지됩니다.").ft(13, .regular, .ftHint, lh: 1.55).padding(.top, -8)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary, enabled: !busy) { dismiss() }
                FTButton("삭제하기", loading: busy) { run() }
            }
        }
        .interactiveDismissDisabled(busy)
    }
    private func run() {
        busy = true
        Task {
            do {
                try await ChatStore.shared.delete(room.id)
                FTHaptic.success()
                // 두 칸이면 오른쪽에 열려 있던 그 방도 닫는다
                if ChatStore.shared.openId == room.id { FTNav.shared.root?.tabs.page?.clearDetail() }
            } catch {
                if error.ftMessage != nil { FTToast.show("채팅방 삭제에 실패했습니다. 잠시 후 다시 시도해주세요.", error: true) }
                await ChatStore.shared.loadRooms(force: true)
            }
            dismiss()
        }
    }
}
