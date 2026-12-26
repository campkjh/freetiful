import SwiftUI

/// 사회자 편집의 고치는 칸들 — 보이기 · 기본 · 소개 · 사진 · 영상 · 전문 영역 · 지역 · 외국어 · 플랜
struct MbProFormView: View {
    let edit: MbProEdit
    @Binding var form: MbProForm
    let wide: Bool
    let look: (MbPane, String) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: wide ? 12 : 36) {
                block { shows }
                block { basics }
                block { intro }
                block { MbPhotoGrid(edit: edit, form: $form) { look(.app, "photos") } }
                block { MbVideoList(edit: edit, form: $form) { look(.app, "videos") } }
                block { fields }
                block { AdSec("갈 수 있는 지역") { MbChecks(all: MbProForm.areas, values: $form.regions) { look(.list, "") } } }
                block { AdSec("외국어") { MbChecks(all: MbProForm.tongues, values: $form.languages) { look(.list, "") } } }
                block { MbPlans(plans: $form.plans) }
            }
            .padding(.horizontal, wide ? FT.gutter : 22).padding(.top, 10).padding(.bottom, 28)
            .frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
    }
    /// 펼친 화면은 회색 바탕 위의 흰 판, 접은 화면은 흰 바탕 그대로
    @ViewBuilder private func block<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if wide { content().padding(18).background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous)) } else { content() }
    }

    private var shows: some View {
        AdSec("앱에 보이기", help: "여기서 상태를 바꾸면 사회자에게 알림이 가지 않아요. 알림과 함께 승인 · 반려하려면 사회자 목록에서 해 주세요.") {
            VStack(spacing: 2) {
                Picker("상태", selection: $form.status) { ForEach(states, id: \.0) { Text($0.1).tag($0.0) } }.pickerStyle(.segmented).padding(.bottom, 8)
                MbSwitch(title: "추천 노출", on: form.featured) { form.featured = $0; look(.app, "name") }
                MbSwitch(title: "파트너 로고", on: form.logo) { form.logo = $0; look(.app, "name") }
                MbSwitch(title: "프로필 숨기기", help: "켜면 홈, 베스트 사회자, 사회자 목록과 검색에서 바로 빠져요.", on: form.hidden) { form.hidden = $0 }
            }
        }
    }
    private var states: [(String, String)] { MbProForm.states.contains { $0.0 == form.status } ? MbProForm.states : MbProForm.states + [(form.status, form.status)] }

    private var basics: some View {
        AdSec("기본 정보") {
            VStack(alignment: .leading, spacing: 18) {
                FTField("이름", "이름", text: $form.name, required: true, error: form.name.mbTrim.isEmpty ? "이름을 써 주세요" : nil, limit: 40)
                    .onChange(of: form.name) { _, _ in look(.app, "name") }
                FTField("전화번호", "010-0000-0000", text: Binding(get: { form.phone }, set: { form.phone = MbText.phone($0) }), keyboard: .phonePad)
                VStack(spacing: 4) {
                    MbPick(title: "분류", value: form.category, options: MbProForm.kinds.map { ($0, $0) }) { form.category = $0; look(.app, "name") }
                    MbPick(title: "경력", value: "\(form.years)", options: Set(1...30).union([form.years]).sorted().map { ("\($0)", "\($0)년") }) { form.years = Int($0) ?? form.years; look(.list, "") }
                    HStack {
                        Text("성별").ft(16, .medium, .ftInk2)
                        Spacer(minLength: 12)
                        Picker("성별", selection: $form.gender) { Text("남성").tag("male"); Text("여성").tag("female") }.pickerStyle(.segmented).frame(width: 150)
                    }
                    .frame(minHeight: 46)
                }
            }
        }
    }

    private var intro: some View {
        AdSec("소개", help: "한 줄 소개는 사회자 목록 카드에, 주요 경력은 상세 화면에 보여요. 경력은 줄마다 하나씩, 여섯 줄까지 보여요.") {
            VStack(alignment: .leading, spacing: 18) {
                FTField("한 줄 소개", "예) 하객까지 편안한 예식을 만들어요", text: $form.intro, helper: "\(form.intro.count)/50", limit: 50)
                    .onChange(of: form.intro) { _, _ in look(.list, "") }
                FTTextArea("주요 경력", "예) 지역 방송 아나운서 5년\n결혼식 사회 300회", text: $form.career, minLines: 3)
                    .onChange(of: form.career) { _, _ in look(.app, "career") }
                FTButton("상세 본문 고치기", .secondary) { look(.body, "") }
            }
        }
    }

    private var fields: some View {
        AdSec("전문 영역", help: "상세 화면에는 앞의 다섯 개가 보여요.") {
            VStack(alignment: .leading, spacing: 18) {
                group("웨딩 · 가족 행사", MbProForm.wedding)
                group("기업 · 공식 행사", MbProForm.event)
                group("그 밖에", MbProForm.etc)
                if !own.isEmpty { group("사회자가 적은 태그", own) }
            }
        }
    }
    /// 목록에 없는 태그 — 빼도 다시 넣을 수 있게 저장된 것까지 함께 보인다
    private var own: [String] {
        let known = Set(MbProForm.wedding + MbProForm.event + MbProForm.etc)
        var seen = Set<String>()
        return ((edit.saved?.tags ?? []) + form.tags).filter { !known.contains($0) && seen.insert($0).inserted }
    }
    private func group(_ title: String, _ all: [String]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).ft(14, .semibold, .ftSub)
            MbChecks(all: all, values: $form.tags, extra: false) { look(.app, "tags") }
        }
    }
}

