import SwiftUI

/// ⑥ 이용 순서 — 사진 덱 · 지도 · 작은 문의 시트 · 연락 카드가 좌우에서 번갈아 들어온다
struct PartnerSteps: View {
    let partner: PartnerView
    let spot: PartnerDetailStore.Spot
    let width: CGFloat
    let open: () -> Void
    let onAsk: () -> Void
    let onLocate: () -> Void

    var body: some View {
        let f = partner.facts, located = partner.hasPlace
        VStack(spacing: 0) {
            PartnerHead(eyebrow: "How it works", lead: located ? "사진으로 둘러보고, 위치를 보고, 문의만 남기면 돼요" : "사진으로 둘러보고, 문의만 남기면 돼요") { Text("\(f.short) 준비,\n이렇게 하면 돼요") }
            VStack(spacing: 14) {
                row("사진으로 먼저 둘러보기", f.photoCount > 1 ? "\(f.photoCount)장의 사진을 넘겨 보며 분위기를 먼저 살펴보세요." : "대표 사진으로 분위기를 먼저 살펴보세요.", link: "사진 크게 보기", open) {
                    PartnerAlive { alive in
                        Button { FTHaptic.tap(); open() } label: { PartnerDeck(images: Array(partner.images.prefix(6)), playing: alive) }.buttonStyle(.plain).accessibilityLabel("사진 크게 보기")
                    }
                }
                .partnerRise(.left)
                if located {
                    row("위치 보고 길찾기", "\(f.region.isEmpty ? "" : "\(f.region)에 있어요. ")네이버 지도에서 위치를 확인하고 길찾기까지 할 수 있어요.", link: "위치 보기", onLocate) { map }
                        .partnerRise(.right)
                }
                row("궁금한 점 문의 남기기", "견적 · 방문 상담 · 일정 확인 중 궁금한 것을 고르고 희망 시기를 남겨 주세요.", link: "문의하기", onAsk) {
                    PartnerAlive { MiniSheet(name: f.short, playing: $0) }
                }
                .partnerRise(located ? .left : .right)
                row("매니저에게 연락받기", "프리티풀 매니저가 업체와 함께 확인하고, 남겨 주신 연락처로 안내드려요.") { PartnerAlive { Notes(playing: $0) } }
                    .partnerRise(located ? .right : .left)
            }
            .padding(.top, 28)
        }
        .padding(.horizontal, 20).padding(.vertical, 64)
        .background { Color(ft: 0xF4F6F9).partnerUnderRail() }
    }

    @ViewBuilder private var map: some View {
        let place = PartnerPlace(partner, spot)
        if place.point != nil {
            PartnerMapCard(place: place, chip: "길찾기", url: place.route, label: "네이버 지도로 길찾기")
        } else { PartnerAlive { PartnerSketchMap(name: partner.facts.short, playing: $0) } }
    }

    private func row<Art: View>(_ title: String, _ text: String, link: String? = nil, _ action: @escaping () -> Void = {}, @ViewBuilder art: () -> Art) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            art().frame(maxWidth: .infinity).frame(height: 200)
                .background(LinearGradient(colors: [Color(ft: 0xEAF1FF), Color(ft: 0xF3F0FF)], startPoint: UnitPoint(x: 0.3, y: 0), endPoint: UnitPoint(x: 0.7, y: 1)))
                .clipped()
            VStack(alignment: .leading, spacing: 0) {
                Text(title).ft(19, .bold, .ftInk, lh: 1.42, ls: -0.45)
                Text(text).ft(14.5, .regular, .ftSub, lh: 1.62, ls: -0.2).padding(.top, 6)
                if let link { PartnerLink(title: link, action: action).padding(.top, 12) }
            }
            .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(.white)
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    // MARK: 그림

