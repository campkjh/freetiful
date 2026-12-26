import PDFKit
import SwiftUI

/// 자료실(웹 ResourcesSection) — 파일 두 개는 미리 보고 저장 · 공유, 나머지는 그 자리로 보낸다
struct BizResourcesScene: View {
    /// 서버에 없는 파일은 목록에서 뺀다(깨진 미리보기 대신)
    @State private var missing: Set<String> = []
    @Environment(\.bizBox) private var box
    @Environment(\.bizScroll) private var scroll
    @Environment(\.ftNav) private var nav
    private typealias C = BizCopy.Resources
    private struct Row: Identifiable { let icon: String, title: String, desc: String, to: String; var id: String { to } }

    var body: some View {
        let wide = box.wide, side: CGFloat = wide ? 48 : 20, gray = Color(ft: 0xF3F3F3), row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 48)) : AnyLayout(VStackLayout(spacing: 40))
        VStack(spacing: 0) {
            // 흰 연혁에서 회색으로 스며든다
            LinearGradient(stops: [.init(color: .white, location: 0.2), .init(color: gray, location: 1)], startPoint: .top, endPoint: .bottom).ftUnderRail().frame(height: 120)
            row {
                BizLowerHead(eyebrow: C.eyebrow.now, lines: C.title.map(\.now), lead: C.lead.now, half: wide ? (box.w - 144) / 2 : nil).frame(maxWidth: .infinity)
                BizInView(0.08) { on in
                    VStack(spacing: 10) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in button(r).bizRise(on, delay: Double(i) * 0.07) }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, side).padding(.top, wide ? 150 : 120).padding(.bottom, wide ? 160 : 128)
            .background { gray.ftUnderRail() }
        }
        .task { await check() }
    }

    private var rows: [Row] {
        [Row(icon: "lu-Download", title: "CI", desc: "SVG", to: "/images/CI.svg"), Row(icon: "lu-Download", title: C.bi.now, desc: "PDF", to: "/images/freetiful_bi.pdf"),
         Row(icon: "lu-FileText", title: C.guide.now, desc: C.guideDesc.now, to: "#dock-match"), Row(icon: "lu-Briefcase", title: C.proposal.now, desc: C.proposalDesc.now, to: "/biz/inquiry"),
         Row(icon: "lu-Shield", title: C.privacy.now, desc: "", to: "/terms/privacy")].filter { !missing.contains($0.to) }
    }
    private func button(_ r: Row) -> some View {
        Button {
            FTHaptic.tap()
            if r.to.hasPrefix("#") { scroll.go(String(r.to.dropFirst())) } else if r.to.hasPrefix("/images") { BizFileCard.show(r.to) } else { nav.push(r.to) }
        } label: {
            HStack(spacing: 16) {
                FTIcon(r.icon, 20, .ftInk3).frame(width: 44, height: 44).background(Color.ftFill, in: .rect(cornerRadius: 14, style: .continuous))
                Text(r.title).ft(17, .semibold, .ftInk, lh: 1.412, ls: -0.34).frame(maxWidth: .infinity, alignment: .leading)
                if !r.desc.isEmpty { Text(r.desc).ft(13, .medium, .ftHint, lh: 1.385).fixedSize() }
            }
            .multilineTextAlignment(.leading)
        }
        .buttonStyle(Look())
        .accessibilityElement(children: .combine)
    }
    /// 누르는 동안 화살표가 갈아 끼워진다(웹은 마우스를 대면)
    private struct Look: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            let on = configuration.isPressed
            HStack(spacing: 16) {
                configuration.label
                HStack(spacing: 14) { ForEach(0..<2, id: \.self) { _ in BizGlyph(d: "M2 7h9.5M7.5 2.8 11.7 7l-4.2 4.2", line: 1.6) } }
                    .offset(x: on ? 7 : -21).frame(width: 28, height: 28, alignment: .leading).background(Color(ft: 0x1C1F25)).clipShape(.circle)
            }
            .padding(.vertical, 18).padding(.leading, 20).padding(.trailing, 18)
            .background(.white, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Color(ft: 0x001B37, 0.03), lineWidth: 1) }
            .contentShape(.rect(cornerRadius: 22, style: .continuous))
            .scaleEffect(on ? 0.985 : 1).animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.45), value: on)
        }
    }

    private func check() async {
        try? await Task.sleep(for: .seconds(2.5))
        for path in ["/images/CI.svg", "/images/freetiful_bi.pdf"] {
            guard let url = URL(string: FTAPI.webBase + path) else { continue }
            var ask = URLRequest(url: url)
            ask.httpMethod = "HEAD"
            // 연결이 안 된 것(오프라인)과 파일이 없는 것은 다르다 — 없다고 답한 것만 뺀다
            guard let answer = try? await URLSession.shared.data(for: ask).1 as? HTTPURLResponse else { continue }
            if !(200..<300).contains(answer.statusCode) || answer.mimeType == "text/html" { withAnimation(.ftSnappy) { _ = missing.insert(path) } }
        }
    }
}

