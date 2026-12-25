import SwiftUI

// 웨딩숲 프로필 — 닉네임을 정할 수 있는 계정(서버가 canSetNickname 으로 알려 준다)만 보인다

/// 글쓰기 칸의 이름. 정할 수 있는 계정이면 누르는 이름(올릴 이름 고르기 · 프로필 바꾸기), 아니면 글자만
struct CommunityPersona<Name: View>: View {
    @ViewBuilder let name: (String) -> Name
    private var me: CommunityMe { .shared }
    var body: some View {
        if me.canSet, me.profile?.editors.isEmpty == false {
            CommunityPersonaMenu {
                HStack(spacing: 4) {
                    name(me.name)
                    if me.editor != nil { Text("운영진").ft(13, .semibold, .ftBlue) }
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ftHint)
                }
                .contentShape(Rectangle())
            }
        } else if me.canSet {
            Button { FTHaptic.tap(); CommunityIdentitySheet.show() } label: {
                HStack(spacing: 4) { name(me.name); Text("✦ 바꾸기").ft(12, .semibold, .ftBlue) }
            }
            .buttonStyle(FTPress())
            .accessibilityLabel("웨딩숲 닉네임·사진 바꾸기")
        } else {
            name(me.name)
        }
    }
}

/// '올릴 이름' 메뉴 — 내 웨딩숲 프로필 / 운영진 에디터 이름 / 이름 · 사진 바꾸기
struct CommunityPersonaMenu<Label: View>: View {
    @ViewBuilder let label: () -> Label
    private var me: CommunityMe { .shared }
    var body: some View {
        Menu {
            Section("올릴 이름") {
                option(me.myName, "내 웨딩숲 프로필", nil)
                ForEach(me.profile?.editors ?? []) { option($0.name, "운영진 이름", $0) }
            }
            Section {
                Menu("운영진 이름 바꾸기") {
                    ForEach(me.profile?.editors ?? []) { e in Button(e.name) { FTDialog.present { _ in CommunityEditorSheet(editor: e) } } }
                }
                Button { CommunityIdentitySheet.show() } label: { SwiftUI.Label("내 닉네임·사진 바꾸기", systemImage: "sparkle") }
            }
        } label: { label() }
        .accessibilityLabel("올릴 이름 \(me.name)")
    }
    private func option(_ name: String, _ sub: String, _ editor: CommunityMe.Editor?) -> some View {
        Toggle(isOn: Binding(get: { me.editor?.id == editor?.id }, set: { _ in FTHaptic.select(); me.pick(editor) })) { Text(name); Text(sub) }
    }
}

/// 댓글 입력칸 위 한 줄 — '○○로 남겨요'
struct CommunityNicknameBar: View {
    private var me: CommunityMe { .shared }
    var body: some View {
        if me.canSet {
            HStack(spacing: 8) {
                CommunityMyFace(size: 24)
                HStack(spacing: 4) {
                    (Text(me.name).font(.ft(13.5, .bold)).foregroundStyle(Color.ftInk) + Text("\(CommunityText.ro(me.name)) 남겨요")).ft(13.5, .regular, .ftSub).lineLimit(1)
                    if me.editor != nil { Text("운영진").ft(12.5, .semibold, .ftBlue) }
                }
                Spacer(minLength: 0)
                if me.profile?.editors.isEmpty == false {
                    CommunityPersonaMenu {
                        HStack(spacing: 3) { Text("이름 고르기").ft(13, .semibold, .ftBlue); Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold)).foregroundStyle(Color.ftBlue) }
                            .frame(height: 30).contentShape(Rectangle())
                    }
                } else {
                    Button { FTHaptic.tap(); CommunityIdentitySheet.show() } label: { Text("✦ 바꾸기").ft(13, .semibold, .ftBlue).frame(height: 30).contentShape(Rectangle()) }.buttonStyle(FTPress())
                }
            }
        }
    }
}

// MARK: - 웨딩숲 프로필 시트

