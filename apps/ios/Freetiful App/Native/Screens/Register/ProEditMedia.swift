import SwiftUI
import UIKit

/// 프로필 사진 — 대표는 파란 테두리 + 배지, 나머지는 '대표로'. 고른 사진은 저장할 때 올라가고, 못 올린 것만 다시 올린다
struct ProEditPhotos: View {
    let model: ProEditModel
    let wide: Bool
    let retry: () -> Void
    @State private var adding = false
    private static let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    @Environment(\.ftNav) private var nav

    var body: some View {
        let gap: CGFloat = wide ? 12 : 8
        ProEditSection(.photo, "프로필 사진", info: "여러 장을 한 번에 고를 수 있어요. ‘대표로’를 누르면 대표 사진이 바뀌어요.", aside: "\(model.photos.count) / \(ProEditModel.mostPhotos)") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: gap), count: wide ? 4 : 3), spacing: gap) {
                Button(action: add) {
                    VStack(spacing: 6) {
                        if adding { ProgressView().tint(.ftHint).frame(height: 26) } else { FTIcon("tm-TossCamera", 26, PE.icon) }
                        Text("사진 추가").ft(14, .semibold, .ftInk3).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .aspectRatio(1, contentMode: .fit)
                    .background(Color.ftFill, in: Self.shape)
                    .contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.97))
                .disabled(adding || model.saving)
                ForEach(Array(model.photos.enumerated()), id: \.element.id) { i, photo in
                    cell(photo, i).transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
        }
    }

    private func cell(_ photo: ProEditModel.Photo, _ i: Int) -> some View {
        let main = photo.id == model.main
        return Color.ftFill.aspectRatio(1, contentMode: .fit)
            .overlay {
                // 세로로 긴 사진은 위쪽(얼굴)을 보여 준다
                if let image = photo.image { Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top) }
                else { FTImage(photo.url, side: 200, anchor: UnitPoint(x: 0.5, y: 0.1)) }
            }
            .overlay { cover(photo.state) }
            .clipShape(Self.shape)
            .overlay { Self.shape.strokeBorder(Color.ftBlue, lineWidth: 2.5).opacity(main ? 1 : 0).allowsHitTesting(false) }
            .accessibilityElement().accessibilityLabel(main ? "프로필 사진 \(i + 1), 대표" : "프로필 사진 \(i + 1)")
            .overlay(alignment: .topTrailing) {
                if !model.saving { RegisterCross(label: "사진 삭제") { model.remove(photo) }.transition(.opacity) }
            }
            .overlay(alignment: .bottomLeading) {
                if photo.state == .failed { pill("다시", icon: "lu-RotateCcw", action: retry) }
                else if main { mark("대표", .white, .ftBlue).accessibilityHidden(true).transition(.scale(scale: 0.8).combined(with: .opacity)) }
                else if !model.saving { pill("대표로") { model.setMain(photo) }.transition(.scale(scale: 0.8).combined(with: .opacity)) }
            }
            .animation(.easeOut(duration: 0.2), value: photo.state)
            .animation(.easeOut(duration: 0.2), value: model.saving)
    }
    /// 사진 왼쪽 아래 이름표(26 · 모서리 9)
    private func mark(_ title: String, _ fg: Color, _ bg: Color, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon { FTIcon(icon, 11, fg) }
            Text(title).ft(13, .semibold, fg, ls: -0.26).lineLimit(1)
        }
        .padding(.horizontal, 9).frame(height: 26)
        .background(bg, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
        .padding(8)
    }
    private func pill(_ title: String, icon: String? = nil, action: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); action() } label: { mark(title, .ftInk3, .white.opacity(0.92), icon: icon).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.95))
    }
    /// 올라가는 정도(동그라미) · 못 올렸을 때 어둡게
    @ViewBuilder private func cover(_ state: ProEditModel.Photo.State) -> some View {
        switch state {
        case .still: EmptyView()
        case .failed: Color.black.opacity(0.4).transition(.opacity)
        case .sending(let done):
            ZStack {
                Color.black.opacity(0.35)
                Circle().stroke(.white.opacity(0.35), lineWidth: 3).frame(width: 34, height: 34)
                Circle().trim(from: 0, to: max(0.04, done)).stroke(.white, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)).frame(width: 34, height: 34)
                    .animation(.linear(duration: 0.2), value: done)
            }
            .transition(.opacity)
        }
    }

    private func add() {
        FTHaptic.tap()
        let room = ProEditModel.mostPhotos - model.photos.count
        guard room > 0 else { nav.toast("프로필 사진은 최대 10장까지 등록할 수 있습니다.", error: true); return }
        Task {
            defer { adding = false }
            let picked = await registerPicking({ adding = true }) { await FTPhotos.choose(limit: room, maxSide: 1280) }
            guard !picked.isEmpty else { return }
            adding = true
            if await !model.add(picked.map(\.image)) { nav.toast("일부 사진을 불러오지 못했습니다. 10MB 이하 JPG/PNG 사진으로 다시 선택해주세요.", error: true) }
        }
    }
}

/// 소개영상 — 유튜브 검색 · 동영상 파일 · 유튜브 링크
struct ProEditVideos: View {
    @Bindable var model: ProEditModel
    let tall: CGFloat
    @State private var link = ""
    @Environment(\.ftNav) private var nav

