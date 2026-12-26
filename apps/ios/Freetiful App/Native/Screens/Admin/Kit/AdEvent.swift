import SwiftUI

// 거래 화면(결제 · 정산 · 채팅 · 리뷰)이 함께 쓰는 '누가 · 어떤 행사' 조각 — 웹 cells.tsx

/// 행사 한 건(서버 admin 응답의 event 칸)
struct AdEvent {
    let title: String?
    let kind: String?
    /// YYYY-MM-DD
    let date: String?
    let time: String?
    let place: String?
    init(_ j: J) {
        title = j.title.text; kind = j.kind.text; date = j["date"].text.map { String($0.prefix(10)) }; time = j.time.text; place = j.location.text
    }
    var isEmpty: Bool { title == nil && kind == nil && date == nil && place == nil }
    /// 26.12.31 (목) 11:00
    var when: String? {
        guard let date, let d = AdText.date(date) else { return time }
        return [AdText.day(d), time.map { String($0.prefix(5)) }].compactMap { $0 }.joined(separator: " ")
    }
    /// 오늘까지 며칠 — D-12 · 오늘 · 끝남
    var dday: String? {
        guard let date, let n = AdText.days(from: AdText.ymd(), to: date) else { return nil }
        return n < 0 ? "끝남" : n == 0 ? "오늘" : "D-\(n)"
    }
    /// 목록 줄에 — 행사 이름 / 일시 · D-day · 장소
    var line: String { isEmpty ? "행사 정보 없음" : [kind, title ?? "이름 없는 행사"].compactMap { $0 }.joined(separator: " · ") }
    var subline: String { [when.map { w in dday.map { "\(w) \($0)" } ?? w }, place].compactMap { $0 }.joined(separator: " · ") }
}
struct AdEventInfo: View {
    let event: AdEvent
    init(_ event: AdEvent) { self.event = event }
    var body: some View {
        if event.isEmpty { Text("아직 행사 정보가 없어요").ft(15, .medium, .ftHint) } else {
            AdInfo([.init("행사", event.title ?? "이름 없는 행사"), .init("종류", event.kind), .init("일시", [event.when, event.dday].compactMap { $0 }.joined(separator: " · ")), .init("장소", event.place)])
        }
    }
}

extension AdText {
    /// 두 한국 날짜 사이 며칠(뒤 − 앞)
    static func days(from a: String, to b: String) -> Int? {
        guard let x = date(a), let y = date(b) else { return nil }
        return Int((y.timeIntervalSince(x) / 86_400).rounded())
    }
}

/// 상세 맨 위 큰 금액 — 350,000원 / 카드 · 결제일 … [상태]
struct AdMoneyHero: View {
    let amount: Int
    var sub: String?
    var tag: AdTag?
    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 1) { Text(amount.comma).ft(AdLook.desk ? 26 : 30, .bold, AdLook.desk ? DA.ink : .ftInk).monospacedDigit(); Text("원").ft(AdLook.desk ? 17 : 20, AdLook.desk ? .semibold : .bold, AdLook.desk ? DA.ink : .ftInk) }
                if let sub { Text(sub).ft(AdLook.desk ? 13 : 14, AdLook.desk ? .regular : .medium, AdLook.desk ? DA.mute : .ftSub, lh: 1.43) }
            }
            Spacer(minLength: 8)
            tag.padding(.top, 8)
        }
    }
}
/// 상세 맨 위 사람 — 사진 · 이름 · 이름표 · 회색 한 줄
struct AdPersonHero: View {
    let name: String
    var photo: String?
    var sub: String?
    var tags: [AdTag] = []
    /// 맥 — 오른쪽 끝에 놓는 것(권한 고르기)
    var trailing: AnyView?
    var body: some View {
        if AdLook.desk { desk } else { phone }
    }
    private var desk: some View {
        HStack(spacing: 14) {
            DAAvatar(photo, name, 56)
            VStack(alignment: .leading, spacing: 4) {
                Text(name).ft(19, .bold, DA.ink, ls: -0.57).lineLimit(1)
                if let sub, !sub.isEmpty { Text(sub).ft(13, .regular, DA.mute).lineLimit(1) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 5) { ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in tag } }.fixedSize()
            if let trailing { trailing }
        }
        .padding(.top, 6)
    }
    private var phone: some View {
        HStack(spacing: 14) {
            FTAvatar(photo, seed: name, size: 60)
            VStack(alignment: .leading, spacing: 5) {
                Text(name).ft(22, .bold, .ftInk).lineLimit(1)
                if !tags.isEmpty { FTFlow(gap: 5, lineGap: 5) { ForEach(Array(tags.enumerated()), id: \.offset) { _, tag in tag } } }
                if let sub, !sub.isEmpty { Text(sub).ft(14, .medium, .ftSub).lineLimit(2) }
            }
            Spacer(minLength: 0)
        }
    }
}
/// 상세가 자기 자료를 따로 받을 때 — 뼈대 · 실패 · 내용
struct AdLoad<Content: View>: View {
    let data: J?
    let error: String?
    let retry: () async -> Void
    @ViewBuilder let content: (J) -> Content
    var body: some View {
        if let data { content(data) } else if let error { FTErrorView(message: error) { Task { await retry() } }.frame(minHeight: 280) } else { AdDetailSkeleton() }
    }
}
