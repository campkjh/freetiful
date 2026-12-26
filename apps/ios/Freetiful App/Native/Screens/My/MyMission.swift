import SwiftUI

// 신규 가입 5,000원 미션 — 웹 my/mission. 들어오면 오늘 출석(하루 한 번), 처음이면 출석 창 뒤에 본문이 차례로 올라온다

/// 본문 칸 — 60 아래에서 올라온다(shown 이 켜지면)
private struct MissionRise: ViewModifier {
    let shown: Bool
    let delay: Double
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).offset(y: shown || still ? 0 : 60).animation(still ? nil : .ftOut(0.5).delay(delay), value: shown)
    }
}

struct MyMissionScreen: View {
    let preview: Bool
    @Environment(\.ftNav) private var nav
    @Environment(\.ftScreen) private var screen
    @State private var status: FTMissionStatus?
    @State private var failed: String?
    @State private var shown = false
    @State private var claiming = false

    init(_ c: FTRoutes.Context) { preview = c.query["reveal"] == "1" }

    var body: some View {
        let rail = FTLayout.shared.hasRail
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if let st = status {
                        top(st).modifier(MissionRise(shown: shown, delay: 0.02)).id("ms-top")
                        if st.eligible { cards(st) }
                        else {
                            Text("이 미션은 2026년 11월 10일부터\n가입한 분만 참여할 수 있어요.").ft(16, .regular, .ftInk3, lh: 1.5).multilineTextAlignment(.center)
                                .frame(maxWidth: .infinity).padding(.vertical, 40)
                                .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                                .modifier(MissionRise(shown: shown, delay: 0.12))
                        }
                        MyNotes(lines: notes(st)).padding(22).background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .modifier(MissionRise(shown: shown, delay: 0.33)).id("ms-notes")
                    } else if let failed {
                        FTErrorView(message: failed) { Task { await enter() } }.frame(minHeight: 420).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    } else { skeleton }
                }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
                .padding(.top, rail ? 20 : 4)
                .padding(.bottom, 40)
            }
            .refreshable { await reload() }
            .onChange(of: screen?.scrollToTop) { _, _ in withAnimation(.ftOut(0.5)) { proxy.scrollTo("ms-top", anchor: .top) } }
            .ftBar("신규 가입 미션", style: rail ? .hidden : .clear, items: [
                FTBarItem("help", .symbol("questionmark.circle"), "유의사항") { withAnimation(.ftOut(0.6)) { proxy.scrollTo("ms-notes", anchor: .top) } },
            ])
        }
        .background(Color.ftFill.ignoresSafeArea())
        .task { if status == nil { await enter() } }
        .onChange(of: screen?.isVisible) { _, on in if on == true, shown { Task { await reload() } } }
        .ftSheet(isPresented: $claiming) { claimSheet }
    }

    // MARK: 하는 일

    private func enter() async {
        failed = nil
        do {
            let j = try await FTAPI.post("/mission/welcome/checkin")
            let st = FTMissionStatus(j)
            status = st
            guard j.justCheckedIn.bool, st.eligible, st.attendance.count <= st.attendance.required else { show(st); return }
            // 오늘 처음 — 출석 창을 보고 나면 본문
            if let me = FTSession.shared.user { FTStore.set(FTMission.key("checkin", me.id), st.today) }
            let ok = FTOverlay.present { close in
                FTCheckinOverlay(from: max(0, st.attendance.count - 1), to: st.attendance.count, unit: "일째", sub: "출석 체크 완료", steps: FTMission.steps(st, focus: nil)) { _ in
                    show(st)
                    close(nil)
                }
            }
            if !ok { show(st) }
        } catch { if let text = error.ftMessage { failed = text } }
    }
    private func show(_ st: FTMissionStatus) {
        shown = true
        guard preview || st.secretReady else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(300))
            if screen?.isVisible != false { FTMission.revealSecret() }
        }
    }
    private func reload() async {
        if let j = try? await FTAPI.get("/mission/welcome", fresh: true) { withAnimation(.ftOut(0.3)) { status = FTMissionStatus(j) } }
    }

    // MARK: 위 숫자

    private func top(_ st: FTMissionStatus) -> some View {
        let done = [st.attendance.done, st.post.done, st.quote.done].filter { $0 }.count
        let sub = !st.eligible ? "신규 가입자 미션" : st.claim == .paid ? "받은 상금" : st.claim == .pending ? "보내드릴 상금 · 확인 중" : st.completed ? "미션 완료! 받을 상금" : "미션 \(done)/3 완료"
        return VStack(alignment: .leading, spacing: 2) {
            Text(sub).ft(17, .medium, .ftInk3)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(st.reward.comma).ft(44, .bold, .ftInk, lh: 1.15, ls: -1.2).monospacedDigit()
                Text("원").ft(19, .semibold, .ftHint)
            }
            if st.eligible { Text("출석 2번 · 웨딩숲 글 1번 · 견적 1번이면 받아요").ft(15, .regular, .ftHint).padding(.top, 4) }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    // MARK: 카드

    @ViewBuilder private func cards(_ st: FTMissionStatus) -> some View {
        MissionAttendance(step: st.attendance, shown: shown).modifier(MissionRise(shown: shown, delay: 0.12))
        VStack(spacing: 0) {
            row("calendar-check", "출석 체크 2번", "서로 다른 날 이 화면에 들어오면 돼요", right: st.attendance.done ? nil : "\(st.attendance.count)/\(st.attendance.required)", go: nil, path: nil)
            line
            row("pencil", "웨딩숲에 글 1번 쓰기", "\(st.minChars)자 이상 쓴 공개 글이면 돼요", right: nil, go: st.post.done ? nil : "쓰러 가기", path: "/community?compose=1")
            line
            let pro = st.role == "pro"
            row("document", pro ? "견적서 1번 보내기" : "견적 요청 1번 보내기", pro ? "채팅에서 고객에게 견적서를 보내면 돼요" : "퀵매칭으로 사회자에게 견적을 요청하면 돼요", right: nil,
                go: st.quote.done ? nil : "보내러 가기", path: pro ? "/chat" : "/quick-match")
        }
        .padding(.vertical, 6)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .modifier(MissionRise(shown: shown, delay: 0.19))
        reward(st).modifier(MissionRise(shown: shown, delay: 0.26))
        if st.completed { secret(st).modifier(MissionRise(shown: shown, delay: 0.3)) }
    }
    private var line: some View { Rectangle().fill(Color.ftFill).frame(height: 1).padding(.leading, 56) }

    private func row(_ icon: String, _ title: String, _ desc: String, right: String?, go: String?, path: String?) -> some View {
        Button { if go != nil, let path { FTHaptic.tap(); nav.push(path) } } label: {
            HStack(spacing: 12) {
                FTIcon("icon-toss-" + icon, 24)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).ft(17, .medium, .ftInk2)
                    Text(desc).ft(13, .regular, .ftHint).lineLimit(2).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                if let right { Text(right).ft(17, .semibold, .ftInk).monospacedDigit() }
                else if let go {
                    HStack(spacing: 3) {
                        Text(go).ft(15, .medium, .ftInk3)
                        Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.ftMute)
                    }
                    .fixedSize()
                } else { Text("완료").ft(17, .semibold, .ftBlue) }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .frame(minHeight: 60)
        }
        .buttonStyle(FTRowPress())
        .allowsHitTesting(go != nil)
    }

    private func reward(_ st: FTMissionStatus) -> some View {
        let c = st.raw.claim
        let won = Text("\(st.reward.comma)원").foregroundStyle(Color.ftBlue)
        let done = [st.attendance.done, st.post.done, st.quote.done].filter { $0 }.count
        return VStack(alignment: .leading, spacing: 0) {
            Group {
                if st.claim == .paid { won + Text("을 보내드렸어요") }
                else if st.completed { Text("미션 완료! ") + won + Text(" 받아요") }
                else { Text("미션 3개 하면 ") + won + Text(" 받아요") }
            }
            .font(.ft(21, .bold)).tracking(-0.5).foregroundStyle(Color.ftInk)
            Text("\(st.raw["name"].text.map { "\($0)님을 위한 " } ?? "")신규 가입 혜택이에요").ft(15, .regular, .ftHint).padding(.top, 6)
            if st.claim != .none {
                VStack(alignment: .leading, spacing: 6) {
                    Text(st.claim == .paid ? "입금 완료" : st.claim == .pending ? "확인 중 · 곧 보내드려요" : "다시 신청해 주세요").ft(16, .bold, st.claim == .paid ? .ftBlue : st.claim == .rejected ? .ftRed : .ftInk)
                    Text(st.claim == .rejected ? c.adminNote.text ?? "입력한 정보를 확인할 수 없었어요."
                         : "\(c.bankName.str) \(c.account.str) · \(c.accountHolder.str)\n" + (st.claim == .paid ? "\(FTDate.text(c.paidAt.date, "M월 d일")) 입금" : "\(FTDate.text(c.createdAt.date, "M월 d일")) 신청"))
                        .ft(14, .regular, .ftSub, lh: 1.55)
                }
                .padding(.horizontal, 18).padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.ftFillSoft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.top, 18)
            }
            if !st.claimed {
                FTButton(st.claim == .rejected ? "다시 신청하기" : st.completed ? "\(st.reward.comma)원 받기" : "미션 \(done)/3 완료", enabled: st.completed) { claiming = true }.padding(.top, 20)
            }
        }
        .padding(.horizontal, 22).padding(.top, 26).padding(.bottom, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func secret(_ st: FTMissionStatus) -> some View {
        let entry = st.secretEntry
        let title = entry == "won" ? "축하해요! 화장품 세트에 당첨됐어요" : entry == "entered" ? "응모 완료! 추첨 결과는 알림으로 알려드릴게요" : "인스타 스토리 올리고 4만원 상당 화장품 세트 받아요"
        return VStack(alignment: .leading, spacing: 12) {
            Text("신규 미션").ft(18, .bold, .ftInk).padding(.horizontal, 8).padding(.top, 14)
            FTNewsCard(art: FTNewsArt(src: "/images/mission/secret-mission.webp", bg: 0xE4E7FA, position: .center), tag: "시크릿 미션", date: "추첨 이벤트", title: title,
                       pin: entry == nil ? "참여하기" : entry == "won" ? "당첨" : entry == "entered" ? "응모 완료" : "다시 응모해 주세요") {
                nav.push(entry == nil || entry == "rejected" ? "/my/mission/secret" : "/my/mission/secret/done")
            }
        }
    }

    private func notes(_ st: FTMissionStatus) -> [String] {
        ["출석은 이 화면에 들어온 날 하루 한 번 기록돼요. 서로 다른 날 2번이면 돼요.",
         "웨딩숲 글은 미션 시작 후 쓴 공개 글 중 \(st.minChars)자 이상인 글만 인정돼요. 같은 글자를 되풀이한 글은 인정되지 않아요.",
         "미션으로 인정된 글은 삭제할 수 없어요.",
         st.role == "pro" ? "견적은 가입 후 채팅에서 보낸 견적서만 인정돼요." : "견적은 가입 후 보낸 견적 요청만 인정돼요.",
         "상금은 한 계정에 한 번, 같은 연락처·계좌로도 한 번만 받을 수 있어요.",
         "신청하면 운영팀이 확인한 뒤 입력한 계좌로 보내드려요.",
         "부정한 방법으로 참여하면 지급이 취소될 수 있어요."]
    }

    private var claimSheet: some View {
        MyPayoutSheet("5,000원 받을 계좌를\n알려주세요", desc: "운영팀이 확인한 뒤 이 계좌로 보내드려요.", asksPhone: true,
                      form: .init(phone: FTPhone.pretty(status?.raw.phone.text ?? FTSession.shared.user?.phone ?? ""), holder: status?.raw["name"].text ?? FTSession.shared.user?.name ?? ""),
                      ok: "\((status?.reward ?? 5000).comma)원 받기",
                      terms: [("수집 항목", "연락처, 은행명, 계좌번호, 예금주"), ("이용 목적", "신규 가입 미션 상금 지급, 중복 참여 확인"),
                              ("보유 기간", "회원 탈퇴 시 또는 서비스 종료 시까지 보유하며, 관련 법령에 따라 일정 기간 보관될 수 있어요.")],
                      termsNote: "동의하지 않을 수 있지만, 그러면 상금을 받을 수 없어요.") { form in
            let j = try await FTAPI.post("/mission/welcome/claim", ["phone": form.phone, "bankName": form.bank, "accountNumber": form.account, "accountHolder": form.holder])
            withAnimation(.ftOut(0.3)) { status = FTMissionStatus(j) }
            FTToast.show("신청했어요. 확인하고 보내드릴게요.")
        }
    }

    private var skeleton: some View {
        VStack(alignment: .leading, spacing: 12) {
            FTSkeleton(120, 18).padding(.leading, 8).padding(.top, 10)
            FTSkeleton(170, 44, radius: 10).padding(.leading, 8).padding(.bottom, 14)
            ForEach([62, 194, 170], id: \.self) { h in Color.white.frame(height: CGFloat(h)).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
        }
        .opacity(0.8)
    }
}

/// 출석 N일째 막대 — 체크가 왼쪽에서 제자리까지 미끄러진다
private struct MissionAttendance: View {
    let step: FTMissionStatus.Step
    let shown: Bool
    var body: some View {
        let pct = CGFloat(min(step.count, step.required)) / CGFloat(max(1, step.required))
        HStack(spacing: 18) {
            (Text("출석 ").foregroundStyle(Color.ftInk2) + Text("\(step.count)일째").foregroundStyle(Color.ftBlue).fontWeight(.bold)).font(.ft(17, .semibold)).fixedSize()
            GeometryReader { box in
                let x = box.size.width * (shown ? pct : 0)
                ZStack(alignment: .leading) {
                    if pct < 1 {
                        HStack { ForEach(0..<4, id: \.self) { i in Circle().fill(Color.ftLine).frame(width: 6, height: 6); if i < 3 { Spacer(minLength: 0) } } }
                            .padding(.leading, box.size.width * pct + 22)
                    }
                    Capsule().fill(Color(ft: 0x90C2FF)).frame(width: max(0, x), height: 12)
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white).frame(width: 26, height: 26).background(Color.ftBlue, in: Circle())
                        .offset(x: x - 13)
                }
                .frame(maxHeight: .infinity)
                .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.7).delay(0.45), value: shown)
            }
            .frame(height: 26)
            .padding(.trailing, 13)
        }
        .padding(.horizontal, 20)
        .frame(height: 62)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("출석 \(step.count)일째, \(step.required)일 중")
    }
}

