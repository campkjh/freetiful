import Observation
import SwiftUI

/// 소개영상 — youtubeUrl 한 칸에 유튜브 주소와 올린 영상 주소가 줄바꿈으로 섞여 저장된다
enum RegisterVideo {
    static func youtube(_ url: String) -> String? {
        let pattern = #"(?:youtube\.com/watch\?v=|youtu\.be/|youtube\.com/embed/|youtube\.com/shorts/)([a-zA-Z0-9_-]{11})"#
        guard let hit = url.range(of: pattern, options: .regularExpression) else { return nil }
        return String(url[hit].suffix(11))
    }
    static func isUploaded(_ url: String) -> Bool { youtube(url) == nil && url.contains("/uploads/") }
}

/// 앨범 영상 하나 올리기 — 몇 % 올라갔는지 알려 준다
@MainActor
@Observable
final class RegisterVideoUpload {
    /// nil = 올리는 중이 아님
    private(set) var progress: Double?
    @ObservationIgnored private var busy = false
    var percent: Int { Int(((progress ?? 0) * 100).rounded()) }

    /// 고르고 올려서 받은 주소. 고르지 않았으면 nil, 못 올렸으면 던진다
    func pick() async throws -> String? {
        guard !busy else { return nil }
        busy = true
        defer { busy = false; progress = nil }
        let files = await registerPicking({ self.progress = 0 }) { await FTPhotos.pick(limit: 1, onlyVideos: true) }
        guard let file = files.first, let url = file.fileURL else { return nil }
        defer { try? FileManager.default.removeItem(at: url) }
        guard file.bytes <= 100 * 1024 * 1024 else { throw Heavy() }
        progress = 0
        let j = try await FTAPI.upload("/pro/profile/video", fileURL: url, name: file.name, mime: file.mime, direct: true, timeout: 300) { [weak self] done in
            Task { @MainActor in if self?.progress != nil { self?.progress = done } }
        }
        return j.url.text ?? ""
    }
    struct Heavy: LocalizedError { var errorDescription: String? { "동영상은 100MB 이하만 업로드할 수 있습니다." } }
}

/// 영상 한 장 — 유튜브는 16:9, 올린 영상은 원본 비율(너무 길면 limit 까지). 누르면 그 자리에서 재생
struct RegisterVideoView: View {
    let url: String
    let limit: CGFloat
    @State private var ratio: CGFloat = 16 / 9
    var body: some View {
        FTVideo(src: url, radius: 0, ratio: ratio)
            .frame(maxHeight: limit)
            .frame(maxWidth: .infinity)
            .background(Color.black)
            .task(id: url) {
                guard RegisterVideo.youtube(url) == nil, let frame = await FTVideoFrame.of(url), frame.size.height > 0 else { return }
                withAnimation(.mySoft(0.3)) { ratio = frame.size.width / frame.size.height }
            }
    }
}

