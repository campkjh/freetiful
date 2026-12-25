import SwiftUI
import UIKit

/// 머리줄의 상대 이름 — ← 옆 왼쪽. 검색을 켜면 그 자리가 검색칸이 된다
final class ChatTitleView: UIView, UITextFieldDelegate {
    private let button = UIControl()
    private let name = UILabel(), sub = UILabel()
    private let role = ChatPillLabel()
    let field = ChatSearchField(frame: .zero)
    var onTap: (() -> Void)?

    override init(frame: CGRect) {
        super.init(frame: CGRect(x: 0, y: 0, width: 300, height: 44))
        name.font = .ft(17, .bold); name.textColor = .ftInk
        sub.font = .ft(12.5); sub.textColor = .ftHint
        [name, role, sub].forEach { $0.isUserInteractionEnabled = false; button.addSubview($0) }
        button.addAction(UIAction { [weak self] _ in self?.onTap?() }, for: .touchUpInside)
        button.isAccessibilityElement = true
        button.accessibilityTraits = .button
        addSubview(button)
        field.alpha = 0
        field.isHidden = true
        addSubview(field)
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override var intrinsicContentSize: CGSize { CGSize(width: 2000, height: 44) }
    override func sizeThatFits(_ size: CGSize) -> CGSize { CGSize(width: size.width, height: 44) }

    func show(_ who: String, role text: String?, place: String) {
        name.text = who.isEmpty ? "..." : who
        role.text = text
        role.isHidden = text == nil
        sub.text = place
        button.accessibilityLabel = [who, text ?? "", place].filter { !$0.isEmpty }.joined(separator: ", ")
        setNeedsLayout()
    }
    func search(_ on: Bool) {
        guard field.isHidden == on else { return }
        if on { field.isHidden = false; field.transform = CGAffineTransform(translationX: 18, y: 0) }
        UIView.animate(withDuration: 0.28, delay: 0, options: [.curveEaseOut, .beginFromCurrentState, .allowUserInteraction]) {
            self.field.alpha = on ? 1 : 0
            self.field.transform = .identity
            self.button.alpha = on ? 0 : 1
        } completion: { _ in if self.field.alpha == 0 { self.field.isHidden = true } }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        button.frame = bounds
        field.frame = CGRect(x: 0, y: (bounds.height - 40) / 2, width: bounds.width, height: 40)
        let pill = role.isHidden ? CGSize.zero : role.fit
        let two = !(sub.text ?? "").isEmpty
        let w = min(ceil(name.intrinsicContentSize.width), max(40, bounds.width - 4 - (pill.width > 0 ? pill.width + 6 : 0)))
        let top: CGFloat = two ? 3 : (bounds.height - 22) / 2
        name.frame = CGRect(x: 2, y: top, width: w, height: 22)
        role.frame = CGRect(x: 2 + w + 6, y: top + (22 - pill.height) / 2, width: pill.width, height: pill.height)
        sub.frame = CGRect(x: 2, y: top + 23, width: bounds.width - 4, height: 16)
        sub.isHidden = !two
    }
}

final class ChatPillLabel: UILabel {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .ft(12.5, .bold)
        textColor = .ftBlue
        textAlignment = .center
        backgroundColor = UIColor(ft: 0xE8F3FF)
        clipsToBounds = true
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    var fit: CGSize { CGSize(width: ceil(intrinsicContentSize.width) + 16, height: 20) }
    override func layoutSubviews() { super.layoutSubviews(); layer.cornerRadius = bounds.height / 2 }
}

/// 방 안 검색칸
final class ChatSearchField: UITextField {
    override init(frame: CGRect) {
        super.init(frame: frame)
        font = .ft(16, .medium)
        textColor = .ftInk
        tintColor = .ftBlue
        backgroundColor = .ftFill
        layer.cornerRadius = 14
        layer.cornerCurve = .continuous
        returnKeyType = .search
        autocorrectionType = .no
        clearButtonMode = .whileEditing
        attributedPlaceholder = NSAttributedString(string: "대화 내용 검색", attributes: [.font: UIFont.ft(16), .foregroundColor: UIColor.ftHint])
        let icon = UIImageView(image: ChatGlyph.image("ic-HeaderSearch", 18, .ftHint))
        icon.contentMode = .center
        icon.frame = CGRect(x: 0, y: 0, width: 40, height: 40)
        leftView = icon
        leftViewMode = .always
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
    override func leftViewRect(forBounds bounds: CGRect) -> CGRect { CGRect(x: 0, y: 0, width: 40, height: bounds.height) }
}

/// 머리줄 아래 — 거래 카드 · 칩 · 안전결제 띠 · 공지. 흰 바탕이 화면 맨 위까지 이어져 대화가 비치지 않는다
struct ChatRoomHead: View {
    let model: ChatRoomModel
    /// 낮은 화면에서 키보드가 뜨면 거래 카드만 남긴다
    var compact = false

    private var thread: ChatThread { model.thread }
    private var deal: ChatDeal { ChatDeal(match: thread.match, quote: thread.quote) }

