import UIKit
import WebKit

// 프리티풀 이식(261208 사장 "ios 같은 경우는 버튼들 전부 네이티브 글래스로" — 사내 채팅·스케줄): 원라인 OnelineApp-iOS WebView/NativeGlassChrome.swift(빌드 67) 그대로.
//  바꾼 곳만: 탭바 = 프리티풀 LiquidGlassNavigationBar(GlassTabBarHost) · 믿는 도메인 = FreetifulGlassTrust · 웹뷰가 view 바로 밑(화면 보안 그릇 없음).
//  웹 쪽 = apps/web/src/office/lib/native-glass(사내 화면만 보낸다). 붙이는 곳·공용 조각 = FreetifulGlassGlue.swift.
//
// 네이티브 유리 크롬(iOS 26 Liquid Glass) — 웹 화면 위에 머리줄(top) · 탭 줄(top.tabs) · 입력창(composer) · 떠 있는 단추(floating)를 진짜 유리로 그린다 (2026-11-16 사장 지시).
// 계약 = 웹 src/lib/native-glass/contract.ts(useNativeGlass.ts). 웹은 '무엇을 그릴지'만 보내고, 앱은 그림·손가락·키보드만 맡는다(네이티브 탭바와 같은 방식).
//
//  웹 → 앱 : webkit.messageHandlers.onelineGlass.postMessage({v:1, documentID, revision, dark, top?, composer?, floating?, dim?, hidden?, clear?})
//            맨 위 창 + 우리 도메인(프리티풀: https://freetiful.com · www, DEBUG 는 localhost — FreetifulGlassTrust)만. 같은 문서의 옛 revision 은 버리고, 새 documentID(새로고침)는 통째로 갈아 끼운다.
//  앱 → 웹 : window.__onelineGlass?.dispatch(documentID, event)
//            적용하면 layout{top,bottom,keyboard,head} 과 ack{revision,caps} 를 한 스크립트로(layout 먼저) — 웹이 제 머리를 숨긴 첫 프레임부터 여백이 맞다.
//            caps = ['tabs'](빌드 26+): 탭 줄을 앱이 그린다. 옛 앱(24·25)은 caps·head 가 없다 → 웹은 제 탭 줄을 그리고 head = top 으로 본다.
//            caps 'floatPair'(28+) · 'returnKey'(32+: composer.returnKey 'send' = 키보드 '보내기' · Return 이 send{text}, 줄바꿈 안 넣음)
//            · 'textGlow'(38+: composer.textGlow = 입력 글자 위 그라데이션 흐름) · 'phrasePanel'(39+) · 'hashFloat'(43+: composer.board = '#' 입력창 위 떠 있는 유리 알약 · 41·42 의 'hashBoard' 는 없앰)
//            · 'search'(51+: top.search = 제목 자리 유리 검색칸 → searchText{id,text} · searchSubmit{id,text}).
//            clear 엔 ack·layout 둘 다 안 보내고, 다음 clear 아닌 판까지 layout 도 안 보낸다.
//            그 밖에 layout(바뀔 때) · tap{id,text?} · send{text} · text{text}(입력 150ms 묶음) · focus{focused}
//
//  정한 것(계약에 안 적힌 부분 — 웹이 맞출 것)
//   · layout.head   = 웹뷰 위 끝 ~ 머리 알약 아래 끝(상태바 포함, 17 Pro Max = 62+44 = 106). top 이 없으면 0.
//   · layout.top    = 탭 줄이 있으면 탭 알약 아래 끝(head + 10 + 36 = 152), 없으면 head 와 같음.
//   · layout.bottom = 웹뷰 아래 끝 ~ 입력창(없으면 떠 있는 단추) 위 끝(키보드·안전영역 포함). 둘 다 없으면 0.
//                     dim·hidden 판도 실린 top·composer·floating 으로 '보였다면 그릴 자리'를 그대로 계산해 알린다(keyboard 0, 입력창은 쉬는 자리·탭바 위).
//                     → 웹은 제 덮개(검색·이모지 판·사진 보기) 동안 평소 판(top·composer 그대로)에 hidden:true 만 붙여 보낼 것. 덮개가 닫히는 프레임에 여백이 맞다.
//                     맨몸 hidden({dark, hidden:true}, top·composer·floating 없음)만 예전 호환으로 그 문서의 마지막 내용 있는 판 값(없으면 0).
//   · layout.keyboard = 우리 입력창이 키보드에 올라타 있을 때만 그 높이(웹 입력칸이 띄운 키보드는 0 — 그건 웹이 visualViewport 로 안다).
//   · setText·focus 는 token 이 그 documentID 에서 마지막으로 적용한 것과 다를 때만. token 기억은 documentID 에 묶인다(최근 16개 문서):
//     clear·떠남·배경으로 지우지 않는다 → 같은 문서가 돌아와(bfcache pageshow·배경 복귀) 옛 token 을 다시 보내도 다시 적용하지 않는다.
//     글칸은 clear·떠남·새 문서면 비운다. composer:null(서랍이 덮음)·배경은 글 유지.
//   · send 뒤 앱이 글칸을 비운다(웹은 setText 안 보내도 됨). text{''} 도 뒤따라 간다.
//   · dim·hidden 이 켜지면 키보드를 내린다. 쓰는 중 웹 화면을 누르면 0.2초 뒤 키보드를 내린다 — 단 누른 곳이
//     [data-glass-keep-focus] 안(멘션 목록·새 메시지 알약 등)이면 그대로 두고, 0.2초 안에 웹이 새 setText·focus-on token 을 보내면 취소.
//     쓰는 중엔 WebKit 이 웹 누름으로 first responder 를 못 가져간다(OnelineWebView) — 웹 click 은 그대로 가지만 웹 입력칸 포커스는
//     키보드가 내려간 뒤 다시 눌러야 한다(유리 입력창이 있는 화면엔 웹 입력칸이 숨어 있음). 입력창이 쉬면 웹 입력칸은 평소대로.
//   · 머리줄 띠(상태바 + 알약 줄 44)의 빈 곳·제목은 손가락을 삼킨다(그늘 밑 말풍선이 눌리지 않게). dim·hidden 이면 통과.
//     쓰는 중 띠를 누르면 웹 누름과 같이 0.2초 뒤 키보드 내림(띠 안 유리 단추는 제외).
//   · align 이 없으면 'center'. top.fade 기본 true.
//   · 묶음에 단추가 여럿이면 한 알약(계약) — 아이콘만 3개 이상이면 칸 폭 42.5, 아니면 44.
//   · 탭 줄 = 칸마다 유리 캡슐(36, 사이 8), 가로로 밀림. 누르면 햅틱 + 바로 고른 칸 표시 + tap{id} — 뒤따르는 spec.selected 가 최종.
//     탭이 있으면 머리 그늘 꼬리는 8 로 짧게(탭 뒤 본문이 굴절돼 보이게).
//   · 머리 오른쪽·떠 있는 단추는 네이티브 탭바가 보이면 그 위로 올라간다. 입력창이 있으면 떠 있는 단추는 입력창 위.
//  떠남(문서 이동·웹 프로세스 죽음) = 전부 거둠 + revision·글 지움. 배경 = 거둠(글 유지) → 앞으로 오면 웹이 visibilitychange 로 다시 보낸다
//  (0.8초 안에 안 오면 앱이 visibilitychange 를 한 번 쏴서 물어본다). 거둘 땐 먼저 얼려서 산 문서엔 layout 0,0,0 을 보내지 않는다
//  (배경 직전 우리 키보드가 떠 있었으면 '키보드만 내린' layout 하나만 보내고 얼린다).

