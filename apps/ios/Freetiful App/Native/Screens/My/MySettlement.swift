import SwiftUI

/// 정산 내역(사회자) — 웹 my/settlement
struct MySettlementScreen: View {
    private struct Row: Identifiable, Equatable {
        let id: String
        let title: String
        let hint: String
        let amount: Int
        let status: String
        init(_ j: J) {
            id = j.id.str
            let e = j.event
            let kind = e.kind.text ?? "행사"
            title = e.title.text ?? (j.customerName.text.map { "\(kind) · \($0) 고객" } ?? kind)
            status = j.status.str
            amount = j.netAmount.int
            let day = { (d: Date?) -> String in
                guard let d else { return "" }
                let same = FTDate.calendar.component(.year, from: d) == FTDate.calendar.component(.year, from: Date())
                return FTDate.text(d, same ? "M월 d일" : "yyyy년 M월 d일")
            }
            let tail = status == "settled" ? (j.settledAt.date.map { "\(day($0)) 정산" }) : status == "cancelled" ? "결제 환불" : nil
            hint = [e["date"].date.map { "\(day($0)) 행사" } ?? "\(day(j.createdAt.date)) 결제", tail].compactMap { $0 }.joined(separator: " · ")
        }
    }
    private struct Page { let rows: [Row]; let total: Int; let settled: Int; let pending: Int; let pendingCount: Int }

    @Environment(\.ftNav) private var nav
    @State private var list = FTResource<Page>("my.settlement", user: true, fetch: { try await FTAPI.get("/pro/settlement-logs", ["limit": 100], fresh: true) }, map: { j in
        let m = j.meta
        let rows = j.rows.map(Row.init).filter { !$0.id.isEmpty }
        return Page(rows: rows, total: m.total.i ?? rows.count, settled: m.settledAmount.int, pending: m.pendingAmount.int, pendingCount: m.pending.int)
    })

    var body: some View {
        MyPage("정산 내역", "수수료를 뺀 받을 금액이에요", refresh: { await list.load(force: true) }) {
            FTLoad(resource: list) { page in
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("정산 받은 금액").ft(13, .regular, .ftHint)
                        Text("\(page.settled.comma)원").ft(28, .bold, .ftInk, ls: -0.6).monospacedDigit().padding(.top, 4)
                        Rectangle().fill(Color.ftFill).frame(height: 1).padding(.vertical, 16)
                        HStack {
                            Text("정산 예정 \(page.pendingCount)건").ft(15, .regular, .ftInk3)
                            Spacer()
                            Text("\(page.pending.comma)원").ft(15, .semibold, .ftInk2).monospacedDigit()
                        }
                    }
                    .padding(20)
                    .myCard()
                    .mySlide(0)
                    if page.rows.isEmpty {
                        MyEmpty(title: "아직 정산 내역이 없어요", message: "고객 결제가 끝나면 여기에 쌓여요")
                    } else {
                        MySectionTitle("행사별 정산").padding(.top, 28).mySlide(1)
                        LazyVStack(spacing: 10) {
                            ForEach(Array(page.rows.enumerated()), id: \.element.id) { i, row in rowView(row).mySlide(i + 2) }
                        }
                        if page.total > page.rows.count { Text("최근 \(page.rows.count)건까지 보여요").ft(13, .regular, .ftHint).frame(maxWidth: .infinity).padding(.top, 16) }
                    }
                }
            } skeleton: {
                VStack(spacing: 10) {
                    FTSkeleton(nil, 146, radius: 16).padding(.bottom, 28)
                    ForEach(0..<4, id: \.self) { _ in FTSkeleton(nil, 74, radius: 16) }
                }
            }
        }
        .task { await list.load() }
    }

    private func rowView(_ row: Row) -> some View {
        let off = row.status == "cancelled"
        return Button { FTHaptic.tap(); nav.push("/my/settlement/\(row.id)") } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(row.title).ft(16, .semibold, .ftInk2).lineLimit(1)
                    Text(row.hint).ft(13, .regular, .ftHint).lineLimit(1)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("\(row.amount.comma)원").ft(15, .bold, off ? .ftMute : .ftInk).strikethrough(off).monospacedDigit()
                    Text(off ? "취소" : row.status == "settled" ? "정산 완료" : "정산 예정").ft(13, .semibold, off ? .ftHint : row.status == "settled" ? Color(ft: 0x03A35F) : Color(ft: 0xE65F00))
                }
                .fixedSize()
            }
            .padding(.horizontal, 18).padding(.vertical, 14).frame(minHeight: 60)
            .myCard().contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.985))
    }
}

