import SwiftUI

/// 묶음 하나 — 제목 18 · 회색 설명 14 · 오른쪽 'N / 최대'
struct ProEditSection<Content: View>: View {
    let title: String
    var desc: String?
    var count: (now: Int, most: Int)?
    @ViewBuilder var content: () -> Content
    init(_ title: String, _ desc: String? = nil, count: (now: Int, most: Int)? = nil, @ViewBuilder content: @escaping () -> Content) {
        self.title = title; self.desc = desc; self.count = count; self.content = content
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).ft(18, .semibold, .ftInk, lh: 1.4, ls: -0.3).accessibilityAddTraits(.isHeader)
                    if let desc { Text(desc).ft(14, .regular, .ftHint, lh: 1.5) }
                }
                Spacer(minLength: 0)
                if let count {
                    (Text("\(count.now)").font(.ft(14, .semibold)).foregroundStyle(count.now > 0 ? Color.ftBlue : .ftHint) + Text(" / \(count.most)").font(.ft(14, .medium)).foregroundStyle(Color.ftHint))
                        .monospacedDigit().contentTransition(.numericText()).animation(.easeOut(duration: 0.2), value: count.now)
                        .accessibilityLabel("\(count.most) 중 \(count.now)")
                }
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 기본 정보 — 이름(잠김) · 전화번호 · 성별 · 사회자분류
struct ProEditBasics: View {
    @Bindable var model: ProEditModel
    @State private var picking = false
    @FocusState private var focus: Bool?

    var body: some View {
        ProEditSection("기본 정보") {
            VStack(alignment: .leading, spacing: 28) {
                RegisterField("이름") {
                    Text(model.name.isEmpty ? "-" : model.name).ft(17, .regular, .ftHint).lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 16).frame(height: 52)
                        .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftLine, lineWidth: 1.5))
                    HStack(spacing: 4) {
                        FTIcon("ic-Lock", 12, .ftHint)
                        Text("이름은 바꿀 수 없어요").ft(13, .regular, .ftHint, lh: 1.5)
                    }
                    .padding(.top, -1)
                }
                RegisterField("전화번호") { RegisterInput.phone($model.form.phone, key: true, focus: $focus) }
                RegisterField("성별") {
                    HStack(spacing: 10) {
                        ForEach(["남성", "여성"], id: \.self) { one in
                            RegisterOption(one, on: model.form.gender == one) { model.form.gender = model.form.gender == one ? "" : one }
                        }
                    }
                }
                RegisterField("사회자분류") { RegisterPick(placeholder: "선택해주세요", value: model.form.category, open: picking) { picking = true } }
            }
        }
        .ftSheet(isPresented: $picking) {
            RegisterChoice(title: "사회자분류를 선택해주세요", desc: "선택한 사회자분류로 활동이 가능합니다", items: ["사회자", "쇼호스트", "축가/연주"], selected: model.form.category) { model.form.category = $0 }
        }
    }
}

/// 공개 설정 — 누르는 즉시 서버에 반영된다(저장하기와 상관없다)
struct ProEditVisibility: View {
    let model: ProEditModel
    @Environment(\.ftNav) private var nav
    var body: some View {
        ProEditSection("프로필 공개 설정") {
            Button(action: toggle) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("프로필 숨김").ft(16, .semibold, .ftInk, ls: -0.3)
                        Text("켜 두면 홈, 리스트, 검색에서 내 프로필이 보이지 않아요").ft(13, .regular, .ftHint, lh: 1.45).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    FTToggle(isOn: Binding { model.hidden } set: { _ in toggle() }).allowsHitTesting(false)
                }
                .padding(.horizontal, 18).padding(.vertical, 18)
                .myCard()
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress(scale: 0.99))
            .disabled(model.hiding || !model.ready)
            .opacity(model.hiding ? 0.5 : 1)
            .animation(.easeOut(duration: 0.15), value: model.hiding)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("프로필 숨김")
            .accessibilityValue(model.hidden ? "켜짐" : "꺼짐")
            .accessibilityAddTraits(.isToggle)
        }
    }
    private func toggle() {
        FTHaptic.select()
        Task { if let (text, failed) = await model.toggleHidden() { nav.toast(text, error: failed) } }
    }
}

struct ProEditIntro: View {
    @Bindable var model: ProEditModel
    @FocusState private var focus: Bool?
    var body: some View {
        ProEditSection("한줄 소개", count: (model.form.intro.count, ProEditModel.mostIntro)) {
            RegisterInput(placeholder: "한줄로 자신을 소개해주세요", text: $model.form.intro, key: true, focus: $focus, limit: ProEditModel.mostIntro)
        }
    }
}

/// 경력 — 칸을 누르면 1 ~ 30년 시트, 아래 칩은 바로 고르기
struct ProEditCareer: View {
    @Bindable var model: ProEditModel
    @State private var picking = false
    var body: some View {
        ProEditSection("경력") {
            VStack(alignment: .leading, spacing: 12) {
                RegisterPick(placeholder: "경력", value: "\(model.form.career)년", open: picking) { picking = true }
                FTFlow { ForEach([1, 3, 5, 7, 10, 15, 20, 25, 30], id: \.self) { year in FTChip(title: "\(year)년", on: model.form.career == year) { model.form.career = year } } }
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
                    LazyVStack(spacing: 10) {
                        ForEach(1...30, id: \.self) { year in
                            RegisterOption("\(year)년", on: (picked ?? career) == year) {
                                picked = year
                                career = year
                                Task { try? await Task.sleep(for: .milliseconds(180)); close() }
                            }
                            .id(year)
                        }
                    }
                    .padding(.horizontal, 24).padding(.vertical, 2)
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
        ProEditSection("행사 가능 지역", "여러 곳을 고를 수 있어요") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: wide ? 2 : 1), spacing: 10) {
                ForEach(RegisterRegionScreen.regions, id: \.self) { region in
                    let on = model.form.regions.contains { matches(region, $0) }
                    RegisterOption(region, on: on) {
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
        ProEditSection("언어", "여러 개 고를 수 있어요") {
            FTFlow { ForEach(Self.languages, id: \.self) { one in FTChip(title: one, on: model.form.languages.contains(one)) { model.form.languages.toggle(one) } } }
        }
    }
}
