import SwiftUI

// 회원 · 사회자 화면이 같이 쓰는 이름과 조각(웹 ad3/people.ts · bits.tsx 와 같은 말)

enum MbText {
    /// 고를 수 있는 권한 — '관리자'는 없다. 어드민은 사내 계정 관리에서 켠다(261226)
    static let roles = [("general", "고객"), ("pro", "사회자"), ("business", "비즈"), ("planner", "플래너")]
    /// 지금 값이 목록에 없으면(옛 관리자 역할) 그 값도 보이게
    static func roles(for now: String) -> [(String, String)] { roles.contains { $0.0 == roleKey(now) } ? roles : [(now, role(now))] + roles }
    static func roleKey(_ r: String?) -> String { r == nil || r == "" || r == "user" ? "general" : r! }
    static func role(_ r: String?) -> String { let key = roleKey(r); return key == "admin" ? "관리자" : roles.first { $0.0 == key }?.1 ?? key }
    static func roleTag(_ r: String?) -> AdTag {
        let tone: AdTone = switch roleKey(r) { case "admin": .dark; case "pro": .blue; case "planner": .orange; case "business": .green; default: .gray }
        return AdTag(role(r), tone)
    }

    static let proStates: [(String, String, AdTone)] = [("approved", "승인", .green), ("pending", "승인 대기", .orange), ("draft", "작성 중", .gray), ("rejected", "반려", .red), ("suspended", "정지", .gray)]
    static func proState(_ s: String?) -> AdTag {
        guard let hit = proStates.first(where: { $0.0 == s }) else { return AdTag((s ?? "").isEmpty ? "모름" : s ?? "", .gray) }
        return AdTag(hit.1, hit.2)
    }
    static func device(_ p: String?) -> String { ["ios": "아이폰", "android": "안드로이드", "app": "앱"][p ?? ""] ?? "웹" }
    static func provider(_ p: String) -> String { ["kakao": "카카오", "naver": "네이버", "apple": "애플", "google": "구글", "email": "이메일"][p] ?? p }

    /// 받침에 맞는 '으로 · 로' — 고객으로 · 사회자로
    static func ro(_ word: String) -> String {
        guard let c = word.unicodeScalars.last?.value, (0xAC00...0xD7A3).contains(c) else { return word + "로" }
        let end = (c - 0xAC00) % 28
        return word + (end != 0 && end != 8 ? "으로" : "로")
    }
    static func who(_ name: String?) -> String { name ?? "이름 없음" }

    /// 저장하는 번호 — 숫자만(+82 는 0 으로)
    static func digits(_ s: String) -> String {
        var d = String(s.filter { $0.isASCII && $0.isNumber })
        if d.hasPrefix("82"), d.count >= 11 { d = "0" + d.dropFirst(2).drop { $0 == "0" } }
        return String(d.prefix(11))
    }
    /// 치는 동안 하이픈 — 010 은 3-4-4 · 02 는 2-4-4 · 그 밖의 10자리는 3-3-4
    static func phone(_ s: String) -> String {
        let n = Array(digits(s)), a = n.starts(with: "02") ? 2 : 3
        if n.count <= a { return String(n) }
        let b = n.count == a + 7 && !n.starts(with: "010") ? 3 : 4
        if n.count <= a + b { return String(n[..<a]) + "-" + String(n[a...]) }
        return String(n[..<a]) + "-" + String(n[a..<(a + b)]) + "-" + String(n[(a + b)...])
    }

    /// 서버가 우리말로 준 까닭이 있으면 그대로, 없으면 대신할 말. 취소된 일은 nil
    static func fail(_ error: Error, _ fallback: String) -> String? {
        guard error.ftMessage != nil else { return nil }
        guard let e = error as? FTAPI.Failure else { return fallback }
        if e.isOffline { return e.message }
        let said = e.body.message.isArray ? e.body.message[0].str : e.body.message.str
        return said.range(of: "[가-힣]", options: .regularExpression) != nil ? said : fallback
    }
    @MainActor static func toast(_ error: Error, _ fallback: String) { if let text = fail(error, fallback) { FTToast.show(text, error: true) } }
    @MainActor static func copy(_ text: String, _ done: String) { UIPasteboard.general.string = text; FTToast.show(done) }

    /// 저장 안 한 것이 있을 때 — 나가도 되나
    @MainActor static func leave() async -> Bool { await FTDialog.ask("저장하지 않고 나갈까요?", "바꾼 내용이 사라져요.", ok: "나가기", cancel: "계속 고치기") }
}

extension J {
    /// 모아 둔 기록의 개수
    func mbCount(_ key: String) -> Int { self[key].arr.count }
}

/// 이름 · ⓘ — 오른쪽에 스위치
struct MbSwitch: View {
    let title: String
    var help: String?
    var on: Bool
    var enabled = true
    var busy = false
    let change: (Bool) -> Void
    var body: some View {
        if AdLook.desk { DASwitchRow(title, help: help, on: on, enabled: enabled && !busy, change) } else { phone }
    }
    private var phone: some View {
        HStack(spacing: 6) {
            Text(title).ft(16, .medium, .ftInk2)
            if let help { AdHelp(help) }
            Spacer(minLength: 12)
            Toggle(title, isOn: Binding(get: { on }, set: { next in FTHaptic.select(); change(next) }))
                .labelsHidden().tint(.ftBlue).disabled(!enabled || busy).opacity(busy ? 0.6 : 1)
        }
        .frame(minHeight: 46)
    }
}

/// 이름 — 고른 값 ▾ (시스템 메뉴)
struct MbPick: View {
    let title: String
    var help: String?
    let value: String
    let options: [(String, String)]
    var enabled = true
    let change: (String) -> Void
    var body: some View {
        HStack(spacing: 6) {
            Text(title).ft(16, .medium, .ftInk2)
            if let help { AdHelp(help) }
            Spacer(minLength: 12)
            MbMenu(title: title, value: value, options: options, change: change).disabled(!enabled)
        }
        .frame(minHeight: 46)
    }
}
/// 고른 값이 적힌 작은 단추 — 누르면 시스템 메뉴. 모르는 옛 값은 그대로 끼워 보인다
struct MbMenu: View {
    let title: String
    let value: String
    let options: [(String, String)]
    let change: (String) -> Void
    private var all: [(String, String)] { value.isEmpty || options.contains { $0.0 == value } ? options : [(value, value)] + options }
    var body: some View {
        Menu {
            Picker(title, selection: Binding(get: { value }, set: { next in if next != value { FTHaptic.select(); change(next) } })) {
                ForEach(all, id: \.0) { Text($0.1).tag($0.0) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(all.first { $0.0 == value }?.1 ?? "고르기").ft(15, .semibold, .ftBlueDeep).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Color.ftBlueDeep)
            }
            .padding(.horizontal, 12).frame(height: 34)
            .ftButtonGlass(Color.ftBlueSoft, in: Capsule())
            .contentShape(Capsule())
        }
        .accessibilityLabel(title)
        .accessibilityValue(all.first { $0.0 == value }?.1 ?? "")
    }
}
