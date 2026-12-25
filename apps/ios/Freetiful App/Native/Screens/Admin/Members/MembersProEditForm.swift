import SwiftUI

/// 사회자 편집에서 고치는 값(본문은 편집기가 따로 갖는다)
struct MbProForm: Equatable {
    struct Plan: Equatable, Identifiable {
        let id = UUID()
        var title = "", text = "", price = ""
        static func == (a: Plan, b: Plan) -> Bool { a.title == b.title && a.text == b.text && a.price == b.price }
    }
    var name, phone, gender, category, intro, career, status: String
    var years: Int
    var tags, regions, languages: [String]
    /// 주소 — 새로 고른 사진은 저장할 때까지 임시 파일(file://)
    var photos: [String]
    var main: Int
    var videos: [String]
    var plans: [Plan]
    var featured, logo, hidden: Bool

    init(_ d: J) {
        name = d.user.name.str; phone = MbText.phone(d.user.phone.str); category = d.categories.arr.compactMap(\.category.name.text).first ?? ""
        let g = d.gender.str.trimmingCharacters(in: .whitespaces).lowercased()
        gender = g == "male" || g.contains("남") ? "male" : g == "female" || g.contains("여") ? "female" : ""
        intro = d.shortIntro.str; career = d.mainExperience.str; status = d.status.text ?? "pending"; years = max(1, d.careerYears.int)
        tags = d.tags.strings; regions = d.regions.arr.compactMap(\.region.name.text).map { $0 == "전국" ? "전국가능" : $0 }; languages = d.languages.arr.compactMap(\.languageCode.text)
        photos = d.images.arr.compactMap(\.imageUrl.text); main = max(0, d.images.arr.firstIndex { $0.isPrimary.bool } ?? 0)
        videos = d.youtubeUrl.str.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        plans = d.services.arr.map { Plan(title: $0.title.str, text: $0.description.str, price: $0.basePrice.int > 0 ? "\($0.basePrice.int)" : "") }
        featured = d.isFeatured.bool; logo = d.showPartnersLogo.bool; hidden = d.isProfileHidden.bool
    }

    /// 바뀐 값만 서버 이름으로
    func changes(from s: MbProForm) -> [String: Any] {
        var b: [String: Any] = [:]
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if clean != s.name { b["name"] = clean }
        if phone != s.phone { b["phone"] = MbText.digits(phone) }
        if gender != s.gender { b["gender"] = gender }
        if category != s.category { b["category"] = category }
        if intro != s.intro { b["shortIntro"] = intro }
        if years != s.years { b["careerYears"] = years }
        if career != s.career { b["mainExperience"] = career }
        if tags != s.tags { b["tags"] = tags }
        if regions != s.regions { b["regions"] = regions.map { $0 == "전국가능" ? "전국" : $0 } }
        if languages != s.languages { b["languages"] = languages }
        if photos != s.photos || main != s.main { b["photos"] = photos; b["mainPhotoIndex"] = main }
        if videos != s.videos { b["youtubeUrl"] = videos.joined(separator: "\n") }
        if plans != s.plans {
            b["services"] = plans.filter { !$0.title.mbTrim.isEmpty }.map { p in
                var one: [String: Any] = ["title": p.title.mbTrim, "basePrice": Int(p.price) ?? 0]
                if !p.text.mbTrim.isEmpty { one["description"] = p.text.mbTrim }
                return one
            }
        }
        if status != s.status { b["status"] = status }
        if featured != s.featured { b["isFeatured"] = featured }
        if logo != s.logo { b["showPartnersLogo"] = logo }
        if hidden != s.hidden { b["isProfileHidden"] = hidden }
        return b
    }
    /// 저장하는 동안 더 고친 칸은 지키고, 나머지는 저장된 값으로
    func merged(sent: MbProForm, saved: MbProForm) -> MbProForm {
        var out = saved
        func keep<V: Equatable>(_ k: WritableKeyPath<MbProForm, V>) { if self[keyPath: k] != sent[keyPath: k] { out[keyPath: k] = self[keyPath: k] } }
        keep(\.name); keep(\.phone); keep(\.gender); keep(\.category); keep(\.intro); keep(\.career); keep(\.status); keep(\.years); keep(\.tags); keep(\.regions)
        keep(\.languages); keep(\.photos); keep(\.main); keep(\.videos); keep(\.plans); keep(\.featured); keep(\.logo); keep(\.hidden)
        return out
    }

    static let wedding = ["결혼식", "돌잔치", "회갑/칠순", "상견례"]
    static let event = ["기업행사", "컨퍼런스/세미나", "체육대회", "송년회/시무식", "레크리에이션", "팀빌딩", "라이브커머스", "기업PT", "축제/페스티벌", "공식행사"]
    static let etc = ["레슨/클래스", "쇼호스트", "축가/연주"]
    static let areas = ["전국가능", "수도권(서울/인천/경기)", "강원도", "충청권", "전라권", "경상권", "제주"]
    static let tongues = ["영어", "일본어", "중국어", "스페인어", "프랑스어", "독일어", "러시아어", "아랍어", "베트남어", "태국어"]
    static let kinds = ["사회자", "쇼호스트", "축가/연주"]
    static let states = [("draft", "임시"), ("pending", "대기"), ("approved", "승인"), ("rejected", "반려"), ("suspended", "중지")]
    static let mostPhotos = 30
    static let mostVideo = 100 << 20
}

