import AVKit
import SwiftUI
import UIKit
import WebKit

/// 글 속 주소 · 전화번호를 누를 수 있게(우리 주소면 앱 화면으로, 밖이면 인앱 사파리)
struct FTLinkText: View {
    let text: String
    var size: CGFloat = 16
    var weight: FTWeight = .regular
    var color: Color = .ftInk2
    var link: Color = .ftBlue
    var lh: CGFloat = 1.6
    init(_ text: String, _ size: CGFloat = 16, _ weight: FTWeight = .regular, _ color: Color = .ftInk2, link: Color = .ftBlue, lh: CGFloat = 1.6) {
        self.text = text; self.size = size; self.weight = weight; self.color = color; self.link = link; self.lh = lh
    }
    var body: some View {
        Text(Self.attributed(text, link))
            .ft(size, weight, color, lh: lh)
            .environment(\.openURL, OpenURLAction { FTLinkText.open($0) })
    }

    static func open(_ url: URL) -> OpenURLAction.Result {
        if url.scheme == "tel" || url.scheme == "mailto" { UIApplication.shared.open(url) } else { FTNav.shared.open(link: url.absoluteString) }
        return .handled
    }
    private static let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue | NSTextCheckingResult.CheckingType.phoneNumber.rawValue)
    static func attributed(_ text: String, _ link: Color) -> AttributedString {
        var out = AttributedString(text)
        let ns = text as NSString
        for m in detector?.matches(in: text, range: NSRange(location: 0, length: ns.length)) ?? [] {
            guard let r = Range(m.range, in: text), let from = AttributedString.Index(r.lowerBound, within: out), let to = AttributedString.Index(r.upperBound, within: out) else { continue }
            let url = m.url ?? m.phoneNumber.flatMap { URL(string: "tel:" + $0.filter { $0.isNumber || $0 == "+" }) }
            guard let url else { continue }
            out[from..<to].link = url
            out[from..<to].foregroundColor = link
            out[from..<to].underlineStyle = .single
        }
        return out
    }
}

/// 서버가 준 HTML 본문(공지 · 약관 · 상세 소개) — 내용 높이만큼 저절로 커진다
struct FTHTML: View {
    let html: String
    var css = ""
    @State private var height: CGFloat = 1
    init(_ html: String, css: String = "") { self.html = html; self.css = css }
    var body: some View { Web(html: html, css: css, height: $height).frame(height: height) }

    private struct Web: UIViewRepresentable {
        let html: String
        let css: String
        @Binding var height: CGFloat

        func makeCoordinator() -> Coordinator { Coordinator(self) }
        func makeUIView(context: Context) -> WKWebView {
            let c = WKWebViewConfiguration()
            c.allowsInlineMediaPlayback = true
            c.userContentController.add(Relay(context.coordinator), name: "size")
            let w = WKWebView(frame: .zero, configuration: c)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.scrollView.isScrollEnabled = false
            w.scrollView.scrollsToTop = false
            w.scrollView.contentInsetAdjustmentBehavior = .never
            w.navigationDelegate = context.coordinator
            return w
        }
        func updateUIView(_ w: WKWebView, context: Context) {
            context.coordinator.parent = self
            guard context.coordinator.loaded != html else { return }
            context.coordinator.loaded = html
            w.loadHTMLString("""
            <!doctype html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
            <style>
            @font-face{font-family:Pretendard;src:local("Pretendard-Regular");font-weight:400}@font-face{font-family:Pretendard;src:local("Pretendard-SemiBold");font-weight:600}@font-face{font-family:Pretendard;src:local("Pretendard-Bold");font-weight:700}
            *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}html,body{margin:0;padding:0;background:transparent;-webkit-text-size-adjust:100%}
            body{font:400 16px/1.7 Pretendard,-apple-system,sans-serif;color:#333D4B;letter-spacing:-.2px;word-break:keep-all;overflow-wrap:anywhere;-webkit-user-select:none}
            img,video,iframe{max-width:100%;height:auto;border-radius:12px;display:block;margin:12px 0}iframe{width:100%;aspect-ratio:16/9;border:0}
            h1,h2,h3{color:#191F28;line-height:1.4;letter-spacing:-.4px;margin:26px 0 10px}h1{font-size:22px}h2{font-size:19px}h3{font-size:17px}h1,h2,h3,b,strong{font-weight:700}
            p{margin:0 0 12px}ul,ol{padding-left:20px;margin:0 0 12px}li{margin:4px 0}a{color:#3182F6}blockquote{margin:12px 0;padding:2px 14px;border-left:3px solid #E5E8EB;color:#6B7684}
            table{border-collapse:collapse;width:100%;font-size:14px}td,th{border:1px solid #E5E8EB;padding:8px}hr{border:0;border-top:1px solid #E5E8EB;margin:20px 0}
            \(css)
            </style></head><body><div id="ft">\(html)</div>
            <script>var e=document.getElementById('ft');function s(){webkit.messageHandlers.size.postMessage(Math.ceil(e.getBoundingClientRect().height))}new ResizeObserver(s).observe(e);addEventListener('load',s);s();</script>
            </body></html>
            """, baseURL: URL(string: FTAPI.webBase))
        }
        static func dismantleUIView(_ w: WKWebView, coordinator: Coordinator) { w.configuration.userContentController.removeScriptMessageHandler(forName: "size") }

