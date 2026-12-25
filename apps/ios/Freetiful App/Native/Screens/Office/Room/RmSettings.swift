import SwiftUI

/// 채팅방 설정 — 배경화면 · 알림음 · 입력창 잠금 · 데이터 · 나가기(웹 RoomDrawer 의 RoomSettings)
struct RmSettingsScreen: View {
    let roomId: String
    @State private var last: OtRoom?
    @State private var exporting = false
    @State private var height: CGFloat = 0
    private var store: OtStore { .shared }
    private var room: OtRoom? { store.room(roomId) ?? last }

    var body: some View {
        ScrollView {
            if let room {
                VStack(alignment: .leading, spacing: 0) {
                    head(room)
                    FTBand()
                    title("채팅방 설정")
                    row("현재 채팅방 배경화면") { RmWallpaper.open(roomId) } tail: {
                        RoundedRectangle(cornerRadius: 5, style: .continuous).fill(OtWallpaper(room.prefs.wallpaper).color)
                            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Color.ftDash, lineWidth: 1)).frame(width: 20, height: 28)
                    }
                    row("현재 채팅방 알림음", action: nil) { Text(room.prefs.muted ? "꺼짐" : "기본").ft(14.5, .regular, .ftHint).contentTransition(.opacity) }
                    row("현재 채팅방 입력창 잠금", action: nil) {
                        FTToggle(isOn: Binding { room.prefs.inputLocked } set: { lock($0) }).accessibilityLabel("입력창 잠금")
                    }
                    FTBand().padding(.top, 8)
                    title("채팅방 데이터")
                    row("채팅방 데이터 관리") { RmNav.push("/chat/office/\(roomId)/media?kind=file") } tail: {
                        HStack(spacing: 4) {
                            Text(OtFormat.bytes(room.detail?.dataBytes ?? 0)).ft(14.5, .regular, .ftHint, ls: 0)
                            OfIcon("arrowRight", 14, .ftMute)
                        }
                    }
                    row("대화 내용 내보내기", action: export) {
                        if exporting { ProgressView().controlSize(.small) } else { OfIcon("arrowRight", 14, .ftMute) }
                    }
                    Spacer(minLength: 40)
                    leave(room)
                }
                .frame(minHeight: height, alignment: .top)
                .ftReadable()
            } else { ProgressView().frame(maxWidth: .infinity).padding(.top, 120) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height - $0.safeAreaInsets.top - $0.safeAreaInsets.bottom } action: { height = $0 }
        .ftBar("채팅방 설정")
        .onChange(of: store.room(roomId), initial: true) { _, next in if let next { last = next } }
        .task { if store.room(roomId)?.hasDetail != true { await store.loadDetail(roomId) } }
    }

    private func head(_ room: OtRoom) -> some View {
        HStack(spacing: 12) {
            OtRoomFace(room, 48)
            Text(room.title).ft(17, .bold, .ftInk, lh: 1.35).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            if room.detail?.canRename == true, !room.isDm { OfLinePill(title: "편집", height: 32, size: 13.5) { RmRename.open(room) } }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 20)
    }
    private func title(_ text: String) -> some View { Text(text).ft(13, .semibold, .ftHint, ls: -0.2).padding(.horizontal, 20).padding(.top, 20).padding(.bottom, 4) }

    @ViewBuilder private func row<Tail: View>(_ text: String, action: (() -> Void)?, @ViewBuilder tail: () -> Tail) -> some View {
        let label = HStack(spacing: 10) {
            Text(text).ft(16, .medium, .ftInk, ls: -0.3)
            Spacer(minLength: 0)
            tail()
        }
        .padding(.horizontal, 20).frame(height: 54).contentShape(Rectangle())
        if let action { Button { FTHaptic.tap(); action() } label: { label }.buttonStyle(FTRowPress()) } else { label }
    }
    private func row<Tail: View>(_ text: String, _ action: @escaping () -> Void, @ViewBuilder tail: () -> Tail) -> some View { row(text, action: action, tail: tail) }

    @ViewBuilder private func leave(_ room: OtRoom) -> some View {
        if room.isDefault {
            Text("기본 채팅방은 모든 사내 계정이 함께 있어 나갈 수 없어요.").ft(13, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.bottom, 20)
        } else {
            HStack(spacing: FT.buttonGap) {
                if !room.isMemo, !room.isDm { FTButton("초대 거부 및 나가기", .secondary) { RmLeave.ask(room, reject: true) } }
                FTButton("채팅방 나가기") { RmLeave.ask(room) }
            }
            .padding(.horizontal, 20).padding(.bottom, 16)
        }
    }

    private func lock(_ on: Bool) {
        Task { if await store.prefs(roomId: roomId, inputLocked: on) { ofToast(on ? "입력창을 잠갔어요" : "입력창 잠금을 풀었어요") } }
    }
    /// 대화를 글 파일로 — 공유 창에서 저장하거나 보낸다
    private func export() {
        guard !exporting else { return }
        withAnimation(.ftSnappy) { exporting = true }
        Task {
            let r = await OfficeAPI.call("export", ["room_id": roomId], timeout: 30)
            withAnimation(.ftSnappy) { exporting = false }
            guard let j = r.j else { if !r.cancelled { ofToast(r.fail?.say("내보내지 못했어요") ?? "내보내지 못했어요", error: true) }; return }
            guard let file = RmShare.file(j.name.s ?? "대화.txt", Data(j["text"].str.utf8)) else { ofToast("저장하지 못했어요", error: true); return }
            let count = j["count"].int
            RmShare.present([file]) { done in
                try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
                if done { ofToast("대화 \(count.comma)개를 저장했어요") }
            }
        }
    }
}

