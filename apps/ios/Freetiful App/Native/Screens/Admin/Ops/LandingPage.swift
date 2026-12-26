import SwiftUI

/// 퀵매칭 · 웨딩MC · 비즈MC 유입 — 숫자 → 달력 → 유입 경로 → 광고 효율 → 유입 상세 → 방문 기록(펼친 듀오는 오른쪽).
/// 달력의 날짜를 누르면 숫자 · 유입 경로 · 방문 기록이 그날 기준으로 바뀐다
struct LandingPage: View {
    @State private var model: LandingModel
    @State private var spending = false
    @Environment(\.adWide) private var wide
    @Environment(\.adTop) private var top
    @Environment(\.ftNav) private var nav

    init(_ page: OpsLanding, _ open: AdOpen) { _model = State(initialValue: LandingModel(page, open)) }

    var body: some View {
        Group { if AdLook.desk { LandingDesk(model: model, leave: leave) } else { phone } }
            .task { await model.loadNow() }
            .task(id: model.month) { await model.loadMonth() }
            .task(id: model.range) { await model.loadSpan() }
    }
    private var phone: some View {
        HStack(spacing: 0) {
            main
            if wide {
                ScrollView { VisitLog(model: model, all: true).padding(.trailing, FT.gutter).padding(.top, 18).padding(.bottom, 28) }.frame(width: 356)
            }
        }
        .adTopBar { filters }
        .adBottomBar { if model.dirty { saveBar.transition(.move(edge: .bottom).combined(with: .opacity)) } }
        .animation(.ftSpring, value: model.dirty)
        .adBar("페이지별 유입 분석", onBack: leave)
        .ftSheet(isPresented: $spending) { SpendSheet(model: model) }
    }

    private var filters: some View {
        AdFilterBar {
            AdMonthChip($model.month)
            OpsRangeChip(range: Binding(get: { model.range }, set: { model.pick($0) }), presets: LandingModel.presets, base: OpsRange.d30, note: "유입 상세와 방문 기록이 이 기간을 따라요.")
            Button { spending = true } label: { AdChipLabel(text: "\(model.cur.no)월 하루 광고비", on: model.dirty) }.buttonStyle(.plain)
        }
    }

    private var main: some View {
        ScrollViewReader { reader in
            ScrollView {
                VStack(spacing: 12) {
                    Color.clear.frame(height: 0).id("위")
                    if !model.errors.isEmpty { OpsRetry(what: "유입 기록을") { await model.reload() } }
                    AdCard { LandingNumbers(model: model) }
                    LandingCalendar(model: model)
                    sources
                    LandingAds(model: model) { spending = true }
                    LandingDetail(model: model)
                    if !wide { VisitLog(model: model) }
                }
                .padding(.horizontal, FT.gutter).padding(.top, 6).padding(.bottom, 28)
            }
            .ftRefresh { await model.reload() }
            .onChange(of: top) { _, _ in withAnimation(.ftSlide()) { reader.scrollTo("위", anchor: .top) } }
        }
    }

    @ViewBuilder private var sources: some View {
        let day = SourceCard(title: "\(model.dayName) 유입 경로", rows: model.day?.bySource, conv: model.page.conv, empty: "\(model.dayName) 방문이 아직 없어요")
        let month = SourceCard(title: "\(model.cur.no)월 유입 경로", rows: model.data?.exact.bySource, conv: model.page.conv, empty: "\(model.cur.no)월에는 방문이 없어요")
        if wide { HStack(alignment: .top, spacing: 12) { day; month } } else { day; month }
    }

    /// 고친 광고비가 아직 저장 전일 때
    private var saveBar: some View {
        HStack(spacing: 8) {
            Text("\(model.cur.no)월 하루 광고비").ft(15, .semibold, .ftInk).padding(.leading, 10)
            Spacer(minLength: 4)
            Button { withAnimation(.ftSpring) { model.undoSpend() } } label: { Text("되돌리기").ft(15, .semibold, .ftInk3).padding(.horizontal, 12).frame(height: 40).contentShape(Capsule()) }.buttonStyle(FTPress())
            Button { Task { await model.save() } } label: {
                Text("저장하기").ft(15, .semibold, .white).opacity(model.saving ? 0 : 1).overlay { if model.saving { ProgressView().tint(.white) } }
                    .padding(.horizontal, 16).frame(height: 40).background(Color.ftBlue, in: Capsule())
            }
            .buttonStyle(FTPress())
        }
        .disabled(model.saving)
        .padding(8).ftGlass(Capsule(), interactive: true).padding(.horizontal, FT.gutter).padding(.bottom, 8).frame(maxWidth: 520)
    }