        private final class Relay: NSObject, WKScriptMessageHandler {
            weak var to: Coordinator?
            init(_ to: Coordinator) { self.to = to }
            func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if let n = m.body as? NSNumber { to?.resize(CGFloat(n.doubleValue)) } }
        }
        @MainActor
        final class Coordinator: NSObject, WKNavigationDelegate {
            var parent: Web
            var loaded: String?
            init(_ parent: Web) { self.parent = parent }
            func resize(_ h: CGFloat) { if h > 0, abs(h - parent.height) > 0.5 { parent.height = h } }
            func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
                guard action.navigationType == .linkActivated, let url = action.request.url else { decisionHandler(.allow); return }
                decisionHandler(.cancel)
                _ = FTLinkText.open(url)
            }
        }
    }
}

/// 영상 — 유튜브 주소면 유튜브 화면, 파일이면 앱 재생기. 누르기 전엔 표지 + 재생 단추
struct FTVideo: View {
    let src: String
    var poster: String?
    var radius: CGFloat = 12
    var ratio: CGFloat = 16 / 9
    @State private var playing = false

    /// youtu.be/ID · watch?v=ID · shorts/ID · embed/ID
    static func youtube(_ src: String) -> String? {
        guard src.contains("youtu") else { return nil }
        let pattern = #"(?:youtu\.be/|v=|shorts/|embed/|live/)([A-Za-z0-9_-]{11})"#
        guard let r = src.range(of: pattern, options: .regularExpression) else { return nil }
        return String(src[r].suffix(11))
    }

    var body: some View {
        let id = Self.youtube(src)
        Color.black.aspectRatio(ratio, contentMode: .fit)
            .overlay {
                if playing {
                    if let id { YouTube(id: id) } else { Player(src: src) }
                } else {
                    FTImage(poster ?? id.map { "https://i.ytimg.com/vi/\($0)/hqdefault.jpg" }, side: 800)
                    Button { FTHaptic.tap(); playing = true } label: {
                        Image(systemName: "play.fill").font(.system(size: 22, weight: .bold)).foregroundStyle(.white).frame(width: 60, height: 60)
                            .background(Color.black.opacity(0.45), in: Circle())
                    }
                    .buttonStyle(FTPress(scale: 0.92))
                    .accessibilityLabel("영상 재생")
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    private struct Player: UIViewControllerRepresentable {
        let src: String
        func makeUIViewController(context: Context) -> AVPlayerViewController {
            let c = AVPlayerViewController()
            c.allowsPictureInPicturePlayback = false
            try? AVAudioSession.sharedInstance().setCategory(.playback)
            if let url = FTAPI.asset(src) { c.player = AVPlayer(url: url); c.player?.play() }
            return c
        }
        func updateUIViewController(_ c: AVPlayerViewController, context: Context) {}
        static func dismantleUIViewController(_ c: AVPlayerViewController, coordinator: ()) { c.player?.pause(); c.player = nil }
    }
    private struct YouTube: UIViewRepresentable {
        let id: String
        func makeUIView(context: Context) -> WKWebView {
            let c = WKWebViewConfiguration()
            c.allowsInlineMediaPlayback = true
            c.mediaTypesRequiringUserActionForPlayback = []
            let w = WKWebView(frame: .zero, configuration: c)
            w.isOpaque = false
            w.backgroundColor = .black
            w.scrollView.isScrollEnabled = false
            // 유튜브는 어느 사이트 안에 있는지(origin)를 봐야 재생해 준다
            w.loadHTMLString("""
            <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1"><style>html,body,iframe{margin:0;width:100%;height:100%;border:0;background:#000}</style>
            <iframe src="https://www.youtube.com/embed/\(id)?autoplay=1&playsinline=1&rel=0&modestbranding=1&origin=\(FTAPI.webBase)" allow="autoplay;encrypted-media;fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
            """, baseURL: URL(string: FTAPI.webBase))
            return w
        }
        func updateUIView(_ w: WKWebView, context: Context) {}
    }
}
