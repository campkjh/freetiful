import SwiftUI

/// 신고 · 차단(웹 ReportBlockMenu) — 커뮤니티 글 · 댓글. 내 글이면 부르지 말 것.
///   메뉴에 넣기:  FTReport.items(.post(id), userId: …, name: …) { 다시 불러오기 }
///   바로 열기:    FTReport.report(.comment(id)) / FTReport.block(userId:name:)
@MainActor
enum FTReport {
    enum Target {
        case post(String), comment(String)
        fileprivate var body: [String: Any] {
            switch self {
            case .post(let id): ["targetType": "post", "postId": id]
            case .comment(let id): ["targetType": "comment", "commentId": id]
            }
        }
    }
    static let reasons = ["스팸/광고", "욕설/비방", "음란물/선정성", "혐오 발언", "개인정보 노출", "기타"]

    static func items(_ target: Target, userId: String, name: String, onBlocked: @escaping () -> Void = {}) -> [FTMenuItem] {
        [FTMenuItem("신고하기", symbol: "exclamationmark.bubble") { report(target) },
         FTMenuItem("이 사용자 차단하기", symbol: "person.slash", danger: true) { block(userId: userId, name: name, onBlocked: onBlocked) }]
    }

    static func report(_ target: Target) {
        FTNav.shared.requireLogin {
            FTDialog.present { _ in
                FTPickSheet("신고 사유를 선택해 주세요", items: reasons.map { (id: $0, title: $0) }) { reason in
                    Task {
                        do {
                            try await FTAPI.post("/community/reports", target.body.merging(["reason": reason]) { $1 })
                            FTHaptic.success()
                            FTToast.show("신고가 접수되었어요. 확인 후 조치할게요")
                        } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
                    }
                }
            }
        }
    }

    static func block(userId: String, name: String, onBlocked: @escaping () -> Void = {}) {
        FTNav.shared.requireLogin {
            Task {
                guard await FTDialog.ask("\(name)님을 차단할까요?", "차단하면 이 사용자의 글과 댓글이 보이지 않아요.\n차단은 상대에게 알려지지 않고, 마이페이지에서 해제할 수 있어요.", ok: "차단하기") else { return }
                do {
                    // 서버는 부를 때마다 차단 ↔ 해제를 바꾼다 — 이미 차단한 사람이라 풀려 버렸으면 한 번 더 불러 되돌린다
                    let j = try await FTAPI.post("/community/blocks", ["userId": userId])
                    if j.blocked.b == false { _ = try await FTAPI.post("/community/blocks", ["userId": userId]) }
                    FTHaptic.success()
                    FTToast.show("\(name)님을 차단했어요")
                    onBlocked()
                } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
            }
        }
    }
}
