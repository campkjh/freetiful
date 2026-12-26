import SwiftUI
import UIKit

/// 방에서 여는 시트 — 날짜로 이동 · 공감 고르기 · 선택 복사 · 캡처 미리보기
@MainActor
enum OtRoomSheets {
    static func days(_ model: OtRoomModel) {
        OtSheet.present(0.6) { close in OtDaysSheet(roomId: model.id) { d in close { model.jump(day: d.day, first: d.first) } } }
    }
    static func moreReact(_ m: OtMessage, _ model: OtRoomModel) {
        OtSheet.present(0.62) { close in OtReactSheet { e in OtEmoji.remember(e); close(nil); model.talk.react(m, e) } }
    }
    static func selectCopy(_ m: OtMessage) { OtSheet.present(0.62) { close in OtCopySheet(message: m) { close(nil) } } }
    static func capture(_ image: UIImage) { OtSheet.present(0.72) { close in OtShotSheet(image: image) { close(nil) } } }
}

private struct OtDaysSheet: View {
    struct Day: Identifiable { let day: String, first: String, count: Int; var id: String { day } }
    let roomId: String
    let pick: (Day) -> Void
    @State private var days: [Day]?
    @State private var failed = false
    var body: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                OtSheetHead("날짜로 이동")
                if let days {
                    ForEach(days) { d in
                        Button { FTHaptic.tap(); pick(d) } label: {
                            HStack(spacing: 12) {
                                OfIcon("calendar31", 20, Color(uiColor: OtColor.ink3))
                                Text(OtFormat.dayLabel(d.day)).ft(16)
                                Spacer(minLength: 8)
                                Text("\(d.count)개").ft(14, .regular, Color(uiColor: OtColor.ink3)).monospacedDigit()
                            }
                            .padding(.horizontal, 24).frame(height: 52).contentShape(Rectangle())
                        }
                        .buttonStyle(FTRowPress())
                    }
                } else if failed {
                    OfEmpty("calendar31", "불러오지 못했어요", button: "다시 시도") { failed = false; Task { await load() } }.padding(.top, 20)
                } else { ProgressView().padding(30) }
            }
            .padding(.bottom, 14)
        }
        .task { await load() }
    }
    private func load() async {
        let r = await OfficeAPI.call("days", ["room_id": roomId], timeout: 15)
        withAnimation(.ftOut(0.2)) {
            if let j = r.j { days = j.days.arr.map { Day(day: $0.day.str, first: $0.first.str, count: $0.count.int) } } else if !r.cancelled { failed = true }
        }
    }
}

/// 공감 고르기 — 찾기 · 낱말 칩 · 최근 쓴 것 · 묶음
private struct OtReactSheet: View {
    let pick: (String) -> Void
    @State private var q = ""
    @State private var recent = OtEmoji.recents
    private static let words = ["하트", "넵", "체크", "감사", "?", "화이팅", "최고", "굿", "웃음", "슬픔", "놀람", "화남", "축하", "음식", "술", "동물"]
    private var word: String { q.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: .sectionHeaders) {
                OtSheetHead("공감 고르기")
                Section {
                    if !word.isEmpty {
                        let found = OtEmoji.search(word)
                        if found.isEmpty { Text("찾는 공감이 없어요").ft(15, .regular, Color(uiColor: OtColor.ink3)).frame(maxWidth: .infinity).padding(.vertical, 40) }
                        else { block("검색 결과", found.map(\.char)) }
                    } else {
                        if !recent.isEmpty { block("최근 사용", recent) }
                        ForEach(OtEmoji.groups) { g in block(g.title, g.items.map(\.char)) }
                    }
                } header: { finder }
            }
            .padding(.bottom, 14)
        }
        .scrollDismissesKeyboard(.immediately)
    }
    private var finder: some View {
        VStack(spacing: 10) {
            FTSearchField("찾고 싶은 공감 검색", text: $q).padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(Self.words, id: \.self) { w in
                        let on = word == w
                        Button { FTHaptic.select(); q = on ? "" : w } label: {
                            Text(w).ft(14, .semibold, on ? .white : Color(uiColor: OtColor.ink2)).padding(.horizontal, 13).frame(height: 32)
                                .ftButtonGlass(on ? Color.ftInk : Color(uiColor: OtColor.field), in: Capsule()).contentShape(Capsule())
                        }
                        .buttonStyle(FTPress(scale: 0.95)).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .ftGlassGroup(4)
                .padding(.horizontal, 16)
            }
            .ftChipScroll()
        }
        .padding(.top, 2).padding(.bottom, 8).background(.white)
    }
    @ViewBuilder
    private func block(_ title: String, _ list: [String]) -> some View {
        Text(title).ft(14, .semibold, Color(uiColor: OtColor.ink3)).padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 4)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: FTLayout.shared.isWide ? 9 : 6), spacing: 0) {
            ForEach(list, id: \.self) { e in
                Button { FTHaptic.tap(); pick(e) } label: { OtEmojiView(char: e, size: 36).frame(maxWidth: .infinity).frame(height: 54).contentShape(Rectangle()) }
                    .buttonStyle(FTPress(scale: 0.86)).accessibilityLabel("공감 \(OtEmoji.name(e))")
            }
        }
        .padding(.horizontal, 10)
    }
}