    var body: some View {
        let deal = deal
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    if deal.exists { card(deal) }
                    if !compact { chips(deal) }
                }
                .frame(maxWidth: 680).frame(maxWidth: .infinity)
                if !compact { safety }
            }
            .background(Color.white.ignoresSafeArea(edges: [.top, .horizontal]))
            if let notice = model.notice { bar(notice).transition(.move(edge: .top).combined(with: .opacity)) }
        }
        .clipShape(SideClip())
        .animation(.ftSnappy, value: compact)
        .animation(.ftSnappy, value: deal.exists)
        .animation(.ftSnappy, value: model.notice)
    }

    /// 옆 기둥 밑으로는 넘어가지 않게(위로는 흰 바탕이 화면 끝까지)
    private struct SideClip: Shape { func path(in r: CGRect) -> Path { Path(CGRect(x: r.minX, y: r.minY - 300, width: r.width, height: r.height + 300)) } }

    private func card(_ deal: ChatDeal) -> some View {
        HStack(spacing: 12) {
            let mine = FTSession.shared.user?.image
            ChatThumb(src: thread.iAmPro == true ? (mine ?? thread.partner.image) : thread.partner.image)
            VStack(alignment: .leading, spacing: 1) {
                (Text(deal.stage + " ").font(.ft(15.5, .bold)) + Text(deal.eventName) + Text(deal.plan.map { " · \($0)" } ?? "").foregroundColor(.ftHint))
                    .ft(15.5, .regular, lh: 1.375).lineLimit(1)
                (Text(deal.amount.map { "\($0.comma)원" } ?? "견적 전").font(.ft(15.5, .bold)) + Text(deal.schedule.isEmpty ? "" : " (\(deal.schedule))").foregroundColor(.ftHint))
                    .ft(15.5, .regular, lh: 1.375).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10)
        .accessibilityElement(children: .combine)
    }

    private struct Chip: Identifiable { let id: String; let title: String; let icon: String; let run: () -> Void }

    @ViewBuilder
    private func chips(_ deal: ChatDeal) -> some View {
        let list = chipList(deal)
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list) { chip in
                        Button { FTHaptic.tap(); chip.run() } label: {
                            HStack(spacing: 6) {
                                Image(uiImage: ChatGlyph.image("icon-chat-kr-\(chip.icon)", 18, .ftInk) ?? UIImage())
                                Text(chip.title).ft(15, .bold)
                            }
                            .padding(.horizontal, 14).frame(height: 44)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1))
                        }
                        .buttonStyle(FTPress(scale: 0.97))
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 12)
            }
            .chatPlainEdges()
            .transition(.opacity)
        }
    }
    private func chipList(_ deal: ChatDeal) -> [Chip] {
        var out: [Chip] = []
        let phone = deal.phone
        if thread.isPro, !phone.isEmpty {
            out.append(Chip(id: "call", title: FTPhone.pretty(phone), icon: "call") { FTNav.shared.openExternal("tel:\(phone)") })
        }
        if thread.isPro { out.append(Chip(id: "send", title: "견적서 보내기", icon: "quote") { model.writeQuote() }) }
        if deal.quote.isObject { out.append(Chip(id: "view", title: "견적서 보기", icon: "quote") { model.showLatestQuote() }) }
        if !deal.schedule.isEmpty { out.append(Chip(id: "day", title: "일정 \(deal.schedule)", icon: "calendar") { if deal.quote.isObject { model.showLatestQuote() } }) }
        if thread.iAmPro == false { out.append(Chip(id: "profile", title: "프로필 보기", icon: "person") { model.openPartner() }) }
        return out
    }

    private var safety: some View {
        Button { FTHaptic.tap(); model.nav?.push("/safe-payment") } label: {
            HStack(spacing: 10) {
                Image(uiImage: ChatGlyph.image("icon-chat-kr-shield", 20, .ftBlue) ?? UIImage())
                Text("프리티풀 안전결제로 안전하게 예약하세요").ft(15, .medium, Color(ft: 0x1B64DA)).lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color(ft: 0x1B64DA))
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
            .background(Color(ft: 0xEEF4FF).ignoresSafeArea(edges: .horizontal))
            .overlay(alignment: .top) { Rectangle().fill(Color(ft: 0xE3EDFC)).frame(height: 1).ignoresSafeArea(edges: .horizontal) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color(ft: 0xE3EDFC)).frame(height: 1).ignoresSafeArea(edges: .horizontal) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .transition(.opacity)
    }

    private func bar(_ notice: ChatRoomModel.Notice) -> some View {
        HStack(spacing: 10) {
            Image(uiImage: ChatGlyph.image("icon-chat-kr-pin", 18, UIColor(ft: 0xD97706)) ?? UIImage())
            VStack(alignment: .leading, spacing: 1) {
                Text("공지 · \(notice.name)").ft(11, .bold, Color(ft: 0xB45309))
                Text(notice.text).ft(13, .regular, .ftInk2).lineLimit(1)
            }
            Spacer(minLength: 0)
            Button { model.unpin() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.ftHint).frame(width: 40, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("공지 해제")
        }
        .padding(.leading, 14).padding(.trailing, 2).frame(height: 48)
        .background(Color(ft: 0xFFFBEB), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(ft: 0xFDE68A), lineWidth: 1))
        .contentShape(Rectangle())
        .onTapGesture { Task { await model.find(notice.id) } }
        .padding(.horizontal, 12).padding(.top, 8)
        .frame(maxWidth: 680).frame(maxWidth: .infinity)
    }
}

/// 거래 카드의 네모 사진
struct ChatThumb: View {
    let src: String?
    var width: CGFloat = 46
    var height: CGFloat = 46
    var radius: CGFloat = 8
    var body: some View {
        Group {
            if let s = ChatFace.src(src) { FTImage(s, side: max(width, height), anchor: UnitPoint(x: 0.5, y: 0.25), placeholder: Color(ft: 0xF2F3F5)) }
            else { Image(uiImage: ChatFace.blank).resizable().scaledToFill() }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .accessibilityHidden(true)
    }
}
