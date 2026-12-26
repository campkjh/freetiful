import Observation
import SwiftUI

// 프로필 수정에서만 쓰는 모양 — 원라인 직원앱 '사규세팅' 과 같다(261226 사장 "원라인 사규 관리 디자인이랑 똑같이").
// 치수 · 색은 웹 my/pro-edit/_components/pro-edit.css 와 한 벌이다. 파트너스 신청(RegisterKit)과는 따로

enum PE {
    static let ground = Color(ft: 0xF4F6FA)
    static let icon = Color(ft: 0xA4ABBA)
    static let head: CGFloat = 56
    static let side: CGFloat = 20
    static let width: CGFloat = 760
}
extension Animation {
    /// 웹 cubic-bezier(.22, .8, .2, 1) — 머리 제목 ↔ 메뉴 · 밑줄
    static let peHead = Animation.timingCurve(0.22, 0.8, 0.2, 1, duration: 0.32)
}

/// 묶음 — 위 메뉴 카드 · 머리 밑줄 메뉴 · 본문이 같은 차례. 주소 끝 #pe-<이름>
enum ProEditPart: String, CaseIterable {
    case basic, visibility, intro, career, region, photo, lang, video, press, detail
    /// 본문 묶음의 이름표 — 메뉴 카드 · 밑줄 메뉴의 이름표(part 자신)와 달라야 그 묶음으로 간다
    var id: String { "pe-" + rawValue }
    /// 이름 · 카드 설명 · 카드 아이콘
    private var card: (String, String, String) {
        switch self {
        case .basic: ("기본 정보", "연락처·성별 바꾸기", "user")
        case .visibility: ("공개 설정", "프로필 숨기기", "eye")
        case .intro: ("한줄 소개", "한 문장으로 소개하기", "chat")
        case .career: ("경력", "경력 햇수 고르기", "medal")
        case .region: ("지역", "행사할 곳 고르기", "pin")
        case .photo: ("사진", "대표 사진 고르기", "picture")
        case .lang: ("언어", "진행 언어 고르기", "earth")
        case .video: ("영상", "행사 영상 넣기", "video")
        case .press: ("언론 기사", "기사 링크 넣기", "news")
        case .detail: ("상세설명", "자기소개 쓰기", "document")
        }
    }
    var label: String { card.0 }
    var desc: String { card.1 }
    var icon: String { "icon-line-" + card.2 }
}

/// 얼마나 내렸는지로 머리 모양 · 지금 묶음 · [맨 위로] 를 정한다. 화면은 바뀐 것만 다시 그린다
@MainActor
@Observable
final class ProEditGuide {
    private(set) var now = ProEditPart.basic
    /// 조금이라도 내렸나(머리가 유리로) · 메뉴 카드가 머리 뒤로 다 숨었나(제목 → 밑줄 메뉴) · [맨 위로] 를 보일 때
    private(set) var stuck = false
    private(set) var menu = false
    private(set) var away = false
    /// 열린 ⓘ 말풍선
    private(set) var tip: ProEditPart?

    /// 본문 안에서의 자리(내린 정도와 상관없다)
    @ObservationIgnored var tops: [ProEditPart: CGFloat] = [:]
    @ObservationIgnored var menuEnd: CGFloat = .infinity
    /// 글칸을 쓰는 동안은 착 붙지 않는다
    @ObservationIgnored var typing = false
    /// 메뉴를 눌러 가는 동안은 누른 묶음 그대로
    @ObservationIgnored private var going = Date.distantPast
    @ObservationIgnored private var last: CGFloat = 0
    @ObservationIgnored private var tipY: CGFloat = 0
    @ObservationIgnored private var tipAt = Date.distantPast
    @ObservationIgnored private var closed: (ProEditPart, Date)?

