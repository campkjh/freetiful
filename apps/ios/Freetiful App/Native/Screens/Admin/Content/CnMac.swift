import SwiftUI
import UniformTypeIdentifiers

// 맥 — 콘텐츠 화면의 조각. 웹 ad3.css 의 치수 그대로(아이폰에서는 쓰지 않는다)

/// 거르기 조각 하나 — 조절 칸이면 묶음(rail), 좁은 막대면 걸린 칩
struct CnRail<Rail: View>: View {
    var chip: String?
    var clear: (() -> Void)?
    let rail: Rail
    @Environment(\.adFilterLook) private var look
    init(chip: String? = nil, clear: (() -> Void)? = nil, @ViewBuilder rail: () -> Rail) { self.chip = chip; self.clear = clear; self.rail = rail() }
    var body: some View { if look == .rail { rail } else if let chip { DASetChip(chip, clear) } }
}
/// 줄 고르기 묶음(CtlRows) — base 가 있으면 막대에 늘 보인다
struct CnRows: View {
    let title: String
    var help: String?
    let options: [(id: String, title: String, count: Int?)]
    @Binding var value: String
    var base: String?
    var body: some View {
        let rest = base ?? options.first?.id ?? "", now = options.first { $0.id == value }
        CnRail(chip: base != nil || value != rest ? now?.title : nil, clear: value == rest ? nil : { value = rest }) {
            DAGroup(title, help: help) {
                VStack(spacing: 6) {
                    ForEach(options, id: \.id) { o in
                        DAPickRow(title: o.title, count: o.count?.comma, on: o.id == value) {
                            guard o.id != value else { return }
                            FTHaptic.select(); withAnimation(DA.ease) { value = o.id }
                        }
                    }
                }
            }
        }
    }
}
/// 묶음 제목 오른쪽의 회색 글자 단추(관리 · 모두 보기)
struct CnMore: View {
    let title: String
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        Button(action: tap) { Text(title).ft(12.5, .medium, over ? DA.ink : DA.mute).frame(height: 20).contentShape(Rectangle()) }.buttonStyle(.plain).onHover { over = $0 }
    }
}
/// 묶음 아래의 작은 단추 — 맥은 웹 Hb 32, 아이폰은 유리 알약
struct CnSmall: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) { self.title = title; self.action = action }
    var body: some View { if AdLook.desk { DAButton(title, action: action) } else { FTPill(title: title, height: 38, action: action) } }
}
/// 작은 빈 칸(ad3-empty mini)
struct CnNone: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        if AdLook.desk { Text(text).ft(15, .semibold, DA.ink).frame(maxWidth: .infinity).padding(.vertical, 26).padding(.horizontal, 12) }
        else { Text(text).ft(15, .medium, .ftHint) }
    }
}
/// 여러 줄 글 칸(ad3-in area) — 글자 수를 넘기지 않는다
struct CnArea: View {
    let placeholder: String
    @Binding var text: String
    let lines: Int
    let limit: Int
    @FocusState private var on: Bool
    init(_ placeholder: String, _ text: Binding<String>, lines: Int, limit: Int) { self.placeholder = placeholder; _text = text; self.lines = lines; self.limit = limit }
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(DA.dis), axis: .vertical)
            .textFieldStyle(.plain).ft(14, .medium, DA.ink, lh: 1.55).lineLimit(lines...).focused($on)
            .frame(maxWidth: .infinity, minHeight: max(76, CGFloat(lines) * 22.3), alignment: .topLeading)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .background(.white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1).allowsHitTesting(false) }
            .contentShape(shape).onTapGesture { on = true }.animation(.easeOut(duration: 0.18), value: on)
            .onChange(of: text) { _, next in if next.count > limit { text = String(next.prefix(limit)) } }
    }
}
/// 글 한 줄 칸 — 글자 수를 넘기지 않는다
struct CnLine: View {
    let placeholder: String
    @Binding var text: String
    let limit: Int
    init(_ placeholder: String, _ text: Binding<String>, limit: Int) { self.placeholder = placeholder; _text = text; self.limit = limit }
    var body: some View {
        DAInput(placeholder, $text).onChange(of: text) { _, next in if next.count > limit { text = String(next.prefix(limit)) } }
    }
}
/// 추천 칩 34 · r10(ad3-picks) — faint = 회색 작은 글(다른 추천)
struct CnPickChip: View {
    let title: String
    var on = false
    var faint = false
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        Button(action: tap) {
            Text(title).ft(faint ? 12 : 13.5, on ? .semibold : .medium, faint ? DA.mute : on ? DA.dark : DA.text).lineLimit(1).fixedSize().padding(.horizontal, 12).frame(height: 34)
                .background(over ? Color(ft: 0xFAFAFB) : .white, in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(DAPress()).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 휴대폰 이름표 옆 두 칸 고르기 32
struct CnMiniSeg: View {
    let items: [(value: String, label: String)]
    @Binding var value: String
    init(items: [(String, String)], value: Binding<String>) { self.items = items.map { (value: $0.0, label: $0.1) }; _value = value }
    var body: some View {
        HStack(spacing: -1) {
            ForEach(Array(items.enumerated()), id: \.element.value) { i, it in
                let on = it.value == value, a: CGFloat = i == 0 ? 10 : 0, b: CGFloat = i == items.count - 1 ? 10 : 0
                let shape = UnevenRoundedRectangle(topLeadingRadius: a, bottomLeadingRadius: a, bottomTrailingRadius: b, topTrailingRadius: b, style: .continuous)
                Button { withAnimation(DA.ease) { value = it.value } } label: {
                    HStack(spacing: 5) { if on { Mo("check-large", 13, DA.ink).transition(.opacity.combined(with: .scale(scale: 0.4))) }; Text(it.label).ft(13, on ? .semibold : .medium, on ? DA.ink : DA.mute).lineLimit(1) }
                        .frame(maxWidth: .infinity).frame(height: 32).background(on ? .white : .white.opacity(0.7), in: shape).overlay { shape.strokeBorder(on ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
                }
                .buttonStyle(.plain).zIndex(on ? 1 : 0).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

/// 휴대폰 한 대 — 375 폭으로 그려 놓고 자리에 맞춰 통째로 줄인다(웹 Phone). 안은 읽기만
struct CnPhone<Side: View, Bar: View, Content: View>: View {
    var label = "미리보기"
    /// 바뀌면 맨 위로
    let topKey: String
    let side: Side
    let bar: Bar
    let content: Content
    init(_ label: String = "미리보기", topKey: String, @ViewBuilder side: () -> Side, @ViewBuilder bar: () -> Bar, @ViewBuilder content: () -> Content) {
        self.label = label; self.topKey = topKey; self.side = side(); self.bar = bar(); self.content = content()
    }
    var body: some View {
        GeometryReader { box in
            let w = max(120, box.size.width - 48 - 24), h = max(320, box.size.height - 52 - 55)
            let k = min(max(0.62, min(1, w / 375, h / 700)), w / 375), tall = min(h, 780 * k)
            frame(k, tall).position(x: box.size.width / 2, y: box.size.height / 2)
        }
    }
    private func frame(_ k: CGFloat, _ tall: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        return VStack(spacing: 0) {
            HStack(spacing: 8) { Text(label).ft(13, .medium, DA.sub); Spacer(minLength: 0); side }.padding(.leading, 10).padding(.trailing, 2).frame(width: 375 * k, height: 42)
            screen(tall / k)
                .frame(width: 375, height: tall / k)
                .scaleEffect(k, anchor: .topLeading)
                .frame(width: 375 * k, height: tall, alignment: .topLeading)
                .background(Color.white).clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .padding(.horizontal, 11).padding(.bottom, 11)
        .background { shape.fill(Color(ft: 0xEFEFF2)).shadow(color: Color(ft: 0x14183C, 0.10), radius: 35, y: 24) }
        .overlay { shape.strokeBorder(Color(ft: 0xE9E9EE), lineWidth: 1).allowsHitTesting(false) }
        .fixedSize()
    }
    private func screen(_ height: CGFloat) -> some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }.frame(width: 375, alignment: .topLeading).allowsHitTesting(false).id("위")
            }
            .scrollIndicators(.never)
            .safeAreaInset(edge: .top, spacing: 0) { bar.frame(width: 375, height: 54, alignment: .leading).background(Color.white) }
            .onChange(of: topKey) { _, _ in withAnimation(DA.ease) { reader.scrollTo("위", anchor: .top) } }
        }
    }
}
/// 피드의 다른 글 자리
struct CnGhost: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(Color(ft: 0xF2F4F6)).frame(width: 42, height: 42)
            GeometryReader { box in
                VStack(alignment: .leading, spacing: 8) {
                    line(box.size.width * 0.38); line(box.size.width * 0.22)
                    line(box.size.width * 0.90).padding(.top, 6); line(box.size.width * 0.64)
                }
                .padding(.top, 8)
            }
            .frame(height: 82)
        }
        .padding(.top, 20)
        .overlay(alignment: .top) { Color(ft: 0xF2F4F6).frame(height: 1) }
        .padding(.top, 20)
        .accessibilityHidden(true)
    }
    private func line(_ w: CGFloat) -> some View { RoundedRectangle(cornerRadius: 6).fill(Color(ft: 0xF2F4F6)).frame(width: w, height: 11) }
}

/// 예약 날짜 · 시각 두 칸 36(한국 시각) — 웹 When
struct CnWhenRow: View {
    @Binding var date: Date
    @State private var open = false
    private var day: Binding<String> {
        Binding(get: { AdText.ymd(date) }, set: { next in
            guard let to = AdText.date(next) else { return }
            var cal = Calendar(identifier: .gregorian); cal.timeZone = FTDate.seoul
            let at = cal.dateComponents([.hour, .minute], from: date)
            date = cal.date(bySettingHour: at.hour ?? 0, minute: at.minute ?? 0, second: 0, of: to) ?? date
        })
    }
    var body: some View {
        CnSplit(left: 1.25, gap: 6) { DADate("날짜", day, long: true, must: true); time }
    }
    private var time: some View {
        let shape = RoundedRectangle(cornerRadius: 10, style: .continuous)
        return Button { open = true } label: {
            HStack(spacing: 6) {
                Text(FTDate.text(date, "a hh:mm")).ft(14, .medium, DA.ink).monospacedDigit().lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                CnClock().stroke(DA.ink, style: StrokeStyle(lineWidth: 1.4, lineCap: .round, lineJoin: .round)).frame(width: 13, height: 13).accessibilityHidden(true)
            }
            .padding(.horizontal, 12).frame(height: 36).background(.white, in: shape).overlay { shape.strokeBorder(open ? DA.dark : DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(.plain).accessibilityLabel("올릴 시각").accessibilityValue(FTDate.text(date, "a h:mm"))
        .popover(isPresented: $open) {
            FTDatePicker(date: $date, mode: .time, style: .wheels).menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).padding(14).presentationCompactAdaptation(.popover)
        }
    }
}
/// 시각 칸의 선 시계
private struct CnClock: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(ellipseIn: r)
        p.move(to: CGPoint(x: r.midX, y: r.minY + r.height * 0.24))
        p.addLine(to: CGPoint(x: r.midX, y: r.midY))
        p.addLine(to: CGPoint(x: r.midX + r.width * 0.2, y: r.midY + r.height * 0.12))
        return p
    }
}
/// 두 칸을 몫대로 나눈다
struct CnSplit: Layout {
    var left: CGFloat = 1
    var gap: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let w = proposal.width ?? 280
        return CGSize(width: w, height: zip(subviews, widths(w)).map { $0.sizeThatFits(.init(width: $1, height: nil)).height }.max() ?? 0)
    }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = b.minX
        for (v, w) in zip(subviews, widths(b.width)) { v.place(at: CGPoint(x: x, y: b.minY), proposal: .init(width: w, height: b.height)); x += w + gap }
    }
    private func widths(_ w: CGFloat) -> [CGFloat] { let a = ((w - gap) * left / (left + 1)).rounded(); return [a, w - gap - a] }
}

/// 사진 칸(웹 Photos) — 누르면 맨 앞(대표)으로, 끌면 순서가 바뀌고, 파일을 끌어다 놓으면 올라간다
struct CnDeskPhotos: View {
    @Binding var items: [String]
    let max: Int
    let busy: Bool
    let add: () -> Void
    let drop: ([NSItemProvider]) -> Void
    @State private var dragging: String?
    @State private var aimed = false
    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.element) { i, src in
                CnDeskPhoto(src: src, first: i == 0) { FTHaptic.select(); items.remove(at: i); items.insert(src, at: 0) } drop: { items.removeAll { $0 == src } }
                    .opacity(dragging == src ? 0.35 : 1)
                    .onDrag { dragging = src; return NSItemProvider(object: src as NSString) }
                    .onDrop(of: [.text], delegate: CnPhotoDrop(src: src, items: $items, dragging: $dragging))
            }
            if items.count < max {
                Button { add() } label: {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(DA.fill).aspectRatio(1, contentMode: .fit)
                        .overlay {
                            VStack(spacing: 4) {
                                if busy { ProgressView().controlSize(.small) } else { Mo("plus", 18, DA.sub) }
                                Text(busy ? "올리는 중" : "\(items.count)/\(max)").ft(12, .medium, DA.sub).monospacedDigit()
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(DAPress()).disabled(busy).accessibilityLabel("사진 올리기")
            }
        }
        .animation(.ftSpring, value: items)
        .padding(4).background(aimed ? Color(ft: 0xF5F9FF) : .clear, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { if aimed { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.ftBlue, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])) } }
        .padding(-4)
        .onDrop(of: [.image, .fileURL], isTargeted: $aimed) { list in
            guard dragging == nil, !busy, items.count < max else { return false }
            drop(list); return true
        }
    }
}
private struct CnDeskPhoto: View {
    let src: String
    let first: Bool
    let lead: () -> Void
    let drop: () -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        Button { if !first { lead() } } label: {
            Color(ft: 0xF4F4F6).aspectRatio(1, contentMode: .fit).overlay { FTImage(src, side: 120) }.clipShape(shape)
                .overlay { shape.strokeBorder(first ? DA.dark : Color(ft: 0x14183C, 0.06), lineWidth: first ? 1.5 : 1) }
                .overlay(alignment: .bottomLeading) {
                    if first { Text("대표").ft(11, .semibold, .white).padding(.horizontal, 6).frame(height: 19).background(DA.ink.opacity(0.82), in: RoundedRectangle(cornerRadius: 6, style: .continuous)).padding(6) }
                }
        }
        .buttonStyle(DAPress()).help(first ? "대표 사진" : "누르면 맨 앞으로").accessibilityLabel(first ? "대표 사진" : "사진, 눌러서 대표로")
        .overlay(alignment: .topTrailing) {
            Button(action: drop) { Mo("x", 12, .white).frame(width: 22, height: 22).background(DA.ink.opacity(0.62), in: Circle()).padding(5).contentShape(Rectangle()) }
                .buttonStyle(DAPress(scale: 0.9)).accessibilityLabel("사진 빼기")
        }
    }
}
/// 끌어다 놓은 파일에서 사진을 꺼낸다(긴 변 1600 · JPEG)
enum CnDropped {
    static func pictures(_ list: [NSItemProvider], limit: Int) async -> [FTPicked] {
        var out: [FTPicked] = []
        for one in list.prefix(limit) {
            guard let data = await data(one), let image = UIImage(data: data) else { continue }
            let side = Swift.max(image.size.width, image.size.height), k = Swift.min(1, 1600 / Swift.max(side, 1))
            let size = CGSize(width: (image.size.width * k).rounded(), height: (image.size.height * k).rounded())
            let format = UIGraphicsImageRendererFormat(); format.scale = 1; format.opaque = true
            let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in UIColor.white.setFill(); UIRectFill(CGRect(origin: .zero, size: size)); image.draw(in: CGRect(origin: .zero, size: size)) }
            guard let jpeg = small.jpegData(compressionQuality: 0.86) else { continue }
            out.append(FTPicked(image: small, data: jpeg, bytes: jpeg.count))
        }
        return out
    }
    private static func data(_ one: NSItemProvider) async -> Data? {
        if one.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            return await withCheckedContinuation { done in _ = one.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in done.resume(returning: data) } }
        }
        let url: URL? = await withCheckedContinuation { done in _ = one.loadObject(ofClass: URL.self) { url, _ in done.resume(returning: url) } }
        guard let url else { return nil }
        let open = url.startAccessingSecurityScopedResource()
        defer { if open { url.stopAccessingSecurityScopedResource() } }
        return try? Data(contentsOf: url)
    }
}
