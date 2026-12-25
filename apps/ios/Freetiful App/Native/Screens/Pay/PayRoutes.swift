import SwiftUI

/// 견적 결제 — 주소 등록. 카드 입력 · 카드사 인증은 토스 페이지가 하고(PayWidget), 주문서와 결과는 앱이 그린다
@MainActor
enum PayRoutes {
    static func register() {
        for path in ["/pros/:id/checkout", "/pros/checkout"] { FTRoutes.register(path, login: true, full: true, tab: "chat") { CheckoutScreen($0) } }
        FTRoutes.register("/payment/success", login: true, full: true, tab: "chat") { PaySuccessScreen($0) }
        FTRoutes.register("/payment/fail", login: false, full: true, tab: "chat") { PayFailScreen($0) }
    }
}