    /// 작은 문의 시트 — '문의 보내기'가 3.2초마다 눌린다
    private struct MiniSheet: View {
        let name: String
        let playing: Bool
        private struct Touch { var press = 1.0; var show = 0.0; var size = 1.4; var away = 14.0 }
        var body: some View {
            VStack(alignment: .leading, spacing: 0) {
                Capsule().fill(Color.ftLine).frame(width: 32, height: 4).frame(maxWidth: .infinity).padding(.bottom, 10)
                Text("\(name)에 문의하기").ft(14, .bold, .ftInk, ls: -0.3).lineLimit(1)
                HStack(spacing: 5) {
                    ForEach(["견적 문의", "방문 상담", "일정 확인"], id: \.self) { chip in
                        let on = chip == "견적 문의"
                        Text(chip).ft(11.5, .semibold, on ? .ftBlue : .ftInk3, ls: -0.2).lineLimit(1).fixedSize().padding(.horizontal, 9).frame(height: 26)
                            .background(on ? Color.ftBlueSoft : .ftFill, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
                .padding(.top, 9)
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.ftFill).frame(height: 30).padding(.top, 8)
                button.padding(.top, 10)
            }
            .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 26)
            .frame(width: 250)
            .background {
                UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous).fill(.white).shadow(color: Color(ft: 0x1E2864, 0.14), radius: 12, y: -4)
            }
            .frame(maxHeight: .infinity, alignment: .bottom).offset(y: 10)
            .accessibilityHidden(true)
        }
        private var button: some View {
            Text("문의 보내기").ft(12.5, .bold, .white, ls: -0.2).frame(maxWidth: .infinity).frame(height: 36)
                .background(Color.ftBlue, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                .keyframeAnimator(initialValue: Touch(), repeating: playing) { view, t in
                    view.overlay {
                        Circle().fill(.white.opacity(0.55)).overlay(Circle().strokeBorder(.white, lineWidth: 2)).frame(width: 22, height: 22)
                            .scaleEffect(t.size).opacity(t.show).offset(x: 48 + t.away, y: 12 + t.away)
                    }
                    .scaleEffect(t.press)
                } keyframes: { _ in
                    KeyframeTrack(\.press) { LinearKeyframe(1, duration: 1.98); CubicKeyframe(0.95, duration: 0.26); CubicKeyframe(1, duration: 0.26); LinearKeyframe(1, duration: 0.7) }
                    KeyframeTrack(\.show) { LinearKeyframe(0, duration: 1.6); LinearKeyframe(1, duration: 0.38); LinearKeyframe(1, duration: 0.26); LinearKeyframe(0, duration: 0.38); LinearKeyframe(0, duration: 0.58) }
                    KeyframeTrack(\.size) { LinearKeyframe(1.4, duration: 1.6); CubicKeyframe(1, duration: 0.38); CubicKeyframe(0.8, duration: 0.26); CubicKeyframe(1, duration: 0.38); LinearKeyframe(1, duration: 0.58) }
                    KeyframeTrack(\.away) { LinearKeyframe(14, duration: 1.6); CubicKeyframe(0, duration: 0.38); LinearKeyframe(0, duration: 1.22) }
                }
        }
    }

    /// 보냈어요 → 매니저가 연락드려요(위 장이 5초마다 다시 내려온다)
    private struct Notes: View {
        let playing: Bool
        private struct Pose { var opacity = 1.0; var y = 0.0; var scale = 1.0 }
        var body: some View {
            VStack(spacing: 4) {
                note("tm-TossCheck", "문의를 보냈어요", "프리티풀 매니저가 확인하고 연락드려요")
                    .keyframeAnimator(initialValue: Pose(), repeating: playing) { view, p in view.scaleEffect(p.scale).opacity(p.opacity).offset(y: p.y) } keyframes: { _ in
                        KeyframeTrack(\.opacity) { MoveKeyframe(0); CubicKeyframe(1, duration: 0.5); LinearKeyframe(1, duration: 3.8); CubicKeyframe(0, duration: 0.7) }
                        KeyframeTrack(\.y) { MoveKeyframe(-16); CubicKeyframe(0, duration: 0.5); LinearKeyframe(0, duration: 3.8); CubicKeyframe(-6, duration: 0.7) }
                        KeyframeTrack(\.scale) { MoveKeyframe(0.96); CubicKeyframe(1, duration: 0.5); LinearKeyframe(1, duration: 4.5) }
                    }
                note("ic-Phone", "프리티풀 매니저", "남겨 주신 연락처로 연락드려요").scaleEffect(0.94).opacity(0.6)
            }
            .frame(width: 270)
            .accessibilityHidden(true)
        }
        private func note(_ icon: String, _ title: String, _ text: String) -> some View {
            HStack(alignment: .top, spacing: 10) {
                FTIcon(icon, 18, .white)
                    .frame(width: 32, height: 32).background(PartnerInk.gradient, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).ft(12.5, .bold, .ftInk, ls: -0.2)
                    Text(text).ft(12.5, .regular, .ftInk3, lh: 1.45, ls: -0.2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 13).padding(.vertical, 12)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.88)).shadow(color: Color(ft: 0x1E2864, 0.14), radius: 10, y: 8)
            }
        }
    }
}
