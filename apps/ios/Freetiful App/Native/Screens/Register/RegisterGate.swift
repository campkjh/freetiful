import SwiftUI
import UIKit

/// 파트너스 신청 입구 — 웹 pro-register/layout.tsx. 승인된 비밀번호를 눌러야 신청 단계가 열리고,
/// 한 번 맞히면 앱을 껐다 켤 때까지 다시 묻지 않는다
struct RegisterGate<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var open = RegisterPad.passed

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            if open { content() } else { RegisterPad { open = true } }
        }
    }
}

/// 숫자판 — 숫자는 열 때마다 · 틀릴 때마다 섞이고, 점은 자릿수만(최소 6) 보인다
struct RegisterPad: View {
    static var passed = false
    private static let password = "1234"
    private static let mail = "freetiful2025@gmail.com"
    private static let most = 12
    private static func shuffled() -> [String] { (0...9).map(String.init).shuffled() }

    let onPass: () -> Void
    @Environment(\.ftNav) private var nav
    @Environment(\.accessibilityReduceMotion) private var still
    @FocusState private var typing: Bool
    @State private var keys = RegisterPad.shuffled()
    @State private var entry = ""
    @State private var wrong = false
    @State private var shakes = 0
    @State private var leaving = false
    @State private var shown = false

    var body: some View {
        GeometryReader { box in
            // 세로가 짧은 화면(접은 듀오 · 작은 폰)은 안내 칸이 들어가게 판을 줄인다
            let tight = box.size.height + box.safeAreaInsets.top + box.safeAreaInsets.bottom <= 760
            ScrollView {
                pad(tight)
                    .frame(width: min(340, box.size.width - 32))
                    .keyframeAnimator(initialValue: CGFloat(0), trigger: still ? 0 : shakes) { view, x in view.offset(x: x) } keyframes: { _ in
                        KeyframeTrack { for x in [-2, 4, -7, 7, -7, 7, -7, 4, -2, 0] as [CGFloat] { LinearKeyframe(x, duration: 0.04) } }
                    }
                    .opacity(shown || still ? 1 : 0)
                    .offset(y: shown || still ? 0 : 14)
                    .frame(maxWidth: .infinity, minHeight: box.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .opacity(leaving ? 0 : 1)
        .scaleEffect(leaving && !still ? 0.98 : 1)
        .ftBar("", style: FTLayout.shared.hasRail ? .hidden : .clear)
        .focusable()
        .focusEffectDisabled()
        .focused($typing)
        .onKeyPress(phases: .down) { hit in
            switch hit.key {
            case .escape: nav.pop()
            case .return: submit()
            case .delete, .deleteForward: back()
            default:
                guard hit.modifiers.isEmpty || hit.modifiers == .numericPad, let c = hit.characters.first else { return .ignored }
                if c == "\u{7F}" || c == "\u{8}" { back() } else if c.isASCII, c.isNumber { press(String(c)) } else { return .ignored }
            }
            return .handled
        }
        .onAppear {
            withAnimation(.ftSlide(0.32)) { shown = true }
            typing = true
        }
    }

    private func pad(_ tight: Bool) -> some View {
        VStack(spacing: 0) {
            Text("파트너스 신청").ft(13, .semibold, .ftBlue)
            Text("비밀번호를 눌러주세요").ft(20, .bold, .ftInk, ls: -0.4).padding(.top, 8).accessibilityAddTraits(.isHeader)
            Text("승인된 비밀번호를 입력하면 신청을 시작할 수 있어요").ft(14, .regular, .ftHint, lh: 1.5).multilineTextAlignment(.center).padding(.top, 8)
            VStack(spacing: 2) {
                Text("파트너스 등록을 희망하시는 분께서는 아래 이메일로 프로필을 보내주시기 바랍니다.")
                Button(action: write) {
                    Text("📩 \(Self.mail)").ft(15, .semibold, .ftBlue).padding(.horizontal, 4).padding(.vertical, 6).contentShape(Rectangle())
                }
                .buttonStyle(FTPress(scale: 0.97))
                .accessibilityLabel("\(Self.mail) 로 메일 쓰기")
                Text("프로필 검토 후 개별 회신을 통해 파트너스 등록에 필요한 비밀번호를 안내해 드립니다.")
            }
            .ft(13, .regular, .ftInk3, lh: 1.55)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, tight ? 14 : 16).padding(.vertical, tight ? 11 : 14)
            .frame(maxWidth: .infinity)
            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, tight ? 14 : 18)

            FTFlow(gap: 15, lineGap: 8, centered: true) {
                ForEach(0..<max(6, entry.count), id: \.self) { i in RegisterDot(on: i < entry.count, wrong: wrong, passing: leaving) }
            }
            .padding(.top, tight ? 20 : 30)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(entry.isEmpty ? "입력 없음" : "\(entry.count)자 입력됨")
            .accessibilityAddTraits(.updatesFrequently)
            if wrong { Text("비밀번호가 일치하지 않아요").ft(13, .semibold, .ftRed).padding(.top, tight ? 12 : 18).transition(.opacity) }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 3), spacing: 0) {
                ForEach(keys.prefix(9), id: \.self) { digit(tight, $0) }
                key(tight, enabled: !entry.isEmpty && !leaving, action: submit) { Text("확인").ft(16, .bold, entry.isEmpty ? .ftMute : .ftBlue) }
                digit(tight, keys[9])
                key(tight, action: back) { Image(systemName: "delete.left").font(.system(size: 22, weight: .light)).foregroundStyle(Color.ftInk3) }.accessibilityLabel("지우기")
            }
            .padding(.top, tight ? 18 : 34)
            Text("키보드로도 입력할 수 있어요 · Enter 확인").ft(12, .medium, .ftHint, lh: 1.5).padding(.top, tight ? 8 : 16)
        }
        .padding(.vertical, 12)
    }

    private func digit(_ tight: Bool, _ n: String) -> some View {
        key(tight, action: { press(n) }) { Text(n).font(.ft(26)).foregroundStyle(Color.ftInk) }
    }
    private func key<Label: View>(_ tight: Bool, enabled: Bool = true, action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button(action: action) { label().frame(maxWidth: .infinity).frame(height: tight ? 52 : 62).contentShape(Rectangle()) }
            .buttonStyle(KeyPress())
            .disabled(!enabled)
    }
    private struct KeyPress: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .background(configuration.isPressed ? Color(ft: 0x191F28, 0.07) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .animation(.easeOut(duration: configuration.isPressed ? 0.02 : 0.22), value: configuration.isPressed)
        }
    }

    // MARK: 누르기

    private func calm() { if wrong { withAnimation(.easeOut(duration: 0.15)) { wrong = false } } }
    private func press(_ n: String) {
        guard !leaving else { return }
        FTHaptic.tap()
        calm()
        if entry.count < Self.most { entry += n }
    }
    private func back() {
        guard !leaving else { return }
        FTHaptic.tap()
        calm()
        entry = String(entry.dropLast())
    }
    private func submit() {
        guard !entry.isEmpty, !leaving else { return }
        guard entry == Self.password else {
            FTHaptic.error()
            withAnimation(.easeOut(duration: 0.15)) { wrong = true; entry = "" }
            keys = Self.shuffled()
            shakes += 1
            UIAccessibility.post(notification: .announcement, argument: "비밀번호가 일치하지 않아요")
            return
        }
        FTHaptic.success()
        Self.passed = true
        typing = false
        withAnimation(.timingCurve(0.4, 0, 1, 1, duration: 0.26)) { leaving = true }
        Task { try? await Task.sleep(for: .milliseconds(270)); onPass() }
    }

    /// 메일 앱으로 — 메일 앱이 없는 기기면 주소를 복사한다
    private func write() {
        FTHaptic.tap()
        guard let url = URL(string: "mailto:" + Self.mail) else { return }
        UIApplication.shared.open(url) { ok in
            guard !ok else { return }
            UIPasteboard.general.string = Self.mail
            FTToast.show("이메일 주소를 복사했어요")
        }
    }
}

/// 자릿수 점 — 채워질 때 톡, 틀리면 모두 빨강, 맞으면 깜빡인다
private struct RegisterDot: View {
    let on: Bool
    let wrong: Bool
    let passing: Bool
    @State private var scale: CGFloat = 1
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        Circle().fill(wrong ? Color.ftRed : on ? .ftBlue : .ftDash)
            .frame(width: 13, height: 13)
            .scaleEffect(scale)
            .opacity(dim ? 0.35 : 1)
            .animation(.easeOut(duration: 0.12), value: on)
            .onChange(of: on) { _, now in
                guard now, !still else { return }
                scale = 0.5
                withAnimation(.spring(response: 0.2, dampingFraction: 0.45)) { scale = 1 }
            }
            .onChange(of: passing) { _, now in
                if now, on, !still { withAnimation(.easeInOut(duration: 0.45).repeatForever(autoreverses: true)) { dim = true } }
            }
    }
}
