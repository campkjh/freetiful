import Foundation

/// 페이지별 인사이트 — 경로 틀(서버 normalizePagePath 와 같은 모양, 아이디 칸 = :id)마다 한글 이름 · 어떤 화면인지 · 그림.
/// 웹 landing-analytics/page-registry.ts 와 같은 목록이다. 새 화면을 만들면 두 곳 모두에 한 줄.
struct OpsPageMeta {
    let path: String
    let name: String
    let desc: String
    /// 분류(엑셀)
    let group: String
    /// 그림 파일 이름(확장자 없이)
    var thumb: String?
    var known = true

    private init(_ path: String, _ name: String, _ desc: String, _ group: String, _ thumb: String? = nil, known: Bool = true) {
        self.path = path; self.name = name; self.desc = desc; self.group = group; self.known = known
        self.thumb = known ? thumb ?? Self.slug(path) : nil
    }
    /// /pros/:id/reviews → pros-id-reviews
    private static func slug(_ path: String) -> String { path.dropFirst().replacingOccurrences(of: ":id", with: "id").replacingOccurrences(of: "/", with: "-") }

    /// 그림 — 웹 public/admin/pages/{이름}.webp
    var image: String? { thumb.map { "/admin/pages/\($0).webp" } }
    /// 화면에 보일 주소 — 아이디 칸은 그대로 :id(실제 주소는 사람마다 다르다)
    var url: String { "freetiful.com" + path }

    private static let byPath = Dictionary(uniqueKeysWithValues: all.map { ($0.path, $0) })
    static func of(_ path: String) -> OpsPageMeta {
        if let hit = byPath[path] { return hit }
        if path.hasPrefix("/terms/") { return OpsPageMeta(path, "약관", "약관 · 정책", "약관", "terms") }
        return OpsPageMeta(path, "기타 화면", "목록에 없는 주소", "고객", known: false)
    }

