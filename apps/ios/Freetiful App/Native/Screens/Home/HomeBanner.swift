import SwiftUI

struct HomeBannerItem: Identifiable {
    enum Go { case path(String), signup, none }
    let id: String
    let image: String
    var lines: [(text: String, color: Color?)] = []
    /// 밝은 그림(글자가 색 · 흰 막)
    var light = false
    var cta: String?
    var go: Go = .none

    /// 폰 — 8:3
    static let all: [HomeBannerItem] = make("home-top-villadegd-bg", "home-top-mc-no1-8x3", "home-top-wedding-run-8x3", "home-top-chouchoumonde-bg", "home-top-signup-5000-8x3", "home-top-ceramique-bg")
    /// 듀오 펼침 — 4:3 + 비즈 한 장
    static let wide: [HomeBannerItem] = make("pc-hero-villadegd", "pc-hero-mc-no1", "pc-hero-wedding-run", "pc-hero-chouchoumonde", "pc-hero-signup-5000", "pc-hero-ceramique")
        + [HomeBannerItem(id: "biz", image: "/images/banners/pc-hero-biz.webp", lines: [("기업 행사부터", nil), ("웨딩홀 전속 사회자까지", nil), ("프리티풀 비즈", nil)], go: .path("/biz"))]

    private static func make(_ villa: String, _ no1: String, _ run: String, _ monde: String, _ signup: String, _ ceramique: String) -> [HomeBannerItem] {
        func src(_ name: String) -> String { "/images/banners/\(name).webp" }
        return [
            HomeBannerItem(id: "villadegd", image: src(villa), lines: [("변하지 않는 가치,", nil), ("품격 있는 웨딩의 시작", nil), ("빌라드지디", nil)], go: .path(FTRoutes.path("/businesses", ["category": "웨딩홀"]))),
            HomeBannerItem(id: "mc-no1", image: src(no1), go: .path("/quick-match")),
            HomeBannerItem(id: "wedding-run", image: src(run), lines: [("웨딩런:", Color(ft: 0x7655C2)), ("신혼집까지 달려!", Color(ft: 0xD4407A))], light: true, cta: "바로가기", go: .path("/wedding-run")),
            HomeBannerItem(id: "chouchoumonde", image: src(monde), lines: [("빛과 정원이 머무는,", nil), ("품격 있는 웨딩의 시작", nil), ("슈슈몽드", nil)], go: .path("/businesses/78c08b05-2378-412f-8a61-d478c785a206")),
            HomeBannerItem(id: "signup-5000", image: src(signup), go: .signup),
            HomeBannerItem(id: "ceramique", image: src(ceramique), lines: [("아름다움의 새로운 기준,", nil), ("세라미크에서", nil), ("경험하세요.", nil)]),
        ]
    }
}

/// 넘어가는 배너 — 4초마다 저절로, 손으로 밀면 멈췄다 다시. 끝없이 돈다
struct HomeBanner: View {
    let items: [HomeBannerItem]
    var ratio: CGFloat = 8 / 3
    var big = false
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var at: Int?
    @State private var dragging = false
    private var loop: Int { items.count * 400 }

    var body: some View {
        let current = at ?? items.count * 200
        Color.ftFill.aspectRatio(ratio, contentMode: .fit)
            .overlay {
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(0..<loop, id: \.self) { i in
                            slide(items[i % items.count], active: i == current).containerRelativeFrame([.horizontal, .vertical]).id(i)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $at)
                .onScrollPhaseChange { _, next in dragging = next == .interacting || next == .tracking }
            }
            .overlay(alignment: .bottomLeading) { mark(current % items.count).padding(big ? 20 : 14) }
            .clipShape(RoundedRectangle(cornerRadius: big ? 20 : 5, style: .continuous))
            .onAppear { if at == nil { at = items.count * 200 } }
            .task(id: "\(current)|\(dragging)|\(screen?.isVisible ?? true)") {
                guard !dragging, screen?.isVisible ?? true else { return }
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                withAnimation(still ? nil : .ftSlide(0.5)) { at = current + 1 }
            }
    }

    private func slide(_ item: HomeBannerItem, active: Bool) -> some View {
        Button { open(item) } label: {
            Color.ftFill
                .overlay { FTImage(item.image, side: big ? 460 : 402) }
                .overlay {
                    if !item.lines.isEmpty {
                        LinearGradient(stops: item.light
                            ? [.init(color: .white.opacity(0.62), location: 0), .init(color: .white.opacity(0.28), location: 0.38), .init(color: .clear, location: 0.62)]
                            : [.init(color: .black.opacity(0.32), location: 0), .init(color: .black.opacity(0.12), location: 0.45), .init(color: .clear, location: 0.7)], startPoint: .leading, endPoint: .trailing)
                    }
                }
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(item.lines.enumerated()), id: \.offset) { _, line in
                            Text(line.text).ft(big ? 27 : 21, .bold, line.color ?? .white, lh: 1.35, ls: -0.5)
                                .shadow(color: item.light ? .white.opacity(0.9) : .black.opacity(0.18), radius: item.light ? 3 : 6)
                        }
                        if let cta = item.cta {
                            HStack(spacing: 3) {
                                Text(cta).ft(13, .semibold, .white, ls: -0.2)
                                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white)
                            }
                            .padding(.leading, 12).padding(.trailing, 10).frame(height: 28)
                            .background(Color(ft: 0x7655C2), in: Capsule())
                            .padding(.top, 8)
                        }
                    }
                    .padding(.top, big ? 26 : 14).padding(.leading, big ? 28 : 20)
                    .opacity(active || still ? 1 : 0)
                    .offset(y: active || still ? 0 : 14)
                    .blur(radius: active || still ? 0 : 6)
                    .animation(.ftOut(0.7).delay(active ? 0.12 : 0), value: active)
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(item.lines.isEmpty ? (item.id == "mc-no1" ? "전문 사회자 섭외 1위 프리티풀" : "가입만 하면 5,000원 입금") : item.lines.map(\.text).joined(separator: " "))
    }

    /// 지금 몇 번째인지 — 짧은 줄 위로 칸이 미끄러진다
    private func mark(_ index: Int) -> some View {
        let light = items[index].light
        return Capsule().fill(light ? Color(ft: 0x7655C2, 0.2) : .white.opacity(0.35)).frame(width: 80, height: 2)
            .overlay(alignment: .leading) {
                Capsule().fill(light ? Color(ft: 0x7655C2) : .white).frame(width: 80 / CGFloat(items.count), height: 2)
                    .offset(x: 80 / CGFloat(items.count) * CGFloat(index))
                    .animation(.ftSlide(0.5), value: index)
            }
            .allowsHitTesting(false)
    }

    private func open(_ item: HomeBannerItem) {
        switch item.go {
        case .path(let path): FTHaptic.tap(); nav.push(path)
        case .signup: FTHaptic.tap(); FTSession.shared.isLoggedIn ? nav.push("/my/invite") : nav.login()
        case .none: break
        }
    }
}
