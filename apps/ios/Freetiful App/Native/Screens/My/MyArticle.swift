import SwiftUI

/// 행사 기사 작성 신청 — 웹 my/article-request. 히어로 그림이 상태바 뒤까지, 숫자 300 은 자리마다 굴러 멈춘다
struct MyArticleScreen: View {
    private struct Example: Identifiable { let id: Int; let name: String; let site: String; let title: String; let url: String }
    private static let examples: [Example] = [
        Example(id: 1, name: "프리티풀 웨딩청음회 ①", site: "네오비즈뉴스", title: "“이런 결혼식 처음이야!” 프리티풀X슈슈몽드 ‘웨딩 청음회’, 예비부부 열광 속 성황리 마무리", url: "https://www.neobiznews.co.kr/preview/457220"),
        Example(id: 2, name: "프리티풀 웨딩청음회 ②", site: "네오크리에이터포스트", title: "“내 결혼식 미리 듣고 본다”··· 프리티풀, 슈슈몽드와 손잡고 ‘몰입형 웨딩 시뮬레이션’ 선보여", url: "https://www.influencertimes.co.kr/preview/457222"),
        Example(id: 3, name: "이승진 아나운서", site: "메디컬라이프", title: "결혼식사회, 두 사람의 이야기를 아는 MC가 맡으면…프리티풀 이승진 MC의 맞절 진행법", url: "https://www.medicallife.co.kr/news/522694"),
        Example(id: 4, name: "나연지 아나운서", site: "투데이타임즈", title: "서울한옥위크 한옥음악회, 200명이 함께 눈 감은 순간…프리티풀 나연지 아나운서의 '한옥 주인' 진행", url: "https://www.todaytimes.co.kr/news/565167"),
        Example(id: 5, name: "김솔 아나운서", site: "네오크리에이터포스트", title: "고양아람누리 합창 무대 이끈 프리티풀 김솔 아나운서…20대부터 70대까지 잇는 화음의 진행", url: "https://www.influencertimes.co.kr/news/480513"),
        Example(id: 6, name: "조동호 사회자", site: "네오크리에이터포스트", title: "프리티풀 쇼호스트 겸 MC 조동호, 배우 지프룩 한국 첫 프라이빗 팬미팅…언어 달라도 하나로 묶은 진행", url: "https://www.influencertimes.co.kr/news/480514"),
    ]
    private static let email = "jacobholy67@gmail.com"

    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var copied = false
    @State private var loading = false
    @State private var solid = false
    @State private var width: CGFloat = 393
    /// 양식은 '관계자 외 배포 금지' — 사회자 · 관리자만
    private let canDownload = ["pro", "admin"].contains(FTSession.shared.role)