/// 선택 복사 — 글자를 고를 수 있는 단 하나의 자리
private struct OtCopySheet: View {
    let message: OtMessage
    let close: () -> Void
    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    OtSheetHead("선택 복사")
                    Text("\(message.senderName) · \(OtFormat.clock(message.at)) · 길게 눌러 필요한 만큼 고르세요").ft(14, .regular, Color(uiColor: OtColor.ink3)).padding(.bottom, 14).padding(.horizontal, 24)
                    OtSelectText(text: message.body).padding(.horizontal, 24)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 20)
            }
            FTButton("전체 복사") { UIPasteboard.general.string = message.body; close(); ofToast("전체 복사했어요") }.padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 16)
        }
    }
}
private struct OtSelectText: UIViewRepresentable {
    let text: String
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isScrollEnabled = false
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.tintColor = .ftBlue
        let p = NSMutableParagraphStyle()
        p.lineSpacing = 8
        v.attributedText = NSAttributedString(string: text, attributes: [.font: UIFont.ft(17), .foregroundColor: OtColor.ink, .paragraphStyle: p])
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {}
    func sizeThatFits(_ proposal: ProposedViewSize, uiView v: UITextView, context: Context) -> CGSize? {
        let w = proposal.width ?? 300
        return CGSize(width: w, height: ceil(v.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height))
    }
}

/// 캡처한 말풍선 — 보고 나서 내보낸다
private struct OtShotSheet: View {
    let image: UIImage
    let close: () -> Void
    @State private var saving = false
    var body: some View {
        VStack(spacing: 0) {
            OtSheetHead("캡처")
            ScrollView {
                Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color(uiColor: OtColor.line)))
                    .frame(maxWidth: 420).frame(maxWidth: .infinity).padding(.horizontal, 24).padding(.vertical, 6).accessibilityLabel("캡처한 말풍선")
            }
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary) { close() }
                FTButton(rmSave, loading: saving) { share() }
            }
            .padding(.horizontal, 24).padding(.top, 10).padding(.bottom, 16)
        }
    }
    private func share() {
        guard !saving else { return }
        saving = true
        let image = image
        Task {
            // 이름 있는 파일로 보내야 받는 쪽에 '사내채팅_캡처_….png' 로 남는다
            let file = await Task.detached(priority: .userInitiated) { () -> URL? in
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("사내채팅_캡처_\(Int(Date().timeIntervalSince1970 * 1000)).png")
                return (try? image.pngData()?.write(to: url)) != nil ? url : nil
            }.value
            saving = false
            OtShare.show([file ?? image]) { done in if done { close() } }
        }
    }
}

/// 공유 창 — 끝난 뒤를 알려 준다(공용 FTNav.share 는 알려 주지 않는다)
@MainActor
enum OtShare {
    static func show(_ things: [Any], from view: UIView? = nil, done: ((Bool) -> Void)? = nil) {
        #if targetEnvironment(macCatalyst)
        if MacFiles.take(things, done: done) { return }
        #endif
        guard let top = FTNav.shared.top else { return }
        let c = UIActivityViewController(activityItems: things, applicationActivities: nil)
        c.completionWithItemsHandler = { _, ok, _, _ in done?(ok) }
        c.popoverPresentationController?.sourceView = view ?? top.view
        if view == nil { c.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 60, width: 1, height: 1) }
        top.present(c, animated: true)
    }
}
