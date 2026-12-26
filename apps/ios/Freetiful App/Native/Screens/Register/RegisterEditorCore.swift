import Observation
import SwiftUI
import UIKit
import WebKit

/// 상세설명 글 칸의 속 — 웹 편집기와 같은 명령(execCommand)으로 고치므로 저장되는 HTML 도 웹에서 쓴 것과 같은 꼴이다
@MainActor
@Observable
final class RegisterEditorModel: NSObject {
    /// 자리글 · 최소 높이 · 줄 간격 · 글 좌우 여백(신청 화면과 프로필 수정이 다르다)
    struct Look { let hint: String, least: CGFloat, line: CGFloat; var side: CGFloat = 18 }
    let look: Look

    private(set) var focused = false
    private(set) var height: CGFloat
    /// 지금 커서 자리에 켜져 있는 서식(B · 정렬 · 목록 · h3)
    private(set) var on: Set<String> = []
    /// 손으로 고쳤는가 — 고치지 않았으면 받은 글을 한 글자도 바꾸지 않고 돌려준다
    private(set) var touched = false
    /// 상자의 서식 막대가 화면 위로 지나갔는가 — 그러면 자판 위에 서식 막대가 선다
    var barGone = false
    /// 글이 바뀔 때마다(0.6초 쉬면) — 쓰던 내용 저장용
    @ObservationIgnored var onChange: ((String) -> Void)?

    @ObservationIgnored private var html: String
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var bar: UIViewController?
    @ObservationIgnored private(set) var web: RegisterEditorWeb?

    init(_ html: String = "", look: Look) {
        self.html = html
        self.look = look
        height = look.least
    }

    // MARK: 글 넣고 꺼내기

    /// 서버에서 새 글이 왔을 때 — 이미 고치는 중이면 건드리지 않는다
    func set(_ next: String) {
        guard !touched, next != html else { return }
        html = next
        if ready { call("put(v)", next) }
    }
    /// 지금 글
    func current() async -> String {
        later?.cancel()
        guard touched, ready, let web else { return html }
        let next = (try? await web.evaluateJavaScript("take()")) as? String
        if let next { html = next }
        return html
    }
    /// 지금 글을 새 기준으로 삼는다(저장을 보낼 때). 저장하지 못했으면 on 을 꺼서 되돌린다 — 보내는 사이 더 쓴 것은 그대로 '고친 것' 으로 남는다
    func settle(_ on: Bool = true) { touched = !on }

    // MARK: 서식

    func run(_ command: String, _ value: String? = nil) { FTHaptic.tap(); call("run('\(command)',v)", value ?? "") }
    func insert(_ image: UIImage) async -> Bool {
        let url: String? = await Task.detached(priority: .userInitiated) {
            let k = min(1, 1200 / max(1, image.size.width * image.scale))   // 폭 1200 · JPEG 0.72(웹과 같다)
            let side = max(image.size.width, image.size.height) * image.scale * k
            return FTPhotos.picked(image, maxSide: side, quality: 0.72)?.dataURL
        }.value
        guard let url, ready else { return false }
        call("run('insertImage',v)", url)
        return true
    }
    func done() { web?.endEditing(true) }

    private func call(_ js: String, _ value: String) {
        web?.callAsyncJavaScript(js, arguments: ["v": value], in: nil, in: .page) { _ in }
    }

    // MARK: 화면

