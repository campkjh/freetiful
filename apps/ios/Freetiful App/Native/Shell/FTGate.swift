import SwiftUI
import UIKit

/// 거래 정지 · 경고 안내(웹 ProSuspensionGate) — 앱을 열 때, 30분 넘게 나갔다 돌아올 때 확인한다.
///  · 정지: 확인하면 닫힌다(다음에 또 뜬다) · 경고: 동의를 눌러 서버에 남겨야 닫힌다
@MainActor
final class FTGate {
    static let shared = FTGate()
    private var checkedAt = Date.distantPast
    private var acked: String?
    private var open = false

    func start() {
        let center = NotificationCenter.default
        center.addObserver(forName: .ftSessionChanged, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.check(after: 2.5) } }
        center.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { if let self, Date().timeIntervalSince(self.checkedAt) > 1800 { self.check(after: 2.5) } }
        }
    }

    private func check(after seconds: Double) {
        guard FTSession.shared.isLoggedIn else { return }
        checkedAt = Date()
        Task {
            try? await Task.sleep(for: .seconds(seconds))   // 첫 화면이 선 뒤에
            guard !open, let j = try? await FTAPI.get("/users/me/standing", fresh: true) else { return }
            if j["suspended"].bool { show(suspended: j) }
            else if j["warning"].isObject, let id = j["warning"]["id"].text, acked != id { show(warning: j["warning"], id: id) }
        }
    }

    private func day(_ v: J) -> String? { v.date.map { FTDate.text($0, "yyyy.MM.dd") } }

    private func show(suspended j: J) {
        var rows = [("사유", j["reason"].text ?? "운영 정책 위반")]
        if let since = day(j["since"]) { rows.append(("정지일", since)) }
        rows += [("조치", "프로필 노출 중지 · 새 요청·견적·결제 중지 · 채팅 메시지 전송 중지"),
                 ("패널티", "정지 해제 전까지 모든 거래 불가 · 직거래로 생긴 손해는 이용약관 제13조에 따라 배상 책임이 있을 수 있어요")]
        open = true
        FTDialog.present(glass: true, onDismiss: { [weak self] in self?.open = false }) { close in
            FTSheet("거래가 정지되었어요", desc: "이용약관 위반이 확인되어 프리티풀에서의 거래가 정지되었어요.") {
                VStack(alignment: .leading, spacing: 12) {
                    FTGateRows(rows: rows, hot: ["사유", "패널티"], warm: false)
                    Text("이용약관 제12조(금지행위) · 제13조(이용제한 및 손해배상). 이의가 있으면 고객센터로 소명해 주세요.").ft(13, .regular, .ftHint, lh: 1.5)
                }
            } footer: {
                HStack(spacing: FT.buttonGap) {
                    FTButton("고객센터 문의", .secondary) { close { FTNav.shared.push("/my/support") } }
                    FTButton("확인") { close(nil) }
                }
            }
        }
    }

    private func show(warning w: J, id: String) {
        var rows = [("사유", w["reason"].text ?? "이용약관 위반")]
        if let day = day(w["suspendedAt"]) { rows.append(("조치", "\(day) 거래 정지 → 운영 검토 후 해제")) }
        rows += [("경고", "경고 \(w["count"].int)회 · 계정에 기록으로 남아요"),
                 ("금지", "전화번호·SNS·카톡 아이디 공유, 외부 연락·직거래 유도, 개인 계좌 안내"),
                 ("다시 하면", "경고 없이 영구 거래 정지 · 직거래로 생긴 손해는 이용약관 제13조에 따라 배상 청구")]
        open = true
        FTDialog.present(glass: true, onDismiss: { [weak self] in self?.open = false }) { close in
            FTWarnSheet(rows: rows) {
                do {
                    try await FTAPI.post("/users/me/standing/ack-warning")
                    self.acked = id
                    FTHaptic.success()
                    close(nil)
                } catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
            }
        }
    }
}

private struct FTGateRows: View {
    let rows: [(String, String)]
    let hot: Set<String>
    let warm: Bool
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(alignment: .top, spacing: 12) {
                    Text(row.0).ft(14.5, .semibold, warm ? Color(ft: 0xB4373E) : .ftHint, lh: 1.5).frame(width: 58, alignment: .leading)
                    Text(row.1).ft(14.5, hot.contains(row.0) ? .bold : .medium, hot.contains(row.0) ? Color(ft: 0xC9252D) : .ftInk3, lh: 1.5)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.vertical, 10)
                .overlay(alignment: .top) { if i > 0 { Rectangle().fill(warm ? Color(ft: 0xFBE3E4) : .ftFill).frame(height: 1) } }
            }
        }
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(warm ? Color(ft: 0xFFF4F4) : .ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

private struct FTWarnSheet: View {
    let rows: [(String, String)]
    let ack: () async -> Void
    @State private var agree = false
    @State private var busy = false
    var body: some View {
        FTSheet("마지막 경고예요", desc: "거래 정지는 풀렸지만, 같은 일이 다시 확인되면 바로 영구 정지돼요.") {
            VStack(spacing: 14) {
                FTGateRows(rows: rows, hot: ["사유", "다시 하면"], warm: true)
                Button { FTHaptic.select(); agree.toggle() } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: agree ? "checkmark.square.fill" : "square").font(.system(size: 21, weight: .medium)).foregroundStyle(agree ? Color.ftBlue : Color.ftDash)
                        Text("경고 내용을 확인했고, 다시 어기면 영구 정지된다는 데 동의해요").ft(14.5, .semibold, lh: 1.5).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(14).background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress())
                .accessibilityAddTraits(agree ? .isSelected : [])
            }
        } footer: {
            FTButton("확인했어요", loading: busy, enabled: agree) { busy = true; Task { await ack(); busy = false } }
        }
        .interactiveDismissDisabled()
    }
}
