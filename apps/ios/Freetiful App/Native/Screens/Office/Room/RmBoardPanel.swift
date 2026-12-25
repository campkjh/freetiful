import Observation
import SwiftUI

/// 채팅 정리 판 열기 — tab = account · issues · files · bug · feature · notice · free · meeting
@MainActor
enum OtBoard {
    static func open(roomId: String, tab: String) { RmNav.push("/chat/office/\(roomId)/board?tab=\(tab)") }
}

/// 정리 판의 자료. 아이디 · 가린 비번이 들어 있어 메모리에만 둔다(기기에 남기지 않는다)
@MainActor
@Observable
final class RmBoardModel {
    struct Account: Identifiable, Hashable {
        let id, folder, login, masked, lastSeen: String
        let count: Int
        let ai: Bool
        init(_ j: J) {
            id = j.id.str; folder = j.folder.str; login = j.login.str; masked = j.secret_masked.str; lastSeen = j.last_seen.str
            count = j["count"].int; ai = j.folder_source.str == "ai"
        }
    }
    struct Folder: Identifiable, Hashable { let name: String; let items: [Account]; var id: String { name } }
    enum Tab: Hashable {
        case account, issues, files, talk(OtCategory)
        static let all: [Tab] = [.account, .issues, .files] + OtCategory.allCases.filter { $0 != .account }.map(Tab.talk)
        init(_ raw: String?) {
            self = switch raw {
            case "issues": .issues
            case "files": .files
            case let raw?: OtCategory(rawValue: raw).map { $0 == .account ? .account : .talk($0) } ?? .account
            default: .account
            }
        }
        var title: String {
            switch self { case .account: OtCategory.account.label; case .issues: "AI 이슈"; case .files: "파일"; case .talk(let c): c.label }
        }
    }

    let roomId: String
    private(set) var ready = false
    private(set) var notReady = false
    private(set) var failed: String?
    private(set) var folders: [Folder] = []
    private(set) var files: [OtMessage] = []
    private(set) var recent: [OtCategory: [OtMessage]] = [:]
    private(set) var counts: [OtCategory: Int] = [:]
    private(set) var issues: [OtIssue] = []
    private(set) var canHandOff = false
    /// 되풀이 읽기와 손으로 고친 뒤 읽기가 겹친다 — 늦게 온 옛 답은 버린다
    @ObservationIgnored private var turn = 0
    init(_ roomId: String) { self.roomId = roomId }

    func count(_ t: Tab) -> Int {
        switch t {
        case .account: folders.reduce(0) { $0 + $1.items.count }
        case .issues: issues.count
        case .files: files.count
        case .talk(let c): counts[c] ?? 0
        }
    }
    func load() async {
        turn += 1
        let my = turn
        async let b = OfficeAPI.call("board", ["room_id": roomId], timeout: 15)
        async let i = OfficeAPI.call("issues", ["room_id": roomId], timeout: 15)
        let (board, issue) = await (b, i)
        guard my == turn, !board.cancelled else { return }
        withAnimation(.ftSnappy) {
            if let j = issue.j {
                issues = j.issues.arr.map(OtIssue.init).filter { $0.status != "dismissed" }
                canHandOff = j.can_handoff.bool
            }
            guard let j = board.j?.board else {
                notReady = board.fail?.code == "NOT_READY"
                if !ready { failed = board.fail?.say("불러오지 못했어요") ?? "불러오지 못했어요" }
                return
            }
            folders = j.folders.arr.map { Folder(name: $0.folder.str, items: $0.items.arr.map(Account.init)) }
            files = j.files.arr.map(OtMessage.init)
            for c in OtCategory.allCases {
                recent[c] = j.recent[c.rawValue].arr.map(OtMessage.init)
                counts[c] = j.counts[c.rawValue].int
            }
            ready = true; notReady = false; failed = nil
        }
    }
    func retry() { failed = nil; Task { await load() } }
}

struct RmBoardScreen: View {
    @State private var model: RmBoardModel
    @State private var tab: RmBoardModel.Tab
    init(roomId: String, tab: String?) { _model = State(initialValue: RmBoardModel(roomId)); _tab = State(initialValue: .init(tab)) }