    func move(_ y: CGFloat, end: Bool) {
        set(\.stuck, y > 4)
        set(\.menu, y > 4 && menuEnd - y <= PE.head + 4)
        // 올릴 때만 — 내려가며 고치는 동안 줄 끝을 가리지 않게
        if y <= 480 { set(\.away, false); last = y } else if abs(y - last) >= 6 { set(\.away, y < last); last = y }
        if tip != nil, abs(y - tipY) > 3 { close() }
        guard Date() >= going else { return }
        set(\.now, end && y > 0 ? .detail : ProEditPart.allCases.last { (tops[$0] ?? .infinity) - y <= PE.head + 72 } ?? .basic)
    }
    func go(_ part: ProEditPart, hold: Double) { going = Date().addingTimeInterval(hold); set(\.now, part); close() }
    var isGoing: Bool { Date() < going }
    private func set<V: Equatable>(_ path: ReferenceWritableKeyPath<ProEditGuide, V>, _ value: V) { if self[keyPath: path] != value { self[keyPath: path] = value } }

    // 말풍선 — 다시 누르거나, 다른 곳을 누르거나, 넘기면 닫힌다
    func toggle(_ part: ProEditPart) {
        if tip == part { close(); return }
        if let closed, closed.0 == part, Date().timeIntervalSince(closed.1) < 0.2 { return }   // 같은 누름이 방금 닫았다
        tipY = last; tipAt = Date()
        withAnimation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.18)) { tip = part }
    }
    func close() {
        guard let tip, Date().timeIntervalSince(tipAt) > 0.2 else { return }
        closed = (tip, Date())
        withAnimation(.easeOut(duration: 0.14)) { self.tip = nil }
    }
}

/// 멈출 때 가까운 묶음 첫머리가 머리 밑에 착 붙는다(웹 scroll-snap proximity)
struct ProEditSnap: ScrollTargetBehavior {
    let guide: ProEditGuide
    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let end = context.contentSize.height - context.containerSize.height, y = target.rect.minY, from = context.originalTarget.rect.minY
        MainActor.assumeIsolated {
            guard !guide.typing, y > 0, y < end - 1 else { return }
            let stops = [0] + guide.tops.values.map { $0 - PE.head }
            guard let near = stops.min(by: { abs($0 - y) < abs($1 - y) }), abs(near - y) < 90, near < end else { return }
            if abs(near - from) < 2, abs(y - near) > 20 { return }   // 조금만 옮겼을 때 떠나온 첫머리로 도로 끌어당기지 않는다
            target.rect.origin.y = near
        }
    }
}

// MARK: - 머리 — 맨 위 = 바탕색 + 제목 · 내리면 유리 · 메뉴 카드가 다 가려지면 제목 대신 밑줄 메뉴

struct ProEditHead: View {
    let guide: ProEditGuide
    let back: () -> Void
    let pick: (ProEditPart) -> Void
    var body: some View {
        let rail = FTLayout.shared.hasRail, menu = guide.menu   // 듀오는 ← 가 기둥에 있다
        HStack(spacing: 0) {
            if !rail {
                Button { FTHaptic.tap(); back() } label: {
                    Image(systemName: "chevron.backward").font(.system(size: 18, weight: .medium)).foregroundStyle(Color.ftInk)
                        .frame(width: 44, height: 44).ftGlass(Circle(), interactive: true).contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("뒤로")
                .padding(.leading, 12).padding(.trailing, 2)
            }
            ZStack(alignment: .leading) {
                Text("프로필 수정").ft(20, .bold, .ftInk).lineLimit(1).accessibilityAddTraits(.isHeader)
                    .padding(.leading, rail ? PE.side : 10)
                    .opacity(menu ? 0 : 1).offset(y: menu ? -14 : 0)
                    .accessibilityHidden(menu)
                ProEditTabs(now: guide.now, inset: rail ? PE.side : 10, pick: pick)
                    .opacity(menu ? 1 : 0).offset(y: menu ? 0 : 14)
                    .allowsHitTesting(menu).accessibilityHidden(!menu)
            }
            .animation(.peHead, value: menu)
        }
        .frame(height: PE.head)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            Rectangle().fill(.ultraThinMaterial).overlay(PE.ground.opacity(0.7))
                .overlay(alignment: .bottom) { Color(ft: 0xE6E9EE).frame(height: 1) }
                .opacity(guide.stuck ? 1 : 0)
                .animation(.easeOut(duration: 0.2), value: guide.stuck)
                .ignoresSafeArea(edges: [.top, .horizontal])
        }
    }
}

