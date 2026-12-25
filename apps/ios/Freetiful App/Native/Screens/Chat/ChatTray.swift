import SwiftUI
import UIKit

/// 입력 막대 바로 위에 뜨는 것 — 답장 추천 · 검색 이동 · 이름 부르기
struct ChatTray: View {
    let model: ChatRoomModel

    var body: some View {
        VStack(spacing: 0) {
            if model.mention { mention.transition(.move(edge: .bottom).combined(with: .opacity)) }
            if model.searching, !model.term.isEmpty {
                search.padding(.top, 10).padding(.bottom, 8).transition(.opacity.combined(with: .offset(y: 8)))
            } else if model.showsSuggestions {
                suggestions.transition(.opacity)
            }
        }
        .animation(.ftSnappy, value: model.mention)
        .animation(.ftSnappy, value: model.searching && !model.term.isEmpty)
        .animation(.ftSnappy, value: model.showsSuggestions)
    }

    // MARK: 답장 추천 — 별을 누르면 다시 추천, 칩을 누르면 바로 보낸다

    private var suggestions: some View {
        let thread = model.thread
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button { FTHaptic.tap(); model.reSuggest() } label: { FTAiIcon(size: 44, spin: thread.suggesting) }
                    .buttonStyle(FTPress(scale: 0.95))
                    .accessibilityLabel("AI 답장 다시 추천")
                ForEach(Array(thread.suggestions.enumerated()), id: \.element) { i, text in
                    Button { FTHaptic.tap(); thread.suggestionUsed = true; model.stage?.send(text) } label: {
                        Text(text).ft(16, .semibold).lineLimit(1).padding(.horizontal, 20).frame(height: 44)
                            .background(Color.white, in: Capsule())
                            .overlay(Capsule().strokeBorder(Color(ft: 0xEEF0F3), lineWidth: 1))
                            .shadow(color: .black.opacity(0.05), radius: 6, y: 2)
                    }
                    .buttonStyle(FTPress(scale: 0.97))
                    .modifier(ChatPopIn(index: i))
                }
                .opacity(thread.suggesting ? 0.5 : 1)
                .animation(.easeOut(duration: 0.2), value: thread.suggesting)
            }
            .padding(.horizontal, 16).padding(.top, 10).padding(.bottom, 6)
        }
        .scrollClipDisabled()
        .clipShape(SideClip())
        .accessibilityLabel("답장 추천")
    }

    /// 그림자는 위아래로 살리고 옆 기둥 밑으로는 넘어가지 않게
    private struct SideClip: Shape { func path(in r: CGRect) -> Path { Path(r.insetBy(dx: 0, dy: -24)) } }

    // MARK: 검색 이동

    private var search: some View {
        HStack(spacing: 0) {
            if model.hits.isEmpty {
                Text(model.searchBusy ? "찾는 중…" : "일치하는 대화가 없어요").ft(15, .medium, .ftSub).lineLimit(1).fixedSize().padding(.trailing, 14)
            } else {
                (Text("\(model.hitIndex + 1)").font(.ft(15, .bold)) + Text(" / \(model.hits.count)").foregroundColor(.ftHint))
                    .ft(15, .medium).monospacedDigit().contentTransition(.numericText()).padding(.trailing, 6)
                step("chevron.up", "이전 결과(더 옛 대화)", 1, model.hitIndex < model.hits.count - 1)
                step("chevron.down", "다음 결과(더 최근 대화)", -1, model.hitIndex > 0)
            }
        }
        .padding(.leading, 20).padding(.trailing, 6).frame(height: 48)
        .ftGlass(Capsule())
        .animation(.ftSnappy, value: model.hitIndex)
        .animation(.ftSnappy, value: model.hits.count)
    }
    private func step(_ symbol: String, _ label: String, _ way: Int, _ on: Bool) -> some View {
        Button { model.step(way) } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold)).foregroundStyle(on ? Color.ftInk : .ftDash).frame(width: 40, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.9)).disabled(!on).accessibilityLabel(label)
    }

    // MARK: 이름 부르기

    private var mention: some View {
        let partner = model.thread.partner
        return VStack(alignment: .leading, spacing: 4) {
            Text("멘션").ft(11, .bold, .ftHint).padding(.horizontal, 14).padding(.top, 10)
            Button { model.stage?.pickMention() } label: {
                HStack(spacing: 12) {
                    ChatAvatar(src: partner.image, size: 36)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(partner.name).ft(15, .semibold).lineLimit(1)
                        Text("@\(partner.name)").ft(12, .regular, .ftHint).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 14).frame(height: 52).contentShape(Rectangle())
            }
            .buttonStyle(FTRowPress(color: .ftFillSoft))
        }
        .padding(.bottom, 6)
        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 14, y: 4)
        .padding(.horizontal, 12).padding(.top, 10).padding(.bottom, 6)
    }
}

/// 항목이 오른쪽에서 왼쪽으로 차례로
struct ChatPopIn: ViewModifier {
    let index: Int
    var delay = 0.0
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.offset(x: on || still ? 0 : 22).opacity(on || still ? 1 : 0)
            .onAppear { withAnimation(.ftOut(0.46).delay(delay + Double(index) * 0.045)) { on = true } }
    }
}