/// 파일 만들어 공유 창으로
@MainActor
enum RmShare {
    /// 임시 자리에 그 이름 그대로 — 다 쓰면 담긴 폴더째 지운다
    static func file(_ name: String, _ data: Data) -> URL? {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("rm-" + UUID().uuidString, isDirectory: true)
        let clean = name.map { "/:\\\0".contains($0) ? "_" : $0 }
        let url = dir.appendingPathComponent(clean.isEmpty ? "file" : String(clean.suffix(120)))
        do {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try data.write(to: url)
            return url
        } catch { return nil }
    }
    static func present(_ items: [Any], from view: UIView? = nil, done: @escaping (Bool) -> Void = { _ in }) {
        guard let top = FTNav.shared.top else { done(false); return }
        let sheet = UIActivityViewController(activityItems: items, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, ok, _, _ in done(ok) }
        let base = view ?? top.view!
        sheet.popoverPresentationController?.sourceView = base
        sheet.popoverPresentationController?.sourceRect = view?.bounds ?? CGRect(x: base.bounds.midX, y: 60, width: 1, height: 1)
        top.present(sheet, animated: true)
    }
}

// MARK: - 시트

@MainActor
enum RmWallpaper {
    static func open(_ roomId: String) { FTDialog.present { _ in RmWallpaperSheet(roomId: roomId) } }
}
private struct RmWallpaperSheet: View {
    let roomId: String
    var body: some View {
        let now = OtWallpaper(OtStore.shared.room(roomId)?.prefs.wallpaper)
        FTSheet("배경화면") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 16) {
                ForEach(OtWallpaper.allCases) { w in
                    let on = w == now
                    Button {
                        guard !on else { return }
                        FTHaptic.select()
                        Task { await OtStore.shared.prefs(roomId: roomId, wallpaper: w.rawValue) }
                    } label: {
                        VStack(spacing: 7) {
                            sample(w, on)
                            Text(w.label).ft(13, on ? .bold : .medium, on ? .ftInk : .ftInk3)
                        }
                    }
                    .buttonStyle(FTPress(scale: 0.97)).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .animation(.ftSnappy, value: now)
        }
    }
    private func sample(_ w: OtWallpaper, _ on: Bool) -> some View {
        GeometryReader { box in
            VStack(spacing: 6) {
                bubble(box.size.width * 0.52, Color(ft: 0xF1F2F4), .leading)
                bubble(box.size.width * 0.4, .ftBlue, .trailing)
                bubble(box.size.width * 0.33, Color(ft: 0xF1F2F4), .leading)
            }
            .padding(10).frame(maxHeight: .infinity)
        }
        .aspectRatio(0.72, contentMode: .fit)
        .background(w.color, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: on ? 2.5 : 1) }
        .overlay(alignment: .topTrailing) {
            if on { OfIcon("check", 12, .white).frame(width: 20, height: 20).background(Color.ftBlue, in: Circle()).padding(7).transition(.scale(scale: 0.4).combined(with: .opacity)) }
        }
    }
    private func bubble(_ width: CGFloat, _ color: Color, _ side: Alignment) -> some View {
        Capsule().fill(color).overlay(Capsule().strokeBorder(.black.opacity(0.05), lineWidth: 0.5)).frame(width: width, height: 12).frame(maxWidth: .infinity, alignment: side)
    }
}

@MainActor
enum RmRename {
    static func open(_ room: OtRoom) {
        FTDialog.present { close in
            RmNameSheet(name: room.name) { name in
                guard await OtStore.shared.rename(roomId: room.id, name: name) else { return }
                close(nil)
            }
        }
    }
}
private struct RmNameSheet: View {
    @State var name: String
    let save: (String) async -> Void
    @State private var busy = false
    private var clean: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        FTSheet("채팅방 이름") {
            VStack(alignment: .trailing, spacing: 6) {
                FTField(nil, "채팅방 이름", text: $name, limit: OtLimit.roomName, submit: .done, onSubmit: run)
                Text("\(name.count)/\(OtLimit.roomName)").ft(12.5, .regular, .ftHint, ls: 0)
            }
            .rmAutofocus()
        } footer: {
            FTButton("저장", loading: busy, enabled: !clean.isEmpty && !busy, action: run)
        }
    }
    private func run() {
        guard !clean.isEmpty, !busy else { return }
        busy = true
        Task { await save(clean); busy = false }
    }
}
