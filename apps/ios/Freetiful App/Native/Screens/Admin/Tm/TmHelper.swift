import SwiftUI

/// 상담 옆 칸 — 멘트 도우미 | 상담 정보 | 기록. 폰에서는 유리 시트, 펼치면 오른쪽 칸
struct TmSide: View {
    let room: J
    let feed: TmFeed
    @Binding var pane: String
    /// 입력창 고치기 — 지금 쓴 말을 받아 새 말을 돌려준다
    let put: ((String) -> String) -> Void
    /// 시트에서 다른 화면을 열 때 먼저 닫는다
    var close: (() -> Void)?

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                switch pane {
                case "info": TmInfoPane(room: room, feed: feed)
                case "log": TmRecordPane(room: room)
                default:
                    if room.helper.isObject { TmHelperPane(h: room.helper, room: room.id.int, put: put, close: close) } else {
                        AdCard { FTEmpty("종료된 상담이에요", "상담 정보와 기록만 볼 수 있어요") }
                    }
                }
            }
            .padding(.horizontal, 14).padding(.top, 4).padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
        .adTopBar(veil) { TmSegment($pane, [("help", "멘트 도우미"), ("info", "상담 정보"), ("log", "기록")]).padding(.top, close == nil ? 4 : 18) }
    }
    /// 유리 시트 위에는 덮개를 칠하지 않는다 — 유리가 회색 띠로 가려진다
    private var veil: Color { if #available(iOS 26.0, *), close != nil { .clear } else { .adBack } }
}

/// 첫 인사 → 확인할 질문 → 고객 말에 답하기. 누르면 입력창에 들어갈 뿐, 저절로 보내지 않는다
private struct TmHelperPane: View {
    let h: J
    let room: Int
    let put: ((String) -> String) -> Void
    var close: (() -> Void)?
    @State private var step = 0
    @State private var q = ""
    @State private var rules = false
    @Environment(\.ftNav) private var nav
    private struct Spot: Equatable { let room: Int; let stage: Int }

