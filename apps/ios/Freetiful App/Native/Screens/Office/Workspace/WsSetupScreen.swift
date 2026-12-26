import SwiftUI

/// 구글 드라이브 연결(CTO · 사내 루트만) — 다리 연결 → 직함마다 폴더 · 시트 · 사진첩 → 동기화
struct WsSetupScreen: View {
    @State private var data: J?
    @State private var sources: [WsSource] = []
    @State private var error: String?
    @State private var link = ""
    @State private var connecting = false
    @State private var steps = false
    @State private var role: String
    @State private var paste = ""
    @State private var adding = false
    @State private var removing: Set<String> = []
    @State private var syncing = false

    init(role: String?) { _role = State(initialValue: role.flatMap { WsText.roles.contains($0) ? $0 : nil } ?? "CEO") }

    private var bridge: WsBridge { data.map { WsBridge($0.bridge) } ?? WsBridge() }
    private var connected: Bool { bridge.connected }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let error { Text(error).ft(15.5, .bold, .ftInk).multilineTextAlignment(.center).padding(18).frame(maxWidth: .infinity).wsCard() }
                else if data == nil { FTSkeleton(nil, 120, radius: 20) } else {
                    status
                    places
                    sync
                }
            }
            .frame(maxWidth: 760).frame(maxWidth: .infinity)
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color(ft: 0xF7F8FA))
        .ftBar("구글 드라이브 연결")
        .task { await load() }
    }

    private func load() async {
        let r = await OfficeAPI.call("ws_setup", timeout: 15)
        guard !r.cancelled else { return }
        guard let j = r.j else { error = r.fail?.code == "FORBIDDEN" ? "CTO만 연결을 설정할 수 있어요" : r.fail?.say("설정을 불러오지 못했어요"); return }
        withAnimation(.ftOut(0.3)) { error = nil; data = j; sources = j.sources.arr.map(WsSource.init) }
    }

    // MARK: 연결 상태

    private var status: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                if connected { WsBadge(icon: "checkCircle") } else { WsBadge(icon: "link", fg: Color(ft: 0xE8830C), bg: Color(ft: 0xE8830C, 0.12)) }
                VStack(alignment: .leading, spacing: 2) {
                    Text(connected ? "업무용 구글 계정 연결됨" : "아직 연결 전이에요").ft(16, .bold, .ftInk, ls: -0.3)
                    Text(connected ? [bridge.email, WsText.ago(data?.bridge.checked_at.date).map { "\($0) 확인" }].compactMap { $0 }.joined(separator: " · ") : "아래 4단계를 한 번만 하면 돼요(PC 권장)")
                        .ft(13, .regular, .ftHint).lineLimit(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if connected { WsChip(title: steps ? "접기" : "다시 연결") { withAnimation(.ftOut(0.3)) { steps.toggle() } } }
            }
            if let e = bridge.error {
                HStack(alignment: .top, spacing: 8) { OfIcon("warning", 15, .ftRed).padding(.top, 2); Text(e).ft(13.5, .regular, .ftRed, lh: 1.5).frame(maxWidth: .infinity, alignment: .leading) }
                    .padding(.horizontal, 14).padding(.vertical, 12).background(Color.ftRedSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 12)
            }
            if !connected || steps { guide.padding(.top, 12).transition(.opacity) }
        }
        .padding(18).wsCard().ftRise()
    }
    private var guide: some View {
        VStack(spacing: 0) {
            step(1, "**업무용 구글 계정**으로 Apps Script 새 프로젝트를 열어요.") {
                WsChip(title: "Apps Script 열기", icon: "share") { FTNav.shared.openExternal("https://script.google.com/home/projects/create") }
            }
            step(2, "원래 있던 코드를 지우고 **다리 코드**를 붙여 넣은 뒤 저장해요.") {
                VStack(alignment: .leading, spacing: 6) {
                    WsChip(title: "다리 코드 복사 · \(data?.script.str.components(separatedBy: "\n").count ?? 0)줄", on: true, icon: "copy", action: copy)
                    Text("비밀값은 처음 [연결]할 때 서버가 받아 가요. 다시 연결하려면 스크립트 편집기에서 resetLink_ 를 한 번 실행하세요.").ft(12, .regular, .ftMute, lh: 1.45).fixedSize(horizontal: false, vertical: true)
                }
            }
            step(3, "오른쪽 위 **배포 → 새 배포** → 유형 **웹 앱** · 실행 사용자 **나** · 액세스 권한 **모든 사용자** → 배포 → 권한 검토에서 허용해요.") { EmptyView() }
            step(4, "나온 **웹 앱 URL**을 붙여 넣고 연결을 눌러요.") {
                VStack(spacing: 8) {
                    WsInput(text: $link, hint: "https://script.google.com/macros/s/…/exec", keyboard: .URL, plain: true)
                    FTButton("연결", loading: connecting, enabled: !link.trimmingCharacters(in: .whitespaces).isEmpty) { Task { await connect() } }
                }
            }
        }
    }
    private func step<C: View>(_ n: Int, _ text: LocalizedStringKey, @ViewBuilder _ more: () -> C) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)").ft(13.5, .bold, .ftPrimary).frame(width: 26, height: 26).background(Color(ft: 0xEDF4FF), in: Circle())
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.ft(14.5)).foregroundStyle(Color.ftInk2).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                more()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .top) { if n > 1 { Color.ftFill.frame(height: 1) } }
    }
    private func copy() {
        guard let script = data?.script.text else { return }
        UIPasteboard.general.string = script
        FTHaptic.success()
        ofToast("다리 코드를 복사했어요 — Apps Script 에 붙여 넣어 주세요")
    }
    private func connect() async {
        let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard url.hasPrefix("https://script.google.com/") || url.hasPrefix("https://script.googleusercontent.com/") else {
            ofToast("웹 앱 주소(https://script.google.com/macros/s/…/exec)를 붙여 넣어 주세요"); return
        }
        connecting = true
        let r = await OfficeAPI.call("ws_connect", ["url": url], timeout: 45)
        connecting = false
        guard let j = r.j else { fail(r, "연결하지 못했어요 — 배포 설정(실행: 나 · 액세스: 모든 사용자)을 확인해 주세요"); return }
        FTHaptic.success()
        ofToast("연결했어요" + (j.bridge.email.text.map { " · \($0)" } ?? ""))
        withAnimation(.ftOut(0.3)) { link = ""; steps = false }
        await load()
    }

    // MARK: 직함별 폴더 · 시트 · 사진첩

    private var places: some View {
        let mine = sources.filter { $0.role == role }
        return VStack(alignment: .leading, spacing: 0) {
            heading("직함별 폴더 · 시트 · 사진첩", "폴더를 넣으면 안의 시트를 전부 찾아요")
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(WsText.roles, id: \.self) { r in
                        let n = sources.count { $0.role == r }
                        WsChip(title: r, count: n > 0 ? n : nil, on: r == role, bg: .white) { role = r }
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, 16)
            }
            .ftChipScroll()
            .scrollIndicators(.hidden).padding(.horizontal, -16).padding(.bottom, 10)
            VStack(spacing: 0) {
                if mine.isEmpty { Text("\(role)에 연결된 폴더·시트가 없어요").ft(14, .regular, .ftHint).padding(16).frame(maxWidth: .infinity, alignment: .leading) }
                ForEach(Array(mine.enumerated()), id: \.element.id) { i, s in place(s, i).transition(.opacity) }
            }
            .padding(.horizontal, mine.isEmpty ? 0 : 14).wsCard(18)
            HStack(spacing: FT.buttonGap) {
                FTButton("사진·영상 폴더", .secondary, enabled: connected) { browse(media: true) }
                FTButton("시트 고르기", enabled: connected) { browse(media: false) }
            }
            .padding(.top, 10)
            HStack(spacing: 8) {
                WsInput(text: $paste, hint: "또는 폴더·시트 주소 붙여 넣기", height: FT.buttonHeight, keyboard: .URL, plain: true).disabled(!connected).opacity(connected ? 1 : 0.5)
                FTButton("추가", .secondary, loading: adding, enabled: connected && !paste.trimmingCharacters(in: .whitespaces).isEmpty) {
                    Task { adding = true; if await add(paste) { paste = "" }; adding = false }
                }
                .frame(width: 76)
            }
            .padding(.top, 8)
        }
        .padding(.top, 28).ftRise()
    }
    private func heading(_ title: String, _ sub: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(title).ft(17, .bold, .ftInk, ls: -0.3); Text(sub).ft(13, .semibold, .ftPrimary) }.padding(.horizontal, 2).padding(.bottom, 10)
    }
    private func place(_ s: WsSource, _ i: Int) -> some View {
        HStack(spacing: 12) {
            WsBadge(icon: s.kind == "folder" ? "folder" : s.isMedia ? "picture" : "excel")
            VStack(alignment: .leading, spacing: 3) {
                Text(s.title).ft(15.5, .semibold, .ftInk, lh: 1.35, ls: -0.3).lineLimit(2)
                Text(s.kind == "folder" ? "폴더 · 안의 시트 전부" : s.isMedia ? "사진첩 · 안의 사진·영상을 앱에서 보기" : "시트 하나").ft(13, .regular, .ftHint).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button { FTHaptic.tap(); Task { await remove(s) } } label: {
                OfIcon("close", 16, .ftInk2).frame(width: 34, height: 34).ftButtonGlass(Color.ftFill, in: Circle()).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.88)).padding(.trailing, -5).disabled(removing.contains(s.id)).opacity(removing.contains(s.id) ? 0.4 : 1)
            .accessibilityLabel("\(s.title) 연결 빼기")
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { if i > 0 { Color(ft: 0xEEF0F3).frame(height: 1) } }
    }
    /// 연결 빼기 — 드라이브의 파일은 그대로, 앱에서만 뺀다
    private func remove(_ s: WsSource) async {
        removing.insert(s.id)
        let r = await OfficeAPI.call("ws_source_remove", ["id": s.id], timeout: 15)
        removing.remove(s.id)
        guard r.j != nil else { fail(r, "빼지 못했어요"); return }
        withAnimation(.ftSnappy) { sources.removeAll { $0.id == s.id } }
        ofToast("‘\(s.title)’ 연결을 뺐어요")
    }
    private func add(_ raw: String, name: String? = nil, media: Bool = false) async -> Bool {
        let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty else { return false }
        var body: [String: Any] = ["role": role, "id_or_url": v]
        if media { body["kind"] = "media" }
        let r = await OfficeAPI.call("ws_source_add", body, timeout: 45)
        guard let j = r.j, j.source.isObject else { fail(r, "등록하지 못했어요"); return false }
        let s = WsSource(j.source)
        withAnimation(.ftSnappy) { sources.removeAll { $0.id == s.id }; sources.append(s) }
        FTHaptic.success()
        ofToast("\(role)에 ‘\(name ?? s.title)’ \(s.isMedia ? "사진첩으로 " : "")연결했어요")
        return true
    }
    private func browse(media: Bool) {
        let added = Set(sources.filter { $0.role == role && $0.isMedia == media }.map(\.drive))
        FTDialog.present(large: true) { _ in WsDriveBrowser(role: role, media: media, added: added) { id, title in await add(id, name: title, media: media) } }
    }

    // MARK: 동기화

    private var sync: some View {
        VStack(alignment: .leading, spacing: 0) {
            heading("동기화", "10분마다 저절로")
            VStack(alignment: .leading, spacing: 12) {
                Text("시트를 다시 읽고, 날짜가 있는 줄을 사내 캘린더에 넣어요. 그 시트를 볼 수 있는 이사에게만 보여요.").ft(14, .regular, .ftInk2, lh: 1.55).fixedSize(horizontal: false, vertical: true)
                FTButton("지금 동기화", .secondary, loading: syncing, enabled: connected) { Task { await run() } }
            }
            .padding(16).wsCard()
        }
        .padding(.top, 28).ftRise()
    }
    private func run() async {
        syncing = true
        let r = await OfficeAPI.call("ws_sync", timeout: 60)
        syncing = false
        guard let j = r.j else { fail(r, "동기화하지 못했어요"); return }
        FTHaptic.success()
        ofToast(j.running.bool ? "동기화를 시작했어요 — 시트가 많아 조금 걸려요(끝나면 캘린더에 저절로 들어가요)" : "시트 \(j.files.int)개를 읽고 캘린더에 \(j.events.int)개 반영했어요")
    }
    private func fail(_ r: Result<J, OfficeAPI.Fail>, _ fallback: String) {
        guard !r.cancelled else { return }
        FTHaptic.error()
        ofToast(r.fail?.say(fallback) ?? fallback, error: true)
    }
}
