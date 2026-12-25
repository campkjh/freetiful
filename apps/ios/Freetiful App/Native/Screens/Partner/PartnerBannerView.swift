import SwiftUI

/// 목록 위 배너(어드민이 건 것) — 4.5초마다 저절로, 손으로 밀면 멈췄다 다시. 끝없이 돈다
struct PartnerBannerView: View {
    let items: [PartnerBanner]
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var at: Int?
    @State private var dragging = false
    @State private var width = 0

    var body: some View {
        let many = items.count > 1, start = items.count * 200, current = at ?? start
        Color.ftFill.aspectRatio(1170 / 300, contentMode: .fit)
            .overlay {
                if many {
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(spacing: 0) {
                            ForEach(0..<items.count * 400, id: \.self) { i in slide(items[i % items.count]).containerRelativeFrame([.horizontal, .vertical]).id(i) }
                        }
                        .scrollTargetLayout()
                    }
                    .scrollTargetBehavior(.paging)
                    .scrollPosition(id: $at)
                    .id(width)   // 접고 펴서 폭이 바뀌면 그 장 자리에서 다시 시작한다
                    .onScrollPhaseChange { _, next in dragging = next == .interacting || next == .tracking }
                } else if let only = items.first { slide(only) }
            }
            .overlay(alignment: .bottomTrailing) {
                if many {
                    Text("\(current % items.count + 1) / \(items.count)").ft(10, .bold, .white, ls: 0).monospacedDigit().contentTransition(.numericText())
                        .padding(.horizontal, 8).padding(.vertical, 3).background(.black.opacity(0.35), in: Capsule()).padding(8)
                        .allowsHitTesting(false)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .shadow(color: Color(ft: 0x0F172A, 0.08), radius: 14, y: 8)
            .onGeometryChange(for: Int.self) { Int($0.size.width) } action: { width = $0 }
            .onAppear { if at == nil, many { at = start } }
            .onChange(of: items.count) { _, n in at = n > 1 ? n * 200 : nil }
            .task(id: "\(current)|\(dragging)|\(screen?.isVisible ?? true)|\(items.count)") {
                guard many, !dragging, screen?.isVisible ?? true else { return }
                try? await Task.sleep(for: .seconds(4.5))
                guard !Task.isCancelled else { return }
                withAnimation(still ? nil : .ftSlide(0.55)) { at = current + 1 }
            }
    }

    private func slide(_ item: PartnerBanner) -> some View {
        Button {
            guard let link = item.link else { return }
            FTHaptic.tap()
            nav.push(link)
        } label: {
            item.color
                .overlay {
                    if let image = item.image { FTImage(image, side: 480, placeholder: item.color) } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Spacer(minLength: 0)
                            if !item.subtitle.isEmpty { Text(item.subtitle).ft(12, .semibold, .white.opacity(0.75)) }
                            if !item.title.isEmpty { Text(item.title).ft(18, .bold, .white).lineLimit(1) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(20)
                    }
                }
                .clipped()
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(item.link == nil)
        .accessibilityLabel(item.title.isEmpty ? "웨딩파트너 배너" : item.title)
    }
}