    var body: some View {
        let rail = FTLayout.shared.hasRail
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    ArticleHero(width: width).id("top")
                    VStack(alignment: .leading, spacing: 12) {
                        ArticlePrice { withAnimation(.ftOut(0.6)) { proxy.scrollTo("examples", anchor: .top) } }
                        steps
                        profile
                        examples.id("examples")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("기사 작성 문의 · 네오크리에이터포스트 언론국").ft(13, .regular, .ftHint)
                            Button { nav.open("mailto:\(Self.email)") } label: { Text(Self.email).ft(13, .regular, .ftSub) }.buttonStyle(.plain)
                        }
                        .padding(.horizontal, 8).padding(.top, 8)
                    }
                    .frame(maxWidth: 640)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
                    .padding(.bottom, 48)
                }
                .frame(maxWidth: .infinity)
            }
            .ignoresSafeArea(edges: .top)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 380 } action: { _, on in withAnimation(.easeOut(duration: 0.2)) { solid = on } }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("top", anchor: .top) } }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .background(Color.white.ignoresSafeArea())
        .ftBar("행사 기사 작성 신청", style: rail ? .hidden : .clear)
    }

    // MARK: 신청 두 단계

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            step("STEP 1", "신청 양식 다운로드", "안내사항에 따라 신청 양식을 작성해 주세요.")
            FTButton(canDownload ? "신청 양식 다운로드" : "사회자 계정으로 받을 수 있어요", loading: loading, enabled: canDownload) { Task { await download() } }.padding(.top, 16)
            Rectangle().fill(Color.ftFill).frame(height: 1).padding(.vertical, 20)
            step("STEP 2", "자료 제출", "작성한 양식을 담당자에게 이메일로 보내면\n신청 완료!")
            HStack(spacing: 8) {
                Button { FTHaptic.tap(); nav.open("mailto:\(Self.email)") } label: {
                    Text(Self.email).ft(15, .semibold, .ftInk2).lineLimit(1).minimumScaleFactor(0.8).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                Button {
                    UIPasteboard.general.string = Self.email
                    FTHaptic.success()
                    withAnimation(.easeOut(duration: 0.15)) { copied = true }
                    Task { try? await Task.sleep(for: .seconds(1.6)); withAnimation { copied = false } }
                } label: {
                    HStack(spacing: 4) {
                        FTIcon("icon-mono-copy", 14, copied ? .ftBlue : .ftHint)
                        Text(copied ? "복사됨" : "복사").ft(13, .semibold, copied ? .ftBlue : .ftInk3).contentTransition(.opacity)
                    }
                    .padding(.horizontal, 10).frame(height: 32)
                    .background(.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.ftLine))
                }
                .buttonStyle(FTPress())
            }
            .padding(.leading, 14).padding(.trailing, 8).padding(.vertical, 8)
            .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .padding(.top, 12)
        }
        .padding(20)
        .myCard()
    }
    private func step(_ tag: String, _ title: String, _ desc: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(tag).ft(14, .bold, .ftBlue)
            Text(title).ft(18, .bold, .ftInk)
            Text(desc).ft(14.5, .regular, .ftInk3, lh: 1.55)
        }
    }

    /// 양식을 받아 미리보기로 — 거기서 파일에 저장 · 공유
    private func download() async {
        guard !loading, let url = URL(string: FTAPI.webBase + "/forms/article-form-3945cf8ff972.hwp") else { return }
        loading = true
        defer { loading = false }
        do {
            let (temp, response) = try await URLSession.shared.download(from: url)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("forms", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let file = folder.appendingPathComponent("프리티풀_행사기사 자료양식.hwp")
            if FileManager.default.fileExists(atPath: file.path) { try FileManager.default.removeItem(at: file) }
            try FileManager.default.moveItem(at: temp, to: file)
            FTHaptic.success()
            FTNav.shared.share([file])
        } catch {
            FTHaptic.error()
            FTToast.show("양식을 받지 못했어요. 잠시 뒤 다시 해 주세요", error: true)
        }
    }

    // MARK: 프로필에 이렇게 보여요

    private var profile: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 10) {
                FTIcon("icon-mono-bulb", 24, .ftBlue)
                VStack(alignment: .leading, spacing: 2) {
                    Text("내 프로필을 더 돋보이게!").ft(17, .bold, .ftInk)
                    Text("기사 링크를 등록하면 프로필에 이렇게 보여요.").ft(14, .regular, .ftInk3, lh: 1.5)
                }
            }
            peek.padding(.top, 16)
            Button { FTHaptic.tap(); nav.push("/my/pro-edit#pe-press") } label: {
                HStack {
                    Text("프로필 수정 → 언론 기사 → 링크 추가").ft(15, .semibold, .ftBlue)
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Color.ftBlue)
                }
                .padding(.horizontal, 4).padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(FTPress())
            .padding(.top, 10)
        }
        .padding(20)
        .background(Color(ft: 0xF2F7FF), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    /// 사회자 상세 한 조각 — 위 · 아래가 흐려진다(누르지 못하는 그림)
    private var peek: some View {
        VStack(spacing: 10) {
            Text("격식 있는 기업 행사부터 따뜻한 결혼식까지, 두 분의 이야기를 담아 진행합니다. 사전 미팅으로 순서와 멘트를 함께 맞춰 드려요.").ft(14, .regular, .ftInk3, lh: 1.75)
                .padding(.horizontal, 20).padding(.top, 12).padding(.bottom, 24).background(Color.white)
            VStack(alignment: .leading, spacing: 16) {
                ProSectionHead(title: "언론 보도", icon: "notice")
                ProArticleCard(article: .init(url: "https://freetiful.com", title: "김프리 사회자, '2026 기업 송년의 밤' 진행 맡아…", desc: nil, image: "/images/biz-v2/photos/event-03.webp", site: "네오크리에이터포스트", host: "네오크리에이터포스트"))
            }
            .padding(.horizontal, 20).padding(.vertical, 24).background(Color.white)
            VStack(alignment: .leading, spacing: 20) {
                ProSectionHead(title: "사회자 정보", icon: "mic")
                HStack(spacing: 16) {
                    FTImage("/images/article-request/sample-mc.webp", side: 60).frame(width: 60, height: 60).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("김프리").ft(15, .bold, .ftInk)
                        HStack(spacing: 4) {
                            Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Color.ftStar)
                            Text("5.0").ft(12, .bold, .ftInk)
                            Text("(128)").ft(12, .regular, .ftHint)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 20).background(Color.white)
        }
        .background(Color.ftFill)
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2), .init(color: .black, location: 0.76), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    // MARK: 예시

    private var examples: some View {
        let count = width >= 700 ? 3 : 2
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                FTIcon("icon-mono-news", 22, .ftBlue)
                Text("기사 작성 예시").ft(18, .bold, .ftInk)
            }
            .padding(.horizontal, 8)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: count), spacing: 8) {
                ForEach(Self.examples) { ex in card(ex).ftRise(Double(ex.id) * 0.05) }
            }
        }
        .padding(.top, 20)
    }
    private func card(_ ex: Example) -> some View {
        let src = "/images/article-examples/\(ex.id).jpg"
        return Button { FTHaptic.tap(); nav.open(ex.url) } label: {
            FTToned(src, .portrait) { tone, learn in
                let chip = Self.chip(tone)
                VStack(alignment: .leading, spacing: 0) {
                    Color.clear.aspectRatio(4 / 5, contentMode: .fit)
                        .overlay { FTImage(src, side: 220, anchor: UnitPoint(x: 0.5, y: 0.3), placeholder: tone.bgColor, onLoad: learn).mask(FTFade()) }
                        .clipped()
                        .overlay(alignment: .topLeading) { FTPhotoBadge(text: ex.site).padding(8) }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(ex.name).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.4).lineLimit(1).minimumScaleFactor(0.85)
                        Text(ex.title).ft(13, .regular, tone.subColor, lh: 1.55, ls: -0.2).lineLimit(2, reservesSpace: true)
                        HStack(spacing: 4) {
                            Text("기사 보기").ft(12.5, .semibold, chip.fg)
                            FTIcon("icon-mono-open", 13, chip.fg)
                        }
                        .padding(.horizontal, 8).frame(height: 26)
                        .background(chip.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .padding(.top, 6)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 12).padding(.bottom, 14).padding(.top, -12)
                }
                .background(tone.bgColor)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tone.lineColor))
            }
        }
        .buttonStyle(FTPress(scale: 0.98))
        .accessibilityLabel("\(ex.name) — \(ex.site) 기사 열기")
    }
    /// 칩 색 = 카드 색 그대로(바탕은 테두리 색 · 글은 같은 색상의 진한 색)
    private static func chip(_ tone: FTTone) -> (bg: Color, fg: Color) {
        let c = tone.line
        let s = c.s < 0.16 ? 0.12 : min(0.62, c.s + 0.22), l = 0.3
        let v = l + s * min(l, 1 - l)
        return (tone.lineColor, Color(hue: c.h / 360, saturation: v == 0 ? 0 : 2 * (1 - l / v), brightness: v))
    }
}