/// 밑줄 메뉴 — 고른 것이 줄 가운데로 온다
private struct ProEditTabs: View {
    let now: ProEditPart
    let inset: CGFloat
    let pick: (ProEditPart) -> Void
    @State private var at = ScrollPosition(idType: ProEditPart.self)
    @Namespace private var line

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(ProEditPart.allCases, id: \.self) { part in
                    let on = part == now
                    Button { pick(part) } label: {
                        ZStack {
                            Text(part.label).ft(18, .semibold, .ftInk).opacity(on ? 1 : 0)   // 굵기가 바뀌어도 자리는 그대로
                            Text(part.label).ft(18, .medium, .ftHint).opacity(on ? 0 : 1)
                        }
                        .lineLimit(1).fixedSize()
                        .padding(.horizontal, 1).frame(height: PE.head)
                        .overlay(alignment: .bottom) { if on { Capsule().fill(Color.ftInk).frame(height: 2).matchedGeometryEffect(id: "line", in: line) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .scrollTargetLayout()
            .padding(.leading, inset).padding(.trailing, 28)
            .animation(.peHead, value: now)
        }
        .scrollPosition($at)
        .onChange(of: now) { _, next in withAnimation(.peHead) { at.scrollTo(id: next, anchor: .center) } }
        .mask { HStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: min(12, inset))
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 28)
        } }
    }
}

// MARK: - 메뉴 카드 — 이름 · 한 줄 설명 · 오른쪽 아래 회색 아이콘 · 처음 여섯 칸 + 더보기

struct ProEditMenu: View {
    let wide: Bool
    let pick: (ProEditPart) -> Void
    @State private var open = false
    private static let first = 6

    var body: some View {
        let all = ProEditPart.allCases, gap: CGFloat = wide ? 12 : 10
        VStack(spacing: 12) {
            ProEditGrid(columns: wide ? 3 : 2, gap: gap) {
                ForEach(open ? all : Array(all.prefix(Self.first)), id: \.self) { part in
                    Button { pick(part) } label: { card(part) }
                        .buttonStyle(FTPress(scale: 0.97))
                        .transition(.asymmetric(insertion: .offset(y: 10).combined(with: .opacity), removal: .opacity))
                }
            }
            if !open {
                Button { FTHaptic.tap(); withAnimation(.mySoft(0.32)) { open = true } } label: {
                    HStack(spacing: 9) {
                        HStack(spacing: -8) {
                            ForEach(all.dropFirst(Self.first).prefix(2), id: \.self) { part in
                                FTIcon(part.icon, 14, .ftInk3).frame(width: 30, height: 30)
                                    .background(PE.ground, in: Circle()).overlay(Circle().strokeBorder(Color.ftLine, lineWidth: 1))
                            }
                        }
                        Text("\(all.count - Self.first)개 설정 더보기").ft(15, .semibold, .ftInk3)
                    }
                    .padding(.horizontal, 14).frame(height: 48).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.97))
                .transition(.opacity)
            }
        }
        .padding(.horizontal, FT.gutter)
        .frame(maxWidth: PE.width + FT.gutter * 2)
        .frame(maxWidth: .infinity)
    }

    private func card(_ part: ProEditPart) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(part.label).ft(16, .semibold, .ftInk, lh: 1.25, ls: -0.32)
            Text(part.desc).ft(13, .regular, .ftHint, lh: 1.31, ls: -0.26)
        }
        .lineLimit(1).minimumScaleFactor(0.85)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(height: 104, alignment: .top)
        .overlay(alignment: .bottomTrailing) { FTIcon(part.icon, 26, .ftMute).padding(.trailing, 16).padding(.bottom, 14) }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 묶음 한 칸 — 제목 20 · ⓘ · 오른쪽 개수 + 내용 + 아래 선

struct ProEditSection<Content: View>: View {
    let part: ProEditPart
    let title: String
    var info: String?
    var aside: String?
    @ViewBuilder var content: () -> Content
    @Environment(ProEditGuide.self) private var guide
    @State private var arrow: CGFloat = 20
    init(_ part: ProEditPart, _ title: String, info: String? = nil, aside: String? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.part = part; self.title = title; self.info = info; self.aside = aside; self.content = content
    }

