import SwiftUI

/// 캘린더 + › 구글 시트 일정 — 어느 시트(탭)에 넣을지 고르면, 고른 날이 채워진 새 줄 양식으로 바뀐다
struct WsCalSheetAdd: View {
    static func show(day: CalDay, targets: [WsCalTarget], added: @escaping () -> Void) {
        FTDialog.present { close in WsCalSheetAdd(day: day, targets: targets.isEmpty ? nil : targets, added: added) { close(nil) } }
    }

    let day: CalDay
    @State var targets: [WsCalTarget]?
    let added: () -> Void
    let close: () -> Void
    @State private var q = ""
    /// 여는 중인 칸(파일|탭)
    @State private var busy: String?
    @State private var picked: (target: WsCalTarget, sheet: WsSheet)?

    private var when: String { "\(day.parts.m)월 \(day.parts.d)일" }

    var body: some View {
        if let picked {
            WsRowEditor(file: picked.target.id, url: picked.target.url, sheet: picked.sheet, row: nil, editable: true, canDelete: false,
                        preset: picked.sheet.col(.date).map { [$0: day.ymd] } ?? [:],
                        kicker: picked.target.title + (picked.target.tabs.count > 1 ? " › \(picked.sheet.name)" : ""), addTitle: "새 일정", added: "구글 시트에 \(when) 일정을 넣었어요") { act in
                if case .saved = act { added() }
                close()
            }
            .transition(.opacity)
        } else { choose.transition(.opacity) }
    }

    private var choose: some View {
        let list = found
        return FTSheet(inset: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(when) · 구글 시트 일정").ft(12.5, .semibold, .ftHint)
                    Text("어느 시트에 넣을까요?").ft(20, .bold, .ftInk, ls: -0.4)
                }
                .padding(.horizontal, 24)
                if (targets?.count ?? 0) > 6 { WsSearch(hint: "시트 이름 찾기", text: $q).padding(.horizontal, 24).padding(.top, 14) }
                Group {
                    if targets == nil { note("불러오는 중…") }
                    else if list.isEmpty { note(q.trimmingCharacters(in: .whitespaces).isEmpty ? "일정을 넣을 수 있는 시트가 없어요.\n워크스페이스에 날짜 칸이 있는 내 직함 시트가 있어야 해요." : "찾는 시트가 없어요") }
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, t in row(t, i) }
                }
                .padding(.top, 8)
            }
        } footer: { FTButton("닫기", .secondary, action: close) }
        .task {
            // 미리 받은 게 있어도 한 번 새로 — 다른 분이 막 붙인 시트
            let r = await OfficeAPI.call("ws_cal_targets", timeout: 30)
            if let j = r.j { withAnimation(.ftOut(0.3)) { targets = j.targets.arr.map(WsCalTarget.init).filter { !$0.tabs.isEmpty } } }
            else if targets == nil, !r.cancelled { targets = []; ofToast(r.fail?.say("시트 목록을 못 불러왔어요") ?? "시트 목록을 못 불러왔어요", error: true) }
        }
    }
    private func note(_ s: String) -> some View {
        Text(s).ft(14.5, .regular, .ftHint, lh: 1.6).multilineTextAlignment(.center).padding(.horizontal, 24).padding(.vertical, 28).frame(maxWidth: .infinity)
    }
    private var found: [WsCalTarget] {
        let term = q.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return (targets ?? []).filter { t in term.isEmpty || ([t.title, t.folder ?? ""] + t.tabs.map(\.name) + t.roles).joined(separator: " ").lowercased().contains(term) }
    }

    /// 시트 하나 = 한 줄. 날짜 탭이 여럿이면 줄 아래 칩(누른 탭에 넣는다)
    private func row(_ t: WsCalTarget, _ i: Int) -> some View {
        let one = t.tabs.count == 1, sub = [t.roles.joined(separator: "·"), t.folder ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let head = HStack(spacing: 12) {
            WsBadge(icon: "excel", fg: Color(ft: 0x0F9D58), bg: Color(ft: 0x0F9D58, 0.12))
            VStack(alignment: .leading, spacing: 3) {
                Text(t.title).ft(15.5, .semibold, .ftInk, lh: 1.35, ls: -0.3).lineLimit(2).multilineTextAlignment(.leading)
                if !sub.isEmpty { Text(sub).ft(13, .regular, .ftHint).lineLimit(1) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if one { if busy == key(t, t.tabs[0].name) { Text("여는 중…").ft(13, .regular, .ftHint) } else { OfIcon("arrowRight", 16, .ftMute) } }
        }
        return VStack(alignment: .leading, spacing: 10) {
            if one {
                Button { FTHaptic.tap(); Task { await pick(t, t.tabs[0].name) } } label: { head.padding(.horizontal, 24).padding(.vertical, 13) }.buttonStyle(FTRowPress())
            } else {
                head.padding(.horizontal, 24).padding(.top, 13)
                FTFlow(gap: 6, lineGap: 6) {
                    ForEach(t.tabs) { tab in
                        let opening = busy == key(t, tab.name)
                        WsChip(title: opening ? "여는 중…" : tab.name, on: opening) { Task { await pick(t, tab.name) } }
                    }
                }
                .ftGlassGroup(4)
                .padding(.leading, 78).padding(.trailing, 24).padding(.bottom, 13)
            }
        }
        .overlay(alignment: .top) { if i > 0 { Color(ft: 0xEEF0F3).frame(height: 1).padding(.horizontal, 24) } }
        .opacity(busy != nil && busy?.hasPrefix("\(t.id)|") != true ? 0.5 : 1)
        .disabled(busy != nil)
        .animation(.easeOut(duration: 0.15), value: busy)
    }
    private func key(_ t: WsCalTarget, _ tab: String) -> String { "\(t.id)|\(tab)" }

    private func pick(_ t: WsCalTarget, _ tab: String) async {
        guard busy == nil else { return }
        busy = key(t, tab)
        let r = await OfficeAPI.call("ws_file", ["file_id": t.id, "refresh": false], timeout: 45)
        busy = nil
        guard !r.cancelled else { return }
        guard let j = r.j else { ofToast(r.fail?.say("시트를 열지 못했어요") ?? "시트를 열지 못했어요", error: true); return }
        guard let sheet = WsFileView(j).sheets.first(where: { $0.name == tab }) else { ofToast("그 탭을 찾지 못했어요", error: true); return }
        guard sheet.canEdit else { ofToast("이 시트에는 줄을 넣을 수 없어요", error: true); return }
        withAnimation(.ftOut(0.3)) { picked = (t, sheet) }
    }
}
