import PhotosUI
import SwiftUI

/// 입력창 왼쪽 [+] — 최근 사진과 보낼 것 · 볼 것 모음
@MainActor
enum OtPlus {
    static func open(_ model: OtRoomModel) {
        OtSheet.present(0.5) { close in
            OtPlusSheet(model: model) { act in close { run(act, model) } }
        }
    }

    static func run(_ act: OtPlusSheet.Act, _ model: OtRoomModel) {
        let id = model.id
        switch act {
        case .send(let list): model.send(files: list)
        case .camera: Task { model.send(files: await OtPick.camera()) }
        case .photo: Task { model.send(files: await OtPick.album()) }
        case .scan: Task { model.send(files: await OtPick.scan()) }
        case .file: OtFileSheet.open(model)
        case .schedule: if model.talk.v2 { OtSchedule.open(model) } else { ofToast("예약 메시지는 준비 중이에요") }
        case .bookmarks: if model.talk.v2 { OtSheets.bookmarks(roomId: id) } else { ofToast("책갈피는 준비 중이에요") }
        case .account: OtBoard.open(roomId: id, tab: "account")
        case .board: OtBoard.open(roomId: id, tab: "free")
        case .issues: OtBoard.open(roomId: id, tab: "issues")
        case .files: OtBoard.open(roomId: id, tab: "files")
        case .notice: model.goNotice()
        case .calendar: FTNav.shared.push("/chat?office=schedule&from=chat")
        case .summary: OtSheets.summary(roomId: id)
        case .members: model.openDrawer()
        case .capture: model.startCapture([])
        case .days: OtRoomSheets.days(model)
        case .toolbar: model.stage?.focus()
        }
    }
}

struct OtPlusSheet: View {
    enum Act {
        case send([OtUpload])
        case photo, file, schedule, account, notice, bookmarks, calendar, board, summary, issues, files, members, scan, capture, days, toolbar, camera
    }
    private struct Row { let act: Act, title: String, icon: String, color: UInt32 }
    let model: OtRoomModel
    let run: (Act) -> Void
    @State private var picked: [PhotosPickerItem] = []
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("최근 사진").ft(16, .bold)
                    Spacer(minLength: 8)
                    Button { send() } label: {
                        ZStack {
                            Text("전송\(picked.isEmpty ? "" : " \(picked.count)")").ft(13, .bold, picked.isEmpty ? .ftMute : .white).monospacedDigit().contentTransition(.numericText()).opacity(loading ? 0 : 1)
                            if loading { ProgressView().tint(.white).controlSize(.mini) }
                        }
                        .padding(.horizontal, 14).frame(height: 30).background(picked.isEmpty ? Color.ftFill : .ftBlue, in: Capsule()).padding(.vertical, 7).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.95)).disabled(picked.isEmpty || loading).animation(.ftSnappy, value: picked.count)
                }
                .padding(.leading, 20).padding(.trailing, 16).padding(.top, 22).padding(.bottom, 6)
                HStack(spacing: 4) {
                    Button { FTHaptic.tap(); run(.camera) } label: {
                        OfIcon("camera", 30, .white).frame(width: 96, height: 96).background(Color(ft: 0xC9CCD1), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.96)).accessibilityLabel("사진 찍기").padding(.leading, 12)
                    // 시스템이 그려 주는 최근 사진 줄 — 사진첩 허락 없이도 보이고, 고른 것만 앱에 온다
                    PhotosPicker(selection: $picked, maxSelectionCount: OtLimit.filesAtOnce, selectionBehavior: .continuousAndOrdered, matching: .any(of: [.images, .videos]), preferredItemEncoding: .current) { EmptyView() }
                        .photosPickerStyle(.compact)
                        .photosPickerDisabledCapabilities([.search, .collectionNavigation, .stagingArea, .selectionActions])
                        .photosPickerAccessoryVisibility(.hidden, edges: .all)
                        .frame(height: 96)
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: 10, bottomLeadingRadius: 10, style: .continuous))
                }
                .disabled(loading).padding(.bottom, 12)
                ForEach(groups.indices, id: \.self) { g in
                    Rectangle().fill(Color(uiColor: OtColor.line)).frame(height: 0.5)
                    VStack(spacing: 0) { ForEach(groups[g], id: \.title) { row($0) } }.padding(.vertical, 6)
                }
                toolCard
            }
            .padding(.bottom, 18)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var groups: [[Row]] {
        let all = [
            [Row(act: .photo, title: "사진", icon: "picture", color: 0x2FCB6E), Row(act: .file, title: "파일", icon: "file", color: 0x9DA3AD), Row(act: .schedule, title: "예약메시지", icon: "calendarClock", color: 0xA970FF)],
            [Row(act: .account, title: "계정정보", icon: "key", color: 0x2FCB6E), Row(act: .notice, title: "공지", icon: "loudspeaker", color: 0xFF5F6D), Row(act: .bookmarks, title: "책갈피", icon: "bookmark", color: 0xF5B800)],
            [Row(act: .calendar, title: "일정", icon: "calendarCheck", color: 0x3B8BFF), Row(act: .board, title: "게시판", icon: "board", color: 0x3B8BFF), Row(act: .summary, title: "AI 정리", icon: "robot", color: 0x2FCB6E), Row(act: .issues, title: "AI 이슈", icon: "twinkle", color: 0xFF5F6D)],
            [Row(act: .files, title: "사내 파일함", icon: "folderCloud", color: 0x3B8BFF), Row(act: .members, title: "대화상대", icon: "userTwo", color: 0x2FCB6E), Row(act: .scan, title: "문서 스캔", icon: "scan", color: 0xFF5F6D), Row(act: .capture, title: "캡처", icon: "crop", color: 0x9DA3AD), Row(act: .days, title: "날짜로 이동", icon: "calendar31", color: 0x3B8BFF)],
        ]
        // 1:1 은 AI 가 읽지 않아 계정정보 · AI 이슈가 늘 비어 있다
        return model.isDm ? all.map { $0.filter { $0.title != "계정정보" && $0.title != "AI 이슈" } } : all
    }
    private func row(_ r: Row) -> some View {
        Button { FTHaptic.tap(); run(r.act) } label: {
            HStack(spacing: 14) {
                OfIcon(r.icon, 21, Color(ft: r.color))
                Text(r.title).ft(15.5, .medium)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 20).frame(height: 48).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }
    private var toolCard: some View {
        Button { FTHaptic.tap(); run(.toolbar) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("맞춤법, 번역 그리고 AI 분류까지!").ft(14, .bold)
                    HStack(spacing: 2) { Text("툴바 써보기").ft(12.5, .regular, Color(uiColor: OtColor.ink3)); OfIcon("arrowRight", 10, Color(uiColor: OtColor.ink3)) }
                }
                Spacer(minLength: 0)
                ZStack(alignment: .topLeading) {
                    OfIcon("spell", 18, Color(ft: 0x9DA3AD)).offset(y: 2)
                    OfIcon("robot", 22, Color(ft: 0x3B8BFF)).offset(x: 13, y: 6)
                    OfIcon("translate", 16, Color(ft: 0x2FCB6E)).offset(x: 30, y: 10)
                }
                .frame(width: 46, height: 30, alignment: .topLeading)
            }
            .padding(.horizontal, 14).padding(.vertical, 13).background(Color(uiColor: OtColor.field), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98)).padding(.horizontal, 12).padding(.top, 6)
    }
    private func send() {
        guard !loading, !picked.isEmpty else { return }
        FTHaptic.tap()
        loading = true
        Task {
            let list = await OtPick.read(picked)
            loading = false
            run(.send(list))
        }
    }
}

