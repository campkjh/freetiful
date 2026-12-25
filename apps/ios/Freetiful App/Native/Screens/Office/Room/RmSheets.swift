import SwiftUI

/// 방에서 띄우는 시트 — AI 에게 묻기 · AI 정리 · 공감한 사람 · 책갈피 · 캡처(웹 Sheets.tsx)
@MainActor
enum OtSheets {
    static func ask(_ m: OtMessage) { FTDialog.present { close in RmAskSheet(m: m) { close(nil) } } }
    static func summary(roomId: String) {
        FTDialog.present { close in
            RmSummarySheet(roomId: roomId) { text in close { RmNav.back(roomId, .send(text)) } }
        }
    }
    static func reactors(_ m: OtMessage) { FTDialog.present { _ in RmReactorsSheet(m: m) } }
    static func bookmarks(roomId: String) {
        FTDialog.present { close in
            RmBookmarksSheet(roomId: roomId) { m in close { RmNav.back(roomId, .jump(id: m.id, at: m.createdAt)) } }
        }
    }
    static func capture(_ image: UIImage) { FTDialog.present { close in RmCaptureSheet(image: image) { close(nil) } } }

    fileprivate static func copy(_ text: String) {
        UIPasteboard.general.string = text
        FTHaptic.success()
        ofToast("복사했어요")
    }
}

extension OtMessage {
    /// 시트 · 목록의 한 줄 — 글, 없으면 사진 · GIF · 동영상 · 파일 이름
    var line: String {
        if !body.isEmpty { return body }
        guard let a = attachment else { return "" }
        return a.kind == .file && !a.isVideo ? "파일 · \(a.name)" : a.label
    }
}

/// 아이콘이 붙은 시트 제목
private struct RmSheetTitle: View {
    let icon: String
    var tint: Color = .ftInk
    let text: String
    var note: String?
    var body: some View {
        HStack(spacing: 7) {
            OfIcon(icon, 21, tint)
            Text(text).ft(21, .bold, .ftInk, ls: -0.4)
            if let note { Text(note).ft(12.5, .semibold, .ftHint, ls: 0).padding(.top, 5) }
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader).padding(.bottom, 16)
    }
}
private struct RmLines: View {
    let widths: [CGFloat]
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(widths.enumerated()), id: \.offset) { _, w in GeometryReader { box in FTSkeleton(box.size.width * w, 14, radius: 7) }.frame(height: 14) }
        }
    }
}

private struct RmAskSheet: View {
    let m: OtMessage
    let close: () -> Void
    @State private var answer: String?
    @State private var failed: String?
    var body: some View {
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                RmSheetTitle(icon: "twinkle", tint: .ftBlue, text: "AI 에게 묻기")
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(m.senderName) · \(OtFormat.clock(m.at))").ft(13, .bold, .ftInk, ls: -0.2)
                    Text(m.line).ft(13.5, .regular, .ftInk3, lh: 1.5).lineLimit(4)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 14).padding(.vertical, 12)
                .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Group {
                    if let answer { Text(answer).ft(16, .regular, .ftInk, lh: 1.7).fixedSize(horizontal: false, vertical: true) }
                    else if let failed { Text(failed).ft(15.5, .regular, .ftHint, lh: 1.6) }
                    else { RmLines(widths: [0.92, 0.8, 0.86, 0.54]) }
                }
                .frame(maxWidth: .infinity, minHeight: 110, alignment: .topLeading).padding(.top, 18).transition(.opacity)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, action: close)
                FTButton("복사", enabled: answer != nil) { if let answer { OtSheets.copy(answer) } }
            }
        }
        .task {
            let r = await OfficeAPI.call("ask_ai", ["id": m.id], timeout: 20)
            guard !r.cancelled else { return }
            withAnimation(.ftSnappy) { if let j = r.j { answer = j.answer.str } else { failed = r.fail?.say("AI 가 잠깐 바빠요") ?? "AI 가 잠깐 바빠요" } }
        }
    }
}