/// 히어로 — 그림 위쪽 빈 바탕에 제목, 아래 끝에 '약 300개 매체로 송출'
private struct ArticleHero: View {
    let width: CGFloat
    var body: some View {
        let top = FTNav.shared.root?.view.safeAreaInsets.top ?? 59
        let hero = min(width * 1.28, 560)
        ZStack(alignment: .top) {
            FTImage("/images/article-request/hero-tall.webp", side: 640, anchor: .bottom, placeholder: Color(ft: 0xEEF1FB)).frame(height: top + hero).frame(maxWidth: .infinity).clipped().ftUnderRail()
            VStack(alignment: .leading, spacing: 6) {
                Text("행사 기사 작성 신청").ft(28, .bold, .ftInk, lh: 1.3, ls: -0.6).accessibilityAddTraits(.isHeader)
                Text("나의 행사 경력을 언론 기사로 남겨보세요.").ft(15.5, .medium, .ftInk3, lh: 1.5)
            }
            .myTitleIn()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 24)
            .padding(.top, top + (FTLayout.shared.hasRail ? 24 : 64))
        }
        .frame(height: top + hero + 24, alignment: .top)
        .overlay(alignment: .bottom) {
            // 그림은 아래 24 위에서 끝난다 — 그 전에 흰색이 다 차야 끝선이 안 보인다
            LinearGradient(stops: [.init(color: .white.opacity(0), location: 0), .init(color: .white.opacity(0.55), location: 0.42), .init(color: .white, location: 0.78)], startPoint: .top, endPoint: .bottom)
                .frame(height: 130)
                .ftUnderRail()
        }
        .overlay(alignment: .bottomLeading) {
            VStack(alignment: .leading, spacing: 2) {
                Text("기사 1건 신청 시").ft(16, .semibold, .ftInk3)
                HStack(spacing: 0) {
                    Text("약 ").ft(30, .bold, .ftInk, ls: -0.6)
                    ArticleSpin(value: "300", size: 30)
                    Text("개 매체로 송출").ft(30, .bold, .ftInk, ls: -0.6)
                }
                .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 24).padding(.bottom, 12)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("기사 1건 신청 시 약 300개 매체로 송출")
        }
    }
}

