import Foundation

/// 퀵매칭 신청 본문과 기록(웹 lib/test-lead · landing-track · 신청 시트와 같은 값). 가짜 서버 · 개발 빌드에서는 밖으로 보내지 않는다
@MainActor
enum QuickLead {
    private static let page = "quick-match"
    private static let url = FTAPI.webBase + "/quick-match"
    private static var key = UUID().uuidString.lowercased()
    private static var owner = ""
    private static var visited = Set<String>()

    /// 방문 ↔ 신청을 잇는 이번 실행의 값(계정이 바뀌면 새로)
    private static var session: String {
        let id = FTSession.shared.user?.id ?? ""
        if !owner.isEmpty, owner != id { key = UUID().uuidString.lowercased() }
        owner = id
        return key
    }
    private static var counts: Bool {
        #if DEBUG
        return FTAPI.isMock
        #else
        return true
        #endif
    }

    /// 점검용 테스트 계정인가 — 서버 match/test-lead.ts 와 같은 규칙(이름은 공백을 빼고 정확히 '테스트' · 'test' 일 때만)
    static func isTest(_ user: FTUser?) -> Bool {
        guard let user else { return false }
        if ["a7c23078-a2cd-4643-87c0-c9292321bc3b", "abe4d5ef-7331-4fcc-be36-fe1ec079c2cf"].contains(user.id) { return true }
        let name = user.name.filter { !$0.isWhitespace }
        return name == "테스트" || name.lowercased() == "test"
    }

    /// 퀵매칭 방문 1건(이번 실행 · 계정마다 한 번)
    static func visit() {
        let session = session, once = session + owner
        guard counts, !isTest(FTSession.shared.user), visited.insert(once).inserted else { return }
        Task { _ = try? await FTAPI.post("/landing/visit", ["page": page, "sessionKey": session, "landingPath": "/quick-match", "platform": "ios-app"]) }
    }
    /// 그 방문을 '견적 요청' 으로
    static func convert() {
        guard counts else { return }
        let session = session
        Task { _ = try? await FTAPI.send("POST", "/landing/convert", body: ["page": page, "sessionKey": session], auth: false) }
    }

    private static var source: [String: Any] {
        ["landingSessionKey": session, "utm_source": "", "utm_medium": "", "utm_campaign": "", "utm_term": "", "utm_content": "", "referrer": "", "landing_url": url]
    }

    static func body(_ flow: QuickFlow) -> [String: Any] {
        let venue = flow.venue.trimmingCharacters(in: .whitespacesAndNewlines)
        let answers: [String: Any] = [
            "source": "landing_quick_match", "eventDate": flow.date, "eventTime": flow.time, "region": flow.group?.label ?? "", "venue": venue,
            "mood": flow.moods.joined(separator: ", "), "part": flow.part, "genderPref": flow.gender, "contactMethod": flow.contact, "phone": flow.phone,
            "selectedCount": flow.picked.count, "quickBatch": flow.phoneShared ? "featured" : "reroll",
        ]
        return ["phone": flow.phone, "categoryId": "결혼식사회자", "type": "single", "selectedProProfileIds": flow.picked,
                "eventDate": flow.date, "eventTime": flow.time, "eventLocation": flow.place, "rawUserInput": answers.merging(source) { a, _ in a }]
    }

    /// 신청 한 건 = 시트 한 줄(웹과 같은 칸 · 같은 글). 실패해도 신청에는 영향이 없다
    static func sheet(_ flow: QuickFlow, name: String?, requestId: String) {
        #if !DEBUG
        guard !FTAPI.isMock, let url = URL(string: sheetURL) else { return }
        let tested = flow.suppressed
        let known = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let who = known.isEmpty ? "고객\(flow.phone.suffix(4))" : known
        let gender = ["male": "남성", "female": "여성", "any": "상관없음"][flow.gender] ?? ""
        let names = flow.names().joined(separator: "/"), mood = flow.moods.joined(separator: "/")
        let row: [String: Any] = [
            "formType": page, "name": tested ? "[테스트] \(who)" : who, "phone": FTPhone.pretty(flow.phone),
            "q1": flow.phoneShared ? "퀵매칭(지정 사회자)" : "퀵매칭(다른 사회자 보기)",
            "weddingDate": "\(flow.date) \(flow.time)", "region": flow.place,
            "benefits": ["분위기: \(mood)", "진행: \(flow.part)", "성별: \(gender)", "연락: \(flow.contact)",
                         "사회자 \(flow.picked.count)명" + (names.isEmpty ? "" : ": \(names)")],
            "source": tested ? "quick-match-test" : page,
            "eventTime": flow.time, "venue": flow.venue.trimmingCharacters(in: .whitespacesAndNewlines), "mood": mood, "eventPart": flow.part,
            "genderPref": gender, "contactMethod": flow.contact, "selectedPros": names, "selectedCount": flow.picked.count,
            "phoneShared": flow.phoneShared ? "Y" : "N", "matchRequestId": requestId, "isTest": tested ? "Y" : "N",
        ]
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.httpMethod = "POST"
        request.setValue("text/plain;charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: row.merging(source) { a, _ in a })
        URLSession.shared.dataTask(with: request).resume()
        #endif
    }
    #if !DEBUG
    private static let sheetURL = "https://script.google.com/macros/s/AKfycbwGOi4e1J2Q1w8x-5UEe-czB3uy6mET90xBhP9OG82fl4jRPEyYdBfqJkmDZuYJMFuc/exec"
    #endif
}
