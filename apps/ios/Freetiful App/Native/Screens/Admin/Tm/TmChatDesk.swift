import SwiftUI

/// 맥 상담 채팅 — 웹과 같은 배치: 상담 목록 272 | 대화 | 도우미 336. 좁으면 도우미가 오른쪽에서 밀려 나온다
struct TmChatDesk: View {
    @State private var feed: TmFeed
    @State private var tab: String
    @State private var q: String
    @State private var side = false
    @State private var pane = "help"
    @State private var width: CGFloat = 1200
    @State private var box = TmBox()
    @Environment(\.adTop) private var top

    init(_ open: AdOpen) { self.init(room: Int(open["room"]) ?? 0, tab: open["tab"] == "need" ? "need" : "all", q: open["q"]) }
    init(room: Int, tab: String = "all", q: String = "") {
        let feed = TmFeed("chat")
        feed.ask.room = room
        _feed = State(initialValue: feed); _tab = State(initialValue: tab); _q = State(initialValue: q)
    }

    /// 고른 상담과 다른 것이 아직 보이면(받는 중) 비워 둔다 — 앞 고객 방에 답장하지 않게
    private var room: J? {
        guard let got = feed.data?.room, got.isObject, feed.fresh || got.id.int == feed.ask.room else { return nil }
        return got
    }
    private var vast: Bool { width >= 999 }

    var body: some View {
        TmPage("상담 채팅", feed, every: 2.5, chat: true) {
            HStack(spacing: 0) {
                list.frame(width: vast ? 272 : 252).overlay(alignment: .trailing) { DA.line.frame(width: 1) }
                talk.frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                if vast { helper(slide: false).frame(width: 336).overlay(alignment: .leading) { DA.line.frame(width: 1) } }
            }
            .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
            .overlay { if !vast { drawer } }
            .clipped().background(Color.white)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
            .onChange(of: vast) { _, now in if now { side = false } }
            .adBar("상담 채팅", items: [])
        }
        // 처음 연 상담을 붙들어 둔다 — 새 신청이 와서 맨 위가 바뀌어도 보던 상담이 그대로 있게(없는 번호면 서버가 준 상담으로)
        .onChange(of: feed.fresh ? feed.data?.room.id.int ?? 0 : 0, initial: true) { _, got in if got > 0, got != feed.ask.room { feed.ask.room = got } }
    }

    // MARK: 목록

