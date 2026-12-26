import Observation
import SwiftUI

/// 예약 메시지 — 쓰기 · 고치기 · 예약 목록. 예약한 글은 그 시각 전까지 목록에서만 보인다
@MainActor
enum OtSchedule {
    static func open(_ model: OtRoomModel) { show(model, .write(nil)) }
    static func list(_ model: OtRoomModel) { show(model, .list) }
    private static func show(_ model: OtRoomModel, _ root: OtSchedulePage) {
        OtSheet.present(1) { close in OtScheduleSheet(model: model, root: root) { close(nil) } }
    }
}

enum OtSchedulePage: Hashable { case write(OtMessage?), list }

private struct OtScheduleSheet: View {
    let model: OtRoomModel
    let root: OtSchedulePage
    let close: () -> Void
    @State private var path: [OtSchedulePage] = []
    @State private var turn = 0

    var body: some View {
        NavigationStack(path: $path) {
            page(root, first: true).navigationDestination(for: OtSchedulePage.self) { page($0, first: false) }
        }
    }
    @ViewBuilder
    private func page(_ p: OtSchedulePage, first: Bool) -> some View {
        let x: (() -> Void)? = first ? close : nil
        switch p {
        case .write(let edit):
            OtScheduleWrite(model: model, edit: edit, close: x, list: root == .list || edit != nil ? nil : { path.append(.list) }) {
                // 목록에서 고치러 왔으면 목록으로 돌아가 새 시각을 보여 준다
                turn += 1
                if first { close() } else { path.removeLast() }
            }
        case .list: OtScheduleList(roomId: model.id, turn: turn, close: x) { path.append(.write($0)) }
        }
    }
}

private struct OtScheduleBar: ViewModifier {
    let title: String
    let close: (() -> Void)?
    func body(content: Content) -> some View {
        content.navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) { Text(title).ft(17, .bold) }
                if let close { ToolbarItem(placement: .topBarLeading) { Button { FTHaptic.tap(); close() } label: { OfIcon("close", 20) }.accessibilityLabel("닫기") } }
            }
    }
}

private struct OtScheduleWrite: View {
    let model: OtRoomModel
    let edit: OtMessage?
    let close: (() -> Void)?
    let list: (() -> Void)?
    let done: () -> Void
    @State private var text: String
    @State private var at: Date
    @State private var file: OtAttachment?
    @State private var upload: OtUpload?
    @State private var busy: String?
    @State private var emoji = false
    @FocusState private var typing: Bool

    init(model: OtRoomModel, edit: OtMessage?, close: (() -> Void)?, list: (() -> Void)?, done: @escaping () -> Void) {
        self.model = model; self.edit = edit; self.close = close; self.list = list; self.done = done
        _text = State(initialValue: edit?.body ?? "")
        _at = State(initialValue: edit?.scheduledAt.flatMap(OtFormat.date) ?? Self.soon())
        _file = State(initialValue: edit?.attachment)
    }
    /// 10분 단위로 올린 시각 — 5분도 안 남으면 다음 칸
    private static func soon() -> Date {
        let now = Date().timeIntervalSince1970
        var t = (now / 600).rounded(.up) * 600
        if t - now < 300 { t += 600 }
        return Date(timeIntervalSince1970: t)
    }
    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var ready: Bool { busy == nil && (!clean.isEmpty || (file != nil && edit == nil)) }

