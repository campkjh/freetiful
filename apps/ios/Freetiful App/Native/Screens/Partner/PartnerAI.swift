import SwiftUI

/// ④ AI 분석 — 소개 카드 · 키워드 동그라미 · 글자가 쳐지는 질문 줄
struct PartnerAISection: View {
    let facts: PartnerFacts
    let width: CGFloat
    let onAsk: (String?) -> Void
    @State private var read = false

    var body: some View {
        let short = facts.short, few = short.utf16.count
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                HStack(spacing: 6) { FTAiIcon(size: 18, tile: false); Text("AI 분석").ft(13, .medium, Color(ft: 0x7C6AE6), lh: 1.4, ls: 0.7) }
                (Text("업체 정보로 정리한\n") + PartnerInk.name(short)).ft(24, .bold, .ftInk, lh: 1.42, ls: -0.6).padding(.top, 8).accessibilityAddTraits(.isHeader)
                Text("분야 · 지역 · 업체 정보를 모아 한눈에 보기 좋게 정리했어요").ft(15, .regular, .ftSub, lh: 1.65, ls: -0.2).padding(.top, 10)
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .partnerRise()
            FTStyleCard(style: read ? .init(summary: facts.summary, keywords: []) : nil, loading: true, title: "이 업체를 한눈에 소개합니다", waiting: " ")
                .partnerSeen(0.85) { read = true }
                .partnerRise()
                .padding(.top, 24)
            if facts.keywords.count >= 2 {
                PartnerOrb(words: .init(top: "업체 정보를 모아 보니,", strong: few <= 10 ? "\(short)의 이런 점" : "이 업체의 이런 점", rest: "이 눈에 띄어요",
                                        inside: ["한눈에 본", few <= 9 ? short : facts.kind], chips: Array(facts.keywords.prefix(8))))
                    .padding(.top, 24).padding(.bottom, 8)
            }
            PartnerAskBar(name: short, questions: questions, onAsk: onAsk).padding(.top, 14)
        }
    }

    private var questions: [String] {
        guard facts.isHall else { return ["견적이 궁금해요", "원하는 날짜에 가능한지 궁금해요", "방문 상담을 받고 싶어요"] }
        let hall = facts.halls.first(where: \.named).map { $0.name.ftSwap("\\s*\\([^)]*\\)\\s*$", "").trimmingCharacters(in: .whitespaces) } ?? ""
        return ["\(hall.isEmpty ? "홀" : hall) 투어를 하고 싶어요", "원하는 날짜에 예식이 가능한가요?", "식대에 무엇이 포함되나요?"]
    }
}

/// 질문이 저절로 쳐지는 줄 — 누르면 그 질문을 채워 문의 시트가 열린다
private struct PartnerAskBar: View {
    let name: String
    let questions: [String]
    let onAsk: (String?) -> Void
    @State private var index = 0

    var body: some View {
        let question = questions.isEmpty ? "" : questions[index % questions.count]
        VStack(alignment: .leading, spacing: 0) {
            Text("\(name)에 궁금한 점이 있나요?").ft(14, .semibold, .ftInk3, ls: -0.2)
            Button { FTHaptic.tap(); onAsk(question) } label: {
                HStack(spacing: 10) {
                    PartnerAlive { alive in PartnerTyping(lines: questions, index: $index, playing: alive) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 40, height: 40).background(PartnerInk.gradient, in: Circle())
                        .shadow(color: Color(ft: 0x5064F0, 0.3), radius: 6, y: 4)
                }
                .padding(.leading, 18).padding(.trailing, 8).frame(height: 56)
                .background(Color(ft: 0xFAFBFD), in: Capsule())
                .overlay(Capsule().strokeBorder(Color(ft: 0xE3E7EE)))
            }
            .buttonStyle(FTPress(scale: 0.985))
            .accessibilityLabel("문의하기 — \(question)")
            .padding(.top, 12)
            HStack {
                Image("web-logo-freetiful-wordmark").resizable().scaledToFit().frame(height: 14).opacity(0.9).accessibilityLabel("프리티풀")
                Spacer()
                Text("누르면 문의 시트가 열려요").ft(12.5, .regular, .ftHint, ls: -0.1)
            }
            .padding(.top, 14)
        }
        .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 18)
        .background {
            RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white)
                .shadow(color: Color(ft: 0x3C46A0, 0.12), radius: 16, y: 14)
        }
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(PartnerInk.line))
        .partnerRise(.scale)
    }
}

/// 한 글자씩 쳐졌다 지워지고 다음 질문으로. 화면 밖이면 멈춘다
private struct PartnerTyping: View {
    let lines: [String]
    @Binding var index: Int
    let playing: Bool
    @State private var count = Int.max
    @State private var caret = true
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let line = lines.isEmpty ? "" : lines[index % lines.count]
        HStack(spacing: 1) {
            Text(String(line.prefix(count))).ft(15.5, .regular, .ftInk2, ls: -0.2).lineLimit(1)
            Rectangle().fill(Color.ftBlue).frame(width: 1.5, height: 17).opacity(caret || still ? 1 : 0)
        }
        .task(id: playing) {
            guard playing, !lines.isEmpty else { return }
            if count == .max { count = 0 }
            await wait(420)
            while !Task.isCancelled {
                let now = lines[index % lines.count]
                while count < now.count, !Task.isCancelled { count += 1; await wait(75 + (count * 37) % 45) }
                await wait(1900)
                while count > 0, !Task.isCancelled { count -= 1; await wait(28) }
                if Task.isCancelled { return }
                index = (index + 1) % lines.count
                await wait(380)
            }
        }
        .task(id: playing) {
            while playing, !Task.isCancelled { await wait(500); caret.toggle() }
        }
    }
    private func wait(_ ms: Int) async { try? await Task.sleep(for: .milliseconds(ms)) }
}
