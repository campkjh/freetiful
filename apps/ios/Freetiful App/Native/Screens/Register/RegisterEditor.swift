import SwiftUI
import UIKit

/// 상세설명 — 서식 막대 + 글 칸. 신청 화면은 한 상자로(쓰는 중이면 파란 테두리), 프로필 수정은 상자 없이 밑줄만(쓰는 중이면 파란 밑줄)
struct RegisterEditor: View {
    let model: RegisterEditorModel
    /// 프로필 수정의 서식 묶음(취소선 · 제목/본문 · 링크가 더 있다)
    let edit: Bool
    @State private var mounted = false
    @Environment(\.ftScreen) private var screen

    var body: some View {
        VStack(spacing: 0) {
            FTFlow(gap: edit ? 8 : 0, lineGap: 2) {
                if edit { ForEach(RegisterTool.editGroups, id: \.self) { group in HStack(spacing: 2) { ForEach(group, id: \.self) { button($0) } } } }
                else { ForEach(Array(RegisterTool.stepGroups.enumerated()), id: \.offset) { i, group in
                    if i > 0 { Rectangle().fill(Color.ftLine).frame(width: 1, height: 20).padding(.horizontal, 4) }
                    ForEach(group, id: \.self) { button($0).padding(.trailing, 2) }
                } }
            }
            .padding(.horizontal, edit ? 0 : 8).padding(.top, edit ? 0 : 6).padding(.bottom, edit ? 8 : 6)
            .background(edit ? .clear : Color.ftFillSoft)
            .overlay(alignment: .bottom) { (edit ? Color.ftLine : .ftFill).frame(height: 1) }
            .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY < 70 } action: { model.barGone = $0 }
            ZStack {
                Color.white
                if mounted { Web(model: model) }
            }
            .frame(height: max(model.look.least, model.height))
        }
        .clipShape(RoundedRectangle(cornerRadius: edit ? 0 : 16, style: .continuous))
        .overlay(alignment: .bottom) {
            let line = model.focused ? Color.ftBlue : .ftLine
            if edit { line.frame(height: 1.5).allowsHitTesting(false) }
            else { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(line, lineWidth: 1.5).allowsHitTesting(false) }
        }
        .animation(.easeOut(duration: 0.15), value: model.focused)
        // 글 칸(웹 보기)은 만드는 데 시간이 걸려 화면이 다 들어온 뒤에 올린다
        .task(id: screen?.isVisible) {
            guard !mounted, screen?.isVisible ?? true else { return }
            try? await Task.sleep(for: .milliseconds(120))
            if !Task.isCancelled { mounted = true }
        }
    }
    private func button(_ tool: RegisterTool) -> some View { RegisterToolButton(tool: tool, model: model, width: edit ? 32 : 36) }

    private struct Web: UIViewRepresentable {
        let model: RegisterEditorModel
        func makeUIView(context: Context) -> RegisterEditorWeb { model.mount() }
        func updateUIView(_ view: RegisterEditorWeb, context: Context) {}
    }
}

/// 자판 위 — 상자의 서식 막대가 위로 지나갔을 때 서식을 여기서 고르고, 언제나 '완료' 로 자판을 내린다
struct RegisterEditorKeys: View {
    let model: RegisterEditorModel
    var body: some View {
        HStack(spacing: 8) {
            Spacer(minLength: 0)
            if model.barGone {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 2) { ForEach(RegisterTool.keys, id: \.self) { RegisterToolButton(tool: $0, model: model, width: 36) } }.padding(.horizontal, 6)
                }
                .frame(height: 44)
                .ftGlass(Capsule(), tint: .white.opacity(0.7))
                .clipShape(Capsule())
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
            Button { FTHaptic.tap(); model.done() } label: {
                Text("완료").ft(15, .semibold, .ftBlue).padding(.horizontal, 16).frame(height: 44).contentShape(Capsule())
            }
            .buttonStyle(FTPress(scale: 0.95))
            .ftGlass(Capsule(), tint: .white.opacity(0.7), interactive: true)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        // 듀오에서 '완료' 가 오른쪽 기둥의 뒤로 단추에 겹치지 않게
        .padding(.trailing, FTLayout.shared.rail == .right ? FTLayout.shared.railWidth : 0)
        .animation(.mySoft(0.22), value: model.barGone)
        .environment(\.colorScheme, .light)
    }
}