    var body: some View {
        VStack(spacing: 0) {
            tools
            if let file { attachment(file) }
            ZStack(alignment: .topLeading) {
                if text.isEmpty { Text("예약 메시지를 입력해 주세요.").ft(17, .regular, Color(uiColor: OtColor.ph)).padding(.horizontal, 20).padding(.top, 14).allowsHitTesting(false) }
                TextEditor(text: $text).font(.ft(17)).lineSpacing(6).foregroundStyle(Color.ftInk).scrollContentBackground(.hidden).scrollDismissesKeyboard(.interactively).scrollBounceBehavior(.always).focused($typing).simultaneousGesture(TapGesture().onEnded { typing = true }).padding(.horizontal, 15).padding(.top, 6)
                    .accessibilityLabel("예약 메시지")
                    .onChange(of: text) { _, t in if t.utf16.count > OtLimit.text { text = (t as NSString).substring(to: OtLimit.text) } }
            }
            .frame(minHeight: 96)
            if let busy {
                HStack(spacing: 8) { ProgressView().controlSize(.small); Text(busy).ft(14, .regular, Color(uiColor: OtColor.ink3)).monospacedDigit() }.padding(8).transition(.opacity)
            }
            if emoji { OtEmojiGrid { text += $0 }.transition(.move(edge: .bottom).combined(with: .opacity)) } else { details }
        }
        .animation(.ftOut(0.24), value: emoji)
        .animation(.ftOut(0.2), value: busy)
        .animation(.ftOut(0.24), value: typing)
        .background(Color.white.ignoresSafeArea())
        .modifier(OtScheduleBar(title: "메시지 예약", close: close))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { submit() } label: { Text(edit == nil ? "예약" : "저장").ft(16, .bold, ready ? .ftBlue : .ftMute).padding(.horizontal, 4) }.disabled(!ready)
            }
        }
        .interactiveDismissDisabled(busy != nil)
        .onChange(of: typing) { _, on in if on { emoji = false } }
    }

    private var tools: some View {
        HStack(spacing: 4) {
            tool("emoji", "이모티콘", on: emoji) { typing = false; emoji.toggle() }
            tool("picture", "사진", off: edit != nil) { pick { await OtPick.album(limit: 1, only: .images) } }
            tool("video", "동영상", off: edit != nil) { pick { await OtPick.album(limit: 1, only: .videos) } }
            tool("file", "파일", off: edit != nil) { pick { await OtPick.files(many: false) } }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.top, 4)
    }
    private func tool(_ icon: String, _ label: String, on: Bool = false, off: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: { OfIcon(icon, 21).frame(width: 44, height: 44).background(on ? Color(uiColor: OtColor.field) : .clear, in: Circle()).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.9)).disabled(off || busy != nil).opacity(off ? 0.3 : 1).accessibilityLabel(label)
    }
    private func attachment(_ a: OtAttachment) -> some View {
        HStack(spacing: 10) {
            OfIcon(a.kind == .image ? "picture" : a.isVideo ? "video" : "file", 18)
            Text(a.name).ft(14.5).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 4)
            Text(a.sizeLabel).ft(13, .regular, Color(uiColor: OtColor.ink3))
            if edit == nil {
                Button { FTHaptic.tap(); withAnimation(.ftOut(0.2)) { file = nil } } label: { OfIcon("close", 12).frame(width: 24, height: 24).ftButtonGlass(Color(ft: 0xE3E4E8), in: Circle()).padding(8).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.88)).padding(-8).accessibilityLabel("첨부 빼기")
            }
        }
        .padding(.horizontal, 14).frame(height: 46).background(Color(uiColor: OtColor.field), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.horizontal, 16).padding(.top, 8)
        .transition(.opacity)
    }

    private var details: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(uiColor: OtColor.line)).frame(height: 0.5)
            Button { FTHaptic.tap(); wheel() } label: {
                row("clock") { Text(OtFormat.schedule(at)).ft(16, .medium).monospacedDigit().contentTransition(.numericText()); Spacer(minLength: 0); OfIcon("arrowRight", 13, Color(uiColor: OtColor.ink4)) }
            }
            .buttonStyle(FTRowPress())
            // 쓰는 동안에는 자판 위에 시각 줄만 — 다 두면 도구 줄이 제목 밑으로 밀려 올라간다
            if !typing {
                row("user") {
                    HStack(spacing: -6) { ForEach(model.room?.faces.prefix(4) ?? []) { OtFace($0, 24).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(.white, lineWidth: 1.5)) } }
                    Text(model.room?.title ?? "").ft(16).lineLimit(1)
                    Spacer(minLength: 0)
                }
                row("bell") { Text("미리 알림 받지 않음").ft(16); Spacer(minLength: 0) }
                HStack(alignment: .top, spacing: 6) {
                    OfIcon("info", 14, Color(uiColor: OtColor.ink3)).padding(.top, 2)
                    Text("예약한 시각이 되면 대화방에 보여요. 그 전까지는 예약 목록에서만 보이고, 고치거나 취소할 수 있어요.").ft(13, .regular, Color(uiColor: OtColor.ink3), lh: 1.5).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 14)
                if let list { FTButton("예약 목록 보기", .secondary) { typing = false; list() }.padding(.horizontal, 16) }
            }
        }
        .padding(.bottom, typing ? 0 : 12)
    }
    private func row<C: View>(_ icon: String, @ViewBuilder _ content: () -> C) -> some View {
        HStack(spacing: 12) { OfIcon(icon, 20, Color(uiColor: OtColor.ink2)); content() }
            .padding(.horizontal, 20).frame(height: 50).contentShape(Rectangle())
            .overlay(alignment: .bottom) { Rectangle().fill(Color(uiColor: OtColor.line).opacity(0.7)).frame(height: 0.5) }
    }

    private func wheel() {
        typing = false
        FTDialog.present { close in OtTimeSheet(at: at) { next in withAnimation(.ftSnappy) { at = next }; close(nil) } }
    }
    private func pick(_ from: @escaping () async -> [OtUpload]) {
        typing = false
        Task {
            guard let one = await from().first else { return }
            guard one.size <= OtLimit.fileBytes else { ofToast("50MB 까지 올릴 수 있어요", error: true); return }
            busy = "올리는 중"
            do {
                let got = try await one.run()
                withAnimation(.ftOut(0.2)) { file = got }
            } catch { ofToast((error as? OtUpload.Failure)?.text ?? "파일을 올리지 못했어요", error: true) }
            busy = nil
        }
    }
    private func submit() {
        guard ready else { return }
        FTHaptic.tap()
        let gap = at.timeIntervalSinceNow
        guard gap >= OtLimit.scheduleMin, gap <= OtLimit.scheduleMax else { ofToast("예약은 1분 뒤부터 1년 안으로 정해 주세요"); wheel(); return }
        typing = false
        busy = "예약하는 중"
        let iso = FTDate.isoString(at), when = OtFormat.schedule(at)
        var body: [String: Any]
        if let edit {
            body = ["id": edit.id, "scheduled_at": iso]
            if !clean.isEmpty { body["text"] = text }
        } else {
            body = ["room_id": model.id, "text": clean, "category": "free", "category_source": "auto", "client_id": UUID().uuidString, "scheduled_at": iso]
            if let file { body["attachment"] = file.dict }
        }
        Task {
            let r = await OfficeAPI.call(edit == nil ? "send" : "schedule_update", body, timeout: 15)
            busy = nil
            guard r.j != nil else { ofToast(r.fail?.say("예약하지 못했어요") ?? "예약하지 못했어요", error: true); return }
            FTHaptic.success()
            done()
            ofToast("\(when)에\n보내도록 예약했어요")
        }
    }
}

