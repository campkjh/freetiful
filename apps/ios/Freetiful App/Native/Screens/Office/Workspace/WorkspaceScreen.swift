import SwiftUI

/// 워크스페이스 — 위 = 직함 글자 탭, 아래 = 그 직함의 놓친 업무 · 나에게 온 업무 · 다가오는 일정 · 시트 · 사진첩
struct WorkspaceScreen: View {
    let query: [String: String]
    @Environment(\.ftScreen) private var screen
    private var store: WsStore { .shared }

    var body: some View {
        VStack(spacing: 0) {
            OfficeChipBar()
            tabs
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id("top")
                        content { id in withAnimation(.ftSlide()) { reader.scrollTo(id, anchor: .top) } }
                    }
                    .frame(maxWidth: 760, alignment: .leading).frame(maxWidth: .infinity)
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
                }
                .scrollIndicators(.hidden)
                .refreshable { await store.loadHome(); await store.loadRole(quiet: true) }
                .onChange(of: screen?.scrollToTop) { withAnimation(.ftSlide()) { reader.scrollTo("top", anchor: .top) } }
                .onChange(of: store.role) { reader.scrollTo("top", anchor: .top) }
            }
        }
        .background(Color.white)
        .officeFullWidth()
        .task(id: screen?.isVisible) { if screen?.isVisible != false { await store.open() } }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            if screen?.isVisible != false { Task { await store.loadRole(quiet: true) } }
        }
        .onChange(of: query, initial: true) { follow(query) }
        .onDisappear { store.stop() }
    }

    /// 캘린더 · 채팅 [바로가기] · 푸시가 가리키는 시트 줄이나 사진첩을 연다
    private func follow(_ q: [String: String]) {
        if let file = q["ws_file"]?.ofNil {
            FTNav.shared.push(FTRoutes.path("/office/sheet/\(file)", ["sheet": q["ws_sheet"], "r": q["ws_r"], "back": q["ws_back"]]))
        } else if let id = q["ws_m"], UUID(uuidString: id) != nil { Task { await album(id, q) } }
    }
    /// 볼 수 있는지 먼저 확인하고 연다. 폴더를 가리켰으면 사진첩 맨 위를 밑에 깔아 ← 로 돌아갈 수 있게
    private func album(_ id: String, _ q: [String: String]) async {
        let folder = q["ws_f"]?.ofNil.flatMap { f in q["ws_t"]?.ofNil.map { (id: f, ft: $0) } }
        let r = await WsAlbumModel.fetch(id, folder)
        guard let j = r.j else {
            if !r.cancelled { ofToast(r.fail?.code == "FORBIDDEN" ? "이 사진첩을 볼 권한이 없어요" : r.fail?.say("사진첩을 열지 못했어요") ?? "사진첩을 열지 못했어요", error: true) }
            return
        }
        let top = FTRoutes.path("/office/album/\(id)", ["title": j.source.title.text])
        guard let folder else { FTNav.shared.push(top, seed: j); return }
        FTNav.shared.push(top, animated: false)
        FTNav.shared.push(FTRoutes.path("/office/album/\(id)", ["f": folder.id, "t": folder.ft, "title": j.folder_name.text ?? "폴더", "up": j.source.title.text]))
    }
    private func setup() { FTNav.shared.push(FTRoutes.path("/office/setup", ["role": store.role])) }

    // MARK: 직함 글자 탭

    private var tabs: some View {
        HStack(spacing: 4) {
            ScrollViewReader { reader in
                ScrollView(.horizontal) {
                    HStack(spacing: 18) {
                        if store.home == nil, store.homeError == nil { ForEach(0..<4, id: \.self) { _ in FTSkeleton(40, 20, radius: 7).frame(height: 40) } }
                        ForEach(store.tabs) { c in tab(c).id(c.role) }
                    }
                    .padding(.leading, 16).padding(.trailing, 22)
                }
                .scrollIndicators(.hidden)
                .mask { HStack(spacing: 0) { Color.black; LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 22) } }
                .onChange(of: store.role, initial: true) { _, next in if let next { withAnimation(.ftSnappy) { reader.scrollTo(next) } } }
            }
            if store.me.canSetup {
                Button { FTHaptic.tap(); setup() } label: { OfIcon("setting", 22, .ftHint).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("구글 드라이브 연결 설정")
            }
        }
        .padding(.trailing, 8).padding(.top, 2).padding(.bottom, 4)
        .frame(minHeight: 50)
    }
    private func tab(_ c: WsRoleCard) -> some View {
        let on = c.role == store.role
        return Button {
            guard c.canView else { FTHaptic.warn(); ofToast("\(c.role) 워크스페이스는 \(c.role)·대표·CTO만 볼 수 있어요"); return }
            FTHaptic.select()
            withAnimation(.ftSnappy) { store.pick(c.role) }
        } label: {
            Text(c.role).ft(17, on ? .bold : .semibold, on ? .ftInk : .ftMute, ls: -0.3)
                .frame(height: 40).contentShape(Rectangle())
                .overlay(alignment: .topTrailing) { if c.role == store.me.role { Circle().fill(Color.ftPrimary).frame(width: 5, height: 5).offset(x: 7, y: 7) } }
        }
        .buttonStyle(FTPress(scale: 0.96))
        .opacity(c.canView ? 1 : 0.45)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityValue(c.role == store.me.role ? "내 직함" : "")
    }

    // MARK: 본문

    @ViewBuilder private func content(_ jump: @escaping (String) -> Void) -> some View {
        if let e = store.homeError {
            OfEmpty("lock", e, "이사 직함이 있는 사내 계정만 워크스페이스를 써요.\nCTO에게 직함 등록을 부탁해 주세요.")
        } else if let home = store.home {
            if !home.bridge.connected { offline(home).padding(.top, 4) }
            if store.role == nil { OfEmpty("briefcase", "볼 수 있는 워크스페이스가 없어요", "이사 직함이 정해지면 그 직함 업무가 여기에 떠요.") }
        }
        if store.homeError == nil, let role = store.role {
            if let view = store.view { WsRoleHome(view: view, setup: setup, jump: jump).id(role).transition(.opacity) }
            else if let e = store.viewError, !store.loading { WsFailed(text: e) { Task { await store.loadRole() } }.padding(.top, 8) }
            else { skeleton }
        } else if store.home == nil, store.homeError == nil { skeleton }
    }
    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 0) {
            FTSkeleton(nil, 108, radius: 16)
            FTSkeleton(120, 22, radius: 8).padding(.top, 26)
            FTSkeleton(nil, 210, radius: 20).padding(.top, 12)
        }
        .padding(.top, 6)
    }
    /// 구글 연결 전
    private func offline(_ home: WsHome) -> some View {
        HStack(spacing: 14) {
            WsBadge(icon: "link", fg: Color(ft: 0xE8830C), bg: Color(ft: 0xE8830C, 0.12))
            VStack(alignment: .leading, spacing: 3) {
                Text("구글 드라이브가 아직 연결 전이에요").ft(15.5, .bold, .ftInk, ls: -0.3)
                Text(home.me.canSetup ? "업무용 구글 계정을 한 번만 연결하면 시트를 여기서 보고 고칠 수 있어요." : home.bridge.error ?? "CTO가 연결하면 시트가 여기에 떠요.")
                    .ft(13.5, .regular, .ftHint, lh: 1.45).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if home.me.canSetup { FTPill(title: "연결", fg: .white, bg: .ftBlue, height: 38, action: setup) }
        }
        .padding(18).wsCard().ftRise()
    }
}