    var body: some View {
        let upload = model.upload, n = model.form.videos.count
        ProEditSection(.video, "소개영상", info: "YouTube 링크를 붙여 넣거나, YouTube 에서 찾거나, 동영상 파일(100MB 이하)을 올릴 수 있어요.", aside: n > 0 ? "\(n)개" : nil) {
            VStack(spacing: 12) {
                ForEach(model.form.videos, id: \.self) { url in
                    RegisterVideoView(url: url, limit: tall)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            RegisterCross(label: "영상 삭제") { withAnimation(.mySoft(0.28)) { model.form.videos.removeAll { $0 == url } } }
                        }
                        .transition(.offset(y: 8).combined(with: .opacity))
                }
                ProEditAdd(placeholder: "YouTube 링크 붙여넣기", label: "영상 추가", text: $link) {
                    let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !url.isEmpty { FTHaptic.success(); add(url); link = "" }
                }
                HStack(spacing: FT.buttonGap) {
                    FTButton("YouTube 찾기", .secondary) {
                        ftHideKeyboard()
                        RegisterYouTube.open(.init(edit: true, urls: { model.form.videos }, add: add), from: nav)
                    }
                    // 올라가는 만큼 단추가 진해진다
                    if let done = upload.progress { sending(done, upload.percent) } else { FTButton("파일 올리기", .secondary, action: pick) }
                }
                .padding(.top, 6)
            }
        }
    }
    private func sending(_ done: Double, _ percent: Int) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).tint(.ftBlueDeep)
            Text("올리는 중 \(percent)%").ft(17, .semibold, .ftBlueDeep, ls: -0.2).monospacedDigit().lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity).frame(height: FT.buttonHeight)
        .background(alignment: .leading) {
            GeometryReader { box in Color(ft: 0xD3E6FF).frame(width: box.size.width * done).animation(.easeOut(duration: 0.3), value: done) }
        }
        .background(Color.ftBlueSoft)
        .clipShape(RoundedRectangle(cornerRadius: FT.buttonRadius, style: .continuous))
    }
    private func add(_ url: String) {
        guard !model.form.videos.contains(url) else { return }
        withAnimation(.mySoft(0.3)) { model.form.videos.append(url) }
    }
    private func pick() {
        ftHideKeyboard()
        Task {
            do {
                guard let url = try await model.upload.pick() else { return }
                guard !url.isEmpty else { nav.toast("동영상 업로드에 실패했습니다. 다시 시도해주세요.", error: true); return }
                FTHaptic.success()
                add(url)
                nav.toast("동영상이 업로드되었습니다. 저장하기를 눌러야 반영됩니다.")
            } catch let error as RegisterVideoUpload.Heavy { nav.toast(error.localizedDescription, error: true) }
            catch { if let message = error.ftMessage { FTHaptic.error(); nav.toast(message.isEmpty ? "동영상 업로드에 실패했습니다." : String(message.prefix(80)), error: true) } }
        }
    }
}

/// 언론 기사 — 링크를 넣으면 카톡 링크 카드처럼 그림 · 제목 · 설명이 붙는다
struct ProEditPress: View {
    @Bindable var model: ProEditModel
    @State private var link = ""
    @State private var reading = false
    @Environment(\.ftNav) private var nav

    var body: some View {
        ProEditSection(.press, "언론 기사", info: "기사 링크를 넣으면 카드로 보여요. 기사가 없으면 행사 기사 작성을 신청해 보세요.", aside: "\(model.form.articles.count) / \(ProEditModel.mostArticles)") {
            VStack(spacing: 12) {
                ForEach(model.form.articles) { one in
                    ProArticleCard(article: one)
                        .overlay(alignment: .topTrailing) {
                            RegisterCross(label: "기사 링크 삭제") { withAnimation(.mySoft(0.28)) { model.form.articles.removeAll { $0.url == one.url } } }
                        }
                        .transition(.offset(y: 8).combined(with: .opacity))
                }
                ProEditAdd(placeholder: "기사 링크 붙여넣기", label: "기사 추가", text: $link, busy: reading, enabled: model.articlesReady, action: add)
                Button { FTHaptic.tap(); nav.push("/my/article-request") } label: {
                    HStack(spacing: 8) {
                        Text("행사 기사 작성 신청하기").ft(16, .semibold, .ftInk, ls: -0.32)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ftMute)
                    }
                    .frame(minHeight: 60).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.985))
                .padding(.bottom, -14)
            }
        }
    }

    private func add() {
        let url = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !url.isEmpty, !reading, model.articlesReady else { return }
        guard model.form.articles.count < ProEditModel.mostArticles else { nav.toast("기사 링크는 10개까지 넣을 수 있어요", error: true); return }
        reading = true
        Task {
            defer { reading = false }
            do {
                let j = try await FTAPI.post("/pro/article-preview", ["url": url], timeout: 15)
                guard let one = ProEditModel.article(j.link) else { throw FTAPI.Failure(status: 0, message: "링크를 불러오지 못했어요. 주소를 확인해 주세요", body: j) }
                guard !model.form.articles.contains(where: { $0.url == one.url }) else { nav.toast("이미 넣은 기사예요", error: true); return }
                FTHaptic.success()
                withAnimation(.mySoft(0.3)) { model.form.articles.append(one) }
                link = ""
                ftHideKeyboard()
            } catch {
                guard error.ftMessage != nil else { return }   // 기다리는 사이 다른 계정으로 바뀌었다
                FTHaptic.error()
                let failure = error as? FTAPI.Failure
                nav.toast(failure.map { $0.status > 0 ? $0.message : "링크를 불러오지 못했어요. 주소를 확인해 주세요" } ?? "링크를 불러오지 못했어요. 주소를 확인해 주세요", error: true)
            }
        }
    }
}
