import UIKit
import SwiftUI
import WebKit
import KakaoSDKAuth
import KakaoSDKUser
import GoogleSignIn
import NaverThirdPartyLogin
import AuthenticationServices
import Lottie
import OneSignalFramework
import SafariServices
import AVFoundation

// ─── Config ───────────────────────────────────────────────────────────────────
private let kAPIBase  = "https://freetiful.com/api/v1"   // 프리티풀 API
private let kWebBase  = "https://freetiful.com"           // 프리티풀 웹앱
private let kWebHosts: Set<String> = ["freetiful.com", "www.freetiful.com"]
// ──────────────────────────────────────────────────────────────────────────────

// 웹 하단 탭과 같은 구성 (apps/web/src/app/(main)/layout.tsx 의 USER_NAV_ITEMS / PRO_NAV_ITEMS)
// 매칭(고객)·새요청(사회자) 은 웹에서 다른 아이콘이라 nav-match / nav-requests 를 따로 쓴다.
private let nativeUserNavItems = [
    LiquidNavItem(id: "home", title: "홈", path: "/main", iconAssetName: "nav-home"),
    LiquidNavItem(id: "community", title: "웨딩숲", path: "/community", iconAssetName: "nav-community"),
    LiquidNavItem(id: "inquiries", title: "매칭", path: "/inquiries", iconAssetName: "nav-match"),
    LiquidNavItem(id: "chat", title: "채팅", path: "/chat", iconAssetName: "nav-chat"),
    LiquidNavItem(id: "my", title: "마이", path: "/my", iconAssetName: "nav-my")
]

private let nativeProNavItems = [
    LiquidNavItem(id: "home", title: "홈", path: "/main", iconAssetName: "nav-home"),
    LiquidNavItem(id: "community", title: "웨딩숲", path: "/community", iconAssetName: "nav-community"),
    LiquidNavItem(id: "requests", title: "새요청", path: "/pro-dashboard/inquiries", iconAssetName: "nav-requests"),
    LiquidNavItem(id: "chat", title: "채팅", path: "/chat", iconAssetName: "nav-chat"),
    LiquidNavItem(id: "my", title: "마이", path: "/my", iconAssetName: "nav-my")
]

// 플래너(제휴 웨딩플래너 계정, 261215) — 웹 PLANNER_NAV_ITEMS 와 같게: 매칭 자리에 '플래너'(/planner, 견적서 작성 · 고객 관리). 아이콘 = 사회자 새요청과 같은 목록
private let nativePlannerNavItems = [
    LiquidNavItem(id: "home", title: "홈", path: "/main", iconAssetName: "nav-home"),
    LiquidNavItem(id: "community", title: "웨딩숲", path: "/community", iconAssetName: "nav-community"),
    LiquidNavItem(id: "planner", title: "플래너", path: "/planner", iconAssetName: "nav-requests"),
    LiquidNavItem(id: "chat", title: "채팅", path: "/chat", iconAssetName: "nav-chat"),
    LiquidNavItem(id: "my", title: "마이", path: "/my", iconAssetName: "nav-my")
]

// 비즈 화면 탭(261009 사장 '비즈페이지 ios 네비게이션바 작업해서 넣어줘') — 웹 components/biz/BizTabBar.tsx 와 같은 4개·같은 순서.
//  · 홈 = 비즈 홈(/biz, 프리티풀 홈 아님 — 같은 날 사장 '홈 클릭하면 비즈 홈으로'). 프리티풀로 나가는 길은 비즈 머리줄 '프리티풀로' 글자 탭.
//  · id 는 웹 탭바 nav 의 data-active-tab 값과 같다(home|news|inquiry|company) — 고름은 경로가 아니라 이 id 로(LiquidGlassNavigationBar.selectedItemId).
//  · 아이콘 nav-biz-* / -active = 웹 BizTabIcons.tsx SVG 를 그대로 26pt 템플릿 PNG 로 렌더(평소 선 · 고름 채움 — 위 nav-* 와 같은 방식).
private let nativeBizNavItems = [
    LiquidNavItem(id: "home", title: "홈", path: "/biz", iconAssetName: "nav-biz-home"),
    LiquidNavItem(id: "news", title: "뉴스·소식", path: "/biz/news", iconAssetName: "nav-biz-news"),
    // 이름 = 웹 BizTabBar 와 같게 '비즈문의'(261009 사장 '문의하기를 비즈문의로 바꿔줘 — 네비게이션바에 있는 거') — iOS 비즈 바 글자 · VoiceOver 이름은 여기서 온다
    LiquidNavItem(id: "inquiry", title: "비즈문의", path: "/biz/inquiry", iconAssetName: "nav-biz-inquiry"),
    LiquidNavItem(id: "company", title: "기업소개", path: "/biz/ceo", iconAssetName: "nav-biz-company")
]