final class GlassChromeView: UIView {
    let fade = GlassFadeView()
    let leading = GlassGroupView(style: .bar)
    let trailing = GlassGroupView(style: .bar)
    let titleControl = GlassTitleControl()
    /// 머리 검색칸(top.search · 빌드 51) — 있으면 제목 대신 제목 자리 전체
    let searchField = GlassSearchFieldView()
    let tabs = GlassTabStripView()
    let composer = GlassComposerView()
    /// '#' 초이스 요청 알약 줄(composer.board · 빌드 43) — 입력창 위에 떠 있다(입력창 폭·왼쪽 맞춤, 머리 아래 ~ 입력창 위 10)
    let hashPills = GlassHashPillsView()
    let floatCenter = GlassGroupView(style: .floatingText)
    let floatTrailing = GlassGroupView(style: .floatingCircle)
    /// floating.pair — 아래 가운데 나란히 동그라미 둘(각자 유리 한 장, 사이 14)
    let floatPair = [GlassGroupView(style: .floatingCircle), GlassGroupView(style: .floatingCircle)]
    static let pairGap: CGFloat = 14

    weak var tabBar: GlassTabBarHost?
    var keyboardScreenFrame: CGRect?
    var onLayout: ((_ top: CGFloat, _ bottom: CGFloat, _ keyboard: CGFloat, _ head: CGFloat) -> Void)?
    var onGlassTouch: (() -> Void)?
    private(set) var lastLayout: (top: CGFloat, bottom: CGFloat, keyboard: CGFloat, head: CGFloat) = (0, 0, 0, 0)
    /// 이번 적용 전에 화면에 없던 조각 — 첫 자리는 애니메이션 없이 놓는다(왼쪽 위 0,0 에서 날아오지 않게).
    private var fresh = Set<ObjectIdentifier>()

