import SwiftUI
import UIKit

/// 정산 명세서(빌지) 시트 — '정산하기' 뒤 바로 뜨고, 줄의 '빌지'로 다시 연다. 이미지로 저장 · 카카오톡으로 공유
struct SettlementBill: View {
    let id: String
    /// 방금 정산 완료로 바꾼 것
    let fresh: Bool

    @MainActor static func open(_ id: String, fresh: Bool = false) {
        FTDialog.present(large: true) { _ in SettlementBill(id: id, fresh: fresh) }
    }

    @State private var bill: J?
    @State private var failed = false
    @State private var saver = PhotoSaver()

    var body: some View {
        FTSheet("정산 명세서", desc: fresh ? "정산 완료로 바꿨어요. 사회자에게 알림도 보냈어요" : "이미지로 카카오톡에 보낼 수 있어요", inset: 0) {
            VStack(spacing: 14) {
                Group {
                    if let bill { DealBillPaper(b: bill).shadow(color: Color(ft: 0x022047, 0.08), radius: 12, y: 8) }
                    else if failed { FTEmpty("명세서를 불러오지 못했어요", "잠시 뒤 다시 열어 주세요", paper: 0).frame(height: 300) }
                    else { FTSkeleton(330, 520, radius: 24) }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(Color.ftFill)
                if let note = bill?.note.text { Text("관리자 메모 · \(note)").ft(14, .medium, .ftSub, lh: 1.5).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 24) }
            }
        } footer: {
            if let bill {
                HStack(spacing: FT.buttonGap) {
                    FTButton("이미지 저장", .secondary) { if let image = image(bill) { saver.save(image) } else { fail("이미지를 만들지 못했어요") } }
                    FTButton(Self.sendTitle) { if let image = image(bill) { Self.send(image) } else { fail("이미지를 만들지 못했어요. 잠시 뒤 다시 해 주세요") } }
                }
            }
        }
        .task {
            do {
                let j = try await AdAPI.get("/settlements/\(FTRoutes.escape(id))/bill")
                withAnimation(.easeOut(duration: 0.2)) { bill = j.data.isObject ? j.data : j }
            } catch { failed = true }
        }
    }

    #if targetEnvironment(macCatalyst)
    private static let sendTitle = "이미지 복사"
    private static func send(_ image: UIImage) { UIPasteboard.general.image = image; FTToast.show("복사했어요. 카카오톡 대화창에 붙여 넣어 주세요") }
    #else
    private static let sendTitle = "카카오톡으로 공유"
    private static func send(_ image: UIImage) { FTNav.shared.share([image]) }
    #endif
    private func fail(_ text: String) { FTHaptic.error(); FTToast.show(text, error: true) }
    private func image(_ b: J) -> UIImage? {
        let r = ImageRenderer(content: DealBillPaper(b: b).padding(20).background(Color.ftFill).environment(\.colorScheme, .light))
        r.scale = 3
        r.isOpaque = true
        return r.uiImage
    }

    private final class PhotoSaver: NSObject {
        @MainActor func save(_ image: UIImage) {
            #if targetEnvironment(macCatalyst)
            _ = MacFiles.take([image], name: "정산 명세서")
            #else
            UIImageWriteToSavedPhotosAlbum(image, self, #selector(done(_:error:context:)), nil)
            #endif
        }
        @objc private func done(_ image: UIImage, error: Error?, context: UnsafeRawPointer) {
            let ok = error == nil
            DispatchQueue.main.async {
                if ok { FTHaptic.success(); FTToast.show("명세서 이미지를 저장했어요") }
                else { FTHaptic.error(); FTToast.show("사진에 저장하지 못했어요. 설정에서 사진 추가를 허용해 주세요", error: true) }
            }
        }
    }
}

/// 영수증 종이 — 웹 SettlementBill.tsx 와 같은 줄 · 같은 계산
struct DealBillPaper: View {
    let b: J

