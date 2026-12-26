import Observation
import UIKit

/// 탭 막대 · 종의 새 소식 점. 숫자는 화면들이 바로 고쳐도 된다(읽으면 0)
@MainActor
@Observable
final class FTBadges {
    static let shared = FTBadges()
    var chat = 0 { didSet { if chat != oldValue { changed() } } }
    var requests = 0 { didSet { if requests != oldValue { changed() } } }
    var bell = 0
    @ObservationIgnored private var timer: Timer?

    private func changed() {
        NotificationCenter.default.post(name: .ftBadgesChanged, object: nil)
    }

    func start() {
        NotificationCenter.default.addObserver(forName: UIApplication.willEnterForegroundNotification, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { FTBadges.shared.refresh() }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { _ in
            MainActor.assumeIsolated { if UIApplication.shared.applicationState == .active { FTBadges.shared.refresh() } }
        }
        refresh()
    }

    func refresh() {
        guard let user = FTSession.shared.user else { chat = 0; requests = 0; bell = 0; return }
        Task {
            if let j = try? await FTAPI.get("/notification/unread-count", fresh: true) { bell = j["count"].i ?? j.data["count"].i ?? j.i ?? bell }
        }
        Task {
            if let j = try? await FTAPI.get("/chat/rooms", ["limit": 50], fresh: true) { chat = j.rows.reduce(0) { $0 + $1.unreadCount.int } }
        }
        guard user.isPro else { requests = 0; return }
        Task {
            guard let j = try? await FTAPI.get("/match/pro/requests", ["limit": 20], fresh: true) else { return }
            // 새요청 화면을 마지막으로 본 뒤에 온 것만 센다
            let seen = FTStore.double("requests.viewedAt.\(user.id)")
            requests = j.rows.filter { row in
                guard ["pending", "viewed"].contains(row.status.str) else { return false }
                return seen == 0 || (row.deliveredAt.date?.timeIntervalSince1970 ?? 0) > seen
            }.count
        }
    }
}

extension Notification.Name { static let ftBadgesChanged = Notification.Name("ftBadgesChanged") }
