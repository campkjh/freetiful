import SwiftUI

/// 매칭 결과 — 사회자 카드를 옆으로 넘기며 고른다
struct QuickResults: View {
    let flow: QuickFlow
    /// 스크롤하지 않고 보이는 높이 · 제목 높이 — 키 작은 화면에서 카드 한 장이 통째로 들어오게 사진 높이를 맞춘다
    @State private var seen: CGFloat = 0
    @State private var head: CGFloat = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                QuickTitle(title, sub: "옆으로 넘겨 보고, 의뢰할 사회자를 눌러 선택하세요. 여러 명 선택할 수 있어요.").padding(.horizontal, 16)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { head = $0 }
                if flow.failed {
                    failure
                } else {
                    QuickRow(flow: flow, slider: flow.slider, room: seen > 0 && head > 0 ? seen - head - 10 : 0)
                        .id(flow.rerolled)
                        .matchEnter(flow.rerolled ? 0.08 : 0.37, on: true)
                        .padding(.top, 2)
                }
            }
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { seen = $0 }
        .animation(.easeOut(duration: 0.16), value: flow.rerolled)
    }

    private var title: AttributedString {
        let list = flow.shown.count
        var count = AttributedString("\(list == 0 ? 5 : list)명")
        count.foregroundColor = .ftBlue
        return AttributedString("조건에 가장 잘 맞는\n사회자 ") + count + AttributedString("을 찾았어요")
    }
    private var failure: some View {
        VStack(spacing: 12) {
            Text("사회자를 불러오지 못했어요.").ft(14, .regular, .ftHint, lh: 1.6)
            FTPill(title: "다시 시도", height: 38) { flow.go(.searching) }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 40)
        .matchEnter(0.3, x: 0, y: 12, on: true)
    }
}

/// 카드 줄 + 점
private struct QuickRow: View {
    let flow: QuickFlow
    let slider: QuickSlider
    let room: CGFloat
    @State private var width: CGFloat = 0
    @Environment(\.ftNav) private var nav

    var body: some View {
        let list = flow.shown, picked = Set(flow.picked), card = cardWidth, photo = photoHeight
        VStack(spacing: 0) {
            QuickTrack(slider: slider) {
                ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                    QuickSlide(slider: slider, index: i) {
                        QuickCard(pro: p, on: picked.contains(p.id), width: card, photo: photo) { press(i, p.id) } open: { open(p) }.equatable()
                    }
                }
            }
            .padding(.top, 14)
            .padding(.bottom, 20)
            .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)   // 0 이 없으면 줄 전체 폭이 화면을 밀어 넓힌다
            .contentShape(Rectangle())
            .gesture(QuickPan(slider: slider))
            .clipped()
            if list.count > 1 { dots(list) }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0; place() }
        .onChange(of: card) { _, _ in place() }
        .onChange(of: list.count) { _, _ in place() }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("추천 사회자 \(list.count)명")
    }

    /// 키 작은 화면(듀오 등)은 카드를 조금 줄인다
    private var short: Bool { FTLayout.shared.height <= 720 }
    private var cardWidth: CGFloat {
        guard width > 0 else { return 260 }
        return short ? min(width * 0.64, 260) : min(width * 0.72, 300)
    }
    /// 사진은 4:5 — 키 작은 화면은 카드 글(130)과 점(44)까지 한눈에 들어오게 낮춘다
    private var photoHeight: CGFloat {
        let full = cardWidth * 1.25
        return short && room > 0 ? min(full, max(cardWidth * 0.86, room - 174)) : full
    }
    private func place() {
        guard width > 0 else { return }
        slider.layout(count: flow.shown.count, card: cardWidth, gap: 12, inset: 18, width: width)
    }
    /// 어느 카드든(옆에 걸친 카드 · 멈추는 중이어도) 누르면 고르고, 그 카드로 스르르 간다
    private func press(_ i: Int, _ id: String) {
        guard !slider.dragging, !slider.locked, !flow.submitting else { return }
        FTHaptic.select()
        flow.toggle(id)
        slider.go(i)
    }
    private func open(_ p: FTPro) {
        guard !slider.dragging, !slider.locked else { return }
        FTHaptic.tap()
        nav.push("/pros/\(p.id)", zoom: "qm-\(p.id)", seed: p)
    }
    private func dots(_ list: [FTPro]) -> some View {
        HStack(spacing: 6) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, _ in
                Capsule().fill(i == slider.active ? Color.ftInk : Color(ft: 0xD5DAE0))
                    .frame(width: i == slider.active ? 18 : 6, height: 6)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture { slider.go(i) }
            }
        }
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.4), value: slider.active)
        .frame(maxWidth: .infinity)
        .padding(.top, -4)
        .accessibilityHidden(true)
    }
}

/// 줄 전체를 옮긴다 — 위치는 이 뷰와 QuickSlide 만 읽어 카드는 다시 그리지 않는다
private struct QuickTrack<Content: View>: View {
    let slider: QuickSlider
    @ViewBuilder let content: () -> Content
    var body: some View {
        HStack(alignment: .top, spacing: 12, content: content)
            .padding(.horizontal, 18)
            .fixedSize(horizontal: true, vertical: false)
            .offset(x: -slider.pos)
    }
}
private struct QuickSlide<Content: View>: View {
    let slider: QuickSlider
    let index: Int
    @ViewBuilder let content: () -> Content
    var body: some View { content().scaleEffect(slider.scale(index, slider.place(slider.pos))) }
}

/// 사회자 카드(큰 판) — 홈 사회자 카드와 같은 모양에 체크와 '포트폴리오' 를 얹었다. 누르면 고르기
struct QuickCard: View, Equatable {
    let pro: FTPro
    let on: Bool
    let width: CGFloat
    /// 사진 높이
    let photo: CGFloat
    let press: () -> Void
    let open: () -> Void