/// 직함 홈
private struct WsRoleHome: View {
    let view: WsRoleView
    let setup: () -> Void
    let jump: (String) -> Void
    private var store: WsStore { .shared }

    var body: some View {
        let today = CalDay.today, week = view.upcoming.filter { $0.date.map { (0..<7).contains($0 - today) } == true }.count
        let more = store.me.canSetup ? (title: "폴더 관리", action: setup) : nil
        VStack(alignment: .leading, spacing: 0) {
            head(week)
            if view.sources.isEmpty, view.files.isEmpty { unlinked.padding(.top, 14) }
            if !view.overdue.isEmpty {
                WsSection(title: "놓친 업무", sub: "\(view.overdue.count)") { refs(view.overdue, late: true, file: true) }.id("overdue")
            }
            if !view.assigned.isEmpty {
                WsSection(title: "나에게 온 업무", sub: "다른 이사 시트에서") { refs(view.assigned, role: true) }.id("assigned")
            }
            if !(view.sources.allSatisfy(\.isMedia) && view.files.isEmpty) {
                WsSection(title: "다가오는 일정", sub: view.upcoming.isEmpty ? nil : "\(view.upcoming.count)") {
                    if view.upcoming.isEmpty { Text("45일 안에 날짜가 있는 업무가 없어요").ft(14.5, .regular, .ftHint).padding(.horizontal, 2).padding(.vertical, 14) } else { refs(view.upcoming, file: true) }
                }
                .id("upcoming")
            }
            if !view.files.isEmpty {
                WsSection(title: "시트", sub: "\(view.files.count)", more: more) {
                    LazyVStack(spacing: 0) { ForEach(Array(view.files.enumerated()), id: \.element.id) { i, f in file(f, i) } }
                }
            }
            if !view.albums.isEmpty {
                WsSection(title: "사진·영상", sub: "\(view.albums.count)", more: more) {
                    LazyVStack(spacing: 0) { ForEach(Array(view.albums.enumerated()), id: \.element.id) { i, m in album(m, i) } }
                }
            }
        }
    }