/// 정산 명세서 한 장 — 카카오톡으로 보내거나 이미지로 저장(웹 my/settlement/[id])
struct MyBillScreen: View {
    let id: String
    @Environment(\.ftNav) private var nav
    @State private var bill: FTResource<J>
    @State private var saver = PhotoSaver()

    init(_ c: FTRoutes.Context) {
        let id = c["id"]
        self.id = id
        _bill = State(initialValue: FTResource<J>("my.bill.\(id)", user: true, fetch: { try await FTAPI.get("/pro/settlements/\(id)/bill", fresh: true) }, map: { $0.data.isObject ? $0.data : $0 }))
    }

    var body: some View {
        MyPage("정산 명세서", "이미지로 카카오톡에 보낼 수 있어요", background: .ftFill) {
            Group {
                if let b = bill.value {
                    MyBillPaper(b: b).shadow(color: Color(ft: 0x022047, 0.08), radius: 12, y: 8).frame(maxWidth: .infinity).mySlide(0)
                } else if (bill.error as? FTAPI.Failure)?.status == 404 {
                    MyEmpty(title: "정산 명세서를 찾을 수 없어요", message: "정산 내역에서 다시 열어 주세요")
                } else if bill.error != nil {
                    FTErrorView(message: "명세서를 불러오지 못했어요") { Task { await bill.load(force: true) } }
                } else { FTSkeleton(nil, 520, radius: 24).frame(maxWidth: 360).frame(maxWidth: .infinity) }
            }
        }
        .ftBottomBar {
            if let b = bill.value {
                HStack(spacing: FT.buttonGap) {
                    FTButton("이미지 저장", .secondary) { if let image = image(b) { saver.save(image) } else { fail() } }
                    FTButton("카카오톡으로 공유") { if let image = image(b) { FTNav.shared.share([image]) } else { fail() } }
                }
            }
        }
        .task { await bill.load() }
    }

    private func fail() { FTHaptic.error(); FTToast.show("이미지를 만들지 못했어요. 잠시 뒤 다시 해 주세요", error: true) }
    private func image(_ b: J) -> UIImage? {
        let r = ImageRenderer(content: MyBillPaper(b: b).padding(20).background(Color.ftFill).environment(\.colorScheme, .light))
        r.scale = 3
        r.isOpaque = true
        return r.uiImage
    }

