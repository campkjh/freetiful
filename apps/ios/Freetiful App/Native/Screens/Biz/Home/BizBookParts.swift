import SwiftUI

// 예약 장면 조각(웹 SceneBook.parts.tsx) — 폰 틀 · 결제 시트(토글 · 밀어서 결제 · 점 셋) · 완료 알림

/// 1440×900 기준 무대를 화면에 맞춘 배율. 보이는 내용이 가운데 1100 안에 있어 폭은 그만큼만 잰다(펼친 듀오에서 너무 작아지지 않게)
enum BizDesk {
    static func k(_ box: BizBox) -> CGFloat { BZ.clamp(min(box.w / 1100, box.h / 900), 0.6, 1.35) }
}

/// 은빛 테 + 검은 베젤 폰(350×762) — 화면 326×738
struct BizDeskPhone<Screen: View>: View {
    @ViewBuilder let screen: () -> Screen
    private static var rim: LinearGradient {
        let line = BZ.css(150, 350, 762)
        return LinearGradient(stops: [.init(color: Color(ft: 0xECEEF1), location: 0), .init(color: Color(ft: 0xA7AAB0), location: 0.22), .init(color: Color(ft: 0xE2E4E7), location: 0.48), .init(color: Color(ft: 0x8F9298), location: 0.74), .init(color: Color(ft: 0xD6D8DB), location: 1)], startPoint: line.0, endPoint: line.1)
    }
    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 60, style: .circular).fill(Self.rim).shadow(color: .black.opacity(0.06), radius: 1, y: 1)
            RoundedRectangle(cornerRadius: 57, style: .circular).fill(Color(ft: 0x0C0D0F)).padding(3)
            screen().frame(width: 326, height: 738).background(.white).clipShape(.rect(cornerRadius: 48, style: .circular)).offset(x: 12, y: 12)
        }
        .frame(width: 350, height: 762, alignment: .topLeading)
    }
}

/// 결제가 진행되는 한 순간 — 스크롤(px)로 셈한다. done = 멈춘 그림(토글 켜짐 · 체크 파랑)
struct BizPay {
    var dim: CGFloat = 1, check: CGFloat = 1, toggle: CGFloat = 1, knob: CGFloat = 5, label: CGFloat = 0, press: CGFloat = 0, fade: CGFloat = 0
    var dots: [CGFloat] = [0, 0, 0]
    static let done = BizPay()

    private static let cDim = BZ.bezier(0.57, 0.01, 0, 0.61), cCheck = BZ.bezier(0.76, -0.06, 0.06, 0.53), cToggle = BZ.bezier(0.53, 0.01, 0, 0.65)
    private static let cSlide = BZ.bezier(0.69, -0.05, 0.02, 0.57), cRelease = BZ.bezier(0.3, 0, 0.2, 1), cFade = BZ.bezier(0.59, 0, 0, 0.61), cPulse = BZ.bezier(0.45, 0, 0.2, 1)
    static func dim(_ rel: CGFloat) -> CGFloat { cDim(BZ.seg(rel, 803, 1229)) }

    static func at(_ rel: CGFloat) -> BizPay {
        BizPay(dim: dim(rel),
               check: cCheck(BZ.seg(rel, 1120, 1836)),
               toggle: cToggle(BZ.seg(rel, 1662, 2278)),
               knob: 5 + 209 * cSlide(BZ.seg(rel, 2003, 2695)),
               label: cSlide(BZ.seg(rel, 2064, 2704)),
               press: rel < 2504 ? cSlide(BZ.seg(rel, 2064, 2504)) : 1 - cRelease(BZ.seg(rel, 2504, 3154)),
               fade: cFade(BZ.seg(rel, 2379, 3007)),
               dots: [0, 100, 200].map { rel < 2704 + $0 ? cPulse(BZ.seg(rel, 2379 + $0, 2704 + $0)) : 1 - cPulse(BZ.seg(rel, 2704 + $0, 3029 + $0)) })
    }
}

private struct PayScrub: ViewModifier {
    let track: BizTrack?, pose: (BizPay) -> BizPose
    func body(content: Content) -> some View { content.bizPose(pose(track.map { BizPay.at($0.rel) } ?? .done)) }
}
private extension View {
    func pay(_ track: BizTrack?, _ pose: @escaping (BizPay) -> BizPose) -> some View { modifier(PayScrub(track: track, pose: pose)) }
}

/// 결제 시트(딤 + 아래 붙은 시트) — 326×738 화면 기준. track 이 없으면 멈춘 그림
struct BizCheckoutSheet: View {
    var track: BizTrack?
    var load: Bool?
    private static let gray = Color(ft: 0x8F959E), ink = Color(ft: 0x1C1F25)

    var body: some View {
        ZStack(alignment: .bottom) {
            BizPicture(name: BizCopy.Book.Screens.checkout, side: 738, anchor: .top, load: load).blur(radius: 5)
            Color.black.opacity(0.3)
            VStack(spacing: 17) {
                RoundedRectangle(cornerRadius: 2).fill(Color(ft: 0x001B37, 0.1)).frame(width: 53, height: 4)
                VStack(alignment: .leading, spacing: 0) {
                    Text("₩550,000").ft(32, .bold, Self.ink, lh: 1.3, ls: -0.64)
                    Text(BizCopy.Intro.ChatQuoteCard.sub.now).ft(14, .regular, Self.gray, lh: 1.4, ls: -0.14).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 11).padding(.trailing, 4)
                VStack(spacing: 0) { safe; toggle }
                    .padding(EdgeInsets(top: 9, leading: 20, bottom: 11, trailing: 11))
                    .frame(width: 294, height: 148).background(.white.opacity(0.7), in: .rect(cornerRadius: 27, style: .circular))
                slider
            }
            .padding(.vertical, 13).padding(.horizontal, 16)
            .frame(width: 326, height: 348, alignment: .top)
            .background(Color(ft: 0xF2F4F7), in: .rect(topLeadingRadius: 31, topTrailingRadius: 31, style: .circular))
        }
        .frame(width: 326, height: 738).clipped()
        .pay(track) { BizPose(opacity: $0.dim) }
    }

