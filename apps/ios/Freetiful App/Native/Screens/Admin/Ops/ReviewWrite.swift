import SwiftUI

/// 리뷰 올리기 — 따로 받은 후기를 대신 올린다. 적는 대로 앱에 보일 모양이 비친다. 평점은 하나
struct ReviewWriteScreen: View {
    /// 방금 올렸다 — 목록으로 돌아가면 새로 받는다
    @MainActor static var sent = false
    struct Form: Equatable {
        var name = "", email = "", rating = 5, comment = ""
        var event = "결혼식 사회", date: Date?, time: Date?, place = ""
        var day = AdText.ymd(), amount = "", anonymous = false, visible = true
    }
    private struct Pro: Identifiable { let id: String; let name: String; let email: String? }

    @State private var f = Form()
    @State private var start = Form()
    @State private var pro: String?
    @State private var pros: [Pro]?
    @State private var picking = false
    @State private var busy = false
    @State private var wide = false
    /// 맥 — 이 화면의 폭(왼쪽 양식 358 · 좁으면 330)
    @State private var room: CGFloat = 1200
    @Environment(\.ftNav) private var nav

    private var chosen: Pro? { pros?.first { $0.id == pro } }
    private var missing: String? {
        pro == nil ? "사회자를 골라 주세요" : f.name.trimmingCharacters(in: .whitespaces).isEmpty ? "작성자 이름을 적어 주세요"
            : f.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "리뷰 내용을 적어 주세요" : nil
    }