// MARK: - 파일 미리보기

/// 파일 이름 · 다운로드 · 닫기 + 미리보기(웹 파일 미리보기 창)
struct BizFileCard: View {
    let path: String, close: () -> Void
    @State private var data: Data?
    @State private var failed = false
    @State private var saving = false
    private typealias C = BizCopy.Resources

    private static var sorry: String { bt("파일을 열지 못했어요", "Couldn't open the file", "ファイルを開けませんでした", "无法打开文件") }
    static func show(_ path: String) { FTDialog.present(large: true) { close in BizFileCard(path: path) { close(nil) } } }
    private var name: String { path.split(separator: "/").last.map(String.init) ?? path }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Text(name).ft(16, .bold, .ftInk, lh: 1.5).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: save) {
                    HStack(spacing: 6) { FTIcon("lu-Download", 14, .white); Text(C.download.now).ft(13, .bold, .white, lh: 1.5) }
                        .opacity(saving ? 0 : 1).overlay { if saving { ProgressView().tint(.white).controlSize(.small) } }
                        .padding(.horizontal, 16).frame(height: 36).ftButtonGlass(Color.ftBlue, in: .rect(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(FTPress()).disabled(saving)
                Button { FTHaptic.tap(); close() } label: { FTIcon("lu-X", 20, .ftHint).frame(width: 36, height: 36).contentShape(.rect) }.buttonStyle(FTPress()).accessibilityLabel(C.close.now)
            }
            .padding(.leading, 24).padding(.trailing, 14).padding(.top, 24).padding(.bottom, 14)
            Color.ftFill.frame(height: 1)
            ZStack {
                Color(ft: 0xF9FAFB)
                if path.hasSuffix(".svg") { Image("web-CI").resizable().scaledToFit().padding(24) }
                else if let data, let doc = PDFDocument(data: data) { Paper(doc: doc).transition(.opacity) }
                else if failed { FTEmpty(Self.sorry, icon: "lu-CloudOff", button: bt("다시 시도", "Try again", "再試行", "重试")) { Task { await load() } } }
                else { ProgressView().tint(.ftHint) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(.white)
        .task { if path.hasSuffix(".pdf") { await load() } }
    }

    private func load() async {
        failed = false
        guard let url = URL(string: FTAPI.webBase + path), let (d, r) = try? await URLSession.shared.data(from: url), (r as? HTTPURLResponse)?.statusCode == 200 else { failed = true; return }
        withAnimation(.easeOut(duration: 0.25)) { data = d }
    }
    /// 원본을 받아 저장 · 공유 시트로
    private func save() {
        FTHaptic.tap()
        saving = true
        Task {
            defer { saving = false }
            if data == nil { await load() }
            guard let data else { FTToast.show(Self.sorry, error: true); return }
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            guard (try? data.write(to: file, options: .atomic)) != nil else { return }
            FTNav.shared.share([file])
        }
    }
    private struct Paper: UIViewRepresentable {
        let doc: PDFDocument
        func makeUIView(context: Context) -> PDFView {
            let v = PDFView()
            v.displayMode = .singlePageContinuous
            v.backgroundColor = UIColor(red: 0.976, green: 0.98, blue: 0.984, alpha: 1)
            v.autoScales = true
            v.document = doc
            return v
        }
        func updateUIView(_ v: PDFView, context: Context) {}
    }
}