    /// 수수료율 — 소수 한 자리까지(10% · 3.3%)
    static func rate(amount: Int, fee: Int) -> String? {
        guard amount > 0, fee > 0 else { return nil }
        let r = (Double(fee) / Double(amount) * 1000).rounded() / 10
        return r == 0 ? nil : r == r.rounded() ? "\(Int(r))" : String(format: "%.1f", r)
    }
    private var status: (String, UInt32, UInt32) {
        switch b.status.str { case "settled": ("정산 완료", 0x03A35F, 0xE5F8EF); case "cancelled": ("정산 취소", 0x6B7684, 0xF2F4F6); default: ("정산 대기", 0xE65F00, 0xFFF1E6) }
    }
    private func time(_ d: Date?) -> String { d == nil ? "—" : FTDate.text(d, "yyyy.MM.dd HH:mm") }
    private var eventDay: String {
        let e = b.event
        guard let d = e["date"].text.flatMap({ AdText.date(String($0.prefix(10))) }) else { return e.time.text ?? "—" }
        return [FTDate.text(d, "yyyy.MM.dd (E)"), e.time.text].compactMap { $0 }.joined(separator: " ")
    }

    var body: some View {
        let settled = b.status.str == "settled", fee = b.platformFee.int, tag = status
        let kind = [b.event.kind.text, b.event.title.text].compactMap { $0 }.joined(separator: " · ")
        VStack(alignment: .leading, spacing: 0) {
            Text("프리티풀 정산 명세서").ft(13, .semibold, .ftBlue)
            Text(AdText.won(b.netAmount.int)).ft(30, .bold, .ftInk, ls: -0.8).monospacedDigit().padding(.top, 8)
            HStack(spacing: 8) {
                Text(tag.0).ft(12.5, .bold, Color(ft: tag.1)).padding(.horizontal, 8).padding(.vertical, 4)
                    .background(Color(ft: tag.2), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(settled ? "\(FTDate.text(b.settledAt.date, "yyyy년 M월 d일")) 정산" : "\(FTDate.text(b.createdAt.date, "yyyy년 M월 d일")) 접수").ft(13.5, .regular, .ftHint)
            }
            .padding(.top, 10)
            group([("사회자", b.proName.str), ("고객", b.customerName.str), ("행사", kind.isEmpty ? "—" : kind), ("행사일", eventDay), ("장소", b.event.location.text ?? "—")])
            group([("결제 금액", AdText.won(b.amount.int)), ("수수료" + (Self.rate(amount: b.amount.int, fee: fee).map { " (\($0)%)" } ?? ""), fee != 0 ? "-" + AdText.won(fee) : "0원"),
                   ("정산 금액", AdText.won(b.netAmount.int))], strong: 2)
            group([("결제일", time(b.paidAt.date))] + (b.method.text.map { [("결제 수단", $0)] } ?? []) + [("정산일", settled ? time(b.settledAt.date) : "정산 대기"), ("명세서 번호", b.no.str)])
            Text("프리티풀이 발행한 정산 명세서예요 · freetiful.com").ft(12, .regular, .ftMute).frame(maxWidth: .infinity).padding(.top, 20)
        }
        .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 28)
        .frame(width: 330)
        .background(Color.white)
        .clipShape(Paper())
        .accessibilityElement(children: .contain)
    }

    private func group(_ rows: [(String, String)], strong: Int? = nil) -> some View {
        VStack(spacing: 0) {
            Dash().stroke(Color.ftLine, style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(height: 1).padding(.bottom, 16)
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
    private struct Dash: Shape { func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: 0, y: r.midY)); $0.addLine(to: CGPoint(x: r.maxX, y: r.midY)) } } }
    /// 위 둥근 모서리 24 · 아래 톱니
    private struct Paper: Shape {
        func path(in r: CGRect) -> Path {
            let top = UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24).path(in: CGRect(x: 0, y: 0, width: r.width, height: r.height - 8))
            let n = max(1, Int((r.width / 14).rounded())), step = r.width / CGFloat(n)
            var teeth = Path()
            teeth.move(to: CGPoint(x: 0, y: r.height - 9))
            for i in 0..<n {
                let x = CGFloat(i) * step
                teeth.addLine(to: CGPoint(x: x, y: r.height - 8))
                teeth.addLine(to: CGPoint(x: x + step / 2, y: r.height))
                teeth.addLine(to: CGPoint(x: x + step, y: r.height - 8))
            }
            teeth.addLine(to: CGPoint(x: r.width, y: r.height - 9))
            teeth.closeSubpath()
            return top.union(teeth)
        }
    }
}