    private func row(_ icon: some View, _ top: String, _ title: String, _ end: some View) -> some View {
        HStack(spacing: 0) {
            icon.frame(width: 37, height: 37).background(Color(ft: 0x1A7AF9, 0.09), in: .rect(cornerRadius: 12, style: .circular))
            VStack(alignment: .leading, spacing: 0) {
                Text(top).ft(13, .regular, Self.gray, lh: 1.4, ls: -0.16).lineLimit(1)
                Text(title).ft(17, .semibold, Self.ink, lh: 1.4, ls: -0.17).lineLimit(1)
            }
            .padding(.leading, 15).frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .padding(.trailing, 13).frame(height: 64)
    }
    private var safe: some View {
        let check = "m5.5 11.4 3.6 3.6 7.4-7.6"
        return row(ZStack {
            BizGlyph(d: "M10 2.2 16.2 4.6v4.7c0 4-2.6 7-6.2 8.5-3.6-1.5-6.2-4.5-6.2-8.5V4.6L10 2.2Z", box: 20, size: 20, color: .ftBlue)
            BizGlyph(d: "m7.2 9.9 2 2 3.8-4", box: 20, size: 20, line: 1.6)
        }, BizCopy.Intro.chatHostName.now, BizCopy.Moments.tiles[0].now, ZStack {
            BizGlyph(d: check, box: 22, size: 22, color: Color(ft: 0x001B37, 0.15), line: 2.2)
            BizGlyph(d: check, box: 22, size: 22, color: .ftBlue, line: 2.2).pay(track) { BizPose(opacity: $0.check) }
        }.frame(width: 24, height: 24))
    }
    private var toggle: some View {
        row(ZStack {
            RoundedRectangle(cornerRadius: 2.6).fill(Color.ftBlue).frame(width: 12, height: 15)
            BizGlyph(d: "M7 7h6M7 10h6M7 13h3.6", box: 20, size: 20, line: 1.5)
        }.frame(width: 20, height: 20), BizCopy.Moments.tiles[2].now, BizCopy.Moments.tiles[3].now, ZStack(alignment: .leading) {
            Capsule().fill(Color(ft: 0x001B37, 0.1))
            Capsule().fill(Color.ftBlue).pay(track) { BizPose(opacity: $0.toggle) }
            Circle().fill(.white).shadow(color: .black.opacity(0.1), radius: 2, y: 2).frame(width: 26, height: 26).padding(.leading, 3).pay(track) { BizPose(x: 20 * $0.toggle) }
        }.frame(width: 52, height: 32))
    }
    private var slider: some View {
        ZStack(alignment: .topLeading) {
            Color.ftBlue
            Color(ft: 0x1B64DA).pay(track) { BizPose(opacity: 0.82 * $0.press) }
            Text(BizCopy.Book.slideLabel.now).ft(16, .semibold, .white, lh: 1.6, ls: -0.32).lineLimit(1).padding(.horizontal, 80).frame(width: 294, height: 60)
                .pay(track) { BizPose(scale: 1 - 0.1 * $0.label, opacity: 1 - $0.label) }
            EllipticalGradient(colors: [.white.opacity(0.42), .white.opacity(0)], center: .center).frame(width: 213, height: 188).offset(x: -66.5, y: -64)
                .pay(track) { BizPose(x: $0.knob, opacity: 1 - $0.fade) }
            BizGlyph(d: "m10 7 5 5-5 5", box: 24, size: 24, color: .ftBlue, line: 2.2).frame(width: 70, height: 50).background(.white, in: .capsule).offset(y: 5)
                .pay(track) { BizPose(x: $0.knob, opacity: 1 - $0.fade) }
            HStack(spacing: 7) {
                ForEach(0..<3, id: \.self) { i in
                    Circle().fill(.white).frame(width: 8, height: 8).pay(track) { BizPose(scale: 0.8 + 0.2 * $0.dots[i], opacity: 0.2 + 0.8 * $0.dots[i]) }
                }
            }
            .frame(width: 294, height: 60).pay(track) { BizPose(opacity: $0.fade) }
        }
        // 빛 번짐이 칸보다 커서 왼쪽 위에 맞추지 않으면 손잡이가 칸 밖으로 밀린다
        .frame(width: 294, height: 60, alignment: .topLeading).clipShape(.capsule)
        .pay(track) { BizPose(scale: 1 - 0.082 * $0.press) }
    }
}

/// 완료 알림 카드
struct BizDoneToast: View {
    var body: some View {
        HStack(spacing: 10) {
            BizGlyph(d: "m3 7.3 2.6 2.6L11 4.4", line: 2).frame(width: 28, height: 28).background(Color.ftBlue, in: .circle)
            Text(BizCopy.Book.done.now).ft(16, .bold, Color(ft: 0x1C1F25), lh: 1.375, ls: -0.32).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 14, leading: 14, bottom: 14, trailing: 18))
        .background { RoundedRectangle(cornerRadius: 22, style: .circular).fill(.white).shadow(color: Color(ft: 0x031F3F, 0.16), radius: 14, y: 8).shadow(color: Color(ft: 0x031F3F, 0.06), radius: 1.5, y: 1) }
    }
}
