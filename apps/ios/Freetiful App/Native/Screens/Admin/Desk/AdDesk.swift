import SwiftUI

// 맥 어드민 = 웹 어드민 3.0(ad3.css)과 같은 판. 색 · 치수는 그 파일에서 그대로 옮긴 값이고, 재질 · 움직임만 맥의 것이다.
// 아이폰에서는 쓰지 않는다(AdLook.desk = false).

enum AdLook {
    #if targetEnvironment(macCatalyst)
    static let desk = true
    #else
    static let desk = false
    #endif
}

/// ad3.css 의 색
enum DA {
    static let bg = Color(ft: 0xF9F9FA)
    static let frame = Color(ft: 0xF1F1F4)
    static let line = Color(ft: 0xF3F3F6)
    static let hair = Color(ft: 0xF7F7F9)
    static let box = Color(ft: 0xEDEDF1)
    static let fill = Color(ft: 0xF2F2F5)
    static let press = Color(ft: 0xE9E9EE)
    static let on = Color(ft: 0xF1F1F3)
    static let ink = Color(ft: 0x2B2B33)
    static let dark = Color(ft: 0x33333D)
    static let text = Color(ft: 0x4E4E58)
    static let sub = Color(ft: 0x6B6B75)
    static let mute = Color(ft: 0x8B8B94)
    static let dis = Color(ft: 0xB0B0BA)
    static let off = Color(ft: 0xCFCFD6)
    static let ease = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.44)
}

/// 흑백아이콘(맥 그림 묶음 Mono.xcassets)
struct Mo: View {
    let name: String
    var size: CGFloat = 18
    var color: Color = DA.text
    init(_ name: String, _ size: CGFloat = 18, _ color: Color = DA.text) { self.name = name; self.size = size; self.color = color }
    var body: some View {
        Image("mo-" + name).resizable().renderingMode(.template).scaledToFit().frame(width: size, height: size).foregroundStyle(color).accessibilityHidden(true)
    }
    /// 아이폰 화면이 쓰는 아이콘 이름 → 같은 뜻의 흑백아이콘
    static func match(_ look: FTBarItem.Look) -> String? {
        switch look {
        case .text: nil
        case .icon(let n):
            switch n {
            case "ic-HeaderSearch", "of-search", "ic-Search": "search"
            case "ic-HeaderBell": "bell-stroke"
            case "lu-Share2": "share"
            case "ic-Plus", "of-plus", "chat-Plus", "ic-HeaderPlus": "plus"
            default: nil
            }
        case .symbol(let n): symbol(n)
        }
    }
    static func symbol(_ n: String) -> String? {
        switch n {
        case "plus": "plus"
        case "xmark": "x"
        case "ellipsis": "dots"
        case "magnifyingglass": "search"
        case "arrow.clockwise": "refresh"
        case "square.and.arrow.down": "download"
        case "square.and.arrow.up": "share"
        case "gearshape", "gearshape.fill": "setting"
        case "trash": "bin-line"
        case "pencil", "square.and.pencil": "line-pencil"
        case "doc.on.doc": "copy"
        case "slider.horizontal.3", "line.3.horizontal.decrease", "line.3.horizontal.decrease.circle": "filter"
        case "arrow.up": "arrow-up-2"
        case "arrow.down": "arrow-down-2"
        case "checkmark": "check-large"
        case "calendar": "calendar-line-stroke"
        case "arrow.up.right.square", "safari": "open"
        case "bell", "bell.badge": "bell-stroke"
        case "person", "person.crop.circle": "user"
        case "link": "link"
        default: nil
        }
    }
}

// MARK: - 화면이 읽는 값

extension EnvironmentValues {
    /// 표 · 상세가 놓인 칸의 폭(칸을 접고 숫자를 두 줄로 바꾸는 기준)
    /// 어드민 화면 안인가(맥에서 공용 단추가 어드민 모양으로 바뀐다)
    @Entry var daIn = false
    @Entry var daWidth: CGFloat = 900
    /// 상세 판 안인가(묶음 사이에 금을 긋는다)
    @Entry var daDetail = false
}

// MARK: - 단추