    private var list: some View {
        let all = feed.data?.rooms.arr, k = TmText.flat(q)
        let rows = all?.filter { r in (tab != "need" || r.unread.int > 0) && (k.isEmpty || TmText.flat(r.name.str + r.lastText.str).contains(k)) }
        let now = room?.id.int ?? feed.ask.room
        return VStack(spacing: 0) {
            VStack(spacing: 8) {
                DASeg(items: [("all", "전체 \(all.map { $0.count.comma } ?? "")"), ("need", "답장 필요 \(all.map { $0.filter { $0.unread.int > 0 }.count.comma } ?? "")")], value: $tab)
                DASearch("신청자 이름 · 마지막 말", $q)
            }
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        Color.clear.frame(height: 0).id("위")
                        if let rows {
                            if rows.isEmpty { TmNone(tab == "need" ? "답장할 상담이 없어요" : q.isEmpty ? "아직 들어온 상담이 없어요" : "찾는 상담이 없어요") }
                            ForEach(rows.map { TmRow($0) }) { r in
                                TmChatRow(r: r.j, on: r.j.id.int == now) { feed.ask.room = r.j.id.int }
                            }
                        } else if feed.error == nil { ForEach(0..<7, id: \.self) { _ in FTSkeleton(nil, 58, radius: 14).padding(.vertical, 4) } }
                    }
                    .padding(.horizontal, 8).padding(.bottom, 24)
                }
                .ftRefresh { await feed.pull() }
                .onChange(of: top) { _, _ in withAnimation(DA.ease) { reader.scrollTo("위", anchor: .top) } }
            }
        }
    }

    // MARK: 대화

    @ViewBuilder private var talk: some View {
        if let room {
            TmTalk(room: room, feed: feed, box: box, help: vast ? nil : { withAnimation(DA.ease) { side = true } }).id(room.id.int)
        } else {
            VStack(alignment: .leading, spacing: 0) {
                TmNow(gap: 10)
                TmFail(feed: feed, what: "상담을")
                if feed.data?.rooms.arr.isEmpty == true { FTEmpty("아직 들어온 상담이 없어요", "새 신청이 들어오면 여기에서 바로 답할 수 있어요").frame(maxWidth: .infinity, maxHeight: .infinity) }
                else if feed.error == nil {
                    VStack(alignment: .leading, spacing: 14) { FTSkeleton(180, 22, radius: 8); FTSkeleton(nil, 64, radius: 14); FTSkeleton(260, 42, radius: 20); FTSkeleton(200, 42, radius: 20) }.padding(.top, 8)
                }
            }
            .padding(.horizontal, 18).padding(.top, 14)
        }
    }

    // MARK: 도우미

    private var drawer: some View {
        ZStack(alignment: .trailing) {
            if side {
                Color(ft: 0x141622).opacity(0.12).contentShape(Rectangle()).onTapGesture { withAnimation(DA.ease) { side = false } }.transition(.opacity)
                helper(slide: true).frame(width: min(360, width)).background { Rectangle().fill(.white).shadow(color: Color(ft: 0x14183C).opacity(0.10), radius: 25, x: -18) }
                    .transition(.move(edge: .trailing))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
    }
    private func helper(slide: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                DASeg(items: [("help", "멘트 도우미"), ("info", "상담 정보"), ("log", "기록")], value: $pane)
                if slide { DAIcon("x", "닫기") { withAnimation(DA.ease) { side = false } } }
            }
            .padding(.horizontal, 14).padding(.top, 14).padding(.bottom, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if let room {
                        switch pane {
                        case "info": TmDeskInfo(room: room, feed: feed).id(room.id.int)
                        case "log": TmDeskRecord(room: room)
                        default:
                            if room.helper.isObject { TmDeskHelper(h: room.helper, room: room.id.int, put: put) } else {
                                VStack(spacing: 4) { Text("종료된 상담이에요").ft(15, .semibold, DA.ink, lh: 1.45); Text("상담 정보와 기록만 볼 수 있어요").ft(13.5, .regular, DA.mute, lh: 1.45) }.frame(maxWidth: .infinity).padding(.vertical, 26)
                            }
                        }
                    } else { FTSkeleton(nil, 240, radius: 16) }
                }
                .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 32)
            }
        }
        .background(Color.white)
    }
    /// 도우미가 준 말을 입력창에 — 보내지는 않는다
    private func put(_ make: (String) -> String) {
        guard let id = room?.id.int else { return }
        TmDesk.shared.drafts[id] = make(TmDesk.shared.drafts[id] ?? "")
        if side { withAnimation(DA.ease) { side = false } }
        DispatchQueue.main.async { box.focus() }
    }
}

