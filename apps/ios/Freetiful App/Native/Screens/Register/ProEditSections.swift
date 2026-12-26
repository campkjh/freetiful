import SwiftUI

/// 기본 정보 — 이름(잠김) · 전화번호 · 성별 · 사회자분류
struct ProEditBasics: View {
    @Bindable var model: ProEditModel
    @FocusState private var focus: Bool
    private static let categories = ["사회자", "쇼호스트", "축가/연주"]

    var body: some View {
        // 목록에 없는 옛 분류가 서버에 있으면 그것도 보여 준다
        let mine = model.form.category, all = mine.isEmpty || Self.categories.contains(mine) ? Self.categories : [mine] + Self.categories
        ProEditSection(.basic, "기본 정보", info: "이름은 가입할 때 쓴 이름이라 바꿀 수 없어요.") {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 20) {
                    ProEditField("이름") { Text(model.name.isEmpty ? "-" : model.name).ft(19, .semibold, .ftHint, ls: -0.38).lineLimit(1).minimumScaleFactor(0.8).proEditLine() }
                    ProEditField("전화번호") {
                        ProEditInput(placeholder: "010-0000-0000", text: $model.form.phone, focus: $focus, keyboard: .numberPad, content: .telephoneNumber)
                            .onChange(of: model.form.phone) { old, next in
                                guard focus else { return }   // 서버에서 온 번호는 손대기 전까지 그대로
                                let pretty = RegisterPhone.pretty(next)
                                if pretty != next { model.form.phone = pretty }
                                if pretty.count == 13, old.count < 13 { focus = false }
                            }
                    }
                }
                ProEditField("성별", gap: 10) {
                    HStack(spacing: 8) {
                        ForEach(["남성", "여성"], id: \.self) { one in
                            ProEditChip(one, on: model.form.gender == one) { model.form.gender = model.form.gender == one ? "" : one }
                        }
                    }
                    .ftGlassGroup(4)
                }
                ProEditField("사회자분류", gap: 10) {
                    FTFlow { ForEach(all, id: \.self) { one in ProEditChip(one, on: mine == one) { model.form.category = one } } }.ftGlassGroup(4)
                }
            }
        }
    }
}

/// 공개 설정 — 누르는 즉시 서버에 반영된다(저장하기와 상관없다)
struct ProEditVisibility: View {
    let model: ProEditModel
    @Environment(\.ftNav) private var nav
    var body: some View {
        ProEditSection(.visibility, "프로필 공개 설정", info: "켜 두면 홈, 리스트, 검색에서 내 프로필이 보이지 않아요. 저장하지 않아도 바로 바뀌어요.") {
            ProEditFlag("프로필 숨김", on: model.hidden, line: false, enabled: !model.hiding && model.ready) {
                Task { if let (text, failed) = await model.toggleHidden() { nav.toast(text, error: failed) } }
            }
        }
    }
}

struct ProEditIntro: View {
    @Bindable var model: ProEditModel
    @FocusState private var focus: Bool
    var body: some View {
        ProEditSection(.intro, "한줄 소개", aside: "\(model.form.intro.count) / \(ProEditModel.mostIntro)") {
            ProEditInput(placeholder: "한줄로 자신을 소개해주세요", text: $model.form.intro, focus: $focus, limit: ProEditModel.mostIntro)
        }
    }
}

