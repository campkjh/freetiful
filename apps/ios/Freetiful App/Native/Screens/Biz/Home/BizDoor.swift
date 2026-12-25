import SwiftUI

/// ④ 웨딩홀(웹 SceneDoor) — 넓은 화면은 연회장 문을 밀고 들어가는 사진 이어 보기, 폰은 웹 모바일처럼 제목 두 줄만
struct BizDoorScene: View {
    @Environment(\.bizBox) private var box
    private var lines: [String] { [BizCopy.Door.line1.now, BizCopy.Door.line2.now] }
    var body: some View {
        if box.wide { BizDoorWide(lines: lines) } else {
            BizInView(0.14) { on in
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                        Text(l).ft(36, .bold, Color(ft: 0x191F28), lh: 1.28, ls: -0.72).frame(maxWidth: .infinity, alignment: .leading)
                            .bizRise(on, blur: 16, delay: Double(i) * 0.067)
                    }
                }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            }
            .padding(.horizontal, 20).padding(.bottom, 24)
            .background { Color.white.ftUnderRail() }
            .bizAnchor("dock-door")
        }
    }
}

/// 진행률 0~1 — 무대 위 끝이 화면 가운데를 지날 때부터 붙음이 끝날 때까지
private func door(_ rel: CGFloat, _ h: CGFloat) -> CGFloat { (rel + h / 2) / (h * 4.5) }
private func veil(_ p: CGFloat) -> CGFloat { 1 - BZ.inOut(BZ.seg(p, 0.25, 0.4)) }
private func wash(_ p: CGFloat) -> CGFloat { BZ.inOut(BZ.seg(p, 0.875, 0.9146)) }

private struct BizDoorWide: View {
    let lines: [String]
    @State private var track = BizTrack()
    @State private var reel = BizReel("biz-hall", 59)
    @Environment(\.bizBox) private var box
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let h = box.h
        BizPinned(track: track, height: still ? h : h * 5) {
            stage.bizScrub(track) { [still] rel in BizPose(opacity: !still && door(rel, h) >= 0.99995 ? 0 : 1) }
        }
        .allowsHitTesting(false)
        .bizAnchor("dock-door")
        .bizShade("door") { [still] rel in still || (veil(door(rel, h)) < 0.5 && wash(door(rel, h)) < 0.5) }
        // 다음(예약) 장면이 마지막 한 화면에 겹쳐 올라온다 — 무대가 숨으면 같은 자리의 폰이 이어받는다
        .padding(.bottom, still ? 0 : -h)
        .onChange(of: track.near, initial: true) { _, on in reel.open(on) }
    }

    private var stage: some View {
        let h = box.h, still = still
        // 기둥 밑까지 덮으면서 가운데는 글과 맞게
        let k = max((box.w + box.rail * 2) / 1280, h / 720), dw = 1280 * k, dh = 720 * k, u = dh / 900
        let cw = min(dw * 0.3825, box.w * 0.62), ch = cw / 1.53, low = dh * 0.0856
        let index: (CGFloat) -> Int = { still ? 40 : Int((58 * BZ.seg(door($0, h), 0.24, 0.9)).rounded()) }
        return ZStack {
            Color.white.ftUnderRail()
            BizReelScrub(reel: reel, track: track, frame: index).frame(width: dw, height: dh)
                .bizScrub(track) { rel in BizPose(scale: still ? 1 : 1 + 0.08 * BZ.inn(BZ.seg(door(rel, h), 0.84, 1))) }
            if !still {
                Color.white.ftUnderRail().bizScrub(track) { BizPose(opacity: veil(door($0, h))) }
                // 떨어져 앉는 사진 카드 — 뒤 사진과 같은 자리의 같은 그림이라 막이 걷히면 이음매가 없다
                BizReelScrub(reel: reel, track: track, frame: index).frame(width: dw, height: dh).offset(y: -low)
                    .frame(width: cw + 40, height: ch + 40).clipped()
                    .bizScrub(track) { BizPose(blur: Drop.at(door($0, h)).blur * u) }
                    .frame(width: cw, height: ch).background(.white).clipShape(.rect(cornerRadius: 22 * u, style: .circular))
                    .background {
                        RoundedRectangle(cornerRadius: 22 * u, style: .circular).fill(.white).shadow(color: Color(ft: 0x141820, 0.2), radius: 28 * u, x: 14 * u, y: 26 * u)
                            .bizScrub(track) { let p = door($0, h); return BizPose(opacity: BZ.seg(p, 0.13, 0.18) * veil(p)) }
                    }
                    .bizScrub(track) { let p = door($0, h), d = Drop.at(p); return BizPose(y: d.y * u, opacity: veil(p) > 0.002 ? d.opacity : 0) }
                    .offset(y: low)
            }
            words.frame(maxHeight: .infinity, alignment: .top).padding(.top, h * 0.22222)
            if !still { phone }
        }
        .frame(width: box.w, height: h)
    }

    private var words: some View {
        let size = BZ.clamp(box.w * 0.03889, 40, 64)
        return ZStack {
            if still {
                VStack(spacing: 0) { ForEach(lines, id: \.self) { Text($0).ft(size, .bold, .white, lh: 1.2, ls: 0).shadow(color: .black.opacity(0.18), radius: 16, y: 8) } }
            } else {
                line(0, size)
                line(1, size)
            }
        }
        .accessibilityElement().accessibilityLabel(lines.joined(separator: " ")).accessibilityAddTraits(.isHeader)
    }
    private func line(_ i: Int, _ size: CGFloat) -> some View {
        let list = lines[i].split(separator: " ").map(String.init), keys = WordKey.list(list.count, i == 0 ? 0 : 0.41, i == 0 ? 0.39 : 0.67)
        return HStack(spacing: size * 0.3214) {
            ForEach(Array(list.enumerated()), id: \.offset) { n, w in DoorWord(track: track, text: w, key: keys[n], size: size, h: box.h, first: i == 0) }
        }
    }

    /// 끝 — 사진 위로 폰 화면이 씻겨 들어오고, 폰이 7.2 → 1 배로 줄어 예약 장면의 첫 자리에 앉는다
    private var phone: some View {
        let h = box.h, k = BizDesk.k(box)
        return ZStack {
            Color.white.ftUnderRail()
            BizDeskPhone { BizPicture(name: BizCopy.Book.Screens.profile, side: 738, anchor: .top, load: track.near) }
                .scaleEffect(k)
                .bizScrub(track) { BizPose(scale: 1 + 6.2 * pow(1 - BZ.seg(door($0, h), 0.875, 0.9886), 2.3)) }
                .offset(y: 20 * k)
        }
        .bizScrub(track) { BizPose(opacity: wash(door($0, h))) }
        .accessibilityHidden(true)
    }
}

