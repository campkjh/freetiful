import UIKit

// 네이티브 유리 크롬(머리줄·탭 줄·입력창·떠 있는 단추) 계약 — 웹 src/lib/native-glass/contract.ts 와 1:1 (2026-11-16).
// 탭 줄(top.tabs)은 빌드 26 부터 — 앱은 ack 에 caps:['tabs'] 를 싣고, caps 없는 옛 앱이면 웹이 제 탭 줄을 그린다.
// composer.returnKey 'send'(Enter = 보내기)는 빌드 32 부터 — caps 'returnKey'.
// composer.textGlow(투입 명령 글자 그라데이션)는 빌드 38 부터 — caps 'textGlow'.
// composer.phrases(자주 쓰는 말 네이티브 판 · 키보드 자리)는 빌드 39 부터 — caps 'phrasePanel'.
// composer.board('#' 알약)는 빌드 41·42 = 유리 입력창이 위로 자라 품음(caps 'hashBoard') → 빌드 43 부터 입력창 위 떠 있는 유리 알약 줄(caps 'hashFloat').
// 웹 → 앱 : webkit.messageHandlers.onelineGlass.postMessage(GlassMessage)
// 앱 → 웹 : window.__onelineGlass?.dispatch(documentID, GlassEvent)
// 받는 쪽은 너그럽게: 틀린 아이콘·넘치는 글자는 버리거나 자르고, 구조가 깨진 메시지만 통째로 버린다(응답 ack 없음 → 웹은 자기 것 유지).

struct GlassButtonSpec: Decodable, Equatable {
    var id: String
    var label: String
    var icon: String?
    var text: String?
    var badge: String?
    var tint: String?
    var foreground: String?
    var enabled: Bool?
    var selected: Bool?

    var isEnabled: Bool { enabled ?? true }
    var isSelected: Bool { selected ?? false }
    var image: UIImage? { GlassImageCache.image(icon) }
    var tintColor: UIColor? { GlassColor.parse(tint) }
    var foregroundColor: UIColor? { GlassColor.parse(foreground) }

    /// 잘라 쓰기. id 가 비었거나 너무 길면 단추째 버린다(nil). 아이콘이 틀리면 아이콘만 버리고, 아이콘도 글자도 없으면 label 을 글자로.
    func sanitized() -> GlassButtonSpec? {
        guard !id.isEmpty, id.count <= 150 else { return nil }
        var b = self
        b.label = String(label.prefix(60))
        if let icon = b.icon, GlassImageCache.image(icon) == nil { b.icon = nil }
        if let t = b.text { b.text = t.isEmpty ? nil : String(t.prefix(40)) }
        if let s = b.badge { b.badge = s.isEmpty ? nil : String(s.prefix(6)) }
        if let t = b.tint, t.count > 40 { b.tint = nil }
        if let f = b.foreground, f.count > 40 { b.foreground = nil }
        if b.icon == nil && b.text == nil { b.text = b.label.isEmpty ? nil : String(b.label.prefix(12)) }
        guard b.icon != nil || b.text != nil else { return nil }
        return b
    }
}

/// 머리줄 아래 유리 탭 한 칸(빌드 26+, ack caps 'tabs'). 누르면 tap{id}.
struct GlassTabSpec: Decodable, Equatable {
    var id: String
    var text: String
    var count: String?
    var dot: String?

    var dotColor: UIColor? { GlassColor.parse(dot) }

    /// id 가 비었거나 너무 길면·글이 비면 칸째 버린다. 글 20자·숫자 6자로 자르고, 틀린 점 색은 점만 버린다.
    func sanitized() -> GlassTabSpec? {
        guard !id.isEmpty, id.count <= 150, !text.isEmpty else { return nil }
        var t = self
        t.text = String(text.prefix(20))
        if let c = t.count { t.count = c.isEmpty ? nil : String(c.prefix(6)) }
        if t.dotColor == nil { t.dot = nil }
        return t
    }
}

struct GlassTabsSpec: Decodable, Equatable {
    static let defaultTint = "#3182F6"
    var items: [GlassTabSpec]
    var selected: String?
    var tint: String?

    var tintColor: UIColor { GlassColor.parse(tint) ?? GlassColor.parse(Self.defaultTint)! }

