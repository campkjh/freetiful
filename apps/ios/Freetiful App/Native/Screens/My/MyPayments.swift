import SwiftUI

// 구매 내역 · 결제/환불 내역 — 사진 색 카드(웹 _components/PaymentToneCard)

/// 결제 한 건 카드 — 사진 16:9 를 카드 색으로 녹이고 그 위에 이름 · 정보 · 금액
struct MyPaymentCard: View {
    struct Line: Identifiable {
        let label: String
        let value: String
        var danger = false
        var id: String { label }
    }
    let photo: String?
    let name: String
    let badge: String
    var date: String
    var meta: [String] = []
    let lines: [Line]
    var phone: String?
    /// 사진이 없는 사람의 얼굴 그림을 정하는 값
    var seed: String?
    /// 누르면 갈 곳(없으면 안 눌린다)
    var path: String?
    let zoom: String

    @Environment(\.ftNav) private var nav

    var body: some View {
        FTToned(photo, .portrait) { tone, learn in
            Button { if let path { FTHaptic.tap(); nav.push(path, zoom: zoom) } } label: { card(tone, learn) }
                .buttonStyle(FTPress(scale: path == nil ? 1 : 0.985))
                .allowsHitTesting(path != nil || phone != nil)
        }
        .ftZoomSource(zoom, radius: 20)
    }

    private func card(_ tone: FTTone, _ learn: @escaping (UIImage) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo {
                Color.clear.aspectRatio(16 / 9, contentMode: .fit)
                    .overlay { FTImage(photo, side: 420, anchor: UnitPoint(x: 0.5, y: 0.24), onLoad: learn) }
                    .clipped()
                    .mask(FTFade(solid: 0.5, mid: 0.78))
                    .overlay(alignment: .topLeading) { FTPhotoBadge(text: badge).padding(10) }
            }
            VStack(alignment: .leading, spacing: 0) {
                if photo == nil {
                    HStack(spacing: 12) {
                        FTAvatar(nil, seed: seed ?? name, size: 44)
                        about(tone)
                        Spacer(minLength: 0)
                        Text(badge).ft(12, .semibold, .ftInk3).fixedSize().padding(.horizontal, 8).padding(.vertical, 4).background(.white.opacity(0.8), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                } else { about(tone) }
                VStack(spacing: 4) {
                    ForEach(lines) { line in
                        HStack {
                            Text(line.label).ft(13, .regular, line.danger ? .ftRed : .ftInk3)
                            Spacer(minLength: 12)
                            Text(line.value).ft(16, .bold, line.danger ? .ftRed : .ftInk, ls: -0.3).monospacedDigit()
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .padding(.top, 12)
                if let phone {
                    Button { FTHaptic.tap(); nav.open("tel:\(phone)") } label: {
                        Text("\(FTPhone.pretty(phone)) 전화하기").ft(15, .bold, .ftBlue)
                            .frame(maxWidth: .infinity).frame(height: 44)
                            .ftButtonGlass(.white.opacity(0.7), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(FTPress())
                    .padding(.top, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 16)
            .padding(.top, photo == nil ? 16 : -16)
        }
        .background(tone.bgColor)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(tone.lineColor, lineWidth: 1))
    }

    private func about(_ tone: FTTone) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).ft(17, .bold, .ftInk, lh: 1.4, ls: -0.4).lineLimit(1)
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    FTIcon("ic-Calendar", 13, tone.subColor)
                    Text(date).font(.ft(13)).tracking(-0.2)
                }
                .fixedSize()
                ForEach(Array(meta.enumerated()), id: \.offset) { _, text in
                    Rectangle().fill(tone.subColor.opacity(0.35)).frame(width: 1, height: 10)
                    Text(text).font(.ft(13)).tracking(-0.2).lineLimit(1)
                }
            }
            .foregroundStyle(tone.subColor)
        }
    }
}

struct MyPaymentSkeleton: View {
    var body: some View {
        ForEach(0..<2, id: \.self) { _ in
            VStack(alignment: .leading, spacing: 0) {
                FTShimmer().aspectRatio(16 / 9, contentMode: .fit)
                VStack(alignment: .leading, spacing: 0) {
                    FTSkeleton(120, 18, radius: 6)
                    FTSkeleton(180, 13, radius: 5).padding(.top, 9)
                    FTSkeleton(nil, 42, radius: 12).padding(.top, 13)
                }
                .padding(16)
            }
            .background(Color(ft: 0xF7F8FA), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }
}

/// 카드 목록 틀 — 좁으면 한 줄, 넓으면 두 줄
private struct MyPaymentList<ID: Hashable, Cards: View>: View {
    let title: String
    let options: [MyTitleMenu<ID>.Option]
    @Binding var filter: ID
    let empty: (title: String, message: String)?
    let loading: Bool
    let error: String?
    let reload: () async -> Void
    @ViewBuilder let cards: () -> Cards

    var body: some View {
        MyPage(title: title, inset: 20, width: 1040, refresh: reload) {
            MyTitleMenu(options: options, selection: $filter)
        } content: {
            Group {
                if let empty { MyEmpty(title: empty.title, message: empty.message) }
                else if let error { FTErrorView(message: error) { Task { await reload() } }.frame(minHeight: 360) }
                else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: 12)], spacing: 12) {
                        if loading { MyPaymentSkeleton() } else { cards() }
                    }
                }
            }
            .animation(.ftOut(0.3), value: filter)
        }
    }
}

