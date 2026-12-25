import SwiftUI
import WebKit

/// 상세 본문 편집기의 속 — 글 칸만 WKWebView(contenteditable)이고 단추는 모두 네이티브다.
/// 사진은 서버에 올린 주소로만 넣는다(본문에 통째로 박으면 저장 요청이 너무 커진다)
@MainActor @Observable
final class MbEditorModel: NSObject {
    private(set) var focused = false
    /// 커서 자리에 켜져 있는 서식
    private(set) var on: Set<String> = []
    /// 커서 자리의 글자색 · 링크
    private(set) var color = ""
    private(set) var link = ""
    private(set) var canUndo = false
    private(set) var canRedo = false
    /// 처음 받은 글과 다른가 — 안 고쳤으면 받은 글을 한 글자도 바꾸지 않는다
    private(set) var changed = false
    /// 고치는 중인 글(미리보기용)
    private(set) var live = ""
    private(set) var uploading = false

    @ObservationIgnored private let hint: String
    @ObservationIgnored private var html = ""
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var later: Task<Void, Never>?
    @ObservationIgnored private var web: MbEditorWeb?

    init(hint: String) { self.hint = hint }

    // MARK: 글 넣고 꺼내기

    /// 서버에서 새 글이 왔을 때 — 고치는 중이면 건드리지 않는다
    func set(_ next: String) { if !changed { put(next) } }
    /// 고친 것을 버리고 이 글로
    func reset(_ next: String) { later?.cancel(); changed = false; put(next) }
    private func put(_ next: String) {
        guard next != html || !live.isEmpty else { return }
        html = next; live = ""
        if ready { call("put(v)", next) }
    }
    /// 지금 글
    func current() async -> String {
        guard changed, ready, let web, let next = try? await web.evaluateJavaScript("take()") as? String else { return changed ? live : html }
        live = next
        return next
    }
    /// 저장을 보낼 때 지금 글을 새 기준으로 삼는다. 못 보냈으면 false 로 되돌린다 — 보내는 사이 더 쓴 것은 다시 '고친 것'이 된다
    func settle(_ sent: Bool) {
        changed = !sent
        if ready { call(sent ? "mark()" : "base=was", "") }
    }

    // MARK: 서식

    func run(_ command: String, _ value: String = "") { FTHaptic.tap(); call("run('\(command)',v)", value) }
    func insert(_ images: [UIImage]) async {
        guard !images.isEmpty, !uploading else { return }
        uploading = true
        defer { uploading = false }
        for image in images {
            do {
                guard let file = await Task.detached(priority: .userInitiated, operation: { FTPhotos.picked(image) }).value else { throw URLError(.cannotDecodeContentData) }
                let r = try await FTAPI.upload("/admin/editor-images", file: file.data, name: file.name, mime: file.mime)
                guard let src = r.url.text else { throw URLError(.badServerResponse) }
                call("run('image',v)", src)
            } catch { MbText.toast(error, "사진을 올리지 못했어요"); return }
        }
    }
    func done() { web?.endEditing(true) }
    private func call(_ js: String, _ value: String) { web?.callAsyncJavaScript(js, arguments: ["v": value], in: nil, in: .page) { _ in } }

    // MARK: 화면

    func mount() -> WKWebView {
        if let web { return web }
        let config = WKWebViewConfiguration()
        config.userContentController.add(Relay(self), name: "ft")
        let view = MbEditorWeb(frame: .zero, configuration: config)
        view.isOpaque = false
        view.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.scrollView.keyboardDismissMode = .interactive
        view.navigationDelegate = self
        web = view
        view.loadHTMLString(page, baseURL: URL(string: FTAPI.webBase))
        return view
    }