    /// 칸 16개까지. 정리 뒤 0개면 nil(탭 줄 없음). selected 가 칸에 없으면 고른 칸 없음, 틀린 tint 는 기본 파랑.
    func sanitized() -> GlassTabsSpec? {
        var t = self
        t.items = Array(items.compactMap { $0.sanitized() }.prefix(16))
        guard !t.items.isEmpty else { return nil }
        if let s = t.selected, !t.items.contains(where: { $0.id == s }) { t.selected = nil }
        if GlassColor.parse(t.tint) == nil { t.tint = nil }
        return t
    }
}

struct GlassTopSpec: Decodable, Equatable {
    var leading: [GlassButtonSpec]?
    var trailing: [GlassButtonSpec]?
    var title: String?
    var subtitle: String?
    var titleId: String?
    var titleChevron: Bool?
    var align: String?
    var fade: Bool?
    var tabs: GlassTabsSpec?
    /// 제목 자리 그림(빌드 49+, 261204 쩜오 홈 'ONELINE' 로고) — data:image/png;base64(3x). 있으면 제목 글 대신 이 그림(옛 앱은 버리고 title 글).
    var titleImage: String?
    /// 머리 그늘(fade) 바탕색(빌드 49+) — 화면 바탕과 같은 색이면 그늘이 화면에 녹는다. 없거나 틀리면 검정/흰색.
    var fadeTint: String?
    /// 제목 글자 크기 pt(빌드 50+, 261204 사장 "헤더 부분에 글씨 좀 24px 로 키워줘") — 13~30 · 없거나 틀리면 17. 20 이상이면 굵게(bold).
    var titleSize: Double?
    /// 머리 검색칸(빌드 51+, 261204 사장 "검색 단추 누르면 '프리랜서' 가 없어지면서 인풋으로 · 네이티브 유리 인풋 + 닫기") —
    /// 있으면 제목 자리(왼쪽 단추 ~ 오른쪽 단추 사이)를 유리 알약 글칸이 채운다(제목은 숨김). 글 = searchText{id,text} · 키보드 검색 = searchSubmit{id,text}.
    var search: GlassSearchSpec?

    var isCenter: Bool { align != "leading" }   // 없으면 center
    var showsFade: Bool { fade ?? true }
    var fadeTintColor: UIColor? { GlassColor.parse(fadeTint) }

    func sanitized() -> GlassTopSpec {
        var t = self
        t.leading = Array((leading ?? []).compactMap { $0.sanitized() }.prefix(4))
        t.trailing = Array((trailing ?? []).compactMap { $0.sanitized() }.prefix(4))
        if let s = t.title { t.title = s.isEmpty ? nil : String(s.prefix(200)) }
        if let s = t.subtitle { t.subtitle = s.isEmpty ? nil : String(s.prefix(40)) }
        if let s = t.titleId, s.isEmpty || s.count > 150 { t.titleId = nil }
        t.tabs = tabs?.sanitized()
        if let s = t.titleImage, !s.hasPrefix("data:image/png;base64,") || s.count > 262_144 { t.titleImage = nil }
        if GlassColor.parse(t.fadeTint) == nil { t.fadeTint = nil }
        if let z = t.titleSize, !z.isFinite || z < 13 || z > 30 { t.titleSize = nil }
        t.search = search?.sanitized()
        return t
    }
}

struct GlassReplySpec: Decodable, Equatable {
    var title: String
    var body: String
}

struct GlassSearchSpec: Decodable, Equatable {
    var id: String
    var placeholder: String?
    var setText: GlassSetTextSpec?
    var focus: GlassFocusSpec?

    func sanitized() -> GlassSearchSpec? {
        guard !id.isEmpty, id.count <= 80 else { return nil }
        var s = self
        if let p = s.placeholder { s.placeholder = p.isEmpty ? nil : String(p.prefix(40)) }
        if let t = s.setText { s.setText = t.token.isFinite ? GlassSetTextSpec(text: String(t.text.prefix(200)), token: t.token, append: nil) : nil }
        if let f = s.focus, !f.token.isFinite { s.focus = nil }
        return s
    }
}

