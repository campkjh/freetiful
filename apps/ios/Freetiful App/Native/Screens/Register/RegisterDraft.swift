import Observation
import SwiftUI
import UIKit

/// 파트너스 신청에 쓰던 내용 — 회원마다 따로 이 기기에 남는다(웹 proRegister_* 와 같은 것).
/// 앱을 껐다 켜도 · 앞뒤로 오가도 그대로. 신청한 뒤에도 웹처럼 남고, 로그아웃하면 그 회원 것을 지운다
@MainActor
@Observable
final class RegisterDraft {
    struct Record: Codable, Equatable {
        var terms = Array(repeating: false, count: 5)
        var name = "", phone = "", gender = "", category = ""
        /// 전문영역(화면에서 고르기만 하고 웹처럼 서버로 보내지는 않는다)
        var tags: [String] = []
        var regions: [String] = []
        /// 사진 파일 이름(고른 차례)과 대표 사진
        var photos: [String] = []
        var main: String?
        var intro = ""
        var career = 0
        var languages: [String] = []
        var videos: [String] = []
    }

    let owner: String
    var r: Record { didSet { if r != oldValue { save() } } }
    /// 상세설명 HTML — 그림이 글 속에 들어 있어 커질 수 있으므로 파일로 둔다
    @ObservationIgnored var detail: String { didSet { if detail != oldValue { saveDetail() } } }
    /// 화면에 보일 작은 그림(파일 이름 → 그림)
    private(set) var thumbs: [String: UIImage] = [:]

    var mainIndex: Int { r.photos.firstIndex { $0 == r.main } ?? 0 }

    // MARK: 회원별로 하나

    private static var kept: RegisterDraft?
    static var current: RegisterDraft {
        let id = FTSession.shared.user?.id ?? "guest"
        if let kept, kept.owner == id { return kept }
        let next = RegisterDraft(id)
        kept = next
        return next
    }

    private init(_ owner: String) {
        self.owner = owner
        r = FTStore.string("register." + owner).flatMap { try? JSONDecoder().decode(Record.self, from: Data($0.utf8)) } ?? Record()
        detail = (try? String(contentsOf: Self.folder(owner).appendingPathComponent("detail.html"), encoding: .utf8)) ?? ""
        let names = r.photos, dir = folder
        guard !names.isEmpty else { return }
        Task {
            for name in names {
                let image = await Task.detached(priority: .userInitiated) { FTPhotos.downsample(dir.appendingPathComponent(name), maxSide: 700) }.value
                if let image { thumbs[name] = image } else { drop(name) }   // 파일이 사라졌으면 칸도 뺀다
            }
        }
    }

    /// 로그아웃하면 그 회원이 쓰던 것을 지운다. 이 기기에 저장해 둔 계정(계정 전환) 것은 남긴다
    static func watch() {
        NotificationCenter.default.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated {
                let session = FTSession.shared
                let alive = Set(session.accounts.map(\.id) + [session.user?.id].compactMap { $0 })
                let owners = FTStore.list("register.owners")
                for owner in owners where !alive.contains(owner) {
                    FTStore.set("register." + owner, nil)
                    try? FileManager.default.removeItem(at: folder(owner))
                    if kept?.owner == owner { kept = nil }
                }
                FTStore.set("register.owners", owners.filter(alive.contains))
            }
        }
    }

    // MARK: 저장

    private static func folder(_ owner: String) -> URL {
        let safe = owner.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        return URL.applicationSupportDirectory.appendingPathComponent("register/\(safe)", isDirectory: true)
    }
    private var folder: URL { Self.folder(owner) }

    private func save() {
        guard let data = try? JSONEncoder().encode(r), let text = String(data: data, encoding: .utf8) else { return }
        FTStore.set("register." + owner, text)
        let owners = FTStore.list("register.owners")
        if !owners.contains(owner) { FTStore.set("register.owners", owners + [owner]) }
    }
    private func saveDetail() {
        guard makeFolder() else { return }
        try? detail.write(to: folder.appendingPathComponent("detail.html"), atomically: true, encoding: .utf8)
        save()
    }
    private func makeFolder() -> Bool {
        var dir = folder
        guard (try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)) != nil else { return false }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return true
    }

    // MARK: 사진(긴 변 1200 · JPEG 0.75 — 웹과 같다)

    private func write(_ image: UIImage) async -> String? {
        guard makeFolder() else { return nil }
        let name = UUID().uuidString + ".jpg", to = folder.appendingPathComponent(name)
        let small: UIImage? = await Task.detached(priority: .userInitiated) {
            guard let shot = FTPhotos.picked(image, maxSide: 1200, quality: 0.75), (try? shot.data.write(to: to, options: .atomic)) != nil else { return nil }
            return FTPhotos.shrink(shot.image, maxSide: 700)
        }.value
        guard let small else { return nil }
        thumbs[name] = small
        return name
    }

    /// 돌려받는 값 = 모두 저장했는가
    func add(_ images: [UIImage]) async -> Bool {
        for image in images {
            guard let name = await write(image) else { return false }
            withAnimation(.mySoft(0.28)) { r.photos.append(name); if r.main == nil { r.main = name } }
        }
        return true
    }
    /// 자른 사진으로 바꾸기 — 자리 · 대표는 그대로
    func replace(_ old: String, _ image: UIImage) async -> Bool {
        guard let name = await write(image), let at = r.photos.firstIndex(of: old) else { return false }
        withAnimation(.mySoft(0.28)) {
            if r.main == old { r.main = name }
            r.photos[at] = name
        }
        forget(old)
        return true
    }
    func remove(_ name: String) {
        withAnimation(.mySoft(0.28)) { drop(name) }
        forget(name)
    }
    private func drop(_ name: String) {
        r.photos.removeAll { $0 == name }
        if r.main == name { r.main = r.photos.first }
    }
    private func forget(_ name: String) {
        thumbs[name] = nil
        try? FileManager.default.removeItem(at: folder.appendingPathComponent(name))
    }
    /// 저장해 둔 사진 한 장(자르기 화면에 넣을 크기 그대로)
    func full(_ name: String) -> UIImage? { UIImage(contentsOfFile: folder.appendingPathComponent(name).path) }

    // MARK: 신청

    /// 서버로 보낼 값 — 웹 profile/page.tsx 의 submitRegistration 과 열쇠까지 같다(빈 값은 열쇠를 빼고, 대표 번호는 늘 보낸다)
    func payload() async -> [String: Any] {
        let r = r, dir = folder
        var body: [String: Any] = ["mainPhotoIndex": mainIndex, "services": RegisterPlans.payload()]
        for (key, value) in [("name", r.name), ("phone", r.phone), ("gender", r.gender), ("shortIntro", r.intro), ("category", r.category),
                             ("youtubeUrl", r.videos.filter { !$0.isEmpty }.joined(separator: "\n")), ("detailHtml", detail)] where !value.isEmpty { body[key] = value }
        if r.career > 0 { body["careerYears"] = r.career }
        if !r.languages.isEmpty { body["languages"] = r.languages }
        if !r.regions.isEmpty { body["regions"] = r.regions }
        let photos = await Task.detached(priority: .userInitiated) {
            r.photos.compactMap { (try? Data(contentsOf: dir.appendingPathComponent($0))).map { "data:image/jpeg;base64," + $0.base64EncodedString() } }
        }.value
        if !photos.isEmpty { body["photos"] = photos }
        return body
    }
}
