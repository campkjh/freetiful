import SwiftUI

// 거래 묶음(채팅 매칭 · 정산 · 플래너 판매 · 플래너 업체)이 함께 쓰는 것 — 되돌리기 띠 · 거르기 풀기 · 줄에서 바로 하기 · 실패 글

enum DealText {
    /// 서버가 준 까닭이 우리말이면 그대로, 아니면 우리 말로(웹 failText)
    static func fail(_ error: Error, _ fallback: String) -> String {
        guard let e = error as? FTAPI.Failure else { return fallback }
        if e.isOffline { return e.message }
        let said = e.body.message.isArray ? e.body.message[0].str : e.body.message.str
        return said.range(of: "[가-힣]", options: .regularExpression) != nil ? said : fallback
    }
    /// 목록 · 상세를 못 받았을 때(웹 ErrorNote) — 'Internal server error' 같은 영어 까닭은 보여 주지 않는다
    static func load(_ error: Error, _ what: String) -> String? {
        guard let e = error as? FTAPI.Failure else { return error.ftMessage }
        let short = "\(what) 불러오지 못했어요 (\(e.status))"
        return e.isOffline ? e.message : e.status == 401 || e.status == 403 ? "이 화면을 볼 권한이 없는 계정이에요" : fail(e, short)
    }
    /// 목록 틀에 넘기는 받기 — 오류를 위의 우리말로 바꿔 던진다
    static func ask<T>(_ what: String, _ run: () async throws -> T) async throws -> T {
        do { return try await run() } catch let e as FTAPI.Failure { throw FTAPI.Failure(status: e.status, message: load(e, what) ?? e.message, body: e.body) }
    }
    /// 받침에 맞는 '으로 · 로'
    static func ro(_ word: String) -> String {
        guard let c = word.unicodeScalars.last.map({ Int($0.value) - 0xAC00 }), c >= 0, c <= 11171 else { return word + "로" }
        let end = c % 28
        return word + (end != 0 && end != 8 ? "으로" : "로")
    }
    /// 엑셀 칸의 날짜 — 웹 toLocaleString('ko-KR')
    static func excel(_ ymd: String?) -> String { ymd.flatMap(AdText.date).map { FTDate.text($0, "yyyy. M. d.") } ?? "" }
    static func excel(_ d: Date?) -> String { FTDate.text(d, "yyyy. M. d. H시 m분 s초") }

    static func q(_ s: String?) -> String { FTRoutes.escape(s ?? "") }
    @MainActor static func copy(_ s: String, _ done: String) { UIPasteboard.general.string = s; FTHaptic.success(); FTToast.show(done) }
}

// MARK: - 되돌리기 띠(6초)

/// 처리한 뒤 아래에 뜨는 유리 띠 — "견적서를 취소했어요  [되돌리기]". 화면 둘(목록 · 상세)이 같은 띠를 본다
@MainActor @Observable
final class DealUndo {
    static let shared = DealUndo()
    struct Item: Identifiable { let id = UUID(); let text: String; let undo: () async -> Void }
    private(set) var item: Item?
    @ObservationIgnored private var hide: Task<Void, Never>?

    func show(_ text: String, undo: @escaping () async -> Void) {
        hide?.cancel()
        FTHaptic.success()
        withAnimation(.ftSpring) { item = Item(text: text, undo: undo) }
        UIAccessibility.post(notification: .announcement, argument: text)
        hide = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled else { return }
            self?.close()
        }
    }
    func close() { hide?.cancel(); withAnimation(.ftSpring) { item = nil } }
}