/// 프리티풀 iOS = 화면은 전부 웹, 하단 탭바만 네이티브(260927 사장 "네이티브 걷어내고 딱 네비게이션바만 네이티브로").
///  · 웹에서 고친 게 앱에도 그대로 보인다 — 앱 자체 화면(홈·채팅·새요청·마이·상세·알림·검색·빌라드지디 랜딩 …)은 모두 뺐다.
///  · 네이티브로 남긴 것: 하단 탭바, 로그인(카카오·네이버·구글·애플 SDK + 로그인 시트 — 웹 로그인 창엔 애플 로그인이 없어
///    앱스토어 심사(다른 소셜 로그인이 있으면 애플도 필수) 때문에 시트 유지), 푸시(OneSignal)·푸시로 열기, 첫 로딩 애니메이션,
///    JS 알림창(alert/confirm/prompt), 바깥 링크(전화·문자·지도·결제 앱은 그 앱으로, 다른 사이트는 인앱 사파리로).
///  · 탭바는 웹이 알려 주는 상태로만 그린다 — 웹 하단 탭([data-ios-mobile-bottom-nav])이 그려진 화면에서만 보이고,
///    웹 모달(role=dialog)이 떠 있으면 숨는다. 웹 하단 탭 자체는 CSS 로 숨긴다.
///  · 비즈 화면은 웹 비즈 탭바([data-ios-biz-bottom-nav])가 있으면 같은 자리에 비즈 탭 4개(nativeBizNavItems)로 바꿔 그린다(261009).
class ViewController: UIViewController,
                      WKNavigationDelegate,
                      WKUIDelegate,
                      UIScrollViewDelegate,
                      WKScriptMessageHandler,
                      NaverThirdPartyLoginConnectionDelegate,
                      LiquidGlassNavigationBarDelegate {

    var webView: WKWebView!
    var logoAnimationView: LottieAnimationView!
    private let nativeNavBar = LiquidGlassNavigationBar()
    // 사내 채팅·스케줄 네이티브 리퀴드 글래스(261208 사장 "ios 같은 경우는 버튼들 전부 네이티브 글래스로") — 원라인 앱 다리 그대로.
    //  · onelineGlass = 채팅방·서랍 하위 판·일정 폼 머리줄·입력창·떠 있는 단추 · onelineInlineGlass = 웹 단추 제자리에 유리(사내 목록·스케줄)
    //  · 웹이 보낼 때만 그린다(사내 화면만) · 이식 조각 = FreetifulGlassGlue.swift
    private let nativeGlass = NativeGlassChrome()
    private let nativeInlineGlass = NativeInlineGlass()

    // 웹이 알려 준 현재 상태(nativeNavState)
    private var currentPath = "/"
    private var isActualPro = false
    private var isPlanner = false
    private var hasWebNav = false            // 웹이 하단 탭을 그리는 화면인지 — 웹 layout 의 HIDE_NAV_PATTERNS 결과를 그대로 따른다
    private var hasBlockingOverlay = false   // 웹 모달이 떠 있는지
    private var navBadges: [String: Int] = [:]
    // 비즈 화면(261009) — 웹 비즈 탭바([data-ios-biz-bottom-nav])가 그려진 화면인지, 그 탭바가 고른 탭(data-active-tab)
    private var isBizScreen = false
    private var bizTab = ""
    private var renderedBizMode = false      // 지금 탭바에 그려 둔 묶음이 비즈인지 — 묶음이 바뀌는 순간만 겹쳐 바꾼다
    // 상태바 글자색(261014 가장자리 처리) — 웹이 상태바 띠까지 칠하므로 웹이 정한다.
    //  · 기본 검정(웹은 라이트 전용). 맨 위가 어두운 화면만 웹이 html[data-status-bar="light"] 를 달면 흰 글자(nativeNavState.statusBar)
    private var statusBarStyle: UIStatusBarStyle = .darkContent

    private var didShowFirstPage = false
    private var didFinishFirstLoad = false   // 첫 화면을 한 번이라도 다 받았는지 — 그 전의 실패만 '다시 시도' 화면
    private var loadErrorView: UIView?
    // 파일 받기(웹 채팅 첨부 등) — 받는 중인 파일의 저장 위치, 미리보기 창
    private var downloadDestinations: [ObjectIdentifier: URL] = [:]
    private var filePreview: UIDocumentInteractionController?
    private var pendingPushSubscriptionId: String?

    // Apple Sign In coordinator (retained during auth flow)
    private var appleCoordinator: AppleSignInCoordinator?

    // MARK: - NaverThirdPartyLoginConnectionDelegate
    func oauth20ConnectionDidFinishRequestACTokenWithAuthCode()    { fetchNaverToken() }
    func oauth20ConnectionDidFinishRequestACTokenWithRefreshToken(){ fetchNaverToken() }
    func oauth20ConnectionDidFinishDeleteToken() {}
    func oauth20Connection(_ oauthConnection: NaverThirdPartyLoginConnection?,
                           didFailWithError error: Error?) {
        print("❌ 네이버 로그인 실패/취소:", error?.localizedDescription ?? "unknown")
        // 사용자가 네이버 OAuth 를 취소하면 웹이 로그인 전환 로딩 상태에 멈춤(무한로딩) →
        // 전환 플래그 정리 + 현재 페이지 새로고침으로 복구하고 안내 토스트 표시.
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.webView.evaluateJavaScript("try{sessionStorage.removeItem('freetiful-auth-switching');}catch(e){}") { [weak self] _, _ in
                self?.webView.reload()
            }
            self.showToast("로그인이 취소되었어요")
        }
    }

    // MARK: - Life Cycle
    override var preferredStatusBarStyle: UIStatusBarStyle { statusBarStyle }
    override var preferredStatusBarUpdateAnimation: UIStatusBarAnimation { .fade }

    override func viewDidLoad() {
        super.viewDidLoad()
        // 전역 오디오 세션 — 기본 .soloAmbient 는 무음 스위치 ON 이면 인라인 <video> 소리를 죽임
        // ("영상 소리 안 남" QA). .playback + mixWithOthers 로 무음 스위치를 무시하되
        // 앱 실행만으로 다른 앱 음악을 끊지 않게 setActive 는 호출하지 않는다(재생 시 자동 활성).
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
        } catch {
            print("⚠️ AVAudioSession 카테고리 설정 실패: \(error)")
        }
        clearLegacyNativeCaches()
        setupWebView()
        setupNativeNavigationBar()
        setupNativeGlass()
        setupLoading()
        observeGoHomeNotification()
        observePushIdNotification()
        observePushDeepLinkNotification()
        observeRailKeyboard()
        loadInitialPage()
        OneSignalManager.shared.deliverCurrentPushId()
    }

    /// 예전 네이티브 화면들이 남긴 디스크 캐시(개인 채팅·요청 목록, 홈·상세 데이터, 토큰 사본) — 이제 안 쓰므로 지운다
    private func clearLegacyNativeCaches() {
        let defaults = UserDefaults.standard
        let exact: Set<String> = ["ftInquiryRows", "ftChatRows", "ftAccessToken", "ftCustomerInquiries", "ftInquiryTab", "ftChatTab"]
        let prefixes = ["ftHomeV2_", "ftProDetail_", "ftBizCat_", "ftBizDetail_"]
        for key in defaults.dictionaryRepresentation().keys where exact.contains(key) || prefixes.contains(where: { key.hasPrefix($0) }) {
            defaults.removeObject(forKey: key)
        }
    }

    // MARK: - WebView Setup
    private func setupWebView() {
        // viewport meta 는 붙이지 않는다(261014) — 웹(Next viewport: viewportFit cover · maximumScale 1 · userScalable false)이 낸 하나만 쓴다.
        //  · 예전엔 viewport-fit 없는 meta 를 문서 끝에 하나 더 붙여 WebKit 이 그걸(마지막 meta) 써서 cover 가 덮이고 env(safe-area-inset-*) = 0 이었다.
        //  · 바깥 페이지(결제·인증)는 자기 meta 대로 — cover 가 아니면 WebKit 이 알아서 안전영역 안에 둔다(contentInsetAdjustmentBehavior 를 건드리지 않는 이유).
        //  · 줌 막기는 웹 meta + scrollViewWillBeginZooming 이 한다.
        let selectScript = """
        document.documentElement.style.webkitUserSelect='none';
        document.documentElement.style.webkitTouchCallout='none';
        """
        // 앱 표시 — 웹이 첫 화면을 그리기 전에 단다(문서 시작). 웹 CSS 는 html[data-ios-app] 일 때만 --ft-sat/--ft-sab 를 env() 로 켠다.
        //  · data-ios-edge = 가장자리 처리된 빌드(2.2.2~)에만 있는 표시 — 옛 빌드(안전영역 안쪽 · env 0)와 구분할 때 쓴다.
        //  · data-ios-planner-tab = 플래너 탭이 있는 빌드(261215~) — 없으면 웹이 플래너 계정에 웹 하단 탭을 대신 보인다.
        //  · 하이드레이션 중 html 속성이 지워질 수 있어 ensureWebNavHidden 에서도 다시 단다.
        let appFlagScript = """
        (function(){var r=document.documentElement;if(!r)return;r.setAttribute('data-ios-app','1');r.setAttribute('data-ios-edge','1');r.setAttribute('data-ios-planner-tab','1');})();
        """
        let contentController = WKUserContentController()
        contentController.addUserScript(WKUserScript(source: appFlagScript, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        contentController.addUserScript(WKUserScript(source: selectScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        contentController.addUserScript(WKUserScript(source: Self.navBridgeScript, injectionTime: .atDocumentEnd, forMainFrameOnly: true))
        #if DEBUG
        // 개발용: `simctl launch … -debugJS "…"` — 페이지마다 맨 먼저 실행(첫 화면 팝업 끄기·뱃지 흉내 등). 출시 빌드엔 없음
        if let debugJS = UserDefaults.standard.string(forKey: "debugJS"), !debugJS.isEmpty {
            contentController.addUserScript(WKUserScript(source: debugJS, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        #endif

        // JS → iOS 브릿지 — 로그인·푸시·탭바 상태 + 햅틱(261118 시크릿 미션 모달 진동, 웹 lib/haptics.ts)
        ["kakaoLogin", "naverLogin", "googleLogin", "appleLogin", "socialLogout", "showNativeLogin",
         "oneSignalLogin", "pushLogin", "setOneSignalExternalId", "nativeNavState", "haptic"].forEach {
            contentController.add(self, name: $0)
        }
        // 사내 화면 네이티브 유리(261208) — 계약 = NativeGlassChrome.swift / NativeInlineGlass.swift 머리 · 웹 apps/web/src/office/lib/native-glass
        contentController.add(nativeGlass, name: NativeGlassChrome.handlerName)
        contentController.add(nativeInlineGlass, name: NativeInlineGlass.handlerName)

        let config = WKWebViewConfiguration()
        config.userContentController = contentController
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        // 앱 시작 시 WKWebView 디스크/메모리 캐시 1회 비움 — 옛 JS 번들 고착으로 배포 수정이
        // 앱에 반영 안 되던 문제 방지(웹 수정 즉시 반영)
        WKWebsiteDataStore.default().removeData(
            ofTypes: [WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache],
            modifiedSince: Date(timeIntervalSince1970: 0),
            completionHandler: {}
        )

        let freetifulWebView = FreetifulWebView(frame: .zero, configuration: config)
        // 채팅방 유리 입력창에 쓰는 중엔 웹 누름이 키보드를 빼앗지 못하게(원라인 OnelineWebView 와 같음)
        freetifulWebView.holdsNativeFocus = { [weak self] in self?.nativeGlass.holdsKeyboard ?? false }
        webView = freetifulWebView
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.scrollView.delegate = self
        webView.allowsBackForwardNavigationGestures = true   // 좌→우 스와이프 = 웹 뒤로가기(탭 화면에선 끔 — renderNavigation)
        webView.isHidden = true
        webView.translatesAutoresizingMaskIntoConstraints = false
        #if DEBUG
        if #available(iOS 16.4, *) { webView.isInspectable = true }
        #endif

        // iOS 26: 상태바 밑 스크롤 가장자리 흐림(scroll edge effect)을 끈다 — 상태바 띠는 웹 머리 바탕이 칠한다
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            webView.scrollView.topEdgeEffect.isHidden = true
        }
        #endif

        view.addSubview(webView)
        // 위아래는 화면 가장자리까지(261014 가장자리 처리) — 상태바·홈 인디케이터 띠는 웹이 env()(--ft-sat/--ft-sab)로 칠한다.
        //  · 좌우는 안전영역 안쪽 그대로 — 가로모드에서 노치 쪽 env(left/right) 가 웹 전체에 퍼지지 않게.
        //  · scrollView.contentInsetAdjustmentBehavior 는 두지 않는다 — WebKit 이 우리 페이지(cover)는 .never, 바깥 페이지는 .always 로 알아서 바꾼다.
        //  · 듀오 펼친 가로(PC 화면)일 땐 위를 안전영역(상태바 아래)으로 — PC 머리줄은 env() 를 모른다(layoutDesktopMode)
        let topEdge = webView.topAnchor.constraint(equalTo: view.topAnchor)
        webTopEdgeConstraint = topEdge
        webTopSafeConstraint = webView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor)
        NSLayoutConstraint.activate([
            topEdge,
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
        ])
    }

    private func setupNativeNavigationBar() {
        nativeNavBar.delegate = self
        nativeNavBar.alpha = 0
        nativeNavBar.transform = CGAffineTransform(translationX: 0, y: 22).scaledBy(x: 0.94, y: 0.94)
        view.addSubview(nativeNavBar)

        let compactWidth = nativeNavBar.widthAnchor.constraint(equalTo: view.widthAnchor, constant: -12)
        compactWidth.priority = .defaultHigh

        // 아래 막대 자리 — 아이폰 듀오 옆 기둥이면 이 묶음을 끄고 기둥 자리로(layoutNavRail)
        bottomBarConstraints = [
            nativeNavBar.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            nativeNavBar.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 6),
            nativeNavBar.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -6),
            compactWidth,
            nativeNavBar.widthAnchor.constraint(lessThanOrEqualToConstant: 600),
            nativeNavBar.heightAnchor.constraint(equalToConstant: 80),
            // 하단 safe area 무시하고 화면 맨 아래에 붙임
            nativeNavBar.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ]
        NSLayoutConstraint.activate(bottomBarConstraints)
        renderNavigation(animated: false)
    }

    /// 사내 화면 네이티브 유리 — 웹뷰 바로 위(제자리 유리 → 머리·입력창 유리 순), 탭바·로딩 로고 아래.
    /// 떠 있는 단추·입력창은 탭바가 보이면 그 위로 비켜 선다(GlassTabBarHost).
    private func setupNativeGlass() {
        nativeGlass.install(in: view, webView: webView, tabBar: nativeNavBar)
        nativeInlineGlass.install(in: view, webView: webView)
    }

    /// 웹 → 탭바 상태 브리지.
    ///  · 웹 하단 탭은 CSS 로 숨기고(요소는 남아 있어 '이 화면에 탭이 있나'의 표시로 쓴다), 상태가 바뀔 때만 한 번씩 알린다.
    ///  · 화면 이동(pushState/replaceState/popstate)과 DOM 변화(모달 열고 닫기·탭 생기고 사라짐)를 짧게 모아 확인 —
    ///    확인은 querySelector 몇 번뿐이라 가볍다(예전처럼 nav/div 전부 훑으며 레이아웃을 재지 않는다).
    private static let navBridgeScript = """
    (function() {
      if (window.__freetifulNativeNavInstalled) {
        if (window.__freetifulNativeNavPostState) window.__freetifulNativeNavPostState(true);
        return;
      }
      window.__freetifulNativeNavInstalled = true;

      // 웹 하단 탭 숨김 — 페이지가 그리는 중(하이드레이션·레이아웃 전환)에 html 클래스·<style> 이 지워지는 화면이 있어
      // (웨딩숲에서 웹 탭이 네이티브 탭바 위로 삐져나옴) 확인할 때마다 다시 붙이고, 탭 요소에도 직접 display:none 을 건다.
      // 비즈 탭바([data-ios-biz-bottom-nav], 261009 사장 'iOS 비즈 네비게이션바')도 같은 식으로 숨긴다(네이티브 비즈 탭이 대신 뜬다).
      //  · 비즈 탭바가 있는 동안 html 에 data-native-biz-tabs="1" — 웹 CSS 도 이 표시로 같이 숨긴다(html[data-native-biz-tabs="1"] [data-ios-biz-bottom-nav]).
      //    비즈 탭바가 없어지면(비즈를 나가면) 표시를 뗀다.
      //  · 우리 <style> 은 그 표시와 상관없이 비즈 탭바를 숨긴다 — 웹 바는 하이드레이션 뒤 포털로 생기고 확인은 80ms 모아서 하니,
      //    표시가 붙기 전 그 틈에 웹 바가 잠깐 올라왔다 사라지지 않게.
      function ensureWebNavHidden() {
        var root = document.documentElement;
        if (!root.classList.contains('freetiful-ios-native-nav')) root.classList.add('freetiful-ios-native-nav');
        // 앱 표시(문서 시작에 단 것) — 하이드레이션이 지웠으면 다시(261014)
        if (root.getAttribute('data-ios-app') !== '1') root.setAttribute('data-ios-app', '1');
        if (root.getAttribute('data-ios-edge') !== '1') root.setAttribute('data-ios-edge', '1');
        // 플래너 탭(nativePlannerNavItems)이 있는 빌드 표시(261215) — 웹은 이게 없으면 플래너 계정에 웹 탭을 대신 보인다
        if (root.getAttribute('data-ios-planner-tab') !== '1') root.setAttribute('data-ios-planner-tab', '1');
        if (!document.getElementById('freetiful-ios-native-nav-style')) {
          var style = document.createElement('style');
          style.id = 'freetiful-ios-native-nav-style';
          style.textContent = 'html.freetiful-ios-native-nav [data-ios-mobile-bottom-nav],' +
            'html.freetiful-ios-native-nav [data-ios-mobile-bottom-nav-blur],' +
            'html.freetiful-ios-native-nav [data-ios-biz-bottom-nav],' +
            'html[data-native-biz-tabs="1"] [data-ios-biz-bottom-nav]{display:none!important;pointer-events:none!important;}';
          (document.head || root).appendChild(style);
        }
        var navs = document.querySelectorAll('[data-ios-mobile-bottom-nav], [data-ios-mobile-bottom-nav-blur], [data-ios-biz-bottom-nav]');
        for (var i = 0; i < navs.length; i++) {
          if (navs[i].style.getPropertyValue('display') !== 'none') navs[i].style.setProperty('display', 'none', 'important');
        }
        if (document.querySelector('[data-ios-biz-bottom-nav]')) {
          if (root.getAttribute('data-native-biz-tabs') !== '1') root.setAttribute('data-native-biz-tabs', '1');
        } else if (root.hasAttribute('data-native-biz-tabs')) {
          root.removeAttribute('data-native-biz-tabs');
        }
      }
      ensureWebNavHidden();

      function overlayOpen() {
        var list = document.querySelectorAll('[aria-modal="true"], [role="dialog"]');
        for (var i = 0; i < list.length; i++) {
          // 늘 붙어 있다가 밀려 나가기만 하는 서랍(웨딩숲 카테고리)처럼 닫힌 창은 aria-hidden·inert 로 표시된다
          if (list[i].closest('[aria-hidden="true"], [inert]')) continue;
          var r = list[i].getBoundingClientRect();
          if (r.width < 2 || r.height < 2) continue;
          if (r.bottom <= 0 || r.top >= window.innerHeight || r.right <= 0 || r.left >= window.innerWidth) continue;
          var cs = window.getComputedStyle(list[i]);
          if (cs.display === 'none' || cs.visibility === 'hidden') continue;
          return true;
        }
        return false;
      }

      // 아이폰 듀오 옆 기둥 바탕(261221) — 앱이 기둥 쪽(window.__freetifulRailSide)을 알려 주면 그쪽 끝 세 군데(30·55·80%) 바탕색을 재
      // 가장 많이 나온 색을 보낸다(투명한 건 부모로 올라가며 · 없으면 흰색). 기둥이 없으면 재지 않는다
      function railTint() {
        var side = window.__freetifulRailSide;
        if (!side) return '';
        var W = window.innerWidth, H = window.innerHeight;
        if (!W || !H) return '';
        var x = side === 'left' ? 1 : W - 2, ys = [0.3, 0.55, 0.8], seen = {}, best = '', bestN = 0;
        for (var i = 0; i < ys.length; i++) {
          var c = '', el = document.elementFromPoint(x, Math.round(H * ys[i]));
          while (el && el.nodeType === 1) {
            var m = (getComputedStyle(el).backgroundColor || '').match(/rgba?\\(([^)]+)\\)/);
            if (m) {
              var p = m[1].split(',');
              if (p.length >= 3 && (p.length < 4 || parseFloat(p[3]) > 0.9)) { c = 'rgb(' + p[0].trim() + ',' + p[1].trim() + ',' + p[2].trim() + ')'; break; }
            }
            el = el.parentElement;
          }
          if (!c) c = 'rgb(255,255,255)';
          seen[c] = (seen[c] || 0) + 1;
          if (seen[c] > bestN) { bestN = seen[c]; best = c; }
        }
        return best;
      }

      // 듀오 기둥 위 알림 · 검색(261221) — 웹 머리줄의 [data-rail-action] 중 지금 보일 자리(부모가 화면에 있음)에 있는 것.
      // 단추 자신은 html[data-ios-rail-actions] 로 숨어 있으니 부모로 잰다. 알림 안 읽음 = data-rail-dot="1"
      function railActions() {
        var out = { bell: false, search: false, share: false, dot: false };
        if (!window.__freetifulRailSide) return out;
        var l = document.querySelectorAll('[data-rail-action]');
        for (var i = 0; i < l.length; i++) {
          var p = l[i].parentElement;
          if (!p || !p.getClientRects().length) continue;
          var k = l[i].getAttribute('data-rail-action');
          if (k === 'bell') { out.bell = true; if (l[i].getAttribute('data-rail-dot') === '1') out.dot = true; }
          else if (k === 'search') out.search = true;
          else if (k === 'share') out.share = true;
        }
        return out;
      }

      // 듀오 기둥 딤(261221) — 창이 떠 있으면 기둥 쪽 끝 가운데의 반투명 바탕(딤) 색 · 투명도. 앱이 기둥(안전영역)에도 같은 딤을 깐다
      function railDim() {
        var side = window.__freetifulRailSide;
        if (!side) return '';
        var W = window.innerWidth, H = window.innerHeight;
        var el = document.elementFromPoint(side === 'left' ? 1 : W - 2, Math.round(H * 0.5));
        while (el && el.nodeType === 1) {
          var cs = getComputedStyle(el);
          var m = (cs.backgroundColor || '').match(/rgba\\(([^)]+)\\)/);
          if (m) {
            var p = m[1].split(','), a = parseFloat(p[3]);
            // 보이는 투명도 = 자기 · 조상 opacity 를 다 곱한 값(열리기 전 투명한 창 · 닫히며 사라지는 딤까지 그대로 따라가게)
            for (var q = el; q && q.nodeType === 1; q = q.parentElement) {
              var qs = q === el ? cs : getComputedStyle(q);
              if (qs.visibility === 'hidden' || qs.display === 'none') { a = 0; break; }
              var o = parseFloat(qs.opacity);
              if (!isNaN(o)) a *= o;
            }
            if (p.length >= 4 && a >= 0.06 && a < 0.95 && (cs.position === 'fixed' || cs.position === 'absolute')) {
              return 'rgba(' + p[0].trim() + ',' + p[1].trim() + ',' + p[2].trim() + ',' + a.toFixed(3) + ')';
            }
          }
          el = el.parentElement;
        }
        return '';
      }

      function readState() {
        var auth = {};
        try { auth = JSON.parse(localStorage.getItem('prettyful-auth') || '{}'); } catch (e) {}
        var user = (auth && auth.state && auth.state.user) ? auth.state.user : {};
        var role = user.role || localStorage.getItem('userRole') || 'general';
        var badges = {};
        try { badges = window.__freetifulNavBadges || {}; } catch (e) {}
        // 비즈 탭바 — 고른 탭은 웹이 정한 값(data-active-tab: home|news|inquiry|company)을 그대로 쓴다(누른 직후 · 화면 묶음까지 웹이 안다)
        var bizNav = document.querySelector('[data-ios-biz-bottom-nav]');
        var blocking = overlayOpen();
        return {
          path: window.location.pathname || '/',
          actualIsPro: role === 'pro',
          isPlanner: role === 'planner',
          hasWebNav: !!document.querySelector('[data-ios-mobile-bottom-nav]'),
          biz: !!bizNav,
          bizTab: bizNav ? (bizNav.getAttribute('data-active-tab') || '') : '',
          hasBlockingOverlay: blocking,
          badges: badges,
          // 상태바 글자색 — 웹(useNativeStatusBar)이 html[data-status-bar="light"] 를 달면 흰 글자, 아니면 검정(261014)
          statusBar: document.documentElement.getAttribute('data-status-bar') === 'light' ? 'light' : 'dark',
          rail: window.__freetifulRailSide || '',
          railTint: railTint(),
          railActions: railActions(),
          railDim: blocking ? railDim() : ''
        };
      }

      var last = '';
      window.__freetifulNativeNavPostState = function(force) {
        ensureWebNavHidden();
        var s = readState();
        var key = JSON.stringify(s);
        if (force !== true && key === last) return;
        last = key;
        try { window.webkit.messageHandlers.nativeNavState.postMessage(s); } catch (e) {}
      };

      var timer = 0;
      var schedule = function() {
        if (timer) return;
        timer = setTimeout(function() { timer = 0; window.__freetifulNativeNavPostState(false); }, 80);
      };
      var notify = function() {
        schedule();
        setTimeout(function() { window.__freetifulNativeNavPostState(false); }, 320);
      };

      var pushState = history.pushState;
      history.pushState = function() { var r = pushState.apply(this, arguments); notify(); return r; };
      var replaceState = history.replaceState;
      history.replaceState = function() { var r = replaceState.apply(this, arguments); notify(); return r; };
      window.addEventListener('popstate', notify);
      window.addEventListener('storage', notify);
      window.addEventListener('pageshow', function() { window.__freetifulNativeNavPostState(true); });
      // 창 딤이 서서히 사라지고 · 나타나는 끝(듀오 기둥 딤이 웹 딤과 같이 걷히게, 261221) — 요소가 그대로 있고 투명도만 바뀌면 위 관찰에 안 잡힌다
      document.addEventListener('transitionend', schedule, true);
      document.addEventListener('animationend', schedule, true);

      if (window.MutationObserver) {
        var observe = function() {
          if (!document.body) { setTimeout(observe, 50); return; }
          // 창이 생기고 없어지는 것 + 붙어 있는 창의 열림·닫힘 표시(aria-hidden 등)가 바뀌는 것
          // + 비즈 탭바의 고른 탭(data-active-tab) — 같은 화면에서 고름만 바뀌면 자식 변화가 없어 이걸 봐야 바로 따라간다
          new MutationObserver(schedule).observe(document.body, {
            childList: true, subtree: true,
            attributes: true, attributeFilter: ['aria-hidden', 'aria-modal', 'role', 'open', 'hidden', 'inert', 'data-active-tab', 'data-rail-dot']
          });
        };
        observe();
        // html 속성은 위(body 아래만 봄)에 안 잡힌다 — 상태바 글자색 + 앱 표시가 지워지는 것(261014)
        new MutationObserver(schedule).observe(document.documentElement, {
          attributes: true, attributeFilter: ['data-status-bar', 'data-ios-app', 'data-ios-edge']
        });
      }
      // 안전장치 — 탭바가 모달 때문에 숨어 있는 동안엔 다시 본다(닫힘을 어떤 식으로 놓쳐도 곧 돌아오게).
      // 듀오 기둥 딤(261221)은 웹 딤이 인라인 스타일로 서서히 걷히는 것(framer exit)까지 따라가야 해 기둥이 있으면 0.25초마다, 없으면 1초마다
      var overlayTick = 0;
      setInterval(function() {
        if (last.indexOf('"hasBlockingOverlay":true') === -1) return;
        overlayTick++;
        if (window.__freetifulRailSide || overlayTick % 4 === 0) window.__freetifulNativeNavPostState(false);
      }, 250);

      window.__freetifulNativeNavPostState(true);
      setTimeout(function() { window.__freetifulNativeNavPostState(false); }, 800);
    })();
    """

    // MARK: - 아이폰 듀오 옆 기둥(261221 사장 "듀오용 앱도 업데이트해줘 프리티풀")
    //  · 듀오는 시계 · 카메라가 서는 기둥(너비 84)을 화면 한쪽에만 비워 둔다(접은 세로 = 오른쪽 · 접은 가로 = 왼쪽 · 펼친 가로 = 오른쪽).
    //    웹뷰는 원래 안전영역 좌우 안쪽이라 기둥 옆 칸을 다 쓴다 — 탭바만 그 기둥 아래 끝에 세로로 세운다(원라인 듀오와 같은 자리).
    //  · 기둥 바탕 = 웹 오른쪽(왼쪽) 끝 바탕색(웹이 readState 의 railTint 로 재서 알려 줌) — 회색 화면 옆에 흰 기둥이 끊겨 보이지 않게.
    //  · 기둥이 없으면(보통 아이폰 · 듀오 펼친 세로) 원래대로 아래 떠 있는 막대.
    private enum RailSide: String { case left, right }
    private var railSide: RailSide?
    private var railTint: UIColor?
    private var bottomBarConstraints: [NSLayoutConstraint] = []
    private lazy var railWidthConstraint = nativeNavBar.widthAnchor.constraint(equalToConstant: 64)
    private lazy var railHeightConstraint = nativeNavBar.heightAnchor.constraint(equalToConstant: 300)
    private lazy var railBottomConstraint = nativeNavBar.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -24)
    private var railCenterConstraint: NSLayoutConstraint?

    /// 시스템이 한쪽에만 비워 둔 옆 기둥 — 안전영역 한쪽 ≥ 60 · 다른 쪽 < 20 인 아이폰(듀오). 보통 아이폰 가로(양쪽 같음) · 세로(옆 0)는 nil
    private static func systemRail(in v: UIView) -> (side: RailSide, width: CGFloat)? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        let s = v.safeAreaInsets
        if s.right >= 60, s.left < 20 { return (.right, s.right) }
        if s.left >= 60, s.right < 20 { return (.left, s.left) }
        return nil
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutDesktopMode()
        layoutNavRail()
    }

    // MARK: - 듀오 펼친 가로 = PC 화면(261221 사장 "펼쳐졌을 때 화면 pc화면으로 되게끔 해줘라")
    //  · 펼친 가로 웹 칸은 PC 기준(웹 lg = 1024)보다 좁아 태블릿 모양이었다 → 웹을 PC 폭으로 그리고 칸에 맞게 줄인다(viewport meta 를 바꿈).
    //  · 그래도 앱처럼(사장 "pc지만 네이티브 네비게이션바 곁들인 버전으로"): 옆 기둥 탭바는 모든 화면에 · 상세 화면엔 ← 도(renderNavigation),
    //    웹은 html[data-ios-desktop] 을 보고 PC 머리줄 탭 알약을 빼고 머리줄을 유리로(globals.css). 웹은 상태바 아래부터(PC 머리줄은 env() 를 모른다).
    //  · 접은 화면 · 펼친 세로 · 보통 아이폰(짧은 변 < 560)은 그대로 모바일.
    //  · 새 문서는 문서 시작 스크립트(layoutUserScript)가 첫 그림 전에 바꾼다 — 모바일로 한 번 그렸다 바뀌는 깜빡임 없이.
    private static let desktopLayoutWidth: CGFloat = 1024
    private var desktopLayout: (width: Int, scale: CGFloat)?
    private var layoutUserScript: WKUserScript?
    private var layoutScriptSource = ""
    private var webTopEdgeConstraint: NSLayoutConstraint?
    private var webTopSafeConstraint: NSLayoutConstraint?
    private var isDesktopLayout: Bool { desktopLayout != nil }

    private func wantedDesktopLayout() -> (width: Int, scale: CGFloat)? {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return nil }
        let b = view.bounds
        guard min(b.width, b.height) >= 560, b.width > b.height else { return nil }
        let w = (b.width - view.safeAreaInsets.left - view.safeAreaInsets.right).rounded(.down)
        guard w >= 700 else { return nil }
        let layoutWidth = max(Self.desktopLayoutWidth, w)
        return (Int(layoutWidth), w / layoutWidth)
    }

    private func layoutDesktopMode() {
        guard webView != nil else { return }
        let next = wantedDesktopLayout()
        if next?.width == desktopLayout?.width, abs((next?.scale ?? 0) - (desktopLayout?.scale ?? 0)) < 0.001 { return }
        let modeChanged = (next != nil) != isDesktopLayout
        desktopLayout = next
        print("🖥️ [duo] PC 화면 \(next.map { "켬 \($0.width)px ×\(String(format: "%.3f", $0.scale))" } ?? "끔")")
        if modeChanged {
            if next != nil {
                webTopEdgeConstraint?.isActive = false
                webTopSafeConstraint?.isActive = true
            } else {
                webTopSafeConstraint?.isActive = false
                webTopEdgeConstraint?.isActive = true
            }
        }
        updateLayoutScript()
        if modeChanged { renderNavigation(animated: true) }
    }

    /// 화면 모양 값(PC viewport · 기둥 쪽 · 기둥 위 단추)을 웹에 — 문서 시작 스크립트를 지금 값으로 갈아 끼우고(다른 스크립트는 그대로) 지금 문서에도 바로.
    /// 보통 아이폰은 값이 바뀔 일이 없어 한 번도 안 불린다
    private func updateLayoutScript(force: Bool = false) {
        guard let webView else { return }
        let source = Self.layoutStateJS(desktop: desktopLayout, rail: railSide?.rawValue ?? "", actions: railActionsOn)
        if source == layoutScriptSource && !force { return }
        if source != layoutScriptSource {
            layoutScriptSource = source
            let controller = webView.configuration.userContentController
            let keep = controller.userScripts.filter { $0 !== layoutUserScript }
            controller.removeAllUserScripts()
            keep.forEach { controller.addUserScript($0) }
            let script = WKUserScript(source: source, injectionTime: .atDocumentStart, forMainFrameOnly: true)
            controller.addUserScript(script)
            layoutUserScript = script
        }
        webView.evaluateJavaScript(source, completionHandler: nil)
    }

    /// html 표시(data-ios-desktop · data-ios-nav-rail · data-ios-rail-actions) + viewport meta(PC 폭 또는 원래 모바일 값).
    /// Next 가 meta 를 다시 그리거나 하이드레이션이 html 속성을 지워도 지켜보다 다시 단다
    private static func layoutStateJS(desktop d: (width: Int, scale: CGFloat)?, rail: String, actions: Bool) -> String {
        let vp = d.map { d -> String in
            let s = String(format: "%.4f", d.scale)
            return "'width=\(d.width), initial-scale=\(s), minimum-scale=\(s), maximum-scale=\(s), user-scalable=no, viewport-fit=cover'"
        } ?? "null"
        return """
        (function(){
          window.__freetifulLayout = { vp: \(vp), rail: '\(rail)', actions: \(actions ? "true" : "false") };
          window.__freetifulRailSide = '\(rail)';
          var apply = window.__freetifulApplyLayout = function(){
            var L = window.__freetifulLayout || {}, r = document.documentElement;
            var attr = function(n, v){ if (!r) return; if (v) { if (r.getAttribute(n) !== v) r.setAttribute(n, v); } else if (r.hasAttribute(n)) r.removeAttribute(n); };
            attr('data-ios-desktop', L.vp ? '1' : '');
            attr('data-ios-nav-rail', L.rail || '');
            attr('data-ios-rail-actions', L.actions ? '1' : '');
            // meta 가 둘일 수 있다(Next 가 하나 더 그림 — WebKit 은 마지막 것을 쓴다) → 전부
            var list = document.querySelectorAll('meta[name="viewport"]');
            for (var i = 0; i < list.length; i++) {
              var m = list[i];
              if (L.vp) {
                if (!m.hasAttribute('data-ft-mobile')) m.setAttribute('data-ft-mobile', m.getAttribute('content') || '');
                if (m.getAttribute('content') !== L.vp) m.setAttribute('content', L.vp);
              } else if (m.hasAttribute('data-ft-mobile')) {
                m.setAttribute('content', m.getAttribute('data-ft-mobile'));
                m.removeAttribute('data-ft-mobile');
              }
            }
          };
          apply();
          if (!window.__freetifulLayoutObserver && window.MutationObserver) {
            window.__freetifulLayoutObserver = new MutationObserver(function(){ if (window.__freetifulApplyLayout) window.__freetifulApplyLayout(); });
            window.__freetifulLayoutObserver.observe(document, { subtree: true, childList: true, attributes: true, attributeFilter: ['content', 'data-ios-desktop', 'data-ios-nav-rail', 'data-ios-rail-actions'] });
          }
        })();
        """
    }

    // MARK: - 듀오 기둥 위 알림 · 검색(261221 사장 "검색버튼이랑 알림버튼은 우측으로 네이티브로 가야지")
    //  · 웹 머리줄의 [data-rail-action](알림 · 검색 — 지금 보일 자리에 있는 것만, readState 의 railActions)을 기둥 위쪽 유리 알약으로 옮겨 세운다.
    //    누르면 웹의 그 단추를 대신 누른다(PC = 알림 서랍 · 모바일 = 알림 화면 · 검색 화면 — 웹이 하던 그대로).
    //  · 시계 · 카메라 아래 ~ 탭 막대(+ ←) 위에 2칸이 다 들어갈 때만 — 웹은 html[data-ios-rail-actions] 일 때만 머리줄 단추를 숨긴다.
    //    낮은 기둥(접은 가로)은 자리가 없어 웹 단추 그대로.
    private var railActionCluster: RailActionCluster?
    private var railActionsOn = false
    private var railActionItems: [RailActionCluster.Action] = []
    private var railActionDot = false
    private var railActionTop: NSLayoutConstraint?
    private var railActionHeight: NSLayoutConstraint?
    private var railActionCenter: NSLayoutConstraint?
    private var railActionSide: RailSide?

    private func layoutRailActions(side: RailSide, width: CGFloat, top: CGFloat) {
        let c: RailActionCluster
        if let existing = railActionCluster { c = existing } else {
            c = RailActionCluster()
            c.translatesAutoresizingMaskIntoConstraints = false
            c.alpha = 0
            c.isHidden = true
            c.onTap = { [weak self] action in self?.tapWebRailAction(action) }
            view.insertSubview(c, aboveSubview: webView)
            let t = c.topAnchor.constraint(equalTo: view.topAnchor, constant: top)
            let h = c.heightAnchor.constraint(equalToConstant: 0)
            NSLayoutConstraint.activate([t, h, c.widthAnchor.constraint(equalToConstant: RailActionCluster.width)])
            railActionTop = t
            railActionHeight = h
            railActionCluster = c
        }
        if railActionSide != side || railActionCenter == nil {
            railActionCenter?.isActive = false
            let center = side == .right
                ? c.centerXAnchor.constraint(equalTo: view.trailingAnchor, constant: -width / 2)
                : c.centerXAnchor.constraint(equalTo: view.leadingAnchor, constant: width / 2)
            center.isActive = true
            railActionCenter = center
            railActionSide = side
        }
        let cx = side == .right ? -width / 2 : width / 2
        if railActionCenter?.constant != cx { railActionCenter?.constant = cx }
        if railActionTop?.constant != top { railActionTop?.constant = top }
    }

    private func updateRailActions(animated: Bool) {
        guard let c = railActionCluster else { return }
        c.setActions(railActionItems)
        c.showsDot = railActionDot
        if railActionHeight?.constant != c.length { railActionHeight?.constant = c.length }
        let show = railSide != nil && railActionsOn && !railActionItems.isEmpty && didShowFirstPage && !hasBlockingOverlay && !isBizScreen
        let target: CGFloat = show ? 1 : 0
        guard abs(c.alpha - target) > 0.01 || c.isHidden == show else { return }
        if show { c.isHidden = false }
        UIView.animate(withDuration: animated ? 0.22 : 0, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            c.alpha = target
            c.transform = show ? .identity : CGAffineTransform(scaleX: 0.9, y: 0.9)
        } completion: { _ in
            if c.alpha < 0.01 { c.isHidden = true }
        }
    }

    /// 기둥 위 단추 → 웹 머리줄의 같은 단추(지금 보일 자리에 있는 것)를 대신 누른다
    private func tapWebRailAction(_ action: RailActionCluster.Action) {
        webView?.evaluateJavaScript("""
        (function(k){var l=document.querySelectorAll('[data-rail-action="'+k+'"]');for(var i=0;i<l.length;i++){var p=l[i].parentElement;if(p&&p.getClientRects().length){l[i].click();return;}}})('\(action.rawValue)');
        """, completionHandler: nil)
    }

    // MARK: - 듀오 기둥 딤(261221 사장 "팝업이나 이런거 뜰 때 세이프티에어리어까지 딤드가 들어가게")
    //  · 웹 창(팝업)의 딤은 웹뷰 안에만 깔려 기둥(안전영역) 띠가 하얗게 남았다 → 웹이 잰 딤 색(readState railDim)을 웹뷰 밑 판에 깔아 기둥도 같이 어둡게.
    private var edgeDimView: UIView?

    private func applyEdgeDim(_ color: UIColor?) {
        guard let webView else { return }
        if color == nil && edgeDimView == nil { return }
        let v: UIView
        if let existing = edgeDimView { v = existing } else {
            v = UIView(frame: view.bounds)
            v.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            v.isUserInteractionEnabled = false
            v.alpha = 0
            view.insertSubview(v, belowSubview: webView)
            edgeDimView = v
        }
        if let color { v.backgroundColor = color }
        let target: CGFloat = color == nil ? 0 : 1
        guard abs(v.alpha - target) > 0.01 else { return }
        UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .allowUserInteraction]) { v.alpha = target }
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        view.setNeedsLayout()
    }

    private func layoutNavRail() {
        let rail = Self.systemRail(in: view)
        if rail?.side != railSide {
            railSide = rail?.side
            NSLayoutConstraint.deactivate(bottomBarConstraints)
            railCenterConstraint?.isActive = false
            railCenterConstraint = nil
            NSLayoutConstraint.deactivate([railWidthConstraint, railHeightConstraint, railBottomConstraint])
            if let rail {
                let center = rail.side == .right
                    ? nativeNavBar.centerXAnchor.constraint(equalTo: view.trailingAnchor, constant: -rail.width / 2)
                    : nativeNavBar.centerXAnchor.constraint(equalTo: view.leadingAnchor, constant: rail.width / 2)
                railCenterConstraint = center
                NSLayoutConstraint.activate([center, railWidthConstraint, railHeightConstraint, railBottomConstraint])
            } else {
                NSLayoutConstraint.activate(bottomBarConstraints)
            }
            print("📱 [duo] 탭바 \(rail.map { "옆 기둥 \($0.side.rawValue) \(Int($0.width))" } ?? "아래")")
            nativeNavBar.setRail(rail != nil)
            if rail == nil { railActionsOn = false }
            applyRailTint()
            syncRailToWeb()
            renderNavigation(animated: false)   // 기둥이면 상세 화면에도 탭바 · ← (renderNavigation 이 updateRailActions 까지)
            applyRailKeyboard()
        }
        guard let rail else { return }
        // 기둥 가운데 · 홈 막대 위 4 · 위 끝은 시계 · 카메라(가림 영역) 아래 — 다 안 들어가면 칸을 줄인다
        let b = view.bounds
        let strip = rail.side == .right
            ? CGRect(x: b.width - rail.width, y: 0, width: rail.width, height: b.height)
            : CGRect(x: 0, y: 0, width: rail.width, height: b.height)
        var top = max(8, view.safeAreaInsets.top + 8)
        if #available(iOS 27.1, *) {
            for g in view.reservedRegions(kind: .occlusion) where g.isActive && g.frame.intersects(strip) {
                top = max(top, g.frame.maxY + 10)
            }
        }
        let gap = max(view.safeAreaInsets.bottom, 8) + 4
        let avail = max(0, b.height - gap - top)
        // 기둥 위 알림 · 검색 · 공유 알약 — 상세엔 ← 가 서니 ← 가 없을 때도 ← 몫(66)까지 비워 두고 잰다(상세 ↔ 탭 오갈 때 단추가 웹 ↔ 기둥으로 들락거리지 않게).
        // 자리가 모자라면(접은 화면 — 시계 · 카메라 아래가 짧다) 탭 칸을 줄여(56 → 최소 46) 알약이 들어가게 한다(261222)
        let backReserve: CGFloat = nativeNavBar.isRailBackShown ? 0 : 66
        let clusterNeed = RailActionCluster.fullLength + 8
        let least = nativeNavBar.minRailLength
        let fits = avail - least - backReserve >= clusterNeed
        var length = max(min(nativeNavBar.railLength, avail), min(least, b.height - gap - 8))
        if fits { length = max(least, min(length, avail - backReserve - clusterNeed)) }
        let centerX = rail.side == .right ? -rail.width / 2 : rail.width / 2
        if railCenterConstraint?.constant != centerX { railCenterConstraint?.constant = centerX }
        if railBottomConstraint.constant != -gap { railBottomConstraint.constant = -gap }
        if abs(railHeightConstraint.constant - length) > 0.5 { railHeightConstraint.constant = length }
        layoutRailActions(side: rail.side, width: rail.width, top: top)
        if fits != railActionsOn {
            print("📱 [duo] 기둥 위 알림·검색 \(fits ? "세움" : "자리 없음") (남는 \(Int(avail - length - backReserve)) · 필요 \(Int(clusterNeed)) · 탭 막대 \(Int(length)))")
            railActionsOn = fits
            updateLayoutScript()
            updateRailActions(animated: true)
        }
    }

    /// 듀오 기둥 + 키보드(261222) — 키보드가 기둥 탭 알약을 덮으면 알약 윗부분만 삐죽 보이던 것 → 키보드가 떠 있는 동안 알약은 숨긴다(← 는 그대로).
    /// 보통 아이폰 아래 탭바는 원래처럼 키보드 뒤에 두고 건드리지 않는다
    private func observeRailKeyboard() {
        let center = NotificationCenter.default
        center.addObserver(forName: UIResponder.keyboardWillChangeFrameNotification, object: nil, queue: .main) { [weak self] note in
            guard let self, let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
            let frame = self.view.convert(end, from: nil)
            self.railKeyboardUp = frame.height > 40 && frame.minY < self.view.bounds.height - 40
            self.applyRailKeyboard()
        }
        center.addObserver(forName: UIResponder.keyboardWillHideNotification, object: nil, queue: .main) { [weak self] _ in
            self?.railKeyboardUp = false
            self?.applyRailKeyboard()
        }
    }
    private var railKeyboardUp = false

    private func applyRailKeyboard() {
        nativeNavBar.setRailPillHidden(railSide != nil && railKeyboardUp)
    }

    /// 기둥 바탕 — 기둥일 때만 웹 끝 바탕색, 아니면 원래 흰색(보통 아이폰 가로의 노치 옆 띠도 흰색 그대로)
    private func applyRailTint() {
        let next = railSide != nil ? (railTint ?? .white) : .white
        guard view.backgroundColor != next else { return }
        UIView.animate(withDuration: 0.2) { self.view.backgroundColor = next }
    }

    /// 웹에 기둥 쪽을 알린다 — readState 가 그쪽 끝 바탕색(railTint)을 재 보내고, html[data-ios-nav-rail] 로 웹 CSS 도 알 수 있다.
    /// 문서가 새로 열리면 값이 사라지니 handleNavState 가 웹이 보낸 rail 값과 다르면 다시 부른다
    private func syncRailToWeb() {
        guard let webView else { return }
        updateLayoutScript(force: true)
        webView.evaluateJavaScript("if(window.__freetifulNativeNavPostState)window.__freetifulNativeNavPostState(true);", completionHandler: nil)
    }

    /// 웹이 보낸 "rgb(r, g, b)" · "rgba(r, g, b, a)" → UIColor
    private static func cssColor(_ s: String) -> UIColor? {
        guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")") else { return nil }
        let parts = s[s.index(after: open)..<close].split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        guard parts.count >= 3 else { return nil }
        return UIColor(red: parts[0] / 255, green: parts[1] / 255, blue: parts[2] / 255, alpha: parts.count >= 4 ? parts[3] : 1)
    }

    // MARK: - 탭바
    private func handleNavState(_ body: Any) {
        guard let state = body as? [String: Any] else { return }
        if let path = state["path"] as? String, !path.isEmpty { currentPath = path }
        isActualPro = (state["actualIsPro"] as? Bool) ?? false
        isPlanner = (state["isPlanner"] as? Bool) ?? false
        hasWebNav = (state["hasWebNav"] as? Bool) ?? false
        isBizScreen = (state["biz"] as? Bool) ?? false
        if isBizScreen {
            // 고름은 웹 비즈 탭바가 정한 그대로 — 웹은 모르는 비즈 화면(없는 주소 등)에선 data-active-tab 을 비워 아무것도 안 고른다(그대로 따름)
            let reported = (state["bizTab"] as? String) ?? ""
            bizTab = nativeBizNavItems.contains(where: { $0.id == reported }) ? reported : ""
        }
        hasBlockingOverlay = (state["hasBlockingOverlay"] as? Bool) ?? false
        if let badges = state["badges"] as? [String: Any] {
            var parsed: [String: Int] = [:]
            for (key, value) in badges {
                if let n = value as? Int { parsed[key] = n }
                else if let d = value as? Double { parsed[key] = Int(d) }
            }
            navBadges = parsed
        }
        // 상태바 글자색 — 화면이 바뀌면 웹이 다시 알려 와 기본(검정)으로 돌아온다. 값이 없는 옛 웹도 검정
        let nextStatusBar: UIStatusBarStyle = (state["statusBar"] as? String) == "light" ? .lightContent : .darkContent
        if nextStatusBar != statusBarStyle {
            statusBarStyle = nextStatusBar
            UIView.animate(withDuration: 0.2) { self.setNeedsStatusBarAppearanceUpdate() }
        }
        // 아이폰 듀오 옆 기둥 — 새 문서는 기둥 쪽을 모른다(값이 사라짐) → 다시 알림. 기둥 바탕은 웹이 잰 끝 색
        if ((state["rail"] as? String) ?? "") != (railSide?.rawValue ?? "") {
            syncRailToWeb()
        } else if railSide != nil, let tint = Self.cssColor((state["railTint"] as? String) ?? "") {
            if railTint != tint { railTint = tint; applyRailTint() }
        }
        // 듀오 기둥 위 알림 · 검색(웹 머리줄에 지금 보이는 것) + 창이 떴을 때 기둥 딤
        if let actions = state["railActions"] as? [String: Any] {
            var items: [RailActionCluster.Action] = []
            if (actions["bell"] as? Bool) == true { items.append(.bell) }
            if (actions["search"] as? Bool) == true { items.append(.search) }
            if (actions["share"] as? Bool) == true { items.append(.share) }
            railActionItems = items
            railActionDot = (actions["dot"] as? Bool) == true
        } else {
            railActionItems = []
            railActionDot = false
        }
        let dim = hasBlockingOverlay && railSide != nil ? Self.cssColor((state["railDim"] as? String) ?? "") : nil
        applyEdgeDim(dim)
        renderNavigation(animated: true)
    }

    private func refreshNavState() {
        webView.evaluateJavaScript("window.__freetifulNativeNavPostState && window.__freetifulNativeNavPostState(true);", completionHandler: nil)
    }

    private func renderNavigation(animated: Bool) {
        // 아이폰 듀오 옆 기둥(접음 · 펼침 모두)은 상세 화면에도 기둥 탭바를 세운다 — 옆 띠가 비어 있던 것(261222 사장 "듀오용 앱에 맞게 · 네이티브 작업 · 뒤로가기 버튼").
        // 펼친 가로(PC 화면)는 261221 부터("pc지만 네이티브 네비게이션바 곁들인 버전으로") — 웹 PC 머리줄 탭 알약은 웹이 숨긴다. 웨딩런(가로 게임)만 빼고
        let railEverywhere = railSide != nil && !currentPath.hasPrefix("/wedding-run")
        let shouldShow = didShowFirstPage && (hasWebNav || isBizScreen || railEverywhere) && !hasBlockingOverlay
        // 비즈 화면이면 비즈 탭 4개(고름 = 웹 탭바의 data-active-tab), 아니면 웹과 동일: role === 'pro' 이면 사회자 탭, 아니면 고객 탭.
        // 숨는 중엔 묶음을 그대로 둔다 — 비즈 → 상담 채팅(/biz/inquiry, 탭 없음)처럼 탭이 없어지는 순간 바가 내려가며
        // 앱 탭(홈 · 웨딩숲 …)으로 바뀌어 비치지 않게. 묶음은 다시 보일 때 그 화면 것으로 바꾼다
        let bizMode = shouldShow ? isBizScreen : renderedBizMode
        let modeChanged = bizMode != renderedBizMode
        renderedBizMode = bizMode
        let apply = {
            self.nativeNavBar.configure(
                items: bizMode ? nativeBizNavItems : (self.isActualPro ? nativeProNavItems : self.isPlanner ? nativePlannerNavItems : nativeUserNavItems),
                selectedPath: self.currentPath,
                selectedItemId: bizMode ? self.bizTab : nil,
                showsModeToggle: false,
                isProMode: false,
                isBizStyle: bizMode   // 비즈 = 동그란 ← 단추 + 유리 알약(261009 사장 '비즈 푸터는 이렇게 디자인해줘 ios만')
            )
        }
        // 떠 있는 바의 묶음이 바뀔 때(앱 탭 ↔ 비즈 탭)는 아이콘 · 글자가 툭 바뀌지 않게 살짝 겹쳐 바꾼다.
        // 숨어 있던 바(대개 화면 이동 중엔 웹 탭이 잠깐 없어 숨는다)는 그냥 바꾸고 아래 setVisible 의 스프링으로 올라온다
        if animated && modeChanged && nativeNavBar.alpha > 0.01 {
            UIView.transition(with: nativeNavBar, duration: 0.22,
                              options: [.transitionCrossDissolve, .allowUserInteraction, .beginFromCurrentState],
                              animations: apply)
        } else {
            apply()
        }
        // 지금 보고 있는 탭의 뱃지는 바로 숨김(새요청/채팅 진입 = 확인) — 웹 카운트 갱신 지연과 무관하게.
        // 비즈 탭엔 안 읽음 점이 없다(새요청 · 채팅 칸이 없음)
        var displayBadges = bizMode ? [:] : navBadges
        if currentPath == "/pro-dashboard/inquiries" { displayBadges["requests"] = 0 }
        if currentPath == "/chat" || currentPath.hasPrefix("/chat/") { displayBadges["chat"] = 0 }
        nativeNavBar.setBadges(displayBadges)

        // 기둥의 상세 화면(탭 맨 위가 아님)엔 기둥 알약 위에 ← — 웹 머리줄 뒤로 단추는 html[data-ios-nav-rail] 일 때 웹 CSS 가 숨기고, ← 가 그 단추를 대신 누른다
        nativeNavBar.railBackRequested = railEverywhere && !bizMode && !isTopLevelTab(currentPath)
        nativeNavBar.setVisible(shouldShow, animated: animated)
        updateRailActions(animated: animated)
        if railSide != nil { view.setNeedsLayout() }   // 묶음이 바뀌면(비즈 ← 단추 · 칸 수) 기둥 막대 길이도 다시
        // 탭 화면에선 WKWebView 스와이프 뒤로가기를 끈다 — 탭 전환은 기록을 안 쌓아서(replace)
        // 스와이프하면 엉뚱한 옛 화면으로 가던 것. 상세 화면에선 켠다.
        // 웨딩런(가로 게임)은 왼쪽 가장자리 스와이프 뒤로가기를 끈다(261018) — 슬라이드 단추를 누른 채 밀리면 게임 중 홈으로 튕겼다. 나가기는 게임 안 홈 단추로
        webView?.allowsBackForwardNavigationGestures = !isTopLevelTab(currentPath) && !currentPath.hasPrefix("/wedding-run")
    }

    /// 탭 맨 위 화면 — 여기선 스와이프 뒤로가기를 끈다(앱 탭 전환은 replace 라 되감으면 엉뚱한 옛 화면으로 갔다).
    /// 비즈 화면(/biz · /biz/news · /biz/ceo …)은 여기 넣지 않는다 — 밀어서 뒤로가기를 켜 둔다(261009 검증):
    ///  · 홈 왼쪽 끝 끌기 · 첫 진입 안내로 /biz 에 들어온(push) 사람이 밀어서 홈으로 돌아갈 수 있어야 한다. 끄면 나가는 길이 머리줄 '프리티풀로'(push)뿐이라
    ///    기록이 /main → /biz → /main … 으로 쌓였다.
    ///  · 비즈 탭 이동은 웹 탭바 · 네이티브 탭 모두 push(기록에 쌓임)라 되감으면 바로 앞 비즈 화면으로 간다 — 앱 탭(replace)과 달리 엉뚱하게 튀지 않는다.
    private func isTopLevelTab(_ path: String) -> Bool {
        ["/", "/main", "/community", "/inquiries", "/pro-dashboard/inquiries", "/planner", "/chat", "/my"].contains(path)
    }

    func liquidGlassNavigationBar(_ navBar: LiquidGlassNavigationBar, didSelect item: LiquidNavItem) {
        if renderedBizMode, nativeBizNavItems.contains(item) {
            selectBizTab(item)
            return
        }
        if item.path == currentPath || (item.path == "/main" && currentPath == "/") {
            // 같은 탭을 다시 누르면 맨 위로(기록은 안 쌓는다)
            // ⚠ 웹이 이 scrollTo 호출(top 0 · smooth)과 __freetifulNavigate 로 '마이 두 번 누름 = 계정 전환'을 센다(AccountSwitcher) — 바꾸면 웹도
            webView.evaluateJavaScript("window.scrollTo({ top: 0, behavior: 'smooth' });", completionHandler: nil)
            return
        }
        navigateWeb(to: item.path, replace: true)   // 탭 전환은 기록에 안 쌓음
    }

    /// 비즈 탭 누름 — 웹 비즈 탭바가 걸어 둔 window.__freetifulBizTab(id) 를 부른다(웹 탭을 누른 것과 똑같이:
    /// 이미 /biz 면 맨 위로 · 누른 직후 고름 · 화면 이동까지 웹이 한 곳에서 처리). 그 함수가 없는 옛 웹이면 그 경로로 옮긴다.
    private func selectBizTab(_ item: LiquidNavItem) {
        bizTab = item.id   // 웹이 새 고름을 알려 오기 전에도 누른 탭이 골라져 보이게
        let script = """
        (function() {
          if (typeof window.__freetifulBizTab !== 'function') return false;
          try { window.__freetifulBizTab(\(jsLiteral(item.id))); } catch (e) { return false; }
          return true;
        })();
        """
        webView.evaluateJavaScript(script) { [weak self] result, _ in
            guard let self = self, (result as? Bool) != true else { return }
            if item.path == self.currentPath {
                self.webView.evaluateJavaScript("window.scrollTo({ top: 0, behavior: 'smooth' });", completionHandler: nil)
            } else {
                // 웹 비즈 탭바도 탭 이동을 기록에 쌓는다(Link) — 같게 push
                self.navigateWeb(to: item.path)
            }
        }
    }

    func liquidGlassNavigationBarDidTapModeToggle(_ navBar: LiquidGlassNavigationBar) {}

    /// 비즈 바 왼쪽 동그란 ← 단추(261009 사장 '비즈 푸터는 이렇게 디자인해줘 ios만' — 토스 하단 견본의 뒤로 단추) = 비즈 묶음을 한 번에 나가는 길.
    ///  · 기록을 최근 것부터 훑어 처음 나오는 비즈 밖 화면(= 비즈에 들어오기 바로 전 화면)으로 단번에 돌아간다(go(to:)).
    ///    비즈 탭 이동은 웹 · 네이티브 모두 push 라 그사이 비즈 화면이 여러 개 쌓여 있어도 ← 한 번이면 된다
    ///    (261009 검증: 예전엔 바로 앞 비즈 화면으로 한 칸씩 되감겨 탭을 N번 옮겼으면 N번 눌러야 나갔다).
    ///  · 그 화면이 홈이 아니어도 그대로 그 화면으로 — 사회자 상세 '기업 섭외 문의' → /biz → ← = 사회자 상세(화살표 뜻 그대로).
    ///    예전엔 홈(/main)으로 바꿔 끼워 오던 화면으로 돌아갈 길이 없었다(홈은 밀어서 뒤로가기도 꺼져 있다).
    ///  · 비즈 밖 기록이 없거나(푸시 · 링크로 비즈가 바로 열림) 바깥 사이트면 프리티풀 홈(/main)으로 replace —
    ///    지금 비즈 화면 자리를 홈으로 바꿔 끼워 기록에 비즈가 남지 않게(앱 탭 전환과 같은 방식)
    func liquidGlassNavigationBarDidTapBack(_ navBar: LiquidGlassNavigationBar) {
        // 듀오 기둥 상세의 ← (비즈 밖) — 웹 머리줄 뒤로 단추(기둥일 땐 숨어 있음)가 있으면 그걸 누른다(화면마다 다른 뒤로: 단계 되돌리기 · /my 로 바꿔 끼우기 …).
        // 창(dialog) 안 것 · 지금 안 보이는 칸(PC 화면의 모바일 머리줄 등) 것은 빼고. 없으면 바로 앞 화면, 기록도 없으면 홈
        if !isBizScreen {
            webView.evaluateJavaScript(Self.railBackJS) { [weak self] result, _ in
                guard let self, (result as? Bool) != true else { return }
                if self.webView.canGoBack { self.webView.goBack() } else { self.navigateWeb(to: "/main", replace: true) }
            }
            return
        }
        let exitItem = webView.backForwardList.backList.reversed().first { !isBizURL($0.url) }
        if let exitItem, let host = exitItem.url.host?.lowercased(), kWebHosts.contains(host) {
            webView.go(to: exitItem)
            return
        }
        navigateWeb(to: "/main", replace: true)
    }

    private static let railBackJS = """
    (function(){
      var l = document.querySelectorAll('[aria-label="뒤로가기"], [aria-label="뒤로"], [data-rail-action="back"]');
      for (var i = 0; i < l.length; i++) {
        var e = l[i];
        if (e.closest('[role="dialog"], [aria-modal="true"], [inert], [aria-hidden="true"]')) continue;
        var p = e.parentElement;
        if (!p || !p.getClientRects().length || e.disabled) continue;
        e.click();
        return true;
      }
      return false;
    })();
    """

    /// 프리티풀 웹의 비즈 화면 주소인지(/biz · /biz/…)
    private func isBizURL(_ url: URL) -> Bool {
        guard let host = url.host?.lowercased(), kWebHosts.contains(host) else { return false }
        return url.path == "/biz" || url.path.hasPrefix("/biz/")
    }

    /// 웹 안에서 이동 — (main) 레이아웃이 있으면 SPA 라우팅(__freetifulNavigate), 없으면 주소 이동
    private func navigateWeb(to path: String, replace: Bool = false) {
        currentPath = path.split(separator: "?").first.map(String.init) ?? path
        renderNavigation(animated: true)   // 누른 탭이 바로 선택돼 보이게

        let script = """
        (function() {
          var path = \(jsLiteral(path));
          var rep = \(replace ? "true" : "false");
          if (window.__freetifulNavigate) { window.__freetifulNavigate(path, rep); return; }
          var url = \(jsLiteral("\(kWebBase)\(path)"));
          if (rep) { window.location.replace(url); } else { window.location.href = url; }
        })();
        """
        webView.evaluateJavaScript(script) { [weak self] _, error in
            if error != nil, let url = URL(string: "\(kWebBase)\(path)") {
                self?.webView.load(URLRequest(url: url))
            }
        }
    }

    private func jsLiteral(_ value: String) -> String {
        guard
            let data = try? JSONSerialization.data(withJSONObject: [value]),
            let json = String(data: data, encoding: .utf8)
        else {
            return "\"\(value)\""
        }
        return String(json.dropFirst().dropLast())
    }

    // MARK: - Loading
    private func setupLoading() {
        view.backgroundColor = .white
        logoAnimationView = LottieAnimationView(name: "freetiful_loading")
        logoAnimationView.loopMode = .loop
        logoAnimationView.play()
        logoAnimationView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(logoAnimationView)
        NSLayoutConstraint.activate([
            logoAnimationView.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            logoAnimationView.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            logoAnimationView.widthAnchor.constraint(equalToConstant: 48),
            logoAnimationView.heightAnchor.constraint(equalToConstant: 48),
        ])
    }

    private func loadInitialPage() {
        var debugStart: String?
        var debugURL: URL?
        #if DEBUG
        // 개발용: `simctl launch … -startPath /community`(또는 -startURL 전체 주소) 로 첫 화면을 고른다(출시 빌드엔 없음)
        debugStart = UserDefaults.standard.string(forKey: "startPath").flatMap { $0.hasPrefix("/") ? $0 : nil }
        debugURL = UserDefaults.standard.string(forKey: "startURL").flatMap { URL(string: $0) }
        #endif
        if let url = debugURL {
            webView.load(URLRequest(url: url))
        } else if let start = debugStart {
            loadInternalPath(start)
        } else if let deepLink = OneSignalManager.shared.consumePendingDeepLink(),
                  let path = normalizedInternalPath(from: deepLink) {
            loadInternalPath(path)
        } else {
            loadHome()
        }
        // 느린 망 안전장치 — 첫 화면이 다 받아지지 않아도 6초 뒤엔 로딩 화면을 걷고 웹이 그린 만큼 보인다
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self = self, self.loadErrorView == nil else { return }
            self.revealWeb()
        }
    }

    private func loadHome() {
        // 캐시 무시 로드 — WKWebView 가 옛 JS 번들을 붙잡고 있어 배포한 수정이 앱에 반영 안 되던 문제 방지
        var request = URLRequest(url: URL(string: "\(kWebBase)/main")!)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        currentPath = "/main"
        webView.load(request)
    }

    private func loadInternalPath(_ path: String) {
        guard let url = URL(string: "\(kWebBase)\(path)") else { return }
        currentPath = path.split(separator: "?").first.map(String.init) ?? path
        webView.load(URLRequest(url: url))
    }

    private func revealWeb() {
        guard !didShowFirstPage else { return }
        didShowFirstPage = true
        webView.isHidden = false
        if let lav = logoAnimationView, lav.superview != nil {
            UIView.animate(withDuration: 0.25) { lav.alpha = 0 } completion: { _ in lav.removeFromSuperview() }
        }
        renderNavigation(animated: true)
    }

    private func normalizedInternalPath(from rawValue: String?) -> String? {
        guard let raw = rawValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }

        if raw.hasPrefix("/") {
            return raw
        }

        if let url = URL(string: raw), let scheme = url.scheme?.lowercased() {
            if scheme == "http" || scheme == "https" {
                guard let host = url.host?.lowercased(), kWebHosts.contains(host) else {
                    return nil
                }
                var path = url.path.isEmpty ? "/" : url.path
                if let query = url.query, !query.isEmpty {
                    path += "?\(query)"
                }
                return path
            }

            if scheme == "freetiful" {
                var path = ""
                if let host = url.host, !host.isEmpty {
                    path += "/\(host)"
                }
                path += url.path
                if path.isEmpty {
                    path = "/notifications"
                }
                if let query = url.query, !query.isEmpty {
                    path += "?\(query)"
                }
                return path
            }
        }

        return "/\(raw)"
    }

    // MARK: - 첫 화면 실패(오프라인 등)
    private func showLoadError() {
        guard loadErrorView == nil else { return }
        logoAnimationView?.removeFromSuperview()

        let box = UIView()
        box.backgroundColor = .white
        box.translatesAutoresizingMaskIntoConstraints = false

        let title = UILabel()
        title.text = "인터넷 연결을 확인해 주세요"
        title.font = .systemFont(ofSize: 18, weight: .bold)
        title.textColor = UIColor(red: 0.10, green: 0.12, blue: 0.16, alpha: 1)
        title.textAlignment = .center

        let sub = UILabel()
        sub.text = "연결되면 다시 시도를 눌러 주세요."
        sub.font = .systemFont(ofSize: 15)
        sub.textColor = UIColor(red: 0.55, green: 0.58, blue: 0.63, alpha: 1)
        sub.textAlignment = .center

        var config = UIButton.Configuration.filled()
        config.title = "다시 시도"
        config.baseBackgroundColor = UIColor(red: 0.19, green: 0.51, blue: 0.96, alpha: 1)
        config.cornerStyle = .large
        config.contentInsets = NSDirectionalEdgeInsets(top: 12, leading: 28, bottom: 12, trailing: 28)
        let retry = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in self?.retryFirstLoad() })

        let stack = UIStackView(arrangedSubviews: [title, sub, retry])
        stack.axis = .vertical
        stack.alignment = .center
        stack.spacing = 10
        stack.setCustomSpacing(24, after: sub)
        stack.translatesAutoresizingMaskIntoConstraints = false
        box.addSubview(stack)
        view.addSubview(box)
        NSLayoutConstraint.activate([
            box.topAnchor.constraint(equalTo: view.topAnchor),
            box.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            box.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            box.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            stack.centerXAnchor.constraint(equalTo: box.centerXAnchor),
            stack.centerYAnchor.constraint(equalTo: box.centerYAnchor),
            stack.leadingAnchor.constraint(greaterThanOrEqualTo: box.leadingAnchor, constant: 24),
        ])
        loadErrorView = box
    }

    private func retryFirstLoad() {
        loadErrorView?.removeFromSuperview()
        loadErrorView = nil
        if webView.url != nil { webView.reload() } else { loadHome() }
    }

    // MARK: - WKNavigationDelegate
    // 새 문서로 넘어가면(전체 이동) 상태바를 기본(검은 글자)으로 — 앞 화면의 흰 글자(사진 위 투명 머리 · 뷰어)가
    // 새 화면 첫 브리지 알림 전까지 남지 않게. 새 화면이 흰 글자를 원하면 브리지가 다시 바꾼다(261014)
    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        // 새 문서 = 앞 문서가 그려 달라던 유리 전부 거둠(웹이 못 지우고 떠나도 남지 않게)
        nativeInlineGlass.suspend()
        nativeGlass.suspend()
        guard statusBarStyle != .darkContent else { return }
        statusBarStyle = .darkContent
        setNeedsStatusBarAppearanceUpdate()
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        didFinishFirstLoad = true
        loadErrorView?.removeFromSuperview()
        loadErrorView = nil
        revealWeb()
        refreshNavState()
        flushPendingPushSubscriptionId()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handleLoadError(error)
    }

    private func handleLoadError(_ error: Error) {
        let e = error as NSError
        // 취소(-999: 다른 주소로 넘어감)·앱으로 넘긴 링크(WebKit 102: 프레임 로드 중단)는 실패가 아니다
        if e.domain == NSURLErrorDomain && e.code == NSURLErrorCancelled { return }
        if e.domain == "WebKitErrorDomain" && e.code == 102 { return }
        print("❌ 웹 로드 실패:", e.domain, e.code, e.localizedDescription)
        // 첫 화면을 아직 한 번도 다 못 받았을 때만 안내(느린 망에서 6초 뒤 로딩 화면을 걷은 뒤 실패해도 포함).
        // 이미 떠 있는 화면은 WKWebView 가 그대로 두고 웹이 알아서 다시 받는다.
        if !didFinishFirstLoad { showLoadError() }
    }

    /// 웹 콘텐츠 프로세스가 죽으면(메모리 부족) 흰 화면만 남는다 → 다시 불러온다
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        nativeInlineGlass.suspend()
        nativeGlass.suspend()
        if webView.url != nil { webView.reload() } else { loadHome() }
    }

    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.allow); return }
        let scheme = (url.scheme ?? "").lowercased()
        let host = (url.host ?? "").lowercased()

        // 파일 받기(<a download>·blob — 웹 채팅 첨부 파일) → 앱이 받아서 미리보기로
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download)
            return
        }
        // 웹 주소가 아니면 그 앱으로(전화·문자·메일·카카오·지도·결제 앱 등)
        if !["http", "https", "about", "blob", "data", "javascript"].contains(scheme) {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        if host.hasSuffix("apps.apple.com") || host.hasSuffix("itunes.apple.com") {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
            decisionHandler(.cancel)
            return
        }
        // 우리 화면에서 누른 다른 사이트 링크는 인앱 사파리로 — 앱 화면이 남의 사이트로 바뀌지 않게.
        // (결제·로그인처럼 스크립트가 넘기는 이동은 그대로 둔다)
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        let fromOurPage = kWebHosts.contains((webView.url?.host ?? "").lowercased())
        if isMainFrame, navigationAction.navigationType == .linkActivated, fromOurPage,
           scheme == "http" || scheme == "https", !kWebHosts.contains(host) {
            openInAppBrowser(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    // window.open / target=_blank — 우리 주소는 이 화면에서, 다른 사이트는 인앱 사파리로
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard navigationAction.targetFrame == nil, let url = navigationAction.request.url else { return nil }
        let scheme = (url.scheme ?? "").lowercased()
        if scheme == "http" || scheme == "https" {
            if kWebHosts.contains((url.host ?? "").lowercased()) {
                webView.load(URLRequest(url: url))
            } else {
                openInAppBrowser(url)
            }
        } else {
            UIApplication.shared.open(url, options: [:], completionHandler: nil)
        }
        return nil
    }

    private func openInAppBrowser(_ url: URL) {
        let safari = SFSafariViewController(url: url)
        safari.dismissButtonStyle = .close
        topPresenter().present(safari, animated: true)
    }

    /// 화면에 못 띄우는 파일(첨부로 내려오는 응답 등)은 받아서 미리보기로
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationResponse: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        let disposition = (navigationResponse.response as? HTTPURLResponse)?
            .value(forHTTPHeaderField: "Content-Disposition")?.lowercased() ?? ""
        if navigationResponse.isForMainFrame && (!navigationResponse.canShowMIMEType || disposition.hasPrefix("attachment")) {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    private func topPresenter() -> UIViewController {
        var top: UIViewController = self
        while let presented = top.presentedViewController { top = presented }
        return top
    }

    // MARK: - 줌 방지
    func scrollViewWillBeginZooming(_ scrollView: UIScrollView, with view: UIView?) {
        scrollView.pinchGestureRecognizer?.isEnabled = false
    }

    // MARK: - JS → iOS 메시지 수신
    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        switch message.name {
        case "showNativeLogin": presentNativeLoginSheet()
        case "kakaoLogin":  startKakaoLogin()
        case "naverLogin":  startNaverLogin()
        case "googleLogin": startGoogleLogin()
        case "appleLogin":  startAppleLogin()
        case "socialLogout": socialLogout()
        case "nativeNavState": handleNavState(message.body)
        case "haptic":
            // 웹 haptic('success' | 'light' | 'medium')
            let kind = message.body as? String ?? "light"
            DispatchQueue.main.async {
                switch kind {
                case "success": UINotificationFeedbackGenerator().notificationOccurred(.success)
                case "medium": UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                default: UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
            }
        case "oneSignalLogin", "pushLogin", "setOneSignalExternalId":
            // 웹(자동로그인·세션복원 포함)에서 userId 전달 → OneSignal external_id 매핑
            if let userId = message.body as? String, !userId.isEmpty {
                print("📌 OneSignal.login(\(userId))")
                DispatchQueue.main.async {
                    OneSignal.login(userId)
                    self.schedulePushIdentityRefresh()
                }
            }
        default: break
        }
    }

    // MARK: - 토스트
    private func showToast(_ text: String) {
        let label = UILabel()
        label.text = text
        label.font = .systemFont(ofSize: 14, weight: .medium)
        label.textColor = .white
        label.textAlignment = .center
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false

        let pill = UIView()
        pill.backgroundColor = UIColor.black.withAlphaComponent(0.82)
        pill.layer.cornerRadius = 18
        pill.layer.cornerCurve = .continuous
        pill.alpha = 0
        pill.translatesAutoresizingMaskIntoConstraints = false
        pill.addSubview(label)
        view.addSubview(pill)
        NSLayoutConstraint.activate([
            label.topAnchor.constraint(equalTo: pill.topAnchor, constant: 10),
            label.bottomAnchor.constraint(equalTo: pill.bottomAnchor, constant: -10),
            label.leadingAnchor.constraint(equalTo: pill.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: pill.trailingAnchor, constant: -16),
            pill.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            pill.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -90),
            pill.leadingAnchor.constraint(greaterThanOrEqualTo: view.leadingAnchor, constant: 40),
        ])
        UIView.animate(withDuration: 0.25, animations: { pill.alpha = 1 }) { _ in
            UIView.animate(withDuration: 0.3, delay: 1.8, options: [], animations: { pill.alpha = 0 }) { _ in pill.removeFromSuperview() }
        }
    }

    // MARK: - Native Login Sheet
    private func presentNativeLoginSheet() {
        let host = UIHostingController(rootView: NativeLoginView())
        host.modalPresentationStyle = .overFullScreen   // 앱 위 글래스 바텀시트
        host.view.backgroundColor = .clear
        DispatchQueue.main.async { [weak self] in
            // 슬라이드업/딤 페이드는 NativeLoginView 내부에서 처리 → 표준 전환 끔
            guard let self = self, self.presentedViewController == nil else { return }
            self.present(host, animated: false)
        }
    }

    /// Sheet에서 "나중에 하기" 또는 OAuth 취소 시 보내는 알림 옵저버 — /main 으로.
    /// Sheet 안에서 웹뷰를 찾으면 시트 위 scene 을 집을 수 있어 VC 에서 직접 처리한다.
    func observeGoHomeNotification() {
        NotificationCenter.default.addObserver(
            forName: .goHomeRequested,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            guard let self = self, let url = URL(string: "\(kWebBase)/main") else { return }
            if let presented = self.presentedViewController {
                presented.dismiss(animated: true) { self.webView.load(URLRequest(url: url)) }
            } else {
                self.webView.load(URLRequest(url: url))
            }
        }

        /// 시트에서 '이메일로 로그인' — 시트를 닫고 웹의 이메일 화면(퀵매칭 어법 /email/login)으로. 돌아올 곳은 웹이 기억해 둔 returnTo.
        NotificationCenter.default.addObserver(
            forName: .openWebPathRequested,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self, let path = note.userInfo?["path"] as? String, path.hasPrefix("/") else { return }
            if let presented = self.presentedViewController {
                presented.dismiss(animated: false) { self.navigateWeb(to: path) }
            } else {
                self.navigateWeb(to: path)
            }
        }

        /// Sheet에서 로그인 성공 — JWT를 WebView localStorage에 주입해 로그인 상태로.
        NotificationCenter.default.addObserver(
            forName: .loginCompleted,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self,
                  let info = note.userInfo,
                  let accessToken  = info["accessToken"]  as? String,
                  let refreshToken = info["refreshToken"] as? String,
                  let userJSON     = info["userJSON"]     as? String else { return }
            let js = self.authInjectionScript(
                accessToken: accessToken,
                refreshToken: refreshToken,
                userJSON: userJSON
            )
            let inject = {
                self.webView.evaluateJavaScript(js) { _, err in
                    if let err = err { print("❌ loginCompleted JS 주입 실패:", err) }
                    self.schedulePushIdentityRefresh()
                }
            }
            if let presented = self.presentedViewController {
                presented.dismiss(animated: true) { inject() }
            } else {
                inject()
            }
        }
    }

    // MARK: - Push
    private func observePushIdNotification() {
        NotificationCenter.default.addObserver(
            forName: .didReceivePushId,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let self = self, let pushId = note.object as? String, !pushId.isEmpty else { return }
            self.pendingPushSubscriptionId = pushId
            self.flushPendingPushSubscriptionId()
        }
    }

    private func flushPendingPushSubscriptionId() {
        guard let pushId = pendingPushSubscriptionId, !pushId.isEmpty, webView?.url != nil else { return }
        let safePushId = pushId
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let js = """
        (function() {
          var payload = { playerId: "\(safePushId)", subscriptionId: "\(safePushId)", platform: "iOS" };
          var delivered = false;
          var names = [
            'bubble_fn_savePushId',
            'bubble_fn_saveOneSignalPlayerId',
            'freetifulSavePushId',
            'savePushId',
            'saveOneSignalPlayerId'
          ];
          for (var i = 0; i < names.length; i++) {
            try {
              if (typeof window[names[i]] === 'function') {
                window[names[i]](payload);
                delivered = true;
              }
            } catch (e) {}
          }
          if (!delivered) {
            try {
              localStorage.setItem('freetiful-onesignal-pending', JSON.stringify(payload));
              localStorage.setItem('freetiful-onesignal-pending-platform', 'iOS');
            } catch (e) {}
          }
          try {
            if (typeof window.freetifulFlushOneSignalPlayerId === 'function') {
              window.freetifulFlushOneSignalPlayerId();
            }
          } catch (e) {}
        })();
        """
        webView.evaluateJavaScript(js) { [weak self] _, error in
            if let error = error {
                print("❌ Push ID JS 전달 실패:", error)
                return
            }
            print("📌 URL로 onesignalID 전달: \(pushId)")
            self?.pendingPushSubscriptionId = nil
        }
    }

    private func schedulePushIdentityRefresh() {
        OneSignalManager.shared.deliverCurrentPushId()
        [0.8, 2.0, 4.0].forEach { delay in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                OneSignalManager.shared.deliverCurrentPushId()
            }
        }
    }

    /// 푸시·링크로 열기 — 떠 있는 시트를 닫고 그 화면으로
    private func observePushDeepLinkNotification() {
        NotificationCenter.default.addObserver(
            forName: .pushDeepLinkRequested,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard
                let self = self,
                let path = self.normalizedInternalPath(from: note.object as? String)
            else { return }

            let navigate = {
                if self.webView.url == nil {
                    self.loadInternalPath(path)
                } else {
                    self.navigateWeb(to: path)
                }
            }

            if let presented = self.presentedViewController {
                presented.dismiss(animated: true) { navigate() }
            } else {
                navigate()
            }
        }
    }

    // MARK: - Kakao Login
    private func startKakaoLogin() {
        let handle: (OAuthToken?, Error?) -> Void = { [weak self] token, error in
            if let token = token {
                self?.callAPI(endpoint: "/auth/login/kakao/native", body: ["accessToken": token.accessToken])
            } else {
                print("❌ 카카오 로그인 실패:", error?.localizedDescription ?? "unknown")
            }
        }
        let loginWithKakaoAccount = {
            UserApi.shared.loginWithKakaoAccount(completion: handle)
        }

        if UserApi.isKakaoTalkLoginAvailable() {
            UserApi.shared.loginWithKakaoTalk { token, error in
                if let token = token {
                    handle(token, nil)
                } else {
                    print("⚠️ 카카오톡 로그인 실패, 카카오계정 로그인으로 재시도:", error?.localizedDescription ?? "unknown")
                    loginWithKakaoAccount()
                }
            }
        } else {
            loginWithKakaoAccount()
        }
    }

    // MARK: - Naver Login
    private func startNaverLogin() {
        let naver = NaverThirdPartyLoginConnection.getSharedInstance()
        naver?.delegate = self
        naver?.requestThirdPartyLogin()
    }

    private func fetchNaverToken() {
        guard let accessToken = NaverThirdPartyLoginConnection.getSharedInstance()?.accessToken else { return }
        callAPI(endpoint: "/auth/login/naver/native", body: ["accessToken": accessToken])
    }

    // MARK: - Google Login
    private func startGoogleLogin() {
        guard let rootVC = view.window?.rootViewController else { return }
        GIDSignIn.sharedInstance.signIn(withPresenting: rootVC) { [weak self] result, error in
            guard let user = result?.user, error == nil else {
                print("❌ 구글 로그인 실패:", error?.localizedDescription ?? "unknown"); return
            }
            guard let idToken = user.idToken?.tokenString else {
                print("❌ 구글 idToken 없음"); return
            }
            self?.callAPI(endpoint: "/auth/login/google", body: ["idToken": idToken])
        }
    }

    // MARK: - Apple Login
    private func startAppleLogin() {
        let coordinator = AppleSignInCoordinator { [weak self] result in
            switch result {
            case .success(let (identityToken, fullName)):
                var body: [String: Any] = ["identityToken": identityToken]
                if let name = fullName, !name.isEmpty { body["fullName"] = name }
                self?.callAPI(endpoint: "/auth/login/apple", body: body)
            case .failure(let error):
                print("❌ 애플 로그인 실패:", error)
            }
            self?.appleCoordinator = nil
        }
        appleCoordinator = coordinator
        coordinator.start()
    }

    // MARK: - Logout
    private func socialLogout() {
        OneSignal.logout()
    }

    // MARK: - API 호출 + JWT 주입
    // 프리티풀 API를 호출하고, 응답받은 JWT를 웹앱의 Zustand localStorage에 주입합니다.
    private func callAPI(endpoint: String, body: [String: Any]) {
        guard let url = URL(string: "\(kAPIBase)\(endpoint)") else { return }
        var request = URLRequest(url: url)
        request.timeoutInterval = 15   // 기본 60s 가 로그인 1분 무응답의 원인
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            if let error = error { print("❌ API 실패:", error); return }
            guard
                let data = data,
                let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let tokens = json["tokens"] as? [String: Any],
                let accessToken  = tokens["accessToken"]  as? String,
                let refreshToken = tokens["refreshToken"] as? String,
                let user = json["user"] as? [String: Any],
                let userId = user["id"] as? String
            else {
                print("❌ 응답 파싱 실패:", String(data: data ?? Data(), encoding: .utf8) ?? "")
                return
            }

            let userData = (try? JSONSerialization.data(withJSONObject: user)) ?? Data()
            let userJSON = String(data: userData, encoding: .utf8) ?? "{}"

            // OneSignal에 유저 연결
            DispatchQueue.main.async {
                OneSignal.login(userId)
                self?.schedulePushIdentityRefresh()
            }
            self?.injectJWT(accessToken: accessToken, refreshToken: refreshToken, userJSON: userJSON)
        }.resume()
    }

    private func authInjectionScript(accessToken: String, refreshToken: String, userJSON: String) -> String {
        let safe = { (s: String) in s.replacingOccurrences(of: "\\", with: "\\\\")
                                     .replacingOccurrences(of: "\"", with: "\\\"") }
        return """
        (function() {
          var payload = {
            user: \(userJSON),
            tokens: {
              accessToken: "\(safe(accessToken))",
              refreshToken: "\(safe(refreshToken))"
            }
          };
          var auth = {
            state: {
              user: payload.user,
              accessToken: payload.tokens.accessToken,
              refreshToken: payload.tokens.refreshToken
            },
            version: 0
          };
          localStorage.setItem('prettyful-auth', JSON.stringify(auth));
          localStorage.setItem('userRole', payload.user && payload.user.role ? payload.user.role : 'general');

          var goMain = function() { window.location.href = '\(kWebBase)/main'; };
          try {
            var handler = window.FreetifulAuth && window.FreetifulAuth.completeLogin
              ? window.FreetifulAuth.completeLogin
              : window.freetifulCompleteLogin;
            if (handler) {
              var result = handler(payload);
              if (result && typeof result.catch === 'function') result.catch(goMain);
            } else {
              goMain();
            }
          } catch (e) {
            goMain();
          }
        })();
        """
    }

    /// Zustand의 localStorage 키 `prettyful-auth`에 JWT를 주입하고 /main으로 이동합니다.
    private func injectJWT(accessToken: String, refreshToken: String, userJSON: String) {
        let js = authInjectionScript(
            accessToken: accessToken,
            refreshToken: refreshToken,
            userJSON: userJSON
        )
        DispatchQueue.main.async {
            self.webView?.evaluateJavaScript(js) { _, err in
                if let err = err { print("❌ JS 주입 실패:", err) }
            }
        }
    }
}