/// 서식 하나
enum RegisterTool: String, Hashable {
    case bold, italic, underline, strikeThrough, title, text, justifyLeft, justifyCenter, justifyRight, justifyFull, insertUnorderedList, insertOrderedList, color, image, link, size

    static let stepGroups: [[RegisterTool]] = [[.bold, .italic, .underline], [.justifyLeft, .justifyCenter, .justifyRight, .justifyFull, .insertUnorderedList, .insertOrderedList], [.color, .image, .size]]
    static let editGroups: [[RegisterTool]] = [[.bold, .italic, .underline, .strikeThrough], [.title, .text], [.justifyLeft, .justifyCenter, .justifyRight], [.insertUnorderedList, .insertOrderedList], [.color, .image, .link]]
    static let keys: [RegisterTool] = [.bold, .italic, .underline, .title, .text, .justifyLeft, .justifyCenter, .justifyRight, .insertUnorderedList, .insertOrderedList, .color, .image]

    var name: String {
        switch self {
        case .bold: "굵게"
        case .italic: "기울임"
        case .underline: "밑줄"
        case .strikeThrough: "취소선"
        case .title: "제목"
        case .text: "본문"
        case .justifyLeft: "왼쪽 정렬"
        case .justifyCenter: "가운데 정렬"
        case .justifyRight: "오른쪽 정렬"
        case .justifyFull: "양쪽 정렬"
        case .insertUnorderedList: "글머리 목록"
        case .insertOrderedList: "번호 목록"
        case .color: "글자 색"
        case .image: "사진 넣기"
        case .link: "링크"
        case .size: "글자 크기"
        }
    }
}

struct RegisterToolButton: View {
    let tool: RegisterTool
    let model: RegisterEditorModel
    let width: CGFloat
    @State private var link = false
    @State private var url = ""

    private var on: Bool {
        switch tool {
        case .title: model.on.contains("h3")
        case .justifyLeft: false   // 보통 글은 늘 왼쪽이라 켜진 표시가 뜻이 없다
        default: model.on.contains(tool.rawValue)
        }
    }