    private var topSpec: GlassTopSpec?
    private var showsTop = false
    private var showsComposer = false
    private var showsFloating = false
    private var dimmed = false
    private var chromeHidden = false
    private var hasSpec = false
    /// 마지막으로 hidden 이 아니던 판의 top·bottom·head — hidden 판(웹 검색·이모지 판·사진 보기가 덮음, top·composer 없이 옴) 동안 이 값을 계속 알린다.
    /// 판이 닫히는 프레임에 웹이 active 인 채 여백 0 으로 그려지지 않게. 문서가 바뀌거나 clear 면 forgetVisibleLayout().
    private var lastVisibleReport: (top: CGFloat, bottom: CGFloat, head: CGFloat)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        accessibilityContainerType = .none
        fade.alpha = 0
        titleControl.alpha = 0
        addSubview(fade)
        [leading, trailing, titleControl, searchField, tabs, floatCenter, floatTrailing, hashPills, composer].forEach(addSubview)
        floatPair.forEach(addSubview)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    // 빈 곳은 웹뷰로 — 유리 조각(GlassHitTarget) 안을 누른 것만 받는다. 단 머리줄 띠(상태바 + 알약 줄)의 빈 곳·누를 수 없는 제목은
    // 삼킨다(self 엔 제스처 없음) — 그늘 밑에 숨은 말풍선(링크·사진 보기·길게 누름)이 눌리지 않게, 옛 웹 머리줄과 같게. dim·hidden 은 super 가 이미 nil(통과).
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let hit = super.hitTest(point, with: event) else { return nil }
        var view: UIView? = hit
        while let current = view, current !== self {
            if current is GlassHitTarget { onGlassTouch?(); return hit }
            view = current.superview
        }
        if showsTop && !chromeHidden && !dimmed && point.y < safeAreaInsets.top + 44 { return self }
        return nil
    }

    func apply(_ message: GlassMessage?, animated: Bool) {
        let m = message
        for piece in ([leading, trailing, searchField, tabs, floatCenter, floatTrailing, composer] as [UIView]) + floatPair where piece.isHidden {
            fresh.insert(ObjectIdentifier(piece))
        }
        if titleControl.alpha == 0 { fresh.insert(ObjectIdentifier(titleControl)) }
        if let m { overrideUserInterfaceStyle = m.isDark ? .dark : .light }
        hasSpec = m != nil
        dimmed = m?.isDim ?? false
        chromeHidden = m?.isHidden ?? false
        let visible = !chromeHidden

        topSpec = m?.top
        showsTop = m?.top != nil
        if let top = m?.top {
            leading.configure(top.leading ?? [], animated: animated)
            trailing.configure(top.trailing ?? [], animated: animated)
            titleControl.configure(title: top.title, subtitle: top.subtitle, chevron: top.titleChevron ?? false, titleID: top.titleId,
                                   image: GlassImageCache.wide(top.titleImage), size: top.titleSize.map { CGFloat($0) })
            fade.tint = top.fadeTintColor
            if let s = top.search { searchField.configure(s) } else { searchField.forget() }
        } else if m == nil {
            searchField.forget()
        }
        let searchOn = showsTop && visible && m?.top?.search != nil
        searchField.setShown(searchOn, animated: animated)
        leading.setShown(showsTop && visible && !(m?.top?.leading ?? []).isEmpty, animated: animated)
        trailing.setShown(showsTop && visible && !(m?.top?.trailing ?? []).isEmpty, animated: animated)
        if let t = m?.top?.tabs { tabs.configure(t, animated: animated) }
        tabs.setShown(showsTop && visible && m?.top?.tabs != nil, animated: animated)
        let titleOn = showsTop && visible && m?.top?.search == nil && (m?.top?.title != nil || m?.top?.subtitle != nil || m?.top?.titleImage != nil)
        let fadeOn = showsTop && visible && (m?.top?.showsFade ?? true)
        titleControl.isUserInteractionEnabled = titleOn && m?.top?.titleId != nil

        showsComposer = m?.composer != nil
        if let c = m?.composer { composer.configure(c, dark: m?.isDark ?? false, animated: animated) }
        composer.setShown(showsComposer && visible, animated: animated)
        // '#' 알약 — 입력창이 보이고 잠기지 않았을 때만(덮개·hidden 이면 흐려지며 빠지고, 돌아오면 다시 차례로)
        let board = showsComposer && visible && m?.composer?.isLocked != true ? m?.composer?.board : nil
        hashPills.configure(board, animated: animated)

        let pair = m?.floating?.pair ?? []
        showsFloating = m?.floating?.center != nil || m?.floating?.trailing != nil || !pair.isEmpty
        floatCenter.configure(m?.floating?.center.map { [$0] } ?? [], animated: animated)
        floatTrailing.configure(m?.floating?.trailing.map { [$0] } ?? [], animated: animated)
        floatCenter.setShown(visible && m?.floating?.center != nil, animated: animated)
        floatTrailing.setShown(visible && m?.floating?.trailing != nil, animated: animated)
        for (i, view) in floatPair.enumerated() {
            view.configure(i < pair.count ? [pair[i]] : [], animated: animated)
            view.setShown(visible && i < pair.count, animated: animated)
        }

        for group in [leading, trailing, floatCenter, floatTrailing] + floatPair { group.surface.setDimmed(dimmed, animated: animated) }
        composer.surface.setDimmed(dimmed, animated: animated)
        searchField.surface.setDimmed(dimmed, animated: animated)
        hashPills.setDimmed(dimmed, animated: animated)
        tabs.setDimmed(dimmed, animated: animated)
        // 어둡게 = 웹 시트 뒤 막이 하는 일과 같게 보이게만 하고 손가락은 웹(시트 뒤 막)으로 흘린다.
        isUserInteractionEnabled = !dimmed && !chromeHidden
        accessibilityElementsHidden = dimmed || chromeHidden || m == nil

        setNeedsLayout()
        let changes = {
            self.titleControl.alpha = titleOn ? (self.dimmed ? 0.45 : 1) : 0
            // 어둡게일 때 다크는 검은 그늘 그대로(웹 막과 어울림), 라이트는 흰 띠가 튀지 않게 옅게.
            self.fade.alpha = fadeOn ? (self.dimmed && m?.isDark != true ? 0.4 : 1) : 0
            self.layoutIfNeeded()
        }
        if animated && !UIAccessibility.isReduceMotionEnabled {
            UIView.animate(withDuration: 0.34, delay: 0, usingSpringWithDamping: 0.86, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState], animations: changes)
        } else {
            changes()
        }
    }

    func relayout(animated: Bool) {
        setNeedsLayout()
        if animated && !UIAccessibility.isReduceMotionEnabled && window != nil {
            UIView.animate(withDuration: 0.3, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0,
                           options: [.allowUserInteraction, .beginFromCurrentState]) { self.layoutIfNeeded() }
        } else {
            layoutIfNeeded()
        }
    }

    private func keyboardOverlap() -> CGFloat {
        guard let frame = keyboardScreenFrame, frame.height > 0, let screen = window?.screen else { return 0 }
        let local = convert(frame, from: screen.coordinateSpace)
        guard local.minY < bounds.maxY, local.maxX > bounds.minX, local.minX < bounds.maxX else { return 0 }
        return max(0, bounds.maxY - local.minY)
    }

    func forgetVisibleLayout() { lastVisibleReport = nil }

    /// 이미 화면에 있는 조각은 (바깥 애니메이션 안이면) 미끄러지고, 처음 나오거나 숨은 조각은 제자리에 바로 놓인다.
    /// '처음 나옴' = apply 시작 때 숨어 있던(isHidden·제목 alpha 0) 조각(fresh). 지금 alpha 를 보지 않는다 — 사라지는 제목은 미끄러지며 흐려져야 한다.
    private func place(_ view: UIView, _ frame: CGRect) {
        let id = ObjectIdentifier(view)
        if view.isHidden || view.frame == .zero || fresh.contains(id) {
            // 사라질 때 붙은 위치·크기 애니메이션(additive)이 남아 있으면 제자리에 놓아도 옛 차이만큼 그려진다(방 A→B 바로 바꿈에서
            // 제목이 왼쪽 밖에서 미끄러져 들어옴). 위치·크기만 지우고 opacity 는 둬서 흐려짐·나타남은 이어지게.
            Self.dropMoveAnimations(view)
            UIView.performWithoutAnimation {
                view.frame = frame
                view.layoutIfNeeded()
            }
        } else {
            view.frame = frame
        }
        if !view.isHidden && view.alpha > 0 { fresh.remove(id) }
    }

    private static func dropMoveAnimations(_ view: UIView) {
        for key in view.layer.animationKeys() ?? [] where key.hasPrefix("position") || key.hasPrefix("bounds") {
            view.layer.removeAnimation(forKey: key)
        }
        view.subviews.forEach { dropMoveAnimations($0) }
    }

    private func tabBarTop() -> CGFloat? {
        guard let bar = tabBar, bar.isShown, !bar.isHidden, !bar.isSideRail, let host = bar.superview else { return nil }
        let y = bar.center.y - bar.bounds.height / 2
        return convert(CGPoint(x: 0, y: y), from: host).y
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let W = bounds.width, H = bounds.height
        guard W > 0, H > 0 else { return }
        let safe = safeAreaInsets
        let margin: CGFloat = W >= 414 ? 20 : 16
        let left = safe.left + margin, right = W - safe.right - margin

        // 머리줄 — 알약 위 끝 = 안전영역 위(상태바 바로 아래), 높이 44.
        var reportTop: CGFloat = 0
        let rowY = safe.top
        let ls = leading.preferredSize, ts = trailing.preferredSize
        if ls.width > 0 { place(leading, CGRect(x: left, y: rowY, width: ls.width, height: 44)) }
        if ts.width > 0 { place(trailing, CGRect(x: right - ts.width, y: rowY, width: ts.width, height: 44)) }
        let minX = ls.width > 0 ? left + ls.width + 12 : left + 4
        let maxX = ts.width > 0 ? right - ts.width - 12 : right - 4
        let preferred = titleControl.preferredWidth
        if topSpec?.isCenter == false {
            place(titleControl, CGRect(x: minX, y: rowY, width: max(0, min(preferred, maxX - minX)), height: 44))
        } else {
            let half = max(0, min(W / 2 - minX, maxX - W / 2))
            let width = min(preferred, half * 2)
            place(titleControl, CGRect(x: W / 2 - width / 2, y: rowY, width: width, height: 44))
        }
        if topSpec?.search != nil || !searchField.isHidden {
            // 검색칸 = 왼쪽 단추 ~ 오른쪽 단추 사이 전체(단추 없으면 여백까지) · 높이 44 알약
            let sMin = ls.width > 0 ? left + ls.width + 10 : left
            let sMax = ts.width > 0 ? right - ts.width - 10 : right
            place(searchField, CGRect(x: sMin, y: rowY, width: max(0, sMax - sMin), height: 44))
        }
        let headerBottom = rowY + 44
        // 탭 줄 — 머리 알약 아래 10pt 틈, 알약 36. 틀은 위아래 bleed 만큼 크고 화면 폭 전체(좌우 여백은 안쪽 inset).
        let hasTabs = showsTop && topSpec?.tabs != nil
        let tabsY = headerBottom + GlassTabStripView.gapAbove
        tabs.insets = (safe.left + margin, safe.right + margin)
        if hasTabs || !tabs.isHidden {
            place(tabs, CGRect(x: 0, y: tabsY - GlassTabStripView.bleed, width: W, height: GlassTabStripView.frameHeight))
        }
        fade.solidUntil = max(0, headerBottom - 10)
        // 탭이 있으면 그늘 꼬리를 짧게(8) — 탭 뒤엔 본문만 있어 유리에 굴절돼 비치게.
        fade.frame = CGRect(x: 0, y: 0, width: W, height: headerBottom + (hasTabs ? 8 : 28))
        var reportHead: CGFloat = 0
        if showsTop {
            reportHead = headerBottom
            reportTop = hasTabs ? tabsY + GlassTabStripView.rowHeight : headerBottom
        }

        // 아래 — 입력창은 키보드(우리 글칸일 때만)에 올라탄다. 탭바가 보이면 그 위.
        let kb = keyboardOverlap()
        let rides = showsComposer && composer.isTyping && kb > 0
        let barTop = tabBarTop()
        var reportBottom: CGFloat = 0
        var floatLimit = barTop.map { $0 - 12 } ?? (H - safe.bottom - 16)
        if showsComposer {
            let side: CGFloat = rides ? 10 : margin
            var bottom = rides ? H - kb - 8 : H - max(8, safe.bottom - 6)
            if !rides, let barTop { bottom = min(bottom, barTop - 8) }
            let width = max(0, W - safe.left - safe.right - side * 2)
            let height = composer.preferredHeight(width: width)
            place(composer, CGRect(x: safe.left + side, y: bottom - height, width: width, height: height))
            reportBottom = H - composer.frame.minY
            floatLimit = min(floatLimit, composer.frame.minY - 12)
            // '#' 알약 칸 = 머리(탭 있으면 탭) 아래 10 ~ 입력창 위 10 · 입력창과 같은 왼쪽·폭(알약은 왼쪽 맞춤). 알릴 bottom 엔 안 넣는다(딤 위에 뜬다)
            let pillsTop = (showsTop ? reportTop : safe.top) + 10
            let bleed = GlassHashPillsView.bleed
            place(hashPills, CGRect(x: composer.frame.minX - bleed.left, y: pillsTop, width: composer.frame.width + bleed.left + bleed.right,
                                    height: max(0, composer.frame.minY - 10 + bleed.bottom - pillsTop)))
        }
        let cs = floatCenter.preferredSize, fs = floatTrailing.preferredSize
        let ps = floatPair.map { $0.preferredSize }.filter { $0.width > 0 }
        let rowHeight = max(cs.height, fs.height, ps.map(\.height).max() ?? 0)
        if rowHeight > 0 {
            let midY = floatLimit - rowHeight / 2
            if fs.width > 0 { place(floatTrailing, CGRect(x: W - safe.right - 16 - fs.width, y: midY - fs.height / 2, width: fs.width, height: fs.height)) }
            if cs.width > 0 { place(floatCenter, CGRect(x: (W - cs.width) / 2, y: midY - cs.height / 2, width: cs.width, height: cs.height)) }
            if !ps.isEmpty {
                // 나란히 동그라미 — 묶음 전체를 가운데에
                let total = ps.reduce(0) { $0 + $1.width } + GlassChromeView.pairGap * CGFloat(ps.count - 1)
                var x = (W - total) / 2
                for view in floatPair {
                    let s = view.preferredSize
                    guard s.width > 0 else { continue }
                    place(view, CGRect(x: x, y: midY - s.height / 2, width: s.width, height: s.height))
                    x += s.width + GlassChromeView.pairGap
                }
            }
            if showsFloating { reportBottom = max(reportBottom, H - (midY - rowHeight / 2)) }
        }

        var keyboardReport = rides ? kb : 0
        if chromeHidden { keyboardReport = 0 }
        if chromeHidden && !showsTop && !showsComposer && !showsFloating {
            // 맨몸 hidden({dark, hidden:true}) 만 — 그 문서의 마지막 판 값(없으면 0). 화면 단위가 아니라 문서 단위 기억이라 사이에
            // 다른 판(서랍 KPage 등)이 떴다 닫히면 틀릴 수 있다 → 웹은 덮개 동안 평소 판(top·composer 그대로)에 hidden:true 만 붙여 보낼 것.
            reportTop = lastVisibleReport?.top ?? 0
            reportBottom = lastVisibleReport?.bottom ?? 0
            reportHead = lastVisibleReport?.head ?? 0
        } else if hasSpec {
            // 내용이 실린 판(hidden 이어도)은 실제로 그려질 자리를 계산해 알린다: head = 머리 알약 아래 끝, top = 탭 있으면 탭 알약 아래 끝(없으면 head),
            // bottom = 쉬는 입력창 위 끝(탭바 위 포함).
            // hidden·dim 이면 NativeGlassChrome 이 먼저 키보드를 내려서 쉬는 자리 값이 나온다.
            lastVisibleReport = (reportTop, reportBottom, reportHead)
        }
        let next = (top: reportTop.rounded(), bottom: reportBottom.rounded(), keyboard: keyboardReport.rounded(), head: reportHead.rounded())
        lastLayout = next
        onLayout?(next.top, next.bottom, next.keyboard, next.head)
    }
}