private struct RmSummarySheet: View {
    struct Result { let summary: String; let decisions, todos, schedule: [String]; let count: Int
        var text: String {
            func part(_ title: String, _ list: [String]) -> String? { list.isEmpty ? nil : "\n\(title)\n" + list.map { "• " + $0 }.joined(separator: "\n") }
            return ["[AI 정리]", summary.ofNil, part("정해진 일", decisions), part("할 일", todos), part("일정", schedule)].compactMap { $0 }.joined(separator: "\n")
        }
    }
    let roomId: String
    let send: (String) -> Void
    @State private var result: Result?
    @State private var failed: String?
    var body: some View {
        FTSheet {
            VStack(alignment: .leading, spacing: 0) {
                RmSheetTitle(icon: "robot", text: "AI 정리", note: "beta")
                if let r = result {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("최근 글 \(r.count)개를 정리했어요").ft(13, .regular, .ftHint)
                        Text(r.summary).ft(16, .regular, .ftInk, lh: 1.7).fixedSize(horizontal: false, vertical: true).padding(.top, 8)
                        part("정해진 일", r.decisions, "checkCircle", Color(ft: 0x20A85A))
                        part("할 일", r.todos, "listLines", .ftBlue)
                        part("일정", r.schedule, "calendarCheck", Color(ft: 0x8F63DB))
                    }
                    .transition(.opacity)
                } else if let failed { Text(failed).ft(15.5, .regular, .ftHint, lh: 1.6).frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading).transition(.opacity) }
                else {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) { ProgressView().controlSize(.small); Text("최근 대화를 읽고 있어요").ft(13.5, .regular, .ftHint) }
                        RmLines(widths: [0.9, 0.76, 0.84, 0.6, 0.7])
                    }
                    .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("복사", .secondary, enabled: result != nil) { if let result { OtSheets.copy(result.text) } }
                FTButton("채팅방에 보내기", enabled: result != nil) { if let result { send(result.text) } }
            }
        }
        .task {
            let r = await OfficeAPI.call("summarize", ["room_id": roomId], timeout: 32)
            guard !r.cancelled else { return }
            withAnimation(.ftSnappy) {
                if let j = r.j {
                    let s = j.summary
                    result = Result(summary: s.summary.str, decisions: s.decisions.strings, todos: s.todos.strings, schedule: s.schedule.strings, count: j["count"].int)
                } else { failed = r.fail?.say("AI 가 잠깐 바빠요") ?? "AI 가 잠깐 바빠요" }
            }
        }
    }
    @ViewBuilder private func part(_ title: String, _ list: [String], _ icon: String, _ tint: Color) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) { OfIcon(icon, 15, tint); Text(title).ft(13.5, .bold, tint) }
                ForEach(Array(list.enumerated()), id: \.offset) { _, x in
                    Text(x).ft(15, .regular, .ftInk, lh: 1.55).fixedSize(horizontal: false, vertical: true).padding(.leading, 21)
                }
            }
            .padding(.top, 20)
        }
    }
}

private struct RmReactorsSheet: View {
    let m: OtMessage
    var body: some View {
        let store = OtStore.shared, members = store.room(m.roomId)?.members ?? []
        FTSheet("공감한 사람", inset: 0) {
            VStack(spacing: 0) {
                ForEach(m.reactions, id: \.emoji) { r in
                    ForEach(r.ids, id: \.self) { id in
                        let p = members.first { $0.id == id } ?? store.people.first { $0.id == id }
                        HStack(spacing: 12) {
                            OtFace(seed: p?.seed ?? id, 38)
                            Text(p?.name ?? "나간 사람").ft(16, .medium, p == nil ? .ftHint : .ftInk, ls: -0.2).lineLimit(1)
                            Spacer(minLength: 0)
                            OtEmojiView(char: r.emoji, size: 26)
                        }
                        .padding(.horizontal, 24).frame(height: 54)
                    }
                }
            }
        }
    }
}

private struct RmBookmarksSheet: View {
    let roomId: String
    let jump: (OtMessage) -> Void
    @State private var list: [OtMessage]?
    @State private var failed = false
    var body: some View {
        FTSheet("책갈피", inset: 0) {
            if let list, list.isEmpty {
                Text("책갈피가 없어요\n말풍선을 길게 눌러 ‘책갈피 설정’을 해 보세요").ft(14.5, .regular, .ftHint, lh: 1.6).multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity).padding(.vertical, 40).padding(.horizontal, 24)
            } else if let list {
                LazyVStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, m in
                        Button { FTHaptic.tap(); jump(m) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                OfIcon("bookmark", 18, Color(ft: 0xF5B400)).padding(.top, 2)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("\(m.senderName) · \(OtFormat.stamp(m.at))").ft(12.5, .regular, .ftHint, ls: 0)
                                    Text(m.line).ft(15.5, .medium, .ftInk, ls: -0.2).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 24).padding(.vertical, 11)
                        }
                        .buttonStyle(FTRowPress()).ftRise(Double(min(i, 10)) * 0.02, distance: 8)
                    }
                }
            } else if failed {
                VStack(spacing: 12) {
                    Text("불러오지 못했어요").ft(14.5, .regular, .ftHint)
                    FTPill(title: "다시 시도") { failed = false; Task { await load() } }
                }
                .frame(maxWidth: .infinity).padding(.vertical, 40)
            } else {
                VStack(spacing: 0) {
                    ForEach(0..<4, id: \.self) { _ in
                        VStack(alignment: .leading, spacing: 8) { FTSkeleton(150, 12, radius: 5); FTSkeleton(230, 15, radius: 6) }
                            .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 54).frame(height: 62)
                    }
                }
            }
        }
        .task { await load() }
    }
    private func load() async {
        let r = await OfficeAPI.call("bookmarks", ["room_id": roomId], timeout: 15)
        guard !r.cancelled else { return }
        withAnimation(.ftSnappy) { if let j = r.j { list = j.messages.arr.map(OtMessage.init) } else { failed = true } }
    }
}

private struct RmCaptureSheet: View {
    let image: UIImage
    let close: () -> Void
    var body: some View {
        FTSheet("캡처") {
            Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1))
                .frame(maxHeight: max(220, (FTNav.shared.root?.view.bounds.height ?? 700) * 0.48)).frame(maxWidth: .infinity)
                .accessibilityLabel("캡처한 말풍선")
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("닫기", .secondary, action: close)
                FTButton("공유 · 저장", action: share)
            }
        }
    }
    private func share() {
        guard let png = image.pngData(), let file = RmShare.file("사내채팅_캡처_\(Int(Date().timeIntervalSince1970 * 1000)).png", png) else { ofToast("저장하지 못했어요", error: true); return }
        RmShare.present([file]) { done in
            try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
            if done { ofToast("이미지를 저장했어요"); close() }
        }
    }
}
