import SwiftUI

/// 업체 자리 — 저장된 좌표나 주소로 찾은 좌표, 그리고 바깥 지도로 여는 주소들
struct PartnerPlace {
    let name: String
    let point: FTPlace?
    private let search: String
    private let kakaoPlace: String?

    init(_ partner: PartnerView, _ spot: PartnerDetailStore.Spot) {
        name = partner.name; search = partner.searchName; kakaoPlace = partner.kakaoPlace
        if case .at(let lat, let lng) = spot { point = FTPlace(name: partner.name, address: partner.address, lat: lat, lng: lng) } else { point = nil }
    }

    /// 네이버 장소 화면(리뷰 · 사진 · 전화) — '성동구 브랜미' 처럼 찾는다
    var naver: String { FTPlace(name: search).naverURL }
    /// 네이버 지도 그 자리 핀(좌표가 없으면 장소 검색)
    var pin: String { point?.naverURL ?? naver }
    /// 네이버 길찾기(좌표가 없으면 장소 화면에서)
    var route: String { point?.routeURL ?? naver }
    var kakao: String {
        if let kakaoPlace { return kakaoPlace }
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        guard let point, let lat = point.lat, let lng = point.lng else { return "https://map.kakao.com/link/search/\(enc(name))" }
        return "https://map.kakao.com/link/map/\(enc(name.ftSwap("[,\\n\\r]+", " ", all: true))),\(lat),\(lng)"
    }
    /// 핀 이름 — 괄호 설명은 빼고, 16자가 넘으면 낱말 단위로 15자 안까지
    var label: String {
        let s = PartnerHallInfo.tidy(name.ftSwap("\\s*[(\\[][^)\\]]*[)\\]]\\s*", " ", all: true))
        let full = s.isEmpty ? name : s
        guard full.count > 16 else { return full }
        var out = ""
        for word in full.split(separator: " ") {
            let next = out.isEmpty ? String(word) : "\(out) \(word)"
            if next.count > 15 { break }
            out = next
        }
        return (out.isEmpty ? String(full.prefix(15)) : out) + "…"
    }
}

/// 오시는 길 — 주소 · 지도 · 카카오맵 / 네이버 지도
struct PartnerLocation: View {
    let partner: PartnerView
    let spot: PartnerDetailStore.Spot
    @Environment(\.ftNav) private var nav
    @State private var copied = 0

    var body: some View {
        let place = PartnerPlace(partner, spot), shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        VStack(alignment: .leading, spacing: 0) {
            PartnerHead(eyebrow: "Location") { Text("오시는 길") }
            HStack(alignment: .top, spacing: 12) {
                Text(partner.address).ft(15, .regular, .ftInk3, lh: 1.6, ls: -0.2).frame(maxWidth: .infinity, alignment: .leading)
                Button(action: copy) {
                    HStack(spacing: 4) { FTIcon("tm-TossCopy", 15, .ftInk3); Text("복사").ft(13, .semibold, .ftInk3) }
                        .padding(.horizontal, 10).frame(height: 32).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.95))
                .accessibilityLabel("주소 복사")
            }
            .padding(.top, 20)
            Group {
                switch spot {
                case .at: PartnerMapCard(place: place, chip: "네이버 지도에서 크게 보기", url: place.pin, label: "네이버 지도에서 크게 보기").frame(height: 196).clipShape(shape)
                case .finding: FTShimmer().frame(height: 196).clipShape(shape)
                case .missing: card(place).frame(height: 196).clipShape(shape)
                case .none: EmptyView()
                }
            }
            .padding(.top, 12)
            .animation(.easeOut(duration: 0.3), value: spot)
            HStack(spacing: 8) {
                brand(Color(ft: 0xFBE300), 6, { nav.open(place.kakao) }) { Image("icon-brand-kakao-talk").resizable().scaledToFit().frame(width: 28, height: 28); Text("카카오맵").ft(15, .bold, Color(ft: 0x3B1E1E), ls: -0.2) }
                    .accessibilityLabel("카카오맵에서 보기")
                brand(Color(ft: 0x03C75A), 8, { nav.open(place.naver) }) { naverWord; Text("지도").ft(15, .bold, .white, ls: -0.2) }
                    .accessibilityLabel("네이버 지도에서 보기")
            }
            .padding(.top, spot == .none ? 0 : 10)
        }
        .id("location")
    }

    private func copy() {
        UIPasteboard.general.string = partner.address
        FTHaptic.success()
        nav.toast("주소를 복사했어요")
    }

    /// 'NAVER' 글자 — 그림은 정사각 칸 가운데에 폭을 꽉 채워 들어 있다(글자 높이 11)
    private var naverWord: some View { Image("icon-brand-naver-wordmark").resizable().frame(width: 57, height: 57).frame(height: 11) }

    private func brand<Label: View>(_ color: Color, _ gap: CGFloat, _ action: @escaping () -> Void, @ViewBuilder label: () -> Label) -> some View {
        Button { FTHaptic.tap(); action() } label: {
            HStack(spacing: gap) { label() }.frame(maxWidth: .infinity).frame(height: 48).background(color, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.98))
    }

    /// 주소로 자리를 못 찾은 곳 — 같은 높이의 주소 카드
    private func card(_ place: PartnerPlace) -> some View {
        Button { FTHaptic.tap(); nav.open(place.naver) } label: {
            VStack(spacing: 0) {
                FTIcon("tm-TossPin", 24, .ftBlue).frame(width: 44, height: 44).background(.white, in: Circle())
                Text(partner.name).ft(15, .bold, .ftInk, ls: -0.2).lineLimit(1).padding(.top, 10)
                Text(partner.address).ft(13, .regular, .ftSub, lh: 1.45, ls: -0.2).lineLimit(2).multilineTextAlignment(.center).padding(.top, 3)
                HStack(spacing: 1) { Text("네이버 지도에서 보기").ft(13, .semibold, .ftBlue, ls: -0.2); FTIcon("tm-TossChevronRight", 15, .ftBlue) }.padding(.top, 8)
            }
            .padding(.horizontal, 20).frame(maxWidth: .infinity, maxHeight: .infinity).background(Color.ftFill)
        }
        .buttonStyle(FTPress(scale: 0.98))
    }
}