/// 숫자 굴림 — 자리마다 0~9 띠가 위로 돌다가 왼쪽부터 멈춘다
private struct ArticleSpin: View {
    let value: String
    let size: CGFloat
    @State private var go = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let row = (size * 1.2).rounded()
        HStack(spacing: 0) {
            ForEach(Array(value.enumerated()), id: \.offset) { i, ch in
                let steps = (2 + i) * 10 + (Int(String(ch)) ?? 0)
                Color.clear.frame(width: size * 0.62, height: row).overlay(alignment: .top) {
                    VStack(spacing: 0) { ForEach(0...steps, id: \.self) { Text("\($0 % 10)").font(.ft(size, .bold)).foregroundStyle(Color.ftBlue).frame(height: row) } }
                        .offset(y: go || still ? -CGFloat(steps) * row : 0)
                        .animation(still ? nil : .timingCurve(0.12, 0.9, 0.2, 1, duration: 1.5 + Double(i) * 0.4), value: go)
                }
                .clipped()
            }
        }
        .task { try? await Task.sleep(for: .milliseconds(350)); go = true }
    }
}

/// 회원가 칸 — 할인율 · 줄 긋는 정가 · 큰 가격 · 누르면 내역
private struct ArticlePrice: View {
    let toExamples: () -> Void
    @State private var open = false
    @State private var strike = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("프리티풀 회원가 적용중").ft(13, .bold, .white).padding(.horizontal, 7).padding(.vertical, 4).background(Color.ftBlue, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    Spacer(minLength: 8)
                    Button { FTHaptic.tap(); toExamples() } label: { Text("기사 예시 보기").ft(13.5, .medium, .ftHint).underline(color: .ftMute).padding(.vertical, 4).contentShape(Rectangle()) }.buttonStyle(FTPress())
                }
                HStack(spacing: 5) {
                    Text("61%").ft(16, .bold, Color(ft: 0x1957C2))
                    Text("130,000원").ft(16, .medium, Color(ft: 0xA4ACB6))
                        .overlay(alignment: .leading) {
                            GeometryReader { b in Capsule().fill(Color(ft: 0xA4ACB6)).frame(width: strike || still ? b.size.width + 2 : 0, height: 1.5).offset(x: -1, y: b.size.height / 2) }
                        }
                        .accessibilityLabel("정가 130,000원")
                }
                .padding(.top, 9)
                Button { FTHaptic.select(); withAnimation(.ftOut(0.35)) { open.toggle() } } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text("50,000원").ft(26, .bold, Color(ft: 0x173E8F), ls: -0.5)
                        HStack(spacing: 2) {
                            Text("회원가").ft(16, .bold, Color(ft: 0x173E8F))
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(ft: 0x173E8F)).rotationEffect(.degrees(open ? 180 : 0))
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(FTPress())
                .padding(.top, 4)
                if open {
                    VStack(spacing: 6) {
                        Rectangle().fill(Color(ft: 0xD6E4FB)).frame(height: 1).padding(.bottom, 6)
                        line("정가", "130,000원", .ftSub, .ftInk3)
                        line("프리티풀 지원", "−80,000원", .ftSub, Color(ft: 0x1957C2), .semibold)
                        line("회원가 (기사 1건)", "50,000원", .ftInk2, .ftInk, .bold)
                    }
                    .padding(.top, 12)
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 11).padding(.top, 10).padding(.bottom, 15)
            .background(Color(ft: 0xEDF4FF), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            HStack(alignment: .top, spacing: 6) {
                FTIcon("icon-mono-diamond", 14, Color(ft: 0x7C83F2)).padding(.top, 4)
                Text("프리티풀이 기사 작성 비용의 일부를 지원해 적용한 회원가입니다.").ft(14, .regular, .ftInk3, lh: 1.5).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 2)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            withAnimation(.timingCurve(0.3, 0.7, 0.2, 1, duration: 0.45)) { strike = true }
        }
    }
    private func line(_ a: String, _ b: String, _ ca: Color, _ cb: Color, _ w: FTWeight = .regular) -> some View {
        HStack { Text(a).ft(13.5, w == .bold ? .semibold : .regular, ca); Spacer(); Text(b).ft(13.5, w, cb).monospacedDigit() }
    }
}