/// 작은 단추(판 머리 · 줄 안) — ad3-hb
struct DAButton: View {
    enum Kind { case gray, dark, line, blue }
    let title: String
    var icon: String?
    var kind: Kind = .gray
    var small = false
    var busy = false
    /// 많은 줄에 되풀이되는 자리(표)는 유리를 겹겹이 쌓지 않는다
    var flat = false
    let action: () -> Void
    @State private var over = false
    init(_ title: String, icon: String? = nil, _ kind: Kind = .gray, small: Bool = false, busy: Bool = false, flat: Bool = false, action: @escaping () -> Void) {
        self.title = title; self.icon = icon; self.kind = kind; self.small = small; self.busy = busy; self.flat = flat; self.action = action
    }
    private var ink: Color { switch kind { case .dark: .white; case .blue: .ftBlueDeep; default: DA.text } }
    private var back: Color {
        switch kind {
        case .gray: over ? DA.press : DA.fill
        case .dark: over ? Color(ft: 0x24242C) : DA.dark
        case .line: over ? Color(ft: 0xFAFAFB) : .white
        case .blue: over ? Color(ft: 0xDCEBFE) : .ftBlueSoft
        }
    }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: small ? 8 : 9, style: .continuous)
        Button(action: action) {
            HStack(spacing: 5) {
                if let icon { Mo(icon, 15, ink) }
                if !title.isEmpty { Text(title).ft(small ? 12.5 : 13, .semibold, ink).lineLimit(1) }
            }
            .opacity(busy ? 0 : 1)
            .overlay { if busy { ProgressView().controlSize(.mini).tint(ink) } }
            .fixedSize()
            .padding(.horizontal, small ? 9 : 10).frame(height: small ? 28 : 32)
            .modifier(DAFace(shape: shape, back: back, line: kind == .line, flat: flat))
            .contentShape(shape)
        }
        .buttonStyle(DAPress()).disabled(busy)
        .onHover { over = $0 }
        .animation(.easeOut(duration: 0.15), value: over)
    }
}
/// 단추 바탕 — 유리(머리 · 막대) 또는 평평한 색(표 안)
struct DAFace<S: InsettableShape>: ViewModifier {
    let shape: S
    let back: Color
    var line = false
    var flat = false
    func body(content: Content) -> some View {
        if flat { content.background(back, in: shape).overlay { if line { shape.strokeBorder(DA.box, lineWidth: 1) } } }
        else { content.ftGlass(shape, tint: back.opacity(0.9), interactive: true).overlay { if line { shape.strokeBorder(DA.box, lineWidth: 1).allowsHitTesting(false) } } }
    }
}
struct DAPress: ButtonStyle {
    var scale: CGFloat = 0.97
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? scale : 1).animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// 네모 그림 단추 32 — ad3-ib
struct DAIcon: View {
    let icon: String
    let label: String
    var size: CGFloat = 18
    var badge = 0
    var enabled = true
    let action: () -> Void
    @State private var over = false
    init(_ icon: String, _ label: String, size: CGFloat = 18, badge: Int = 0, enabled: Bool = true, action: @escaping () -> Void) {
        self.icon = icon; self.label = label; self.size = size; self.badge = badge; self.enabled = enabled; self.action = action
    }
    var body: some View {
        Button(action: action) { DAIconFace(icon: icon, size: size, badge: badge, over: over) }
            .buttonStyle(DAPress(scale: 0.94)).disabled(!enabled).opacity(enabled ? 1 : 0.3)
            .onHover { over = $0 && enabled }
            .animation(.easeOut(duration: 0.15), value: over)
            .help(label).accessibilityLabel(badge > 0 ? "\(label) \(badge)개" : label)
    }
}
struct DAIconFace: View {
    let icon: String
    var size: CGFloat = 18
    var badge = 0
    var over = false
    var body: some View {
        Mo(icon, size, over ? DA.ink : DA.text).frame(width: 32, height: 32)
            .background(DA.ink.opacity(over ? 0.06 : 0), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)").ft(10, .bold, .white).monospacedDigit().padding(.horizontal, 4).frame(minWidth: 15, minHeight: 15)
                        .background(Color(ft: 0xE5484D), in: Capsule()).fixedSize().offset(x: 3, y: -1)
                }
            }
            .contentShape(Rectangle())
    }
}

/// 머리 · 상세의 단추 하나(FTBarItem) — 메뉴면 시스템 메뉴로 뜬다
struct DABarButton: View {
    let item: FTBarItem
    /// 상세 판 머리는 그림만, 판 머리는 글까지
    var plain = false
    private let fresh = FTFresh()
    @State private var over = false
    private var icon: String? { Mo.match(item.look) }
    var body: some View {
        Group {
            if item.menu.isEmpty {
                if plain, let icon { DAIcon(icon, item.label, enabled: item.enabled, action: item.action) }
                else { DAButton(text, icon: icon, item.strong ? .dark : .gray, flat: !item.enabled, action: item.action).disabled(!item.enabled).compositingGroup().opacity(item.enabled ? 1 : 0.45) }
            } else {
                Menu { FTMenuRows(item.menu) } label: { DAIconFace(icon: icon ?? "dots", over: over) }
                    .buttonStyle(.plain).menuIndicator(.hidden).onHover { over = $0 }.help(item.label)
            }
        }
        .accessibilityLabel(item.label)
    }
    private var text: String { if case .text(let t) = item.look { t } else { item.label } }
}
struct FTMenuRows: View {
    let items: [FTMenuItem]
    init(_ items: [FTMenuItem]) { self.items = items }
    var body: some View {
        ForEach(FTSlot.all(items)) { slot in
            let m = slot.item
            if m.separated { Divider() }
            Button(role: m.danger ? .destructive : nil, action: m.action) {
                if m.on { Label(m.title, systemImage: "checkmark") }
                else if let s = m.symbol, let mono = Mo.symbol(s) { Label(m.title, image: "mo-" + mono) }
                else if let s = m.symbol { Label(m.title, systemImage: s) } else { Text(m.title) }
            }
        }
    }
}