extension String {
    var mbTrim: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

/// 사회자 편집의 자료와 저장
@MainActor @Observable
final class MbProEdit {
    let id: String
    private(set) var data: J?
    private(set) var error: String?
    private(set) var saved: MbProForm?
    var form: MbProForm?
    /// 이어진 기록(이것만 다시 받을 때가 있다)
    private(set) var relations = J.null
    private(set) var busy = false
    /// 사진을 읽는 중
    private(set) var adding = false
    /// 영상을 올리는 정도(nil = 안 올림)
    private(set) var sending: Double?
    let editor = MbEditorModel(hint: "사회자 상세 화면에 보일 글이에요. 제목 · 사진 · 맞춤을 자유롭게 쓸 수 있어요")

    init(_ id: String) { self.id = id }

    private var path: String { "/pros/\(id)" }
    var dirty: Bool { editor.changed || (form.map { f in saved.map { !f.changes(from: $0).isEmpty } ?? false } ?? false) }
    /// 미리보기에 쓰는 본문
    var html: String { editor.changed ? editor.live : data?.detailHtml.str ?? "" }
    /// 지금 저장된 대로면 앱에 안 보이는 까닭
    var unseen: String? { form.flatMap { $0.hidden ? "숨겨서 앱에는 안 보여요" : $0.status != "approved" ? "승인 전이라 앱에는 안 보여요" : nil } }

    func load() async {
        guard data == nil else { return }
        do { take(try await AdAPI.get(path), sent: nil); error = nil }
        catch { if let text = MbText.fail(error, "사회자 정보를 불러오지 못했어요") { self.error = text } }
    }
    func reloadRelations() async { if let j = try? await AdAPI.get(path) { relations = j.adminRelations } }
    private func take(_ j: J, sent: MbProForm?) {
        let next = MbProForm(j)
        if let now = form, let sent { form = now.merged(sent: sent, saved: next) } else { form = next }
        data = j; saved = next; relations = j.adminRelations
        editor.set(j.detailHtml.str)
    }
    func reset() {
        withAnimation(.ftSpring) { form = saved }
        editor.reset(data?.detailHtml.str ?? "")
    }

    // MARK: 저장

    /// 서버에 보내고, 받은 값으로 화면을 다시 채운다
    private func send(_ patch: [String: Any], status: String, from sent: MbProForm?) async throws {
        // ⚠ 서버는 상태를 안 보내면 임시 · 반려 사회자를 '대기'로 돌리고, 승인을 보내면 승인한 날을 오늘로 바꾼다
        //   → 승인 · 중지는 바꿀 때만, 그 밖의 상태는 늘 같이 보낸다
        var body = patch
        if patch["status"] == nil, status != "approved", status != "suspended" { body["status"] = status }
        if let photos = patch["photos"] as? [String] { body["photos"] = try await Self.wire(photos) }
        if patch["detailHtml"] != nil { editor.settle(true) }
        do {
            // 새 사진은 본문에 실려 가서 오래 걸릴 수 있다
            let r = try await FTAPI.patch("/admin\(path)/full", body, timeout: 90)
            take(r.id.text != nil ? r : try await AdAPI.get(path), sent: sent)
        } catch {
            if patch["detailHtml"] != nil { editor.settle(false) }
            throw error
        }
        if patch["status"] != nil { AdBadge.shared.recount() }
        NotificationCenter.default.post(name: .mbProSaved, object: id)
    }
    func save() async {
        guard let form, let saved, let data, !busy, dirty else { return }
        if form.name.mbTrim.isEmpty { FTToast.show("이름을 써 주세요", error: true); return }
        if form.plans.contains(where: { $0.title.mbTrim.isEmpty && !($0.price.isEmpty && $0.text.mbTrim.isEmpty) }) { FTToast.show("플랜 이름을 써 주세요", error: true); return }
        if form.status != saved.status, form.status == "suspended" {
            guard await FTDialog.ask("\(saved.name) 사회자를 중지할까요?", "앱 목록과 검색에서 빠지고, 다시 승인할 때까지 안 보여요.", ok: "중지하기") else { return }
        }
        var patch = form.changes(from: saved), back = saved.changes(from: form)
        if editor.changed { patch["detailHtml"] = await editor.current(); back["detailHtml"] = data.detailHtml.str }
        busy = true
        defer { busy = false }
        do {
            try await send(patch, status: form.status, from: form)
            FTHaptic.success()
            if patch["status"] != nil { FTToast.show("저장했어요") } else {
                // 되돌리기 = 같은 칸을 예전 값으로
                let was = saved.status
                MbUndo.show("저장했어요") {
                    // 저장한 뒤에 새로 고친 칸은 그대로 둔다
                    do { try await self.send(back, status: was, from: self.saved); FTToast.show("저장하기 전으로 되돌렸어요") } catch { MbText.toast(error, "되돌리지 못했어요") }
                }
            }
        } catch { MbText.toast(error, patch["phone"] != nil ? "저장하지 못했어요. 이 번호를 쓰는 회원이 이미 있는지 봐 주세요" : "저장하지 못했어요") }
    }
    /// 새로 고른 사진(임시 파일)은 본문에 실어 보낸다 — 웹과 같은 길
    private static func wire(_ photos: [String]) async throws -> [String] {
        try await Task.detached(priority: .userInitiated) {
            try photos.map { src in
                guard src.hasPrefix("file://"), let url = URL(string: src) else { return src }
                return "data:image/jpeg;base64," + (try Data(contentsOf: url)).base64EncodedString()
            }
        }.value
    }

