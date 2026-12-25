import SwiftUI

/// 비즈 연혁 — 웹 biz/history. 세로 줄이 화면 55% 선까지 파랗게 차오르고 지나간 항목이 켜진다
struct BizHistoryScreen: View {
    @Environment(\.ftNav) private var nav

    var body: some View {
        let wide = BizWidth.wide
        BizSubPage(title: BizHistoryCopy.eyebrow.now, current: "history") {
            VStack(spacing: 0) {
                BizSubHead(eyebrow: BizHistoryCopy.eyebrow.now, title: BizHistoryCopy.title.now, lead: BizHistoryCopy.lead.now)
                glance.padding(.horizontal, BizWidth.gutter)
                VStack(spacing: wide ? 128 : 80) {
                    ForEach(BizHistoryCopy.years, id: \.year) { BizHistoryYear(year: $0.year, events: $0.events) }
                }
                .padding(.horizontal, BizWidth.roomy ? 32 : 24)
                .padding(.top, wide ? 112 : 72)
                next.padding(.horizontal, BizWidth.gutter).padding(.top, wide ? 96 : 72)
            }
            .frame(maxWidth: 1100)
        }
    }

    /// 한눈에 세 시점 — 폰도 세 칸 한 줄
    private var glance: some View {
        let wide = BizWidth.wide, roomy = BizWidth.roomy
        return HStack(alignment: .top, spacing: wide ? 16 : roomy ? 12 : 8) {
            ForEach(Array(BizHistoryCopy.glance.enumerated()), id: \.offset) { i, g in
                VStack(alignment: .leading, spacing: 0) {
                    Text("0\(i + 1)").ft(wide ? 14 : 12, .semibold, .ftHint, lh: 1.5)
                    Text(g.date).ft(wide ? 40 : roomy ? 28 : 18, .bold, .ftInk, lh: 1.2, ls: wide ? -1.2 : -0.5).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7).padding(.top, wide ? 12 : 4)
                    Text(g.label.now).ft(wide ? 17 : roomy ? 15 : 13, .medium, .ftInk3, lh: 1.45).padding(.top, wide ? 6 : 3)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.horizontal, wide ? 28 : roomy ? 24 : 14).padding(.vertical, wide ? 30 : roomy ? 24 : 16)
                .background(Color.ftFillSoft, in: .rect(cornerRadius: wide ? 28 : roomy ? 24 : 20, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if i == BizHistoryCopy.glance.count - 1 {
                        Circle().fill(Color.ftBlue).frame(width: roomy ? 10 : 8, height: roomy ? 10 : 8)
                            .background(Circle().fill(Color.ftBlue.opacity(0.14)).padding(-5))
                            .padding(wide ? 28 : roomy ? 20 : 15).accessibilityHidden(true)
                    }
                }
                .bizSubRise(28, 0.22 + Double(i) * 0.09)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var next: some View {
        let wide = BizWidth.wide
        let layout = wide ? AnyLayout(HStackLayout(alignment: .bottom, spacing: 32)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 30))
        return layout {
            VStack(alignment: .leading, spacing: 0) {
                Text("NEXT").ft(wide ? 104 : 64, .bold, .ftLine, ls: wide ? -4 : -2.5).lineLimit(1).accessibilityHidden(true)
                Text(BizHistoryCopy.next.now).ft(wide ? 30 : 22, .bold, .ftInk, lh: 1.4, ls: wide ? -0.8 : -0.5).padding(.top, wide ? 20 : 14)
                Text(BizHistoryCopy.nextDesc.now).ft(wide ? 17 : 15, .medium, .ftHint, lh: 1.5).padding(.top, 6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            BizPairButtons(second: BizHistoryCopy.clients.now, first: BizHistoryCopy.ask.now, onSecond: { nav.push("/biz/clients") }, onFirst: { nav.push("/biz/inquiry") })
                .frame(maxWidth: wide ? 300 : .infinity)
        }
        .padding(.horizontal, wide ? 48 : 24).padding(.top, wide ? 48 : 36).padding(.bottom, wide ? 48 : 28)
        .background(Color.ftFillSoft, in: .rect(cornerRadius: 28, style: .continuous))
        .bizSubRise(32)
    }
}

/// 한 해 — 연도(넓으면 왼쪽에서 따라 내려온다) + 세로 줄 위 항목
private struct BizHistoryYear: View {
    typealias Event = (month: Int, title: BizText, desc: BizText, partners: Bool)
    let year: String
    let events: [Event]

    var body: some View {
        let wide = BizWidth.wide
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 40)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 32))
        layout {
            head(wide)
                .visualEffect { content, box in
                    // 넓은 화면: 묶음이 끝날 때까지 화면 위 72 에 붙어 있다
                    guard wide, let group = box.bounds(of: .named("biz-year")) else { return content.offset(y: 0) }
                    let top = box.frame(in: .scrollView).minY
                    return content.offset(y: min(max(0, 72 - top), max(0, group.maxY - box.size.height)))
                }
                .frame(maxWidth: wide ? 260 : .infinity, alignment: .leading)
            rail(wide)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .coordinateSpace(.named("biz-year"))
    }

    private func head(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: wide ? 16 : 8) {
            Text(year).ft(wide ? 96 : 56, .bold, .ftInk, ls: wide ? -3.5 : -2).monospacedDigit().lineLimit(1)
            Text(bt("\(events.count)개의 기록", "\(events.count) \(events.count == 1 ? "milestone" : "milestones")", "\(events.count)件の記録", "\(events.count) 项记录")).ft(wide ? 16 : 14, .semibold, .ftHint, lh: 1.5)
        }
        .bizSubRise(24)
    }

    private func rail(_ wide: Bool) -> some View {
        VStack(alignment: .leading, spacing: wide ? 56 : 40) {
            ForEach(Array(events.enumerated()), id: \.offset) { i, e in BizHistoryEvent(event: e, order: i, wide: wide) }
        }
        .padding(.leading, wide ? 48 : 32)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(alignment: .leading) {
            Capsule().fill(Color.ftFill)
                .overlay { BizHistoryFill() }
                .frame(width: 2)
                .padding(.vertical, 12)
                .padding(.leading, wide ? 11 : 7)
                .accessibilityHidden(true)
        }
    }
}

/// 차오르는 파란 줄 — 화면을 다시 그리지 않고 그릴 때 길이만 바꾼다
private struct BizHistoryFill: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let still = still
        Capsule().fill(Color.ftBlue).visualEffect { content, box in
            let line = (box.bounds(of: .scrollView)?.height ?? 700) * 0.55
            let p = still ? 1 : min(1, max(0, (line - box.frame(in: .scrollView).minY) / max(1, box.size.height)))
            return content.scaleEffect(x: 1, y: max(p, 0.0001), anchor: .top)
        }
    }
}

