import SwiftUI
import UIKit

// 콘텐츠 화면(커뮤니티 · 운영 콘텐츠 · 웨딩런)이 함께 쓰는 조각 — 글자 · 소식 · 앞뒤 줄 · 줄에서 바로 하기 · 되돌리기 띠

enum CnText {
    private static let roles = ["general": "회원", "pro": "사회자", "business": "업체", "admin": "운영자", "operator": "운영팀"]
    static func role(_ r: String?) -> String { r.map { roles[$0] ?? $0 } ?? "" }
    static let kinds = ["poll": "투표", "quiz": "퀴즈"]

    private static func year(_ d: Date) -> String { FTDate.text(d, "yyyy") == FTDate.text(Date(), "yyyy") ? "" : "yyyy." }
    /// 12.25 (금) 14:20 — 올해가 아니면 앞에 해
    static func stamp(_ d: Date?) -> String { d.map { FTDate.text($0, year($0) + "M.d (E) HH:mm") } ?? "" }
    static func day(_ d: Date?) -> String { d.map { FTDate.text($0, year($0) + "M.d (E)") } ?? "" }
    /// 방금 · N분 전 · N시간 전 · N일 전 · 이레가 넘으면 날짜
    static func ago(_ d: Date?) -> String {
        guard let d else { return "" }
        let m = Int(Date().timeIntervalSince(d) / 60)
        if m < 1 { return "방금" }
        if m < 60 { return "\(m)분 전" }
        if m < 1440 { return "\(m / 60)시간 전" }
        return m < 10080 ? "\(m / 1440)일 전" : day(d)
    }
    static func join(_ parts: [String?]) -> String { parts.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
    /// 빈칸을 하나로 줄이고 앞뒤를 자른다(이름 칸)
    static func squeeze(_ s: String) -> String { s.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
    static func trim(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// 받침에 맞춘 로 · 으로
    static func ro(_ word: String) -> String {
        guard let c = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(c) else { return "로" }
        let end = (c - 0xAC00) % 28
        return end == 0 || end == 8 ? "로" : "으로"
    }
    /// 서버가 한국말로 까닭을 주면 그 글, 아니면 정해 둔 글(영어 까닭은 보여 주지 않는다)
    static func fail(_ error: Error, _ fallback: String) -> String? {
        guard let text = error.ftMessage else { return nil }
        return text.range(of: "[가-힣]", options: .regularExpression) != nil ? text : fallback
    }
    @MainActor static func oops(_ error: Error, _ fallback: String) { if let text = fail(error, fallback) { FTToast.show(text, error: true) } }
    /// 저장 안 한 것이 있을 때 — 나가도 되나
    @MainActor static func leave() async -> Bool { await FTDialog.ask("저장하지 않고 나갈까요?", "바꾼 내용이 사라져요.", ok: "나가기", cancel: "계속 고치기") }
}

// MARK: - 소식

/// 숨기기 · 지우기 · 이름 바꾸기 · 저장이 되면 열려 있는 목록과 상세가 제자리에서 따라 바뀐다
enum CnNews {
    /// nil = 지워짐
    case post(String, Bool?)
    case comment(String, Bool)
    case nick(String, String)
    /// 서버에 닿았다 — 맨 위 숫자를 다시 센다
    case saved
    /// 운영 글을 고쳤다(gone = 지움)
    case operPost(String, gone: Bool)
    case operProfile

    fileprivate static let name = Notification.Name("cn.news")
    @MainActor static func tell(_ news: CnNews) { NotificationCenter.default.post(name: name, object: Box(news)) }
    fileprivate final class Box { let news: CnNews; init(_ news: CnNews) { self.news = news } }
}
extension View {
    func onCnNews(_ run: @escaping (CnNews) -> Void) -> some View {
        onReceive(NotificationCenter.default.publisher(for: CnNews.name)) { note in if let box = note.object as? CnNews.Box { run(box.news) } }
    }
}

// MARK: - 앞뒤 줄 · 줄에서 바로 하기

@MainActor
enum CnStep {
    /// 쓰던 것이 있으면 앞뒤 줄로 넘어가기 전에도 묻는다
    static func asking(_ items: [FTBarItem], _ dirty: Bool) -> [FTBarItem] {
        guard dirty else { return items }
        return items.map { item in FTBarItem(item.id, item.look, item.label, enabled: item.enabled) { Task { if await CnText.leave() { item.action() } } } }
    }
    /// 상세 머리의 ⌃ ⌄ — 목록으로 돌아가지 않고 앞뒤 줄로
    static func items<Row>(_ list: AdList<Row>, _ at: Binding<String>) -> [FTBarItem] {
        items(list.rows.map(\.id), at) { Task { await list.more() } }
    }
    static func items(_ ids: [String], _ at: Binding<String>, more: @escaping () -> Void = {}) -> [FTBarItem] {
        // 맥은 상세 판 머리에 ↑ ↓ 가 따로 있다
        guard !AdLook.desk, ids.count > 1, let i = ids.firstIndex(of: at.wrappedValue) else { return [] }
        func go(_ n: Int) {
            guard ids.indices.contains(n) else { return }
            withAnimation(.easeOut(duration: 0.2)) { at.wrappedValue = ids[n] }
            if n >= ids.count - 3 { more() }
        }
        let prev = FTBarItem("prev", .symbol("chevron.up"), "앞 줄", enabled: i > 0) { go(i - 1) }
        let next = FTBarItem("next", .symbol("chevron.down"), "다음 줄", enabled: i < ids.count - 1) { go(i + 1) }
        // 접은 듀오는 기둥에 하나만 서고 나머지는 ⋯ 로 접힌다 — 더 자주 쓰는 '다음'을 세운다
        return FTLayout.shared.hasRail && !FTLayout.shared.isWide ? [next, prev] : [prev, next]
    }
}

struct CnAct: Identifiable {
    let id: String
    let symbol: String
    /// 줄을 밀었을 때도 나오는가(아니면 꾹 누르기에만)
    var swipe = false
    let run: () -> Void
    init(_ title: String, _ symbol: String, swipe: Bool = false, run: @escaping () -> Void) { id = title; self.symbol = symbol; self.swipe = swipe; self.run = run }
}
extension View {
    /// 줄을 꾹 누르면 시스템 메뉴, 왼쪽으로 밀면(iOS 27) 시스템 단추
    @ViewBuilder func cnActs(_ acts: [CnAct?]) -> some View {
        let acts = acts.compactMap { $0 }
        let held = contentShape(.contextMenuPreview, RoundedRectangle(cornerRadius: 16, style: .continuous).inset(by: -8))
            .contextMenu { ForEach(acts) { act in Button(act.id, systemImage: act.symbol, action: act.run) } }
        if #available(iOS 27.0, *) {
            held.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                ForEach(acts.filter(\.swipe)) { act in Button(act.id, systemImage: act.symbol, action: act.run).tint(act.id == acts.first { $0.swipe }?.id ? Color.ftBlue : .ftHint) }
            }
        } else { held }
    }
    /// 위 줄 밀기가 통하는 자리(목록 화면 바깥에 한 번)
    @ViewBuilder func cnSwipes() -> some View {
        if #available(iOS 27.0, *) { swipeActionsContainer() } else { self }
    }
}

// MARK: - 작은 조각

/// 줄 안의 보이기 스위치(시스템)
struct CnSwitch: View {
    let label: String
    let on: Bool
    var enabled = true
    let change: (Bool) -> Void
    var body: some View {
        Toggle(label, isOn: Binding(get: { on }, set: { next in FTHaptic.select(); change(next) }))
            .labelsHidden().tint(.ftBlue).fixedSize().disabled(!enabled)
    }
}
/// 상태처럼 몇 개 안 되는 것 — 칩을 바로 누른다(이름 옆에 수)
struct CnChoices: View {
    let options: [(id: String, title: String, count: Int?)]
    @Binding var value: String
    /// 맥 조절 칸의 묶음 이름 · ⓘ · 막대에 늘 보이는 기본값
    var title = "상태"
    var help: String?
    var base: String?
    var body: some View {
        if AdLook.desk { CnRows(title: title, help: help, options: options, value: $value, base: base) } else { chips }
    }
    private var chips: some View {
        ForEach(options, id: \.id) { option in
            Button { guard value != option.id else { return }; FTHaptic.select(); value = option.id } label: {
                AdChipLabel(text: option.title + (option.count.map { " \($0.comma)" } ?? ""), on: value == option.id)
            }
            .buttonStyle(.plain).accessibilityAddTraits(value == option.id ? .isSelected : [])
        }
    }
}
/// 거르기를 모두 푸는 칩 — 걸린 것이 있을 때만
struct CnResetChip: View {
    let on: Bool
    let reset: () -> Void
    var body: some View {
        // 맥은 걸린 칩의 ✕ 로 하나씩 푼다
        if on, !AdLook.desk { Button { FTHaptic.select(); reset() } label: { AdChipLabel(text: "모두 보기") }.buttonStyle(.plain) }
    }
}
/// 카테고리 메뉴의 줄들 — 큰 갈래 이름 아래 묶는다(시스템 메뉴의 Picker 는 묶음 이름을 안 보여 줘서 켜는 줄로)
struct CnGroupOptions: View {
    let groups: [CnGroup]
    @Binding var value: String
    /// 큰 갈래 전체도 고를 수 있나
    var wholes = false
    var body: some View {
        ForEach(groups) { g in
            Section(g.name) {
                if wholes { line(g.id, "\(g.name) 전체") }
                ForEach(g.children, id: \.id) { line($0.id, $0.name) }
            }
        }
    }
    private func line(_ id: String, _ title: String) -> some View {
        Toggle(title, isOn: Binding(get: { value == id }, set: { _ in FTHaptic.select(); value = id }))
    }
}
/// 카테고리 고르기 칩
struct CnGroupChip: View {
    let groups: [CnGroup]
    @Binding var value: String
    private var name: String? {
        groups.lazy.compactMap { g in g.id == value ? "\(g.name) 전체" : g.children.first { $0.id == value }?.name }.first
    }
    var body: some View { if AdLook.desk { desk } else { chip } }
    private var desk: some View {
        CnRail(chip: value.isEmpty ? nil : name ?? "카테고리", clear: { value = "" }) {
            DAGroup("카테고리") {
                DASelect("카테고리", [("", "모든 카테고리")] + groups.flatMap { g in [(g.id, "\(g.name) 전체")] + g.children.map { ($0.id, "　\($0.name)") } }, value) { value = $0 }.tall()
            }
        }
    }
    private var chip: some View {
        Menu {
            Toggle("모든 카테고리", isOn: Binding(get: { value.isEmpty }, set: { _ in FTHaptic.select(); value = "" }))
            CnGroupOptions(groups: groups, value: $value, wholes: true)
        } label: { AdChipLabel(text: name ?? "카테고리", on: !value.isEmpty, arrow: true) }
            .accessibilityLabel("카테고리").accessibilityValue(name ?? "모든 카테고리")
    }
}
/// 설명을 붙인 칩 묶음 끝의 ⓘ
struct CnChipHelp: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { if !AdLook.desk { AdHelp(text).padding(.horizontal, 2) } }
}
/// 입력칸 이름 — 글자 수 · ⓘ
struct CnLabel: View {
    let text: String
    var required = false
    var count: String?
    var help: String?
    init(_ text: String, required: Bool = false, count: String? = nil, help: String? = nil) { self.text = text; self.required = required; self.count = count; self.help = help }
    var body: some View {
        HStack(spacing: 6) {
            FTLabel(text, required: required)
            if let help { AdHelp(help) }
            Spacer(minLength: 8)
            if let count { Text(count).ft(13, .regular, .ftHint, ls: 0).monospacedDigit() }
        }
    }
}
/// 사진 한 장 자리 — 없으면 옅은 그림. 여러 장이면 장수
struct CnThumb: View {
    let src: String?
    var count = 0
    var size: CGFloat = 52
    var body: some View { if AdLook.desk { desk } else { phone } }
    /// 맥 — 표 안의 44 · r11
    private var desk: some View {
        ZStack {
            Color(ft: 0xF4F4F6)
            if let src { FTImage(src, side: size) } else { Mo("picture", 18, DA.off) }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if count > 1 {
                Text("\(count)").ft(10, .semibold, .white, ls: 0).padding(.horizontal, 4).frame(minWidth: 15, minHeight: 15)
                    .background(Color(ft: 0x191F28, 0.62), in: RoundedRectangle(cornerRadius: 5, style: .continuous)).padding(3)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .accessibilityHidden(true)
    }
    private var phone: some View {
        ZStack {
            Color.ftFill
            if let src { FTImage(src, side: size) } else { FTIcon("lu-Image", 20, .ftDash) }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .bottomTrailing) {
            if count > 1 {
                Text("\(count)").ft(11, .semibold, .white, ls: 0).padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
                    .background(Color(ft: 0x191F28, 0.62), in: RoundedRectangle(cornerRadius: 5, style: .continuous)).padding(3)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityHidden(true)
    }
}
/// 비율 막대 — 투표 · 좋아요 종류
struct CnBars: View {
    struct Bar: Identifiable { let id: String; let label: String; let value: Int; let unit: String }
    let bars: [Bar]
    var total: Int
    @State private var grown = false
    private var desk: Bool { AdLook.desk }
    var body: some View {
        VStack(spacing: 8) {
            ForEach(bars) { bar in
                let part = total > 0 ? Double(bar.value) / Double(total) : 0
                HStack(spacing: 8) {
                    Text(bar.label).ft(desk ? 14 : 15, .medium, desk ? DA.ink : .ftInk2, lh: 1.4)
                    Spacer(minLength: 8)
                    Text("\(Int((part * 100).rounded()))%").ft(desk ? 14 : 15, .semibold, .ftBlueDeep).monospacedDigit()
                    Text("\(bar.value.comma)\(bar.unit)").ft(desk ? 12.5 : 13, desk ? .regular : .medium, desk ? DA.mute : .ftHint).monospacedDigit()
                }
                .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: desk ? 42 : 44)
                .background(alignment: .leading) {
                    GeometryReader { box in Color(ft: 0xDCEBFF).frame(width: box.size.width * (grown ? part : 0)).clipShape(RoundedRectangle(cornerRadius: desk ? 12 : 0, style: .continuous)) }
                }
                .background(desk ? Color(ft: 0xF6F7F9) : .ftFill)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear { withAnimation(.ftOut(0.7)) { grown = true } }
    }
}

// MARK: - 되돌리기

/// 되돌리기가 달린 알림 띠 — 폰은 위, 넓은 화면(맥 · 펼친 듀오)은 화면 제목을 덮지 않게 아래 가운데. 6초 떠 있고, 띠 밖의 누름은 모두 아래 화면으로 지나간다(FTToast 는 누를 수 없어 따로 둔다)
@MainActor
enum CnUndo {
    private static var window: PassWindow?
    private static var pill: UIView?
    private static var later: Task<Void, Never>?
    private static var low = false
    #if targetEnvironment(macCatalyst)
    private static var keep: UIViewController?
    #endif

    static func show(_ text: String, undo: @escaping () async -> Void) {
        hide()
        #if targetEnvironment(macCatalyst)
        guard let host = FTToast.bandStage() else { return }
        #else
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState != .unattached }) else { return }
        let win = window ?? PassWindow(windowScene: scene)
        window = win
        win.windowLevel = .alert
        win.backgroundColor = .clear
        win.overrideUserInterfaceStyle = .light
        if win.rootViewController == nil { win.rootViewController = UIViewController() }
        win.isHidden = false
        guard let root = win.rootViewController, let host = root.view else { return }
        #endif

        let band = UIHostingController(rootView: CnUndoBand(text: text) { hide(); Task { await undo() } })
        band.sizingOptions = .intrinsicContentSize
        band.safeAreaRegions = []
        band.view.backgroundColor = .clear
        band.view.translatesAutoresizingMaskIntoConstraints = false
        #if targetEnvironment(macCatalyst)
        keep = band
        #else
        root.addChild(band)
        #endif
        host.addSubview(band.view)
        low = host.bounds.width >= 700
        NSLayoutConstraint.activate([
            low ? band.view.bottomAnchor.constraint(equalTo: host.safeAreaLayoutGuide.bottomAnchor, constant: -22) : band.view.topAnchor.constraint(equalTo: host.safeAreaLayoutGuide.topAnchor, constant: 10),
            band.view.centerXAnchor.constraint(equalTo: host.safeAreaLayoutGuide.centerXAnchor),
            band.view.widthAnchor.constraint(lessThanOrEqualTo: host.safeAreaLayoutGuide.widthAnchor, constant: -32),
        ])
        #if !targetEnvironment(macCatalyst)
        band.didMove(toParent: root)
        #endif
        pill = band.view
        FTHaptic.success()
        UIAccessibility.post(notification: .announcement, argument: text)
        band.view.alpha = 0
        band.view.transform = CGAffineTransform(translationX: 0, y: low ? 28 : -28).scaledBy(x: 0.9, y: 0.9)
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.7, initialSpringVelocity: 0.4) { band.view.alpha = 1; band.view.transform = .identity }
        later = Task {
            try? await Task.sleep(for: .seconds(6))
            if !Task.isCancelled { hide() }
        }
    }

    private static func hide() {
        later?.cancel()
        guard let gone = pill else { return }
        pill = nil
        UIView.animate(withDuration: 0.26, delay: 0, options: .curveEaseIn) {
            gone.alpha = 0
            gone.transform = CGAffineTransform(translationX: 0, y: low ? 20 : -20).scaledBy(x: 0.96, y: 0.96)
        } completion: { _ in
            #if targetEnvironment(macCatalyst)
            gone.superview?.removeFromSuperview()
            if pill == nil { keep = nil }
            #else
            (gone.next as? UIViewController)?.removeFromParent()
            gone.removeFromSuperview()
            if pill == nil { window?.isHidden = true }
            #endif
        }
    }

    private final class PassWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            let hit = super.hitTest(point, with: event)
            return hit === self || hit === rootViewController?.view ? nil : hit
        }
    }
}
private struct CnUndoBand: View {
    let text: String
    let undo: () -> Void
    var body: some View {
        HStack(spacing: 14) {
            Text(text).ft(14, .bold, .ftInk2, lh: 1.4).fixedSize(horizontal: false, vertical: true)
            Button(action: undo) {
                Text("되돌리기").ft(14, .bold, .ftBlueDeep).padding(.horizontal, 12).frame(height: 32)
                    .background(Color.ftBlueSoft, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(FTPress())
        }
        .padding(.leading, 18).padding(.trailing, 9).padding(.vertical, 8)
        .frame(maxWidth: 440)
        .fixedSize(horizontal: false, vertical: true)
        .ftToastGlass(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }
}