/// '파일' — 고르는 길 넷과 최근에 보낸 파일, 이 방에 올라온 파일에서 다시 보내기
struct OtFileSheet: View {
    let model: OtRoomModel
    let close: ((() -> Void)?) -> Void
    @State private var recent = OtRecentFiles.list
    @State private var cloud = false
    @State private var stored: [OtMessage]?

    static func open(_ model: OtRoomModel) { OtSheet.present(0.6) { close in OtFileSheet(model: model, close: close) } }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                OtSheetHead(cloud ? "사내 파일함" : "파일")
                if cloud { shelf } else { ways; recents }
            }
            .padding(.bottom, 18)
        }
        .animation(.ftOut(0.24), value: cloud)
    }

    @ViewBuilder
    private var ways: some View {
        way("file", "파일에서 선택") { close { Task { model.send(files: await OtPick.files()) } } }
        way("picture", "앨범에서 선택") { close { Task { model.send(files: await OtPick.album()) } } }
        way("folderCloud", "사내 파일함에서 선택") { cloud = true; Task { await load() } }
        way("scan", "문서 스캔") { close { Task { model.send(files: await OtPick.scan()) } } }
    }
    private func way(_ icon: String, _ title: String, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: {
            HStack(spacing: 14) {
                OfIcon(icon, 21)
                Text(title).ft(15.5, .medium)
                Spacer(minLength: 0)
                OfIcon("arrowRight", 14, Color(uiColor: OtColor.ink4))
            }
            .padding(.leading, 24).padding(.trailing, 20).frame(height: 52).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }

    @ViewBuilder
    private var recents: some View {
        Rectangle().fill(Color(uiColor: OtColor.line)).frame(height: 0.5).padding(.top, 8)
        HStack {
            Text("최근에 보낸 파일").ft(14, .bold)
            Spacer(minLength: 8)
            Button { FTHaptic.tap(); OtRecentFiles.clear(); withAnimation(.ftOut(0.2)) { recent = [] } } label: {
                Text("전체 삭제").ft(12.5, .semibold, Color(uiColor: OtColor.ink3)).padding(.horizontal, 11).frame(height: 28)
                    .overlay(Capsule().strokeBorder(Color(uiColor: OtColor.line))).padding(.vertical, 8).contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.95)).disabled(recent.isEmpty).opacity(recent.isEmpty ? 0.6 : 1)
        }
        .padding(.leading, 24).padding(.trailing, 20).padding(.top, 8)
        if recent.isEmpty {
            Text("최근에 보낸 파일이 없습니다.").ft(14, .regular, Color(uiColor: OtColor.ink4)).frame(maxWidth: .infinity).padding(.top, 34).padding(.bottom, 10)
        }
        ForEach(recent) { item in
            let a = item.file
            row(a, sub: a.sizeLabel, trailing: "paperPlane") {
                OfIcon(a.kind == .image ? "picture" : a.isVideo ? "video" : ["xls", "xlsx", "csv"].contains(OtFileKind.ext(a.name)) ? "excel" : "file", 19, Color(uiColor: OtColor.ink2))
            }
        }
    }

    @ViewBuilder
    private var shelf: some View {
        Button { FTHaptic.tap(); cloud = false } label: {
            HStack(spacing: 6) { OfIcon("back", 14, Color(uiColor: OtColor.ink3)); Text("파일 고르기로").ft(14, .regular, Color(uiColor: OtColor.ink3)) }
                .padding(.horizontal, 24).frame(height: 44).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.97))
        if let stored {
            if stored.isEmpty { Text("이 방에 올라온 파일이 없어요").ft(14, .regular, Color(uiColor: OtColor.ink3)).frame(maxWidth: .infinity).padding(.vertical, 30) }
            ForEach(stored, id: \.id) { m in
                if let a = m.attachment {
                    row(a, sub: "\(a.sizeLabel) · \(m.senderName)", trailing: nil) {
                        if a.kind == .image || a.isVideo { OtThumb(message: m, side: 42) } else { OfIcon("file", 19, Color(uiColor: OtColor.ink2)) }
                    }
                }
            }
        } else { ProgressView().frame(maxWidth: .infinity).padding(30) }
    }
    private func row<I: View>(_ a: OtAttachment, sub: String, trailing: String?, @ViewBuilder icon: () -> I) -> some View {
        Button { FTHaptic.tap(); close { model.resend([a]) } } label: {
            HStack(spacing: 12) {
                icon().frame(width: 42, height: 42).background(Color(uiColor: OtColor.field)).clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(a.name).ft(15, .semibold).lineLimit(1).truncationMode(.middle)
                    Text(sub).ft(12.5, .regular, Color(uiColor: OtColor.ink3)).lineLimit(1)
                }
                Spacer(minLength: 0)
                if let trailing { OfIcon(trailing, 17, Color(uiColor: OtColor.ink4)) }
            }
            .padding(.horizontal, 24).frame(minHeight: 60).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }
    private func load() async {
        guard stored == nil else { return }
        async let a = OfficeAPI.call("media", ["room_id": model.id, "kind": "file"])
        async let b = OfficeAPI.call("media", ["room_id": model.id, "kind": "image"])
        let all = await (a.j?.items.arr ?? []) + (b.j?.items.arr ?? [])
        withAnimation(.ftOut(0.2)) { stored = all.map(OtMessage.init).filter { $0.attachment != nil }.sorted { $0.createdAt > $1.createdAt } }
    }
}

/// 목록 속 작은 그림 — 사진은 그림, 동영상은 첫 장면과 재생 표시
struct OtThumb: View {
    let message: OtMessage
    let side: CGFloat
    @State private var image: UIImage?
    var body: some View {
        ZStack {
            Color(uiColor: OtColor.field)
            if let image { Image(uiImage: image).resizable().scaledToFill().frame(width: side, height: side).transition(.opacity) }
            if message.isVideo { OfIcon("play", side * 0.42, .white).shadow(color: .black.opacity(0.35), radius: 3) }
        }
        .frame(width: side, height: side).clipped()
        .task(id: message.id) {
            guard let a = message.attachment else { return }
            let px = Int(side * 3)
            if message.isVideo { image = await OtPoster.load(message, a) }
            else {
                let m = message
                image = await OtPictures.shared.load(a.path, px: px) {
                    if let url = await OtSigned.url(a, m.attachmentURL) { return url }
                    return await OtSigned.renew(m)
                }
            }
        }
    }
}
