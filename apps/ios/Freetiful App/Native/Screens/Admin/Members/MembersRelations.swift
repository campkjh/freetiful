import SwiftUI

/// 이어진 기록 — 채팅방 · 견적 · 결제 · 매칭 · 리뷰 · 알림 · 정산(회원 상세와 사회자 편집이 같이 쓴다).
/// 상태는 그 자리에서 바꾸고(되돌리기), 지우기는 꼭 묻는다
struct MbRelations: View {
    enum Side { case user, pro }
    let relations: J
    let side: Side
    let reload: () async -> Void
    @Environment(\.ftNav) private var nav
    @State private var tab = ""
    @State private var busy = ""
    @State private var all = false

    private var kinds: [Kind] { Kind.list.filter { relations[$0.key].isArray } }
    private var kind: Kind? { kinds.first { $0.key == tab } ?? kinds.first { relations.mbCount($0.key) > 0 } ?? kinds.first }

    var body: some View {
        if let kind {
            let items = relations[kind.key].arr
            VStack(alignment: .leading, spacing: 10) {
                FTChipRow(items: kinds.map { (id: $0.key, title: "\($0.label) \(relations.mbCount($0.key).comma)") },
                          selection: Binding(get: { kind.key }, set: { tab = $0; all = false }), inset: 22)
                    .padding(.horizontal, -22)
                VStack(spacing: 0) {
                    if items.isEmpty { FTEmpty("\(kind.label) 기록이 없어요", paper: 64).frame(maxWidth: .infinity, minHeight: 120) }
                    ForEach(Array((all ? items : Array(items.prefix(12))).enumerated()), id: \.element.id.str) { i, it in
                        if i > 0 { Rectangle().fill(Color.ftFill).frame(height: 1) }
                        line(it, kind)
                    }
                    if !all, items.count > 12 {
                        Button { withAnimation(.ftSpring) { all = true } } label: {
                            Text("\((items.count - 12).comma)개 더 보기").ft(14, .semibold, .ftSub).frame(maxWidth: .infinity).frame(height: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress())
                    }
                }
                .id(kind.key).transition(.opacity)
            }
            .animation(.easeOut(duration: 0.2), value: kind.key)
        } else { FTEmpty("이어진 기록이 없어요", paper: 64).frame(maxWidth: .infinity, minHeight: 120) }
    }

    private func line(_ it: J, _ kind: Kind) -> some View {
        let id = it.id.str, status = it.status.str
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(kind.title(it, side)).ft(15, .semibold, .ftInk).lineLimit(1)
                    if kind.key == "notifications", !it.isRead.bool { AdTag("안 읽음", .blue) }
                }
                Text(kind.sub(it)).ft(13, .medium, .ftSub, lh: 1.45).lineLimit(2)
            }
            Spacer(minLength: 4)
            if kind.key == "settlementLogs" { AdTag(Kind.settle[status] ?? status, status == "settled" ? .green : status == "pending" ? .orange : .gray) }
            if !kind.states.isEmpty { MbMenu(title: "\(kind.label) 상태", value: status, options: kind.states) { next in Task { await set(it, kind, next) } } }
            if kind.key == "chatRooms" { FTPill(title: "대화", height: 34) { open(it) } }
            if let del = kind.del {
                Menu {
                    if kind.key == "notifications" { Button(it.isRead.bool ? "안 읽음으로" : "읽음으로", systemImage: it.isRead.bool ? "envelope.badge" : "envelope.open") { Task { await read(it, kind) } } }
                    Button(del.ok, systemImage: kind.key == "chatRooms" ? "eye.slash" : "trash", role: .destructive) { Task { await remove(it, kind, del) } }
                } label: {
                    Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(Color.ftSub).frame(width: 34, height: 34).contentShape(Rectangle())
                }
                .accessibilityLabel("더보기")
            }
        }
        .padding(.vertical, 11)
        .disabled(busy == id).opacity(busy == id ? 0.45 : 1)
        .animation(.easeOut(duration: 0.18), value: busy)
    }

    // MARK: 처리

    private func open(_ it: J) { nav.push("/admin/chat-connections?q=\(FTRoutes.escape(Kind.other(it, side)))&open=\(FTRoutes.escape(it.id.str))") }

    @discardableResult
    private func send(_ id: String, _ kind: Kind, fail: String, _ work: () async throws -> Void) async -> Bool {
        busy = id
        defer { busy = "" }
        do { try await work(); await reload(); return true } catch { MbText.toast(error, fail); return false }
    }
    private func patch(_ id: String, _ kind: Kind, _ body: [String: Any]) async throws { _ = try await AdAPI.patch("/\(kind.path)/\(FTRoutes.escape(id))", body) }

    private func set(_ it: J, _ kind: Kind, _ next: String) async {
        let id = it.id.str, was = it.status.str
        guard await send(id, kind, fail: "상태를 바꾸지 못했어요", { try await patch(id, kind, ["status": next]) }) else { return }
        MbUndo.show("\(kind.label) 상태를 ‘\(kind.states.first { $0.0 == next }?.1 ?? next)’로 바꿨어요") {
            if await send(id, kind, fail: "되돌리지 못했어요", { try await patch(id, kind, ["status": was]) }) { FTToast.show("되돌렸어요") }
        }
    }
    private func read(_ it: J, _ kind: Kind) async {
        let id = it.id.str, was = it.isRead.bool
        if await send(id, kind, fail: "바꾸지 못했어요", { try await patch(id, kind, ["isRead": !was]) }) { FTToast.show(was ? "안 읽음으로 바꿨어요" : "읽음으로 바꿨어요") }
    }
    private func remove(_ it: J, _ kind: Kind, _ del: Kind.Drop) async {
        guard await FTDialog.ask(del.title, del.why, ok: del.ok) else { return }
        let id = it.id.str
        if await send(id, kind, fail: "지우지 못했어요", { _ = try await AdAPI.delete("/\(kind.path)/\(FTRoutes.escape(id))") }) { FTToast.show(del.done) }
    }

    // MARK: 종류

    struct Kind {
        struct Drop { let title, why, ok, done: String }
        let key, label, path: String
        var states: [(String, String)] = []
        var del: Drop?
        let title: (J, Side) -> String
        let sub: (J) -> String

        /// 회원 상세에서는 사회자를, 사회자 화면에서는 고객을 적는다
        static func other(_ it: J, _ side: Side) -> String { side == .user ? it.proProfile.user.name.text ?? "사회자" : it.user.name.text ?? it.user.email.text ?? "고객" }
        private static func when(_ j: J) -> String? { j.date.map { AdText.time($0) } }
        private static func dots(_ bits: [String?]) -> String { bits.compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ") }
        static let settle = ["pending": "정산 대기", "settled": "정산 완료", "cancelled": "정산 취소"]

        static let list: [Kind] = [
            Kind(key: "chatRooms", label: "채팅방", path: "chat-rooms",
                 del: Drop(title: "이 채팅방을 숨길까요?", why: "고객과 사회자 양쪽 채팅 목록에서 사라져요.", ok: "숨기기", done: "채팅방을 숨겼어요"),
                 title: { other($0, $1) },
                 sub: { dots(["메시지 \($0._count.messages.int.comma)", "견적 \($0._count.quotations.int.comma)", when($0.lastMessageAt) ?? when($0.createdAt) ?? "대화 없음"]) }),
            Kind(key: "quotations", label: "견적", path: "quotations",
                 states: [("pending", "대기"), ("accepted", "수락"), ("paid", "결제됨"), ("cancelled", "취소"), ("refunded", "환불"), ("expired", "기한 지남")],
                 del: Drop(title: "이 견적을 지울까요?", why: "되돌릴 수 없어요.", ok: "지우기", done: "견적을 지웠어요"),
                 title: { "\(other($0, $1)) \(AdText.won($0.amount.int))" }, sub: { dots([$0.title.text ?? "제목 없음", when($0.createdAt)]) }),
            Kind(key: "payments", label: "결제", path: "payments",
                 states: [("pending", "대기"), ("completed", "완료"), ("failed", "실패"), ("refunded", "환불"), ("escrowed", "보관"), ("settled", "정산됨")],
                 del: Drop(title: "이 결제를 지울까요?", why: "이 결제에 달린 리뷰도 함께 지워지고 되돌릴 수 없어요.", ok: "지우기", done: "결제를 지웠어요"),
                 title: { "\(other($0, $1)) \(AdText.won($0.amount.int))" }, sub: { dots([$0.method.text ?? "결제 수단 모름", when($0.createdAt)]) }),
            Kind(key: "matchRequests", label: "매칭 요청", path: "match-requests",
                 states: [("open", "찾는 중"), ("matched", "매칭됨"), ("cancelled", "취소"), ("expired", "기한 지남")],
                 del: Drop(title: "이 매칭 요청을 지울까요?", why: "사회자에게 전달된 기록도 함께 지워지고 되돌릴 수 없어요.", ok: "지우기", done: "매칭 요청을 지웠어요"),
                 title: { it, _ in dots([it.category.name.text ?? "행사", it.eventLocation.text ?? "장소 없음"]) },
                 sub: { dots(["사회자 \($0.mbCount("deliveries").comma)명에게 전달", when($0.createdAt)]) }),
            Kind(key: "matchDeliveries", label: "받은 매칭", path: "match-deliveries",
                 states: [("pending", "안 봄"), ("viewed", "봤어요"), ("replied", "답장함"), ("declined", "거절"), ("expired", "기한 지남")],
                 del: Drop(title: "이 매칭 전달을 지울까요?", why: "이 사회자에게 전달된 기록만 지워지고 되돌릴 수 없어요.", ok: "지우기", done: "매칭 전달을 지웠어요"),
                 title: { it, _ in it.matchRequest.user.name.text ?? "고객" },
                 sub: { dots([$0.matchRequest.category.name.text, $0.matchRequest.eventLocation.text ?? "장소 없음", when($0.deliveredAt) ?? when($0.createdAt)]) }),
            Kind(key: "reviews", label: "리뷰", path: "reviews",
                 del: Drop(title: "이 리뷰를 지울까요?", why: "되돌릴 수 없어요.", ok: "지우기", done: "리뷰를 지웠어요"),
                 title: { it, side in "\(side == .user ? it.proProfile.user.name.text ?? "사회자" : it.reviewer.name.text ?? "고객") \(String(format: "%.1f", it.avgRating.d ?? 0))점" },
                 sub: { dots([$0.comment.text ?? "글 없음", when($0.createdAt)]) }),
            Kind(key: "notifications", label: "알림", path: "notifications",
                 del: Drop(title: "이 알림을 지울까요?", why: "회원의 알림 목록에서도 사라져요.", ok: "지우기", done: "알림을 지웠어요"),
                 title: { it, _ in it.title.text ?? it.type.text ?? "알림" }, sub: { dots([$0.body.text, when($0.createdAt)]) }),
            Kind(key: "settlementLogs", label: "정산", path: "",
                 title: { it, _ in AdText.won(it.netAmount.int) }, sub: { when($0.createdAt) ?? "" }),
        ]
    }
}