struct GlassSetTextSpec: Decodable, Equatable {
    var text: String
    var token: Double
    var append: Bool?
}

struct GlassFocusSpec: Decodable, Equatable {
    var on: Bool
    var token: Double
}

/// 자주 쓰는 말 한 줄 — marks = 파란 칸(숫자·종목) [시작, 끝) NSString(UTF-16) 범위(웹 JS 글자 위치와 같다).
struct GlassPhraseItem: Decodable, Equatable {
    var text: String
    var marks: [[Int]]?
}

/// 자주 쓰는 말 묶음 — custom = 내가 추가한 말(밀어서 지우기 → phraseRemove).
struct GlassPhraseGroup: Decodable, Equatable {
    var title: String
    var custom: Bool?
    var items: [GlassPhraseItem]

    var isCustom: Bool { custom ?? false }
}

/// composer.phrases(빌드 39+) — 있으면 핀(composer.emoji) 누름을 앱이 받아 키보드 자리에 판을 연다.
struct GlassPhrasesSpec: Decodable, Equatable {
    static let customTitle = "내가 추가한 말"
    var groups: [GlassPhraseGroup]

    /// 묶음 12개 · 묶음당 60줄 · 글 200자 · 제목 30자 · 파란 칸 20개(범위 밖·거꾸로 된 칸은 버림). 빈 글·빈 묶음은 버리고, 남는 게 없으면 nil.
    func sanitized() -> GlassPhrasesSpec? {
        let cleaned: [GlassPhraseGroup] = groups.prefix(12).compactMap { g in
            let items: [GlassPhraseItem] = g.items.prefix(60).compactMap { item in
                let text = String(item.text.prefix(200))
                guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
                let length = (text as NSString).length
                let marks = (item.marks ?? []).prefix(20).filter { $0.count == 2 && $0[0] >= 0 && $0[0] < $0[1] && $0[1] <= length }
                return GlassPhraseItem(text: text, marks: marks.isEmpty ? nil : Array(marks))
            }
            guard !items.isEmpty else { return nil }
            return GlassPhraseGroup(title: String(g.title.prefix(30)), custom: g.custom, items: items)
        }
        return cleaned.isEmpty ? nil : GlassPhrasesSpec(groups: cleaned)
    }
}

struct GlassComposerSpec: Decodable, Equatable {
    var placeholder: String
    var reply: GlassReplySpec?
    var locked: Bool?
    var leading: GlassButtonSpec?
    var trailing: [GlassButtonSpec]?
    var sendTint: String?
    var sendForeground: String?
    var accessory: [GlassButtonSpec]?
    var setText: GlassSetTextSpec?
    var focus: GlassFocusSpec?
    /// 'send' = 키보드 Enter 가 보내기(키보드 단추 '보내기' · Return 은 줄바꿈 대신 send 이벤트) — 가게 채팅(웹 enterSends).
    /// 없거나 다른 값이면 줄바꿈(사내 채팅 · 연합 '/' 방). 빌드 32+ (ack.caps 'returnKey'). 옛 앱은 이 칸을 버린다 → 웹이 글 끝 줄바꿈을 보내기로 본다.
    var returnKey: String?
    /// true = 지금 글이 투입 명령(골든타워 '소속 이름 종목 투입') — 입력 글자에 그라데이션이 흐른다. 빌드 38+ (ack.caps 'textGlow').
    /// 옛 앱은 이 칸을 버린다(글은 보통 색 그대로).
    var textGlow: Bool?
    /// 자주 쓰는 말 네이티브 판(빌드 39+, ack.caps 'phrasePanel'). 옛 앱은 버린다 → 핀 tap → 웹 판.
    var phrases: GlassPhrasesSpec?
    /// '#' 알약(빌드 43+, ack.caps 'hashFloat' · 골타 초이스 요청판) — 크롬이 입력창 위에 떠 있는 유리 알약 줄로 그린다(GlassHashPillsView · 글 전체 여러 줄).
    /// 알약 누름 = tap 'composer.board.<id>'. 이 능력이 없는 앱엔 웹이 안 보내고 웹 알약을 그린다.
    var board: GlassBoardSpec?

    var isLocked: Bool { locked ?? false }
    var glows: Bool { textGlow == true }
    var returnSends: Bool { returnKey == "send" }