    // MARK: 사진 · 영상

    func addPhotos() async {
        guard let form, form.photos.count < MbProForm.mostPhotos, !adding else { return }
        let picked = await FTPhotos.choose(limit: MbProForm.mostPhotos - form.photos.count, maxSide: 1200)
        guard !picked.isEmpty else { return }
        adding = true
        defer { adding = false }
        // 웹과 같은 크기(긴 변 1200 · 0.78)
        let files: [String] = await Task.detached(priority: .userInitiated) {
            picked.compactMap { one in
                guard let small = FTPhotos.picked(one.image, maxSide: 1200, quality: 0.78) else { return nil }
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("mb-\(UUID().uuidString).jpg")
                return (try? small.data.write(to: url)) == nil ? nil : url.absoluteString
            }
        }.value
        if files.count < picked.count { FTToast.show("사진을 읽지 못했어요. 다른 사진으로 해 보세요", error: true) }
        withAnimation(.ftSpring) { self.form?.photos.append(contentsOf: files) }
    }
    /// 대표는 사진을 따라간다
    func movePhoto(_ src: String, to: Int) {
        guard var f = form, let from = f.photos.firstIndex(of: src), from != to, f.photos.indices.contains(to) else { return }
        let main = f.photos.indices.contains(f.main) ? f.photos[f.main] : nil
        f.photos.insert(f.photos.remove(at: from), at: to)
        f.main = main.flatMap { f.photos.firstIndex(of: $0) } ?? 0
        withAnimation(.ftSnappy) { form = f }
    }
    func removePhoto(_ src: String) {
        guard var f = form, let i = f.photos.firstIndex(of: src) else { return }
        f.photos.remove(at: i)
        f.main = i < f.main ? f.main - 1 : i == f.main ? 0 : f.main
        withAnimation(.ftSpring) { form = f }
    }

    @discardableResult
    func addVideo(_ raw: String) -> Bool {
        let v = raw.mbTrim
        guard !v.isEmpty, let videos = form?.videos else { return false }
        guard v.range(of: "^(https?://|/uploads/)", options: [.regularExpression, .caseInsensitive]) != nil else { FTToast.show("https:// 로 시작하는 주소를 넣어 주세요", error: true); return false }
        let tube = FTVideo.youtube(v)
        if videos.contains(v) || (tube != nil && videos.contains { FTVideo.youtube($0) == tube }) { FTToast.show("이미 넣은 영상이에요"); return true }
        withAnimation(.ftSpring) { form?.videos.append(v) }
        return true
    }
    func toggleYoutube(_ tube: String) {
        guard let videos = form?.videos else { return }
        withAnimation(.ftSpring) {
            if videos.contains(where: { FTVideo.youtube($0) == tube }) { form?.videos.removeAll { FTVideo.youtube($0) == tube } } else { form?.videos.append("https://www.youtube.com/watch?v=\(tube)") }
        }
    }
    func uploadVideo() async {
        guard sending == nil, let one = await FTPhotos.pick(limit: 1, onlyVideos: true).first else { return }
        guard one.isVideo, let file = one.fileURL else { FTToast.show("영상 파일만 올릴 수 있어요", error: true); return }
        guard one.bytes <= MbProForm.mostVideo else { FTToast.show("100MB 이하 영상만 올릴 수 있어요", error: true); return }
        sending = 0
        defer { sending = nil }
        do {
            let r = try await FTAPI.upload("/admin/upload/video", fileURL: file, name: one.name, mime: one.mime, direct: true) { done in Task { @MainActor in if self.sending != nil { self.sending = done } } }
            guard let src = r.url.text else { FTToast.show("영상을 올리지 못했어요", error: true); return }
            if form?.videos.contains(src) == false { withAnimation(.ftSpring) { form?.videos.append(src) } }
            FTToast.show("영상을 올렸어요. 저장하면 앱에 보여요")
        } catch { MbText.toast(error, "영상을 올리지 못했어요") }
    }
}
