import Observation
import SwiftUI

/// 비즈 화면의 네 언어(웹 lib/biz/i18n)
enum BizLang: String, CaseIterable {
    case ko, en, ja, zh
    var label: String { ["ko": "한국어", "en": "English", "ja": "日本語", "zh": "中文"][rawValue] ?? rawValue }
    var short: String { ["ko": "한", "en": "EN", "ja": "JA", "zh": "中"][rawValue] ?? rawValue }
    /// 한자 글자꼴 · 줄바꿈이 이걸 본다
    var locale: Locale { Locale(identifier: self == .zh ? "zh-Hans" : rawValue) }
}

/// 고른 언어 — 읽는 화면은 바뀌면 저절로 다시 그려진다
@MainActor
@Observable
final class BizLanguage {
    static let shared = BizLanguage()
    var now: BizLang { didSet { if now != oldValue { FTStore.set("biz-lang", now.rawValue) } } }
    private init() { now = BizLang(rawValue: FTStore.string("biz-lang") ?? "") ?? .ko }
}

/// 네 언어 글 한 줄. 빈 언어는 한국어로 — `Text(BizText("홈", "Home", "ホーム", "首页").now)` · 짧게 `Text(bt("홈", "Home", "ホーム", "首页"))`
struct BizText: Hashable, Decodable {
    var ko: String
    var en: String?
    var ja: String?
    var zh: String?
    init(_ ko: String, _ en: String? = nil, _ ja: String? = nil, _ zh: String? = nil) { self.ko = ko; self.en = en; self.ja = ja; self.zh = zh }

    func text(_ lang: BizLang) -> String {
        switch lang {
        case .ko: ko
        case .en: en ?? ko
        case .ja: ja ?? ko
        case .zh: zh ?? ko
        }
    }
    @MainActor var now: String { text(BizLanguage.shared.now) }
}

@MainActor func bt(_ ko: String, _ en: String? = nil, _ ja: String? = nil, _ zh: String? = nil) -> String { BizText(ko, en, ja, zh).now }