    var body: some View {
        ScrollViewReader { scroll in
            ScrollView {
                LazyVStack(spacing: 10) { page }
                    .padding(.top, 4).padding(.bottom, 28).id("top")
                    .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .top, spacing: 0) { tabs }
            .onChange(of: tab) { scroll.scrollTo("top", anchor: .top) }
        }
        .background(Color.ftFill.ignoresSafeArea())
        .ftBar("채팅 정리")
        .officeEvery(8, id: model.roomId) { await model.load() }
    }

    /// 떠 있는 유리 탭 — 글이 그 밑으로 지나간다
    private var tabs: some View {
        ScrollViewReader { row in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(RmBoardModel.Tab.all, id: \.self) { t in
                        let on = t == tab
                        Button {
                            guard !on else { return }
                            FTHaptic.select()
                            withAnimation(.ftSnappy) { tab = t }
                        } label: {
                            HStack(spacing: 5) {
                                Text(t.title).ft(14.5, on ? .bold : .semibold, on ? .white : .ftInk2, ls: -0.3)
                                Text("\(model.count(t))").ft(13.5, .semibold, on ? .white.opacity(0.7) : .ftHint, ls: 0).contentTransition(.numericText())
                            }
                            .padding(.horizontal, 14).frame(height: 38).contentShape(Capsule())
                            .ftGlass(Capsule(), tint: on ? .ftInk : .white.opacity(0.6), interactive: true)
                        }
                        .buttonStyle(.plain).id(t).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16).padding(.top, 6).padding(.bottom, 12)
            }
            .scrollClipDisabled()
            .onChange(of: tab) { _, next in withAnimation(.ftOut(0.4)) { row.scrollTo(next, anchor: .center) } }
            .onAppear { row.scrollTo(tab, anchor: .center) }
        }
    }

    @ViewBuilder private var page: some View {
        if model.notReady { OfNotReady(what: "사내 채팅").obCard(top: 0) }
        else if let failed = model.failed { FTErrorView(message: failed) { model.retry() }.obCard(top: 0) }
        else if !model.ready {
            ForEach(Array([132.0, 88, 88].enumerated()), id: \.offset) { _, h in FTShimmer().frame(height: h).clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.horizontal, 16) }
        } else {
            switch tab {
            case .account: RmAccounts(model: model)
            case .issues:
                if model.issues.isEmpty { OfEmpty("twinkle", "AI 가 짚은 이슈가 없어요", "버그제보·추가개발 글을 보내면 여기에 모여요").obCard(top: 0) }
                ForEach(Array(model.issues.enumerated()), id: \.element.id) { i, x in RmIssueCard(issue: x, canHandOff: model.canHandOff) { await model.load() }.padding(.horizontal, 16).ftRise(rise(i), distance: 8) }
            case .files:
                if model.files.isEmpty { OfEmpty("file", "올린 파일이 없어요").obCard(top: 0) } else {
                    LazyVStack(spacing: 0) { ForEach(model.files) { m in RmFileRow(m: m) { OtPreview.open(m, among: model.files) } } }.padding(.vertical, 6).obCard(top: 0)
                }
            case .talk(let c):
                let list = model.recent[c] ?? []
                if list.isEmpty { OfEmpty("chat", "\(c.label) 글이 없어요").obCard(top: 0) }
                ForEach(Array(list.enumerated()), id: \.element.id) { i, m in
                    RmTalkCard(m: m) { RmNav.back(model.roomId, .jump(id: m.id, at: m.createdAt)) }.padding(.horizontal, 16).ftRise(rise(i), distance: 8)
                }
            }
        }
    }
    private func rise(_ i: Int) -> Double { Double(min(i, 10)) * 0.03 }
}

extension OtMessage {
    /// 12/07 — 정리 판의 짧은 날짜
    var mmdd: String { FTDate.text(at, "MM/dd") }
}

/// 올린 파일 한 줄 — 모아 보기의 파일 칸과 같이 쓴다
struct RmFileRow: View {
    let m: OtMessage
    let open: () -> Void
    var body: some View {
        if let a = m.attachment {
            Button { FTHaptic.tap(); open() } label: {
                HStack(spacing: 14) {
                    Group { if m.isViewable { RmThumb(m: m, side: 52, small: true) } else { RmBadge(name: a.name, mime: a.mime, size: 52, radius: 14) } }
                        .frame(width: 52, height: 52).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous)).ftZoomSource("rm-\(m.id)", radius: 14)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(a.name).ft(15.5, .semibold, .ftInk, ls: -0.3).lineLimit(1).truncationMode(.middle)
                        Text("\(a.sizeLabel) · \(m.senderName) · \(m.mmdd)").ft(13, .regular, .ftHint, ls: 0).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    OfIcon("eyeOn", 17, .ftBlue).frame(width: 36, height: 36).background(Color.ftBlueSoft, in: Circle())
                }
                .padding(.horizontal, 16).padding(.vertical, 10)
            }
            .buttonStyle(FTRowPress())
        }
    }
}