/// 예약 시간 — 오늘부터 1년, 5분 단위 바퀴
private struct OtTimeSheet: View {
    let pick: (Date) -> Void
    @State private var at: Date
    private let first = OtFormat.dayStart(OtFormat.dayIndex(Date()))
    init(at: Date, pick: @escaping (Date) -> Void) { self.pick = pick; _at = State(initialValue: at) }
    private var soon: Bool { at.timeIntervalSinceNow < OtLimit.scheduleMin }
    var body: some View {
        FTSheet("예약 시간") {
            VStack(spacing: 6) {
                FTDatePicker(date: $at, mode: .dateAndTime, style: .wheels, range: first...first.addingTimeInterval(OtLimit.scheduleMax), minuteStep: 5).frame(height: FTDatePicker.wheel(210)).clipped()
                Text(soon ? "지금부터 1분 뒤부터 예약할 수 있어요" : OtFormat.schedule(at)).ft(14, .medium, Color(uiColor: soon ? OtColor.red : OtColor.ink3)).monospacedDigit().frame(maxWidth: .infinity)
            }
        } footer: { FTButton("확인", enabled: !soon) { pick(at) } }
    }
}

private struct OtScheduleList: View {
    let roomId: String
    /// 고치고 돌아올 때마다 올라간다 — 다시 받는다
    let turn: Int
    let close: (() -> Void)?
    let edit: (OtMessage) -> Void
    @State private var list: [OtMessage]?
    @State private var failed = false
    private let violet = Color(ft: 0xA970FF)

