import SwiftUI

// 파트너스 신청 1 ~ 3단계 — 약관 · 개인정보 · 행사 가능 지역

/// 1단계 — 필수 약관에 모두 동의해야 다음으로
struct RegisterTermsScreen: View {
    private static let terms = ["개인정보처리방침", "개인정보수집 및 이용 동의", "개인정보 제 3자 제공 동의", "마케팅 정보 수신 및 동의", "프리티풀 전속 파트너스 계약 동의"]
    @State private var draft = RegisterDraft.current
    @Environment(\.ftNav) private var nav
    private var all: Bool { draft.r.terms.allSatisfy { $0 } }

    var body: some View {
        RegisterStep(step: 1, eyebrow: "프리티풀", title: "파트너스 시작하기", onKeep: {}) {
            Text("프리티풀 파트너스를 시작하시려면\n아래의 약관 동의가 필요합니다").ft(15, .regular, .ftHint, lh: 1.5)
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                RegisterOption("프리티풀의 필수약관을 모두 동의합니다", on: all) { draft.r.terms = Array(repeating: !all, count: Self.terms.count) }.mySlide(0)
                RegisterLabel("필수 약관").padding(.top, 28).padding(.bottom, 8).mySlide(1)
                ForEach(Array(Self.terms.enumerated()), id: \.offset) { i, term in
                    let on = draft.r.terms[i]
                    Button { FTHaptic.select(); draft.r.terms[i].toggle() } label: {
                        HStack(spacing: 12) {
                            RegisterCheck(on: on, size: 22)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text("필수").ft(15, .semibold, .ftBlue, lh: 1.45)
                                Text(term).ft(15, .regular, .ftInk3, lh: 1.45).multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.leading, 21).padding(.trailing, 12)
                        .frame(minHeight: 48)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(FTRowPress())
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .animation(.easeOut(duration: 0.15), value: on)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .mySlide(i + 2)
                }
            }
        } bar: {
            FTButton("다음", enabled: all) { nav.push("/pro-register/personal-info") }
        }
    }
}

/// 2단계 — 이름 · 전화번호 · 성별 · 사회자분류 · 전문영역. 다섯 칸이 다 차야 다음으로
struct RegisterInfoScreen: View {
    private enum Key { case name, phone }
    private enum Sheet: String, Identifiable { case gender, category; var id: String { rawValue } }
    private static let tags: [(label: String, items: [String])] = [
        ("웨딩 · 가족행사", ["결혼식", "돌잔치", "회갑/칠순", "상견례"]),
        ("기업 · 공식행사", ["기업행사", "컨퍼런스/세미나", "체육대회", "송년회/시무식", "레크리에이션", "팀빌딩", "라이브커머스", "기업PT", "축제/페스티벌", "공식행사"]),
        ("기타", ["레슨/클래스", "쇼호스트", "축가/연주"]),
    ]
    @State private var draft = RegisterDraft.current
    @State private var sheet: Sheet?
    @FocusState private var focus: Key?
    @Environment(\.ftNav) private var nav
    private var ready: Bool { let r = draft.r; return !r.name.isEmpty && !r.phone.isEmpty && !r.gender.isEmpty && !r.category.isEmpty && !r.tags.isEmpty }

    var body: some View {
        RegisterStep(step: 2, title: "개인정보") {} content: {
            VStack(alignment: .leading, spacing: 28) {
                RegisterField("이름") {
                    RegisterInput(placeholder: "이름 (최대 4자)", text: $draft.r.name, key: Key.name, focus: $focus, content: .name, limit: 4, submit: .next) { focus = .phone }
                }
                .mySlide(0)
                RegisterField("전화번호") { RegisterInput.phone($draft.r.phone, key: Key.phone, focus: $focus) }.mySlide(1)
                RegisterField("성별") { RegisterPick(placeholder: "성별을 선택해주세요", value: draft.r.gender, open: sheet == .gender) { sheet = .gender } }.mySlide(2)
                RegisterField("사회자분류") { RegisterPick(placeholder: "사회자분류를 선택해주세요", value: draft.r.category, open: sheet == .category) { sheet = .category } }.mySlide(3)
                RegisterField("전문영역", .must) {
                    VStack(alignment: .leading, spacing: 20) {
                        Text("가능한 분야를 모두 선택해주세요").ft(13, .regular, .ftHint, lh: 1.5).padding(.bottom, -4)
                        ForEach(Self.tags, id: \.label) { group in
                            VStack(alignment: .leading, spacing: 10) {
                                Text(group.label).ft(13, .medium, .ftHint)
                                FTFlow { ForEach(group.items, id: \.self) { tag in FTChip(title: tag, on: draft.r.tags.contains(tag)) { draft.r.tags.toggle(tag) } } }
                            }
                        }
                    }
                }
                .mySlide(4)
            }
        } bar: {
            FTButton("다음", enabled: ready) {
                guard RegisterPhone.isValid(draft.r.phone) else { nav.toast("올바른 휴대폰 양식이 아닙니다.", error: true); return }
                focus = nil
                nav.push("/pro-register/regions")
            }
        }
        .ftSheet(item: $sheet) { which in
            switch which {
            case .gender: RegisterChoice(title: "성별을 선택해주세요.", items: ["남성", "여성"], selected: draft.r.gender) { draft.r.gender = $0 }
            case .category: RegisterChoice(title: "사회자분류를 선택해주세요.", desc: "선택한 사회자분류로 활동이 가능합니다.", items: ["사회자", "쇼호스트", "축가/연주"], selected: draft.r.category) { draft.r.category = $0 }
            }
        }
    }
}

/// 3단계 — 행사 가능 지역(하나 이상)
struct RegisterRegionScreen: View {
    static let regions = ["전국가능", "수도권(서울/인천/경기)", "강원도", "충청권", "전라권", "경상권", "제주"]
    @State private var draft = RegisterDraft.current
    @Environment(\.ftNav) private var nav

    var body: some View {
        RegisterStep(step: 3, title: "행사 가능 지역 선택") {
            Text("다중선택 가능합니다").ft(15, .regular, .ftHint, lh: 1.5)
        } content: {
            VStack(spacing: 10) {
                ForEach(Array(Self.regions.enumerated()), id: \.element) { i, region in
                    RegisterOption(region, on: draft.r.regions.contains(region)) { draft.r.regions.toggle(region) }.mySlide(i)
                }
            }
        } bar: {
            FTButton("다음", enabled: !draft.r.regions.isEmpty) { nav.push("/pro-register/photos") }
        }
    }
}

extension [String] {
    /// 있으면 빼고 없으면 끝에 — 여러 개 고르는 칸들
    mutating func toggle(_ item: String) { if let at = firstIndex(of: item) { remove(at: at) } else { append(item) } }
}