/// 상담 한 줄 — 이름 · 안 읽은 수 … 상태 / 마지막 말 / 답장한 사람 · 얼마 전
private struct TmChatRow: View {
    let r: J
    let on: Bool
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let store = TmStore.shared, id = r.id.int, seen = store.online.filter { $0.room == id }.map { store.label($0.who) }
        Button(action: tap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(r.name.str).ft(14.5, .semibold, DA.ink, lh: 1.45).lineLimit(1).layoutPriority(-1)
                    if r.unread.int > 0 {
                        Text("\(r.unread.int)").ft(11.5, .bold, .white, ls: 0).monospacedDigit().padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18).background(Color(ft: 0xE5484D), in: Capsule())
                            .accessibilityLabel("아직 답장 안 한 고객 말 \(r.unread.int)개")
                    }
                    if !seen.isEmpty { AdTag("보는 중", .orange).small().help(seen.joined(separator: ", ")) }
                    Spacer(minLength: 0)
                    AdTag(tm: r.status).small()
                }
                Text(r.lastText.text?.replacingOccurrences(of: "\n", with: " ") ?? "아직 대화가 없어요").ft(13, .regular, DA.sub, lh: 1.45).lineLimit(1)
                Text("\(r.lastBy.text.map { "\($0) 답장" } ?? "답장 전") · \(TmText.ago(r.at))").ft(12, .regular, DA.mute, lh: 1.45).lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 11)
            .background(on ? Color(ft: 0xF1F6FF) : over ? Color(ft: 0xFAFAFB) : .clear, in: RoundedRectangle(cornerRadius: 14, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain).onHover { over = $0 }.accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// 가운데 — 접속 줄 · 고객 머리 · 신청 정보 · 대화 · 입력칸
private struct TmTalk: View {
    let room: J
    let feed: TmFeed
    let box: TmBox
    /// 도우미 열기(오른쪽 칸이 늘 떠 있으면 없다)
    let help: (() -> Void)?
    @State private var position = ScrollPosition(edge: .bottom)
    /// 맨 아래를 보고 있나 — 위를 읽는 중이면 새 말이 와도 그대로 둔다
    @State private var stick = true
    /// 신청 정보 칸의 제 높이(116 까지만 보이고 나머지는 굴린다)
    @State private var high: CGFloat = 59
    @Environment(\.ftScreen) private var screen
    @Environment(\.adActive) private var active
    private struct Tail: Equatable { let last: String; let waits: [TmWait] }

    var body: some View {
        let id = room.id.int, store = TmStore.shared, others = store.online.filter { $0.room == id }.map { store.label($0.who) }
        VStack(alignment: .leading, spacing: 0) {
            TmNow(gap: 10)
            TmFail(feed: feed, what: "상담을")
            head
            info.padding(.top, 8).layoutPriority(1)
            if !others.isEmpty {
                Text("\(others.joined(separator: ", "))님도 지금 이 대화를 보고 있어요. 답장이 겹치지 않게 확인해 주세요.").ft(13, .regular, Color(ft: 0xA84B06), lh: 1.6)
                    .padding(.horizontal, 14).padding(.vertical, 9).frame(maxWidth: .infinity, alignment: .leading).background(Color(ft: 0xFFF2E6), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).padding(.top, 8)
            }
            log.padding(.top, 4).padding(.horizontal, -8)
            foot
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 12)
        .animation(DA.ease, value: others)
        .task(id: active && screen?.isVisible ?? true && FTActive.shared.phase != .background ? id : 0) {
            guard active, screen?.isVisible ?? true else { return }
            TmStore.shared.watch(id)
            while !Task.isCancelled { try? await Task.sleep(for: .seconds(3600)) }
            TmStore.shared.unwatch(id)
        }
    }
    private var head: some View {
        HStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) { Text(room.name.str).ft(18, .bold, DA.ink, ls: -0.54).lineLimit(1); DATel(room.phone.text) }.frame(maxWidth: .infinity, alignment: .leading)
            AdTag(tm: room.status).small()
            if let help { DAButton("도우미", icon: "line-pencil", .blue, small: true, action: help) }
            if !room.closed.isObject { DAButton("상담 종료", small: true) { TmRoomMenu.end(room, feed) } }
        }
        .frame(minHeight: 36)
    }
    private var info: some View {
        ScrollView { facts.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { high = $0 } }
            .scrollBounceBehavior(.basedOnSize).frame(height: min(116, high)).background(Color(ft: 0xF8F8FA), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private var facts: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 12, alignment: .topLeading)], alignment: .leading, spacing: 8) {
            ForEach(Array(room.info.arr.enumerated()), id: \.offset) { _, x in
                VStack(alignment: .leading, spacing: 1) {
                    Text(x.label.str + (x.auto.bool ? " · 대화에서" : "")).ft(12, .regular, DA.mute, lh: 1.45)
                    HStack(spacing: 5) {
                        Text(x.value.text ?? "미정").ft(13.5, x.value.text == nil ? .medium : .semibold, x.value.text == nil ? DA.dis : DA.ink, lh: 1.45)
                        if let badge = x.badge.text { Text(badge).ft(12, .semibold, .ftBlue).fixedSize() }
                    }
                }
                .lineLimit(1).help(x.value.str).accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 11)
    }
    private var log: some View {
        let desk = TmDesk.shared, msgs = room.msgs.arr, waits = desk.pending(room)
        return ScrollView {
            TmLog(msgs: msgs, sending: waits, onBack: { desk.back($0); box.focus() }, onDrop: { w in withAnimation(DA.ease) { desk.drop(w.id) } })
                .padding(.leading, 8).padding(.trailing, 14).padding(.top, 2).padding(.bottom, 14)
        }
        .defaultScrollAnchor(.bottom, for: .initialOffset)
        .defaultScrollAnchor(stick ? .bottom : .top, for: .sizeChanges)
        .scrollPosition($position)
        .onScrollGeometryChange(for: Bool.self) { $0.visibleRect.maxY >= $0.contentSize.height - 80 } action: { _, now in stick = now }
        .onChange(of: Tail(last: msgs.last?.id.str ?? "", waits: waits)) { _, _ in if stick { withAnimation(DA.ease) { position.scrollTo(edge: .bottom) } } }
    }
    @ViewBuilder private var foot: some View {
        let id = room.id.int, desk = TmDesk.shared
        if room.closed.isObject {
            VStack(alignment: .leading, spacing: 0) {
                Text("상담이 종료된 고객이에요 · \(TmText.when(room.closed.at))\(room.closed.by.text.map { " · \($0)" } ?? "")").ft(13, .semibold, DA.ink, lh: 1.6)
                Text("이 대화방은 더 쓸 수 없어요. 고객이 신청 폼을 새로 내면 새 상담으로 들어와요.").ft(13, .regular, DA.sub, lh: 1.6)
            }
            .padding(.horizontal, 16).padding(.vertical, 13).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(ft: 0xF4F4F6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        } else {
            TmDeskInput(text: Binding(get: { desk.drafts[id] ?? "" }, set: { desk.drafts[id] = $0 }), box: box) { stick = true; desk.send(room, feed) }
        }
    }
}