    func sanitized() -> GlassComposerSpec {
        var c = self
        c.placeholder = String(placeholder.prefix(100))
        if let r = c.reply { c.reply = GlassReplySpec(title: String(r.title.prefix(200)), body: String(r.body.prefix(500))) }
        c.leading = leading?.sanitized()
        c.trailing = Array((trailing ?? []).compactMap { $0.sanitized() }.prefix(3))
        c.accessory = Array((accessory ?? []).compactMap { $0.sanitized() }.prefix(12))
        if let s = c.setText {
            c.setText = s.token.isFinite ? GlassSetTextSpec(text: String(s.text.prefix(20_000)), token: s.token, append: s.append) : nil
        }
        if let f = c.focus, !f.token.isFinite { c.focus = nil }
        if c.returnKey != "send" { c.returnKey = nil }
        c.phrases = phrases?.sanitized()
        c.board = board?.sanitized()
        return c
    }
}

struct GlassFloatingSpec: Decodable, Equatable {
    var center: GlassButtonSpec?
    var trailing: GlassButtonSpec?
    /// 화면 아래 가운데 나란히 둥근 유리 단추(최대 2 · 각자 동그라미) — 홈페이지 '뒤로·홈'(2026-11-18 사장 "네이티브 글라스 동그란 버튼이 하단에 두개가 나란히").
    /// 빌드 28+ (ack.caps 'floatPair'). 옛 앱은 이 칸을 모른다(디코더가 버림) → 웹이 제 단추를 그대로 그린다.
    var pair: [GlassButtonSpec]?

    func sanitized() -> GlassFloatingSpec {
        let p = Array((pair ?? []).compactMap { $0.sanitized() }.prefix(2))
        return GlassFloatingSpec(center: center?.sanitized(), trailing: trailing?.sanitized(), pair: p.isEmpty ? nil : p)
    }
}

struct GlassMessage: Decodable, Equatable {
    var v: Double
    var documentID: String
    var revision: Double
    var dark: Bool?
    var top: GlassTopSpec?
    var composer: GlassComposerSpec?
    var floating: GlassFloatingSpec?
    var dim: Bool?
    var hidden: Bool?
    var clear: Bool?

    var isDark: Bool { dark ?? false }
    var isDim: Bool { dim ?? false }
    var isHidden: Bool { hidden ?? false }
    var isClear: Bool { clear ?? false }

    static let maxBytes = 1_048_576

    static func parse(_ body: Any) -> GlassMessage? {
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body), data.count <= maxBytes,
              var m = try? JSONDecoder().decode(GlassMessage.self, from: data),
              m.v == 1, !m.documentID.isEmpty, m.documentID.count <= 100,
              m.revision.isFinite, m.revision > 0 else { return nil }
        if m.isClear {
            m.top = nil; m.composer = nil; m.floating = nil
            return m
        }
        m.top = m.top?.sanitized()
        m.composer = m.composer?.sanitized()
        m.floating = m.floating?.sanitized()
        return m
    }
}

/// 웹이 구운 72×72 PNG(24pt@3x) data URL → UIImage. 틀리면 nil. 같은 글자는 다시 풀지 않는다.
enum GlassImageCache {
    private static let prefix = "data:image/png;base64,"
    private static var cache: [String: UIImage] = [:]
    private static var failed: Set<String> = []

    static func image(_ dataURL: String?) -> UIImage? {
        guard let dataURL, dataURL.hasPrefix(prefix), dataURL.count <= 65_536 else { return nil }
        if let hit = cache[dataURL] { return hit }
        if failed.contains(dataURL) { return nil }
        guard let data = Data(base64Encoded: String(dataURL.dropFirst(prefix.count))),
              let image = UIImage(data: data, scale: 3), let cg = image.cgImage,
              cg.width <= 128, cg.height <= 128, cg.width > 0, cg.height > 0 else {
            if failed.count > 64 { failed.removeAll() }
            failed.insert(dataURL)
            return nil
        }
        if cache.count >= 64 { cache.removeAll() }
        let original = image.withRenderingMode(.alwaysOriginal)
        cache[dataURL] = original
        return original
    }

