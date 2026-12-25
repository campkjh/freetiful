import SwiftUI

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
        FTDialog.present { close in
            FTSheet {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 10) {
                        Image("icon-chat-notice-warning").resizable().scaledToFit().frame(width: 28, height: 28)
                        Text(info.suspended ? "메시지를 보낼 수 없어요" : "메시지가 전달되지 않았어요").ft(21, .bold, lh: 1.42, ls: -0.4)
                    }
                    Text(info.message).ft(16, .regular, .ftSub, lh: 1.55).padding(.top, 8)
                    if !info.suspended {
                        VStack(alignment: .leading, spacing: 4) {
                            Text((info.warnings > 0 ? "경고 \(info.warnings)회" : "경고") + (info.label.map { " · \($0)" } ?? "")).ft(14.5, .bold, Color(ft: 0xC9252D), ls: -0.2)
                            Text("전화번호·SNS 아이디 공유와 외부 연락·직거래 유도는 이용약관 제12조 금지행위예요. 반복되면 제13조에 따라 거래가 정지될 수 있어요.")
                                .ft(14.5, .regular, Color(ft: 0xB4373E), lh: 1.55, ls: -0.2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).padding(.vertical, 14)
                        .background(Color(ft: 0xFFF4F4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.top, 16)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            } footer: {
                HStack(spacing: FT.buttonGap) {
                    if info.suspended { FTButton("고객센터", .secondary) { close { FTNav.shared.push("/my/support") } } }
                    FTButton("확인") { close(nil) }
                }
            }
        }
    }
}