// MARK: - 도우미 칸

/// 첫 인사 → 확인할 질문 → 고객 말에 답하기 → 응대 원칙. 누르면 입력창에 들어갈 뿐, 저절로 보내지 않는다
private struct TmDeskHelper: View {
    let h: J
    let room: Int
    let put: ((String) -> String) -> Void
    @State private var step = 0
    @State private var q = ""
    @State private var rules = false
    @Environment(\.ftNav) private var nav
    private struct Spot: Equatable { let room: Int; let stage: Int }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            first
            DA.line.frame(height: 1)
            questions
            DA.line.frame(height: 1)
            answers
            DA.line.frame(height: 1)
            head("응대 원칙", open: rules) { rules.toggle() }
            if rules {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(Array(h.rules.arr.enumerated()), id: \.offset) { _, r in
                        VStack(alignment: .leading, spacing: 2) { Text(r.title.str).ft(13, .semibold, DA.ink, lh: 1.45); Text(r["text"].str).ft(13, .regular, DA.sub, lh: 1.55).fixedSize(horizontal: false, vertical: true) }
                    }
                }
                .padding(.bottom, 16)
            }
        }
        // 다른 상담으로 옮기거나 고객 말이 새로 와서 단계가 바뀌면 그 단계를 펼친다
        .onChange(of: Spot(room: room, stage: h.stage.int), initial: true) { _, now in withAnimation(DA.ease) { step = now.stage } }
        .onChange(of: room) { _, _ in q = "" }
    }

    private func head(_ title: String, no: Int? = nil, extra: String? = nil, open: Bool, _ run: @escaping () -> Void) -> some View {
        Button { withAnimation(DA.ease) { run() } } label: {
            HStack(spacing: 8) {
                if let no { Text("\(no)").ft(12, .semibold, DA.sub, lh: 1.45).monospacedDigit().frame(width: 20, height: 20).background(DA.fill, in: RoundedRectangle(cornerRadius: 7, style: .continuous)) }
                Text(title).ft(14.5, .semibold, DA.ink, lh: 1.45)
                if let extra { Text(extra).ft(12.5, .regular, DA.mute, lh: 1.45) }
                if let no, h.stage.int == no { AdTag("지금", .blue).small() }
                Spacer(minLength: 4)
                Mo("arrow-down", 16, DA.mute).rotationEffect(.degrees(open ? 180 : 0))
            }
            .padding(.vertical, 13).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityValue(open ? "펼침" : "접힘")
    }
    @ViewBuilder private func part<V: View>(_ n: Int, _ title: String, extra: String? = nil, @ViewBuilder _ inner: () -> V) -> some View {
        head(title, no: n, extra: extra, open: step == n) { step = step == n ? 0 : n }
        if step == n { VStack(alignment: .leading, spacing: 10) { inner() }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 16) }
    }
    private func tip(_ text: String) -> some View { Text(text).ft(13, .regular, DA.sub, lh: 1.55).fixedSize(horizontal: false, vertical: true) }
    private func done(_ text: String) -> some View { HStack(spacing: 4) { Mo("check-large", 14, AdTone.green.fg); Text(text).ft(13.5, .medium, AdTone.green.fg, lh: 1.45).lineLimit(1) } }
    private func line(_ text: String) { put { $0.isEmpty ? text : $0 + "\n" + text } }
    private func say<V: View>(_ title: String?, _ text: String, @ViewBuilder _ buttons: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title { Text(title).ft(13.5, .semibold, DA.ink, lh: 1.45).padding(.bottom, 4) }
            Text(text).ft(13.5, .regular, DA.text, lh: 1.6).fixedSize(horizontal: false, vertical: true).padding(.bottom, 10)
            HStack(spacing: 6) { buttons() }
        }
        .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(ft: 0xF8F8FA), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private func picks(_ items: [(title: String, run: () -> Void)]) -> some View {
        DAFlow(gap: CGSize(width: 6, height: 6)) { ForEach(items, id: \.title) { x in TmSmallPick(title: x.title, tap: x.run) } }
    }

    private var first: some View {
        part(1, "첫 인사", extra: h.greeted.bool ? "완료" : nil) {
            if h.greeted.bool { done("첫 인사를 마쳤어요") } else { say(nil, h.greeting.str) { DAButton("입력창에 넣기", .blue, small: true) { put { _ in h.greeting.str } } } }
        }
    }
    private var questions: some View {
        let list = h.questions.arr, left = list.filter { $0.value.str.isEmpty }.count
        return part(2, "확인할 질문", extra: left > 0 ? "남은 \(left)개" : "모두 확인") {
            tip(left > 0 ? "물어보기를 누르면 입력창에 질문이 들어가요. 한 번에 1~2\u{2060}개만 물어보세요." : "모두 확인했어요")
            VStack(spacing: 10) {
                ForEach(Array(list.enumerated()), id: \.offset) { _, x in
                    HStack(spacing: 10) {
                        if x.value.str.isEmpty {
                            Text(x.label.str).ft(13.5, .regular, DA.ink, lh: 1.45)
                            Spacer(minLength: 8)
                            DAButton("물어보기", small: true) { line(x.ask.str) }
                        } else {
                            done(x.label.str)
                            Spacer(minLength: 8)
                            Text(x.value.str).ft(13, .regular, DA.sub, lh: 1.45).lineLimit(1).help(x.value.str)
                        }
                    }
                    .frame(minHeight: 30)
                }
            }
        }
    }
    private var answers: some View {
        let find = q.trimmingCharacters(in: .whitespacesAndNewlines), all = h.phrases.arr
        let phrases = find.isEmpty ? h.suggest.arr.compactMap { i in i.i.flatMap { all.indices.contains($0) ? all[$0] : nil } } : Array(all.filter { TmHelperPane.hit($0, find) }.prefix(20))
        let mcs = find.isEmpty ? h.mcs.arr : h.mcs.arr.filter { $0.hay.str.contains(TmHelperPane.pack(find)) }
        return part(3, "고객 말에 답하기") {
            if let last = h.lastCustomer.text { Text("고객 마지막 말 “\(last)”").ft(13, .regular, DA.mute, lh: 1.55) }
            tip(h.tip.str)
            picks(h.empathy.strings.map { e in (e, { put { e + " " + $0 } }) })
            DASearch("멘트 찾기 (환불, 가격, 사회자 이름)", $q)
            if !find.isEmpty { tip("찾은 것 \(phrases.count + mcs.count)개") }
            ForEach(phrases.map { TmRow($0, id: $0.title.str) }) { p in
                say(p.j.title.str, p.j["text"].str) {
                    DAButton("입력창에 넣기", .blue, small: true) { put { _ in p.j["text"].str } }
                    if p.j.link.isObject { DAButton(p.j.link.label.str, small: true) { put { ($0.isEmpty ? p.j["text"].str : $0) + "\n" + p.j.link["text"].str } } }
                }
            }
            if !mcs.isEmpty {
                Text("사회자 정보 보내기").ft(13.5, .semibold, DA.ink, lh: 1.45).padding(.top, 4)
                tip("누르면 입력창에 소개와 링크가 들어가요.")
                picks(mcs.map { m in (m.name.str, { line(m["text"].str) }) })
                OpsLink(text: "사회자 전체 보기") { nav.push("/admin/tm/mcs?t=people") }
            }
            if !find.isEmpty, phrases.isEmpty, mcs.isEmpty { tip("찾는 멘트가 없어요") }
        }
    }
}
/// 작은 고르기 단추 30(도우미의 공감 말 · 사회자 이름)
private struct TmSmallPick: View {
    let title: String
    let tap: () -> Void
    @State private var over = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 9, style: .continuous)
        Button(action: tap) {
            Text(title).ft(12.5, .medium, DA.text, lh: 1.45).lineLimit(1).fixedSize().padding(.horizontal, 10).frame(height: 30)
                .background(over ? Color(ft: 0xFAFAFB) : .white, in: shape).overlay { shape.strokeBorder(DA.box, lineWidth: 1) }.contentShape(shape)
        }
        .buttonStyle(DAPress()).onHover { over = $0 }
    }
}