    private var page: String {
        let key = UUID().uuidString
        return """
        <!doctype html><html lang="ko"><head><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="script-src 'nonce-\(key)'; object-src 'none'; base-uri 'none'; form-action 'none'; frame-src 'none'">
        <meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1">
        <style>
        @font-face{font-family:Pretendard;src:local("Pretendard-Regular");font-weight:400}@font-face{font-family:Pretendard;src:local("Pretendard-SemiBold");font-weight:600}@font-face{font-family:Pretendard;src:local("Pretendard-Bold");font-weight:700}
        *{box-sizing:border-box;-webkit-tap-highlight-color:transparent}html,body{margin:0;padding:0;background:transparent;-webkit-text-size-adjust:100%}
        #e{min-height:100vh;padding:14px 22px 60px;outline:none;font:400 15px/1.8 Pretendard,-apple-system,sans-serif;color:#333D4B;letter-spacing:-.2px;overflow-wrap:anywhere;caret-color:#3182F6}
        #e.blank::before{content:'\(hint)';color:#B0B8C1;position:absolute;left:22px;right:22px;pointer-events:none}
        p{margin:0 0 16px}h1{font-size:22px;margin:28px 0 14px}h2{font-size:19px;margin:28px 0 12px}h3{font-size:17px;margin:24px 0 10px}h1,h2,h3{color:#191F28;line-height:1.4;font-weight:700}b,strong{font-weight:700}
        #e>:first-child{margin-top:0}a{color:#3182F6;text-decoration:underline}img{max-width:100%;height:auto;border-radius:12px;margin:16px auto;display:block}ul,ol{margin:0 0 16px;padding-left:20px}
        blockquote{margin:16px 0;padding:4px 0 4px 16px;border-left:4px solid rgba(49,128,247,.3);color:#6B7684}hr{border:0;border-top:1px solid #E5E8EB;margin:24px 0}code{background:#F2F4F6;border-radius:6px;padding:2px 5px;font-size:.9em}
        </style></head><body><div id="e" class="blank" contenteditable="true" spellcheck="false" role="textbox" aria-multiline="true" aria-label="본문"></div>
        <script nonce="\(key)">\(Self.script)</script></body></html>
        """
    }