// MARK: - 구매 내역

struct MyPurchasesScreen: View {
    enum Status: String, CaseIterable { case all, paid, upcoming, completed, refunded
        var label: String { switch self { case .all: "전체"; case .paid: "결제완료"; case .upcoming: "행사 예정"; case .completed: "행사 완료"; case .refunded: "환불됨" } }
        var icon: String { switch self { case .all: "icon-toss-list"; case .paid: "icon-toss-pay-card"; case .upcoming: "icon-toss-calendar-check"; case .completed: "icon-toss-check-circle"; case .refunded: "icon-toss-coin" } }
    }
    struct Item: Identifiable {
        let id: String, pro: String?, name: String, service: String, amount: Int, date: Date?, status: Status, photo: String?
        init?(_ p: J) {
            guard ["completed", "escrowed", "settled", "refunded"].contains(p.status.str) else { return nil }
            let q = p.quotations.isArray ? p.quotations[0] : p.quotation
            id = p.id.str
            pro = p.pro.id.text ?? p.proProfileId.text ?? q.proProfile.id.text
            name = p.pro["name"].text ?? q.proProfile.user["name"].text ?? ""
            service = p.description.text ?? q.title.text ?? "결제"
            amount = p.amount.int
            date = q.eventDate.date ?? p.createdAt.date
            photo = p.pro.image.text ?? q.proProfile.images[0].imageUrl.text ?? q.proProfile.user.profileImageUrl.text
            switch p.status.str {
            case "refunded": status = .refunded
            case "completed": status = (date ?? .distantPast) < Date() ? .completed : .upcoming
            default: status = .paid
            }
        }
    }

    @State private var data = FTResource<[Item]>("my.purchases", user: true, fetch: { try await FTAPI.get("/payment", ["limit": 50]) }, map: { $0.rows.compactMap(Item.init) })
    @State private var filter = Status.all

    var body: some View {
        let all = data.value ?? []
        let list = filter == .all ? all : all.filter { $0.status == filter }
        MyPaymentList(
            title: "구매 내역",
            options: Status.allCases.map { s in
                .init(id: s, label: s.label, title: s == .all ? "구매 내역" : "\(s.label) 내역", icon: s.icon, count: s == .all ? all.count : all.filter { $0.status == s }.count)
            },
            filter: $filter,
            empty: data.value != nil && list.isEmpty ? (filter == .all ? "구매 내역이 없습니다" : "\(filter.label) 내역이 없어요", "사회자를 섭외하면 이곳에서 확인할 수 있어요.") : nil,
            loading: data.showsSkeleton, error: data.value == nil ? data.error : nil, reload: { await data.load(force: true) }
        ) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                MyPaymentCard(photo: p.photo, name: p.name.isEmpty ? p.service : "\(p.name) 사회자", badge: p.status.label, date: FTDate.text(p.date, "yyyy.MM.dd (E)"), meta: [p.service],
                              lines: [.init(label: "결제금액", value: p.amount.won)], path: p.pro.map { "/pros/\($0)" }, zoom: "buy-\(p.id)")
                    .mySlide(i, from: 0.16)
            }
        }
        .task { await data.load() }
    }
}

// MARK: - 결제/환불 내역(사회자는 받은 결제)

struct MyPaymentsScreen: View {
    enum Group: String { case all, paid, waiting, refunded
        var label: String { switch self { case .all: "전체"; case .paid: "결제완료"; case .waiting: "결제대기"; case .refunded: "환불" } }
        var icon: String { switch self { case .all: "icon-toss-list"; case .paid: "icon-toss-pay-card"; case .waiting: "icon-toss-clock"; case .refunded: "icon-toss-coin" } }
    }
    struct Item: Identifiable {
        let id: String, pro: String?, name: String, title: String, phone: String?, amount: Int, refund: Int, date: Date?, method: String, photo: String?, label: String, group: Group?
    }
    struct Page { let pro: Bool; let items: [Item] }

