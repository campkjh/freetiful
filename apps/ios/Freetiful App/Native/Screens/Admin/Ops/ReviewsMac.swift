import SwiftUI

// 맥 — 리뷰 관리. 웹 admin/reviews 의 앱 모양 카드 · 고치기 칸 · 리뷰 올리기(왼쪽 양식 | 오른쪽 휴대폰)

/// 앱 리뷰 목록의 한 줄 모양(ad3-rv)
struct ReviewDeskCard: View {
    let name: String
    let anonymous: Bool
    let rating: Double
    let day: String
    let comment: String
    var badge = ""
    /// 앱이 이름을 가리는 규칙 그대로(FTReview)
    private var masked: String { anonymous ? "익명" : name.isEmpty ? "고객" : "\(name.prefix(1))**" }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 9) {
                Text("🚀").font(.system(size: 14)).frame(width: 34, height: 34).background(Color(ft: 0xF3F4F6), in: Circle()).accessibilityHidden(true)
                Text(masked).ft(14, .regular, Color(ft: 0x4B5563))
            }
            HStack(spacing: 0) {
                HStack(spacing: 1) { ForEach(1...5, id: \.self) { n in OpsStar(14, on: Double(n) <= rating.rounded()) } }
                Text(String(format: "%.1f", rating)).ft(13, .bold, Color(ft: 0x191F28)).padding(.leading, 5)
                Text(day.replacingOccurrences(of: "-", with: ".")).ft(12.5, .regular, Color(ft: 0x9CA3AF)).padding(.leading, 8)
            }
            .monospacedDigit().padding(.top, 2.5)
            Text(comment.isEmpty ? "여기에 리뷰 내용이 보여요" : comment).ft(14.5, .regular, Color(ft: comment.isEmpty ? 0xB0B8C1 : 0x191F28), lh: 1.7)
            if !badge.isEmpty { Text(badge).ft(11.5, .regular, Color(ft: 0x6B7280)).padding(.horizontal, 9).padding(.vertical, 3).background(Color(ft: 0xF3F4F6), in: RoundedRectangle(cornerRadius: 11, style: .continuous)).padding(.top, 2.5) }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.vertical, 18).frame(maxWidth: .infinity, alignment: .leading)
    }
}
/// 아래에 이어지는 빈 리뷰(뼈대)
private struct ReviewGhost: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Circle().fill(Color(ft: 0xF3F4F6)).frame(width: 34, height: 34)
            ForEach([0.46, 1, 0.72], id: \.self) { w in
                GeometryReader { box in RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color(ft: 0xF4F4F6)).frame(width: box.size.width * w) }.frame(height: 11)
            }
        }
        .padding(.top, 19).padding(.bottom, 18).overlay(alignment: .top) { Rectangle().fill(Color(ft: 0xF3F4F6)).frame(height: 1) }.accessibilityHidden(true)
    }
}

/// 상세 — 이름표 → 앱에 보이는 모양 → 고치기 → 행사
struct ReviewDeskEdit: View {
    let r: OpsReview
    @Binding var name: String
    @Binding var comment: String
    let saveName: () -> Void
    let saveComment: () -> Void
    let saveDay: (String) -> Void
    @Environment(\.ftNav) private var nav
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 5) {
                AdTag(r.byAdmin ? "관리자가 올렸어요" : "회원이 썼어요", r.byAdmin ? .blue : .gray)
                if !r.visible { AdTag("앱에 안 보여요", .orange) }
                if r.anonymous { AdTag("익명") }
            }
            .padding(.bottom, 14)
            card.padding(.bottom, 26)
            line
            AdSec("고치기", help: "칸을 벗어나면 저절로 저장돼요.") { fields }.padding(.vertical, 18)
            line
            AdSec("행사") { event }.padding(.top, 18)
        }
    }
    private var line: some View { Rectangle().fill(DA.line).frame(height: 1) }
    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        return ReviewDeskCard(name: name, anonymous: r.anonymous, rating: r.rating, day: r.day, comment: comment)
            .padding(.horizontal, 18).padding(.vertical, 4)
            .background { shape.fill(.white).shadow(color: Color(ft: 0x14183C).opacity(0.05), radius: 15, y: 10) }
            .overlay { shape.strokeBorder(Color(ft: 0xEFEFF3), lineWidth: 1) }
    }
    private var fields: some View {
        VStack(alignment: .leading, spacing: 16) {
            DAField("작성자") { DAInput(r.anonymous ? "익명" : "이름", Binding(get: { name }, set: { name = String($0.prefix(30)) }), leave: saveName) }
            DAField("내용", count: "\(comment.count)자") { OpsArea("", $comment, lines: 4, leave: saveComment) }
            DAField("작성한 날") { DADate("날짜", Binding(get: { r.day }, set: { if !$0.isEmpty { saveDay($0) } }), long: true, must: true) }
        }
    }
    private var event: some View {
        AdInfo([r.proId.map { id in AdInfo.Line("사회자", r.pro) { nav.push("/admin/pros?open=\(FTRoutes.escape(id))") } } ?? .init("사회자", r.pro),
                .init("행사", r.event), .init("날짜", r.when.isEmpty ? nil : r.when), .init("장소", r.place), .init("금액", (r.amount ?? 0) > 0 ? AdText.won(r.amount ?? 0) : nil)])
    }
}