    static let all: [OpsPageMeta] = [
        .init("/main", "홈", "첫 화면 · 배너 · 퀵매칭 · 카테고리 · BEST 사회자", "고객"),
        .init("/quick-match", "퀵매칭", "조건 몇 가지로 결혼식 사회자 견적을 한 번에 요청", "고객"),
        .init("/pros", "사회자 목록", "결혼식 사회자 전체 목록 · 정렬 · 필터", "고객"),
        .init("/pros/:id", "사회자 상세", "사회자 프로필 · 영상 · 리뷰 · 문의하기", "고객"),
        .init("/pros/:id/reviews", "사회자 리뷰 전체", "한 사회자의 리뷰 모아 보기", "고객"),
        .init("/pros/:id/reviews/write", "리뷰 쓰기", "행사를 마친 고객의 리뷰 작성", "고객"),
        .init("/pros/:id/checkout", "결제하기", "견적 금액 안전결제", "고객"),
        .init("/search", "검색", "사회자 · 업체 검색", "고객"),
        .init("/businesses", "웨딩 파트너", "웨딩홀 · 스드메 · 예물 등 제휴 업체 목록", "고객"),
        .init("/businesses/:id", "웨딩 파트너 상세", "업체 사진 · 정보 · 지도 · 문의", "고객"),
        .init("/community", "웨딩숲", "예비부부 커뮤니티 피드", "고객"),
        .init("/community/:id", "웨딩숲 글", "커뮤니티 글 상세 · 댓글", "고객"),
        .init("/community/write", "웨딩숲 글쓰기", "커뮤니티 글 작성", "고객"),
        .init("/forest", "결혼의 숲", "아바타로 숲을 가꾸는 3D 게임", "고객"),
        .init("/chat", "채팅 목록", "사회자 · 고객과의 대화방 목록", "고객"),
        .init("/chat/:id", "채팅방", "1:1 대화 · 견적서 · 사진", "고객"),
        .init("/inquiries", "매칭", "내 견적 요청과 사회자 답장(매칭 탭)", "고객"),
        .init("/notifications", "알림", "받은 알림 모아 보기", "고객"),
        .init("/quote/:id", "견적서 링크", "알림 속 견적서 링크 — 열면 그 채팅방으로 넘겨 줘요", "고객", "chat-id"),
        .init("/payment/success", "결제 완료", "결제를 마친 뒤 안내", "고객"),
        .init("/payment/fail", "결제 실패", "결제가 안 됐을 때 안내", "고객"),
        .init("/safe-payment", "안전결제 안내", "프리티풀 안전결제 설명", "고객"),

        .init("/wedding-mc", "웨딩MC 랜딩", "광고로 들어오는 결혼식 사회자 랜딩 · 견적 신청", "랜딩"),
        .init("/corporate-mc", "비즈MC 랜딩", "광고로 들어오는 전문행사 사회자 랜딩 · 견적 신청", "랜딩"),

        .init("/biz", "프리티풀 비즈", "기업 행사 MC 섭외 소개", "비즈"),
        .init("/biz/ceo", "비즈 · CEO 인사말", "대표 인사말", "비즈"),
        .init("/biz/clients", "비즈 · 고객사", "함께한 기업 · 기관", "비즈"),
        .init("/biz/history", "비즈 · 연혁", "프리티풀 연혁", "비즈"),
        .init("/biz/faq", "비즈 · 자주 묻는 질문", "기업 행사 섭외 FAQ", "비즈"),
        .init("/biz/complete", "비즈 · 문의 접수 완료", "기업 행사 문의를 보낸 뒤", "비즈"),
        .init("/careers", "채용", "프리티풀 채용 안내", "비즈"),

        .init("/my", "마이", "내 정보 · 메뉴", "마이"),
        .init("/my/settings", "프로필 설정", "이름 · 사진 · 연락처", "마이"),
        .init("/my/notifications", "알림 설정", "채팅 · 예약 알림 켜고 끄기", "마이"),
        .init("/my/purchase-history", "구매 내역", "결제한 행사 · 행사 예정", "마이"),
        .init("/my/payment-history", "결제 내역", "결제 · 환불 기록", "마이"),
        .init("/my/invite", "친구 초대", "초대 보상 · 현금 지급 신청", "마이"),
        .init("/my/announcements", "공지사항", "프리티풀 공지", "마이"),
        .init("/my/faq", "자주 묻는 질문", "이용 FAQ", "마이"),
        .init("/my/support", "고객센터", "전화 · 이메일 문의", "마이"),
        .init("/my/terms", "약관 · 정책", "약관 모아 보기", "마이"),

        .init("/pro-dashboard/inquiries", "사회자 문의함", "받은 견적 요청 · 답장 관리", "사회자"),
        .init("/pro-dashboard/auto-reply", "자동응답 관리", "문의 첫 인사말 · 자동 답변 설정", "사회자"),
        .init("/my/pro-edit", "사회자 프로필 수정", "소개 · 사진 · 영상 · 가격", "사회자"),
        .init("/my/reviews", "내 리뷰 관리", "받은 리뷰 · 답글", "사회자"),
        .init("/my/revenue", "매출 내역", "달마다 매출", "사회자"),
        .init("/my/settlement", "정산 내역", "정산 예정 · 완료", "사회자"),
        .init("/my/settlement/:id", "정산 명세서", "정산 한 건 빌지", "사회자"),
        .init("/my/bank", "계좌 관리", "정산 받을 계좌", "사회자"),
        .init("/pro-register", "파트너 등록", "사회자 등록 시작", "사회자"),
        .init("/pro-register/profile", "파트너 등록 · 프로필", "등록 단계 — 소개", "사회자", "pro-register"),
        .init("/pro-register/photos", "파트너 등록 · 사진", "등록 단계 — 사진", "사회자", "pro-register"),
        .init("/pro-register/pricing", "파트너 등록 · 가격", "등록 단계 — 가격", "사회자", "pro-register"),
        .init("/pro-register/regions", "파트너 등록 · 지역", "등록 단계 — 활동 지역", "사회자", "pro-register"),
        .init("/pro-register/personal-info", "파트너 등록 · 개인 정보", "등록 단계 — 본인 정보", "사회자", "pro-register"),
        .init("/pro-register/promo-code", "파트너 등록 · 추천 코드", "등록 단계 — 추천 코드", "사회자", "pro-register"),
        .init("/pro-register/terms", "파트너 등록 · 약관 동의", "등록 단계 — 약관", "사회자", "pro-register"),
        .init("/pro-register/handover", "기존 프로필 인수", "예전 프로필을 내 계정으로", "사회자", "pro-register"),

        .init("/email/login", "이메일 로그인", "이메일 · 비밀번호 로그인", "계정"),
        .init("/email/signup", "이메일 회원가입", "이메일로 가입", "계정"),
        .init("/onboarding", "시작하기", "첫 실행 안내 · 로그인", "계정"),

        .init("/terms/service", "이용약관", "서비스 이용약관", "약관", "terms"),
        .init("/terms/privacy", "개인정보 처리방침", "개인정보 처리방침", "약관", "terms"),
        .init("/terms/refund", "환불 정책", "결제 환불 규정", "약관", "terms"),
        .init("/terms/marketing", "마케팅 수신 동의", "마케팅 정보 수신 약관", "약관", "terms"),
        .init("/terms/third-party", "제3자 제공 동의", "개인정보 제3자 제공", "약관", "terms"),
        .init("/terms/electronic-finance", "전자금융 약관", "전자금융거래 이용약관", "약관", "terms"),
        .init("/terms/meta-ads", "광고 정보 동의", "메타 광고 관련 안내", "약관", "terms"),
    ]
}
