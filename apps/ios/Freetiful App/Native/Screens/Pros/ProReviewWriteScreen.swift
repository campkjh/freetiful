import SwiftUI

/// 별점 매기기 — 별을 누르면 그만큼, 같은 별을 다시 누르면 반 개 덜, 옆으로 밀면 손가락을 따라 반 개씩
struct ProRateStars: View {
    @Binding var value: Double
    var size: CGFloat = 36
    var gap: CGFloat = 4
    var label = "별점"

    private var width: CGFloat { size * 5 + gap * 4 }

    var body: some View {
        HStack(spacing: gap) {
            ForEach(0..<5, id: \.self) { i in
                let part = min(1, max(0, value - Double(i)))
                star(Color.ftLine)
                    .overlay { star(Color.ftStar).mask(alignment: .leading) { Rectangle().frame(width: size * part) } }
                    .scaleEffect(part > 0 ? 1 : 0.94)
                    .animation(.spring(duration: 0.3, bounce: 0.45), value: part)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { at in
            let star = Double(min(5, max(1, Int(at.x / (width / 5)) + 1)))
            set(value == star ? star - 0.5 : star)
        }
        .simultaneousGesture(DragGesture(minimumDistance: 10, coordinateSpace: .local).onChanged { g in
            guard abs(g.translation.width) > abs(g.translation.height) else { return }
            set(min(5, max(0.5, (Double(g.location.x / (width / 10))).rounded(.up) / 2)))
        })
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(value > 0 ? "5점 가운데 \(value.formatted())점" : "아직 안 매김")
        .accessibilityAdjustableAction { set(min(5, max(0.5, value + ($0 == .increment ? 0.5 : -0.5)))) }
    }

    private func star(_ color: Color) -> some View { Image(systemName: "star.fill").resizable().scaledToFit().foregroundStyle(color).frame(width: size, height: size) }
    private func set(_ next: Double) {
        guard next != value else { return }
        FTHaptic.select()
        value = next
    }
}

/// 리뷰 쓰기 — 웹 (main)/pros/[id]/reviews/write
/// (웹의 '고객 유형' · '결제 금액대' 는 고르게만 하고 서버에 저장하지 않아 여기서는 묻지 않는다)
struct ProReviewWriteScreen: View {
    let id: String
    private let fromList: Bool
    @Environment(\.ftNav) private var nav
    @State private var right = ProReviewRight.checking
    @State private var overall = 0.0
    @State private var scores: [String: Double] = [:]
    @State private var text = ""
    @State private var photos: [FTPicked] = []
    @State private var sending = false
    @State private var done = false
    private static let limit = 5

    init(_ c: FTRoutes.Context) {
        id = c["id"]
        fromList = c["from"] == "list"
    }

    private var words: Int { text.trimmingCharacters(in: .whitespacesAndNewlines).count }
    private var ready: Bool { overall > 0 && words >= 10 }
    private var dirty: Bool { !done && (overall > 0 || !text.isEmpty || !photos.isEmpty) }

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()
            switch right {
            case .checking: ProgressView().controlSize(.regular)
            case .none: blocked
            default: if done { thanks } else { form }
            }
        }
        .animation(.easeOut(duration: 0.25), value: right)
        .animation(.easeOut(duration: 0.3), value: done)
        .ftBar(done ? "" : "리뷰 작성", hidesBack: done, onBack: leave)
        .task { if right == .checking { right = await ProReviewRight.check(id) } }
    }

    /// 쓰던 게 있으면 한 번 물어본다
    private func leave() -> Bool {
        guard dirty else { return true }
        Task { if await nav.confirm("리뷰 작성을 그만둘까요?", "쓰던 내용은 저장되지 않아요", ok: "그만두기", cancel: "계속 쓰기") { nav.pop() } }
        return false
    }

    // MARK: 쓰기

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(spacing: 6) {
                    Text("전체 만족도를 평가해주세요").ft(18, .bold, .ftInk)
                    ProRateStars(value: $overall, size: 38, gap: 5, label: "전체 만족도")
                    Text(overall > 0 ? String(format: "%.1f", overall) : "별을 누르거나 옆으로 밀어 보세요")
                        .ft(overall > 0 ? 20 : 14, overall > 0 ? .bold : .regular, overall > 0 ? .ftInk : .ftHint)
                        .contentTransition(.numericText(value: overall)).animation(.ftSnappy, value: overall)
                        .frame(height: 26)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 20).padding(.bottom, 32)

                head("항목별 평가")
                VStack(spacing: 0) {
                    ForEach(Array(FTReview.parts.enumerated()), id: \.offset) { i, part in
                        HStack(spacing: 8) {
                            Text(part.0).ft(15, .medium, .ftInk3)
                            Spacer(minLength: 8)
                            ProRateStars(value: Binding(get: { scores[part.1] ?? 0 }, set: { scores[part.1] = $0 }), size: 22, gap: 3, label: part.0)
                            Text((scores[part.1] ?? 0) > 0 ? String(format: "%.1f", scores[part.1] ?? 0) : "-").ft(14, .bold, (scores[part.1] ?? 0) > 0 ? .ftInk : .ftMute).monospacedDigit().frame(width: 26, alignment: .trailing)
                        }
                        .frame(minHeight: 48)
                        .overlay(alignment: .top) { if i > 0 { Rectangle().fill(Color.ftFill).frame(height: 1) } }
                    }
                }
                .padding(.horizontal, 16)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Text("안 매긴 항목은 전체 만족도와 같은 점수로 들어가요").ft(13, .regular, .ftHint).padding(.top, 8).padding(.bottom, 28)

