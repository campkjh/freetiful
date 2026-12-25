import SwiftUI

/// 드라이브 둘러보기 — 폴더로 들어가며 시트나 폴더를 고른다(사진첩은 폴더만)
struct WsDriveBrowser: View {
    private struct Item: Identifiable {
        let id: String, title: String, kind: String
        var order: Int { ["folder": 0, "sheet": 1, "excel": 2][kind] ?? 3 }
        init(_ j: J) { id = j.id.str; title = j.title.str; kind = j.kind.str }
    }
    private struct Step: Equatable { let id: String?; let title: String }

    let role: String
    let media: Bool
    let added: Set<String>
    let add: (_ id: String, _ title: String) async -> Bool
    @State private var path = [Step(id: nil, title: "내 드라이브")]
    @State private var items: [Item]?
    @State private var error: String?
    @State private var busy: String?
    @State private var done: Set<String> = []

    private var here: Step { path[path.count - 1] }
    private func has(_ id: String?) -> Bool { id.map { added.contains($0) || done.contains($0) } ?? false }
    /// 지금 폴더나 그 위 폴더가 이미 연결됨 — 안의 시트를 따로 넣을 필요가 없다
    private var covered: Bool { !media && path.contains { has($0.id) } }

    var body: some View {
        FTSheet(inset: 0) {
            VStack(alignment: .leading, spacing: 0) {
                head.padding(.horizontal, 24)
                if path.count > 2 { Text(path.map(\.title).joined(separator: " › ")).ft(12.5, .regular, .ftMute).lineLimit(1).truncationMode(.head).padding(.horizontal, 24).padding(.top, 6) }
                list.padding(.top, 12)
            }
            .officeTall()
        }
        .task(id: here) { await load() }
    }

    private var head: some View {
        HStack(spacing: 8) {
            if path.count > 1 {
                Button { FTHaptic.tap(); withAnimation(.ftSnappy) { _ = path.removeLast() } } label: { OfIcon("back", 22).frame(width: 40, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.88)).padding(.leading, -10).accessibilityLabel("위 폴더")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("\(role)에 \(media ? "사진첩 연결" : "연결")").ft(12.5, .semibold, .ftPrimary)
                Text(here.title).ft(19, .bold, .ftInk, ls: -0.4).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let id = here.id {
                if media ? has(id) : covered { ok(media ? "사진첩 연결됨" : "폴더 연결됨") }
                else { WsChip(title: busy == id ? "…" : media ? "이 폴더를 사진첩으로" : "이 폴더 통째로", on: true) { Task { await put(id, here.title) } }.disabled(busy != nil) }
            }
        }
        .frame(minHeight: 46)
    }
    private func ok(_ text: String) -> some View {
        HStack(spacing: 3) { OfIcon("check", 15, .ftGreen); Text(text).ft(13, .bold, .ftGreen) }.fixedSize().transition(.scale(scale: 0.8).combined(with: .opacity))
    }

    @ViewBuilder private var list: some View {
        if let error { WsNote(icon: "warning", text: error).padding(.horizontal, 24) }
        else if let items {
            if items.isEmpty { WsNote(icon: "folder", text: "비어 있는 폴더예요").padding(.horizontal, 24) }
            LazyVStack(spacing: 0) { ForEach(Array(items.enumerated()), id: \.element.id) { i, it in row(it, i) } }.transition(.opacity)
        } else {
            VStack(spacing: 8) { ForEach(0..<5, id: \.self) { _ in FTSkeleton(nil, 56, radius: 14) } }.padding(.horizontal, 24)
        }
    }
    @ViewBuilder private func row(_ it: Item, _ i: Int) -> some View {
        let folder = it.kind == "folder", can = media ? folder : folder || it.kind == "sheet"
        let line = HStack(spacing: 12) {
            HStack(spacing: 12) {
                WsBadge(icon: folder ? "folder" : it.kind == "other" ? "file" : "excel", fg: can ? .ftPrimary : .ftHint, bg: can ? Color(ft: 0xEDF4FF) : .ftFill)
                VStack(alignment: .leading, spacing: 3) {
                    Text(it.title).ft(15.5, .semibold, can ? .ftInk : .ftHint, lh: 1.35, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                    Text(folder ? "폴더" : media ? "폴더를 골라 주세요" : it.kind == "sheet" ? "구글 시트" : it.kind == "excel" ? "엑셀 파일 — 구글 시트로 변환하면 연결돼요" : "시트가 아니에요").ft(13, .regular, .ftHint).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .allowsHitTesting(false).accessibilityHidden(folder)
            if can {
                if has(it.id) { ok("연결됨") }
                else if covered, !folder { Text("폴더로 연결됨").ft(12.5, .semibold, .ftMute).fixedSize() }
                else { WsChip(title: busy == it.id ? "…" : "추가", on: true) { Task { await put(it.id, it.title) } }.disabled(busy != nil).accessibilityLabel("\(it.title) 추가") }
            }
            if folder { OfIcon("arrowRight", 16, .ftMute).allowsHitTesting(false) }
        }
        .padding(.horizontal, 24).padding(.vertical, 12)
        // 줄 전체가 폴더로 들어가는 단추 — [추가]는 그 위에 따로 놓인다
        line.background {
            if folder {
                Button { FTHaptic.tap(); withAnimation(.ftSnappy) { path.append(Step(id: it.id, title: it.title)) } } label: { Color.clear.contentShape(Rectangle()) }
                    .buttonStyle(FTRowPress()).accessibilityLabel("\(it.title), 폴더")
            }
        }
        .overlay(alignment: .top) { if i > 0 { Color(ft: 0xEEF0F3).frame(height: 1).padding(.horizontal, 24) } }
    }

    private func load() async {
        items = nil; error = nil
        let r = await OfficeAPI.call("ws_browse", here.id.map { ["folder_id": $0] } ?? [:], timeout: 45)
        guard !r.cancelled, !Task.isCancelled else { return }
        withAnimation(.ftOut(0.3)) {
            if let j = r.j { items = j["items"].arr.map(Item.init).sorted { $0.order != $1.order ? $0.order < $1.order : $0.title.localizedStandardCompare($1.title) == .orderedAscending } }
            else { error = r.fail?.say("드라이브를 읽지 못했어요") }
        }
    }
    private func put(_ id: String, _ title: String) async {
        guard busy == nil else { return }
        busy = id
        let ok = await add(id, title)
        withAnimation(.ftSnappy) { busy = nil; if ok { done.insert(id) } }
    }
}