/// 분류별 글 한 장 — 누르면 채팅방 그 자리로
private struct RmTalkCard: View {
    let m: OtMessage
    let jump: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); jump() } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    OtFace(seed: m.seed, 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(m.senderName.ofNil ?? m.senderLogin).ft(14.5, .bold, .ftInk, ls: -0.2).lineLimit(1)
                        Text("\(m.mmdd) \(OtFormat.clock(m.at))").ft(12, .regular, .ftHint, ls: 0)
                    }
                    Spacer(minLength: 0)
                    RmCategoryTag(m.category)
                }
                if !m.body.isEmpty { Text(m.body).ft(15.5, .regular, .ftInk, lh: 1.55).fixedSize(horizontal: false, vertical: true).padding(.top, 10) }
                attachment.padding(.top, 10)
                if let note = m.imageSummary?.ofNil {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 4) { OfIcon("twinkle", 11, .ftBlue); Text("이미지 분석").ft(13, .bold, .ftBlue, ls: -0.2) }
                        Text(note).ft(13.5, .regular, .ftInk3, lh: 1.5).fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.vertical, 10)
                    .background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).padding(.top, 10)
                }
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 16).padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(FTPress(scale: 0.985))
    }
    @ViewBuilder private var attachment: some View {
        if let a = m.attachment {
            if a.kind == .gif, let src = a.url ?? m.attachmentURL {
                let w = CGFloat(a.w ?? 120), h = CGFloat(a.h ?? 120)
                Button { FTHaptic.tap(); OtPreview.open(m) } label: {
                    RmGif(src: src).frame(width: 120, height: min(160, max(60, 120 * h / max(1, w)))).background(Color.ftFill).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .ftZoomSource("rm-\(m.id)", radius: 12)
                }
                .buttonStyle(FTPress(scale: 0.97)).accessibilityLabel("GIF 크게 보기")
            } else {
                Button { FTHaptic.tap(); OtPreview.open(m) } label: {
                    HStack(spacing: 8) {
                        OfIcon(m.isVideo ? "video" : "file", 17, .ftInk3)
                        Text(a.name).ft(14, .semibold, .ftInk2, ls: -0.2).lineLimit(1).truncationMode(.middle)
                    }
                    .padding(.horizontal, 12).frame(height: 40).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                .buttonStyle(FTPress(scale: 0.97))
            }
        }
    }
}

struct RmCategoryTag: View {
    let c: OtCategory
    init(_ c: OtCategory) { self.c = c }
    var body: some View { Text(c.label).ft(12.5, .bold, c.fg, ls: -0.2).padding(.horizontal, 9).frame(height: 24).background(c.bg, in: Capsule()).fixedSize() }
}

/// 작은 움짤 — 보이는 동안만 움직인다
struct RmGif: UIViewRepresentable {
    let src: String
    func makeUIView(context: Context) -> Player { Player(src) }
    func updateUIView(_ v: Player, context: Context) {}
    static func dismantleUIView(_ v: Player, coordinator: ()) { v.stop() }
    func sizeThatFits(_ p: ProposedViewSize, uiView: Player, context: Context) -> CGSize? { p.replacingUnspecifiedDimensions() }

    final class Player: UIImageView {
        private let src: String
        private var data: Data?
        private var turn = 0
        init(_ src: String) { self.src = src; super.init(frame: .zero); contentMode = .scaleAspectFill; clipsToBounds = true }
        @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }
        override func didMoveToWindow() { super.didMoveToWindow(); if window == nil { stop() } else { play() } }
        func stop() { turn += 1 }
        private func play() {
            turn += 1
            let my = turn
            Task { [weak self, src] in
                guard let data = try? await FTImageLoader.shared.data(src), let self, my == turn else { return }
                image = image ?? UIImage(data: data)
                CGAnimateImageDataWithBlock(data as CFData, nil) { [weak self] _, frame, stop in
                    guard let self, my == turn else { stop.pointee = true; return }
                    image = UIImage(cgImage: frame)
                }
            }
        }
    }
}