struct CommunityIdentitySheet: View {
    @Environment(\.ftDismissSheet) private var dismiss
    @State private var name: String
    @State private var photo: String?
    @State private var suggestions: [CommunityMe.Suggestion] = []
    @State private var suggesting = false
    @State private var saving = false
    @State private var error: String?
    private var me: CommunityMe { .shared }

    static func show() { FTDialog.present(large: true) { _ in CommunityIdentitySheet() } }
    init() {
        _name = State(initialValue: CommunityMe.shared.profile?.nickname ?? "")
        _photo = State(initialValue: CommunityMe.shared.profile?.customAvatar)
    }

    var body: some View {
        FTSheet("웨딩숲 프로필", desc: "계정당 하나로 적용돼요. 바꾸면 내가 쓴 글과 댓글이 모두 새 모습으로 보여요.") {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    CommunityAvatar(src: photo ?? FTSession.shared.user?.image, name: name.isEmpty ? "나" : name, size: 56)
                    CommunityNameField(text: $name, placeholder: "2~12자 (한글·영문·숫자)", limit: 12, failed: error != nil)
                }
                VStack(alignment: .leading, spacing: 10) {
                    Button { suggest() } label: {
                        HStack(spacing: 6) {
                            FTAiIcon(size: 20, spin: suggesting).id(suggesting)
                            Text(suggestions.isEmpty ? "AI 추천" : "다시 추천").ft(14.5, .semibold, .ftBlueDeep)
                        }
                        .padding(.horizontal, 12).frame(height: 38).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(FTPress(scale: 0.96))
                    .disabled(suggesting)
                    if suggesting || !suggestions.isEmpty {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                            if suggesting, suggestions.isEmpty { ForEach(0..<6, id: \.self) { _ in FTSkeleton(nil, 52, radius: 14) } }
                            ForEach(suggestions) { item in
                                let on = item.id == name && item.avatar == photo
                                Button { FTHaptic.select(); withAnimation(.ftSnappy) { name = item.id; photo = item.avatar; error = nil } } label: {
                                    HStack(spacing: 8) {
                                        CommunityAvatar(src: item.avatar, name: item.id, size: 34)
                                        Text(item.id).ft(14, .semibold, .ftInk2).lineLimit(1).minimumScaleFactor(0.85)
                                        Spacer(minLength: 0)
                                    }
                                    .padding(.horizontal, 10).frame(height: 52)
                                    .background(on ? Color(ft: 0xEDF4FF) : .white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: on ? 1.5 : 1) }
                                }
                                .buttonStyle(FTPress())
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .opacity(suggesting && !suggestions.isEmpty ? 0.45 : 1)
                    }
                }
                CommunityAnimalPicker(photo: $photo, original: FTSession.shared.user?.image, allowsOriginal: true)
                Text(error ?? "운영진이나 사회자로 보일 수 있는 이름은 쓸 수 없어요").ft(13, .medium, error == nil ? .ftHint : .ftRed, lh: 1.5)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { dismiss() }
                FTButton(saving ? "저장 중" : "저장", loading: saving, enabled: CommunityText.trim(name).count >= 2) { save() }
            }
        }
        .onChange(of: name) { error = nil }
    }

    private func suggest() {
        FTHaptic.tap()
        withAnimation(.ftSnappy) { suggesting = true; error = nil }
        Task {
            let next = try? await me.suggest()
            withAnimation(.ftSnappy) {
                suggesting = false
                if let next, !next.isEmpty { suggestions = next } else { error = "추천을 불러오지 못했어요. 다시 눌러 주세요." }
            }
        }
    }
    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                try await me.save(nickname: CommunityText.trim(name), photo: photo)
                FTHaptic.success()
                dismiss()
                FTToast.show("웨딩숲 프로필을 바꿨어요")
                await CommunityFeed.shared.load()
            } catch { if let text = error.ftMessage { FTHaptic.error(); withAnimation(.ftSnappy) { self.error = text } } }
        }
    }
}

