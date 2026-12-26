import SwiftUI

/// 운영 글 쓰기 · 고치기 — /admin/operator/posts/new · /admin/operator/posts/:id
/// 접으면 위 칸으로 쓰기와 미리보기를 오가고, 펼치면 왼쪽에서 쓰는 대로 오른쪽이 바로 바뀐다
struct CnOpEditScreen: View {
    @State private var edit: CnOpForm
    @State private var pane = "edit"
    @State private var look = "feed"
    @State private var width: CGFloat = 0
    @Environment(\.ftNav) private var nav

    init(id: String, profile: String) { _edit = State(initialValue: CnOpForm(id: id == "new" ? nil : id, profile: profile)) }
    private var wide: Bool { width >= 760 }

    var body: some View { if AdLook.desk { desk } else { phone } }
    /// 맥 — 조절 칸 | 휴대폰, 저장은 판 머리에서
    private var desk: some View {
        CnOpDeskEdit(edit: edit) { Task { await save() } }
            .ftBar(edit.isNew ? "새 글" : edit.post?.title ?? "운영 글", items: (edit.post == nil ? [] : [.more(menu)]) + [
                FTBarItem("out", .text("나가기"), "나가기") { if stay() { nav.pop() } },
                FTBarItem("save", .text(edit.busy ? "저장하는 중" : edit.button), edit.button, enabled: edit.dirty && !edit.uploading && !edit.busy, strong: true) { Task { await save() } },
            ], onBack: stay)
            .task { await edit.load() }
    }
    /// 그대로 나가도 되나 — 고치던 것이 있으면 묻고, 나가겠다고 하면 그때 나간다
    private func stay() -> Bool {
        guard edit.dirty, !edit.busy else { return true }
        Task { if await CnText.leave() { nav.pop() } }
        return false
    }
    private var phone: some View {
        Group {
            if wide {
                HStack(spacing: 0) {
                    fields.frame(maxWidth: 480)
                    preview(look).adTopBar { looks([("feed", "피드"), ("post", "글 상세")], $look) }.frame(maxWidth: .infinity)
                }
            } else {
                ZStack {
                    fields.opacity(pane == "edit" ? 1 : 0).allowsHitTesting(pane == "edit").accessibilityHidden(pane != "edit")
                    if pane != "edit" { preview(pane).transition(.opacity) }
                }
                .adTopBar { looks([("edit", edit.isNew ? "쓰기" : "고치기"), ("feed", "피드"), ("post", "글 상세")], $pane) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ftBottomBar {
            FTButton(edit.button, loading: edit.busy, enabled: edit.dirty && !edit.uploading) { ftHideKeyboard(); Task { await save() } }
        }
        .background(Color.adBack.ignoresSafeArea())
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .ftBar(edit.isNew ? "새 글" : edit.post?.title ?? "운영 글", items: edit.post == nil ? [] : [.more(menu)], onBack: {
            guard edit.dirty, !edit.busy else { return true }
            Task { if await CnText.leave() { nav.pop() } }
            return false
        })
        .task { await edit.load() }
        .onChange(of: pane) { _, _ in ftHideKeyboard() }
    }

    private func looks(_ items: [(String, String)], _ value: Binding<String>) -> some View {
        Picker("미리볼 화면", selection: value.animation(.easeOut(duration: 0.18))) { ForEach(items, id: \.0) { Text($0.1).tag($0.0) } }
            .pickerStyle(.segmented).frame(maxWidth: 420).padding(.horizontal, FT.gutter).padding(.top, 4).padding(.bottom, 8)
    }
    private var menu: [FTMenuItem] {
        guard let p = edit.post else { return [] }
        return (p.live ? [FTMenuItem("앱 화면으로 보기", symbol: "arrow.up.forward.app") { nav.push("/community/\(FTRoutes.escape(p.id))") }] : [])
            + (p.status == "scheduled" ? [FTMenuItem("예약 취소하기", symbol: "calendar.badge.minus") { Task { await edit.update("unschedule") } }] : [])
            + [FTMenuItem("완전히 지우기", symbol: "trash", danger: true, separated: true) { Task { if await edit.remove() { nav.pop() } } }]
    }
    private func save() async {
        if edit.isNew { if let id = await edit.create() { nav.replace("/admin/operator/posts/\(FTRoutes.escape(id))") } } else { await edit.update("save") }
    }

    // MARK: 쓰는 칸

    private var fields: some View {
        ScrollView {
            VStack(spacing: 12) {
                if edit.ready {
                    if let post = edit.post { CnOpStateCard(edit: edit, post: post) }
                    whoCard
                    AdCard("글") {
                        VStack(alignment: .leading, spacing: 18) {
                            VStack(alignment: .leading, spacing: 8) {
                                CnLabel("제목", count: "\(edit.form.title.count)/120")
                                FTField(nil, "제목", text: $edit.form.title, limit: 120)
                            }
                            VStack(alignment: .leading, spacing: 8) {
                                CnLabel("본문", count: "\(edit.form.content.count.comma)/10,000")
                                FTTextArea(nil, "웨딩숲 회원에게 보일 글", text: $edit.form.content, minLines: 9)
                                    .onChange(of: edit.form.content) { _, next in if next.count > 10_000 { edit.form.content = String(next.prefix(10_000)) } }
                            }
                        }
                    }
                    AdCard("사진", help: "끌어서 순서를 바꾸고, 누르면 맨 앞으로 와요.") {
                        CnPhotos(items: $edit.form.images, max: CnOpForm.maxPhotos, busy: edit.uploading) { Task { await edit.addPhotos() } }
                    }
                    if edit.isNew { whenCard }
                    AdCard("메모", help: "변경 이력에만 남아요. 회원에게는 보이지 않아요.") { FTField(nil, "예: 웨딩홀 투어 안내", text: $edit.reason, limit: 200) }
                    if let post = edit.post, post.shown {
                        AdCard("실제 반응") {
                            VStack(alignment: .leading, spacing: 12) {
                                AdInfo([.init("좋아요", post.stats.likeText), .init("댓글", post.stats.commentText), .init("조회", post.stats.views.comma), .init("테스트 수치", CnEnv.shared.test ? post.test?.text : nil)])
                                FTPill(title: "반응 수치에서 보기", height: 38) { nav.push("/admin/operator/metrics?open=\(FTRoutes.escape(post.id))") }
                            }
                        }
                        .task { await CnEnv.shared.load() }
                    }
                } else if let error = edit.error {
                    FTErrorView(message: error) { Task { await edit.loadPost() } }.frame(minHeight: 320).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                } else { AdCard { AdDetailSkeleton() } }
            }
            .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 28)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private var whoCard: some View {
        let people = CnProfiles.shared
        return AdCard("누가 · 어디에", help: edit.locksProfile ? "이미 게시한 글은 쓴 프로필을 바꿀 수 없어요." : nil) {
            VStack(alignment: .leading, spacing: 18) {
                CnPickField(label: "운영 프로필", placeholder: people.loaded && people.all.isEmpty ? "먼저 프로필을 만들어 주세요" : "프로필 고르기", text: edit.profile?.label, enabled: !edit.locksProfile) {
                    Picker("운영 프로필", selection: $edit.form.profileId) { ForEach(people.all.filter { $0.isActive || $0.id == edit.form.profileId }) { Text($0.label).tag($0.id) } }
                }
                if people.loaded, people.all.isEmpty { FTPill(title: "운영 프로필 만들기", height: 38) { nav.push("/admin/operator/profiles?open=new") } }
                CnPickField(label: "카테고리", placeholder: "카테고리 고르기", text: edit.group.map { "\($0.major) · \($0.name)" }) {
                    CnGroupOptions(groups: edit.groups, value: $edit.form.groupId)
                }
            }
        }
    }
    private var whenCard: some View {
        AdCard("언제 올릴까요") {
            VStack(alignment: .leading, spacing: 14) {
                Picker("언제 올릴까요", selection: $edit.mode.animation(.ftSpring)) { ForEach(CnOpForm.Mode.allCases, id: \.self) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
                if edit.mode == .schedule { CnWhen(date: $edit.when).transition(.opacity.combined(with: .move(edge: .top))) }
            }
        }
    }

    // MARK: 미리보기

    private func preview(_ look: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if look == "post" {
                    HStack(spacing: 6) { FTIcon("ic-ChevronLeft", 24); Text(edit.group?.name ?? "카테고리").ft(17, .bold, .ftInk) }.frame(height: 54)
                } else { Text("웨딩숲").ft(21, .bold, .ftInk).frame(height: 54).padding(.leading, 4) }
                CnAppPost(edit.look, feed: look == "feed", hint: true).padding(.top, 6)
                if look == "feed" { ghost; ghost }
            }
            .padding(.horizontal, 18).padding(.bottom, 24)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(Color.ftLine) }
            .frame(maxWidth: 400).frame(maxWidth: .infinity)
            .padding(.horizontal, FT.gutter).padding(.vertical, 10)
        }
    }
    /// 피드의 다른 글 자리
    private var ghost: some View {
        HStack(alignment: .top, spacing: 12) {
            Circle().fill(Color.ftFill).frame(width: 42, height: 42)
            VStack(alignment: .leading, spacing: 8) {
                ForEach([110, 64, 240, 170], id: \.self) { (w: CGFloat) in Capsule().fill(Color.ftFill).frame(width: w, height: 11) }
            }
            .padding(.top, 6)
        }
        .padding(.top, 20)
        .overlay(alignment: .top) { Color.ftFill.frame(height: 1) }
        .padding(.top, 20)
        .accessibilityHidden(true)
    }
}

/// 지금 상태 — 임시저장 · 예약이면 시각을 고르고, 올린 글이면 내리고 다시 올린다
private struct CnOpStateCard: View {
    @Bindable var edit: CnOpForm
    let post: CnOpPost
    var body: some View {
        let off = edit.busy || edit.uploading
        AdCard("지금 상태") {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    post.tag
                    Text(post.status == "scheduled" ? "\(CnText.stamp(post.publishAt))에 올라가요" : post.status == "draft" ? "앱에는 안 보여요" : "\(CnText.stamp(post.createdAt)) 게시").ft(14, .medium, .ftSub).monospacedDigit()
                }
                if post.waiting { CnWhen(date: $edit.when) }
                FTFlow(gap: 8, lineGap: 8) {
                    if post.waiting {
                        pill("지금 게시하기", "publish", main: true, off: off)
                        pill(post.status == "scheduled" ? "예약 시각 바꾸기" : "이 시각에 예약하기", "schedule", off: off || edit.past || edit.sameTime)
                    } else if post.live { pill("비공개로 바꾸기", "private", off: off) }
                    else { pill(post.status == "private" ? "다시 공개하기" : "다시 보이게 하기", "publish", main: true, off: off) }
                }
            }
        }
    }
    private func pill(_ title: String, _ action: String, main: Bool = false, off: Bool) -> some View {
        FTPill(title: title, fg: main ? .ftBlueDeep : .ftInk3, bg: main ? .ftBlueSoft : .ftFill, height: 40) { ftHideKeyboard(); Task { await edit.update(action) } }.disabled(off).opacity(off ? 0.45 : 1)
    }
}