    var body: some View {
        VStack(spacing: 12) {
            first
            questions
            answers
            AdCard(inset: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    head("응대 원칙", open: rules) { rules.toggle() }
                    if rules {
                        VStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(h.rules.arr.enumerated()), id: \.offset) { _, r in
                                VStack(alignment: .leading, spacing: 3) { Text(r.title.str).ft(15, .semibold, .ftInk2); Text(r["text"].str).ft(14, .medium, .ftSub, lh: 1.5) }
                            }
                        }
                        .padding(.horizontal, 18)
                    }
                }
            }
        }
        // 다른 상담으로 옮기거나 고객 말이 새로 와서 단계가 바뀌면 그 단계를 펼친다
        .onChange(of: Spot(room: room, stage: h.stage.int), initial: true) { _, now in withAnimation(.ftSpring) { step = now.stage } }
        .onChange(of: room) { _, _ in q = "" }
    }

    private func head(_ title: String, no: Int? = nil, extra: String? = nil, open: Bool, _ run: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); withAnimation(.ftSpring) { run() } } label: {
            HStack(spacing: 8) {
                if let no { Text("\(no)").ft(15, .bold, .ftBlue).monospacedDigit() }
                Text(title).ft(16, .bold, .ftInk)
                if let extra { Text(extra).ft(13, .medium, .ftHint) }
                if let no, h.stage.int == no { AdTag("지금", .blue) }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftMute).rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.horizontal, 18).padding(.vertical, 4).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.99))
        .accessibilityValue(open ? "펼침" : "접힘")
    }
    private func part<V: View>(_ n: Int, _ title: String, extra: String? = nil, @ViewBuilder _ inner: () -> V) -> some View {
        AdCard(inset: 0) {
            VStack(alignment: .leading, spacing: 12) {
                head(title, no: n, extra: extra, open: step == n) { step = step == n ? 0 : n }
                if step == n { VStack(alignment: .leading, spacing: 14) { inner() }.padding(.horizontal, 18) }
            }
        }
    }
    private func tip(_ text: String) -> some View { Text(text).ft(14, .medium, .ftSub, lh: 1.5).fixedSize(horizontal: false, vertical: true) }
    private func done(_ text: String) -> some View {
        HStack(spacing: 5) { Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(AdTone.green.fg); Text(text).ft(15, .semibold, AdTone.green.fg).lineLimit(1) }
    }
    private func line(_ text: String) { put { $0.isEmpty ? text : $0 + "\n" + text } }

    private var first: some View {
        part(1, "첫 인사", extra: h.greeted.bool ? "완료" : nil) {
            if h.greeted.bool { done("첫 인사를 마쳤어요") } else {
                Text(h.greeting.str).ft(15, .medium, .ftInk2, lh: 1.5)
                FTPill(title: "입력창에 넣기", height: 36) { put { _ in h.greeting.str } }
            }
        }
    }

    private var questions: some View {
        let list = h.questions.arr, left = list.filter { $0.value.str.isEmpty }.count
        return part(2, "확인할 질문", extra: left > 0 ? "남은 \(left)개" : "모두 확인") {
            tip(left > 0 ? "물어보기를 누르면 입력창에 질문이 들어가요. 한 번에 1~2개만 물어보세요." : "모두 확인했어요")
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, x in
                    HStack(spacing: 10) {
                        if x.value.str.isEmpty {
                            Text(x.label.str).ft(15, .semibold, .ftInk2)
                            Spacer(minLength: 8)
                            FTPill(title: "물어보기") { line(x.ask.str) }
                        } else {
                            done(x.label.str)
                            Spacer(minLength: 8)
                            Text(x.value.str).ft(14, .medium, .ftSub).lineLimit(1)
                        }
                    }
                    .frame(minHeight: 44)
                }
            }
        }
    }

    private var answers: some View {
        let find = q.trimmingCharacters(in: .whitespacesAndNewlines)
        let all = h.phrases.arr
        let phrases = find.isEmpty ? h.suggest.arr.compactMap { i in i.i.flatMap { all.indices.contains($0) ? all[$0] : nil } } : Array(all.filter { Self.hit($0, find) }.prefix(20))
        let mcs = find.isEmpty ? h.mcs.arr : h.mcs.arr.filter { $0.hay.str.contains(Self.pack(find)) }
        return part(3, "고객 말에 답하기") {
            if let last = h.lastCustomer.text { Text("고객 마지막 말 “\(last)”").ft(15, .semibold, .ftInk2, lh: 1.45) }
            tip(h.tip.str)
            FTFlow(gap: 8, lineGap: 8) { ForEach(h.empathy.strings, id: \.self) { e in FTPill(title: e, fg: .ftInk3, bg: .ftFill, height: 34) { put { e + " " + $0 } } } }
            HStack(spacing: 8) {
                FTIcon("ic-Search", 18, .ftSub)
                TextField("", text: $q, prompt: Text("멘트 찾기 (환불, 가격, 사회자 이름)").font(.ft(15)).foregroundStyle(Color.ftHint)).font(.ft(15, .medium)).foregroundStyle(Color.ftInk)
                    .autocorrectionDisabled().submitLabel(.search)
                if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 17)).foregroundStyle(Color.ftMute) }.buttonStyle(.plain).accessibilityLabel("지우기") }
            }
            .padding(.horizontal, 14).frame(height: 44).background(Color.ftFill, in: Capsule())
            if !find.isEmpty { tip("찾은 것 \(phrases.count + mcs.count)개") }
            ForEach(phrases.map { TmRow($0, id: $0.title.str) }) { p in say(p.j) }
            if !mcs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("사회자 정보 보내기").ft(15, .bold, .ftInk)
                    tip("누르면 입력창에 소개와 링크가 들어가요.")
                    FTFlow(gap: 8, lineGap: 8) { ForEach(mcs.map { TmRow($0) }) { m in FTPill(title: m.j.name.str, fg: .ftInk3, bg: .ftFill, height: 34) { line(m.j["text"].str) } } }
                    Button { close?(); nav.push("/admin/tm/mcs?t=people") } label: { Text("사회자 전체 보기").ft(15, .semibold, .ftBlueDeep).padding(.vertical, 8).contentShape(Rectangle()) }.buttonStyle(FTPress())
                }
            }
            if !find.isEmpty, phrases.isEmpty, mcs.isEmpty { tip("찾는 멘트가 없어요") }
        }
    }
    private func say(_ p: J) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(p.title.str).ft(15, .bold, .ftInk)
            Text(p["text"].str).ft(15, .medium, .ftInk2, lh: 1.5).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                FTPill(title: "입력창에 넣기", height: 34) { put { _ in p["text"].str } }
                if p.link.isObject { FTPill(title: p.link.label.str, fg: .ftInk3, bg: .ftFill, height: 34) { put { ($0.isEmpty ? p["text"].str : $0) + "\n" + p.link["text"].str } } }
            }
        }
        .padding(.top, 14).overlay(alignment: .top) { Color.ftFill.frame(height: 1) }
    }

    private static func pack(_ s: String) -> String { s.filter { !$0.isWhitespace } }
    private static func hit(_ p: J, _ q: String) -> Bool {
        if p.hay.str.contains(pack(q)) || p.keys.strings.contains(where: q.contains) { return true }
        guard let re = p.re.text else { return false }
        return q.range(of: re, options: .regularExpression) != nil
    }
}