// MARK: - 글 · 칸

/// 첫 글(14) — ad3-c1
struct DA1: View {
    let text: String
    var bold = false
    var color: Color = DA.ink
    init(_ text: String, bold: Bool = false, color: Color = DA.ink) { self.text = text; self.bold = bold; self.color = color }
    @Environment(\.daOff) private var off
    var body: some View { Text(text).ft(14, bold ? .semibold : .medium, off && color == DA.ink ? DA.dis : color).lineLimit(1).truncationMode(.tail).frame(minHeight: 20) }
}
extension EnvironmentValues {
    /// 흐린 줄(웹 tr[data-off]) — 기본 색의 글만 옅어지고 이름표 · 날짜는 그대로
    @Entry var daOff = false
}
/// 둘째 글(12.5) — ad3-c2
struct DA2: View {
    let text: String
    var color: Color = DA.mute
    init(_ text: String, color: Color = DA.mute) { self.text = text; self.color = color }
    @Environment(\.daOff) private var off
    var body: some View { Text(text).ft(12.5, .regular, off && color == DA.mute ? DA.dis : color).lineLimit(1).truncationMode(.tail).frame(minHeight: 18) }
}
/// 두 줄 칸
struct DATwo: View {
    let a: String
    let b: String?
    var bold = false
    var align: HorizontalAlignment = .leading
    var tone: Color = DA.ink
    init(_ a: String, _ b: String? = nil, bold: Bool = false, align: HorizontalAlignment = .leading, tone: Color = DA.ink) { self.a = a; self.b = b; self.bold = bold; self.align = align; self.tone = tone }
    var body: some View { VStack(alignment: align, spacing: 1) { DA1(a, bold: bold, color: tone).monospacedDigit(); if let b, !b.isEmpty { DA2(b).monospacedDigit() } } }
}
/// 전화번호 — 누르면 전화(파랑)
struct DATel: View {
    let phone: String?
    var size: CGFloat = 14
    init(_ phone: String?, size: CGFloat = 14) { self.phone = phone; self.size = size }
    var body: some View {
        if let phone, !FTPhone.digits(phone).isEmpty {
            Button { FTNav.shared.openExternal("tel:" + FTPhone.digits(phone)) } label: { Text(AdText.phone(phone)).ft(size, .medium, .ftBlue).monospacedDigit().lineLimit(1) }
                .buttonStyle(.plain).contextMenu { Button("번호 복사", systemImage: "doc.on.doc") { UIPasteboard.general.string = AdText.phone(phone); FTToast.show("복사했어요") } }
        } else { Text("—").ft(size, .medium, DA.dis) }
    }
}
/// 사진 36 + 두 줄
struct DAWho: View {
    let photo: String?
    let name: String
    let sub: String?
    var tags: [AdTag] = []
    var bold = false
    var size: CGFloat = 36
    init(_ name: String, _ sub: String? = nil, photo: String?, tags: [AdTag] = [], bold: Bool = false, size: CGFloat = 36) { self.name = name; self.sub = sub; self.photo = photo; self.tags = tags; self.bold = bold; self.size = size }
    var body: some View {
        HStack(spacing: 11) {
            DAAvatar(photo, name, size)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) { DA1(name, bold: bold); ForEach(Array(tags.enumerated()), id: \.offset) { _, t in t.small() } }
                if let sub, !sub.isEmpty { DA2(sub) }
            }
        }
    }
}
struct DAAvatar: View {
    let url: String?
    let name: String
    let size: CGFloat
    init(_ url: String?, _ name: String, _ size: CGFloat = 36) { self.url = url; self.name = name; self.size = size }
    var body: some View {
        if let url, !url.isEmpty { FTAvatar(url, seed: name, size: size) } else {
            Text(String(name.trimmingCharacters(in: .whitespaces).prefix(1))).ft(size * 0.36, .semibold, DA.mute).frame(width: size, height: size).background(DA.fill, in: Circle())
        }
    }
}
/// 사회자(굵게) / 고객 · 전화 — PartyCell
struct DAParty: View {
    let pro: String?
    let customer: String?
    let phone: String?
    var narrow: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            DA1(pro ?? "—", bold: true)
            HStack(spacing: 0) {
                DA2("고객 \(customer ?? "—")" + (phone == nil ? "" : " · ")).fixedSize()
                if phone != nil { DATel(phone, size: 12.5) }
            }
            if let narrow { DA2(narrow) }
        }
    }
}
/// D-day 글자
struct DADday: View {
    let date: String?
    var body: some View {
        if let date, let left = AdText.days(from: AdText.ymd(), to: date) {
            Text(left < 0 ? "끝남" : left == 0 ? "오늘" : "D-\(left)").ft(12.5, left < 0 ? .medium : .semibold, left < 0 ? DA.dis : left == 0 ? Color(ft: 0xE5484D) : .ftBlue).monospacedDigit()
        }
    }
}
/// 종류 · 행사 이름 / 일시 · D-day · 장소 — EventCell
struct DAEvent: View {
    let ev: AdEvent
    var body: some View {
        let when = ev.when ?? ""
        if (ev.title ?? "").isEmpty, when.isEmpty, (ev.place ?? "").isEmpty { DA2("행사 정보 없음") } else {
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    if let kind = ev.kind, !kind.isEmpty { AdTag(kind, .blue).small() }
                    DA1(ev.title ?? "이름 없는 행사")
                }
                HStack(spacing: 5) {
                    if !when.isEmpty { DA2(when).monospacedDigit().fixedSize() }
                    DADday(date: ev.date).fixedSize()
                    if let place = ev.place, !place.isEmpty { DA2(when.isEmpty ? place : "· " + place) }
                }
            }
            .help([ev.title, when, ev.place].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
        }
    }
}

