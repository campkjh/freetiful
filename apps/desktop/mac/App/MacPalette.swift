import SwiftUI
import UIKit

/// ⌘K 전체 찾기 — 웹 ad3/palette.tsx 와 같은 창(580 · r24). ↑↓ 옮기기 · Enter 열기 · Esc 닫기
struct MacPalette: View {
    static func open() {
        guard let root = FTNav.shared.root, root.presentedViewController == nil else { return }
        let c = MacCover(rootView: AnyView(MacPalette()))
        root.present(c, animated: false)
    }
    @State private var query = ""
    @State private var found: [(title: String, hits: [AdHit])] = []
    @State private var busy = false
    @State private var cur = 0
    @State private var on = false
    @FocusState private var typing: Bool

    private var term: String { query.trimmingCharacters(in: .whitespaces) }
    private var groups: [(title: String, hits: [AdHit])] {
        var out: [(title: String, hits: [AdHit])] = []
        let screens = AdFinder.screens(term)
        if term.isEmpty {
            if !screens.isEmpty { out.append(("최근 본 화면", screens)) }
            let seen = Set(screens.map(\.path))
            let rest = MacMenu.sections.flatMap { s in s.groups.flatMap { m in m.items.map { (s.title, m, $0) } } }.filter { !seen.contains($0.2.path) }.prefix(max(0, 9 - screens.count))
            out.append(("화면", rest.map { AdHit(id: "s" + $0.2.path, title: $0.2.title, right: $0.1.title == $0.2.title ? $0.0 : $0.1.title, path: $0.2.path) }))
        } else if !screens.isEmpty { out.append(("화면", screens)) }
        return out + found
    }

