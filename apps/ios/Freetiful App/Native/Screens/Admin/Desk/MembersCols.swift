import SwiftUI

/// 회원 관리의 표 칸 — 웹 admin/users · pros · pro-ranking 의 cols 와 같은 폭 · 차례
@MainActor
enum MembersCols {
    static func users(_ users: MbUsers) -> [AdCol<MbUser>] {
        [
            AdCol("who", "유저") { DAWho($0.shown, $0.email ?? "이메일 없음", photo: $0.photo) },
            AdCol("phone", "연락처", .px(134), p: 2) { DATel($0.phone) },
            AdCol("device", "가입한 곳", .px(92), p: 4, help: "처음 가입한 곳이에요. 앱 알림을 켰거나 앱으로 로그인한 기록이 있으면 앱으로 봐요.") { AdTag(MbText.device($0.device), ["ios": .blue, "app": .blue, "android": .green][$0.device ?? ""] ?? .gray) },
            AdCol("pro", "사회자 프로필", .px(146), p: 3, help: "사회자로 등록한 회원만 보여요. 승인된 프로필만 고객에게 보여요.") { u in
                if let p = u.pro {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 3) { MbText.proState(p.status).small(); if p.isEmpty { AdTag("빈 프로필", .red).small() } }
                        DA2("사진 \(p.photos ?? 0) · 서비스 \(p.services ?? 0)")
                    }
                } else { DA2("—") }
            },
            AdCol("joined", "가입한 날", .px(96), p: 3) { DA1(AdText.day($0.joined), color: DA.text).monospacedDigit() },
            AdCol("role", "권한", .px(124), align: .trailing, help: "플래너로 고르면 어느 업체 소속인지 물어봐요.") { u in
                VStack(alignment: .trailing, spacing: 2) {
                    DASelect("\(u.shown) 권한", MbText.roles(for: u.role), u.role, width: 104) { next in if next != u.role { Task { await users.setRole(u, next) } } }
                    if let partner = u.partner { DA2(partner) }
                }
            },
        ]
    }
    static func pros(_ pros: MbPros, edit: @escaping (String) -> Void) -> [AdCol<MbPro>] {
        func flag(_ id: String, _ head: String, _ p: Int, _ f: MbPro.Flag, _ help: String) -> AdCol<MbPro> {
            AdCol(id, head, .px(74), p: p, help: help) { m in DASwitch("\(m.name) \(head)", m[f]) { next in Task { await pros.flip(m, f, next) } } }
        }
        return [
            AdCol("who", "사회자") { DAWho($0.name, $0.email, photo: $0.photo) },
            AdCol("status", "상태", .px(88), help: "승인된 프로필만 고객에게 보여요.") { $0.tag },
            AdCol("rating", "평점", .px(100), p: 3) { m in
                HStack(spacing: 6) { Mo("star", 14, m.rating > 0 ? Color(ft: 0xFFB331) : DA.off); DA1(m.rating > 0 ? String(format: "%.1f", m.rating) : "—"); DA2(m.reviews.comma) }.monospacedDigit()
            },
            AdCol("prime", "프라임", .px(96), p: 2, help: MbProDetail.help.prime) { m in
                VStack(alignment: .leading, spacing: 2) {
                    DASwitch("\(m.name) 프라임", m.prime == true, enabled: m.prime != nil && pros.primeEditable && !pros.saving.contains(m.id)) { next in Task { await pros.setPrime(m, next) { edit(m.id) } } }
                    if let note = m.primeNote { DA2(note).help(note) }
                }
            },
            flag("featured", "추천", 4, .featured, MbProDetail.help.featured),
            flag("logo", "로고", 5, .logo, MbProDetail.help.logo),
            flag("hidden", "숨김", 4, .hidden, MbProDetail.help.hidden),
            AdCol("act", "", .px(112), p: 2, align: .trailing) { m in
                if m.status == "pending" {
                    HStack(spacing: 6) { DAButton("승인", .blue, small: true, flat: true) { Task { await pros.approve(m) } }; DAButton("반려", .line, small: true, flat: true) { pros.askReject(m) } }
                }
            },
        ]
    }
}