/// 리뷰 올리기의 휴대폰 — 자리에 맞춰 줄인다(웹 Phone 과 같은 셈)
struct ReviewStage: View {
    let pro: String?
    let form: ReviewWriteScreen.Form
    var body: some View {
        GeometryReader { box in
            let w = box.size.width - 48 - 24, h = max(320, box.size.height - 52 - 55)
            let k = min(max(0.62, min(1, w / 375, h / 700)), w / 375)
            DAPhone(height: min(h, 780 * k), width: 375 * k, tag: form.visible ? nil : AdTag("앱에 안 보여요", .orange)) { screen }
                .frame(width: box.size.width, height: box.size.height)
        }
    }
    private var screen: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("리뷰 전체보기").ft(18, .bold, Color(ft: 0x191F28), lh: 1.4)
            Text(pro.map { "\($0) 사회자" } ?? "사회자").ft(14, .regular, Color(ft: 0x8B95A1), lh: 1.4).padding(.top, 5.5).padding(.bottom, 10)
            ReviewDeskCard(name: form.name, anonymous: form.anonymous, rating: Double(form.rating), day: form.day, comment: form.comment, badge: [form.event, form.place].filter { !$0.isEmpty }.joined(separator: " · "))
            ReviewGhost(); ReviewGhost()
        }
        .padding(.horizontal, 18).padding(.vertical, 24).opacity(form.visible ? 1 : 0.4)
        .animation(.easeOut(duration: 0.3), value: form.visible)
    }
}

/// 리뷰 올리기의 왼쪽 양식
struct ReviewDeskForm: View {
    @Binding var f: ReviewWriteScreen.Form
    @Binding var pro: String?
    /// (id, 이름 · 이메일) — 아직이면 nil
    let pros: [(String, String)]?
    @State private var clock = ""

    var body: some View {
        DAGroup("누구의 리뷰인가요") { DASelect("사회자", [("", pros == nil ? "불러오는 중" : "사회자를 골라 주세요")] + (pros ?? []), pro ?? "") { pro = $0.isEmpty ? nil : $0 }.tall() }
        DAGroup("평점") { stars }
        DAGroup("리뷰") { review }
        DAGroup("행사") { event }
        DAGroup("보이기") {
            VStack(spacing: 4) {
                DASwitchRow("앱에 보이기", help: "끄면 이 목록에만 남고 앱에는 안 보여요.", on: f.visible) { f.visible = $0 }
                DASwitchRow("익명으로", help: "앱에서 이름을 가리고 보여 줘요.", on: f.anonymous) { f.anonymous = $0 }
            }
        }
    }
    private var stars: some View {
        HStack(spacing: 2) {
            ForEach(1...5, id: \.self) { n in
                Button { FTHaptic.select(); f.rating = n } label: { OpsStar(28, on: n <= f.rating).frame(width: 34, height: 34).contentShape(Rectangle()) }
                    .buttonStyle(DAPress(scale: 0.86)).accessibilityLabel("\(n)점").accessibilityAddTraits(n == f.rating ? .isSelected : [])
            }
            Text("\(f.rating).0").ft(16, .semibold, DA.ink).monospacedDigit().contentTransition(.numericText()).padding(.leading, 8)
        }
        .animation(.easeOut(duration: 0.16), value: f.rating)
    }
    private var review: some View {
        DABoxed {
            DAField("작성자", required: true) { DAInput("예) 김하늘", Binding(get: { f.name }, set: { f.name = String($0.prefix(30)) })) }
            DAField("내용", required: true, count: "\(f.comment.count)자") { OpsArea("받은 후기를 그대로 옮겨 주세요", $f.comment, lines: 5) }
            DAField("작성한 날") { DADate("날짜", $f.day, long: true, must: true) }
            DAField("작성자 이메일") { DAInput("없으면 비워 두세요", $f.email) }
        }
    }
    private var event: some View {
        DABoxed {
            DAField("행사") { DAInput("", $f.event) }
            DAField("날짜") { DADate("행사일", Binding(get: { f.date.map { AdText.ymd($0) } ?? "" }, set: { f.date = AdText.date($0) }), long: true) }
            DAField("시간") { DAInput("--:--", $clock).onChange(of: clock) { _, now in typed(now) } }
            DAField("장소") { DAInput("예) 예시웨딩홀 3층", $f.place) }
            DAField("금액") { OpsWon(Binding(get: { Int(f.amount) ?? 0 }, set: { f.amount = $0 > 0 ? String($0) : "" }), digits: 10) }
        }
    }
    /// 숫자만 쳐도 14:30 꼴로 — 다 적었을 때만 시간이 된다
    private func typed(_ text: String) {
        let d = String(text.filter(\.isNumber).prefix(4))
        let show = d.count > 2 ? "\(d.prefix(2)):\(d.dropFirst(2))" : d
        if show != clock { clock = show }
        guard d.count == 4, let h = Int(d.prefix(2)), let m = Int(d.suffix(2)), h < 24, m < 60 else { f.time = nil; return }
        f.time = AdText.date(AdText.ymd())?.addingTimeInterval(Double(h * 3600 + m * 60))
    }
}
