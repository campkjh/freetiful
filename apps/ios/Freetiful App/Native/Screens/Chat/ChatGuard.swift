import Foundation

/// 서버가 막은 글(연락처 · 외부 유도 · 거래 정지) — 보낸 사람에게만 뜨는 경고창.
/// 앱 어디서 보내든 오류를 넘기면 된다:   catch { if ChatGuard.show(error) { return }  … }
@MainActor
enum ChatGuard {
    struct Info: Error, Equatable {
        var suspended: Bool
        var message: String
        var label: String?
        var warnings: Int
    }

    nonisolated static func read(_ j: J) -> Info? {
        guard let code = j.code.text, code == "CHAT_CONTACT_BLOCKED" || code == "PRO_SUSPENDED" else { return nil }
        let raw = j.message.exists ? j.message : j.error
        return Info(suspended: code == "PRO_SUSPENDED", message: raw.isArray ? raw.strings.joined(separator: " ") : raw.str, label: j.label.text, warnings: j.warnings.int)
    }
    nonisolated static func read(_ error: Error) -> Info? {
        if let info = error as? Info { return info }
        return (error as? FTAPI.Failure).flatMap { read($0.body) }
    }

    /// 막힘이면 경고창을 띄우고 true
    @discardableResult
    static func show(_ error: Error) -> Bool {
        guard let info = read(error) else { return false }
        show(info)
        return true
    }

    static func show(_ info: Info) {
        FTHaptic.warn()
        var text = info.message
        if !info.suspended {
            text += "\n\n" + (info.warnings > 0 ? "경고 \(info.warnings)회" : "경고") + (info.label.map { " · \($0)" } ?? "")
                + "\n전화번호·SNS 아이디 공유와 외부 연락·직거래 유도는 이용약관 제12조 금지행위예요. 반복되면 제13조에 따라 거래가 정지될 수 있어요."
        }
        Task {
            let picked = await FTDialog.choose(info.suspended ? "메시지를 보낼 수 없어요" : "메시지가 전달되지 않았어요", text, info.suspended ? ["고객센터", "확인"] : ["확인"])
            if picked == "고객센터" { FTNav.shared.push("/my/support") }
        }
    }
}