// MARK: - Apple Sign In Coordinator
class AppleSignInCoordinator: NSObject,
                               ASAuthorizationControllerDelegate,
                               ASAuthorizationControllerPresentationContextProviding {

    private let completion: (Result<(String, String?), Error>) -> Void

    init(completion: @escaping (Result<(String, String?), Error>) -> Void) {
        self.completion = completion
    }

    private var activeController: ASAuthorizationController?   // 진행 중 강참조 — 중도 해제로 간헐 실패하던 문제 방지
    func start() {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.fullName, .email]
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        controller.presentationContextProvider = self
        activeController = controller
        controller.performRequests()
    }

    func authorizationController(controller: ASAuthorizationController,
                                 didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let cred = authorization.credential as? ASAuthorizationAppleIDCredential,
              let tokenData = cred.identityToken,
              let identityToken = String(data: tokenData, encoding: .utf8) else {
            completion(.failure(NSError(domain: "Apple", code: -1)))
            return
        }
        let fn = cred.fullName?.givenName ?? ""
        let ln = cred.fullName?.familyName ?? ""
        let fullName = [fn, ln].filter { !$0.isEmpty }.joined(separator: " ")
        activeController = nil
        completion(.success((identityToken, fullName.isEmpty ? nil : fullName)))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        activeController = nil
        completion(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        // 시트 전환 중 isKeyWindow 가 잠시 false 일 수 있음 — 분리된 UIWindow() 반환이 간헐 실패(에러 1000) 원인
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.compactMap { $0.keyWindow }.first
            ?? scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
            ?? scenes.flatMap { $0.windows }.first
            ?? ASPresentationAnchor()
    }
}