    /// 제목 자리 그림(top.titleImage) — 가로로 긴 로고라 한도가 넓다(≤ 720×180px · 3x = 240×60pt).
    private static var wideCache: [String: UIImage] = [:]
    static func wide(_ dataURL: String?) -> UIImage? {
        guard let dataURL, dataURL.hasPrefix(prefix), dataURL.count <= 262_144 else { return nil }
        if let hit = wideCache[dataURL] { return hit }
        if failed.contains(dataURL) { return nil }
        guard let data = Data(base64Encoded: String(dataURL.dropFirst(prefix.count))),
              let image = UIImage(data: data, scale: 3), let cg = image.cgImage,
              cg.width <= 720, cg.height <= 180, cg.width > 0, cg.height > 0 else {
            if failed.count > 64 { failed.removeAll() }
            failed.insert(dataURL)
            return nil
        }
        if wideCache.count >= 8 { wideCache.removeAll() }
        let original = image.withRenderingMode(.alwaysOriginal)
        wideCache[dataURL] = original
        return original
    }
}

/// '#RGB' · '#RRGGBB' · '#RRGGBBAA' · 'rgb(r,g,b)' · 'rgba(r,g,b,a)' 만.
enum GlassColor {
    static func parse(_ raw: String?) -> UIColor? {
        guard var s = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(), !s.isEmpty, s.count <= 40 else { return nil }
        if s.hasPrefix("rgb") {
            guard let open = s.firstIndex(of: "("), let close = s.lastIndex(of: ")"), open < close else { return nil }
            let parts = s[s.index(after: open)..<close].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
            guard parts.count == 3 || parts.count == 4 else { return nil }
            let nums = parts.compactMap { Double($0) }
            guard nums.count == parts.count, nums.allSatisfy({ $0.isFinite }) else { return nil }
            return UIColor(red: min(255, max(0, nums[0])) / 255, green: min(255, max(0, nums[1])) / 255,
                           blue: min(255, max(0, nums[2])) / 255, alpha: nums.count == 4 ? min(1, max(0, nums[3])) : 1)
        }
        guard s.hasPrefix("#") else { return nil }
        s.removeFirst()
        guard s.allSatisfy({ $0.isHexDigit }) else { return nil }
        if s.count == 3 { s = s.map { "\($0)\($0)" }.joined() }
        guard s.count == 6 || s.count == 8, let v = UInt64(s, radix: 16) else { return nil }
        let hasAlpha = s.count == 8
        let r = CGFloat((v >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = CGFloat((v >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = CGFloat((v >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? CGFloat(v & 0xFF) / 255 : 1
        return UIColor(red: r, green: g, blue: b, alpha: a)
    }
}

/// '#' 알약 한 개 — text = 요청 글 · sub = 올린 사람(옅게, mine 이면 파랑).
struct GlassBoardChip: Decodable, Equatable {
    var id: String
    var text: String
    var sub: String?
    var mine: Bool?

    var isMine: Bool { mine ?? false }
}

/// composer.board(빌드 43+ 떠 있는 알약) — items 가 비면 empty 글 한 줄짜리 알약(없으면 아무것도).
struct GlassBoardSpec: Decodable, Equatable {
    static let tapPrefix = "composer.board."
    var items: [GlassBoardChip]
    var empty: String?

    /// 알약 80개 · id 120자(앞말 붙여도 150 안) · 글 60자 · 이름 20자 · 빈 id·빈 글은 버림 · 같은 id 는 앞 것만.
    func sanitized() -> GlassBoardSpec {
        var seen = Set<String>()
        let chips: [GlassBoardChip] = items.prefix(80).compactMap { c in
            guard !c.id.isEmpty, c.id.count <= 120, !seen.contains(c.id) else { return nil }
            let text = String(c.text.prefix(60))
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            seen.insert(c.id)
            let sub = c.sub.map { String($0.prefix(20)) }.flatMap { $0.isEmpty ? nil : $0 }
            return GlassBoardChip(id: c.id, text: text, sub: sub, mine: c.mine)
        }
        let e = empty.map { String($0.prefix(40)) }.flatMap { $0.isEmpty ? nil : $0 }
        return GlassBoardSpec(items: chips, empty: e)
    }
}
