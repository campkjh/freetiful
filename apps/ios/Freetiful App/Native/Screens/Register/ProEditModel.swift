import Observation
import SwiftUI
import UIKit

/// 사회자가 고치는 자기 프로필 — 받아서 보여 주고, 바뀐 것을 저장한다(웹 my/pro-edit)
@MainActor
@Observable
final class ProEditModel {
    struct Form: Equatable {
        var phone = "", gender = "", category = "", intro = ""
        var career = 1
        var regions: [String] = [], languages: [String] = [], videos: [String] = []
        var articles: [ProDetail.Article] = []
    }
    struct Photo: Identifiable, Equatable {
        enum State: Equatable { case still, sending(Double), failed }
        let id: String
        /// 서버에 있는 사진이면 그 번호와 주소, 새로 고른 사진이면 그림과 올릴 파일
        var server: String?, url: String?
        var image: UIImage?, data: Data?
        var state = State.still
    }
    static let mostPhotos = 10, mostArticles = 10, mostIntro = 50

    var form = Form()
    private(set) var name = ""
    private(set) var hidden = false
    private(set) var hiding = false
    private(set) var photos: [Photo] = []
    private(set) var main: String?
    /// 무엇이든 보여 줄 값이 있는가 · 서버의 지금 값을 받았는가(받기 전에는 저장하지 않는다 — 옛 값으로 덮지 않게)
    private(set) var shown = false
    private(set) var ready = false
    private(set) var error: String?
    /// 서버가 기사 칸을 줬는가 — 아니면 저장할 때 열쇠를 아예 뺀다
    private(set) var articlesReady = false
    private(set) var saving = false
    let editor = RegisterEditorModel(look: .init(hint: "상세 소개를 자유롭게 작성해 주세요", least: 220, line: 1.7, side: 0))
    let upload = RegisterVideoUpload()

    /// 저장한 뒤 상세 화면이 새 값으로 준비됐는가
    @ObservationIgnored private(set) var detailReady = true

    private var base = Form()
    private var plans = RegisterPlans.Picked()
    private var removed: [String] = []
    /// 서버에 있는 사진 차례와 대표
    private var basePhotos: [String] = []
    private var baseMain: String?

    private var photosDirty: Bool {
        !removed.isEmpty || photos.map(\.server) != basePhotos.map(Optional.some) || photos.first { $0.id == main }?.server != baseMain
    }
    var dirty: Bool { form != base || editor.touched || photosDirty }

    init() { if let hit = FTCache.shared.read("pro.edit", user: true) { apply(hit.j) } }

    // MARK: 받기

    func load() async {
        do {
            let j = try await FTAPI.get("/pro/profile", fresh: true)
            guard j.id.text != nil else { throw FTAPI.Failure(status: 0, message: "프로필을 불러오지 못했어요", body: j) }
            FTCache.shared.write("pro.edit", j, user: true)
            withAnimation(.mySoft(0.3)) { apply(j); ready = true; error = nil }
        } catch { if let message = error.ftMessage { self.error = message } }
    }