    var body: some View {
        Group { if AdLook.desk { desk } else { phone } }
            .task {
                guard pros == nil else { return }
                do { pros = try await AdAPI.get("/pros", ["limit": 200, "status": "approved"]).rows.map { Pro(id: $0.id.str, name: $0.name.str, email: $0.email.text) } }
                catch { if let text = error.ftMessage { FTToast.show(text, error: true) } }
            }
    }
    /// 맥 — 왼쪽 양식 | 오른쪽 휴대폰(웹 EditSplit). 단추 둘은 판 머리에
    private var desk: some View {
        HStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 36) { ReviewDeskForm(f: $f, pro: $pro, pros: pros?.map { ($0.id, [$0.name, $0.email].compactMap { $0 }.joined(separator: " · ")) }) }
                    .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 40).frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.never).frame(width: room >= 999 ? 358 : 330).overlay(alignment: .trailing) { Rectangle().fill(DA.line).frame(width: 1) }
            ReviewStage(pro: chosen?.name, form: f)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.white)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
        .background { Button("올리기") { Task { await send() } }.keyboardShortcut("s", modifiers: .command).opacity(0).accessibilityHidden(true) }
        .ftBar("리뷰 올리기", items: [FTBarItem("leave", .text("나가기"), "나가기", enabled: !busy) { if leave() { nav.pop() } },
                                  FTBarItem("send", .text(busy ? "올리는 중" : "올리기"), missing ?? "올리기 ⌘S", enabled: missing == nil && !busy, strong: true) { Task { await send() } }], onBack: leave)
    }
    private var phone: some View {
        Group {
            if wide {
                HStack(spacing: 0) {
                    ScrollView { form.padding(.horizontal, FT.gutter).padding(.vertical, 8) }.frame(width: 440)
                    ScrollView { preview.frame(maxWidth: 400).padding(24).frame(maxWidth: .infinity) }
                }
            } else {
                ScrollView { VStack(spacing: 12) { preview; form }.padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 28) }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.adBack.ignoresSafeArea())
        .onGeometryChange(for: Bool.self) { $0.size.width >= 760 } action: { wide = $0 }
        .ftBottomBar { FTButton("올리기", loading: busy) { Task { await send() } } }
        .ftBar("리뷰 올리기", onBack: leave)
        .ftSheet(isPresented: $picking) {
            FTPickSheet("사회자", items: (pros ?? []).map { (id: $0.id, title: [$0.name, $0.email].compactMap { $0 }.joined(separator: " · ")) }, selected: pro, searchable: true) { pro = $0 }
        }
    }

    // MARK: 앱에 보이는 모양

    private var preview: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("리뷰 전체보기").ft(18, .bold, .ftInk)
                    Text(chosen.map { "\($0.name) 사회자" } ?? "사회자").ft(14, .medium, .ftHint)
                }
                Spacer(minLength: 0)
                if !f.visible { AdTag("앱에 안 보여요", .orange).transition(.opacity) }
            }
            .padding(.bottom, 16)
            ReviewCard(name: f.name, anonymous: f.anonymous, rating: Double(f.rating), day: f.day, comment: f.comment, badge: [f.event, f.place].filter { !$0.isEmpty }.joined(separator: " · "))
                .opacity(f.visible ? 1 : 0.4)
        }
        .padding(20)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .animation(.easeOut(duration: 0.3), value: f.visible)
    }

    // MARK: 쓰는 칸

    private var form: some View {
        VStack(spacing: 12) {
            AdCard("누구의 리뷰인가요") { FTPickerField(placeholder: pros == nil ? "불러오는 중" : "사회자를 골라 주세요", value: chosen?.name) { if pros != nil { picking = true } } }
            AdCard("평점") {
                HStack(spacing: 2) {
                    ForEach(1...5, id: \.self) { n in
                        Button { FTHaptic.select(); f.rating = n } label: {
                            Image(systemName: "star.fill").font(.system(size: 28)).foregroundStyle(n <= f.rating ? Color.ftStar : .ftLine).frame(width: 44, height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("\(n)점").accessibilityAddTraits(n == f.rating ? .isSelected : [])
                    }
                    Text("\(f.rating).0").ft(20, .bold, .ftInk).monospacedDigit().padding(.leading, 10)
                }
                .animation(.ftSnappy, value: f.rating).padding(.leading, -8)
            }
            AdCard("리뷰") {
                VStack(alignment: .leading, spacing: 18) {
                    FTField("작성자", "예) 김하늘", text: $f.name, required: true, limit: 30)
                    VStack(alignment: .trailing, spacing: 0) {
                        FTTextArea("내용", "받은 후기를 그대로 옮겨 주세요", text: $f.comment, minLines: 5, required: true)
                        Text("\(f.comment.count)자").ft(13, .regular, .ftHint).monospacedDigit()
                    }
                    FTDateField(label: "작성한 날", placeholder: "날짜", date: Binding(get: { AdText.date(f.day) }, set: { if let day = $0 { f.day = AdText.ymd(day) } }))
                    FTField("작성자 이메일", "없으면 비워 두세요", text: $f.email, keyboard: .emailAddress)
                }
            }
            AdCard("행사") {
                VStack(alignment: .leading, spacing: 18) {
                    FTField("행사", text: $f.event)
                    HStack(spacing: 10) {
                        FTDateField(label: "날짜", placeholder: "행사일", date: $f.date)
                        FTDateField(label: "시간", placeholder: "시간", date: $f.time, kind: .time)
                    }
                    FTField("장소", "예) 예시웨딩홀 3층", text: $f.place)
                    HStack(alignment: .bottom, spacing: 10) {
                        FTField("금액", "0", text: Binding(get: { Int(f.amount)?.comma ?? "" }, set: { f.amount = String($0.filter(\.isNumber).prefix(10)) }), keyboard: .numberPad)
                        Text("원").ft(17, .medium, .ftSub).frame(height: 52)
                    }
                }
            }
            AdCard("보이기") {
                VStack(spacing: 14) {
                    toggle("앱에 보이기", "끄면 이 목록에만 남고 앱에는 안 보여요.", $f.visible)
                    toggle("익명으로", "앱에서 이름을 가리고 보여 줘요.", $f.anonymous)
                }
            }
        }
    }
    private func toggle(_ title: String, _ help: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) { HStack(spacing: 4) { Text(title).ft(16, .semibold, .ftInk2); AdHelp(help) } }.tint(.ftBlue).frame(minHeight: 32)
    }

    // MARK: 올리기 · 나가기

    private func send() async {
        guard !busy else { return }
        if let missing { FTToast.show(missing, error: true); return }
        busy = true
        defer { busy = false }
        // 평점은 하나 — 서버의 여섯 항목에 같은 값을 넣어 평균이 이 값이 되게 한다
        var body: [String: Any] = ["proProfileId": pro ?? "", "reviewerName": f.name, "reviewerEmail": f.email, "comment": f.comment, "eventTitle": f.event,
                                   "eventDate": f.date.map { AdText.ymd($0) } ?? "", "eventTime": OpsText.clock(f.time), "eventLocation": f.place,
                                   "reviewCreatedAt": "\(f.day)T\(OpsText.clock(Date()))", "amount": Int(f.amount) ?? 0, "isAnonymous": f.anonymous, "isVisible": f.visible]
        for part in FTReview.parts { body[part.1] = f.rating }
        do {
            _ = try await AdAPI.post("/reviews", body)
            FTHaptic.success(); FTToast.show("\(chosen?.name ?? "사회자")님 리뷰를 올렸어요")
            start = f
            Self.sent = true
            nav.pop()
        } catch { if let text = OpsText.fail(error, "리뷰를 올리지 못했어요") { FTToast.show(text, error: true) } }
    }
    private func leave() -> Bool {
        guard f != start, !busy else { return !busy }
        Task { if await FTDialog.ask("저장하지 않고 나갈까요?", "적은 내용이 사라져요.", ok: "나가기", cancel: "계속 쓰기") { nav.pop() } }
        return false
    }
}