    nonisolated static func == (a: QuickCard, b: QuickCard) -> Bool { a.pro == b.pro && a.on == b.on && a.width == b.width && a.photo == b.photo }

    var body: some View {
        FTToned(pro.photo, .portrait) { tone, learn in
            Button(action: press) { card(tone, learn) }
                .buttonStyle(FTPress(scale: 0.97))
                .overlay(alignment: .topLeading) { portfolio.padding(.leading, 14).padding(.top, photo - 24 - 32) }
        }
        .frame(width: width)
        .ftZoomSource("qm-\(pro.id)", radius: 28)
        .accessibilityElement(children: .contain)
    }

    private func card(_ tone: FTTone, _ learn: @escaping (UIImage) -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(alignment: .leading, spacing: 0) {
            FTImage(pro.photo, side: 300, anchor: UnitPoint(x: 0.5, y: photo < width * 1.2 ? 0.06 : 0.2), fallback: "web-default-profile", onLoad: learn)   // 낮춘 사진은 머리가 안 잘리게 위쪽부터
                .frame(width: width, height: photo)
                .mask(FTFade())
                .overlay(alignment: .topLeading) { if pro.career > 0 { FTPhotoBadge(text: "경력 \(pro.career)년", height: 30).padding(14) } }
                .overlay(alignment: .topTrailing) { QuickCheck(on: on, color: tone.accent).padding(14) }
            words(tone).padding(.horizontal, 18).padding(.bottom, 18).padding(.top, -12)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .background(tone.bgColor)
        .clipShape(shape)
        .overlay(shape.strokeBorder(tone.lineColor, lineWidth: 1))
        // 고른 테두리 = 사진에서 뽑은 색으로 두 겹 1px(그림자 없이 스르르)
        .overlay(RoundedRectangle(cornerRadius: 29, style: .continuous).strokeBorder(tone.accent, lineWidth: 2).padding(-1).opacity(on ? 1 : 0))
        .animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.45), value: on)
        .contentShape(shape)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(pro.name) 사회자 · 경력 \(pro.career)년\(pro.region.isEmpty ? "" : " · \(pro.region)")")
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func words(_ tone: FTTone) -> some View {
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(pro.name).ft(21, .bold, .ftInk, lh: 1.4, ls: -0.4).lineLimit(1)
                if pro.isPartner { FTPartnerCheck(size: 18) }
            }
            HStack(spacing: 6) {
                if pro.reviews > 0 {
                    HStack(spacing: 3) {
                        Image(systemName: "star.fill").font(.system(size: 12))
                        Text("\(String(format: "%.1f", pro.rating)) (\(pro.reviews))").font(.ft(14.5)).tracking(-0.2)
                    }
                } else { Text("새로 온 사회자").font(.ft(14.5)).tracking(-0.2) }
                if !pro.region.isEmpty {
                    Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10)
                    Text(pro.region).font(.ft(14.5)).tracking(-0.2).lineLimit(1)
                }
            }
            .foregroundStyle(tone.subColor)
            .frame(height: 22)
            .padding(.top, 4)
            if !pro.quickIntro.isEmpty {
                Text(pro.quickIntro.replacingOccurrences(of: "\n", with: " ")).font(.ft(14.5)).tracking(-0.2).foregroundStyle(tone.subColor)
                    .lineLimit(1).frame(height: 24).padding(.top, 2)
            }
            if !pro.tags.isEmpty { FTToneChips(chips: Array(pro.tags.prefix(3)), height: 30).padding(.top, 12) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var portfolio: some View {
        Button(action: open) {
            HStack(spacing: 1) {
                Text("포트폴리오").ft(13.5, .semibold, .white, ls: -0.2)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).frame(width: 15)
            }
            .padding(.leading, 13).padding(.trailing, 9).frame(height: 32)
            .background { Capsule().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(0.75) }
            .background(Color.black.opacity(0.3), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(0.2), lineWidth: 0.5))
            .contentShape(Rectangle().inset(by: -8))
        }
        .buttonStyle(FTPress(scale: 0.94))
        .accessibilityLabel("\(pro.name) 포트폴리오(상세) 보기")
    }
}

/// 사진 위 체크 — 고르면 사진 색으로 차오르고 체크가 그려진다
private struct QuickCheck: View {
    let on: Bool
    let color: Color
    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial).environment(\.colorScheme, .dark).opacity(on ? 0 : 0.7)
            Circle().fill(Color.black.opacity(on ? 0 : 0.2))
            Circle().fill(color).opacity(on ? 1 : 0)
            Circle().strokeBorder(.white.opacity(on ? 0 : 0.85), lineWidth: 1.5)
            QuickTick().trim(from: 0, to: on ? 1 : 0)
                .stroke(.white, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20)
                .animation(on ? .timingCurve(0.65, 0, 0.35, 1, duration: 0.36).delay(0.02) : .easeOut(duration: 0.12), value: on)
        }
        .frame(width: 34, height: 34)
        .scaleEffect(on ? 1.06 : 1)
        .animation(.spring(response: 0.32, dampingFraction: 0.62), value: on)
    }
}

/// 체크 획(26 칸 기준 — 웹과 같은 좌표)
struct QuickTick: Shape {
    func path(in r: CGRect) -> Path {
        let u = r.width / 26
        var p = Path()
        p.move(to: CGPoint(x: r.minX + 5.5 * u, y: r.minY + 13.5 * u))
        p.addLine(to: CGPoint(x: r.minX + 10.8 * u, y: r.minY + 18.6 * u))
        p.addLine(to: CGPoint(x: r.minX + 20.5 * u, y: r.minY + 8 * u))
        return p
    }
}
