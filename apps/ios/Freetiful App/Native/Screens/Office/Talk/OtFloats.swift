import SwiftUI
import UIKit

/// 유리 알약 단추 — 나타날 때 톡 튀어나온다
class OtGlassPill: UIControl {
    let glass: ChatGlass
    private(set) var shown = false
    init(radius: CGFloat) {
        glass = ChatGlass(radius: radius, interactive: true)
        super.init(frame: .zero)
        glass.isUserInteractionEnabled = false
        addSubview(glass)
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowOpacity = 0.1; layer.shadowRadius = 9; layer.shadowOffset = CGSize(width: 0, height: 4)
        alpha = 0
        isUserInteractionEnabled = false
        isAccessibilityElement = true
        accessibilityTraits = .button
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); glass.frame = bounds }
    func show(_ on: Bool) {
        guard on != shown else { return }
        shown = on
        isUserInteractionEnabled = on
        accessibilityElementsHidden = !on
        if on, alpha == 0 { transform = CGAffineTransform(scaleX: 0.7, y: 0.7) }
        UIView.animate(springDuration: 0.32, bounce: on ? 0.24 : 0, options: [.beginFromCurrentState, .allowUserInteraction]) {
            self.alpha = on ? 1 : 0
            self.transform = on ? .identity : CGAffineTransform(scaleX: 0.82, y: 0.82)
        }
    }
    override var isHighlighted: Bool {
        didSet {
            guard shown else { return }
            UIView.animate(springDuration: 0.3, bounce: 0.2, options: [.beginFromCurrentState, .allowUserInteraction]) { self.transform = self.isHighlighted ? CGAffineTransform(scaleX: 0.95, y: 0.95) : .identity }
        }
    }
}

/// '나를 언급한 메시지 N'
final class OtMentionPill: OtGlassPill {
    private let mark = UILabel(), text = UILabel(), count = UILabel()
    init() {
        super.init(radius: 20)
        mark.text = "@"; mark.font = .ft(14, .bold); mark.textColor = .white; mark.textAlignment = .center
        mark.backgroundColor = OtColor.blue; mark.layer.cornerRadius = 13; mark.clipsToBounds = true
        text.text = "나를 언급한 메시지"; text.font = .ft(13.5, .semibold); text.textColor = OtColor.ink
        count.font = .ft(13.5, .bold); count.textColor = OtColor.blue
        [mark, text, count].forEach(glass.contentView.addSubview)
    }
    func set(_ n: Int) {
        guard n > 0 else { return }
        count.text = n > 99 ? "99+" : "\(n)"
        accessibilityLabel = "나를 언급한 메시지 \(n)개 — 누르면 그 글로 가요"
        setNeedsLayout()
    }
    var fit: CGSize { CGSize(width: 7 + 26 + 8 + ceil(text.intrinsicContentSize.width) + 8 + ceil(count.intrinsicContentSize.width) + 14, height: 40) }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = ceil(text.intrinsicContentSize.width)
        mark.frame = CGRect(x: 7, y: 7, width: 26, height: 26)
        text.frame = CGRect(x: 41, y: 0, width: w, height: bounds.height)
        count.frame = CGRect(x: 49 + w, y: 0, width: ceil(count.intrinsicContentSize.width), height: bounds.height)
    }
}

/// 아래에 온 새 글 — 얼굴 · 이름 · 글
final class OtFreshPill: OtGlassPill {
    private let face = UIImageView(), name = UILabel(), text = UILabel(), arrow = UIImageView(image: ChatGlyph.image("of-arrowDown", 16, OtColor.ink3))
    init() {
        super.init(radius: 22)
        name.font = .ft(13, .bold); name.textColor = OtColor.ink
        text.font = .ft(13); text.textColor = OtColor.ink2
        [face, name, text, arrow].forEach(glass.contentView.addSubview)
    }
    func set(_ m: OtMessage) {
        face.image = OtFaceArt.image(m.seed, 32)
        name.text = m.senderName
        text.text = (OtText.workspace(m.body)?.head ?? m.quote).replacingOccurrences(of: "\n", with: " ")
        accessibilityLabel = "새 메시지, \(m.senderName), \(text.text ?? "")"
        setNeedsLayout()
    }
    func fit(_ room: CGFloat) -> CGSize {
        CGSize(width: min(room, 6 + 32 + 8 + ceil(name.intrinsicContentSize.width) + 8 + ceil(text.intrinsicContentSize.width) + 8 + 16 + 14), height: 44)
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        let w = min(ceil(name.intrinsicContentSize.width), bounds.width * 0.4), x = 46 + w + 8
        face.frame = CGRect(x: 6, y: 6, width: 32, height: 32)
        name.frame = CGRect(x: 46, y: 0, width: w, height: bounds.height)
        text.frame = CGRect(x: x, y: 0, width: max(0, bounds.width - 38 - x), height: bounds.height)
        arrow.frame = CGRect(x: bounds.width - 30, y: (bounds.height - 16) / 2, width: 16, height: 16)
    }
}

