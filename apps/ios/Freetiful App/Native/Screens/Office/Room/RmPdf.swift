import PDFKit
import SwiftUI

/// PDF — 두 손가락 · 두 번 눌러 확대, 아래 가운데 쪽 번호(웹 PdfView). 시스템 문서 보기보다 바로 뜬다
struct RmPdf: View {
    let doc: PDFDocument
    @State private var page = 1
    var body: some View {
        Page(doc: doc) { next in withAnimation(.ftSnappy) { page = next } }
            .overlay(alignment: .bottom) {
                Text("\(page) / \(doc.pageCount)").ft(13.5, .semibold, .ftInk, ls: 0).monospacedDigit().contentTransition(.numericText())
                    .padding(.horizontal, 14).frame(height: 34).ftGlass(Capsule()).padding(.bottom, 14).allowsHitTesting(false)
            }
    }

    private struct Page: UIViewRepresentable {
        let doc: PDFDocument
        let turned: (Int) -> Void
        func makeCoordinator() -> Watch { Watch() }
        func makeUIView(context: Context) -> PDFView {
            let v = PDFView()
            v.backgroundColor = .ftFill
            v.displayMode = .singlePageContinuous
            v.pageBreakMargins = UIEdgeInsets(top: 6, left: 12, bottom: 6, right: 12)
            v.document = doc
            v.autoScales = true
            context.coordinator.token = NotificationCenter.default.addObserver(forName: .PDFViewPageChanged, object: v, queue: .main) { [weak v] _ in
                MainActor.assumeIsolated { if let v, let now = v.currentPage { turned((v.document?.index(for: now) ?? 0) + 1) } }
            }
            return v
        }
        func updateUIView(_ v: PDFView, context: Context) {}
        final class Watch {
            var token: NSObjectProtocol?
            deinit { if let token { NotificationCenter.default.removeObserver(token) } }
        }
    }
}