    var body: some View {
        let open = guide.tip == part
        VStack(alignment: .leading, spacing: 0) {
            // 도착점 — 묶음 첫머리보다 머리(56)만큼 위. 이 점이 화면 맨 위로 오면 첫머리가 머리 바로 밑에 선다
            Color.clear.frame(height: PE.head).id(part.id).padding(.top, -PE.head).allowsHitTesting(false).accessibilityHidden(true)
                .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("pe")).maxY } action: { guide.tops[part] = $0 }
            HStack(spacing: 0) {
                Text(title).ft(20, .bold, .ftInk, lh: 1.3).accessibilityAddTraits(.isHeader)
                if info != nil {
                    Button { FTHaptic.tap(); guide.toggle(part) } label: {
                        FTIcon("icon-line-info", 17, open ? .ftInk3 : PE.icon).frame(width: 32, height: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(title) 설명")
                    .padding(.vertical, -8)
                    .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(part)).midX } action: { arrow = $0 }
                }
                Spacer(minLength: 8)
                if let aside {
                    Text(aside).ft(14, .semibold, .ftHint, ls: 0).monospacedDigit().contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: aside)
                }
            }
            .coordinateSpace(.named(part))
            .overlay(alignment: .top) {
                if open, let info { tip(info).padding(.top, 34).transition(.offset(y: -4).combined(with: .opacity).combined(with: .scale(scale: 0.97, anchor: .top))) }
            }
            .zIndex(1)
            .padding(.top, 28).padding(.bottom, 14)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 26)
        .overlay(alignment: .bottom) { if part != ProEditPart.allCases.last { Color.ftLine.frame(height: 1) } }
        .zIndex(open ? 1 : 0)
    }

    private func tip(_ text: String) -> some View {
        Text(text).ft(14, .medium, .white, lh: 1.55, ls: -0.14)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14).padding(.vertical, 12)
            .background(alignment: .topLeading) {
                let color = Color(ft: 0x333D4B)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 12, height: 12).rotationEffect(.degrees(45)).offset(x: arrow - 6, y: -5)
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color)
                }
            }
            .shadow(color: .black.opacity(0.18), radius: 12, y: 8)
            .onTapGesture { guide.close() }
    }
}

// MARK: - 칸

/// 같은 폭으로 나누는 칸. LazyVGrid 는 화면 밖 줄의 높이를 어림잡아 메뉴로 갈 때 자리가 빗나간다 — 처음부터 다 재 둔다
struct ProEditGrid: Layout {
    let columns: Int
    var gap: CGFloat = 0
    var lineGap: CGFloat?
    private func rows(_ width: CGFloat, _ subviews: Subviews) -> (cell: CGFloat, heights: [CGFloat]) {
        let cell = max(0, (width - gap * CGFloat(columns - 1)) / CGFloat(columns))
        return (cell, stride(from: 0, to: subviews.count, by: columns).map { i in
            subviews[i..<min(i + columns, subviews.count)].map { $0.sizeThatFits(.init(width: cell, height: nil)).height }.max() ?? 0
        })
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width, heights = rows(width, subviews).heights
        return CGSize(width: width, height: heights.reduce(0, +) + (lineGap ?? gap) * CGFloat(max(0, heights.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (cell, heights) = rows(bounds.width, subviews)
        var y = bounds.minY
        for (row, height) in heights.enumerated() {
            for i in row * columns..<min((row + 1) * columns, subviews.count) {
                subviews[i].place(at: CGPoint(x: bounds.minX + CGFloat(i % columns) * (cell + gap), y: y), proposal: .init(width: cell, height: height))
            }
            y += height + (lineGap ?? gap)
        }
    }
}

/// 라벨 14 + 내용
struct ProEditField<Content: View>: View {
    let label: String
    var gap: CGFloat = 0
    @ViewBuilder var content: () -> Content
    init(_ label: String, gap: CGFloat = 0, @ViewBuilder content: @escaping () -> Content) { self.label = label; self.gap = gap; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: gap) {
            Text(label).ft(14, .medium, .ftHint, lh: 1.3)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ProEditLine: ViewModifier {
    let on: Bool
    func body(content: Content) -> some View {
        content.frame(height: 46).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .bottom) { (on ? Color.ftBlue : .ftLine).frame(height: 1.5) }
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.15), value: on)
    }
}
extension View {
    /// 글칸 = 밑줄만(46 · 1.5) — 쓰는 동안 파랑
    func proEditLine(_ on: Bool = false) -> some View { modifier(ProEditLine(on: on)) }
}

/// 밑줄 글칸 — 글자 19/600
struct ProEditInput: View {
    let placeholder: String
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    /// 주소 칸은 .asciiCapable — .URL 은 한글 자판을 쓰던 사람에게 한글로 뜬다
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var limit: Int?
    var enabled = true
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).font(.ft(19, .medium)).foregroundStyle(Color.ftMute))
            .font(.ft(19, .semibold)).tracking(-0.38).foregroundStyle(Color.ftInk)
            .keyboardType(keyboard)
            .textContentType(content)
            .autocorrectionDisabled(keyboard != .default)
            .textInputAutocapitalization(.never)
            .submitLabel(.done)
            .focused(focus)
            .onSubmit(onSubmit)
            .proEditLine(focus.wrappedValue)
            .onTapGesture { focus.wrappedValue = true }
            .disabled(!enabled)
            // 손으로 더 쓸 때만 자른다 — 서버에서 온 긴 글을 화면이 멋대로 줄이지 않게
            .onChange(of: text) { old, next in
                guard let limit, focus.wrappedValue, next.count > limit, next.count > old.count else { return }
                text = old.count >= limit ? old : String(next.prefix(limit))
            }
    }
}

