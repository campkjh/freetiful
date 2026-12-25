import SwiftUI

/// 실시간 인기글(펼친 듀오 왼쪽 칸) — 지금 반응이 많은 글. 줄을 누르면 미리보기가 펼쳐지고, 미리보기를 누르면 글이 열린다
struct CommunityTrend: View {
    let onOpen: (CommunityPost) -> Void
    @Environment(\.ftScreen) private var screen
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var openId: String?
    @State private var at: Date?
    private static let filter = CommunityFilter(popular: true)
    private var store: CommunityStore { .shared }

    var body: some View {
        let items = (store.lists[Self.filter] ?? []).filter { !$0.isBlinded && !Self.head($0).isEmpty }.prefix(5)
        VStack(alignment: .leading, spacing: 0) {
            if !items.isEmpty {
                HStack(alignment: .firstTextBaseline) {
                    Text("실시간 인기글").ft(16, .bold, .ftInk, ls: -0.3)
                    Spacer(minLength: 8)
                    if let at { Text(FTDate.text(at, "a h:mm") + " 기준").ft(12.5, .medium, .ftHint).contentTransition(.numericText()) }
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 8)
                VStack(spacing: 2) { ForEach(Array(items.enumerated()), id: \.element.id) { i, post in row(post).ftRise(Double(i) * 0.04, distance: 8) } }
            }
        }
        .padding(.top, 18)
        .overlay(alignment: .top) { if !items.isEmpty { Color.ftFill.frame(height: 1) } }
        .padding(.top, items.isEmpty ? 0 : 16)
        .task(id: TaskKey(visible: screen?.isVisible ?? true, generation: store.generation)) {
            // 보고 있는 동안만 1분 30초마다
            while !Task.isCancelled, screen?.isVisible ?? true {
                await store.load(Self.filter)
                if store.errors[Self.filter] == nil { withAnimation { at = Date() } }
                do { try await Task.sleep(for: .seconds(90)) } catch { return }
            }
        }
    }
    private struct TaskKey: Hashable { let visible: Bool; let generation: Int }

    private func row(_ post: CommunityPost) -> some View {
        let open = openId == post.id, photo = post.images.first, more = Self.snippet(post)
        return VStack(spacing: 0) {
            Button {
                FTHaptic.tap()
                withAnimation(still ? nil : .spring(response: 0.34, dampingFraction: 0.86)) { openId = open ? nil : post.id }
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .bold)).foregroundStyle(Color.ftInk3).frame(width: 20)
                    Text(Self.head(post)).ft(15.5, .bold, .ftInk, ls: -0.35).lineLimit(open ? 2 : 1).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    if let at = post.createdAt, Date().timeIntervalSince(at) < 86400 {
                        Text("N").ft(10, .bold, .white).frame(width: 17, height: 17).background(Color.ftRed, in: Circle()).accessibilityLabel("새 글")
                    }
                    if let photo, !open { FTImage(photo, side: 44).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)).transition(.opacity) }
                }
                .padding(.horizontal, 12).padding(.vertical, 7)
                .frame(minHeight: 58)
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.985))
            .accessibilityValue(open ? "펼침" : "접힘")
            if open {
                Button { FTHaptic.tap(); onOpen(post) } label: {
                    HStack(alignment: .top, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            if !more.isEmpty { Text(more).ft(14, .regular, .ftInk3, lh: 1.55).lineLimit(3).multilineTextAlignment(.leading) }
                            HStack {
                                Text(FTDate.relative(post.createdAt)).ft(13, .regular, .ftHint)
                                Spacer(minLength: 8)
                                HStack(spacing: 2) {
                                    Text("글 보기").ft(13, .semibold, .ftSub)
                                    Image(systemName: "chevron.right").font(.system(size: 9.5, weight: .bold)).foregroundStyle(Color.ftSub)
                                }
                            }
                        }
                        if let photo { FTImage(photo, side: 72).frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous)) }
                    }
                    .padding(14)
                    .background(Color(ft: 0xF4F5F7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.98))
                .padding(EdgeInsets(top: 0, leading: 10, bottom: 10, trailing: 10))
                .transition(.opacity)
                .accessibilityLabel("\(Self.head(post)) 글 열기")
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(open ? Color.ftLine : .clear, lineWidth: 1) }
        .shadow(color: Color(ft: 0x111827, open ? 0.07 : 0), radius: 12, y: 8)
        .zIndex(open ? 1 : 0)
    }

    private static func lines(_ s: String) -> [String] { s.components(separatedBy: "\n").map(CommunityText.trim).filter { !$0.isEmpty } }
    private static func head(_ p: CommunityPost) -> String { let t = CommunityText.trim(p.title); return t.isEmpty ? lines(p.content).first ?? "" : t }
    private static func snippet(_ p: CommunityPost) -> String { let h = head(p); return lines(p.content).filter { $0 != h }.joined(separator: " ") }
}