    var body: some View {
        ScrollView {
            if let list, list.isEmpty {
                VStack(spacing: 0) {
                    OfIcon("calendarClock", 26, violet).frame(width: 56, height: 56).background(.white, in: Circle())
                    Text("예약한 메시지가 없어요").ft(17, .bold).padding(.top, 14)
                    Text("+ › 예약메시지에서 보낼 시각을 정해 보세요").ft(14, .regular, Color(uiColor: OtColor.ink3)).padding(.top, 6)
                }
                .frame(maxWidth: .infinity).padding(.top, 80).transition(.opacity)
            } else if let list {
                LazyVStack(spacing: 10) { ForEach(list, id: \.id) { card($0).transition(.scale(scale: 0.96).combined(with: .opacity)) } }.padding(.horizontal, 12).padding(.vertical, 8)
            } else if failed {
                OfEmpty("calendarClock", "불러오지 못했어요", button: "다시 시도") { failed = false; Task { await load() } }.padding(.top, 60)
            } else { ProgressView().frame(maxWidth: .infinity).padding(40) }
        }
        .background(Color(ft: 0xF2F3F5).ignoresSafeArea())
        .modifier(OtScheduleBar(title: "예약 메시지", close: close))
        .task(id: turn) { await load() }
    }
    private func load() async {
        let r = await OfficeAPI.call("scheduled", ["room_id": roomId], timeout: 15)
        withAnimation(.ftOut(0.24)) { if let j = r.j { list = j.messages.arr.map(OtMessage.init) } else if !r.cancelled, list == nil { failed = true } }
    }
    private func card(_ m: OtMessage) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) { OfIcon("clock", 14, violet); Text(OtFormat.schedule(m.at)).ft(13.5, .semibold, violet).monospacedDigit() }
            if !m.body.isEmpty { Text(m.body).ft(16, .regular, lh: 1.55).padding(.top, 8) }
            if let a = m.attachment {
                HStack(spacing: 6) { OfIcon(a.kind == .image ? "picture" : a.isVideo ? "video" : "file", 16, Color(uiColor: OtColor.ink2)); Text(a.name).ft(14, .regular, Color(uiColor: OtColor.ink2)).lineLimit(1).truncationMode(.middle) }.padding(.top, 8)
            }
            HStack(spacing: 8) {
                button("고치기", .ftInk, Color(uiColor: OtColor.field)) { edit(m) }
                button("예약 취소", Color(ft: 0x2272EB), Color(ft: 0xE8F3FF)) { cancel(m) }
            }
            .padding(.top, 14)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(16)
        .background(.white, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
    private func button(_ title: String, _ ink: Color, _ fill: Color, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: { Text(title).ft(15, .semibold, ink).frame(maxWidth: .infinity).frame(height: 42).ftButtonGlass(fill, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.97))
    }
    private func cancel(_ m: OtMessage) {
        Task {
            guard await FTDialog.ask("예약을 취소할까요?", "취소하면 이 메시지는 보내지 않아요.", ok: "예약 취소", cancel: "그대로 두기") else { return }
            let r = await OfficeAPI.call("schedule_cancel", ["id": m.id], timeout: 15)
            guard r.j != nil else { ofToast(r.fail?.say("취소하지 못했어요") ?? "취소하지 못했어요", error: true); return }
            withAnimation(.ftSpring) { list?.removeAll { $0.id == m.id } }
            ofToast("예약을 취소했어요")
        }
    }
}