/// 카드 낙하 — 빠르게 떨어져 살짝 튕긴다(y 는 900 높이 기준)
private struct Drop {
    let y: CGFloat, opacity: CGFloat, blur: CGFloat
    private static let keys: [(p: CGFloat, y: CGFloat, o: CGFloat, b: CGFloat)] = [
        (0.104, -300, 0, 10), (0.112, -180, 0.5, 9), (0.116, -137, 0.85, 8), (0.137, -84, 1, 5), (0.149, -46, 1, 3), (0.161, -2, 1, 1), (0.171, 10, 1, 0), (0.182, 0, 1, 0),
    ]
    static func at(_ p: CGFloat) -> Drop {
        Drop(y: BZ.interp(keys.map { ($0.p, $0.y) }, p), opacity: BZ.interp(keys.map { ($0.p, $0.o) }, p), blur: BZ.interp(keys.map { ($0.p, $0.b) }, p))
    }
}

/// 낱말 하나의 등장 · 퇴장 구간
private struct WordKey {
    let a: CGFloat, b: CGFloat, c: CGFloat, d: CGFloat
    static func list(_ n: Int, _ inn: CGFloat, _ out: CGFloat) -> [WordKey] {
        let si = n > 1 ? min(0.035, 0.07 / CGFloat(n - 1)) : 0, so = n > 1 ? min(0.02, 0.04 / CGFloat(n - 1)) : 0
        return (0..<n).map { i in let f = CGFloat(i); return WordKey(a: inn + f * si, b: inn + f * si + 0.12, c: out + f * so, d: out + f * so + 0.08) }
    }
    func pose(_ p: CGFloat, _ fs: CGFloat) -> BizPose {
        if p < c { let e = BZ.out(BZ.seg(p, a, b)); return BizPose(y: 14 * (1 - e) * fs, scale: 0.94 + 0.06 * e, opacity: e, blur: 14 * (1 - e) * fs) }
        let x = BZ.inn(BZ.seg(p, c, d))
        return BizPose(y: -8 * x * fs, scale: 1 + 0.08 * x, opacity: 1 - x, blur: 12 * x * fs)
    }
}

private struct DoorWord: View {
    let track: BizTrack, text: String, key: WordKey, size: CGFloat, h: CGFloat, first: Bool
    var body: some View {
        let p = door(track.rel, h)
        // 첫 줄은 흰 막이 걷히는 만큼 어두운 글자 → 흰 글자
        let m = first ? 1 - BZ.seg(veil(p), 0.42, 0.6) : 1
        Text(text).ft(size, .bold, Color(red: (28 + 227 * m) / 255, green: (31 + 224 * m) / 255, blue: (37 + 218 * m) / 255), lh: 1.2, ls: 0).fixedSize()
            .shadow(color: .black.opacity(0.18 * m), radius: 16, y: 8)
            .bizPose(key.pose(p, size / 56))
    }
}
