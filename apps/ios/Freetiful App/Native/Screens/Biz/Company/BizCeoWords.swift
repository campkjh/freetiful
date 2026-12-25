import NaturalLanguage
import SwiftUI

// 낱말마다 밝아지는 글(웹의 inline-block 낱말 span) — 글은 한 덩어리 Text 로 두고 낱말 번호만 새겨, 그릴 때 낱말마다 흐림 · 투명도를 준다.
// 줄바꿈 · 읽어 주기는 보통 글과 똑같고 스크롤마다 다시 짜이지 않는다.

struct BizCeoMark: TextAttribute {
    let i: Int
    /// 형광펜 묶음 안의 낱말
    var hl = false
}

enum BizCeoSplit {
    private static let tail = CharacterSet(charactersIn: " 、。，．・：；！？）」』】〕,.!?:;)]—ー〜…%")

    /// 한 덩어리씩 움직이는 글 — 한국어 · 영어는 띄어쓰기, 일본어 · 중국어는 낱말(조사 · 문장부호는 앞에 붙인다)
    static func phrases(_ s: String, _ lang: BizLang) -> [String] {
        guard lang == .ja || lang == .zh else { return words(s) }
        let cut = NLTokenizer(unit: .word)
        cut.string = s
        cut.setLanguage(lang == .ja ? .japanese : .simplifiedChinese)
        var out: [String] = [], at = s.startIndex
        func add(_ piece: Substring) {
            guard let first = piece.unicodeScalars.first else { return }
            let glue = piece.unicodeScalars.allSatisfy(tail.contains) || (lang == .ja && (0x3040...0x309F).contains(first.value))
            if glue, !out.isEmpty { out[out.count - 1] += piece } else { out.append(String(piece)) }
        }
        cut.enumerateTokens(in: s.startIndex..<s.endIndex) { range, _ in
            add(s[at..<range.lowerBound]); add(s[range]); at = range.upperBound
            return true
        }
        add(s[at...])
        // 덩어리 가운데서는 줄이 바뀌지 않게(보이지 않는 이음표)
        return out.map { $0.contains(" ") ? $0 : $0.map(String.init).joined(separator: "\u{2060}") }
    }

    /// 차오르는 문단 — 한국어 · 영어는 띄어쓰기, 일본어 · 중국어는 글자(문장부호는 앞 글자에)
    static func fill(_ s: String, _ lang: BizLang) -> [String] {
        guard lang == .ja || lang == .zh else { return words(s) }
        var out: [String] = []
        for ch in s {
            if !out.isEmpty, ch.unicodeScalars.allSatisfy(tail.contains) { out[out.count - 1].append(ch) } else { out.append(String(ch)) }
        }
        return out
    }

    /// 빈칸은 앞 낱말 끝에 붙여 둔다(줄바꿈 자리 유지)
    private static func words(_ s: String) -> [String] {
        var out: [String] = []
        for ch in s {
            if ch == " " { if out.isEmpty { out.append(" ") } else { out[out.count - 1].append(ch) } }
            else if let last = out.last, last.last != " " { out[out.count - 1].append(ch) }
            else { out.append(String(ch)) }
        }
        return out
    }
}

struct BizCeoLook {
    var alpha: CGFloat = 1
    var blur: CGFloat = 0
    var y: CGFloat = 0
}

/// 낱말마다 모양을 달리 그린다. t 는 애니메이션으로도 스크롤로도 움직인다
struct BizCeoWordPen: TextRenderer {
    var t: CGFloat
    let look: (_ t: CGFloat, _ i: Int) -> BizCeoLook
    var animatableData: CGFloat { get { t } set { t = newValue } }
    /// 흐림 · 떠오름이 글 상자 밖에서 잘리지 않게. 옆으로 늘리면 줄바꿈 폭까지 넓어져 잰 글과 어긋난다 — 위아래만
    var displayPadding: EdgeInsets { EdgeInsets(top: 28, leading: 0, bottom: 40, trailing: 0) }

    func draw(layout: Text.Layout, in ctx: inout GraphicsContext) {
        for line in layout {
            for run in line {
                let look = look(t, run[BizCeoMark.self]?.i ?? 0)
                guard look.alpha > 0.002 else { continue }
                var pen = ctx
                if look.y != 0 { pen.translateBy(x: 0, y: look.y) }
                if look.blur > 0.05 { pen.addFilter(.blur(radius: look.blur)) }
                pen.opacity = look.alpha
                pen.draw(run)
            }
        }
    }
}

extension BizCeoSplit {
    /// 낱말 번호를 새긴 글
    static func text(_ words: [String]) -> Text {
        words.enumerated().reduce(Text(verbatim: "")) { $0 + Text(verbatim: $1.element).customAttribute(BizCeoMark(i: $1.offset)) }
    }
}

/// 여러 줄일 때 줄 길이를 고르게(웹 text-wrap: balance) — 같은 줄 수를 지키는 가장 좁은 폭
struct BizCeoBalance: Layout {
    struct Cache { var width: CGFloat = -1; var size = CGSize.zero }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    private func fit(_ width: CGFloat, _ view: LayoutSubview, _ cache: inout Cache) -> CGSize {
        if cache.width == width { return cache.size }
        let full = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
        var low = full.width * 0.4, high = full.width, best = full
        while high - low > 2 {
            let mid = (low + high) / 2, size = view.sizeThatFits(ProposedViewSize(width: mid, height: nil))
            if size.height <= full.height + 0.5, size.width <= mid + 0.5 { high = mid; best = size } else { low = mid }
        }
        cache = Cache(width: width, size: CGSize(width: min(width, ceil(max(best.width, high))), height: full.height))
        return cache.size
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        guard let view = subviews.first else { return .zero }
        guard let width = proposal.width, width.isFinite, width > 0 else { return view.sizeThatFits(proposal) }
        return fit(width, view, &cache)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// 스크롤 · 시간에 따라 낱말마다 흰색 .14 → 1, 흐림 6 → 0 으로 밝아지는 한마디(웹 cx-qw · cx-clw)
struct BizCeoGlow: ViewModifier {
    /// 0~1 — 읽는 곳이 여기뿐이라 글 본문은 다시 만들어지지 않는다
    let read: () -> CGFloat
    let look: (CGFloat, Int) -> BizCeoLook
    func body(content: Content) -> some View { content.textRenderer(BizCeoWordPen(t: read(), look: look)) }
}