/// 운영진 에디터 이름 바꾸기
struct CommunityEditorSheet: View {
    let editor: CommunityMe.Editor
    @Environment(\.ftDismissSheet) private var dismiss
    @State private var name = ""
    @State private var photo: String?
    @State private var saving = false
    @State private var error: String?

    var body: some View {
        FTSheet("에디터 이름 바꾸기", desc: "이름 옆에 ‘운영진’ 표시가 붙어 운영진 글로 보여요. 바꿔도 예전 글과 댓글은 그때 이름 그대로예요.") {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    CommunityAvatar(src: photo ?? editor.avatar, name: name, size: 56)
                    CommunityNameField(text: $name, placeholder: "에디터 이름 (2~16자)", limit: 16, failed: error != nil)
                    Text("운영진").ft(14, .semibold, .ftBlue)
                }
                CommunityAnimalPicker(photo: $photo, original: editor.avatar, allowsOriginal: true)
                Text(error ?? "회원·예비부부·사회자로 보이는 말, 회원 닉네임 같은 '꾸밈말 + 동물' 이름은 쓸 수 없어요").ft(13, .medium, error == nil ? .ftHint : .ftRed, lh: 1.5)
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("취소", .secondary) { dismiss() }
                FTButton(saving ? "저장 중" : "저장", loading: saving, enabled: CommunityText.trim(name).count >= 2) { save() }
            }
        }
        .onAppear { name = editor.name }
        .onChange(of: name) { error = nil }
    }
    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                try await CommunityMe.shared.rename(editor, name: CommunityText.trim(name), photo: photo)
                FTHaptic.success()
                dismiss()
                FTToast.show("에디터 이름을 바꿨어요")
            } catch { if let text = error.ftMessage { FTHaptic.error(); withAnimation(.ftSnappy) { self.error = text } } }
        }
    }
}

private struct CommunityNameField: View {
    @Binding var text: String
    let placeholder: String
    let limit: Int
    let failed: Bool
    @FocusState private var on: Bool
    var body: some View {
        TextField("", text: $text, prompt: Text(placeholder).font(.ft(16)).foregroundStyle(Color.ftMute))
            .font(.ft(17, .semibold)).foregroundStyle(Color.ftInk)
            .focused($on).submitLabel(.done).autocorrectionDisabled()
            .padding(.horizontal, 14).frame(height: 50)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(failed ? Color.ftRed : on ? .ftBlue : .ftLine, lineWidth: 1.5) }
            .onChange(of: text) { _, next in if next.count > limit { text = String(next.prefix(limit)) } }
    }
}

/// 사진 고르기 — 원래 사진 + 동물 친구 20
private struct CommunityAnimalPicker: View {
    @Binding var photo: String?
    let original: String?
    let allowsOriginal: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("사진").ft(15, .semibold, .ftInk2)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 46), spacing: 8)], spacing: 8) {
                if allowsOriginal {
                    cell(on: photo == nil, label: "원래 사진") {
                        if let original { CommunityAvatar(src: original, name: "원래", size: 44) } else { Circle().fill(Color.ftFill).overlay { Text("원래").ft(12, .semibold, .ftSub) } }
                    } _: { photo = nil }
                }
                ForEach(CommunityNickname.animals.indices, id: \.self) { i in
                    let src = CommunityNickname.animalSrc(i)
                    cell(on: photo == src, label: CommunityNickname.animals[i]) { CommunityAvatar(src: src, name: "", size: 44) } _: { photo = src }
                }
            }
        }
    }
    private func cell(on: Bool, label: String, @ViewBuilder _ face: () -> some View, _ pick: @escaping () -> Void) -> some View {
        Button { FTHaptic.select(); withAnimation(.ftSnappy) { pick() } } label: {
            face().frame(width: 44, height: 44).padding(1).overlay { Circle().strokeBorder(on ? Color.ftBlue : .clear, lineWidth: 2) }
        }
        .buttonStyle(FTPress(scale: 0.92))
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