/// 글에 넣는 이모지 — 묶음 넷과 최근 쓴 것
private struct OtEmojiGrid: View {
    let pick: (String) -> Void
    @State private var recent = FTStore.list("office.emoji.recent")
    @State private var tab: Int
    private static let groups: [(String, String)] = [
        ("😀", "😀 😁 😂 🤣 😊 😍 🥰 😘 😎 🤩 🥳 😏 🤔 🤨 😐 😑 🙄 😬 😮 😲 😳 🥺 😢 😭 😤 😡 🤯 😱 🤗 🤭 😴 🤪 😜 😝 🙃 😇 🫡 🫠 🤫 😵‍💫"),
        ("👍", "👍 👎 👏 🙌 🙏 🤝 👌 ✌️ 🤞 💪 👋 🫶 ☝️ 👉 👀 🧐 🤷 🙆 🙅 💁 🏃 🙇 🫰 ✍️"),
        ("❤️", "❤️ 🧡 💛 💚 💙 💜 🖤 🤍 💯 ✅ ❌ ⭕ ❗ ❓ ⚠️ 🔥 ✨ ⭐ 🎉 🎊 💡 📌 📎 📅 ⏰ 💰 🚀 🛠️ 🐛 📢"),
        ("☕", "☕ 🍺 🍻 🍕 🍗 🍜 🍣 🍰 🎂 🍀 🌙 ☀️ 🌧️ ❄️ 🚗 ✈️ 🏠 🏢 💻 📱 🎁 🎵 ⚽ 🐶 🐱 🐻 🐧 🦄"),
    ]
    init(pick: @escaping (String) -> Void) { self.pick = pick; _tab = State(initialValue: FTStore.list("office.emoji.recent").isEmpty ? 0 : -1) }
    private var list: [String] { tab < 0 ? recent : Self.groups[tab].1.components(separatedBy: " ") }
    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Color(uiColor: OtColor.line)).frame(height: 0.5)
            HStack(spacing: 4) {
                if !recent.isEmpty { head(-1) { OfIcon("clock", 18, Color(uiColor: OtColor.ink2)) } }
                ForEach(Self.groups.indices, id: \.self) { i in head(i) { Text(Self.groups[i].0).font(.system(size: 19)) } }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).padding(.vertical, 6)
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 8), spacing: 0) {
                    ForEach(list, id: \.self) { e in
                        Button { FTHaptic.tap(); pick(e); remember(e) } label: { Text(e).font(.system(size: 28)).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.86))
                    }
                }
                .padding(.horizontal, 6).padding(.bottom, 10)
            }
            .id(tab)
        }
        .frame(height: 280)
    }
    private func head<L: View>(_ i: Int, @ViewBuilder _ label: () -> L) -> some View {
        Button { FTHaptic.select(); tab = i } label: { label().frame(width: 44, height: 36).background(tab == i ? Color(uiColor: OtColor.field) : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous)).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.92)).accessibilityLabel(i < 0 ? "최근" : Self.groups[i].0)
    }
    /// 다음에 열 때 앞에 선다(보고 있는 칸은 그대로)
    private func remember(_ e: String) { FTStore.set("office.emoji.recent", Array(([e] + FTStore.list("office.emoji.recent").filter { $0 != e }).prefix(24))) }
}
