import SwiftUI

/// 오시는길(웹 LocationSection) — 지도(한 번 눌러야 움직인다) · 주소 · 전화 · 이메일 · 업무시간 · 교통편
struct BizLocationScene: View {
    @State private var free = false
    @Environment(\.bizBox) private var box
    @Environment(\.ftNav) private var nav
    private typealias C = BizCopy.Location
    /// 네이버 주소 검색 '퇴계로36길 2' 의 주소점
    private static let lat = 37.56065, lng = 126.99359

    var body: some View {
        let wide = box.wide, side: CGFloat = wide ? 48 : 20, half = (box.w - side * 2 - 48) / 12
        VStack(alignment: .leading, spacing: wide ? 56 : 40) {
            BizLowerHead(eyebrow: C.eyebrow.now, lines: C.title.map(\.now))
            BizInView(0.08) { on in
                let row = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 48)) : AnyLayout(VStackLayout(spacing: 12))
                row {
                    map(wide).frame(width: wide ? half * 7 : nil, height: wide ? 460 : 280)
                        .bizRise(on, y: 80, .timingCurve(0.22, 1, 0.36, 1, duration: 1.1))
                    info(on)
                }
            }
        }
        .padding(.horizontal, side).padding(.top, wide ? 180 : 160).padding(.bottom, wide ? 160 : 120)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { Color.white.ftUnderRail() }
    }

    private func map(_ wide: Bool) -> some View {
        let place = FTPlace(name: C.name.now, address: C.address.now, lat: Self.lat, lng: Self.lng), r: CGFloat = wide ? 28 : 24, pad: CGFloat = wide ? 16 : 12
        return FTMapView(places: [place], interactive: free, span: wide ? 0.0078 : 0.0048)
            .background(Color.ftFill)
            .overlay {
                if !free {
                    // 그냥 두면 손가락이 지도로 빨려 들어가 페이지가 안 내려간다
                    Button { FTHaptic.tap(); withAnimation(.easeOut(duration: 0.25)) { free = true } } label: {
                        Text(C.hint.now).ft(13, .semibold, .white, lh: 1.4, ls: -0.26).padding(.horizontal, 14).frame(height: 34).background(Color.ftInk.opacity(0.92), in: .capsule)
                            .shadow(color: .black.opacity(0.25), radius: 8, y: 5)
                            .padding(.bottom, 40).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom).contentShape(.rect)
                    }
                    .buttonStyle(.plain).transition(.opacity)
                }
            }
            .overlay(alignment: .topLeading) {
                Button { FTHaptic.tap(); nav.open(place.naverURL) } label: {
                    HStack(spacing: 3) { Text(C.openMap.now).ft(13, .semibold, .ftInk2, lh: 1.4, ls: -0.26); FTIcon("lu-ArrowUpRight", 15, .ftHint) }
                        .padding(.leading, 13).padding(.trailing, 10).frame(height: 34).background(.white, in: .capsule)
                        .overlay { Capsule().strokeBorder(Color(ft: 0x001B37, 0.06), lineWidth: 1) }
                        .shadow(color: Color(ft: 0x001B37, 0.16), radius: 6, y: 4)
                }
                .buttonStyle(FTPress()).padding(pad)
            }
            .clipShape(.rect(cornerRadius: r, style: .continuous))
            // 화면 밖으로 나가면 다시 잠근다
            .bizNear { if !$0, free { free = false } }
    }

    private func info(_ on: Bool) -> some View {
        let rows: [(icon: String, label: String, value: String, copy: Bool)] = [
            ("lu-MapPin", C.addressLabel.now, C.address.now, true), ("lu-Phone", C.phoneLabel.now, "02-765-8882", true),
            ("lu-Mail", C.emailLabel.now, "freetiful2025@gmail.com", true), ("lu-Clock", C.hoursLabel.now, C.hours.now, false),
        ]
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                BizInfoRow(icon: r.icon, label: r.label, value: r.value, copy: r.copy ? C.copy.now : nil)
                    .overlay(alignment: .top) { if i > 0 { Color(ft: 0x031F3F, 0.08).frame(height: 1) } }
                    .bizRise(on, delay: 0.12 + Double(i) * 0.08)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(C.transit.now).ft(13, .semibold, .ftHint, lh: 1.5).padding(.bottom, 2)
                way(C.subway.now, .ftBlue, C.subwayDesc.now)
                way(C.bus.now, .ftGreen, C.busDesc.now)
            }
            .padding(.horizontal, 22).padding(.vertical, 20).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(ft: 0xF7F8FA), in: .rect(cornerRadius: 20, style: .continuous))
            .bizRise(on, delay: 0.48).padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
    private func way(_ name: String, _ color: Color, _ desc: String) -> some View {
        (Text(name).font(.ft(15, .bold)).foregroundStyle(color) + Text(" — \(desc)")).ft(15, .regular, .ftInk3, lh: 1.6, ls: -0.3)
    }
}

/// 정보 한 줄 — 복사하면 2초 동안 초록 체크
private struct BizInfoRow: View {
    let icon: String, label: String, value: String, copy: String?
    @State private var done = 0
    @State private var copied = false
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            FTIcon(icon, 18, .ftInk3).frame(width: 40, height: 40).background(Color.ftFill, in: .rect(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 4) {
                Text(label).ft(13, .semibold, .ftHint, lh: 1.385)
                Text(value).ft(16, .semibold, .ftInk, lh: 1.5, ls: -0.32)
            }
            .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
            if let copy {
                Button {
                    UIPasteboard.general.string = value
                    FTHaptic.success()
                    done += 1
                    withAnimation(.ftSnappy) { copied = true }
                } label: {
                    ZStack {
                        FTIcon("lu-Copy", 16, .ftMute).opacity(copied ? 0 : 1).scaleEffect(copied ? 0.6 : 1)
                        FTIcon("lu-Check", 16, .ftGreen).opacity(copied ? 1 : 0).scaleEffect(copied ? 1 : 0.6)
                    }
                    .frame(width: 36, height: 36).contentShape(.rect)
                }
                .buttonStyle(FTPress()).padding(.top, 2).accessibilityLabel("\(label) \(copy)")
                .task(id: done) {
                    guard copied else { return }
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled { withAnimation(.ftSnappy) { copied = false } }
                }
            }
        }
        .padding(.vertical, 18)
    }
}
