import SwiftUI

/// 고른 직무 — 언어를 바꿔도 따라 바뀌게 자리만 기억한다
@MainActor
struct CareersRole: Equatable {
    let team: Int
    let role: Int
    private var info: (title: BizText, desc: BizText, type: String, place: String) { CareersCopy.teams[team].roles[role] }
    var title: String { info.title.now }
    var desc: String { info.desc.now }
    var category: String { CareersCopy.teams[team].name.now }
    var type: String { (info.type == "intern" ? CareersCopy.intern : CareersCopy.full).now }
    var place: String { (info.place == "remote" ? CareersCopy.remote : CareersCopy.seoul).now }
    var label: String { "[\(category)] \(title)" }
    /// 접수 글은 언제나 한국어로
    var korean: String { "[\(CareersCopy.teams[team].name.ko)] \(info.title.ko)" }

    static let all: [CareersRole] = CareersCopy.teams.indices.flatMap { t in CareersCopy.teams[t].roles.indices.map { CareersRole(team: t, role: $0) } }
}

/// 보라 작은 라벨 → 큰 제목
struct CareersHead: View {
    let eyebrow: String
    let title: String
    var body: some View {
        let size: CGFloat = BizWidth.roomy ? 42 : 34
        VStack(alignment: .leading, spacing: 12) {
            Text(eyebrow).ft(11, .medium, Color(ft: 0x8B5CF6)).bizSubRise(40)
            Text(title).ft(size, .bold, .ftInk, lh: 1.4, ls: -0.025 * size).bizSubRise(40, 0.1).accessibilityAddTraits(.isHeader)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct CareersIcon: View {
    let name: String
    let color: [Int]
    let size: CGFloat
    var body: some View {
        FTIcon(name, 20, Color(ft: UInt32(color[1]))).frame(width: size, height: size)
            .background(Color(ft: UInt32(color[0])), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

private extension View {
    func careersCard() -> some View {
        background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1) }
    }
}

/// 문화 — 일하는 방식 네 장
struct CareersValues: View {
    var body: some View {
        VStack(spacing: 0) {
            CareersHead(eyebrow: "OUR VALUES", title: CareersCopy.valuesTitle.now)
            VStack(spacing: 16) {
                ForEach(CareersCopy.values.indices, id: \.self) { i in
                    let v = CareersCopy.values[i]
                    HStack(alignment: .top, spacing: BizWidth.roomy ? 32 : 20) {
                        Text(String(format: "%02d", i + 1)).ft(40, .bold, Color(ft: 0xEDE9FE), lh: 1.2).frame(width: BizWidth.roomy ? 60 : 54, alignment: .leading).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 8) {
                            Text(v.title.now).ft(20, .bold, .ftInk, lh: 1.4)
                            Text(v.desc.now).ft(14, .regular, .ftHint, lh: 1.5)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 8)
                    }
                    .padding(BizWidth.roomy ? 32 : 24)
                    .careersCard()
                    .bizSubRise(40, Double(i) * 0.1)
                }
            }
            .padding(.top, 56)
        }
    }
}

/// 채용공고 — 분야 넷, 직무 여덟
struct CareersPositions: View {
    let pick: (CareersRole) -> Void
    var body: some View {
        VStack(spacing: 0) {
            CareersHead(eyebrow: "OPEN POSITIONS", title: CareersCopy.positionsTitle.now)
            VStack(spacing: 32) {
                ForEach(CareersCopy.teams.indices, id: \.self) { t in
                    let team = CareersCopy.teams[t]
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            CareersIcon(name: team.icon, color: team.color, size: 40)
                            Text(team.name.now).ft(18, .bold, .ftInk)
                        }
                        VStack(spacing: 8) { ForEach(team.roles.indices, id: \.self) { row(CareersRole(team: t, role: $0)) } }
                    }
                    .bizSubRise(40, Double(t) * 0.1)
                }
            }
            .padding(.top, 48)
        }
    }

    private func row(_ r: CareersRole) -> some View {
        // 영어 · 일본어는 고용형태 글이 길다 — 폰에서는 칩을 설명 아래로 내려 제목이 찌그러지지 않게
        let below = !BizWidth.roomy && [.en, .ja].contains(BizLanguage.shared.now)
        let chips = HStack(spacing: 8) {
            ForEach([r.type, r.place], id: \.self) { Text($0).ft(11, .medium, .ftSub).padding(.horizontal, 10).frame(height: 24).background(Color.ftFill, in: Capsule()) }
        }
        .fixedSize()
        return Button { pick(r) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(r.title).ft(16, .bold, .ftInk, lh: 1.4)
                    Text(r.desc).ft(13, .regular, .ftHint, lh: 1.5)
                    if below { chips.padding(.top, 6) }
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                if !below { chips }
                Image(systemName: "arrow.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Color.ftMute)
            }
            .padding(20)
            .careersCard()
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress())
    }
}

/// 복지 여섯 장
struct CareersBenefits: View {
    var body: some View {
        let columns = BizWidth.wide ? 3 : BizWidth.roomy ? 2 : 1
        VStack(spacing: 0) {
            CareersHead(eyebrow: "BENEFITS", title: CareersCopy.benefitsTitle.now)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 16), count: columns), spacing: 16) {
                ForEach(CareersCopy.benefits.indices, id: \.self) { i in
                    let b = CareersCopy.benefits[i]
                    VStack(alignment: .leading, spacing: 0) {
                        CareersIcon(name: b.icon, color: b.color, size: 48)
                        Text(b.title.now).ft(17, .bold, .ftInk, lh: 1.4).padding(.top, 16)
                        Text(b.desc.now).ft(13, .regular, .ftHint, lh: 1.5).padding(.top, 8)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .careersCard()
                    .bizSubRise(40, Double(i) * 0.08)
                }
            }
            .padding(.top, 48)
        }
    }
}