// MARK: - 시크릿 미션 응모

struct MySecretScreen: View {
    private static let account = "freetiful_"
    static let prize = "4만원 상당 화장품 세트"
    @Environment(\.ftNav) private var nav
    @State private var status: FTMissionStatus?
    @State private var failed: String?
    @State private var text = ""
    @State private var agreed = false
    @State private var busy = false
    @State private var copied = false

    /// 주소를 붙여 넣어도 아이디만
    private var id: String {
        var s = text.trimmingCharacters(in: .whitespaces).lowercased()
        s = s.replacingOccurrences(of: "^(https?://)?(www\\.)?instagram\\.com/", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "[/?#].*$", with: "", options: .regularExpression)
        return s.replacingOccurrences(of: "^@+", with: "", options: .regularExpression)
    }
    private var valid: Bool { id.range(of: "^[a-z0-9._]{1,30}$", options: .regularExpression) != nil && !id.hasPrefix(".") && !id.hasSuffix(".") && !id.contains("..") }

    var body: some View {
        MyPage(title: "시크릿 미션", inset: 16, background: .ftFill, width: 560) {
            if let st = status, st.eligible, st.completed {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) { FTIcon("ms-IcLock", 14, .white); Text("시크릿 미션").ft(13, .bold, .white) }
                        .padding(.horizontal, 10).frame(height: 26).background(Color.ftBlue, in: Capsule())
                    (Text("인스타 스토리에\n") + Text("프리티풀").foregroundStyle(Color.ftBlue) + Text("을 태그해 주세요")).font(.ft(26, .bold)).tracking(-0.5).lineSpacing(5).foregroundStyle(Color.ftInk).padding(.top, 14)
                    Text("추첨으로 \(Self.prize)를 드려요").ft(16, .regular, .ftSub).padding(.top, 8)
                }
                .myTitleIn()
            }
        } content: {
            VStack(spacing: 12) {
                if let st = status {
                    if st.eligible, st.completed {
                        how.mySlide(0)
                        entry(st).mySlide(1)
                        MyNotes(lines: ["5,000원 미션을 모두 마친 회원만 응모할 수 있어요. 한 계정에 한 번 응모할 수 있어요.",
                                        "스토리는 공개 계정으로 올리고, 추첨 때까지 계정을 공개로 두어야 확인할 수 있어요.",
                                        "당첨자는 추첨으로 정하고, 알림으로 알려드려요. 받으실 곳은 따로 연락드려요.",
                                        "경품은 \(Self.prize)예요. 구성은 사정에 따라 비슷한 값어치로 바뀔 수 있어요.",
                                        "스토리에서 태그를 찾을 수 없거나 다른 사람의 아이디로 응모하면 반려될 수 있어요."], size: 13)
                            .padding(20).background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous)).mySlide(2)
                    } else {
                        VStack(spacing: 20) {
                            Text("5,000원 미션을 모두 마치면\n시크릿 미션이 열려요.").ft(16, .regular, .ftInk3, lh: 1.5).multilineTextAlignment(.center)
                            FTButton("미션 하러 가기") { nav.replace("/my/mission") }
                        }
                        .padding(.horizontal, 20).padding(.vertical, 40)
                        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    }
                } else if let failed { FTErrorView(message: failed) { Task { await load() } }.frame(minHeight: 400).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
                else { ForEach([230, 260], id: \.self) { Color.white.frame(height: CGFloat($0)).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }.opacity(0.8) }
            }
        }
        .task { if status == nil { await load() } }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("참여 방법").ft(18, .bold, .ftInk)
            step("ms-IcCamera", "인스타그램 스토리를 올려요", "프리티풀 화면이나 결혼 준비 사진 무엇이든 좋아요")
            VStack(alignment: .leading, spacing: 8) {
                step("ms-IcInstagram", "스토리에 @\(Self.account) 을 태그해요", "공개 계정으로 올려야 확인할 수 있어요")
                Button {
                    UIPasteboard.general.string = "@\(Self.account)"
                    FTHaptic.success()
                    withAnimation(.ftOut(0.2)) { copied = true }
                    Task { try? await Task.sleep(for: .seconds(1.6)); withAnimation { copied = false } }
                } label: {
                    Text(copied ? "복사됨" : "@\(Self.account) 복사").ft(14, .semibold, copied ? .ftBlue : .ftInk2).contentTransition(.opacity)
                        .padding(.horizontal, 12).frame(height: 34).ftButtonGlass(copied ? Color.ftBlueSoft : .ftFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(FTPress())
                .padding(.leading, 52)
            }
            step("ms-IcGift", "아래에 내 인스타 아이디를 적고 응모해요", "운영팀이 스토리를 확인하고 추첨해요")
        }
        .padding(.horizontal, 20).padding(.vertical, 22)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
    private func step(_ icon: String, _ title: String, _ desc: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            FTIcon(icon, 22, .ftBlue).frame(width: 40, height: 40).background(Color.ftBlueSoft, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).ft(16, .semibold, .ftInk, lh: 1.4).fixedSize(horizontal: false, vertical: true)
                Text(desc).ft(14, .regular, .ftHint, lh: 1.4).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 1)
        }
    }

    private func entry(_ st: FTMissionStatus) -> some View {
        let rejected = st.secretEntry == "rejected"
        return VStack(alignment: .leading, spacing: 16) {
            Text(rejected ? "다시 응모하기" : "응모하기").ft(18, .bold, .ftInk)
            if rejected {
                VStack(alignment: .leading, spacing: 2) {
                    Text("다시 응모해 주세요").ft(15, .bold, .ftRed)
                    Text(st.raw.secret.entry.adminNote.text ?? "스토리에서 @\(Self.account) 태그를 찾지 못했어요.").ft(15, .regular, .ftInk3, lh: 1.45)
                }
                .padding(.horizontal, 18).padding(.vertical, 16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color(ft: 0xFFF4F4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            FTField("내 인스타그램 아이디", "@instagram_id", text: $text, keyboard: .asciiCapable, error: !text.isEmpty && !valid ? "영문 · 숫자 · 마침표(.) · 밑줄(_)로 된 아이디를 적어 주세요" : nil, limit: 80)
            MyCheck(on: $agreed) { Text("응모 확인과 당첨 안내를 위해 인스타그램 아이디를 모으고, 이벤트가 끝나면 지우는 데 동의해요(필수)").ft(14, .regular, .ftInk3, lh: 1.4) }
            FTButton("응모하기", loading: busy, enabled: valid && agreed) { Task { await submit() } }
        }
        .padding(.horizontal, 20).padding(.vertical, 22)
        .background(.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    private func load() async {
        failed = nil
        do {
            let st = FTMissionStatus(try await FTAPI.get("/mission/welcome", fresh: true))
            if let entry = st.secretEntry, entry != "rejected" { nav.replace("/my/mission/secret/done"); return }
            text = st.raw.secret.entry.instagramId.text ?? text
            status = st
        } catch { if let m = error.ftMessage { failed = m } }
    }
    private func submit() async {
        guard valid, agreed, !busy else { return }
        ftHideKeyboard()
        busy = true
        defer { busy = false }
        do {
            try await FTAPI.post("/mission/welcome/secret", ["instagramId": id])
            nav.replace("/my/mission/secret/done")
        } catch { if let m = error.ftMessage { FTHaptic.error(); FTToast.show(m, error: true) } }
    }
}

/// 응모 완료
struct MySecretDoneScreen: View {
    @Environment(\.ftNav) private var nav
    @State private var entry: J?
    @State private var up = false

    var body: some View {
        VStack(spacing: 0) {
            if let entry {
                let won = entry.status.str == "won"
                Spacer(minLength: 24)
                MyDoneMark(size: 88)
                Group {
                    Text(won ? "당첨됐어요!" : "응모 완료!").ft(26, .bold, .ftInk, lh: 1.35, ls: -0.5).padding(.top, 26)
                    Text(won ? "\(MySecretScreen.prize)를 보내드릴게요.\n받으실 곳은 따로 연락드려요." : "\(MySecretScreen.prize) 추첨 결과는\n알림으로 알려드릴게요.")
                        .ft(16, .regular, .ftSub, lh: 1.5).multilineTextAlignment(.center).padding(.top, 10)
                    VStack(spacing: 8) {
                        info("인스타그램", "@\(entry.instagramId.str)")
                        info("응모한 날", FTDate.text(entry.createdAt.date, "M월 d일"))
                        info("경품", MySecretScreen.prize)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 16)
                    .frame(maxWidth: 360)
                    .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .padding(.top, 28)
                }
                .opacity(up ? 1 : 0).offset(y: up ? 0 : 16).animation(.ftOut(0.6).delay(0.24), value: up)
                Spacer(minLength: 24)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, 24)
        .background(Color.white.ignoresSafeArea())
        .ftBottomBar { FTButton("확인") { nav.replace("/my/mission") } }
        .ftBar("응모 완료", style: .hidden, hidesBack: true)
        .task {
            guard entry == nil else { return }
            guard let j = try? await FTAPI.get("/mission/welcome", fresh: true) else { nav.replace("/my/mission"); return }
            let e = j.secret.entry
            guard e.isObject, e.status.str != "rejected" else { nav.replace("/my/mission/secret"); return }
            entry = e
            up = true
            FTHaptic.success()
        }
    }
    private func info(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(label).ft(15, .regular, .ftHint)
            Spacer(minLength: 12)
            Text(value).ft(15, .semibold, .ftInk2).multilineTextAlignment(.trailing)
        }
    }
}

/// 파란 원이 톡 커지고 체크가 그려지며 물결이 두 번
struct MyDoneMark: View {
    var size: CGFloat = 88
    @State private var on = false
    @State private var wave = false
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        ZStack {
            Circle().stroke(Color.ftBlue, lineWidth: 2).scaleEffect(wave ? 1.7 : 1).opacity(on && !still ? (wave ? 0 : 0.5) : 0)
            Circle().fill(Color.ftBlue).scaleEffect(on || still ? 1 : 0.01)
            Path { p in
                p.move(to: CGPoint(x: size * 28 / 88, y: size * 45 / 88)); p.addLine(to: CGPoint(x: size * 39 / 88, y: size * 56 / 88)); p.addLine(to: CGPoint(x: size * 61 / 88, y: size * 33 / 88))
            }
            .trim(from: 0, to: on || still ? 1 : 0)
            .stroke(.white, style: StrokeStyle(lineWidth: size * 6 / 88, lineCap: .round, lineJoin: .round))
            .animation(.timingCurve(0.65, 0, 0.35, 1, duration: 0.42).delay(0.32), value: on)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.6)) { on = true }
            withAnimation(.ftOut(1.5).delay(0.35).repeatCount(2, autoreverses: false)) { wave = true }
        }
        .accessibilityHidden(true)
    }
}