                head("후기 작성")
                FTTextArea(nil, "서비스 이용 후기를 10자 이상 작성해주세요", text: $text, minLines: 5)
                Text("\(words)자 / 최소 10자").ft(13, .medium, words >= 10 ? .ftBlue : .ftHint).monospacedDigit().contentTransition(.numericText(value: Double(words))).animation(.ftSnappy, value: words)
                    .padding(.bottom, 24)

                head("사진 첨부 (선택)")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Button { FTHaptic.tap(); add() } label: {
                            VStack(spacing: 4) {
                                FTIcon("tm-TossCamera", 22, .ftHint)
                                Text("\(photos.count)/\(Self.limit)").ft(12, .medium, .ftHint).monospacedDigit()
                            }
                            .frame(width: 76, height: 76)
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.ftDash, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress())
                        .disabled(photos.count >= Self.limit)
                        .opacity(photos.count >= Self.limit ? 0.5 : 1)
                        .accessibilityLabel("사진 더하기, \(photos.count)장 고름")
                        ForEach(photos) { photo in
                            Image(uiImage: photo.image).resizable().scaledToFill().frame(width: 76, height: 76).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                                .overlay(alignment: .topTrailing) {
                                    Button { FTHaptic.tap(); withAnimation(.ftSnappy) { photos.removeAll { $0.id == photo.id } } } label: {
                                        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.white).frame(width: 22, height: 22).background(Color.black.opacity(0.6), in: Circle())
                                            .padding(4).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("이 사진 빼기")
                                }
                                .transition(.scale(scale: 0.7).combined(with: .opacity))
                        }
                    }
                }
                .scrollClipDisabled()
            }
            .padding(.horizontal, 20).padding(.bottom, 28)
            .ftReadable(600)
        }
        .scrollDismissesKeyboard(.interactively)
        .ftBottomBar { FTButton("리뷰 등록", loading: sending, enabled: ready, action: send) }
    }

    private func head(_ title: String) -> some View { Text(title).ft(15, .bold, .ftInk2).padding(.bottom, 10) }

    private func add() {
        ftHideKeyboard()
        Task {
            let more = await FTPhotos.choose(limit: Self.limit - photos.count)
            withAnimation(.ftSnappy) { photos = Array((photos + more).prefix(Self.limit)) }
        }
    }

    private func send() {
        guard ready, !sending else { return }
        ftHideKeyboard()
        sending = true
        Task {
            defer { sending = false }
            var body: [String: Any] = ["proProfileId": id, "comment": text.trimmingCharacters(in: .whitespacesAndNewlines), "photos": photos.map(\.dataURL), "isAnonymous": right != .mine]
            for part in FTReview.parts { body[part.1] = (scores[part.1] ?? 0) > 0 ? scores[part.1]! : overall }
            if case .payment(let payment) = right { body["paymentId"] = payment }
            do {
                try await FTAPI.post("/review", body, timeout: 60)
                FTHaptic.success()
                done = true
                await FTReviewStore.of(id).reviews.load(force: true)
            } catch {
                FTHaptic.error()
                nav.toast(error.ftMessage ?? "리뷰 등록에 실패했습니다.", error: true)
            }
        }
    }

    // MARK: 끝 · 막힘

    private var thanks: some View {
        VStack(spacing: 0) {
            Pop { Image(systemName: "star.fill").font(.system(size: 36)).foregroundStyle(Color(ft: 0x3180F7)).frame(width: 84, height: 84).background(Color(ft: 0xEBF2FE), in: Circle()) }
            Text("리뷰가 등록되었습니다!").ft(22, .bold, .ftInk).padding(.top, 24).ftRise(0.15)
            Text("소중한 후기 감사합니다.").ft(15, .regular, .ftSub).padding(.top, 8).ftRise(0.22)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ftBottomBar { FTButton("리뷰 보러가기") { fromList ? nav.pop() : nav.replace("/pros/\(id)/reviews") } }
    }
    private struct Pop<Content: View>: View {
        @ViewBuilder let content: () -> Content
        @State private var on = false
        var body: some View { content().scaleEffect(on ? 1 : 0.4).opacity(on ? 1 : 0).onAppear { withAnimation(.spring(duration: 0.55, bounce: 0.5)) { on = true } } }
    }

    private var blocked: some View {
        VStack(spacing: 0) {
            Image(systemName: "star.fill").font(.system(size: 26)).foregroundStyle(Color.ftDash).frame(width: 68, height: 68).background(Color.ftFill, in: Circle())
            Text("리뷰 작성 불가").ft(18, .bold, .ftInk).padding(.top, 18)
            Text(FTSession.shared.isLoggedIn ? "이 사회자와 행사를 진행하고\n결제가 완료된 후 리뷰를 작성할 수 있습니다." : "로그인 후 거래 내역이 있어야\n리뷰를 작성할 수 있습니다.")
                .ft(15, .regular, .ftHint, lh: 1.55).multilineTextAlignment(.center).padding(.top, 6)
            FTPill(title: "돌아가기", height: 44) { nav.pop() }.padding(.top, 24)
        }
        .padding(.horizontal, 32)
    }
}
