import SwiftUI

/// 사회자 배정 보드(웹 SceneIntro.parts.tsx BoardListCard · ScheduleBoardScreen) — 엔터프라이즈 칸의 앱 화면
struct BizBoardCard: View {
    private typealias B = BizCopy.Intro.EnterpriseBoard
    /// 모바일 카드용(줄 간격 좁힘)
    var compact = false
    /// 줄이 차례로 들어오고 체크가 톡
    var animate = false
    static func height(_ compact: Bool) -> CGFloat { (compact ? 46 : 56) + CGFloat(BizCopy.Intro.EnterpriseBoard.rows.count) * (compact ? 42 : 50) + 6 }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                BizAvatar(size: compact ? 28 : 30)
                two(B.team.now, 13.5, B.teamSub.now, 11, .ftSub)
            }
            .frame(height: compact ? 46 : 56)
            ForEach(Array(B.rows.enumerated()), id: \.offset) { i, r in
                row(i, r).frame(height: compact ? 42 : 50).overlay(alignment: .top) { Color.ftFill.frame(height: 1) }.bizSlot(i, still: !animate)
            }
        }
        .padding(.horizontal, 14).padding(.bottom, 6)
        .frame(height: Self.height(compact), alignment: .top)
        .background(.white, in: .rect(cornerRadius: 18, style: .circular))
    }
    private func row(_ i: Int, _ r: (m: BizText, d: String, title: BizText, sub: BizText, changed: Bool)) -> some View {
        let picked = r.m == B.rows[0].m && Double(r.d) == B.pick, side: CGFloat = compact ? 34 : 38, violet = Color(ft: 0x6B5CE7)
        return HStack(spacing: 10) {
            VStack(spacing: 0) {
                Text(r.m.now).ft(9.5, .semibold, picked ? .ftBlue : .ftHint, ls: -0.1)
                Text(r.d).ft(14.5, .bold, picked ? Color(ft: 0x1B64DA) : .ftInk, ls: -0.2).monospacedDigit()
            }
            .frame(width: side, height: side)
            .background(picked ? Color.ftBlueSoft : .ftFill, in: .rect(cornerRadius: 11, style: .circular))
            two(r.title.now, 12.5, r.sub.now, 10.5, r.changed ? violet : .ftHint, weight: .semibold, color: .ftInk2)
            HStack(spacing: 4) {
                BizCheckDot(size: 13, color: r.changed ? violet : Color(ft: 0x3180F7)).bizCheckPop(i, still: !animate)
                Text((r.changed ? B.changed : B.assigned).now).ft(11, .semibold, r.changed ? violet : .ftBlue, ls: -0.1).fixedSize()
            }
            .padding(.leading, 4).padding(.trailing, 8).frame(height: 22)
            .background(Color(ft: r.changed ? 0xF3F0FF : 0xF2F7FF), in: .capsule)
        }
    }
    private func two(_ a: String, _ s1: CGFloat, _ b: String, _ s2: CGFloat, _ c2: Color, weight: FTWeight = .bold, color: Color = .ftInk) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(a).ft(s1, weight, color, lh: 1.3, ls: weight == .bold ? -0.3 : -0.2).lineLimit(1)
            Text(b).ft(s2, .regular, c2, lh: 1.35, ls: -0.1).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 배정 현황 화면 전체(상태줄 아래 332×715)
struct BizBoardScreen: View {
    private typealias B = BizCopy.Intro.EnterpriseBoard
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                BizGlyph(d: "M13.6 4.6 7.2 11l6.4 6.4", box: 22, size: 22, color: .ftInk, line: 2)
                Text(B.title.now).ft(16, .bold, .ftInk, ls: -0.3).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                BizCalendarIcon(size: 20, color: .ftInk3)
            }
            .padding(.horizontal, 12).frame(height: 50).background(.white)
            VStack(spacing: 0) {
                week.padding(.top, 10)
                HStack(spacing: 6) {
                    ForEach(Array(B.filters.enumerated()), id: \.offset) { i, f in
                        Text(f.now).ft(12, .semibold, i == 0 ? .white : .ftInk3, ls: -0.2).fixedSize().padding(.horizontal, 12).frame(height: 30).background(i == 0 ? Color.ftInk : .white, in: .capsule)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading).clipped().padding(.top, 12)
                BizBoardCard().padding(.top, 12)
                note.padding(.top, 10)
            }
            .padding(.horizontal, 12)
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                BizGlyph(d: "M8 3v10M3 8h10", box: 16, size: 16, line: 1.9)
                Text(B.send.now).ft(14.5, .bold, .white, ls: -0.3).lineLimit(1)
            }
            .frame(maxWidth: .infinity).frame(height: 46).background(Color(ft: 0x3180F7), in: .rect(cornerRadius: 14, style: .circular))
            .padding(.horizontal, 12).padding(.bottom, 20)
        }
        .frame(width: 332, height: 715).background(Color.ftFill)
    }
    private var week: some View {
        let names = B.weekdays.now.split(separator: " ").map(String.init)
        return VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(B.month.now).ft(13.5, .bold, .ftInk, ls: -0.3).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                BizGlyph(d: "M8.6 3.2 4.8 7l3.8 3.8", color: .ftMute, line: 1.7)
                BizGlyph(d: "M5.4 3.2 9.2 7l-3.8 3.8", color: .ftInk3, line: 1.7)
            }
            .frame(height: 20)
            HStack(spacing: 0) {
                ForEach(Array(B.week.enumerated()), id: \.offset) { i, d in
                    VStack(spacing: 2) {
                        Text(i < names.count ? names[i] : "").ft(10, .regular, .ftHint, ls: 0).frame(height: 14)
                        Text("\(Int(d))").ft(12.5, .semibold, d == B.pick ? .white : .ftInk2, ls: 0).monospacedDigit().frame(width: 26, height: 26).background(d == B.pick ? Color(ft: 0x3180F7) : .clear, in: .circle)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.horizontal, 12).padding(.top, 10).frame(height: 84, alignment: .top).background(.white, in: .rect(cornerRadius: 16, style: .circular))
    }
    private var note: some View {
        HStack(spacing: 10) {
            BizGlyph(d: "M12.6 6.2A4.9 4.9 0 0 0 3.7 5M3.4 9.8a4.9 4.9 0 0 0 8.9 1.2M12.9 2.9v3.4H9.5M3.1 13.1V9.7h3.4", box: 16, size: 16, color: .ftBlue, line: 1.6).frame(width: 30, height: 30).background(Color.ftBlueSoft, in: .circle)
            VStack(alignment: .leading, spacing: 1) {
                Text(B.note.now).ft(13, .bold, .ftInk, lh: 1.35, ls: -0.3).lineLimit(1)
                Text(B.noteSub.now).ft(11, .regular, .ftSub, lh: 1.35, ls: -0.1).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 14).frame(height: 56).background(.white, in: .rect(cornerRadius: 16, style: .circular))
    }
}
