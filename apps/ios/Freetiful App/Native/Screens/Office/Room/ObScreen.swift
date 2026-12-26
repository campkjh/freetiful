import SwiftUI

/// 회사 판 — 서랍 '노션' 탭 속(웹 board/OfficeBoard). 서랍의 LazyVStack 안에 그대로 편다
struct ObBoardView: View {
    @Bindable var store: ObStore

    var body: some View {
        if let board = store.board {
            RmSegment(items: ObStore.Page.allCases.map { ($0, $0.rawValue) }, selection: $store.page)
                .padding(.horizontal, 16).padding(.top, 2).padding(.bottom, 4)
            if board.pending > 0 || store.busy { strip(board).transition(.opacity) }
            switch store.page {
            case .todo: ObTodoPage(store: store, board: board)
            case .status: ObStatusPage(store: store, board: board)
            case .timeline: ObTimelinePage(months: board.months)
            case .contrib: ObContribPage(c: board.contrib)
            }
            if !board.readTo.isEmpty {
                Text("\(board.readTo) 글까지 정리했어요").ft(12, .regular, .ftMute).frame(maxWidth: .infinity).padding(.top, 18)
            }
        } else if store.failed {
            VStack(spacing: 12) {
                Text("판을 불러오지 못했어요").ft(14, .regular, .ftHint)
                RmChip(title: "다시 시도") { store.retry() }
            }
            .frame(maxWidth: .infinity).padding(.vertical, 40).ftRise(0, distance: 8)
        } else {
            VStack(spacing: 10) {
                FTSkeleton(nil, 40, radius: 12)
                FTSkeleton(nil, 34, radius: 17)
                ForEach(0..<4, id: \.self) { _ in FTSkeleton(nil, 74, radius: 16) }
            }
            .padding(.horizontal, 16).padding(.top, 2)
        }
    }

    /// 아직 안 읽은 새 글 — 누르면 AI 가 읽어 정리한다
    private func strip(_ board: ObBoard) -> some View {
        Button { FTHaptic.tap(); store.analyze() } label: {
            HStack(spacing: 8) {
                if store.busy { ProgressView().controlSize(.small).tint(.ftBlue) } else { OfIcon("twinkle", 16, .ftBlueDeep) }
                Text(store.busy ? "푸리링이 새 대화를 읽고 정리하는 중…" : "아직 정리 안 된 새 글 \(board.pending.comma)개 — 눌러서 푸리링으로 정리")
                    .ft(13.5, .semibold, .ftBlueDeep, lh: 1.4, ls: -0.3).multilineTextAlignment(.leading).contentTransition(.opacity)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14).padding(.vertical, 8).frame(minHeight: 40)
            .ftButtonGlass(Color(ft: 0x3182F6, 0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98)).disabled(store.busy)
        .padding(.horizontal, 16).padding(.top, 8)
    }
}

/// 아래 떠 있는 유리 단추 — 가운데 'AI로 정리' · 오른쪽 '할 일 넣기'
struct ObFloating: View {
    let store: ObStore
    var body: some View {
        ZStack {
            Button { FTHaptic.tap(); store.analyze() } label: {
                HStack(spacing: 7) {
                    if store.busy { ProgressView().controlSize(.small).tint(.ftInk3) } else { OfIcon("twinkle", 18, .ftInk) }
                    Text("푸리링으로 정리").ft(15, .semibold, .ftInk, ls: -0.3)
                }
                .padding(.horizontal, 20).frame(height: 46).contentShape(Capsule())
                .ftGlass(Capsule(), interactive: true)
            }
            .buttonStyle(.plain).disabled(store.busy)
            HStack {
                Spacer()
                Button { FTHaptic.tap(); ObSheets.edit(nil, store) } label: {
                    OfIcon("plus", 22, .ftInk).frame(width: 50, height: 50).contentShape(Circle()).ftGlass(Circle(), interactive: true)
                }
                .buttonStyle(.plain).accessibilityLabel("할 일 넣기")
            }
        }
        .padding(.horizontal, 16).padding(.bottom, 14)
    }
}