/// 숫자들 — 박스 없이 옆으로 흐르고, 좁으면 두 칸씩
struct DAFlow: Layout {
    var gap = CGSize(width: 34, height: 14)
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(b.width, subviews).at) { v.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) }
    }
    private func place(_ width: CGFloat, _ list: Subviews) -> (size: CGSize, at: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, high: CGFloat = 0, wide: CGFloat = 0, at: [CGPoint] = []
        for v in list {
            let s = v.sizeThatFits(.unspecified)
            if x > 0, x + s.width > width { x = 0; y += high + gap.height; high = 0 }
            at.append(CGPoint(x: x, y: y)); x += s.width + gap.width; high = max(high, s.height); wide = max(wide, x - gap.width)
        }
        return (CGSize(width: wide, height: y + high), at)
    }
}

/// 네모 체크 18 — ad3-cb
struct DACheck: View {
    var on: Bool
    var some = false
    var body: some View {
        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(on || some ? DA.dark : .white)
            .overlay { if !(on || some) { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color(ft: 0xD5D5DC), lineWidth: 1.5) } }
            .overlay { Mo(some && !on ? "minus" : "check-large", 13, .white).opacity(on || some ? 1 : 0).scaleEffect(on || some ? 1 : 0.5) }
            .frame(width: 18, height: 18).animation(.spring(response: 0.26, dampingFraction: 0.7), value: on)
    }
}

#if targetEnvironment(macCatalyst)
extension ContainerValues { @Entry var daJoin: EdgeInsets? }
#endif
extension View {
    /// 상세에서 제목 없는 묶음 — 위에 금을 긋지 않고 이 간격으로 앞의 것에 이어 붙인다(웹의 ad3-sec 가 아닌 것)
    @ViewBuilder func daJoin(top: CGFloat = 0, bottom: CGFloat = 18) -> some View {
        #if targetEnvironment(macCatalyst)
        containerValue(\.daJoin, EdgeInsets(top: top, leading: 0, bottom: bottom, trailing: 0))
        #else
        self
        #endif
    }
}
/// 상세 안의 묶음들 — 사이마다 가는 금(위아래 18)
struct DADetailStack<Content: View>: View {
    @ViewBuilder let content: () -> Content
    var body: some View {
        #if targetEnvironment(macCatalyst)
        Group(subviews: content()) { subs in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(subs.enumerated()), id: \.element.id) { i, sub in
                    let join = sub.containerValues.daJoin
                    if i > 0, join == nil { Rectangle().fill(DA.line).frame(height: 1) }
                    sub.padding(.top, i == 0 ? 6 : join?.top ?? 18).padding(.bottom, join?.bottom ?? 18).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        #else
        VStack(alignment: .leading, spacing: 28) { content() }
        #endif
    }
}
