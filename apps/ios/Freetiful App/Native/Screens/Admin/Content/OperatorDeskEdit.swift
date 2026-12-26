import SwiftUI

/// 맥 — 운영 글 쓰기 · 고치기(웹 admin/operator/posts/[id]). 왼쪽 조절 칸 358(좁으면 330)에서 쓰는 대로 오른쪽 휴대폰이 바로 바뀐다
struct CnOpDeskEdit: View {
    @Bindable var edit: CnOpForm
    let save: () -> Void
    @State private var look = "feed"
    @State private var side = "edit"
    @State private var width: CGFloat = 0
    @Environment(\.ftNav) private var nav
    private var slim: Bool { width > 0 && width < 560 }

    var body: some View {
        VStack(spacing: 0) {
            if slim {
                DASeg(items: [(value: "edit", label: "고치기"), (value: "view", label: "미리보기")], value: $side).padding(.horizontal, 14).padding(.vertical, 10)
                    .overlay(alignment: .bottom) { Rectangle().fill(DA.line).frame(height: 1) }
            }
            HStack(spacing: 0) {
                if !slim || side == "edit" { controls.frame(width: slim ? width : width >= 999 ? 358 : 330) }
                if !slim || side == "view" { stage }
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(Color.white).clipped()
        .environment(\.daIn, true).environment(\.daWidth, 314)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background { if edit.dirty, !edit.uploading { Button(edit.button, action: save).keyboardShortcut("s", modifiers: .command).opacity(0).accessibilityHidden(true) } }
    }

    // MARK: 조절 칸

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                if edit.ready {
                    if let post = edit.post { state(post) }
                    who
                    words
                    DAGroup("사진", help: "끌어서 순서를 바꾸고, 누르면 맨 앞으로 와요. 파일을 여기에 끌어다 놓아도 올라가요.") {
                        CnDeskPhotos(items: $edit.form.images, max: CnOpForm.maxPhotos, busy: edit.uploading) { Task { await edit.addPhotos() } } drop: { list in Task { await edit.drop(list) } }
                    }
                    if edit.isNew { whenGroup }
                    DAGroup("메모", help: "변경 이력에만 남아요. 회원에게는 보이지 않아요.") { CnLine("예: 웨딩홀 투어 안내", $edit.reason, limit: 200) }
                    if let post = edit.post, post.shown { real(post) }
                } else if let error = edit.error {
                    VStack(alignment: .leading, spacing: 10) { Text(error).ft(14, .semibold, DA.ink); DAButton("다시 시도") { Task { await edit.loadPost() } } }
                } else { AdDetailSkeleton() }
            }
            .padding(.horizontal, 22).padding(.top, 24).padding(.bottom, 60)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.never)
        .overlay(alignment: .trailing) { Rectangle().fill(DA.line).frame(width: 1) }
    }

    private func state(_ post: CnOpPost) -> some View {
        let off = edit.busy || edit.uploading
        return DAGroup("지금 상태") {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    post.tag
                    Text(post.status == "scheduled" ? "\(CnText.stamp(post.publishAt))에 올라가요" : post.status == "draft" ? "앱에는 안 보여요" : "\(CnText.stamp(post.createdAt)) 게시").ft(13, .regular, DA.sub).monospacedDigit()
                }
                .padding(.bottom, 12)
                if post.waiting { CnWhenRow(date: $edit.when).padding(.bottom, 10) }
                HStack(spacing: 6) {
                    if post.waiting {
                        act("지금 게시하기", "publish", .blue, off)
                        act(post.status == "scheduled" ? "예약 시각 바꾸기" : "이 시각에 예약하기", "schedule", .gray, off || edit.past || edit.sameTime)
                    } else if post.live { act("비공개로 바꾸기", "private", .gray, off) } else { act(post.status == "private" ? "다시 공개하기" : "다시 보이게 하기", "publish", .blue, off) }
                }
            }
        }
    }
    private func act(_ title: String, _ action: String, _ kind: DAButton.Kind, _ off: Bool) -> some View {
        DAButton(title, kind) { Task { await edit.update(action) } }.disabled(off).opacity(off ? 0.45 : 1)
    }

    private var who: some View {
        let people = CnProfiles.shared, none = people.loaded && people.all.isEmpty
        let names = people.all.filter { $0.isActive || $0.id == edit.form.profileId }.map { ($0.id, $0.label) }
        let places = edit.groups.flatMap { g in g.children.map { ($0.id, "\(g.name) · \($0.name)") } }
        return DAGroup("누가 · 어디에", help: edit.locksProfile ? "이미 게시한 글은 쓴 프로필을 바꿀 수 없어요." : nil) {
            DABoxed {
                DAField("운영 프로필") {
                    DASelect("운영 프로필", [("", none ? "먼저 프로필을 만들어 주세요" : "프로필 고르기")] + names, edit.form.profileId) { edit.form.profileId = $0 }.tall()
                        .disabled(edit.locksProfile).opacity(edit.locksProfile ? 0.55 : 1)
                }
                DAField("카테고리") { DASelect("카테고리", [("", "카테고리 고르기")] + places, edit.form.groupId) { edit.form.groupId = $0 }.tall() }
            }
            if none { DAWide("운영 프로필 만들기") { nav.push("/admin/operator/profiles?open=new") } }
        }
    }
    private var words: some View {
        DAGroup("글") {
            VStack(alignment: .leading, spacing: 16) {
                DAField("제목", count: "\(edit.form.title.count)/120") { CnLine("제목", $edit.form.title, limit: 120) }
                DAField("본문", count: "\(edit.form.content.count.comma)/10,000") { CnArea("웨딩숲 회원에게 보일 글", $edit.form.content, lines: 9, limit: 10_000) }
            }
        }
    }
    private var whenGroup: some View {
        DAGroup("언제 올릴까요") {
            VStack(spacing: 6) {
                ForEach(CnOpForm.Mode.allCases, id: \.self) { m in DAPickRow(title: m.title, on: edit.mode == m) { FTHaptic.select(); withAnimation(DA.ease) { edit.mode = m } } }
                if edit.mode == .schedule { CnWhenRow(date: $edit.when).padding(.top, 2).transition(.opacity.combined(with: .move(edge: .top))) }
            }
        }
    }
    private func real(_ post: CnOpPost) -> some View {
        DAGroup("실제 반응") {
            AdInfo([.init("좋아요", post.stats.likeText), .init("댓글", post.stats.commentText), .init("조회", post.stats.views.comma), .init("테스트 수치", CnEnv.shared.test ? post.test?.text : nil)])
            DAWide("반응 수치에서 보기") { nav.push("/admin/operator/metrics?open=\(FTRoutes.escape(post.id))") }.padding(.top, 5)
        }
        .task { await CnEnv.shared.load() }
    }

    // MARK: 휴대폰 미리보기

    private var stage: some View {
        let feed = look == "feed"
        return CnPhone(topKey: look) {
            CnMiniSeg(items: [("feed", "피드"), ("post", "글 상세")], value: $look).frame(width: 164)
        } bar: {
            if feed { Text("웨딩숲").ft(21, .bold, .ftInk, ls: -0.3).padding(.leading, 18) } else {
                HStack(spacing: 6) { FTIcon("ic-ChevronLeft", 24); Text(edit.group?.name ?? "카테고리").ft(17, .bold, .ftInk, ls: -0.3).lineLimit(1) }.padding(.horizontal, 14)
            }
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                CnAppPost(edit.look, feed: feed, hint: true)
                if feed { CnGhost(); CnGhost() }
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 40).id(look).transition(.opacity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