    func mount() -> RegisterEditorWeb {
        if let web { return web }
        let config = WKWebViewConfiguration()
        config.userContentController.add(Relay(self), name: "ft")
        let view = RegisterEditorWeb(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.isScrollEnabled = false
        view.scrollView.scrollsToTop = false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.navigationDelegate = self
        let host = UIHostingController(rootView: RegisterEditorKeys(model: self))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        host.view.frame = CGRect(x: 0, y: 0, width: 320, height: 56)
        host.view.autoresizingMask = .flexibleWidth
        bar = host
        view.accessory = host.view
        web = view
        view.loadHTMLString(page, baseURL: URL(string: FTAPI.webBase))
        return view
    }

    private var page: String {
        let key = UUID().uuidString
        return """
        <!doctype html><html lang="ko"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'nonce-\(key)'; object-src 'none'; base-uri 'none'; form-action 'none'">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>
        @font-face{font-family:Pretendard;src:local("Pretendard-Regular");font-weight:400}@font-face{font-family:Pretendard;src:local("Pretendard-SemiBold");font-weight:600}@font-face{font-family:Pretendard;src:local("Pretendard-Bold");font-weight:700}
        *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}html,body{margin:0;padding:0;background:transparent;-webkit-text-size-adjust:100%}
        #e{min-height:\(Int(look.least))px;padding:16px \(Int(look.side))px;outline:none;font:400 16px/\(look.line) Pretendard,-apple-system,sans-serif;color:#191F28;letter-spacing:-.32px;overflow-wrap:anywhere;caret-color:#3182F6}
        #e.blank::before{content:'\(look.hint)';color:#B0B8C1;position:absolute;pointer-events:none}
        p,h1,h2,h3,ul,ol,blockquote{margin:0}h3{font-size:18px;font-weight:700;margin-top:12px}b,strong{font-weight:700}a{color:#3182F6;text-decoration:underline}
        img,video,iframe{max-width:100%;height:auto;border-radius:12px;margin:8px 0;display:block}ul,ol{padding-left:20px}
        </style></head><body><div id="e" class="blank" contenteditable="true" role="textbox" aria-multiline="true" aria-label="상세설명"></div>
        <script nonce="\(key)">
        var e=document.getElementById('e'),last=null,names=['bold','italic','underline','strikeThrough','justifyLeft','justifyCenter','justifyRight','justifyFull','insertUnorderedList','insertOrderedList'];
        function post(t,v){v=v||{};v.t=t;webkit.messageHandlers.ft.postMessage(v)}
        function blank(){return !e.textContent.trim()&&!e.querySelector('img,li,hr,video,iframe,table')}
        function mark(){e.classList.toggle('blank',blank())}
        function put(h){e.innerHTML=h;last=null;mark()}
        function take(){return blank()?'':e.innerHTML}
        function inside(){var s=getSelection();return s.rangeCount&&e.contains(s.anchorNode)?s.getRangeAt(0):null}
        function caret(){var r=inside();if(!r)return null;r=r.cloneRange();r.collapse(false);var c=r.getClientRects(),q=c[c.length-1];
          if(!q){var n=r.startContainer;if(n.nodeType===3)n=n.parentNode;else if(n.childNodes.length)n=n.childNodes[Math.min(r.startOffset,n.childNodes.length-1)];if(n.nodeType!==1||n===e)return {y:e.getBoundingClientRect().top+16,h:27};q=n.getBoundingClientRect()}
          return {y:q.top,h:Math.min(q.height,60)}}
        function tell(){var r=inside();if(!r)return;last=r.cloneRange();var on=names.filter(function(c){try{return document.queryCommandState(c)}catch(x){return false}});
          if(String(document.queryCommandValue('formatBlock')).toLowerCase()==='h3')on.push('h3');post('state',{on:on,caret:caret()})}
        function back(){e.focus();var s=getSelection(),r=last;if(r&&e.contains(r.startContainer)&&e.contains(r.endContainer)){s.removeAllRanges();s.addRange(r);return}
          if(!inside()){r=document.createRange();r.selectNodeContents(e);r.collapse(false);s.removeAllRanges();s.addRange(r)}}
        function run(c,v){var had=document.activeElement===e;back();document.execCommand(c,false,v);tell();if(!had)e.blur();changed()}
        function changed(){mark();post('input')}
        e.addEventListener('input',function(){changed();tell()});
        e.addEventListener('focus',function(){post('focus',{on:true})});e.addEventListener('blur',function(){post('focus',{on:false})});
        document.addEventListener('selectionchange',tell);
        e.addEventListener('paste',function(v){var f=[].slice.call((v.clipboardData||{}).files||[]).filter(function(x){return /^image\\//.test(x.type)});if(!f.length)return;v.preventDefault();f.forEach(small)});
        function small(f){var i=new Image(),u=URL.createObjectURL(f);i.onload=function(){var k=Math.min(1,1200/i.width),c=document.createElement('canvas');c.width=Math.round(i.width*k);c.height=Math.round(i.height*k);
          c.getContext('2d').drawImage(i,0,0,c.width,c.height);URL.revokeObjectURL(u);run('insertImage',c.toDataURL('image/jpeg',.72))};i.src=u}
        new ResizeObserver(function(){post('size',{h:Math.ceil(e.getBoundingClientRect().height)})}).observe(e);
        </script></body></html>
        """
    }

    fileprivate func receive(_ body: [String: Any]) {
        switch body["t"] as? String {
        case "size":
            if let h = (body["h"] as? NSNumber).map({ CGFloat($0.doubleValue) }), h > 0, abs(h - height) > 0.5 { height = h }
        case "focus":
            focused = body["on"] as? Bool ?? false
        case "input":
            if !touched { touched = true }
            // 0.6초 쉬면 글을 읽어 둔다 — 메모리가 모자라 글 칸이 꺼져도 여기까지는 되살린다
            later?.cancel()
            later = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled, let self else { return }
                let next = await self.current()
                self.onChange?(next)
            }
        case "state":
            let next = Set(body["on"] as? [String] ?? [])
            if next != on { on = next }
            if focused, let caret = body["caret"] as? [String: Any], let y = (caret["y"] as? NSNumber)?.doubleValue, let h = (caret["h"] as? NSNumber)?.doubleValue { reveal(CGFloat(y), CGFloat(h)) }
        default: break
        }
    }