private struct BizHistoryEvent: View {
    let event: BizHistoryYear.Event
    let order: Int
    let wide: Bool
    /// 차오르는 줄이 이 점을 지났는가
    @State private var passed = false
    @Environment(\.accessibilityReduceMotion) private var still
    private static let months = ["", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    var body: some View {
        let on = passed || still
        VStack(alignment: .leading, spacing: 0) {
            Text(bt("\(event.month)월", Self.months[event.month], "\(event.month)月", "\(event.month)月"))
                .ft(wide ? 14 : 13, .semibold, on ? Color(ft: 0x1B64DA) : .ftSub)
                .padding(.horizontal, 12).frame(height: wide ? 32 : 28)
                .background(on ? Color.ftBlueSoft : .ftFill, in: .capsule)
            Text(event.title.now).ft(wide ? 24 : 19, .bold, on ? .ftInk : .ftSub, lh: 1.45, ls: wide ? -0.6 : -0.4).padding(.top, 10).accessibilityAddTraits(.isHeader)
            Text(event.desc.now).ft(wide ? 17 : 15, .medium, .ftHint, lh: 1.6).padding(.top, 4)
            if event.partners {
                HStack(spacing: 10) {
                    ForEach(0..<2, id: \.self) { i in
                        Image("bizp-partner-\(i)").resizable().scaledToFit().frame(maxHeight: wide ? 92 : 76)
                            .frame(maxWidth: .infinity).frame(height: wide ? 104 : 84).padding(.horizontal, 12)
                            .background(.white, in: .rect(cornerRadius: 18, style: .continuous))
                            .accessibilityLabel(BizClientsCopy.partnerNames[i].now)
                    }
                }
                .padding(10)
                .background(Color(ft: 0xF2F7FF), in: .rect(cornerRadius: 24, style: .continuous))
                .frame(maxWidth: 520)
                .padding(.top, wide ? 22 : 18)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .bizSubRise(22, Double(min(order, 3)) * 0.07)
        .overlay(alignment: .topLeading) { dot(on) }
        .animation(.easeOut(duration: 0.4), value: on)
    }

    private func dot(_ on: Bool) -> some View {
        let side: CGFloat = wide ? 24 : 16
        return Circle().fill(on ? Color.ftBlue : .white)
            .overlay(Circle().strokeBorder(on ? Color.ftBlue : .ftDash, lineWidth: wide ? 2.5 : 2))
            .background(Circle().fill(Color.ftBlue.opacity(0.14)).padding(on ? -6 : 0))
            .scaleEffect(on ? 1.08 : 1)
            .animation(.spring(response: 0.4, dampingFraction: 0.6), value: on)
            .frame(width: side, height: side)
            .onGeometryChange(for: Bool.self) { box in
                box.frame(in: .scrollView).midY <= (box.bounds(of: .scrollView)?.height ?? 700) * 0.55
            } action: { passed = $0 }
            .offset(x: wide ? -48 : -32, y: wide ? 4 : 6)
            .accessibilityHidden(true)
    }
}