    var body: some View {
        if tool == .size {
            Menu {
                Button("제목") { model.run("formatBlock", "<h3>") }
                Button("본문") { model.run("formatBlock", "<p>") }
            } label: { face }
                .accessibilityLabel(tool.name)
        } else {
            Button(action: act) { face }
                .buttonStyle(Press())
                .accessibilityLabel(tool.name)
                .accessibilityAddTraits(on ? .isSelected : [])
                .ftSheet(isPresented: $link) { sheet }
        }
    }
    private var face: some View {
        glyph.foregroundStyle(on ? Color.ftBlue : .ftInk3)
            .frame(width: width, height: 36)
            .background(on ? Color.ftBlueSoft : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
            .animation(.easeOut(duration: 0.12), value: on)
    }
    private struct Press: ButtonStyle {
        func makeBody(configuration: Configuration) -> some View {
            configuration.label.background(configuration.isPressed ? Color.ftLine : .clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .animation(.easeOut(duration: configuration.isPressed ? 0.02 : 0.2), value: configuration.isPressed)
        }
    }

    // MARK: 그림(웹 서식 막대와 같은 좌표)

    @ViewBuilder private var glyph: some View {
        switch tool {
        case .bold: Text("B").font(.ft(15, .bold))
        case .italic: Text("I").font(.system(size: 15, weight: .regular).italic())
        case .underline: Text("U").font(.ft(15, .regular)).underline()
        case .strikeThrough: Text("S").font(.ft(15, .regular)).strikethrough()
        case .title: Text("H").font(.ft(13, .bold))
        case .text: Text("P").font(.ft(13, .regular))
        case .justifyLeft: bars([(0, 0, 16), (0, 6, 10), (0, 12, 13)])
        case .justifyCenter: bars([(0, 0, 16), (3, 6, 10), (1.5, 12, 13)])
        case .justifyRight: bars([(0, 0, 16), (6, 6, 10), (3, 12, 13)])
        case .justifyFull: bars([(0, 0, 16), (0, 6, 16), (0, 12, 16)])
        case .insertUnorderedList: bars([(5, 0.5, 11), (5, 6, 11), (5, 11.5, 11)], dots: true)
        case .insertOrderedList: Text("1.").font(.ft(13, .bold))
        case .color:
            VStack(spacing: 1) {
                Text("A").font(.ft(13, .bold)).foregroundStyle(Color.ftInk2)
                Capsule().fill(Color.ftBlue).frame(width: 12, height: 2.5)
            }
        case .image: Image("lu-Image").renderingMode(.template).resizable().scaledToFit().frame(width: 17, height: 17)
        case .link: Image("lu-Link2").renderingMode(.template).resizable().scaledToFit().frame(width: 17, height: 17)
        case .size: (Text("T").font(.ft(14, .bold)) + Text("t").font(.ft(11, .bold)))
        }
    }
    private func bars(_ list: [(CGFloat, CGFloat, CGFloat)], dots: Bool = false) -> some View {
        Canvas { ctx, _ in
            for (x, y, w) in list { ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: 2), cornerRadius: 1), with: .foreground) }
            if dots { for y in [0, 5.5, 11] as [CGFloat] { ctx.fill(Path(ellipseIn: CGRect(x: 0, y: y, width: 3, height: 3)), with: .foreground) } }
        }
        .frame(width: 16, height: 14)
    }

    // MARK: 하기

    private func act() {
        switch tool {
        case .title: model.run("formatBlock", "<h3>")
        case .text: model.run("formatBlock", "<p>")
        case .color: FTHaptic.tap(); RegisterColor.pick { model.run("foreColor", $0) }
        case .image: photo()
        case .link: FTHaptic.tap(); url = ""; link = true
        default: model.run(tool.rawValue)
        }
    }
    private func photo() {
        FTHaptic.tap()
        Task {
            guard let one = await FTPhotos.choose(maxSide: 2400).first else { return }
            if await !model.insert(one.image) { FTToast.show("이미지 처리에 실패했습니다", error: true) }
        }
    }
    private var sheet: some View {
        FTSheet("링크 URL") {
            FTField(nil, "https://", text: $url, keyboard: .asciiCapable, content: .URL, submit: .done, onSubmit: put)
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { link = false }
                FTButton("확인", enabled: !url.trimmingCharacters(in: .whitespaces).isEmpty, action: put)
            }
        }
    }
    private func put() {
        let typed = url.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !typed.isEmpty else { return }
        link = false
        // 앞에 https:// 를 빼고 적으면 프리티풀 안 주소로 잘못 이어진다
        model.run("createLink", typed.range(of: "^([a-z]+:|/|#)", options: [.regularExpression, .caseInsensitive]) == nil ? "https://" + typed : typed)
    }
}

/// 시스템 색 고르기 — 고른 색을 #RRGGBB 로
@MainActor
private enum RegisterColor {
    private static var key: UInt8 = 0
    static func pick(_ done: @escaping (String) -> Void) {
        guard let top = FTNav.shared.top else { return }
        let picker = UIColorPickerViewController()
        picker.supportsAlpha = false
        picker.selectedColor = UIColor(ft: 0x3182F6)
        picker.overrideUserInterfaceStyle = .light
        let delegate = Delegate(done)
        picker.delegate = delegate
        objc_setAssociatedObject(picker, &key, delegate, .OBJC_ASSOCIATION_RETAIN)
        picker.sheetPresentationController?.detents = [.medium(), .large()]
        top.present(picker, animated: true)
    }
    private final class Delegate: NSObject, UIColorPickerViewControllerDelegate {
        let done: (String) -> Void
        init(_ done: @escaping (String) -> Void) { self.done = done }
        func colorPickerViewController(_ c: UIColorPickerViewController, didSelect color: UIColor, continuously: Bool) {
            guard !continuously else { return }
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
            color.getRed(&r, green: &g, blue: &b, alpha: nil)
            let hex = [r, g, b].map { String(format: "%02x", Int((min(1, max(0, $0)) * 255).rounded())) }.joined()
            done("#" + hex)
        }
    }
}