    /// 이름 · 직함 꼬리표 · 시트 수 · 한 줄 숫자(누르면 그 섹션으로)
    private func head(_ week: Int) -> some View {
        let read = view.files.compactMap(\.fetched).max()
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                Text(view.names.isEmpty ? "\(view.role) 업무" : view.names.joined(separator: ", ")).ft(18, .bold, .ftInk, ls: -0.4).lineLimit(1)
                tag(view.role, .ftInk2, .ftLine)
                if view.role == store.me.role { tag("나", .ftPrimary, Color(ft: 0xEDF4FF)) }
            }
            Text(["시트 \(view.files.count)개", view.albums.isEmpty ? nil : "사진첩 \(view.albums.count)개", WsText.ago(read).map { "\($0) 읽음" }, view.checking ? "구글 확인 중" : nil].compactMap { $0 }.joined(separator: " · "))
                .ft(13, .regular, .ftHint).lineLimit(1).padding(.top, 4)
            FTFlow(gap: 16, lineGap: 6) {
                count("놓친 업무", view.overdue.count, .ftRed, "overdue")
                count("이번 주", week, .ftPrimary, "upcoming")
                count("나에게 온 업무", view.assigned.count, .ftPrimary, "assigned")
            }
            .padding(.top, 6)
        }
        .padding(EdgeInsets(top: 16, leading: 18, bottom: 10, trailing: 18))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.top, 6)
        .ftRise()
    }
    private func tag(_ t: String, _ fg: Color, _ bg: Color) -> some View {
        Text(t).ft(11.5, .bold, fg, ls: 0).padding(.horizontal, 6).frame(height: 20).background(bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous)).fixedSize()
    }
    private func count(_ title: String, _ n: Int, _ color: Color, _ id: String) -> some View {
        Button { FTHaptic.tap(); jump(id) } label: {
            HStack(spacing: 4) {
                Text(title).ft(13.5, .regular, .ftHint)
                Text("\(n)").ft(13.5, .bold, n > 0 ? color : .ftMute).contentTransition(.numericText())
            }
            .frame(height: 30).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.96)).disabled(n == 0)
    }

    private var unlinked: some View {
        let can = store.me.canSetup
        return VStack(spacing: 0) {
            OfIcon("folder", 24, .ftHint).frame(width: 52, height: 52).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            Text("연결된 시트가 없어요").ft(16, .bold, .ftInk, ls: -0.3).padding(.top, 12)
            Text(can ? "구글 드라이브에서 \(view.role) 폴더나 시트를 고르면\n그 안 시트가 전부 여기에 떠요." : "CTO에게 \(view.role) 폴더 연결을 부탁해 주세요.")
                .ft(13.5, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 5)
            if can { FTButton("\(view.role) 폴더 연결하기", action: setup).padding(.top, 16) }
        }
        .padding(.horizontal, 20).padding(.vertical, 26).frame(maxWidth: .infinity).wsCard().ftRise()
    }

    private func refs(_ list: [WsRef], late: Bool = false, file: Bool = false, role: Bool = false) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, it in
                let sub = [it.date.map { WsText.rel($0) }, WsText.time(it.time), it.owner, file ? it.fileTitle : nil].compactMap { $0 }.joined(separator: " · ").ofNil ?? it.fileTitle
                WsLine(title: it.title.ofNil ?? "\(it.sheet) \(it.r)행", divider: i > 0) {
                    FTNav.shared.push(FTRoutes.path("/office/sheet/\(it.file)", ["sheet": it.sheet, "r": "\(it.r)", "title": it.fileTitle]))
                } lead: {
                    WsDateBox(day: it.date, late: late)
                } sub: {
                    (role ? Text("\(it.role) · ").font(.ft(13, .bold)).foregroundStyle(Color.ftPrimary) : Text("")) + Text(sub).font(.ft(13)).foregroundStyle(Color.ftHint)
                } tail: { WsStatus(text: it.status) }
            }
        }
    }
    private func file(_ f: WsFile, _ i: Int) -> some View {
        WsLine(title: f.title, divider: i > 0) {
            FTNav.shared.push(FTRoutes.path("/office/sheet/\(f.id)", ["title": f.title]))
        } lead: { WsBadge(icon: "excel") } sub: {
            Text(f.error ?? [f.folder, WsText.ago(f.updated).map { "\($0) 수정" }].compactMap { $0 }.joined(separator: " · ").ofNil ?? "구글 시트").ft(13, .regular, f.error == nil ? .ftHint : .ftRed)
        } tail: { OfIcon("arrowRight", 18, .ftMute) }
    }
    private func album(_ m: WsSource, _ i: Int) -> some View {
        let a = store.albums[m.id]
        return WsLine(title: m.title, divider: i > 0) {
            FTNav.shared.push(FTRoutes.path("/office/album/\(m.id)", ["title": m.title]))
        } lead: { WsCover(album: a) } sub: {
            Text(WsCover.line(a)).ft(13, .regular, a?.error == nil ? .ftHint : .ftRed)
        } tail: { OfIcon("arrowRight", 18, .ftMute) }
    }
}