    private final class PhotoSaver: NSObject {
        func save(_ image: UIImage) { UIImageWriteToSavedPhotosAlbum(image, self, #selector(done(_:error:context:)), nil) }
        @objc private func done(_ image: UIImage, error: Error?, context: UnsafeRawPointer) {
            let ok = error == nil
            DispatchQueue.main.async {
                if ok { FTHaptic.success(); FTToast.show("명세서 이미지를 저장했어요") }
                else { FTHaptic.error(); FTToast.show("사진에 저장하지 못했어요. 설정에서 사진 추가를 허용해 주세요", error: true) }
            }
        }
    }
}

private struct MyBillPaper: View {
    let b: J
    var body: some View {
        let status = b.status.str
        let settled = status == "settled"
        let off = status == "cancelled"
        let fee = b.platformFee.int
        let amount = b.amount.int
        let rate = amount > 0 ? Int((Double(fee) / Double(amount) * 100).rounded()) : 0
        VStack(alignment: .leading, spacing: 0) {
            Text("프리티풀 정산 명세서").ft(13, .semibold, .ftBlue)
            Text("\(b.netAmount.int.comma)원").ft(30, .bold, .ftInk, ls: -0.8).monospacedDigit().padding(.top, 8)
            HStack(spacing: 8) {
                Text(settled ? "정산 완료" : off ? "정산 취소" : "정산 대기").ft(12.5, .bold, Color(ft: settled ? 0x03A35F : off ? 0x6B7684 : 0xE65F00))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color(ft: settled ? 0xE5F8EF : off ? 0xF2F4F6 : 0xFFF1E6), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(settled && b.settledAt.date != nil ? "\(FTDate.text(b.settledAt.date, "yyyy년 M월 d일")) 정산" : "\(FTDate.text(b.createdAt.date, "yyyy년 M월 d일")) 접수").ft(13.5, .regular, .ftHint)
            }
            .padding(.top, 10)
            group([("사회자", b.proName.text ?? "—"), ("고객", b.customerName.text ?? "—"), ("행사", [b.event.kind.text, b.event.title.text].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? "—"),
                   ("행사일", eventDay), ("장소", b.event.location.text ?? "—")])
            group([("결제 금액", "\(amount.comma)원"), ("수수료" + (rate > 0 ? " (\(rate)%)" : ""), fee > 0 ? "-\(fee.comma)원" : "0원"), ("정산 금액", "\(b.netAmount.int.comma)원")], strong: 2)
            group([("결제일", b.paidAt.date.map { FTDate.text($0, "yyyy.MM.dd HH:mm") } ?? "—")] + (b.method.text.map { [("결제 수단", $0)] } ?? [])
                  + [("정산일", b.settledAt.date.map { FTDate.text($0, "yyyy.MM.dd HH:mm") } ?? "정산 대기"), ("명세서 번호", b.no.text ?? b.id.str)])
            Text("프리티풀이 발행한 정산 명세서예요 · freetiful.com").ft(12, .regular, .ftMute).frame(maxWidth: .infinity).padding(.top, 22)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 28)
        .frame(width: 330)
        .background(Color.white)
        .clipShape(PaperShape())
    }
    private var eventDay: String {
        guard let d = b.event["date"].date else { return "—" }
        return [FTDate.text(d, "yyyy.MM.dd (E)"), b.event.time.text.map { String($0.prefix(5)) }].compactMap { $0 }.joined(separator: " ")
    }
    private func group(_ rows: [(String, String)], strong: Int? = nil) -> some View {
        VStack(spacing: 0) {
            Line().stroke(Color.ftLine, style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).padding(.bottom, 16)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                HStack(alignment: .firstTextBaseline, spacing: 16) {
                    Text(row.0).ft(14, .regular, .ftHint).fixedSize()
                    Spacer(minLength: 0)
                    Text(row.1).ft(strong == i ? 16 : 14, strong == i ? .bold : .medium, strong == i ? Color(ft: 0x1B64DA) : .ftInk2, lh: 1.4).multilineTextAlignment(.trailing).monospacedDigit()
                }
                .padding(.vertical, 5)
            }
        }
        .padding(.top, 20)
    }
    private struct Line: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: 0, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
    /// 위 둥근 모서리 24 · 아래 톱니
    private struct PaperShape: Shape {
        func path(in r: CGRect) -> Path {
            let radius: CGFloat = 24, w: CGFloat = 14, h: CGFloat = 8
            var p = Path()
            p.move(to: CGPoint(x: 0, y: radius))
            p.addArc(center: CGPoint(x: radius, y: radius), radius: radius, startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
            p.addLine(to: CGPoint(x: r.maxX - radius, y: 0))
            p.addArc(center: CGPoint(x: r.maxX - radius, y: radius), radius: radius, startAngle: .degrees(270), endAngle: .degrees(0), clockwise: false)
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - h))
            let n = max(1, Int((r.width / w).rounded()))
            let step = r.width / CGFloat(n)
            for i in 0..<n {
                let x = r.maxX - CGFloat(i) * step
                p.addLine(to: CGPoint(x: x - step / 2, y: r.maxY))
                p.addLine(to: CGPoint(x: x - step, y: r.maxY - h))
            }
            p.closeSubpath()
            return p
        }
    }
}

extension String {
    /// 비었으면 nil
    var nonEmpty: String? { isEmpty ? nil : self }
}