    static func page(_ j: J) -> Page {
        let isPro = j.viewerRole.str == "pro"
        // 같은 견적에 결제하기를 여러 번 누른 것은 하나로 — 끝난 결제가 이긴다
        func rank(_ s: String) -> Int { s == "completed" ? 4 : s == "refunded" ? 3 : s == "escrowed" ? 2 : 1 }
        var best: [String: J] = [:]
        var rest: [J] = []
        for p in j.rows {
            let q = p.quotations.isArray ? p.quotations[0] : p.quotation
            guard let quote = p.quotationId.text ?? q.id.text else { rest.append(p); continue }
            if let now = best[quote], rank(now.status.str) >= rank(p.status.str) { continue }
            best[quote] = p
        }
        let merged = (Array(best.values) + rest).sorted { ($0.createdAt.date ?? .distantPast) > ($1.createdAt.date ?? .distantPast) }
        return Page(pro: isPro, items: merged.map { p in
            let q = p.quotations.isArray ? p.quotations[0] : p.quotation
            let state: (String, Group?) = switch p.status.str {
            case "completed", "escrowed": ("결제완료", .paid)
            case "settled": (isPro ? "정산완료" : "결제완료", .paid)
            case "refunded": ("환불완료", .refunded)
            case "waiting_for_deposit": ("입금대기", .waiting)
            case "failed": ("결제실패", nil)
            default: ("결제대기", .waiting)
            }
            return Item(id: p.id.str, pro: isPro ? nil : p.pro.id.text ?? p.proProfileId.text ?? q.proProfile.id.text,
                        name: isPro ? p.customer["name"].text ?? "고객" : p.pro["name"].text ?? q.proProfile.user["name"].text ?? "",
                        title: p.description.text ?? q.title.text ?? "결제", phone: isPro ? p.customerPhone.text : nil, amount: p.amount.int, refund: p.refundAmount.int,
                        date: p.createdAt.date, method: p.method.str,
                        photo: isPro ? p.customer.profileImageUrl.text : p.pro.image.text ?? q.proProfile.images[0].imageUrl.text ?? q.proProfile.user.profileImageUrl.text,
                        label: state.0, group: state.1)
        })
    }

    @State private var data = FTResource<Page>("my.payments", user: true, fetch: { try await FTAPI.get("/payment", ["limit": 50]) }, map: MyPaymentsScreen.page)
    @State private var filter = Group.all

    var body: some View {
        let isPro = data.value?.pro ?? (FTSession.shared.user?.isPro == true)
        let all = data.value?.items ?? []
        let list = filter == .all ? all : all.filter { $0.group == filter }
        let title = isPro ? "고객 결제 내역" : "결제/환불 내역"
        let groups: [Group] = isPro ? [.all, .paid, .refunded] : [.all, .paid, .waiting, .refunded]
        MyPaymentList(
            title: title,
            options: groups.map { g in .init(id: g, label: g.label, title: g == .all ? title : "\(g.label) 내역", icon: g.icon, count: g == .all ? all.count : all.filter { $0.group == g }.count) },
            filter: $filter,
            empty: data.value != nil && list.isEmpty ? (filter == .all ? "결제 내역이 없습니다" : "\(filter.label) 내역이 없어요", "결제가 완료되면 이곳에서 확인할 수 있어요.") : nil,
            loading: data.showsSkeleton, error: data.value == nil ? data.error : nil, reload: { await data.load(force: true) }
        ) {
            ForEach(Array(list.enumerated()), id: \.element.id) { i, p in
                MyPaymentCard(photo: p.photo, name: isPro ? "고객 \(p.name)" : p.name.isEmpty ? p.title : "\(p.name) 사회자", badge: p.label, date: FTDate.text(p.date, "yyyy.MM.dd"),
                              meta: [p.method, p.title].filter { !$0.isEmpty },
                              lines: [.init(label: isPro ? "고객 결제금액" : "결제금액", value: p.amount.won)] + (p.refund > 0 ? [.init(label: "환불금액", value: p.refund.won, danger: true)] : []),
                              phone: p.phone, path: p.pro.map { "/pros/\($0)" }, zoom: "pay-\(p.id)")
                    .mySlide(i, from: 0.16)
            }
        }
        .task { await data.load() }
    }
}