private struct DealUndoBar: ViewModifier {
    let lift: CGFloat
    @Environment(\.adPane) private var pane
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            // 두 칸 배치면 바깥 목록 화면이 한 번만 보여 준다
            if pane == nil, let item = DealUndo.shared.item {
                HStack(spacing: 10) {
                    Text(item.text).ft(15, .semibold, .ftInk).lineLimit(2)
                    Button { DealUndo.shared.close(); Task { await item.undo() } } label: {
                        Text("되돌리기").ft(15, .bold, .ftBlueDeep).padding(.horizontal, 10).frame(height: 36).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress())
                }
                .padding(.leading, 18).padding(.trailing, 8).padding(.vertical, 6)
                .ftGlass(Capsule(), tint: .white.opacity(0.7), interactive: true)
                .padding(.horizontal, FT.gutter).padding(.bottom, lift)
                .id(item.id)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

// MARK: - 거르기 풀기

/// 거른 결과가 하나도 없을 때 아래에 뜨는 유리 막대 — 왜 비었는지 한마디 + [모두 보기]
struct DealReset {
    var text: String?
    var button = "모두 보기"
    let run: () -> Void
}
private struct DealResetBar: ViewModifier {
    let reset: DealReset?
    @Environment(\.adWide) private var wide
    func body(content: Content) -> some View {
        content.overlay(alignment: wide ? .bottomLeading : .bottom) {
            if let reset {
                HStack(spacing: 10) {
                    if let text = reset.text { Text(text).ft(14, .medium, .ftInk3, lh: 1.4).fixedSize(horizontal: false, vertical: true).padding(.leading, 10) }
                    Button { FTHaptic.tap(); withAnimation(.ftSpring) { reset.run() } } label: {
                        Text(reset.button).ft(15, .semibold, .white).padding(.horizontal, 16).frame(height: 40).background(Color.ftBlue, in: Capsule())
                    }
                    .buttonStyle(FTPress())
                }
                .padding(8)
                .ftGlass(RoundedRectangle(cornerRadius: 28, style: .continuous), interactive: true)
                .padding(.horizontal, FT.gutter).padding(.bottom, 12)
                .frame(width: wide ? 400 : nil)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.ftSpring, value: reset != nil)
    }
}

// MARK: - 줄에서 바로 하기

/// 줄을 왼쪽으로 밀거나(iOS 27) 길게 누르면 나오는 일
struct DealAct: Identifiable {
    let id: String
    let symbol: String
    var tint: Color = .ftBlue
    let run: () -> Void
    init(_ title: String, _ symbol: String, tint: Color = .ftBlue, _ run: @escaping () -> Void) { id = title; self.symbol = symbol; self.tint = tint; self.run = run }
}

extension View {
    func dealUndo(lift: CGFloat = 12) -> some View { modifier(DealUndoBar(lift: lift)) }
    func dealReset(_ reset: DealReset?) -> some View { modifier(DealResetBar(reset: reset)) }

    @ViewBuilder func dealActs(_ acts: [DealAct]) -> some View {
        let menu = contextMenu { ForEach(acts) { a in Button(a.id, systemImage: a.symbol, action: a.run) } }
        if #available(iOS 27.0, *) {
            menu.swipeActions(edge: .trailing, allowsFullSwipe: false) {
                ForEach(acts) { a in Button(a.id, systemImage: a.symbol, action: a.run).tint(a.tint) }
            }
        } else { menu }
    }
    /// 목록 화면 바깥에 한 번 — 줄 밀기를 하나씩만 열리게
    @ViewBuilder func dealSwipes() -> some View { if #available(iOS 27.0, *) { swipeActionsContainer() } else { self } }
}

/// 목록 줄 — 첫 줄에 이름 … 값, 그 아래 회색 줄은 폭을 다 쓴다(장소 · 날짜가 잘리지 않게), 맨 아래 이름표
struct DealCell<Foot: View>: View {
    let title: String
    var right: String?
    var rightSub: String?
    let lines: [String]
    let foot: Foot
    init(_ title: String, right: String? = nil, rightSub: String? = nil, lines: [String?], @ViewBuilder foot: () -> Foot) {
        self.title = title; self.right = right; self.rightSub = rightSub; self.lines = lines.compactMap { $0 }.filter { !$0.isEmpty }; self.foot = foot()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).ft(16, .semibold, .ftInk).lineLimit(1)
                Spacer(minLength: 4)
                if let rightSub { Text(rightSub).ft(13, .medium, .ftHint).lineLimit(1).layoutPriority(1) }
                if let right { Text(right).ft(16, .semibold, .ftInk).monospacedDigit().lineLimit(1).fixedSize() }
            }
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in Text(line).ft(14, .medium, .ftSub, lh: 1.43).lineLimit(1) }
            foot.padding(.top, 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// 고르면 켜지는 칩 — 누르면 풀린다(퀵매칭 한 건만 등)
struct DealClearChip: View {
    let text: String
    let clear: () -> Void
    init(_ text: String, _ clear: @escaping () -> Void) { self.text = text; self.clear = clear }
    var body: some View {
        Button { FTHaptic.select(); clear() } label: {
            HStack(spacing: 6) {
                Text(text).ft(14, .semibold, .ftBlueDeep).lineLimit(1)
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ftBlueDeep)
            }
            .fixedSize().padding(.horizontal, 13).frame(height: 36)
            .ftGlass(Capsule(), tint: Color.ftBlueSoft.opacity(0.85), interactive: true)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain).accessibilityHint("누르면 풀려요")
    }
}

private struct BarEdge: Shape { func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -24)) } }
extension View {
    /// 거르기 칩이 많아 넘칠 때 — 두 칸의 상세 카드나 시계 기둥 밑으로 비쳐 보이지 않게 옆만 자른다
    func dealBarEdge() -> some View { clipShape(BarEdge()) }
}