    /// 글 칸은 스스로 굴러가지 않으므로(바깥 화면이 굴러간다) 커서가 자판 · 머리줄에 가리면 바깥을 굴려 보이게 한다
    private func reveal(_ y: CGFloat, _ h: CGFloat) {
        guard let web, let outer = web.outer else { return }
        let caret = web.convert(CGRect(x: 0, y: y, width: 1, height: h), to: outer), inset = outer.adjustedContentInset
        let top = outer.contentOffset.y + inset.top + 60, bottom = outer.contentOffset.y + outer.bounds.height - inset.bottom - 16
        var to = outer.contentOffset.y
        if caret.maxY > bottom { to += caret.maxY - bottom } else if caret.minY < top { to -= top - caret.minY } else { return }
        outer.setContentOffset(CGPoint(x: outer.contentOffset.x, y: max(-inset.top, to)), animated: true)
    }

    private final class Relay: NSObject, WKScriptMessageHandler {
        weak var to: RegisterEditorModel?
        init(_ to: RegisterEditorModel) { self.to = to }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
            if let body = m.body as? [String: Any] { to?.receive(body) }
        }
    }
}

extension RegisterEditorModel: WKNavigationDelegate {
    func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        if !html.isEmpty { call("put(v)", html) }
    }
    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.navigationType == .other ? .allow : .cancel)
    }
    /// 메모리가 모자라 글 칸이 꺼졌다 — 마지막으로 읽어 둔 글로 되살린다
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        ready = false
        w.loadHTMLString(page, baseURL: URL(string: FTAPI.webBase))
    }
}

final class RegisterEditorWeb: WKWebView {
    var accessory: UIView?
    override var inputAccessoryView: UIView? { accessory }
    /// 이 글 칸을 담고 굴러가는 바깥 화면
    var outer: UIScrollView? {
        var view = superview
        while let now = view { if let scroll = now as? UIScrollView { return scroll }; view = now.superview }
        return nil
    }
}