final class OtDownPill: OtGlassPill {
    private let arrow = UIImageView(image: ChatGlyph.image("of-arrowDown", 19, OtColor.ink))
    init() {
        super.init(radius: 20)
        arrow.contentMode = .center
        glass.contentView.addSubview(arrow)
        accessibilityLabel = "맨 아래로"
    }
    override func layoutSubviews() { super.layoutSubviews(); arrow.frame = bounds }
}

/// 머리 아래 · 입력창 위의 그늘 — 방 배경색으로 옅어진다
final class OtFadeView: UIView {
    override class var layerClass: AnyClass { CAGradientLayer.self }
    private var tone = UIColor.white
    private let stops: [(CGFloat, NSNumber)]
    init(_ stops: [(CGFloat, NSNumber)]) {
        self.stops = stops
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        (layer as! CAGradientLayer).locations = stops.map(\.1)
        set(.white)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    func set(_ color: UIColor, middle: CGFloat? = nil) {
        tone = color
        let g = layer as! CAGradientLayer
        g.colors = stops.map { color.withAlphaComponent($0.0).cgColor }
        if let middle, g.locations?.count == 3 { g.locations = [0, NSNumber(value: Double(middle)), 1] }
    }
}

/// 머리 가운데 — 방 이름과 인원. 검색을 켜면 검색칸, 캡처할 때는 안내 글
final class OtTitleView: UIView {
    private let name = UILabel(), count = UILabel(), guide = UILabel(), box = UIView()
    let field = ChatSearchField(frame: .zero)
    private let spin = UIActivityIndicatorView(style: .medium)

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        name.font = .ft(18, .bold); name.textColor = OtColor.ink
        count.font = .ft(17); count.textColor = OtColor.ink3
        guide.font = .ft(17, .bold); guide.textColor = OtColor.ink; guide.textAlignment = .center
        guide.text = "캡처할 말풍선 고르기"
        guide.alpha = 0
        box.addSubview(name); box.addSubview(count)
        box.isAccessibilityElement = true
        box.accessibilityTraits = .header
        field.alpha = 0
        field.isHidden = true
        field.accessibilityLabel = "대화 내용 검색"
        spin.transform = CGAffineTransform(scaleX: 0.7, y: 0.7)
        [box, guide, field, spin].forEach(addSubview)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: CGSize { CGSize(width: 2000, height: 44) }
    override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width, height: 44) }

    func show(_ title: String, count n: Int?) {
        name.text = title
        count.text = n.map(String.init)
        box.accessibilityLabel = title + (n.map { ", 대화상대 \($0)명" } ?? "")
        setNeedsLayout()
    }
    func busy(_ on: Bool) { if on { spin.startAnimating() } else { spin.stopAnimating() }; field.clearButtonMode = on ? .never : .always }
    func mode(search: Bool, capture: Bool) {
        if search, field.isHidden { field.isHidden = false; field.transform = CGAffineTransform(translationX: 18, y: 0) }
        UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) { [self] in
            field.alpha = search ? 1 : 0
            field.transform = .identity
            guide.alpha = capture ? 1 : 0
            box.alpha = search || capture ? 0 : 1
        } completion: { _ in if self.field.alpha == 0 { self.field.isHidden = true } }
        box.accessibilityElementsHidden = search || capture
        guide.isAccessibilityElement = capture
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        box.frame = bounds; guide.frame = bounds
        field.frame = CGRect(x: 0, y: (bounds.height - 40) / 2, width: bounds.width, height: 40)
        spin.center = CGPoint(x: bounds.width - 22, y: bounds.midY)
        let c = ceil(count.intrinsicContentSize.width), w = min(ceil(name.intrinsicContentSize.width), max(40, bounds.width - 4 - (c > 0 ? c + 6 : 0)))
        name.frame = CGRect(x: 2, y: 0, width: w, height: bounds.height)
        count.frame = CGRect(x: 2 + w + 6, y: 0.5, width: c, height: bounds.height)
    }
}