/// 상담 정보 — 고객 말에서 저절로 채워진 것을 확인하고 고친다
private struct TmInfoPane: View {
    let room: J
    let feed: TmFeed
    var body: some View {
        let id = room.id.int
        AdCard("상담 정보", help: "고객 말에서 저절로 채워져요. 맞는지 확인하고 틀리면 고쳐 주세요. 결제 뒤 사회자가 보는 선점 화면에 그대로 나가요.") {
            VStack(alignment: .leading, spacing: 16) {
                ForEach(room.brief.arr.map { TmRow($0, id: $0.key.str) }) { b in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            FTLabel(b.j.label.str)
                            if let from = b.j.from.text { AdTag(from, from == "자동" ? .blue : .gray) }
                        }
                        let value = b.j.value.str
                        if b.j.options.isArray {
                            let options = b.j.options.arr.map(\.str)
                            TmPickField(value: value, options: (options + (options.contains(value) ? [] : [value])).map { (value: $0, label: $0.isEmpty ? "선택 안 함" : $0) }) { await save(b.id, $0) }
                                .accessibilityLabel(b.j.label.str)
                        } else {
                            TmSaveField(value: value) { await save(b.id, $0) }.accessibilityLabel(b.j.label.str)
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) { FTLabel("TM 메모"); AdHelp("고객 실명 · 연락처는 쓰지 마세요. 사회자에게 보여요.") }
                    TmSaveField(placeholder: "하객 수, 축가 · 축사, 이벤트, 주의할 점", value: room.memo.str, lines: 3, limit: 3000) { await save("memo", $0) }
                }
            }
        }
        .id(id)
    }
    private func save(_ key: String, _ value: String) async -> Bool {
        await feed.act(["action": "info", "room": room.id.int, "key": key, "value": value]) != nil
    }
}

private struct TmRecordPane: View {
    let room: J
    var body: some View {
        let answers = room.answers.arr, log = room["log"].arr
        AdCard("직원별 답장") {
            if answers.isEmpty { Text("아직 상담원이 답장하지 않았어요").ft(15, .medium, .ftHint) } else {
                VStack(spacing: 12) {
                    ForEach(Array(answers.enumerated()), id: \.offset) { _, a in
                        HStack { Text(a.label.str).ft(15, .semibold, .ftInk2); Spacer(); Text("\(a.count.int.comma)건").ft(15, .medium, .ftSub).monospacedDigit() }
                    }
                }
            }
        }
        AdCard("상담 기록", note: log.isEmpty ? nil : "\(log.count)") {
            if log.isEmpty { Text("기록이 없어요").ft(15, .medium, .ftHint) } else {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(log.enumerated()), id: \.offset) { _, l in
                        VStack(alignment: .leading, spacing: 3) { Text(l["text"].str).ft(15, .medium, .ftInk2, lh: 1.45); Text(TmText.when(l.at)).ft(13, .medium, .ftHint) }
                    }
                }
            }
        }
    }
}