    /// 손대지 않은 칸만 새 값으로 — 고치던 칸은 그대로 둔다
    private func apply(_ j: J) {
        var next = Form()
        next.phone = j.phone.text ?? j.user.phone.text ?? ""
        next.gender = j.gender.str
        next.category = j.categories.arr.first?.category["name"].str ?? ""
        next.intro = j.shortIntro.str
        next.career = j.careerYears.i.flatMap { $0 >= 0 ? $0 : nil } ?? 1
        next.regions = j.regions.arr.compactMap { $0.region["name"].text }
        if next.regions.isEmpty, j.isNationwide.bool { next.regions = ["전국가능"] }
        next.languages = j.languages.arr.compactMap(\.languageCode.text)
        next.videos = Self.lines(j.youtubeUrl.str)
        next.articles = j.articleLinks.arr.compactMap(Self.article)
        keep(\.phone, next); keep(\.gender, next); keep(\.category, next); keep(\.intro, next); keep(\.career, next)
        keep(\.regions, next); keep(\.languages, next); keep(\.videos, next); keep(\.articles, next)
        base = next
        name = j.user["name"].text ?? FTSession.shared.user?.name ?? ""
        if !hiding { hidden = j.isProfileHidden.bool }
        articlesReady = j.articleLinks.isArray
        plans = RegisterPlans.read(j.services.arr)
        editor.set(j.detailHtml.str)
        if !photosDirty { put(j.images.arr) }
        shown = true
    }
    private func keep<V: Equatable>(_ path: WritableKeyPath<Form, V>, _ next: Form) {
        if form[keyPath: path] == base[keyPath: path] { form[keyPath: path] = next[keyPath: path] }
    }
    private func put(_ images: [J]) {
        let list = images.compactMap { one -> (Photo, Bool)? in
            guard let id = one.id.text, let url = one.imageUrl.text ?? one.url.text else { return nil }
            // 방금 올린 사진은 손에 든 그림을 계속 보여 준다(다시 받는 동안 깜빡이지 않게)
            let mine = photos.first { $0.server == id }
            return (Photo(id: mine?.id ?? id, server: id, url: url, image: mine?.image), one.isPrimary.bool)
        }
        photos = list.map(\.0)
        main = (list.first(where: \.1) ?? list.first)?.0.id
        basePhotos = photos.compactMap(\.server)
        baseMain = photos.first { $0.id == main }?.server
        removed = []
    }
    /// 유튜브 · 올린 영상 주소가 줄바꿈으로 섞여 있다(같은 것은 한 번만)
    private static func lines(_ text: String) -> [String] {
        var out: [String] = []
        for one in text.components(separatedBy: "\n").map({ $0.trimmingCharacters(in: .whitespacesAndNewlines) }) where !one.isEmpty && !out.contains(one) { out.append(one) }
        return out
    }
    static func article(_ j: J) -> ProDetail.Article? {
        guard let url = j.url.text, url.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) != nil, let title = j.title.s else { return nil }
        return .init(url: url, title: title, desc: j.description.text, image: j.image.text, site: j.site.text, host: j.host.str)
    }

    // MARK: 사진 고르기

    var mainURL: String? { photos.first { $0.id == main }?.url }
    func add(_ images: [UIImage]) async -> Bool {
        var all = true
        for image in images.prefix(Self.mostPhotos - photos.count) {
            guard let (data, small) = await Task.detached(priority: .userInitiated, operation: { Self.pack(image) }).value else { all = false; continue }
            withAnimation(.mySoft(0.3)) {
                let one = Photo(id: UUID().uuidString, image: small, data: data)
                photos.append(one)
                if main == nil { main = one.id }
            }
        }
        return all
    }
    /// 긴 변 1280 · 1.2MB 안팎이 될 때까지 화질을 0.82 → 0.55 로 낮춘다(웹 normalizeProfilePhoto 와 같은 값)
    nonisolated private static func pack(_ image: UIImage) -> (Data, UIImage)? {
        let small = FTPhotos.shrink(image, maxSide: 1280)
        var quality: CGFloat = 0.82
        guard var data = small.jpegData(compressionQuality: quality) else { return nil }
        while data.count > 1_258_291, quality > 0.55 {
            quality -= 0.08
            if let next = small.jpegData(compressionQuality: quality) { data = next }
        }
        return (data, FTPhotos.shrink(small, maxSide: 700))
    }
    func remove(_ photo: Photo) {
        withAnimation(.mySoft(0.28)) {
            if let id = photo.server, !removed.contains(id) { removed.append(id) }
            photos.removeAll { $0.id == photo.id }
            if main == photo.id { main = photos.first?.id }
        }
    }
    func setMain(_ photo: Photo) { withAnimation(.ftSpring) { main = photo.id } }

    // MARK: 공개 설정(누르는 즉시 서버에)

    /// 돌려받는 값 = 보여 줄 말과 실패했는지
    func toggleHidden() async -> (String, Bool)? {
        guard !hiding, ready else { return nil }
        let next = !hidden
        hiding = true
        hidden = next
        defer { hiding = false }
        do {
            do { _ = try await FTAPI.put("/pro/profile/visibility", ["isProfileHidden": next]) }
            catch let failure as FTAPI.Failure where [404, 405].contains(failure.status) { _ = try await FTAPI.put("/pro/profile", ["isProfileHidden": next]) }
            if var saved = FTCache.shared.read("pro.edit", user: true)?.j.raw as? [String: Any] {
                saved["isProfileHidden"] = next
                FTCache.shared.write("pro.edit", J(saved), user: true)
            }
            Task { await FTPro.feed.load(force: true) }
            return (next ? "프로필이 숨김 처리되었습니다." : "프로필 공개가 다시 켜졌습니다.", false)
        } catch {
            hidden = !next
            guard let message = error.ftMessage else { return nil }
            return (message.isEmpty ? "프로필 공개 설정을 변경하지 못했습니다." : message, true)
        }
    }

    // MARK: 저장

    enum Result { case saved(String?), photos(String), failed(String) }

    /// 서버로 보낼 값 — 웹 handleSave 의 profilePayload 와 열쇠까지 같다.
    /// 이름 · 전문영역(tags) · 사진은 여기 넣지 않는다(넣으면 서버의 값을 덮거나 지운다)
    private func payload(_ html: String) -> [String: Any] {
        var body: [String: Any] = ["phone": form.phone, "gender": form.gender, "shortIntro": form.intro, "careerYears": form.career, "detailHtml": html,
                                   "youtubeUrl": form.videos.joined(separator: "\n"), "isProfileHidden": hidden, "languages": form.languages,
                                   "regions": form.regions, "services": RegisterPlans.payload(plans)]
        if !form.category.isEmpty { body["category"] = form.category }
        if articlesReady { body["articleLinks"] = form.articles.map(\.url) }
        return body
    }

    func save() async -> Result {
        guard !saving else { return .failed("") }
        saving = true
        defer { saving = false }
        if !ready { await load() }
        guard ready else { return .failed(error ?? "저장에 실패했습니다. 다시 시도해주세요.") }
        let html = await editor.current(), sent = form, wrote = editor.touched
        editor.settle()
        // 기본 정보와 사진은 서로 기다리지 않는다
        async let info = FTAPI.post("/pro/register", payload(html), timeout: 60)
        async let pictures: Error? = syncPhotos()
        let photoError = await pictures
        do {
            let j = try await info
            base = sent
            if let photo = mainURL ?? j.user.profileImageUrl.text { FTSession.shared.update(["profileImageUrl": photo]) }
            detailReady = false
            let detail = RegisterRoutes.refreshPros(j.id.text)
            Task { await detail.value; detailReady = true }
            Task { if let j = try? await FTAPI.get("/pro/profile", fresh: true), j.id.text != nil { FTCache.shared.write("pro.edit", j, user: true) } }
            if photoError is CancellationError { return .failed("") }
            if let photoError { return .photos("기본 정보는 저장됐지만 " + String((photoError.ftMessage ?? "사진 저장에 실패했습니다. 10MB 이하 JPG/PNG 사진으로 다시 시도해주세요.").prefix(80))) }
            return .saved(j.id.text)
        } catch {
            if wrote { editor.settle(false) }
            if error is CancellationError { return .failed("") }   // 기다리는 사이 다른 계정으로 바뀌었다
            let failure = error as? FTAPI.Failure
            return .failed(failure?.status == 400 ? failure?.message ?? "" : "저장에 실패했습니다. 다시 시도해주세요.")
        }
    }

    /// 지운 사진 빼기 → 새 사진 올리기(한 번에 3장 · 3번까지 다시) → 차례와 대표. 못 올린 사진만 남아 다음 저장 때 다시 올라간다
    private func syncPhotos() async -> Error? {
        guard photosDirty else { return nil }
        let gone = removed
        await withTaskGroup(of: Void.self) { group in
            for id in gone { group.addTask { _ = try? await FTAPI.delete("/pro/profile/images/\(id)") } }
        }
        removed.removeAll { gone.contains($0) }
        basePhotos.removeAll { gone.contains($0) }

        var failure: Error?
        let waiting = photos.filter { $0.server == nil }
        for one in waiting { change(one.id) { $0.state = .sending(0) } }
        await withTaskGroup(of: (String, Swift.Result<J, Error>).self) { group in
            var next = waiting.makeIterator()
            for one in [next.next(), next.next(), next.next()].compactMap({ $0 }) { group.addTask { await self.send(one) } }
            for await (id, result) in group {
                switch result {
                case .success(let j):
                    change(id) { $0.server = j.id.text; $0.url = j.imageUrl.text; $0.data = nil; $0.state = .still }
                    if let server = j.id.text { basePhotos.append(server) }
                case .failure(let error):
                    failure = failure ?? error
                    change(id) { $0.state = .failed }
                }
                if let one = next.next() { group.addTask { await self.send(one) } }
            }
        }
        if let failure { return failure }

        do {
            let ids = photos.compactMap(\.server), top = photos.first { $0.id == main }?.server ?? ids.first
            let j = ids.isEmpty ? try await FTAPI.get("/pro/profile/images", fresh: true)
                                : try await FTAPI.put("/pro/profile/images/reorder", ["ids": ids, "primaryId": top ?? ""], timeout: 30)
            if j.isArray { put(j.arr) } else { basePhotos = ids; baseMain = top }
            return nil
        } catch { return error }
    }
    private func send(_ photo: Photo) async -> (String, Swift.Result<J, Error>) {
        guard let data = photo.data else { return (photo.id, .failure(FTAPI.Failure(status: 0, message: "사진 저장에 실패했습니다. 10MB 이하 JPG/PNG 사진으로 다시 시도해주세요.", body: .null))) }
        var last: Error = CancellationError()
        for turn in 1...3 {
            do {
                let j = try await FTAPI.upload("/pro/profile/images", file: data, name: "profile-photo.jpg", mime: "image/jpeg") { [weak self] done in
                    Task { @MainActor in self?.change(photo.id) { if case .sending = $0.state { $0.state = .sending(done) } } }
                }
                if j.id.text != nil { return (photo.id, .success(j)) }
            } catch {
                last = error
                if error is CancellationError { break }
            }
            if turn < 3 { try? await Task.sleep(for: .milliseconds(600 * turn)) }
        }
        return (photo.id, .failure(last))
    }
    private func change(_ id: String, _ edit: (inout Photo) -> Void) {
        if let at = photos.firstIndex(where: { $0.id == id }) { edit(&photos[at]) }
    }
}
