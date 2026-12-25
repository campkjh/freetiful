import SwiftUI

/// 거래 — 채팅 매칭 · 결제 조회 · 정산 내역 · 플래너 판매 · 플래너 업체
@MainActor
enum DealsPages {
    static func register() {
        AdPages.add("/admin/payments") { PaymentsPage($0) }
    }
}