    private static let script = #"""
    var e=document.getElementById('e'),last=null,base='',was='',names=['bold','italic','underline','strikeThrough','justifyLeft','justifyCenter','justifyRight','insertUnorderedList','insertOrderedList'];
    document.execCommand('defaultParagraphSeparator',false,'p');
    function post(t,v){v=v||{};v.t=t;webkit.messageHandlers.ft.postMessage(v)}
    function blank(){return !e.textContent.trim()&&!e.querySelector('img,li,hr,table')}
    function put(h){e.innerHTML=h;last=null;mark();e.classList.toggle('blank',blank());window.scrollTo(0,0);tell()}
    function take(){return blank()?'':e.innerHTML}
    function mark(){was=base;base=take()}
    function inside(){var s=getSelection();return s.rangeCount&&e.contains(s.anchorNode)?s.getRangeAt(0):null}
    function up(n,f){if(n&&n.nodeType===3)n=n.parentNode;while(n&&n!==e){if(f(n))return n;n=n.parentNode}return null}
    function tag(r,t){return r&&up(r.startContainer,function(n){return n.tagName===t})}
    function hex(c){var m=/rgba?\((\d+), ?(\d+), ?(\d+)/.exec(c);return m?'#'+[1,2,3].map(function(i){return (+m[i]).toString(16).padStart(2,'0')}).join('').toUpperCase():(c||'').toUpperCase()}
    function ink(r){var n=r&&up(r.startContainer,function(n){return n.style&&n.style.color||n.tagName==='FONT'&&n.color});return n?hex(n.style.color||n.color):''}
    function tell(){var r=inside();if(r)last=r.cloneRange();var on=r?names.filter(function(c){try{return document.queryCommandState(c)}catch(x){return false}}):[];
      ['H1','H2','H3','BLOCKQUOTE','CODE'].forEach(function(t){if(tag(r,t))on.push(t.toLowerCase())});var a=tag(r,'A');
      post('state',{on:on,color:ink(r),link:a?a.getAttribute('href')||'':'',undo:document.queryCommandEnabled('undo'),redo:document.queryCommandEnabled('redo')})}
    function back(){e.focus();var s=getSelection(),r=last;if(r&&e.contains(r.startContainer)&&e.contains(r.endContainer)){s.removeAllRanges();s.addRange(r);return}
      if(!inside()){r=document.createRange();r.selectNodeContents(e);r.collapse(false);s.removeAllRanges();s.addRange(r)}}
    function whole(n){var r=document.createRange(),s=getSelection();r.selectNodeContents(n);s.removeAllRanges();s.addRange(r)}
    function esc(t){var d=document.createElement('div');d.textContent=t;return d.innerHTML}
    function open(n){while(n.firstChild)n.parentNode.insertBefore(n.firstChild,n);n.remove()}
    function run(c,v){var had=document.activeElement===e;back();var r=inside(),x=function(a,b){document.execCommand(a,false,b)};
      if(/^h[1-3]$/.test(c)||c==='blockquote'){var q=tag(r,'BLOCKQUOTE');if(tag(r,c.toUpperCase())){if(c==='blockquote'){open(q);if(!e.firstElementChild)x('formatBlock','p')}else x('formatBlock','p')}else x('formatBlock',c)}
      else if(c==='code'){var k=tag(r,'CODE');if(k)open(k);else if(r&&!r.collapsed)x('insertHTML','<code>'+esc(r.toString())+'</code>')}
      else if(c==='color'){if(v){x('styleWithCSS',true);x('foreColor',v);x('styleWithCSS',false)}else[].slice.call(e.querySelectorAll('[style*="color"],font[color]')).forEach(function(n){if(r&&r.intersectsNode(n)){n.style.color='';n.removeAttribute('color');if(!n.getAttribute('style'))n.removeAttribute('style');if(/^(SPAN|FONT)$/.test(n.tagName)&&!n.attributes.length)open(n)}})}
      else if(c==='link'){var a=tag(r,'A');if(a)whole(a);if(!v)x('unlink');else if(getSelection().isCollapsed)x('insertHTML','<a href="'+esc(v).replace(/"/g,'&quot;')+'">'+esc(v)+'</a>');else x('createLink',v);
        [].slice.call(e.querySelectorAll('a')).forEach(function(n){if(n.getAttribute('href')===v){n.target='_blank';n.rel='noopener noreferrer'}});getSelection().collapseToEnd()}
      else if(c==='image')x('insertHTML','<img src="'+esc(v).replace(/"/g,'&quot;')+'" class="rounded-lg my-3">');
      else x(c,v);
      if(!had&&c!=='image')e.blur();wrote()}
    function wrote(){e.classList.toggle('blank',blank());tell();post('input',{changed:take()!==base})}
    var keep={P:1,H1:1,H2:1,H3:1,B:1,STRONG:1,I:1,EM:1,U:1,S:1,STRIKE:1,CODE:1,UL:1,OL:1,LI:1,BLOCKQUOTE:1,HR:1,A:1,IMG:1,BR:1,SPAN:1},drop='script,style,iframe,object,embed,link,meta,base,form,input,button,textarea,select,svg,math,template,noscript,video,audio,title';
    function tidy(h){var d=new DOMParser().parseFromString(h,'text/html');[].slice.call(d.querySelectorAll(drop)).forEach(function(n){n.remove()});
      [].slice.call(d.body.querySelectorAll('*')).forEach(function(n){var href=n.getAttribute('href'),src=n.getAttribute('src'),al=n.style.textAlign,co=n.style.color;[].slice.call(n.attributes).forEach(function(a){n.removeAttribute(a.name)});
        if(n.tagName==='IMG'){if(/^https?:/i.test(src||''))n.setAttribute('src',src);else{n.remove();return}}
        if(n.tagName==='A'&&/^(https?:|mailto:|tel:)/i.test(href||'')){n.setAttribute('href',href);n.target='_blank';n.rel='noopener noreferrer'}
        if(al)n.style.textAlign=al;if(co&&n.tagName==='SPAN')n.style.color=co;
        if(!keep[n.tagName]){if(n.tagName==='DIV'){var p=d.createElement('p');while(n.firstChild)p.appendChild(n.firstChild);n.replaceWith(p)}else open(n)}});return d.body.innerHTML}
    e.addEventListener('focus',function(){if(blank()&&!e.firstElementChild){e.innerHTML='<p><br></p>';var r=document.createRange(),s=getSelection();r.setStart(e.firstChild,0);r.collapse(true);s.removeAllRanges();s.addRange(r)}post('focus',{on:true})});
    e.addEventListener('blur',function(){post('focus',{on:false})});e.addEventListener('input',wrote);document.addEventListener('selectionchange',tell);
    e.addEventListener('click',function(v){if(v.target.closest&&v.target.closest('a'))v.preventDefault()});
    e.addEventListener('paste',function(v){var c=v.clipboardData||{},f=[].slice.call(c.files||[]).filter(function(x){return /^image\//.test(x.type)});
      if(f.length){v.preventDefault();f.forEach(function(x){var r=new FileReader();r.onload=function(){post('image',{src:r.result})};r.readAsDataURL(x)});return}
      var h=c.getData&&c.getData('text/html');if(h){v.preventDefault();document.execCommand('insertHTML',false,tidy(h));wrote()}});
    """#

    fileprivate func receive(_ body: [String: Any]) {
        switch body["t"] as? String {
        case "focus": focused = body["on"] as? Bool ?? false
        case "state":
            let next = Set(body["on"] as? [String] ?? [])
            if next != on { on = next }
            if let c = body["color"] as? String, c != color { color = c }
            if let l = body["link"] as? String, l != link { link = l }
            canUndo = body["undo"] as? Bool ?? false; canRedo = body["redo"] as? Bool ?? false
        case "input":
            let differs = body["changed"] as? Bool ?? true
            if differs != changed { changed = differs }
            // 잠깐 쉬면 글을 읽어 둔다 — 미리보기가 따라오고, 메모리가 모자라 글 칸이 꺼져도 여기까지는 되살린다
            later?.cancel()
            later = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(300))
                if !Task.isCancelled { _ = await self?.current() }
            }
        case "image":
            // 붙여 넣은 사진도 서버에 올린 뒤 주소로
            guard let src = body["src"] as? String, let comma = src.firstIndex(of: ","), let data = Data(base64Encoded: String(src[src.index(after: comma)...])), let image = UIImage(data: data) else { return }
            Task { await insert([image]) }
        default: break
        }
    }

    private final class Relay: NSObject, WKScriptMessageHandler {
        weak var to: MbEditorModel?
        init(_ to: MbEditorModel) { self.to = to }
        func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) { if let body = m.body as? [String: Any] { to?.receive(body) } }
    }
}

extension MbEditorModel: WKNavigationDelegate {
    func webView(_ w: WKWebView, didFinish navigation: WKNavigation!) {
        ready = true
        call("put(v)", html)
        // 꺼졌다 되살아난 글 칸 — 고치던 글을 넣되 기준은 처음 받은 글 그대로
        if changed, !live.isEmpty { call("e.innerHTML=v;wrote()", live) }
    }
    func webView(_ w: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        decisionHandler(action.navigationType == .other ? .allow : .cancel)
    }
    func webViewWebContentProcessDidTerminate(_ w: WKWebView) {
        ready = false
        w.loadHTMLString(page, baseURL: URL(string: FTAPI.webBase))
    }
}

/// 자판 위 시스템 막대(∧∨완료)를 없앤 글 칸 — 우리 꾸미기 막대가 그 자리에 뜬다
private final class MbEditorWeb: WKWebView {
    override var inputAccessoryView: UIView? { nil }
}

/// 글 칸을 담는 자리 — 펼치고 접어 배치가 바뀌어도 같은 글 칸이 옮겨 온다
struct MbEditorView: UIViewRepresentable {
    let model: MbEditorModel
    func makeUIView(context: Context) -> UIView { let box = UIView(); hold(in: box); return box }
    func updateUIView(_ box: UIView, context: Context) { if model.mount().superview == nil { hold(in: box) } }
    private func hold(in box: UIView) {
        let web = model.mount()
        web.removeFromSuperview()
        web.frame = box.bounds
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(web)
    }
}

/// 떠 있는 꾸미기 막대(유리) — 옆으로 민다
struct MbEditorTools: View {
    let model: MbEditorModel
    @State private var linking = false

    private static let colors = [("#000000", "검정"), ("#6B7280", "회색"), ("#3180F7", "파랑"), ("#22C55E", "초록"), ("#F59E0B", "주황"), ("#EF4444", "빨강"), ("#EC4899", "분홍"), ("#8B5CF6", "보라")]
    private static func swatch(_ hex: String) -> Color { Color(ft: UInt32(hex.dropFirst(), radix: 16) ?? 0) }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                menu("제목", "textformat.size", on: !model.on.isDisjoint(with: ["h1", "h2", "h3"])) {
                    ForEach([("h1", "큰 제목"), ("h2", "중간 제목"), ("h3", "작은 제목")], id: \.0) { key, name in pick(name, on: model.on.contains(key)) { model.run(key) } }
                }
                line
                tool("굵게", "bold", "bold"); tool("기울이기", "italic", "italic"); tool("밑줄", "underline", "underline"); tool("가운뎃줄", "strikethrough", "strikeThrough")
                menu("글자색", "paintpalette", on: !model.color.isEmpty, tint: model.color.isEmpty ? nil : Self.swatch(model.color)) {
                    ForEach(Self.colors, id: \.0) { hex, name in
                        Button { model.run("color", model.color == hex ? "" : hex) } label: {
                            Label { Text(name) } icon: { Image(uiImage: UIImage(systemName: model.color == hex ? "checkmark.circle.fill" : "circle.fill")!.withTintColor(UIColor(Self.swatch(hex)), renderingMode: .alwaysOriginal)) }
                        }
                    }
                }
                line
                menu("맞춤", model.on.contains("justifyCenter") ? "text.aligncenter" : model.on.contains("justifyRight") ? "text.alignright" : "text.alignleft", on: model.on.contains("justifyCenter") || model.on.contains("justifyRight")) {
                    ForEach([("justifyLeft", "왼쪽 맞춤", "text.alignleft"), ("justifyCenter", "가운데 맞춤", "text.aligncenter"), ("justifyRight", "오른쪽 맞춤", "text.alignright")], id: \.0) { key, name, symbol in
                        Button(name, systemImage: symbol) { model.run(key) }
                    }
                }
                tool("점 목록", "list.bullet", "insertUnorderedList"); tool("번호 목록", "list.number", "insertOrderedList"); tool("인용", "text.quote", "blockquote")
                tool("코드 글씨", "chevron.left.forwardslash.chevron.right", "code"); tool("가로줄", "minus", "insertHorizontalRule")
                line
                button("링크", "link", on: !model.link.isEmpty) { linking = true }
                Button { Task { await model.insert(await FTPhotos.choose(limit: 10).map(\.image)) } } label: {
                    ZStack { if model.uploading { ProgressView() } else { Image(systemName: "photo").font(.system(size: 17, weight: .medium)).foregroundStyle(Color.ftInk2) } }.frame(width: 40, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.9)).disabled(model.uploading).accessibilityLabel("사진 넣기")
                line
                button("실행 취소", "arrow.uturn.backward", enabled: model.canUndo) { model.run("undo") }
                button("다시 실행", "arrow.uturn.forward", enabled: model.canRedo) { model.run("redo") }
                if model.focused { button("자판 내리기", "keyboard.chevron.compact.down") { model.done() }.transition(.opacity) }
            }
            .padding(.horizontal, 10)
        }
        .frame(height: 48)
        .clipShape(Capsule())
        .ftGlass(Capsule(), interactive: true)
        .padding(.horizontal, FT.gutter)
        .animation(.easeOut(duration: 0.18), value: model.focused)
        .ftSheet(isPresented: $linking) { MbLinkSheet(first: model.link) { model.run("link", $0) } }
    }

    private var line: some View { Rectangle().fill(Color.ftDash).frame(width: 1, height: 18).padding(.horizontal, 5) }
    private func face(_ symbol: String, on: Bool, tint: Color? = nil) -> some View {
        Image(systemName: symbol).font(.system(size: 17, weight: on ? .bold : .medium)).foregroundStyle(tint ?? (on ? Color.ftBlue : .ftInk2))
            .frame(width: 40, height: 44).contentShape(Rectangle())
    }
    private func tool(_ name: String, _ symbol: String, _ command: String) -> some View { button(name, symbol, on: model.on.contains(command)) { model.run(command) } }
    private func button(_ name: String, _ symbol: String, on: Bool = false, enabled: Bool = true, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { face(symbol, on: on) }.buttonStyle(FTPress(scale: 0.9)).disabled(!enabled).opacity(enabled ? 1 : 0.35)
            .accessibilityLabel(name).accessibilityAddTraits(on ? .isSelected : [])
    }
    private func menu<Items: View>(_ name: String, _ symbol: String, on: Bool, tint: Color? = nil, @ViewBuilder _ items: () -> Items) -> some View {
        Menu(content: items) { face(symbol, on: on, tint: tint) }.accessibilityLabel(name)
    }
    private func pick(_ name: String, on: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { if on { Label(name, systemImage: "checkmark") } else { Text(name) } }
    }
}

/// 링크 넣기 — 비우면 링크를 뺀다
private struct MbLinkSheet: View {
    let first: String
    let done: (String) -> Void
    @State private var url: String
    @Environment(\.ftDismissSheet) private var dismiss
    init(first: String, done: @escaping (String) -> Void) { self.first = first; self.done = done; _url = State(initialValue: first) }
    private var clean: String {
        let u = url.mbTrim
        return u.isEmpty || u == "https://" ? "" : u.range(of: "^(https?:|mailto:|tel:)", options: [.regularExpression, .caseInsensitive]) != nil ? u : "https://" + u
    }
    var body: some View {
        FTSheet("링크") {
            FTField(nil, "https://", text: $url, keyboard: .URL, content: .URL, onSubmit: send)
        } footer: { FTButton(clean.isEmpty ? "링크 빼기" : "링크 넣기", enabled: !(clean.isEmpty && first.isEmpty), action: send) }
    }
    private func send() { let to = clean; dismiss(); if !(to.isEmpty && first.isEmpty) { done(to) } }
}