/// 경력 — 칸을 누르면 1 ~ 30년 시트, 아래 칩은 바로 고르기
struct ProEditCareer: View {
    @Bindable var model: ProEditModel
    @State private var picking = false
    var body: some View {
        ProEditSection(.career, "경력") {
            VStack(alignment: .leading, spacing: 16) {
                Button { ftHideKeyboard(); FTHaptic.tap(); picking = true } label: {
                    HStack(spacing: 8) {
                        Text("\(model.form.career)년").ft(19, .semibold, .ftInk, ls: -0.38)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.ftMute).rotationEffect(.degrees(picking ? 180 : 0)).padding(.trailing, 4)
                    }
                    .proEditLine(picking)
                }
                .buttonStyle(.plain)
                .animation(.easeOut(duration: 0.2), value: picking)
                .accessibilityLabel("경력").accessibilityValue("\(model.form.career)년")
                FTFlow { ForEach([1, 3, 5, 7, 10, 15, 20, 25, 30], id: \.self) { year in ProEditChip("\(year)년", on: model.form.career == year) { model.form.career = year } } }.ftGlassGroup(4)
            }
        }
        .ftSheet(isPresented: $picking) { ProEditYears(career: $model.form.career) }
    }
}
/// 1 ~ 30년 — 제목은 두고 목록만 굴러간다(화면 높이의 60%)
private struct ProEditYears: View {
    @Binding var career: Int
    @State private var picked: Int?
    @Environment(\.ftDismissSheet) private var close
    var body: some View {
        FTSheet("경력을 선택해주세요", inset: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(1...30, id: \.self) { year in
                            let on = (picked ?? career) == year
                            Button {
                                FTHaptic.select()
                                picked = year
                                career = year
                                Task { try? await Task.sleep(for: .milliseconds(180)); close() }
                            } label: {
                                HStack {
                                    Text("\(year)년").ft(16, on ? .semibold : .medium, on ? .ftInk : .ftInk3, ls: -0.32)
                                    Spacer()
                                    Circle().strokeBorder(on ? Color.ftBlue : .ftLine, lineWidth: on ? 7 : 2).frame(width: 22, height: 22)
                                }
                                .frame(minHeight: 52)
                                .overlay(alignment: .bottom) { if year < 30 { Color.ftLine.frame(height: 1) } }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                            .id(year)
                        }
                    }
                    .padding(.horizontal, 24)
                    .animation(.easeOut(duration: 0.18), value: picked)
                }
                .onAppear { if career > 3 { proxy.scrollTo(career, anchor: .center) } }
            }
            .frame(height: max(220, (FTNav.shared.root?.view.bounds.height ?? 800) * 0.6 - 130))
        }
    }
}

struct ProEditRegions: View {
    @Bindable var model: ProEditModel
    let wide: Bool
    /// 서버에 '전국' 으로 쌓인 옛 이름도 '전국가능' 칸으로 본다
    private func matches(_ region: String, _ saved: String) -> Bool { saved == region || region == "전국가능" && saved.hasPrefix("전국") }
    var body: some View {
        let all = RegisterRegionScreen.regions, columns = wide ? 2 : 1, n = model.form.regions.count
        ProEditSection(.region, "행사 가능 지역", info: "여러 곳을 켤 수 있어요.", aside: n > 0 ? "\(n)곳" : nil) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 20), count: columns), spacing: 0) {
                ForEach(Array(all.enumerated()), id: \.element) { i, region in
                    let on = model.form.regions.contains { matches(region, $0) }
                    ProEditFlag(region, on: on, line: i / columns < (all.count - 1) / columns) {
                        if on { model.form.regions.removeAll { matches(region, $0) } } else { model.form.regions.append(region) }
                    }
                }
            }
        }
    }
}

/// 언어 — 목록에 없는 언어가 서버에 있으면 보이지 않을 뿐 그대로 지킨다
struct ProEditLanguages: View {
    @Bindable var model: ProEditModel
    private static let languages = ["영어", "일본어", "중국어", "스페인어", "프랑스어", "독일어", "러시아어", "아랍어", "베트남어", "태국어"]
    var body: some View {
        let n = model.form.languages.count
        ProEditSection(.lang, "언어", info: "여러 개를 고를 수 있어요.", aside: n > 0 ? "\(n)개" : nil) {
            FTFlow { ForEach(Self.languages, id: \.self) { one in ProEditChip(one, on: model.form.languages.contains(one)) { model.form.languages.toggle(one) } } }.ftGlassGroup(4)
        }
    }
}