/// 상담 정보 — 고객 말에서 저절로 채워진 것을 확인하고 고친다
private struct TmDeskInfo: View {
    let room: J
    let feed: TmFeed
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("고객 말에서 저절로 채워져요. 맞는지 확인하고 틀리면 고쳐 주세요. 결제 뒤 사회자가 보는 선점 화면에 그대로 나가요.").ft(13, .regular, DA.mute, lh: 1.55).fixedSize(horizontal: false, vertical: true)
            ForEach(room.brief.arr.map { TmRow($0, id: $0.key.str) }) { b in field(b.j, b.id) }
            TmSaveField(label: "TM 메모", placeholder: "하객 수, 축가 · 축사, 이벤트, 주의할 점", value: room.memo.str, lines: 3, limit: 3000, help: "고객 실명 · 연락처는 쓰지 마세요. 사회자에게 보여요.") { await save("memo", $0) }
        }
    }
    private func field(_ b: J, _ key: String) -> some View {
        let value = b.value.str
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) { Text(b.label.str).ft(13, .medium, DA.sub, lh: 1.45); if let from = b.from.text { AdTag(from, from == "자동" ? .blue : .gray).small() } }
            if b.options.isArray {
                let options = b.options.arr.map(\.str)
                TmPickField(label: b.label.str, value: value, options: (options + (options.contains(value) ? [] : [value])).map { (value: $0, label: $0.isEmpty ? "선택 안 함" : $0) }) { await save(key, $0) }
            } else { TmSaveField(value: value) { await save(key, $0) }.accessibilityLabel(b.label.str) }
        }
    }
    private func save(_ key: String, _ value: String) async -> Bool { await feed.act(["action": "info", "room": room.id.int, "key": key, "value": value]) != nil }
}