/// 예약 날짜 · 시각(한국 시각 · 시스템 고르기)
struct CnWhen: View {
    @Binding var date: Date
    var body: some View {
        // 좁으면 이름을 위로 — 시스템 고르기가 이름을 한 글자씩 꺾어 버린다
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { name; Spacer(minLength: 0); picker }
            VStack(alignment: .leading, spacing: 8) { name; picker }
        }
    }
    private var name: some View { Text("올릴 때").ft(16, .semibold, .ftInk2).fixedSize().accessibilityHidden(true) }
    private var picker: some View {
        DatePicker("올릴 때", selection: $date, displayedComponents: [.date, .hourAndMinute]).labelsHidden().fixedSize()
            .environment(\.locale, Locale(identifier: "ko_KR")).environment(\.timeZone, FTDate.seoul)
    }
}

/// 사진 칸 — 누르면 맨 앞(대표)으로, 꾹 눌러 끌면 순서가 바뀐다
struct CnPhotos: View {
    @Binding var items: [String]
    let max: Int
    let busy: Bool
    let add: () -> Void
    @State private var dragging: String?

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 92, maximum: 120), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(Array(items.enumerated()), id: \.element) { i, src in photo(i, src) }
            if items.count < max {
                Button { FTHaptic.tap(); add() } label: {
                    Color.ftFill.aspectRatio(1, contentMode: .fit)
                        .overlay {
                            VStack(spacing: 6) {
                                if busy { ProgressView() } else { Image(systemName: "plus").font(.system(size: 18, weight: .semibold)).foregroundStyle(Color.ftHint) }
                                Text(busy ? "올리는 중" : "\(items.count)/\(max)").ft(13, .semibold, .ftHint).monospacedDigit()
                            }
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(FTPress()).disabled(busy).accessibilityLabel("사진 올리기")
            }
        }
        .animation(.ftSpring, value: items)
    }
    private func photo(_ i: Int, _ src: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return Button { guard i > 0 else { return }; FTHaptic.select(); items.remove(at: i); items.insert(src, at: 0) } label: {
            Color.ftFill.aspectRatio(1, contentMode: .fit).overlay { FTImage(src, side: 120) }.clipShape(shape)
                .overlay { if i == 0 { shape.strokeBorder(Color.ftBlue, lineWidth: 2) } }
                .overlay(alignment: .bottomLeading) {
                    if i == 0 { Text("대표").ft(12, .semibold, .white).padding(.horizontal, 7).frame(height: 21).background(Color.ftBlue, in: Capsule()).padding(6) }
                }
        }
        .buttonStyle(FTPress(scale: 0.97))
        .accessibilityLabel("\(i + 1)번째 사진\(i == 0 ? " (대표)" : ", 눌러서 대표로")")
        .overlay(alignment: .topTrailing) {
            Button { FTHaptic.tap(); items.removeAll { $0 == src } } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white).frame(width: 24, height: 24).ftPhotoGlass(Color(ft: 0x191F28, 0.62), in: Circle()).padding(6).contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.88)).accessibilityLabel("\(i + 1)번째 사진 빼기")
        }
        .contentShape(shape)
        .onDrag { dragging = src; return NSItemProvider(object: src as NSString) }
        .onDrop(of: [.text], delegate: CnPhotoDrop(src: src, items: $items, dragging: $dragging))
    }
}
struct CnPhotoDrop: DropDelegate {
    let src: String
    @Binding var items: [String]
    @Binding var dragging: String?
    func dropEntered(info: DropInfo) {
        guard let dragging, dragging != src, let a = items.firstIndex(of: dragging), let b = items.firstIndex(of: src) else { return }
        items.insert(items.remove(at: a), at: b)
    }
    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }
    func performDrop(info: DropInfo) -> Bool { dragging = nil; return true }
}