// MARK: - 파일 받기 → 미리보기(QuickLook)·공유
// 웹 채팅의 파일 받기는 fetch→blob→<a download> 라, WKWebView 가 다운로드로 넘겨줘야 한다(안 받으면 무반응 또는 화면이 파일로 바뀜).
extension ViewController: WKDownloadDelegate, UIDocumentInteractionControllerDelegate {
    func download(_ download: WKDownload,
                  decideDestinationUsing response: URLResponse,
                  suggestedFilename: String,
                  completionHandler: @escaping (URL?) -> Void) {
        // 같은 이름이 있으면 실패하므로 받을 때마다 새 폴더
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("downloads", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let name = suggestedFilename.trimmingCharacters(in: .whitespacesAndNewlines)
        let dest = dir.appendingPathComponent(name.isEmpty ? "download" : name)
        downloadDestinations[ObjectIdentifier(download)] = dest
        completionHandler(dest)
    }

    func downloadDidFinish(_ download: WKDownload) {
        guard let url = downloadDestinations.removeValue(forKey: ObjectIdentifier(download)) else { return }
        DispatchQueue.main.async { self.previewFile(url) }
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        downloadDestinations.removeValue(forKey: ObjectIdentifier(download))
        print("❌ 파일 받기 실패:", error.localizedDescription)
        DispatchQueue.main.async { self.showToast("파일을 받지 못했어요") }
    }

    /// 미리보기(공유·파일에 저장 버튼 포함) — 미리보기가 안 되는 형식이면 공유 시트
    private func previewFile(_ url: URL) {
        let controller = UIDocumentInteractionController(url: url)
        controller.delegate = self
        filePreview = controller
        if !controller.presentPreview(animated: true) {
            filePreview = nil
            let share = UIActivityViewController(activityItems: [url], applicationActivities: nil)
            share.popoverPresentationController?.sourceView = view
            topPresenter().present(share, animated: true)
        }
    }

    func documentInteractionControllerViewControllerForPreview(_ controller: UIDocumentInteractionController) -> UIViewController {
        topPresenter()
    }

    func documentInteractionControllerDidEndPreview(_ controller: UIDocumentInteractionController) {
        filePreview = nil
    }
}

// MARK: - WKUIDelegate: JS alert/confirm/prompt
// 미구현 시 WKWebView 에서 window.confirm() 이 조용히 false 를 반환 → 회원탈퇴 등 confirm 기반 액션이 "무응답"이 됨.
extension ViewController {
    private func presentJSPanel(_ alert: UIAlertController, onFailure: @escaping () -> Void) {
        var top: UIViewController = self
        while let presented = top.presentedViewController, !(presented is UIAlertController) {
            top = presented
        }
        // 이미 알럿이 떠 있으면 중첩 표시 충돌 방지
        guard !(top.presentedViewController is UIAlertController) else { onFailure(); return }
        top.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping () -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "확인", style: .default) { _ in completionHandler() })
        presentJSPanel(alert, onFailure: completionHandler)
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (Bool) -> Void) {
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "확인", style: .default) { _ in completionHandler(true) })
        presentJSPanel(alert) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView,
                 runJavaScriptTextInputPanelWithPrompt prompt: String,
                 defaultText: String?,
                 initiatedByFrame frame: WKFrameInfo,
                 completionHandler: @escaping (String?) -> Void) {
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { $0.text = defaultText }
        alert.addAction(UIAlertAction(title: "취소", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "확인", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text)
        })
        presentJSPanel(alert) { completionHandler(nil) }
    }

    /// 웹 녹음(getUserMedia 마이크 — 채팅 음성 메시지)은 우리 주소에서는 WebKit 의 '"freetiful.com"이(가) 마이크에 접근하려고 합니다' 창 없이 허용.
    /// (261012 사장 '채팅창 내에서 … 음성 전달 실패(아이폰 갤럭시 둘다)') 미구현이면 앱을 켤 때마다 그 창이 다시 뜨고,
    /// 한 번 '허용 안 함'을 누르면 그 화면이 살아 있는 동안 녹음이 계속 거부된다. iOS 마이크 권한(NSMicrophoneUsageDescription) 창은
    /// WebKit 이 처음 한 번 그대로 띄운다. 카메라·다른 사이트는 전과 같이 WebKit 이 묻는다(.prompt).
    /// ※ 위치는 공개 API 가 없어(WKUIDelegate 에 위치 허용 함수 없음) WebKit 기본 창 그대로 — NSLocationWhenInUseUsageDescription 은 pbxproj 에 있다.
    func webView(_ webView: WKWebView,
                 requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo,
                 type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        let isOurPage = origin.protocol.lowercased() == "https" && kWebHosts.contains(origin.host.lowercased())
        decisionHandler(isOurPage && type == .microphone ? .grant : .prompt)
    }
}