/// 여럿 고르는 칩 — 목록에 없는 옛 값도 뒤에 붙여 뺄 수 있게
struct MbChecks: View {
    let all: [String]
    @Binding var values: [String]
    var extra = true
    let changed: () -> Void
    var body: some View {
        FTFlow(gap: 8, lineGap: 8) {
            ForEach(all + (extra ? values.filter { !all.contains($0) } : []), id: \.self) { v in
                FTChip(title: v.replacingOccurrences(of: "(서울/인천/경기)", with: ""), on: values.contains(v)) {
                    if let i = values.firstIndex(of: v) { values.remove(at: i) } else { values.append(v) }
                    changed()
                }
            }
        }
        .ftGlassGroup(4)
    }
}

/// 서비스 · 가격
private struct MbPlans: View {
    @Binding var plans: [MbProForm.Plan]
    var body: some View {
        AdSec("서비스 · 가격", help: "맨 위 플랜의 가격이 이 사회자의 기본 가격이에요.") {
            VStack(spacing: 12) {
                ForEach($plans) { $plan in
                    let i = plans.firstIndex { $0.id == plan.id } ?? 0
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text(i == 0 ? "플랜 1 · 기본 가격" : "플랜 \(i + 1)").ft(15, .bold, .ftInk2)
                            Spacer()
                            Button { FTHaptic.tap(); withAnimation(.ftSpring) { plans.removeAll { $0.id == plan.id } } } label: {
                                Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ftSub).frame(width: 32, height: 32).contentShape(Rectangle())
                            }
                            .buttonStyle(FTPress()).accessibilityLabel("플랜 \(i + 1) 빼기")
                        }
                        FTField(nil, "예) 1부 예식", text: $plan.title, limit: 40)
                        HStack(spacing: 10) {
                            FTField(nil, "0", text: Binding(get: { Int(plan.price)?.comma ?? "" }, set: { plan.price = String($0.filter { $0.isASCII && $0.isNumber }.prefix(9)) }), keyboard: .numberPad)
                            Text("원").ft(17, .medium, .ftInk3)
                        }
                        FTTextArea(nil, "무엇을 해 주는지", text: $plan.text, minLines: 2)
                    }
                    .padding(16)
                    .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .transition(.scale(scale: 0.96).combined(with: .opacity))
                }
                FTButton("플랜 더하기", .secondary) { withAnimation(.ftSpring) { plans.append(.init(title: plans.isEmpty ? "기본 플랜" : "")) } }
            }
        }
    }
}