/// 5단계의 소개영상 칸 — 링크 직접 입력 · 유튜브 검색 · 동영상 파일 + 넣은 영상들
struct RegisterVideoSection: View {
    /// 값 묶음(Binding)으로 받으면 유튜브 화면에 넘긴 뒤 처음 값에 머물러, 고른 표시가 따라오지 않는다
    let draft: RegisterDraft
    @State private var upload = RegisterVideoUpload()
    @State private var typing = false
    @State private var link = ""
    @State private var error = ""
    @FocusState private var focus: Bool?
    @Environment(\.ftNav) private var nav
    private var videos: [String] { draft.r.videos }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if typing { linkField } else { ways }
            if upload.progress != nil { bar.padding(.top, 12).transition(.opacity) }
            VStack(spacing: 12) {
                ForEach(Array(videos.enumerated()), id: \.element) { i, url in
                    card(url, i).transition(.offset(y: 8).combined(with: .opacity))
                }
            }
            .padding(.top, videos.isEmpty ? 0 : 12)
        }
        .animation(.mySoft(0.28), value: typing)
        .animation(.mySoft(0.28), value: upload.progress != nil)
    }

    private var ways: some View {
        VStack(spacing: 8) {
            Button { FTHaptic.tap(); typing = true } label: {
                HStack(spacing: 12) {
                    Text("링크 직접 입력").ft(17, .regular, .ftMute)
                    Spacer(minLength: 0)
                    FTIcon("lu-Plus", 20, .ftMute)
                }
                .padding(.horizontal, 16).frame(height: 52)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.985))
            HStack(spacing: 8) {
                weak("검색") { RegisterYouTubeMark(18) } action: { RegisterYouTube.open(.init(edit: false, urls: { draft.r.videos }, add: add), from: nav) }
                    .accessibilityLabel("유튜브 검색")
                weak(upload.progress == nil ? "동영상 파일" : "\(upload.percent)%") {
                    if upload.progress == nil { FTIcon("lu-Plus", 18, .ftBlue) } else { ProgressView().controlSize(.small).tint(.ftBlue) }
                } action: { pick() }
                    .disabled(upload.progress != nil)
                    .opacity(upload.progress == nil ? 1 : 0.6)
            }
        }
        .transition(.opacity)
    }
    private func weak<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon, action: @escaping () -> Void) -> some View {
        Button { ftHideKeyboard(); FTHaptic.tap(); action() } label: {
            HStack(spacing: 6) {
                icon()
                Text(title).ft(15, .semibold, .ftBlue).monospacedDigit()
            }
            .frame(maxWidth: .infinity).frame(height: 52)
            .ftButtonGlass(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.97))
    }

    /// 유튜브 주소 붙여넣기 — 맞는 주소면 그림을 먼저 보여 준다
    private var linkField: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 2) {
                TextField("", text: $link, prompt: Text("유튜브 링크를 입력해주세요").font(.ft(17)).foregroundStyle(Color.ftMute))
                    .font(.ft(17)).foregroundStyle(Color.ftInk)
                    .keyboardType(.asciiCapable).textContentType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    .submitLabel(.done).focused($focus, equals: true).onSubmit(addLink)
                    .onChange(of: link) { error = "" }
                Button(action: addLink) { Text("추가").ft(15, .semibold, .ftBlue).padding(.horizontal, 12).frame(height: 44).contentShape(Rectangle()) }.buttonStyle(FTPress(scale: 0.95))
                Button { FTHaptic.tap(); focus = nil; typing = false; link = ""; error = "" } label: {
                    FTIcon("lu-X", 18, .ftMute).frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.95)).accessibilityLabel("닫기")
            }
            .padding(.leading, 16).padding(.trailing, 6).frame(height: 52)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focus == true ? Color.ftBlue : .ftLine, lineWidth: 1.5))
            if !error.isEmpty { Text(error).ft(13, .regular, .ftRed, lh: 1.5).padding(.top, 7).transition(.offset(y: -4).combined(with: .opacity)) }
            if let id = RegisterVideo.youtube(link) {
                Color.ftFill.aspectRatio(16 / 9, contentMode: .fit)
                    .overlay { FTImage("https://img.youtube.com/vi/\(id)/mqdefault.jpg", side: 400) }
                    .overlay {
                        Image(systemName: "play.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white).frame(width: 48, height: 48)
                            .background(Color.ftBlue, in: Circle()).shadow(color: .black.opacity(0.18), radius: 8, y: 4)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(.top, 12)
                    .transition(.opacity)
                    .accessibilityHidden(true)
            }
        }
        .animation(.mySoft(0.28), value: RegisterVideo.youtube(link))
        .animation(.easeOut(duration: 0.2), value: error)
        .transition(.opacity)
        .onAppear { focus = true }
    }

    private var bar: some View {
        VStack(alignment: .leading, spacing: 6) {
            GeometryReader { box in
                Capsule().fill(Color.ftFill).overlay(alignment: .leading) { Capsule().fill(Color.ftBlue).frame(width: box.size.width * (upload.progress ?? 0)) }
            }
            .frame(height: 6)
            .animation(.linear(duration: 0.2), value: upload.progress)
            Text("동영상 업로드 중... \(upload.percent)%").ft(13, .regular, .ftHint).monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }

    private func card(_ url: String, _ i: Int) -> some View {
        VStack(spacing: 0) {
            if RegisterVideo.youtube(url) != nil || RegisterVideo.isUploaded(url) {
                RegisterVideoView(url: url, limit: RegisterVideo.youtube(url) == nil ? 280 : .infinity)
                    .overlay(alignment: .topLeading) {
                        if RegisterVideo.youtube(url) != nil {
                            Text("\(i + 1)").ft(12, .semibold, .white).padding(.horizontal, 8).frame(minWidth: 24, minHeight: 24).background(.black.opacity(0.6), in: Capsule())
                                .padding(10).allowsHitTesting(false)
                        }
                    }
            }
            HStack(spacing: 8) {
                Text(url.count > 35 ? url.prefix(35) + "..." : url).ft(13, .regular, .ftHint).lineLimit(1)
                Spacer(minLength: 0)
                Button { FTHaptic.tap(); withAnimation(.mySoft(0.28)) { draft.r.videos.removeAll { $0 == url } } } label: {
                    Text("삭제").ft(13, .semibold, .ftInk3).padding(.horizontal, 12).frame(height: 32).ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.95))
                .accessibilityLabel("\(i + 1)번째 영상 삭제")
            }
            .padding(.leading, 16).padding(.trailing, 10).padding(.vertical, 4)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
    }

    private func add(_ url: String) {
        guard !videos.contains(url) else { return }
        withAnimation(.mySoft(0.3)) { draft.r.videos.append(url) }
    }
    private func addLink() {
        let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard RegisterVideo.youtube(url) != nil else { FTHaptic.error(); error = "유효한 유튜브 링크를 입력해주세요"; return }
        FTHaptic.success()
        focus = nil
        add(url)
        link = ""
        typing = false
    }
    private func pick() {
        Task {
            do { if let url = try await upload.pick(), !url.isEmpty { FTHaptic.success(); add(url) } }
            catch is RegisterVideoUpload.Heavy { nav.toast(RegisterVideoUpload.Heavy().localizedDescription, error: true) }
            catch { if let message = error.ftMessage { nav.toast("동영상 업로드 실패: \(message.isEmpty ? "알 수 없는 오류" : message)", error: true) } }
        }
    }
}