    private func leave() -> Bool {
        guard model.dirty else { return true }
        Task { if await FTDialog.ask("저장하지 않고 나갈까요?", "바꾼 내용이 사라져요.", ok: "나가기", cancel: "계속 고치기") { nav.pop() } }
        return false
    }
}

// MARK: - 숫자 여섯

private struct LandingNumbers: View {
    let model: LandingModel
    var body: some View {
        let conv = model.page.conv, no = model.cur.no, day = model.day, data = model.data, ad = model.total
        VStack(alignment: .leading, spacing: 14) {
            AdStats([
                AdStat("\(model.dayName) 방문", day?.visits, unit: "회", sub: model.picked == nil ? model.now.map { "어제 \($0.yesterday.visits.comma)회" } : nil, help: "같은 기기가 한 번 들어오면 1회예요."),
                AdStat("\(model.dayName) \(conv)", day?.conversions, unit: "건", sub: "전환율 \(day?.cvr ?? "—")", help: "신청서를 끝까지 보낸 건이에요.", tone: AdTone.green.fg),
                AdStat("\(no)월 방문", data?.exact.visits, unit: "회", sub: data.map { "지난달 같은 기간 \($0.before.visits.comma)회" }),
                AdStat("\(no)월 \(conv)", data?.exact.conversions, unit: "건", sub: "전환율 \(data?.exact.cvr ?? "—")", tone: AdTone.green.fg),
                AdStat("\(no)월 광고비", data == nil ? nil : ad.spend, unit: "원", sub: ad.daily > 0 ? "하루 \(AdText.won(ad.daily)) × \(model.spendDays)일" : "하루 광고비를 넣어 주세요"),
                AdStat("\(conv) 1건당", data == nil ? nil : ad.perConversion.map { Int($0.rounded()) }, unit: "원", sub: ad.perVisit.map { "방문 1회당 \(OpsText.won($0))" }, help: "광고 채널로 들어온 신청 1건에 든 광고비예요.", tone: .ftBlueDeep),
            ])
            if model.picked != nil { FTPill(title: "오늘로 돌아가기") { withAnimation(.ftSpring) { model.backToToday() } } }
        }
    }
}

// MARK: - 하루 광고비

private struct SpendSheet: View {
    let model: LandingModel
    @Environment(\.ftDismissSheet) private var close
    var body: some View {
        let ad = model.total
        FTSheet("\(model.cur.no)월 하루 광고비", desc: "채널마다 하루에 쓰는 돈이에요. 메타는 인스타그램 · 페이스북 · 스레드를 합친 값이에요.") {
            VStack(alignment: .leading, spacing: 18) {
                AdStats([
                    AdStat("\(model.cur.no)월 광고비", ad.spend, unit: "원", sub: ad.daily > 0 ? "하루 \(AdText.won(ad.daily)) × \(model.spendDays)일" : nil),
                    AdStat("\(model.page.conv) 1건당", ad.perConversion.map { Int($0.rounded()) }, unit: "원", sub: ad.perVisit.map { "방문 1회당 \(OpsText.won($0))" }, tone: .ftBlueDeep),
                ], columns: 2)
                .padding(16).background(Color.ftFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                ForEach(OpsChannel.all) { c in
                    HStack(spacing: 10) {
                        OpsSourceIcon(key: c.id)
                        Text(c.name).ft(16, .semibold, .ftInk2).frame(width: 62, alignment: .leading)
                        FTField(nil, "0", text: Binding(get: { model.daily(c.id) > 0 ? model.daily(c.id).comma : "" }, set: { model.setDaily(c.id, Int($0.filter(\.isNumber).prefix(9)) ?? 0) }), keyboard: .numberPad)
                            .accessibilityLabel(c.name)
                        Text("원").ft(16, .medium, .ftSub)
                    }
                }
            }
        } footer: {
            HStack(spacing: FT.buttonGap) {
                FTButton("되돌리기", .secondary, enabled: model.dirty && !model.saving) { model.undoSpend() }
                FTButton("저장하기", loading: model.saving, enabled: model.dirty) { Task { if await model.save() { close() } } }
            }
        }
    }
}