/// 기록 — 직원별 답장 수 · 상담 기록
private struct TmDeskRecord: View {
    let room: J
    var body: some View {
        let answers = room.answers.arr, log = room["log"].arr
        VStack(alignment: .leading, spacing: 24) {
            AdSec("직원별 답장") {
                if answers.isEmpty { hint("아직 상담원이 답장하지 않았어요") } else {
                    TmLines {
                        ForEach(Array(answers.enumerated()), id: \.offset) { _, a in
                            HStack(spacing: 12) { Text(a.label.str).ft(14, .semibold, DA.ink, lh: 1.45); Spacer(minLength: 0); Text("\(a.count.int.comma)건").ft(12.5, .regular, DA.mute, lh: 1.45).monospacedDigit() }.padding(.vertical, 10)
                        }
                    }
                }
            }
            AdSec("상담 기록", count: log.isEmpty ? nil : "\(log.count)") {
                if log.isEmpty { hint("기록이 없어요") } else {
                    TmLines {
                        ForEach(Array(log.enumerated()), id: \.offset) { _, l in
                            VStack(alignment: .leading, spacing: 2) { Text(l["text"].str).ft(14, .medium, DA.ink, lh: 1.5).fixedSize(horizontal: false, vertical: true); Text(TmText.when(l.at)).ft(12.5, .regular, DA.mute, lh: 1.45).monospacedDigit() }
                                .frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 10)
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
    }
    private func hint(_ text: String) -> some View { Text(text).ft(13, .regular, DA.mute, lh: 1.55) }
}
