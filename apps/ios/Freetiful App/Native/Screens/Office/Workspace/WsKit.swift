import SwiftUI

/// 상태 알약(글이 길면 120 에서 줄인다)
struct WsStatus: View {
    let text: String?
    var body: some View {
        if let t = text?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            let tone = WsText.tone(t)
            Text(Self.fit(t)).ft(12.5, .bold, tone.fg, ls: -0.2).lineLimit(1).fixedSize()
                .padding(.horizontal, 9).frame(height: 24).background(tone.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityLabel(t)
        }
    }
    private static let font = UIFont.ft(12.5, .bold)
    private static func fit(_ t: String) -> String {
        func wide(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }
        guard wide(t) > 102 else { return t }
        var s = t
        while s.count > 1, wide(s + "…") > 102 { s.removeLast() }
        return s + "…"
    }
}

/// 섹션 — 제목 17/700 + 파란 작은 글 + 오른쪽 단추
struct WsSection<Content: View>: View {
    let title: String
    var sub: String?
    var more: (title: String, action: () -> Void)?
    @ViewBuilder let content: () -> Content
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title).ft(17, .bold, .ftInk, ls: -0.3)
                if let sub { Text(sub).ft(15, .bold, .ftPrimary, ls: -0.3) }
                Spacer(minLength: 8)
                if let more {
                    Button { FTHaptic.tap(); more.action() } label: { Text(more.title).ft(14, .semibold, .ftHint, ls: -0.2).frame(height: 32).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.95))
                }
            }
            .padding(.horizontal, 2)
            content()
        }
        .padding(.top, 28)
        .ftRise()
    }
}

/// 목록 줄 — 앞 그림 · 제목 두 줄 · 작은 글 · 뒤
struct WsLine<Lead: View, Sub: View, Tail: View>: View {
    let title: String
    var divider = true
    let action: () -> Void
    @ViewBuilder let lead: () -> Lead
    @ViewBuilder let sub: () -> Sub
    @ViewBuilder let tail: () -> Tail
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: 12) {
                lead()
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).ft(15.5, .semibold, .ftInk, lh: 1.35, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                    sub().lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                tail()
            }
            .padding(.vertical, 13).padding(.horizontal, 2)
        }
        .buttonStyle(FTRowPress())
        .overlay(alignment: .top) { if divider { Color(ft: 0xEEF0F3).frame(height: 1) } }
    }
}

/// 날짜 칸(12.24 / 수) — 지난 일 빨강 · 오늘 파랑
struct WsDateBox: View {
    let day: CalDay?
    var late = false
    var body: some View {
        let today = day == .today
        let fg: Color = late ? .ftRed : today ? .ftPrimary : .ftInk, bg: Color = late ? .ftRedSoft : today ? Color(ft: 0xEDF4FF) : .ftFill
        VStack(spacing: 2) {
            if let day {
                Text(day.dot).ft(16, .bold, fg, ls: -0.4)
                Text(CalDate.dow[day.dow]).ft(11.5, .semibold, late || today ? fg : .ftHint)
            } else { OfIcon("memo", 18, .ftHint) }
        }
        .frame(width: 46, height: 50).background(bg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 옅은 안내 한 줄(보기만 · 충돌)
struct WsNote: View {
    let icon: String
    let text: String
    var warn = false
    var body: some View {
        let fg = warn ? Color(ft: 0xE8830C) : Color.ftInk2
        HStack(alignment: .top, spacing: 8) {
            OfIcon(icon, 16, fg).padding(.top, 2)
            Text(text).ft(13.5, .regular, fg, lh: 1.5).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background(warn ? Color(ft: 0xE8830C, 0.12) : .ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// 네모 아이콘 칸(시트 · 연결)
struct WsBadge: View {
    let icon: String
    var fg: Color = .ftPrimary
    var bg: Color = Color(ft: 0xEDF4FF)
    var body: some View { OfIcon(icon, 20, fg).frame(width: 42, height: 42).background(bg, in: RoundedRectangle(cornerRadius: 13, style: .continuous)) }
}

/// 흰 카드(테두리 1 · r20)
extension View {
    func wsCard(_ radius: CGFloat = 20) -> some View {
        background(Color.white, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1))
    }
}

/// 못 불러왔을 때 — 말 한 줄 + 다시 불러오기
struct WsFailed: View {
    let text: String
    let retry: () -> Void
    var body: some View {
        VStack(spacing: 14) {
            Text(text).ft(15.5, .bold, .ftInk).multilineTextAlignment(.center)
            FTButton("다시 불러오기", .secondary, action: retry)
        }
        .padding(18).frame(maxWidth: .infinity).wsCard().ftRise()
    }
}

/// 작은 칩(높이 30) — 시트 탭 · 상태 거르기 · 직함
struct WsChip: View {
    let title: String
    var count: Int?
    var on = false
    var icon: String?
    /// 골랐을 때 글자 색(상태마다 다르다)
    var fg: Color = .ftPrimary
    var bg: Color = .ftFill
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.select(); withAnimation(.ftSnappy) { action() } } label: {
            HStack(spacing: 6) {
                if let icon { OfIcon(icon, 14, on ? fg : .ftInk2) }
                Text(title).ft(13.5, .semibold, on ? fg : .ftInk2, ls: -0.2)
                if let count { Text("\(count)").ft(13.5, .semibold, (on ? fg : .ftInk2).opacity(0.6), ls: -0.2) }
            }
            .lineLimit(1).padding(.horizontal, 12).frame(height: 30)
            .ftButtonGlass(on ? (fg == .ftPrimary ? Color(ft: 0xEDF4FF) : fg.opacity(0.12)) : bg, in: Capsule())
            .contentShape(Capsule())
        }
        .buttonStyle(FTPress(scale: 0.95)).fixedSize()
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 찾기 칸(높이 46 · r14)
struct WsSearch: View {
    let hint: String
    @Binding var text: String
    @FocusState private var typing: Bool
    var body: some View {
        HStack(spacing: 9) {
            OfIcon("search", 18, .ftHint)
            TextField("", text: $text, prompt: Text(hint).font(.ft(16)).foregroundStyle(Color.ftHint))
                .font(.ft(16)).foregroundStyle(Color.ftInk).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.search).focused($typing)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.ftMute).frame(width: 32, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(.plain).padding(.trailing, -8).accessibilityLabel("지우기").transition(.opacity)
            }
        }
        .padding(.horizontal, 13).frame(height: 46)
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .contentShape(Rectangle()).onTapGesture { typing = true }
        .animation(.easeOut(duration: 0.15), value: text.isEmpty)
    }
}
