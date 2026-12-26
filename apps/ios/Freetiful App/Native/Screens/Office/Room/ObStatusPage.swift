import SwiftUI

/// 회사 판 · 회사 현황 — 요약 · 숫자 · 풀어야 할 것 · 영역 · 이사진 · 최근 사실
struct ObStatusPage: View {
    let store: ObStore
    let board: ObBoard

    var body: some View {
        let o = board.overview
        if o.summary.isEmpty, board.people.isEmpty {
            ObBlank("아직 정리된 현황이 없어요 — 아래 '푸리링으로 정리'를 눌러 주세요")
        } else {
            if !o.summary.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ObHead(o.asOf.isEmpty ? "회사 현황" : "회사 현황 · \(o.asOf) 기준")
                    Text(o.summary).ft(14.5, .regular, .ftInk, lh: 1.65).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18).padding(.vertical, 16).obCard()
            }
            if !o.metrics.isEmpty { metrics(o) }
            if !o.issues.isEmpty { bullets("지금 풀어야 할 것", o.issues) }
            // 한 LazyVStack 안에서는 다른 칸(타임라인)의 번호표와도 겹치면 안 된다
            ForEach(Array(zip(o.sections.indices.map { "section-\($0)" }, o.sections)), id: \.0) { _, s in
                VStack(alignment: .leading, spacing: 6) {
                    Text(s.title).ft(15, .bold, .ftInk, ls: -0.3)
                    Text(s.body).ft(14, .regular, .ftInk, lh: 1.65).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 18).padding(.vertical, 14).obCard()
            }
            if !board.people.isEmpty {
                Text("이사진").ft(14, .bold, .ftInk, ls: -0.2).frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
                ForEach(board.people) { p in
                    person(p).obRow(first: p.id == board.people.first?.id, last: p.id == board.people.last?.id, inset: 16)
                }
            }
            if !o.notes.isEmpty { bullets("최근 푸리링이 더한 사실", o.notes) }
        }
    }

    private func bullets(_ title: String, _ list: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ObHead(title)
            VStack(alignment: .leading, spacing: 6) { ForEach(Array(list.enumerated()), id: \.offset) { ObBullet($0.element) } }
        }
        .padding(.horizontal, 18).padding(.vertical, 14).obCard()
    }

    private func metrics(_ o: ObOverview) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ObHead("숫자로 보기")
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(Array(stride(from: 0, to: o.metrics.count, by: 2)), id: \.self) { i in
                    GridRow(alignment: .top) {
                        ObTile(name: o.metrics[i].name, value: o.metrics[i].value, note: o.metrics[i].note)
                        if i + 1 < o.metrics.count { ObTile(name: o.metrics[i + 1].name, value: o.metrics[i + 1].value, note: o.metrics[i + 1].note) } else { Color.clear.gridCellUnsizedAxes(.vertical) }
                    }
                }
            }
        }
        .padding(.horizontal, 18).padding(.vertical, 14).obCard()
    }

    private func person(_ p: ObPerson) -> some View {
        let n = store.openCount[p.key] ?? 0
        return Button {
            FTHaptic.select()
            withAnimation(.ftOut(0.3)) { store.pick(p.key); store.page = .todo }
        } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        if let role = p.role { ObTag(role) }
                        Text(p.name.ofNil ?? store.name(of: p.key)).ft(15, .semibold, .ftInk, ls: -0.3)
                        if n > 0 { Text("열린 일 \(n)").ft(12, .bold, ObStatus.requested.tone, ls: -0.2) }
                    }
                    if !p.title.isEmpty { Text(p.title).ft(12.5, .regular, .ftHint) }
                    if !p.summary.isEmpty { Text(p.summary).ft(13, .regular, .ftHint, lh: 1.45).lineLimit(2).multilineTextAlignment(.leading) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                OfIcon("arrowRight", 16, .ftMute).padding(.top, 2)
            }
            .padding(.horizontal, 16).padding(.vertical, 13)
        }
        .buttonStyle(FTRowPress())
    }
}

/// 숫자 칸 — 이름 · 값 · 덧글
struct ObTile: View {
    let name: String
    let value: String
    var note = ""
    var size: CGFloat = 16
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(name).ft(12, .semibold, .ftHint)
            Text(value).ft(size, .bold, .ftInk, lh: 1.3, ls: -0.4)
            if !note.isEmpty { Text(note).ft(11.5, .regular, .ftHint, lh: 1.4) }
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.horizontal, 12).padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color.ftFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// 회사 판 · 타임라인 — 달별 최근 먼저. 달 이름은 밀 때 위에 붙어 있다
struct ObTimelinePage: View {
    let months: [ObMonth]
    var body: some View {
        if months.isEmpty { ObBlank("아직 정리된 타임라인이 없어요") }
        ForEach(months) { m in
            Section {
                ForEach(m.events) { e in event(e) }
            } header: {
                HStack(spacing: 5) {
                    Text(m.title).ft(15, .bold, .ftInk, ls: -0.3)
                    Text("\(m.events.count)").ft(13, .semibold, .ftHint, ls: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20).padding(.top, 14).padding(.bottom, 6)
                .background(Color.ftFill)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            }
        }
    }
    private func event(_ e: ObEvent) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(ObDay.short(e.date)).ft(12.5, .semibold, .ftHint, ls: 0).frame(width: 34, alignment: .leading)
            VStack(alignment: .leading, spacing: 3) {
                Text(e.title).ft(15, .semibold, .ftInk, lh: 1.4, ls: -0.3)
                if !e.detail.isEmpty { Text(e.detail).ft(13.5, .regular, .ftInk3, lh: 1.5) }
                if !e.people.isEmpty { Text(e.people).ft(12, .regular, .ftHint) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 40).padding(.trailing, 16).padding(.vertical, 9)
        .background(alignment: .topLeading) {
            ZStack(alignment: .top) {
                Color(ft: 0xD1D6DB).frame(width: 1.5)
                Circle().fill(e.tone).frame(width: 9, height: 9).padding(3).background(Color.ftFill, in: Circle()).padding(.top, 12)
            }
            .frame(width: 15).padding(.leading, 18.25)
        }
        .accessibilityElement(children: .combine)
    }
}
