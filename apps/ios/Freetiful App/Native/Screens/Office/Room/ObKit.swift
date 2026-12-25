import SwiftUI

// 회사 판 조각 — 카드 · 작은 제목 · 꼬리표 · 불릿

extension View {
    /// 흰 카드(r16) — 좌우 16
    func obCard(top: CGFloat = 10) -> some View {
        frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(.horizontal, 16).padding(.top, top)
    }
    /// 카드 한 장을 줄로 나눠 그린다 — 긴 목록이 보이는 줄만 만들어지게. 처음 · 끝 줄만 모서리가 둥글다
    func obRow(first: Bool, last: Bool, inset: CGFloat = 44) -> some View {
        background(Color.white)
            .overlay(alignment: .top) { if !first { Color.ftLine.frame(height: 0.5).padding(.leading, inset) } }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: first ? 16 : 0, bottomLeadingRadius: last ? 16 : 0, bottomTrailingRadius: last ? 16 : 0, topTrailingRadius: first ? 16 : 0, style: .continuous))
            .padding(.horizontal, 16)
    }
}

/// 카드 안 작은 제목 13/700
struct ObHead: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).ft(13, .bold, .ftHint, ls: -0.2).fixedSize(horizontal: false, vertical: true) }
}

struct ObTag: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).ft(11.5, .bold, .ftInk3, ls: 0).lineLimit(1).fixedSize()
            .padding(.horizontal, 6).frame(height: 20)
            .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
    }
}

struct ObBullet: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("·").ft(14, .bold, .ftMute)
            Text(text).ft(14, .regular, .ftInk, lh: 1.55).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// 빈 칸 한 줄(카드 밖 가운데)
struct ObBlank: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).ft(13.5, .regular, .ftHint, lh: 1.55).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(.horizontal, 20).padding(.vertical, 40).ftRise(0, distance: 8)
    }
}

/// 칸 바꾸기(둥근 네모 묶음) — 고른 칸 흰 바탕이 미끄러진다
struct RmSegment<ID: Hashable>: View {
    let items: [(id: ID, title: String)]
    @Binding var selection: ID
    @Namespace private var pill
    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.id) { item in
                let on = item.id == selection
                Button {
                    guard !on else { return }
                    FTHaptic.select()
                    withAnimation(.ftSnappy) { selection = item.id }
                } label: {
                    Text(item.title).ft(14, on ? .bold : .semibold, on ? .ftInk : .ftSub, ls: -0.3).lineLimit(1).minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity).frame(height: 34)
                        .background {
                            if on { RoundedRectangle(cornerRadius: 9, style: .continuous).fill(.white).shadow(color: .black.opacity(0.08), radius: 2, y: 1).matchedGeometryEffect(id: "on", in: pill) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(3)
        .background(Color(ft: 0xE5E8EB, 0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// 회색 바탕 위 칩 — 안 고르면 흰색, 고르면 검정(빨간 수)
struct RmChip: View {
    let title: String
    var on = false
    var badge = 0
    var off: Color = .white
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.select(); action() } label: {
            HStack(spacing: 5) {
                Text(title).ft(14.5, on ? .bold : .semibold, on ? .white : .ftInk3, ls: -0.3).lineLimit(1)
                if badge > 0 {
                    Text(badge > 99 ? "99+" : "\(badge)").ft(11.5, .bold, .white, ls: 0).contentTransition(.numericText())
                        .padding(.horizontal, 5).frame(minWidth: 19, minHeight: 19).background(Color(ft: 0xF0573B), in: Capsule())
                }
            }
            .padding(.horizontal, 14).frame(height: 34)
            .background(on ? Color.ftInk : off, in: Capsule())
            .animation(.easeOut(duration: 0.18), value: on)
        }
        .buttonStyle(FTPress(scale: 0.96))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 가로로 미는 칩 줄 — 고른 칩이 가운데로
struct RmChipRow<ID: Hashable>: View {
    let items: [(id: ID, title: String, badge: Int)]
    let selection: ID
    var off: Color = .white
    let pick: (ID) -> Void
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(items, id: \.id) { item in
                        RmChip(title: item.title, on: item.id == selection, badge: item.badge, off: off) { pick(item.id) }.id(item.id)
                    }
                }
                .padding(.horizontal, 16)
            }
            .rmSideClip()
            .onChange(of: selection) { _, next in withAnimation(.ftOut(0.4)) { proxy.scrollTo(next, anchor: .center) } }
            .onAppear { proxy.scrollTo(selection, anchor: .center) }
        }
    }
}

/// 상태 고르기 한 칸 — 고르면 그 상태 색으로
struct ObStatusPick: View {
    let options: [ObStatus]
    let selected: ObStatus
    let pick: (ObStatus) -> Void
    var body: some View {
        HStack(spacing: 6) {
            ForEach(options, id: \.self) { s in
                let on = s == selected
                Button { FTHaptic.select(); pick(s) } label: {
                    Text(s.label).ft(14.5, on ? .bold : .semibold, on ? .white : .ftInk3, ls: -0.2)
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(on ? s.tone : .ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .animation(.easeOut(duration: 0.18), value: on)
                }
                .buttonStyle(FTPress(scale: 0.96))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 시트가 다 올라오면 이 입력칸에 커서를 준다 — 공용 입력칸은 밖에서 커서를 줄 수 없어 뒤에서 찾아 준다
private struct RmAutofocus: UIViewRepresentable {
    final class Probe: UIView {
        private var done = false
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil, !done else { return }
            done = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in self?.focus() }
        }
        private func focus() {
            guard let window else { return }
            let mine = convert(bounds, to: nil)
            func find(_ v: UIView) -> UIView? {
                if v is UITextField || v is UITextView, v.convert(v.bounds, to: nil).intersects(mine) { return v }
                for s in v.subviews { if let hit = find(s) { return hit } }
                return nil
            }
            find(window)?.becomeFirstResponder()
        }
    }
    func makeUIView(context: Context) -> Probe { let v = Probe(); v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: Probe, context: Context) {}
}
extension View {
    func rmAutofocus() -> some View { background(RmAutofocus()) }
}
