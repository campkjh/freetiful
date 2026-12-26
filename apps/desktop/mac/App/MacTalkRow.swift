import SwiftUI

/// 톡방 목록 한 줄(맥 · 280 칸) — 사진 44 · 이름 15 · 마지막 글 한 줄. 고른 줄은 둥근 회색
struct MacRoomRow: View {
    let room: OtRoom
    let on: Bool
    @State private var over = false
    var body: some View {
        HStack(spacing: 11) {
            OtRoomFace(room, 44)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Text(room.title).ft(14.5, .bold, .ftInk, ls: -0.2).lineLimit(1)
                    if let n = room.countLabel { Text("\(n)").ft(13, .regular, Color(uiColor: OtColor.ink3)).fixedSize() }
                    if room.isMemo { Text("나").ft(10.5, .bold, .white).frame(width: 18, height: 18).background(Color(ft: 0x333D4B), in: RoundedRectangle(cornerRadius: 6, style: .continuous)) }
                    if room.favorite { OfIcon("star", 13, .ftBlue).transition(.scale.combined(with: .opacity)) }
                    if room.muted { OfIcon("alarmOff", 12, Color(uiColor: OtColor.ink4)).transition(.scale.combined(with: .opacity)) }
                    Spacer(minLength: 6)
                    Text(room.last.flatMap { OtFormat.date($0.at) }.map { OtFormat.listTime($0) } ?? "").ft(11.5, .regular, Color(uiColor: OtColor.ink4)).fixedSize()
                }
                HStack(spacing: 4) {
                    Text(OtRoomRow(room: room).preview.replacingOccurrences(of: "\n", with: " ")).ft(13, .regular, Color(ft: 0x4E5968)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                    if room.unread > 0 {
                        if room.mentionUnread > 0 { Text("@").ft(12, .bold, .white).frame(width: 19, height: 19).background(Color(uiColor: OtColor.blue), in: Circle()) }
                        Text(room.unread > 300 ? "300+" : "\(room.unread)").ft(11.5, .bold, .white).contentTransition(.numericText()).padding(.horizontal, 6).frame(minWidth: 19, minHeight: 19)
                            .background(Color(uiColor: room.muted ? OtColor.ink4 : OtColor.red), in: Capsule()).fixedSize().transition(.scale(scale: 0.5).combined(with: .opacity))
                    }
                }
                .frame(height: 20)
            }
        }
        .padding(.leading, 12).padding(.trailing, 10).frame(height: 66)
        .background(on ? Color(ft: 0xEDEFF2) : over ? Color(ft: 0xF7F8F9) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 8).contentShape(Rectangle()).onHover { over = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(room.title), \(OtRoomRow(room: room).preview)" + (room.unread > 0 ? ", 안 읽음 \(room.unread)개" : ""))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