/// 지도 한 칸 — 손가락은 화면 스크롤, 누르면 네이버 지도. 가까이 왔을 때 만들어 첫 장면을 가볍게 한다
struct PartnerMapCard: View {
    let place: PartnerPlace
    let chip: String
    let url: String
    let label: String
    @Environment(\.ftNav) private var nav
    @State private var near = false

    var body: some View {
        Button { FTHaptic.tap(); nav.open(url) } label: {
            ZStack {
                Color(ft: 0xEEF2F6)
                if near, var spot = place.point {
                    FTMapView(places: [{ spot.name = place.label; return spot }()]).allowsHitTesting(false).transition(.opacity)
                }
            }
            .overlay(alignment: .bottomTrailing) {
                HStack(spacing: 3) { Text(chip).ft(13, .semibold, .ftInk2, ls: -0.2); FTIcon("tm-TossChevronRight", 15, .ftInk2) }
                    .padding(.leading, 10).padding(.trailing, 6).frame(height: 32)
                    .background { RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.95)).shadow(color: .black.opacity(0.12), radius: 4, y: 2) }
                    .padding(10)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .partnerSeen(1.4) { withAnimation(.easeOut(duration: 0.3)) { near = true } }
    }
}

/// 좌표를 아직 모를 때의 그림 지도 — 길 · 공원 · 물, 가운데에 이름표와 번지는 핀
struct PartnerSketchMap: View {
    let name: String
    let playing: Bool
    var body: some View {
        Canvas { g, s in
            g.fill(Path(CGRect(origin: .zero, size: s)), with: .color(Color(ft: 0xEEF2F6)))
            var grid = Path()
            for x in stride(from: 0, through: s.width, by: 34) { grid.addRect(CGRect(x: x, y: 0, width: 1, height: s.height)) }
            for y in stride(from: 0, through: s.height, by: 34) { grid.addRect(CGRect(x: 0, y: y, width: s.width, height: 1)) }
            g.fill(grid, with: .color(.white.opacity(0.7)))
            g.fill(Path(CGRect(x: 0, y: s.height * 0.46, width: s.width, height: s.height * 0.08)), with: .color(.white))
            g.fill(Path(CGRect(x: s.width * 0.47, y: 0, width: s.width * 0.06, height: s.height)), with: .color(.white))
            var slope = Path()
            slope.move(to: CGPoint(x: -20, y: s.height * 0.94)); slope.addLine(to: CGPoint(x: s.width + 20, y: s.height * 0.06))
            g.stroke(slope, with: .color(.white), lineWidth: 8)
            g.fill(Path(roundedRect: CGRect(x: s.width * 0.08, y: s.height * 0.12, width: s.width * 0.26, height: s.height * 0.24), cornerRadius: 10), with: .color(Color(ft: 0xDDEFD9)))
            g.fill(Path(roundedRect: CGRect(x: s.width * 0.6, y: s.height * 0.68, width: s.width * 0.3, height: s.height * 0.22), cornerRadius: 10), with: .color(Color(ft: 0xD7E6F7)))
        }
        .overlay {
            VStack(spacing: 6) {
                Text(name).ft(13, .bold, .white, ls: -0.2).lineLimit(1).padding(.horizontal, 12).padding(.vertical, 7).background(Color.ftInk, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).frame(maxWidth: 150)
                Circle().fill(Color.ftBlue).overlay(Circle().strokeBorder(.white, lineWidth: 3)).frame(width: 18, height: 18).shadow(color: .black.opacity(0.2), radius: 3, y: 2)
                    .background {
                        Circle().stroke(Color.ftBlue.opacity(0.55), lineWidth: 2).frame(width: 30, height: 30)
                            .keyframeAnimator(initialValue: 0.4, repeating: playing) { view, k in view.scaleEffect(k).opacity(playing ? max(0, 1 - (k - 0.4) / 1.2) : 0) } keyframes: { _ in CubicKeyframe(1.6, duration: 1.8) }
                    }
            }
            .offset(y: -28)
        }
        .accessibilityHidden(true)
    }
}
