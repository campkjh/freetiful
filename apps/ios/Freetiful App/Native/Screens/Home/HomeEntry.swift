import Observation
import SwiftUI

/// 홈에 들어왔을 때 뜨는 것들의 차례 — 첫 진입 팝업 → 출석 창 → (기기당 한 번) 비즈 안내. 한 번에 하나만 뜬다
@MainActor
@Observable
final class HomeEntry {
    /// 비즈 안내가 떠 있는 동안 퀵매칭 말풍선을 숨긴다
    private(set) var hinting = false

    @ObservationIgnored private var started = false
    @ObservationIgnored private var popupOpen = false
    @ObservationIgnored private var pending: FTMission.Checkin?
    /// 켜져 있는 동안 한 번만
    private static var popupSeen = false
    private static let popup = "signup-5000"

    func begin(screen: FTScreenModel?) {
        guard !started else { return }
        started = true
        let wantsPopup = !Self.popupSeen && FTStore.double("popup.hide.\(Self.popup)") < Date().timeIntervalSince1970
        if wantsPopup {
            popupOpen = true
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                guard await waitForHome(screen) else { popupOpen = false; return }
                showPopup()
            }
        }
        Task {
            guard let checkin = await FTMission.homeCheckin() else { return }
            if popupOpen { pending = checkin; return }
            try? await Task.sleep(for: .milliseconds(600))
            guard await waitForHome(screen) else { return }
            FTMission.show(checkin)
        }
        Task { await waitForHint(screen) }
    }

    /// 홈이 맨 앞에 보일 때까지 — 알림을 눌러 다른 화면으로 바로 들어온 사람을 창이 덮지 않게(5분 안에 홈으로 안 오면 그만)
    private func waitForHome(_ screen: FTScreenModel?) async -> Bool {
        for _ in 0..<1200 {
            if Self.isFront(screen) { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }
    private static func isFront(_ screen: FTScreenModel?) -> Bool {
        guard let root = FTNav.shared.root else { return false }
        return root.presentedViewController == nil && root.main.viewControllers.count == 1 && root.tabs.selected == "home"
            && screen?.isVisible == true && UIApplication.shared.applicationState == .active
    }

    private func showPopup() {
        let ok = FTOverlay.present { close in
            HomePopup(loggedIn: FTSession.shared.isLoggedIn) { [weak self] choice in
                Self.popupSeen = true
                if choice == .never { FTStore.set("popup.hide.\(Self.popup)", Date().timeIntervalSince1970 + 86400 * 365) }
                close {
                    self?.popupOpen = false
                    if choice == .go {
                        self?.pending = nil
                        FTSession.shared.isLoggedIn ? FTNav.shared.push("/my/invite") : FTNav.shared.presentLogin()
                    } else if let next = self?.pending {
                        self?.pending = nil
                        Task {
                            try? await Task.sleep(for: .milliseconds(420))
                            FTMission.show(next)
                        }
                    }
                }
            }
        }
        if !ok { popupOpen = false }
    }

    /// 다른 창이 다 닫히고 1.2초 조용할 때 한 번 — 홈 왼쪽에 비즈가 있다는 안내
    private func waitForHint(_ screen: FTScreenModel?) async {
        let key = "home.bizHint.v1"
        guard !FTStore.bool(key) else { return }
        var quiet = 0
        for _ in 0..<600 {
            try? await Task.sleep(for: .milliseconds(200))
            let free = Self.isFront(screen) && !popupOpen && pending == nil && !FTLayout.shared.isWide && !HomeStore.shared.isTouching
            quiet = free ? quiet + 1 : 0
            guard quiet >= 6 else { continue }
            FTStore.set(key, true)
            hinting = true
            HomeBizHintController.show { [weak self] in withAnimation(.easeOut(duration: 0.4)) { self?.hinting = false } }
            return
        }
    }
}

// MARK: - 첫 진입 팝업 — 웹 HomePromoPopup(모서리 5 카드 + 아래 붙은 파란 띠 단추, 카드 밖에 '다시 보지 않기' · '닫기')

struct HomePopup: View {
    enum Choice { case go, never, close }
    let loggedIn: Bool
    let onDone: (Choice) -> Void
    @State private var dim = false
    @State private var card = false
    @State private var still = false
    @State private var band = false
    @State private var pills = false
    @State private var out = false
    private let ratio: CGFloat = 887 / 1774

    var body: some View {
        GeometryReader { box in
            let height = box.size.height + box.safeAreaInsets.top + box.safeAreaInsets.bottom
            // 카드 아래 단추 두 개가 탭바에 걸치지 않게 — 가운데 놓이니 탭바 자리를 위아래로 같이 뺀다(기둥이 있는 넓은 화면은 탭바가 없다)
            let bar: CGFloat = FTLayout.shared.isWide ? 48 : box.safeAreaInsets.bottom > 0 ? 90 : 78
            let width = min(box.size.width * 0.78, 320, max(150, (height - 114 - bar * 2) * ratio))
            ZStack {
                Color.black.opacity(dim && !out ? 0.58 : 0).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { leave(.close) }
                VStack(spacing: 14) {
                    Button { FTHaptic.tap(); leave(.go) } label: {
                        VStack(spacing: 0) {
                            Color(ft: 0x0B1330).aspectRatio(ratio, contentMode: .fit)
                                .overlay(alignment: .top) { Image("web-popups-signup-5000").resizable().scaledToFill().scaleEffect(still ? 1 : 1.12) }
                                .clipped()
                            HStack(spacing: 3) {
                                Text(loggedIn ? "친구 초대하러 가기" : "가입하고 5,000원 받기").ft(17, .semibold, .white, ls: -0.2)
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                            }
                            .frame(maxWidth: .infinity).frame(height: 56).background(Color.ftBlue)
                            .offset(y: band ? 0 : 56).clipped()
                        }
                        .background(Color(ft: 0x0B1330))
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .shadow(color: .black.opacity(0.35), radius: 30, y: 24)
                    }
                    .buttonStyle(FTPress(scale: 0.985))
                    .accessibilityLabel("가입만 하면 5,000원 입금")
                    .scaleEffect(out ? 0.96 : card ? 1 : 0.9)
                    .offset(y: out ? 18 : card ? 0 : 46)
                    .opacity(card && !out ? 1 : 0)
                    HStack {
                        pill("다시 보지 않기", 0) { leave(.never) }
                        Spacer(minLength: 8)
                        pill("닫기", 0.06) { leave(.close) }
                    }
                }
                .frame(width: width)
                .offset(y: (box.safeAreaInsets.bottom - box.safeAreaInsets.top) / 2) // 안전 영역이 아니라 화면 한가운데
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityAddTraits(.isModal)
        .onAppear {
            withAnimation(.ftOut(0.36)) { dim = true }
            withAnimation(.interpolatingSpring(mass: 0.9, stiffness: 250, damping: 24).delay(0.06)) { card = true }
            withAnimation(.ftOut(1.4)) { still = true }
            withAnimation(.ftOut(0.5).delay(0.32)) { band = true }
            withAnimation(.ftOut(0.42).delay(0.44)) { pills = true }
        }
    }

    private func pill(_ title: String, _ delay: Double, _ action: @escaping () -> Void) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            Text(title).ft(15, .semibold, .white.opacity(0.95), ls: -0.2).padding(.horizontal, 16).frame(height: 44)
                .ftPhotoGlass(Color.black.opacity(0.45), in: Capsule())
        }
        .buttonStyle(FTPress())
        .opacity(pills && !out ? 1 : 0).offset(y: pills ? 0 : 12)
        .animation(.ftOut(0.42).delay(delay), value: pills)
    }

    private func leave(_ choice: Choice) {
        guard !out else { return }
        withAnimation(.easeIn(duration: 0.24)) { out = true }
        Task {
            try? await Task.sleep(for: .milliseconds(260))
            onDone(choice)
        }
    }
}