/// 검색 · 캡처 때 입력창 자리에 서는 줄
struct OtFoot: View {
    let model: OtRoomModel
    static let height: CGFloat = 56
    var body: some View {
        Group {
            if model.searching { search.transition(.opacity) } else if model.picked != nil { capture.transition(.opacity) }
        }
        .frame(maxWidth: .infinity).frame(height: Self.height, alignment: .bottom)
    }

    private var searchText: String {
        if model.term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "검색어를 입력하세요" }
        if !model.hits.isEmpty { return "\(model.hitIndex + 1) / \(model.hits.count)" }
        return model.searchBusy ? "찾는 중" : "결과 없음"
    }
    private var search: some View {
        HStack(spacing: 10) {
            HStack(spacing: 0) {
                Text(searchText).ft(14, .regular, Color(uiColor: OtColor.ink2), ls: 0).monospacedDigit().contentTransition(.numericText()).animation(.ftSnappy, value: model.hitIndex)
                Spacer(minLength: 8)
                Button { FTHaptic.tap(); model.stage?.view.endEditing(true); OtRoomSheets.days(model) } label: { OfIcon("calendar31", 19).frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("날짜로 이동")
            }
            .padding(.leading, 16).padding(.trailing, 4).frame(height: 44).ftGlass(Capsule())
            HStack(spacing: 0) {
                arrow("이전 결과", up: true, on: model.hitIndex < model.hits.count - 1) { model.step(1) }
                arrow("다음 결과", up: false, on: model.hitIndex > 0) { model.step(-1) }
            }
            .padding(.horizontal, 2).frame(height: 44).ftGlass(Capsule())
        }
        .padding(.horizontal, 20)
    }
    private func arrow(_ label: String, up: Bool, on: Bool, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { OfIcon("arrowDown", 20).rotationEffect(.degrees(up ? 180 : 0)).frame(width: 42, height: 44).contentShape(Rectangle()) }
            .buttonStyle(FTPress(scale: 0.88)).disabled(!on).opacity(on ? 1 : 0.35).accessibilityLabel(label)
    }

    private var capture: some View {
        let n = model.picked?.count ?? 0
        return HStack(spacing: 8) {
            Button { FTHaptic.tap(); model.endCapture() } label: { Text("취소").ft(17, .semibold, Color(ft: 0x2272EB)).frame(maxWidth: .infinity).frame(height: 48).contentShape(Rectangle()) }
                .buttonStyle(FTPress(scale: 0.97)).background(Color(ft: 0xE8F3FF), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .containerRelativeFrame(.horizontal) { w, _ in (w - 40) / 3 }
            FTButton(n > 0 ? "\(n)개 캡처" : "말풍선을 골라 주세요", loading: model.shooting, enabled: n > 0) { model.shoot() }
        }
        .padding(.horizontal, 16)
    }
}

/// '@' 뒤에 치는 동안 뜨는 대화상대 목록
struct OtMentionList: View {
    let model: OtRoomModel
    var body: some View {
        VStack(spacing: 0) {
            ForEach(model.mentions) { pick in
                Button { FTHaptic.select(); model.stage?.insert(mention: pick.name, replacing: true) } label: { row(pick) }.buttonStyle(FTRowPress())
            }
        }
        .padding(6)
        .background(.white.opacity(0.4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .ftGlass(RoundedRectangle(cornerRadius: 16, style: .continuous), tint: .white.opacity(0.8))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .padding(.horizontal, 16)
        .accessibilityElement(children: .contain).accessibilityLabel("멘션할 대화상대")
    }
    private func row(_ pick: OtMention.Pick) -> some View {
        HStack(spacing: 10) {
            switch pick {
            case .everyone(let n):
                Text("@").ft(15, .bold, .white).frame(width: 30, height: 30).background(Color(uiColor: OtColor.blue), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                Text(OtMention.all).ft(15, .semibold)
                Text("대화상대 \(n)명 모두에게 알림").ft(12.5, .regular, Color(uiColor: OtColor.ink4)).lineLimit(1)
            case .member(let m):
                OtFace(m, 30)
                Text(m.name).ft(15, .semibold).lineLimit(1)
                Text(m.login).ft(12.5, .regular, Color(uiColor: OtColor.ink4)).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).frame(height: 46).contentShape(Rectangle())
    }
}