/// 넣는 칸 — 밑줄 글칸 + 파란 네모 [+]
struct ProEditAdd: View {
    let placeholder: String
    let label: String
    @Binding var text: String
    var busy = false
    var enabled = true
    let action: () -> Void
    @FocusState private var focus: Bool

    var body: some View {
        let ready = enabled && !busy && !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack(alignment: .bottom, spacing: 12) {
            ProEditInput(placeholder: placeholder, text: $text, focus: $focus, keyboard: .asciiCapable, content: .URL, enabled: enabled) { if ready { action() } }
            Button { FTHaptic.tap(); action() } label: {
                ZStack {
                    if busy { ProgressView().tint(.ftHint) } else { Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(ready ? .white : PE.icon) }
                }
                .frame(width: 44, height: 44)
                .ftButtonGlass(ready ? .ftBlue : .ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeOut(duration: 0.18), value: ready)
            }
            .buttonStyle(FTPress(scale: 0.94))
            .disabled(!ready)
            .accessibilityLabel(label)
        }
    }
}

/// 고르는 알약 — 높이 38 · 고르면 파랑 + 흰 글
struct ProEditChip: View {
    let title: String
    let on: Bool
    let action: () -> Void
    init(_ title: String, on: Bool, action: @escaping () -> Void) { self.title = title; self.on = on; self.action = action }
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            Text(title).ft(15, .semibold, on ? .white : .ftInk3, ls: -0.3).lineLimit(1)
                .padding(.horizontal, 15).frame(height: 38)
                .ftButtonGlass(on ? .ftBlue : .ftFill, in: Capsule())
                .animation(.easeOut(duration: 0.15), value: on)
        }
        .buttonStyle(FTPress(scale: 0.95))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 켜고 끄는 한 줄 — 최소 52 · 아래 선
struct ProEditFlag: View {
    let title: String
    let on: Bool
    var line = true
    var enabled = true
    let action: () -> Void
    init(_ title: String, on: Bool, line: Bool = true, enabled: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.on = on; self.line = line; self.enabled = enabled; self.action = action
    }
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 6) {
                Text(title).ft(16, on ? .semibold : .medium, on ? .ftInk : .ftInk3, ls: -0.32).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                FTToggle(isOn: Binding { on } set: { _ in }).allowsHitTesting(false).opacity(enabled ? 1 : 0.55)
            }
            .frame(minHeight: 52)
            .overlay(alignment: .bottom) { if line { Color.ftLine.frame(height: 1) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .animation(.easeOut(duration: 0.2), value: on)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(on ? "켜짐" : "꺼짐")
        .accessibilityAddTraits(.isToggle)
    }
}