final class NativeGlassChrome: NSObject, WKScriptMessageHandler, UIGestureRecognizerDelegate {
    static let handlerName = "onelineGlass"
    /// ack 에 싣는 능력 — 'tabs' = 탭 줄(top.tabs)을 앱이 그린다(빌드 26+). 옛 앱(24·25)은 caps 가 없어 웹이 제 탭 줄을 그린다.
    /// 'floatPair' = floating.pair(빌드 28+). 'returnKey' = composer.returnKey 'send' 를 안다(빌드 32+ — Enter 가 줄바꿈 대신 send{text}).
    /// 'returnKey' 가 없는 앱이면 웹은 글 끝 줄바꿈 하나를 보내기로 본다(storeGlass enterSendText).
    /// 'hashFloat' = composer.board('#' 알약을 입력창 위 떠 있는 유리 알약 줄로 · 빌드 43+) — 웹은 이 능력이 있을 때만 board 를 보내고 딤만 그린다.
    /// (빌드 41·42 의 'hashBoard' = 입력창 안에 품기는 43 에서 없앰 — 웹이 더는 41·42 에 board 를 안 보낸다)
    static let caps = ["tabs", "floatPair", "returnKey", "textGlow", "phrasePanel", "hashFloat", "search"]

    weak var webView: WKWebView?
    let chrome = GlassChromeView()
    private var documentID: String?
    private var revision: Double = 0
    private var current: GlassMessage?
    // setText·focus token 기억 — documentID 에 묶는다(clear·떠남·배경으로 지우지 않음). 지나간 문서 것도 조금 남겨 bfcache 로 돌아와도 안 되살린다.
    private var tokenDocumentID: String?
    private var appliedTextToken: Double?
    private var appliedFocusToken: Double?
    private var tokenArchive: [(documentID: String, text: Double?, focus: Double?)] = []
    private var sentLayout: [Double]?
    private var suspended = false
    private var applying = false   // 적용 중 layout 은 묶어 보낸다(layout → ack 한 스크립트)
    private var repostFallback: DispatchWorkItem?
    private let webTap = UITapGestureRecognizer()
    private let bandTap = UITapGestureRecognizer()   // 머리줄 띠(삼키는 곳)를 눌러도 '입력창 밖 누름' = 키보드 내림
    private var blurWork: DispatchWorkItem?
    private var blurGeneration = 0   // 웹 누름 → 키보드 내림 예약의 세대. 취소하면 올려서 날아오는 중인 판정도 무효.

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardWillChange(_:)), name: UIResponder.keyboardWillHideNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardDidChange), name: UIResponder.keyboardDidChangeFrameNotification, object: nil)
        center.addObserver(self, selector: #selector(keyboardDidChange), name: UIResponder.keyboardDidHideNotification, object: nil)
        center.addObserver(self, selector: #selector(didEnterBackground), name: UIApplication.didEnterBackgroundNotification, object: nil)
        center.addObserver(self, selector: #selector(didBecomeActive), name: UIApplication.didBecomeActiveNotification, object: nil)

        chrome.onLayout = { [weak self] top, bottom, keyboard, head in self?.layoutChanged(top, bottom, keyboard, head, force: false) }
        let tap: (GlassButtonSpec) -> Void = { [weak self] spec in self?.send(["type": "tap", "id": spec.id]) }
        chrome.leading.onTap = tap
        chrome.trailing.onTap = tap
        chrome.floatCenter.onTap = tap
        chrome.floatTrailing.onTap = tap
        chrome.floatPair.forEach { $0.onTap = tap }
        chrome.titleControl.onTap = { [weak self] id in self?.send(["type": "tap", "id": id]) }
        chrome.searchField.onText = { [weak self] id, text in self?.send(["type": "searchText", "id": id, "text": text]) }
        chrome.searchField.onSubmit = { [weak self] id, text in self?.send(["type": "searchSubmit", "id": id, "text": text]) }
        chrome.tabs.onTap = { [weak self] id in self?.send(["type": "tap", "id": id]) }
        chrome.onGlassTouch = { [weak self] in self?.cancelPendingBlur() }   // 웹 누른 직후 다시 입력창을 만지면 내림 취소
        let composer = chrome.composer
        composer.onTap = { [weak self] id, withText in
            guard let self else { return }
            var event: [String: Any] = ["type": "tap", "id": id]
            if withText { event["text"] = self.chrome.composer.text }
            self.send(event)
        }
        composer.onSend = { [weak self] text in self?.send(["type": "send", "text": text]) }
        composer.onText = { [weak self] text in self?.send(["type": "text", "text": text]) }
        composer.onPhraseAdd = { [weak self] text in self?.send(["type": "phraseAdd", "text": text]) }
        composer.onPhraseRemove = { [weak self] text in self?.send(["type": "phraseRemove", "text": text]) }
        composer.onFocus = { [weak self] focused in
            if !focused { self?.cancelPendingBlur() }
            self?.webTap.isEnabled = focused
            self?.bandTap.isEnabled = focused
            self?.send(["type": "focus", "focused": focused])
            self?.chrome.relayout(animated: true)
        }
        composer.onNeedsLayout = { [weak self] animated in self?.chrome.relayout(animated: animated) }
        chrome.hashPills.onTap = { [weak self] id in self?.send(["type": "tap", "id": GlassBoardSpec.tapPrefix + id]) }
    }

    deinit { NotificationCenter.default.removeObserver(self) }

    /// 웹뷰 바로 위(네이티브 탭바·로딩 로고 아래)에 깐다. 시스템 모달(사진 고르기·알림창)은 따로 뜨니 늘 이 위.
    func install(in view: UIView, webView: WKWebView, tabBar: GlassTabBarHost) {
        self.webView = webView
        chrome.tabBar = tabBar
        tabBar.onVisibilityChange = { [weak self] in self?.chrome.relayout(animated: true) }
        chrome.translatesAutoresizingMaskIntoConstraints = false
        // 웹뷰는 화면 보안 그릇(ScreenSecureView) 안에 있다 — 그 그릇 바로 위에 깐다
        view.insertSubview(chrome, aboveSubview: webView.ancestorDirectlyUnder(view))
        NSLayoutConstraint.activate([
            chrome.topAnchor.constraint(equalTo: view.topAnchor),
            chrome.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            chrome.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            chrome.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        // 입력창 밖(웹 화면)을 누르면 키보드 내림 — 웹 누름은 그대로 간다. 우리 글칸에 커서가 있을 때만 켠다(평소 웹 손가락엔 손대지 않음).
        webTap.addTarget(self, action: #selector(webTapped))
        webTap.cancelsTouchesInView = false
        webTap.delaysTouchesEnded = false
        webTap.delegate = self
        webTap.isEnabled = false
        webView.addGestureRecognizer(webTap)
        bandTap.addTarget(self, action: #selector(bandTapped))
        bandTap.cancelsTouchesInView = false
        bandTap.delaysTouchesEnded = false
        bandTap.delegate = self
        bandTap.isEnabled = false
        chrome.addGestureRecognizer(bandTap)
    }

    // MARK: 웹 → 앱

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, trusted(webView?.url),
              trusted(URL(string: "\(message.frameInfo.securityOrigin.protocol)://\(message.frameInfo.securityOrigin.host)")),
              let next = GlassMessage.parse(message.body) else { return }
        apply(next)
    }

    private func apply(_ m: GlassMessage) {
        if m.documentID != documentID {
            documentID = m.documentID
            revision = 0
            sentLayout = nil
            chrome.forgetVisibleLayout()
            chrome.composer.reset()
        }
        guard m.revision > revision else { return }
        recallTokens(for: m.documentID)
        revision = m.revision
        suspended = false
        applying = true
        repostFallback?.cancel()
        let animated = current != nil && UIApplication.shared.applicationState == .active
        let composerWasHidden = chrome.composer.isHidden

        if m.isClear {
            // clear 엔 답(ack·layout)을 안 보낸다 — 웹은 clear 때 스스로 inactive·0 으로 돌아가고, 방 A→B 처럼 clear 바로 뒤 새 판이 오면
            // 늦게 닿은 clear 답이 B 를 여백 0 으로 켜 버린다. 다음 clear 아닌 판이 layout+ack 를 함께 보낸다.
            current = nil
            cancelPendingBlur()
            chrome.composer.focus(false)
            chrome.apply(nil, animated: animated)
            chrome.composer.reset()   // 글은 비우되 token 기억은 그대로(같은 token 이 다시 와도 안 되살림)
            chrome.forgetVisibleLayout()
            chrome.layoutIfNeeded()
            applying = false
            sentLayout = [0, 0, 0, 0]
            return
        } else {
            current = m
            let blocked = m.isDim || m.isHidden
            if blocked || m.composer == nil || m.composer?.isLocked == true { chrome.composer.focus(false) }
            chrome.apply(m, animated: animated)
            if let c = m.composer {
                if let setText = c.setText, setText.token != appliedTextToken {
                    appliedTextToken = setText.token
                    cancelPendingBlur()   // 웹이 누름에 답했다(멘션 고름 등) → 키보드 내림 예약 취소
                    if composerWasHidden {
                        // 이번 판에 처음 나오는 입력창 — 글 높이까지 처음부터 제자리(48 에서 늘어나는 스프링 없이)
                        UIView.performWithoutAnimation {
                            chrome.composer.setText(setText.text, append: setText.append ?? false)
                            chrome.layoutIfNeeded()
                        }
                    } else {
                        chrome.composer.setText(setText.text, append: setText.append ?? false)
                    }
                }
                if let focus = c.focus, focus.token != appliedFocusToken {
                    appliedFocusToken = focus.token
                    if focus.on { cancelPendingBlur() }
                    if !blocked { chrome.composer.focus(focus.on) }
                }
            }
        }
        chrome.layoutIfNeeded()
        applying = false
        // layout 먼저, ack 뒤 — 한 스크립트(한 작업)라 웹이 제 머리를 숨기는 순간 여백도 이미 맞다.
        let l = chrome.lastLayout
        let values = [Double(l.top), Double(l.bottom), Double(l.keyboard), Double(l.head)]
        sentLayout = values
        send([layoutEvent(values), ["type": "ack", "revision": m.revision, "caps": Self.caps]])
    }

    /// token 기억을 이 documentID 것으로 — 다른 문서였으면 지금 것을 보관함에 넣고, 이 문서 것을 꺼내거나(돌아온 문서) 새로 시작.
    private func recallTokens(for id: String) {
        guard id != tokenDocumentID else { return }
        if let old = tokenDocumentID {
            tokenArchive.removeAll { $0.documentID == old }
            tokenArchive.append((old, appliedTextToken, appliedFocusToken))
            if tokenArchive.count > 16 { tokenArchive.removeFirst(tokenArchive.count - 16) }
        }
        tokenDocumentID = id
        if let saved = tokenArchive.first(where: { $0.documentID == id }) {
            appliedTextToken = saved.text
            appliedFocusToken = saved.focus
        } else {
            appliedTextToken = nil
            appliedFocusToken = nil
        }
    }

    private func trusted(_ url: URL?) -> Bool { FreetifulGlassTrust.isTrusted(url) }

    // MARK: 앱 → 웹

    private func send(_ event: [String: Any]) { send([event]) }

    /// 여러 이벤트를 한 스크립트로(순서대로). 하나가 웹에서 터져도 다음 것은 간다.
    private func send(_ events: [[String: Any]]) {
        guard let webView, let documentID, trusted(webView.url), let id = jsLiteral(documentID) else { return }
        var lines: [String] = []
        for event in events {
            guard JSONSerialization.isValidJSONObject(event),
                  let data = try? JSONSerialization.data(withJSONObject: event),
                  let json = String(data: data, encoding: .utf8) else { return }
            lines.append("try { window.__onelineGlass?.dispatch(\(id), \(json)); } catch (e) {}")
        }
        guard !lines.isEmpty else { return }
        webView.evaluateJavaScript(lines.joined(separator: "\n"), completionHandler: nil)
    }

    private func layoutChanged(_ top: CGFloat, _ bottom: CGFloat, _ keyboard: CGFloat, _ head: CGFloat, force: Bool) {
        guard documentID != nil, revision > 0, current != nil, !suspended, !applying else { return }   // clear 뒤엔 다음 판까지 조용히
        let values = [Double(top), Double(bottom), Double(keyboard), Double(head)]
        guard force || values != sentLayout else { return }
        sentLayout = values
        send(layoutEvent(values))
    }

    /// [top, bottom, keyboard, head] → layout 이벤트. head = 머리 알약 아래 끝(탭 줄 빼고), top = 탭이 있으면 탭 알약 아래 끝.
    private func layoutEvent(_ v: [Double]) -> [String: Any] {
        ["type": "layout", "top": v[0], "bottom": v[1], "keyboard": v[2], "head": v[3]]
    }

    private func jsLiteral(_ string: String) -> String? {
        guard let data = try? JSONEncoder().encode(string) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    // MARK: 떠남·배경·키보드

    /// 화면 떠남(문서 바뀜)·웹 프로세스 죽음 = resetDocument true. 배경 = false(쓰던 글 유지). token 기억은 어느 쪽이든 documentID 에 남는다.
    func suspend(resetDocument: Bool = true) {
        repostFallback?.cancel()
        cancelPendingBlur()
        // 배경: 우리 키보드가 떠 있었으면 '키보드만 내린' 자리(입력창은 그대로)를 산 문서에 한 번 알리고 나서 얼린다.
        if !resetDocument, !suspended, current != nil, chrome.composer.isTyping {
            chrome.composer.focus(false)
            chrome.layoutIfNeeded()
        }
        // 먼저 얼린다 — 아래 거두기(apply nil)가 만드는 layout 0,0,0 이 산 문서로 가면 웹이 active 인 채 여백 0 이 된다.
        suspended = true
        sentLayout = nil
        chrome.composer.focus(false)
        current = nil
        chrome.apply(nil, animated: false)
        if resetDocument {
            documentID = nil
            revision = 0
            chrome.forgetVisibleLayout()
            chrome.composer.reset()
        }
    }

    @objc private func didEnterBackground() {
        guard current != nil else { return }
        suspend(resetDocument: false)
    }

    @objc private func didBecomeActive() {
        guard suspended, documentID != nil, trusted(webView?.url) else { return }
        repostFallback?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.suspended, self.documentID != nil, self.trusted(self.webView?.url) else { return }
            self.webView?.evaluateJavaScript("if (window.__onelineGlass && document.visibilityState === 'visible') document.dispatchEvent(new Event('visibilitychange'));", completionHandler: nil)
        }
        repostFallback = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    @objc private func keyboardWillChange(_ note: Notification) {
        guard let info = note.userInfo else { return }
        let end = (info[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue
        chrome.keyboardScreenFrame = note.name == UIResponder.keyboardWillHideNotification ? nil : end
        guard chrome.window != nil else { return }
        let duration = (info[UIResponder.keyboardAnimationDurationUserInfoKey] as? NSNumber)?.doubleValue ?? 0.25
        let curve = (info[UIResponder.keyboardAnimationCurveUserInfoKey] as? NSNumber)?.uintValue ?? 7
        chrome.setNeedsLayout()
        UIView.animate(withDuration: duration, delay: 0, options: [UIView.AnimationOptions(rawValue: curve << 16), .beginFromCurrentState, .allowUserInteraction]) {
            self.chrome.layoutIfNeeded()
        }
    }

    @objc private func keyboardDidChange() {
        chrome.layoutIfNeeded()
        let l = chrome.lastLayout
        // 키보드 움직임 끝 — 우리 입력창이 탔거나 막 내렸을 때만 한 번 더(웹 입력칸 키보드는 조용히).
        layoutChanged(l.top, l.bottom, l.keyboard, l.head, force: chrome.composer.isTyping || (sentLayout?[2] ?? 0) > 0)
    }

    @objc private func webTapped() {
        guard let webView else { return }
        handleWebTap(at: webTap.location(in: webView))
    }

    /// 쓰는 중 웹을 눌렀다 — 누른 곳이 [data-glass-keep-focus] 안이면 그대로. 아니면 0.2초 뒤 내린다(그 사이 웹이 새 setText·focus-on 을 보내면 취소).
    /// 웹뷰는 contentInset 없이 화면 맨 위부터라 웹뷰 좌표 = CSS 화면 좌표. 스크립트엔 숫자만 넣는다.
    private func handleWebTap(at point: CGPoint) {
        guard chrome.composer.isTyping, let webView else { return }
        cancelPendingBlur()
        let generation = blurGeneration
        let schedule = { [weak self] in self?.scheduleBlur(generation) }
        let x = Double(point.x), y = Double(point.y)
        guard x.isFinite, y.isFinite, trusted(webView.url) else { schedule(); return }
        webView.evaluateJavaScript("!!document.elementFromPoint(\(x), \(y))?.closest('[data-glass-keep-focus]')") { result, _ in
            if (result as? Bool) == true { return }
            schedule()
        }
    }

    /// 0.2초 뒤 키보드 내림 — 그 사이 취소(세대가 바뀜)되거나 이미 내려갔으면 안 함.
    private func scheduleBlur(_ generation: Int) {
        guard blurGeneration == generation, chrome.composer.isTyping else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.blurGeneration == generation, self.chrome.composer.isTyping else { return }
            self.blurWork = nil
            self.chrome.composer.focus(false)
        }
        blurWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2, execute: work)
    }

    private func cancelPendingBlur() {
        blurGeneration &+= 1
        blurWork?.cancel()
        blurWork = nil
    }

    @objc private func bandTapped() {
        guard chrome.composer.isTyping else { return }
        cancelPendingBlur()
        scheduleBlur(blurGeneration)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { true }

    // 띠 누름은 유리 조각(단추·누를 수 있는 제목) 밖일 때만 — 머리 단추를 눌렀다고 키보드가 내려가면 안 된다.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        guard gestureRecognizer === bandTap else { return true }
        return touch.view === chrome
    }

    /// 쓰는 중 WebKit 이 웹 누름마다 first responder 를 가져가지 못하게(OnelineWebView 가 묻는다).
    var holdsKeyboard: Bool { chrome.composer.isTyping }

    #if DEBUG
    /// 시험대(NativeGlassTestHarness 'drive' 장면)가 손가락 대신 누르고 치게 하는 통로 — DEBUG 빌드 + 시험대 켰을 때만 등록.
    lazy var testDriver = NativeGlassTestDriver(glass: self)

    fileprivate func debugDrive(_ action: String, _ body: [String: Any]) {
        func segment(_ id: String, in root: UIView) -> GlassSegment? {
            if let seg = root as? GlassSegment, seg.spec.id == id { return seg }
            for sub in root.subviews { if let hit = segment(id, in: sub) { return hit } }
            return nil
        }
        switch action {
        case "tap":
            let id = body["id"] as? String ?? ""
            if chrome.tabs.debugTap(id) { break }
            (segment(id, in: chrome) ?? segment(id, in: chrome.composer.accessoryBar))?.sendActions(for: .touchUpInside)
        case "tabScroll":
            chrome.tabs.debugScroll(to: CGFloat((body["x"] as? NSNumber)?.doubleValue ?? 0), animated: body["animated"] as? Bool ?? false)
        case "tabState":
            // 탭 줄 상태 — 고른 칸·물든 칸·밀린 자리·자리(머리줄과 겹침)·칸 사이 틈 손가락
            let t = chrome.tabs
            var gapGlass = false
            if let p = t.debugGapPoint, let v = chrome.hitTest(t.convert(p, to: chrome), with: nil) { gapGlass = v !== chrome && v.isDescendant(of: t) }
            let first = t.cells.first.map { $0.convert(CGPoint(x: $0.bounds.midX, y: $0.bounds.midY), to: chrome) } ?? .zero
            let firstFrame = t.cells.first.map { $0.convert($0.bounds, to: chrome) } ?? .zero
            sendDebug(["type": "debugTabs", "selected": t.selectedID ?? "", "tinted": t.cells.filter { $0.surface.tint != nil }.map { $0.spec.id },
                       "count": t.cells.count, "shown": t.isShown, "hidden": t.isHidden, "offset": Double(t.debugOffset),
                       "visible": t.debugSelectedVisible, "pillTop": Double(firstFrame.minY), "pillBottom": Double(firstFrame.maxY),
                       "pillLeft": Double(firstFrame.minX), "headerBottom": Double(chrome.safeAreaInsets.top + 44),
                       "fadeBottom": Double(chrome.fade.frame.maxY), "gapGlass": gapGlass, "firstX": Double(first.x), "firstY": Double(first.y),
                       "cellIDs": t.cells.map { ObjectIdentifier($0).hashValue }, "texts": t.cells.map { $0.spec.text + ($0.spec.count.map { " " + $0 } ?? "") }])
        case "title": chrome.titleControl.sendActions(for: .touchUpInside)
        case "focus": chrome.composer.focus(body["on"] as? Bool ?? true)
        case "type": chrome.composer.debugKeyboardType(body["text"] as? String ?? "")
        case "send": chrome.composer.debugSend()
        case "shiftReturn": chrome.composer.debugShiftReturn()
        case "replyCancel": chrome.composer.debugReplyCancel()
        case "webTapAt":
            handleWebTap(at: CGPoint(x: (body["x"] as? NSNumber)?.doubleValue ?? 0, y: (body["y"] as? NSNumber)?.doubleValue ?? 0))
        case "background":
            didEnterBackground()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in self?.didBecomeActive() }
        case "navigateAway": suspend(resetDocument: true)   // didCommit 흉내(같은 문서가 bfcache 로 돌아오는 시험)
        case "hit":
            let p = CGPoint(x: (body["x"] as? NSNumber)?.doubleValue ?? 0, y: (body["y"] as? NSNumber)?.doubleValue ?? 0)
            let v = chrome.hitTest(p, with: nil)
            sendDebug(["type": "debugHit", "swallowed": v === chrome, "glass": v != nil && v !== chrome, "passes": v == nil])
        case "anims":
            // 방금 적용에서 처음 나온 조각이 (0,0) 에서 날아오는지 — position·bounds 애니메이션이 붙었나
            func flies(_ v: UIView) -> Bool { v.layer.animation(forKey: "position") != nil || v.layer.animation(forKey: "bounds") != nil }
            func innerFlies(_ root: UIView) -> Bool {
                if root is GlassSegment, flies(root) { return true }
                return root.subviews.contains { innerFlies($0) }
            }
            sendDebug(["type": "debugAnims", "floatCenter": flies(chrome.floatCenter), "floatTrailing": flies(chrome.floatTrailing),
                       "composer": flies(chrome.composer), "leading": flies(chrome.leading), "trailing": flies(chrome.trailing),
                       "title": flies(chrome.titleControl), "composerInner": innerFlies(chrome.composer), "leadingInner": innerFlies(chrome.leading)])
        case "steal":
            // WebKit 단일 탭이 하는 일(WKContentView.becomeFirstResponder → 웹뷰)을 그대로 불러 본다
            let content = webView?.scrollView.subviews.first { NSStringFromClass(type(of: $0)).contains("WKContentView") }
            let typingBefore = chrome.composer.isTyping
            let became = content?.becomeFirstResponder() ?? false
            let typingAfter = chrome.composer.isTyping
            if became && !typingBefore { _ = content?.resignFirstResponder() }
            sendDebug(["type": "debugSteal", "found": content != nil, "became": became, "typingBefore": typingBefore, "typingAfter": typingAfter])
        case "drift":
            // 애니메이션 첫 순간(t0)에 화면에 그려지는 자리 vs 최종 자리 — 부모들의 위치·크기 애니메이션(additive 차이·absolute from)까지 따라 올라가 계산
            let views: [UIView] = (body["target"] as? String) == "title" ? [chrome.titleControl] : chrome.composer.debugRowControls.filter { $0.alpha > 0.01 && !$0.isHidden }
            let drifts = views.map { v -> Double in
                let a = Self.debugOrigin(v, in: chrome, t0: true), b = Self.debugOrigin(v, in: chrome, t0: false)
                return Double(max(abs(a.x - b.x), abs(a.y - b.y)))
            }
            let composerMoving = chrome.composer.layer.animation(forKey: "bounds.size") != nil || chrome.composer.layer.animation(forKey: "position") != nil
            sendDebug(["type": "debugDrift", "count": views.count, "maxDrift": drifts.max() ?? 0, "composerMoving": composerMoving])
        case "bandTap":
            sendDebug(["type": "debugBand", "enabled": bandTap.isEnabled, "hitIsChrome": chrome.hitTest(CGPoint(x: chrome.bounds.midX, y: 20), with: nil) === chrome])
            bandTapped()
        case "state":
            let c = chrome.composer
            print("[glass-test] native composer text=\(c.text.debugDescription) typing=\(c.isTyping) frame=\(c.frame) layout=\(chrome.lastLayout)")
            sendDebug(["type": "debugState", "text": c.text, "typing": c.isTyping, "returnKey": c.debugReturnKey, "shiftReturn": c.debugShiftReturnArmed])
        default: break
        }
    }

    private static func debugT0(_ layer: CALayer, _ keyPath: String, model: NSValue, add: (NSValue, NSValue) -> NSValue) -> NSValue {
        var value = model
        for key in layer.animationKeys() ?? [] {
            guard let anim = layer.animation(forKey: key) as? CABasicAnimation, anim.keyPath == keyPath,
                  let from = anim.fromValue as? NSValue else { continue }
            value = anim.isAdditive ? add(value, from) : from
        }
        return value
    }

    /// view 의 왼쪽 위를 root 좌표로(transform 무시). t0 = 지금 붙은 애니메이션의 첫 순간 값으로.
    private static func debugOrigin(_ view: UIView, in root: UIView, t0: Bool) -> CGPoint {
        var q = CGPoint.zero
        var current: UIView? = view
        var first = true
        while let v = current, v !== root {
            let l = v.layer
            var pos = l.position, size = l.bounds.size, origin = l.bounds.origin
            if t0 {
                pos = debugT0(l, "position", model: NSValue(cgPoint: pos)) { NSValue(cgPoint: CGPoint(x: $0.cgPointValue.x + $1.cgPointValue.x, y: $0.cgPointValue.y + $1.cgPointValue.y)) }.cgPointValue
                size = debugT0(l, "bounds.size", model: NSValue(cgSize: size)) { NSValue(cgSize: CGSize(width: $0.cgSizeValue.width + $1.cgSizeValue.width, height: $0.cgSizeValue.height + $1.cgSizeValue.height)) }.cgSizeValue
                origin = debugT0(l, "bounds.origin", model: NSValue(cgPoint: origin)) { NSValue(cgPoint: CGPoint(x: $0.cgPointValue.x + $1.cgPointValue.x, y: $0.cgPointValue.y + $1.cgPointValue.y)) }.cgPointValue
            }
            if first { q = origin; first = false }
            q = CGPoint(x: pos.x - size.width * l.anchorPoint.x + (q.x - origin.x), y: pos.y - size.height * l.anchorPoint.y + (q.y - origin.y))
            current = v.superview
        }
        return q
    }

    /// 시험대 전용 — documentID 가 지워진 뒤(navigateAway)에도 시험 페이지로 결과를 돌려준다.
    private func sendDebug(_ event: [String: Any]) {
        guard let webView, let data = try? JSONSerialization.data(withJSONObject: event),
              let json = String(data: data, encoding: .utf8) else { return }
        webView.evaluateJavaScript("window.__glassDebug?.(\(json));", completionHandler: nil)
    }
    #endif
}

#if DEBUG
final class NativeGlassTestDriver: NSObject, WKScriptMessageHandler {
    private weak var glass: NativeGlassChrome?
    init(glass: NativeGlassChrome) { self.glass = glass }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        guard NativeGlassTestHarness.isEnabled, message.frameInfo.isMainFrame,
              let body = message.body as? [String: Any], let action = body["action"] as? String else { return }
        if action == "log" { print("[glass-test]", body["line"] as? String ?? ""); return }
        glass?.debugDrive(action, body)
    }
}
#endif
