import SwiftUI
import UniformTypeIdentifiers

/// 계정정보 — 서비스별 폴더. 비번은 [보기]를 누를 때만 받아 그 줄에만 잠깐 두고, 앱을 벗어나면 가린다
struct RmAccounts: View {
    let model: RmBoardModel
    @State private var closed: Set<String> = []
    var body: some View {
        if model.folders.isEmpty {
            OfEmpty("key", "공유된 계정 정보가 없어요", "채팅에 아이디·비번을 보내면\n서비스별 폴더로 정리돼요").obCard(top: 0)
        }
        ForEach(Array(model.folders.enumerated()), id: \.element.id) { i, f in
            let open = !closed.contains(f.name)
            VStack(spacing: 0) {
                Button {
                    FTHaptic.tap()
                    withAnimation(.ftSnappy) { if open { closed.insert(f.name) } else { closed.remove(f.name) } }
                } label: {
                    HStack(spacing: 12) {
                        OfIcon("folder", 21, OtCategory.account.fg).frame(width: 40, height: 40).background(OtCategory.account.bg, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(f.name).ft(16.5, .bold, .ftInk, ls: -0.3).lineLimit(1)
                            Text("계정 \(f.items.count)개").ft(13, .regular, .ftHint, ls: 0)
                        }
                        Spacer(minLength: 0)
                        OfIcon("arrowDown", 18, .ftHint).rotationEffect(.degrees(open ? 180 : 0))
                    }
                    .padding(.horizontal, 16).padding(.vertical, 14)
                }
                .buttonStyle(FTRowPress()).accessibilityValue(open ? "펼침" : "접힘")
                if open {
                    VStack(spacing: 8) { ForEach(f.items) { RmAccountRow(c: $0, model: model) } }.padding(.horizontal, 12).padding(.bottom, 12)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                }
            }
            .obCard(top: 0).clipped().ftRise(Double(min(i, 10)) * 0.03, distance: 8)
        }
    }
}

private struct RmAccountRow: View {
    let c: RmBoardModel.Account
    let model: RmBoardModel
    @State private var secret: String?
    @State private var busy = false
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                OfIcon("key", 17, .ftHint)
                Text(c.login).ft(15.5, .semibold, .ftInk, ls: -0.2).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                round("copy", "아이디 복사") { UIPasteboard.general.string = c.login; done() }
            }
            if c.masked.isEmpty {
                Text("비번 없음 · 아이디만 공유됐어요").ft(14, .regular, .ftHint).padding(.horizontal, 12)
                    .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else {
                HStack(spacing: 8) {
                    Text(secret ?? c.masked).font(.system(size: 15, design: .monospaced)).tracking(secret == nil ? 2 : 0).foregroundStyle(secret == nil ? Color.ftHint : .ftInk)
                        .lineLimit(1).minimumScaleFactor(0.7).contentTransition(.opacity).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 38, alignment: .leading).background(.white, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .accessibilityLabel(secret == nil ? "가린 비번" : "비번")
                    round(secret == nil ? "eyeOn" : "eyeOff", secret == nil ? "비번 보기" : "비번 가리기", tint: secret == nil ? .ftInk3 : .ftBlue, reveal)
                    round("copy", "비번 복사", copySecret)
                }
                .disabled(busy).opacity(busy ? 0.6 : 1)
            }
            HStack(spacing: 8) {
                Text((c.count > 1 ? "\(c.count)번 공유 · " : "") + (OtFormat.date(c.lastSeen).map { FTDate.text($0, "MM/dd") } ?? "") + (c.ai ? " · AI 분류" : "")).ft(12.5, .regular, .ftHint, ls: 0)
                Spacer(minLength: 0)
                Button { FTHaptic.tap(); RmFolderSheet.open(c, model) } label: { Text("폴더 바꾸기").ft(13.5, .semibold, .ftBlue, ls: -0.2).padding(.vertical, 6).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.96))
            }
        }
        .padding(.leading, 14).padding(.trailing, 12).padding(.top, 12).padding(.bottom, 6)
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        // 앱 전환 화면에 비번이 찍히지 않게
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in secret = nil }
        .onDisappear { secret = nil }
    }
    private func round(_ icon: String, _ label: String, tint: Color = .ftInk3, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); run() } label: { OfIcon(icon, 16, tint).frame(width: 36, height: 36).background(.white, in: Circle()).contentShape(Circle()) }
            .buttonStyle(FTPress(scale: 0.92)).accessibilityLabel(label)
    }
    private func fetch() async -> String? {
        busy = true
        defer { busy = false }
        let r = await OfficeAPI.call("reveal", ["id": c.id], timeout: 12)
        if r.j == nil, !r.cancelled { ofToast(r.fail?.say("못 불러왔어요") ?? "못 불러왔어요", error: true) }
        return r.j?.secret.text
    }
    private func reveal() {
        if secret != nil { withAnimation(.ftSnappy) { secret = nil }; return }
        Task { if let got = await fetch() { withAnimation(.ftSnappy) { secret = got } } }
    }
    /// 복사한 비번은 2분 뒤 붙임판에서 사라지고, 다른 기기로 넘어가지 않는다
    private func copySecret() {
        Task {
            var text = secret
            if text == nil { text = await fetch() }
            guard let text else { return }
            UIPasteboard.general.setItems([[UTType.utf8PlainText.identifier: text]], options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: 120)])
            done()
        }
    }
    private func done() { FTHaptic.success(); ofToast("복사했어요") }
}

/// 폴더 이름 바꾸기 · 잘못 잡힌 계정 지우기
private struct RmFolderSheet: View {
    static func open(_ c: RmBoardModel.Account, _ model: RmBoardModel) {
        FTDialog.present { close in RmFolderSheet(c: c, folder: c.folder) { close(nil); Task { await model.load() } } }
    }
    let c: RmBoardModel.Account
    @State var folder: String
    let done: () -> Void
    @State private var busy = false
    @State private var armed = false
    var body: some View {
        FTSheet("폴더 바꾸기") {
            VStack(alignment: .leading, spacing: 10) {
                FTField(nil, "폴더 이름", text: $folder, limit: 60, onSubmit: save).rmAutofocus()
                Button { FTHaptic.tap(); remove() } label: {
                    Text(armed ? "한 번 더 누르면 목록에서 지워요" : "이 계정 목록에서 지우기").ft(14, .semibold, armed ? .ftRed : .ftHint, ls: -0.2).contentTransition(.opacity)
                        .padding(.vertical, 8).padding(.horizontal, 4).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.97)).disabled(busy)
            }
        } footer: {
            FTButton("저장", loading: busy, enabled: !busy, action: save)
        }
    }
    private func save() { run("credential_folder", ["id": c.id, "folder": folder], "못 바꿨어요") }
    private func remove() {
        guard armed else { withAnimation(.ftSnappy) { armed = true }; return }
        run("credential_delete", ["id": c.id], "못 지웠어요", ok: "목록에서 지웠어요")
    }
    private func run(_ action: String, _ body: [String: Any], _ failed: String, ok: String? = nil) {
        guard !busy else { return }
        busy = true
        Task {
            let r = await OfficeAPI.call(action, body, timeout: 12)
            busy = false
            armed = false
            guard r.j != nil else { if !r.cancelled { ofToast(r.fail?.say(failed) ?? failed, error: true) }; return }
            if let ok { ofToast(ok) }
            done()
        }
    }
}