    var body: some View {
        let groups = groups, all = groups.flatMap(\.hits), at = min(cur, max(0, all.count - 1))
        ZStack(alignment: .top) {
            Color(ft: 0x14141E).opacity(on ? 0.28 : 0).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { close() }
            VStack(spacing: 0) {
                HStack(spacing: 11) {
                    Mo("search", 20, DA.mute)
                    TextField("", text: $query, prompt: Text("회원 이름 · 번호, 결제, 화면 이름").foregroundStyle(DA.dis)).textFieldStyle(.plain).font(.ft(17, .medium)).foregroundStyle(DA.ink)
                        .focused($typing).autocorrectionDisabled().textInputAutocapitalization(.never)
                        .onSubmit { if all.indices.contains(at) { go(all[at]) } }
                        .onKeyPress(.downArrow) { cur = min(all.count - 1, at + 1); return .handled }
                        .onKeyPress(.upArrow) { cur = max(0, at - 1); return .handled }
                        .onKeyPress(.escape) { close(); return .handled }
                    if busy { ProgressView().controlSize(.small) }
                }
                .padding(.horizontal, 20).frame(height: 60)
                .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
                ScrollViewReader { reader in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(groups, id: \.title) { g in
                                Text(g.title).ft(12, .medium, DA.mute).padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 5)
                                ForEach(g.hits) { h in row(h, all.firstIndex { $0.id == h.id } == at) { i in cur = i } .id(h.id) }
                            }
                            if all.isEmpty {
                                VStack(spacing: 5) { if !busy { Text("찾은 게 없어요").ft(14, .semibold, DA.ink) }; Text(busy ? "찾고 있어요" : "이름은 두 글자, 전화번호는 네 자리부터 찾아요").ft(13, .regular, DA.mute) }.frame(maxWidth: .infinity).padding(.vertical, 40)
                            }
                        }
                        .padding(8)
                    }
                    .onChange(of: at) { _, i in if all.indices.contains(i) { reader.scrollTo(all[i].id) } }
                }
                .frame(maxHeight: 440).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 14) { key("↑↓", "옮기기"); key("Enter", "열기"); key("Esc", "닫기"); Spacer() }
                    .padding(.horizontal, 20).padding(.vertical, 10).overlay(alignment: .top) { Rectangle().fill(DA.line).frame(height: 1) }
            }
            .frame(width: 580)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: Color(ft: 0x14183C).opacity(0.2), radius: 35, y: 24)
            .padding(.top, 100)
            .opacity(on ? 1 : 0).offset(y: on ? 0 : -10).scaleEffect(on ? 1 : 0.985, anchor: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { withAnimation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.26)) { on = true }; typing = true }
        .task(id: term) {
            cur = 0
            guard term.count >= 2 else { found = []; busy = false; return }
            busy = true
            try? await Task.sleep(for: .milliseconds(260))
            guard !Task.isCancelled, let out = await AdFinder.people(term) else { return }
            found = out; busy = false
        }
    }
    private func key(_ k: String, _ t: String) -> some View {
        HStack(spacing: 4) { Text(k).ft(11, .semibold, DA.sub).padding(.horizontal, 5).padding(.vertical, 1).background(DA.fill, in: RoundedRectangle(cornerRadius: 5)); Text(t).ft(12, .regular, DA.mute) }
    }
    private func row(_ h: AdHit, _ on: Bool, _ hover: @escaping (Int) -> Void) -> some View {
        Button { go(h) } label: {
            HStack(spacing: 11) {
                if !h.id.hasPrefix("s") { DAAvatar(h.photo, h.title, 30) }
                VStack(alignment: .leading, spacing: 1) { DA1(h.title); if let sub = h.sub, !sub.isEmpty { DA2(sub) } }.frame(maxWidth: .infinity, alignment: .leading)
                if let right = h.right { Text(right).ft(12.5, .regular, DA.mute).lineLimit(1) }
            }
            .padding(.horizontal, 12).padding(.vertical, 6).frame(minHeight: 46)
            .background(on ? Color(ft: 0xF4F4F7) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { over in if over { let all = groups.flatMap(\.hits); if let i = all.firstIndex(where: { $0.id == h.id }) { hover(i) } } }
    }
    private func go(_ h: AdHit) { close { FTNav.shared.root?.travel(h.path) } }
    private func close(_ then: (() -> Void)? = nil) {
        withAnimation(.easeOut(duration: 0.18)) { on = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { MacCover.top?.dismiss(animated: false) { then?() } }
    }
}

/// 창 전체를 덮는 투명한 바탕(찾기 창 · 이슈 서랍)
final class MacCover: UIHostingController<AnyView> {
    static weak var top: MacCover?
    override init(rootView: AnyView) {
        super.init(rootView: AnyView(rootView.tint(.ftBlue)))
        modalPresentationStyle = .overFullScreen
        modalTransitionStyle = .crossDissolve
        view.backgroundColor = .clear
        Self.top = self
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
}

/// 어드민 메뉴 위의 종 — 새 이슈 수
struct MacIssueBell: View {
    var body: some View {
        let n = AdIssues.shared.unseen
        DAIcon("bell-stroke", "운영 이슈", badge: n) { MacIssueDrawer.open() }.task { await AdIssues.shared.watch() }
    }
}

/// 운영 이슈 서랍 420 — 웹 AdminIssuePanel 과 같은 배치. 오른쪽에서 밀려 나온다
struct MacIssueDrawer: View {
    static func open() {
        guard let root = FTNav.shared.root, root.presentedViewController == nil else { return }
        root.present(MacCover(rootView: AnyView(MacIssueDrawer())), animated: false)
    }
    @State private var on = false
    @State private var kind = "all"
    /// 서랍을 연 뒤 본 것도 닫을 때까지는 새 이슈 자리에 둔다
    @State private var fresh: Set<String> = []
    @State private var spin = 0.0
    private let issues = AdIssues.shared
    private static let kinds = [("all", "전체", "운영 이슈"), ("payment", "결제", "결제 이슈"), ("settlement", "정산", "정산 대기"), ("pro", "사회자 승인", "승인 대기")]
    private static let icon = ["payment": "receipt", "payment-pending": "calendar-line-stroke", "payment-failed": "warning-circle", "settlement": "excel", "pro": "user"]

    var body: some View {
        let rows = issues.rows.filter { kind == "all" || $0.kind.hasPrefix(kind) }
        let new = rows.filter { fresh.contains($0.id) }, past = rows.filter { !fresh.contains($0.id) }
        ZStack(alignment: .trailing) {
            Color.black.opacity(on ? 0.25 : 0).ignoresSafeArea().contentShape(Rectangle()).onTapGesture { close() }
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    DAIcon("arrow-left", "운영 이슈 닫기  Esc", size: 20) { close() }
                    Spacer()
                    DAIcon("refresh", "다시 받기 · 15초마다 저절로 받아요", size: 20) { withAnimation(.easeInOut(duration: 0.7)) { spin += 360 }; Task { await issues.load() } }.rotationEffect(.degrees(spin))
                }
                .padding(.horizontal, 12).frame(height: 52)
                title
                ScrollView {
                    list(new, past)
                    .padding(.bottom, 40)
                }
            }
            .frame(width: 420).frame(maxHeight: .infinity)
            .background { Color.white.ignoresSafeArea().shadow(color: Color(ft: 0x0F172A).opacity(0.12), radius: 20, x: -12) }
            .offset(x: on ? 0 : 460)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { fresh = Set(issues.rows.map(\.id).filter { !issues.seen.contains($0) }); withAnimation(.easeOut(duration: 0.3)) { on = true } }
        .onChange(of: issues.rows.map(\.id)) { _, ids in fresh.formUnion(ids.filter { !issues.seen.contains($0) }) }
        .onDisappear { issues.markSeen() }
        .background { Button("닫기") { close() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }
    private func list(_ new: [AdIssues.Issue], _ past: [AdIssues.Issue]) -> some View {
        LazyVStack(alignment: .leading, spacing: 0) {
            if !issues.loaded, issues.failed {
                VStack(alignment: .leading, spacing: 12) { Text("이슈를 불러오지 못했어요").ft(16, .regular, Color(ft: 0x4E5968)); DAButton("다시 받기", .blue) { Task { await issues.load() } } }.padding(20)
            } else if !issues.loaded { ForEach(0..<4, id: \.self) { _ in AdRowSkeleton() } } else if new.isEmpty, past.isEmpty {
                VStack(spacing: 6) {
                    Mo("bell-stroke", 30, DA.mute).frame(width: 64, height: 64).background(Color(ft: 0xF2F4F6), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).padding(.bottom, 10)
                    Text(kind == "all" ? "확인할 이슈가 없어요" : "\(Self.kinds.first { $0.0 == kind }?.1 ?? "") 이슈가 없어요").ft(17, .semibold, Color(ft: 0x333D4B))
                    Text("결제 · 정산 대기 · 승인 대기가 생기면 여기에서 알려 드릴게요").ft(14, .regular, Color(ft: 0x8B95A1))
                }
                .frame(maxWidth: .infinity).padding(.top, 96)
            } else {
                ForEach(new) { line($0, true) }
                if !past.isEmpty { Text("지난 이슈").ft(17, .bold, .ftInk).padding(.horizontal, 20).padding(.top, new.isEmpty ? 12 : 32).padding(.bottom, 4) }
                ForEach(past) { line($0, false) }
            }
        }
    }
    private var title: some View {
        Menu {
            ForEach(Self.kinds, id: \.0) { k in Button { withAnimation(.easeOut(duration: 0.18)) { kind = k.0 } } label: { if kind == k.0 { Label(k.1, systemImage: "checkmark") } else { Text(k.1) } } }
            Divider()
            Button("모두 확인", image: .init(name: "mo-check-large", bundle: .main)) { issues.markSeen(); withAnimation(.easeOut(duration: 0.2)) { fresh = [] } }
        } label: {
            HStack(spacing: 6) { Text(Self.kinds.first { $0.0 == kind }?.2 ?? "운영 이슈").ft(26, .bold, .ftInk, ls: -0.5); Mo("arrow-down", 20, Color(ft: 0x8B95A1)) }.contentShape(Rectangle())
        }
        .buttonStyle(.plain).menuIndicator(.hidden).padding(.horizontal, 20).padding(.top, 4).padding(.bottom, 12)
    }
    private func line(_ it: AdIssues.Issue, _ new: Bool) -> some View {
        Button { close { FTNav.shared.root?.travel(it.path) } } label: {
            HStack(alignment: .top, spacing: 12) {
                Mo(Self.icon[it.kind] ?? "info-circle-line", 21, it.kind == "payment-failed" ? Color(ft: 0xE5484D) : DA.text).frame(width: 40, height: 40).background(new ? .white : Color(ft: 0xF2F4F6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(it.title).ft(17, .semibold, Color(ft: 0x333D4B), lh: 1.45)
                    Text(it.body).ft(16, .regular, Color(ft: new ? 0x4E5968 : 0x6B7684), lh: 1.5).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(FTDate.relative(it.at)).ft(13, .regular, Color(ft: 0xB0B8C1)).padding(.top, 5)
            }
            .padding(.horizontal, 20).padding(.vertical, 14).background(new ? Color(ft: 0xF2F6FC) : .white).contentShape(Rectangle())
        }
        .buttonStyle(FTRowPress())
    }
    private func close(_ then: (() -> Void)? = nil) {
        withAnimation(.easeOut(duration: 0.28)) { on = false }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) { MacCover.top?.dismiss(animated: false) { then?() } }
    }
}
