import UIKit

// Probe with items:[] before sending search items: old apps decode every item as a button.
// Every ack advertises protocol:2, capabilities:[search,button,shield,panel(65+),searchFilters(68+),segments(70+),compose(160+),composeChips(161+)]. Geometry stays web-owned.
// 프리티풀: 원라인 OnelineApp-iOS(-secure 빌드 161) 이 파일 그대로 + compose.returnKey(261219). compose 는 프리티풀 2.2.4(26)부터.
// Search input/clear events contain committed value + valueRevision; echo that revision to
// prevent an asynchronous DOM scan from replacing newer native text. Focus can be an edge-
// triggered focused bool or the existing tokenized GlassFocusSpec for repeated requests.
struct InlineGlassItem: Decodable {
    let id: String
    let label: String
    let kind: String?
    let icon: String?
    let iconKind: String?
    let text: String?
    let selected: Bool?
    let enabled: Bool?
    let tint: String?
    let foreground: String?
    let value: String?
    let valueRevision: Int?
    let placeholder: String?
    let focused: Bool?
    let focus: GlassFocusSpec?
    let maxLength: Int?
    /// 모서리 반지름(웹 px, 261202 골타 계산기 r18) — 없으면 알약(capsule). 옛 웹은 안 보낸다.
    let radius: CGFloat?
    /// 아이콘 크기(pt, 261202 계산기 52 단추 아이콘 28) — 없으면 23.
    let iconSize: CGFloat?
    let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    /// 머리 통유리 판(kind "panel", 빌드 65+ · 261208 유앤미 업무 머리 "탭부터 위에 요소가 통으로 네이티브 글래스") — 판 위 그림·글·밑줄 탭. 좌표는 모두 웹 화면 좌표.
    let art: [InlinePanelArt]?
    let texts: [InlinePanelText]?
    let tabs: InlinePanelTabs?
    /// 검색 알약 안 거르기 아이콘(빌드 68+ · 261208 사장 "홈부분에 인풋 필터링 … 인풋안에 아이콘으로 · ios는 네이티브 글래스로") — 웹 EmpSearchPill 의 label[data-native-filter].
    let filters: [InlineSearchFilter]?
    /// 알약 세그먼트(빌드 70+ · 261208 사장 "유앤미 정산마감탭 이거 네이티브 글래스 아님") — 유리 알약 한 장 안 칸 여러 개(나 | 계정 ⌄ | 전체). 칸 자리는 웹 화면 좌표.
    let segments: [InlineSegment]?
    /// 보내기 단추 달린 유리 글칸(빌드 160 'compose' · 261217 사장 더갤러리 아가씨 찾기 "x필요없고 채팅처럼 옆에 보내기 버튼 · ios는 글래스 네이티브로") —
    /// 돋보기·지우기 없음 · 리턴 = 보내기 · 오른쪽 노란 ↑(sendable 일 때 튀어나옴) 누름 = submit. 커서가 있는 동안 키보드 높이를 웹에 알린다(keyboard{dy}).
    let compose: InlineComposeSpec?
    var isPanel: Bool { kind == "panel" }
    var isSegments: Bool { kind == "segments" }

    var isSearch: Bool { kind == "search" }
    var isEnabled: Bool { enabled ?? true }
    var searchLimit: Int { min(max(maxLength ?? 512, 1), 10_000) }
    var button: GlassButtonSpec? {
        guard kind == nil || kind == "button" else { return nil }
        var result = GlassButtonSpec(id: id, label: label, icon: icon, text: text, tint: tint,
                                    foreground: foreground, enabled: enabled, selected: selected)
        if selected == true {
            result.tint = "#3182f6"
            result.foreground = "#ffffff"
        }
        if iconKind == "shield" && result.image == nil {
            let color = result.foregroundColor ?? .label
            let image = UIImage(systemName: "checkmark.shield", withConfiguration: UIImage.SymbolConfiguration(pointSize: 18, weight: .medium))?
                .withTintColor(color, renderingMode: .alwaysOriginal)
            if let png = image?.pngData() { result.icon = "data:image/png;base64," + png.base64EncodedString() }
        }
        return result.sanitized()
    }

    func frame(in bounds: CGRect, webWidth: CGFloat) -> CGRect? {
        guard !id.isEmpty, id.count <= 150, (kind == nil || kind == "button" || isSearch || isPanel || (isSegments && !(segments ?? []).isEmpty)),
              [x, y, width, height, webWidth].allSatisfy({ $0.isFinite }), webWidth > 0,
              width > 0, height > 0, width <= webWidth, height <= (isPanel ? 600 : 100),
              !isSearch || (width >= 80 && height >= 28 && (valueRevision ?? 0) >= 0),
              focus?.token.isFinite != false else { return nil }
        let scale = bounds.width / webWidth
        guard scale.isFinite, scale > 0 else { return nil }
        let result = CGRect(x: x * scale, y: y * scale, width: width * scale, height: height * scale)
        return bounds.contains(result) ? result : nil
    }
}

struct InlineGlassMessage: Decodable {
    let documentID: String
    let revision: Int
    let dark: Bool
    let width: CGFloat
    let blocked: Bool?
    /// 유리 바탕 칠(빌드 70+ · 261208 사장 "다크모드일때 네이티브 글래스도 다크여야됨") — 웹이 정한다(유앤미 나이트 = 어두운 막).
    /// 판·세그먼트·검색 알약 유리에 tintColor 로 얹는다. 없으면 종전(맑은 판 · 다크 흰 막 0.065).
    let surfaceTint: String?
    let items: [InlineGlassItem]

    static func parse(_ body: Any) -> Self? {
        guard JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body), data.count < 2_000_000,
              let result = try? JSONDecoder().decode(Self.self, from: data),
              !result.documentID.isEmpty, result.documentID.count <= 100,
              result.revision > 0, result.width.isFinite, result.width > 0,
              result.items.count <= 100 else { return nil }
        return result
    }
}

func inlineSearchPrefix(_ value: String, limit: Int) -> String {
    var length = 0
    return String(value.prefix { character in
        length += character.utf16.count
        return length <= limit
    })
}

// MARK: - 보내기 글칸(빌드 160)

struct InlineComposeSpec: Decodable, Equatable {
    let sendable: Bool?
    let tint: String?
    let ink: String?
    /// 웹 칩 판이 글칸 위로 펼쳐져 있나 — 칩(chips)이 없으면 유리를 걷어 웹 판과 한 장으로 잇는다(빌드 160)
    let open: Bool?
    /// 칩 판(빌드 161 'composeChips' · 261217 사장 "아가씨 검색 펼쳐졌을 때도 글래스로 펼쳐지게") — 있으면 앱이 유리 한 장을 위로 키워 칩을 그린다(웹 판은 숨김)
    let chips: [InlineComposeChip]?
    /// 칩 판 최대 높이(웹 px · 위·아래 여백 포함) — 넘치면 판 안에서 스크롤
    let chipsMax: CGFloat?
    /// 맞는 칩이 없을 때 글('없음')
    let empty: String?
    /// 고른 칩 바탕색(웹 파랑 · 텐카페 #5C95FF)
    let chipOn: String?
    /// 리턴 키 글(프리티풀 261219 · 일반 글칸 field = "done"/"next" · 없으면 "send") — 웹 data-native-glass="field"·"compose"
    let returnKey: String?
}

/// 칩 하나 — key = 웹 칩 표지(누르면 chip{id,key}) · sub = 옆 작은 글(든 방) · busy = 주황 글 · dim = 흐림 · on = 고름(파랑)
struct InlineComposeChip: Decodable, Equatable {
    let key: String
    let text: String
    let sub: String?
    let busy: Bool?
    let dim: Bool?
    let on: Bool?
}

// MARK: - 검색 알약 거르기(빌드 68+)

struct InlineSearchFilterOption: Decodable, Equatable {
    let value: String
    let text: String
}

/// 거르기 아이콘 하나 — 아이콘(검정 한 색 PNG → 틀로 칠함) · 켜짐(파랑) · 지금 값 · 고를 항목 · 웹 자리(화면 좌표)
struct InlineSearchFilter: Decodable {
    let key: String
    let label: String?
    let icon: String?
    let on: Bool?
    let value: String
    let options: [InlineSearchFilterOption]
    let x: CGFloat?, y: CGFloat?, width: CGFloat?, height: CGFloat?

    var isValid: Bool { !key.isEmpty && key.count <= 40 && !options.isEmpty && options.count <= 80 && value.count <= 200 }
    /// 메뉴·모양이 같은가(자리는 빼고) — 스크롤마다 메뉴를 다시 만들지 않는다
    func sameLook(_ o: InlineSearchFilter) -> Bool {
        key == o.key && label == o.label && icon == o.icon && on == o.on && value == o.value && options == o.options
    }
}

// MARK: - 알약 세그먼트(빌드 70+)

struct InlineSegment: Decodable {
    let id: String
    let text: String
    let selected: Bool?
    /// 글 뒤 ⌄ (누르면 시트가 열리는 칸 — 계정 고르기)
    let chevron: Bool?
    let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    var isValid: Bool { !id.isEmpty && id.count <= 150 && !text.isEmpty && [x, y, width, height].allSatisfy({ $0.isFinite }) && width > 0 && height > 0 }
}

// MARK: - 머리 통유리 판(빌드 65+)

struct InlinePanelArt: Decodable {
    let src: String
    let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
}

struct InlinePanelText: Decodable {
    let text: String
    let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    let size: CGFloat?
    let weight: Double?
    let color: String?
}

struct InlinePanelTab: Decodable {
    let id: String
    let text: String
    let icon: String?
    let iconOn: String?
}

struct InlinePanelTabs: Decodable {
    let x: CGFloat, y: CGFloat, width: CGFloat, height: CGFloat
    let items: [InlinePanelTab]
    let selected: String?
    let on: String?
    let off: String?
    let bar: String?
    let line: String?
    let size: CGFloat?
    let iconSize: CGFloat?
}

/// 판 그림 풀기 — data:image/png;base64 만 · 글자 수·픽셀 상한 · 같은 글자는 다시 풀지 않는다
enum InlinePanelImage {
    private static let prefix = "data:image/png;base64,"
    private static var cache: [String: UIImage] = [:]
    static func image(_ dataURL: String?, maxChars: Int = 600_000, maxSide: Int = 2400) -> UIImage? {
        guard let dataURL, dataURL.hasPrefix(prefix), dataURL.count <= maxChars else { return nil }
        if let hit = cache[dataURL] { return hit }
        guard let data = Data(base64Encoded: String(dataURL.dropFirst(prefix.count))),
              let image = UIImage(data: data, scale: 3), let cg = image.cgImage,
              cg.width > 0, cg.height > 0, cg.width <= maxSide, cg.height <= maxSide else { return nil }
        if cache.count > 64 { cache.removeAll() }
        cache[dataURL] = image
        return image
    }
}

extension UIFont.Weight {
    /// 웹 무게(100~900) → UIFont 무게
    static func panelWeight(_ w: Double?) -> UIFont.Weight {
        switch w ?? 400 {
        case ..<350: return .light
        case ..<450: return .regular
        case ..<550: return .medium
        case ..<650: return .semibold
        default: return .bold
        }
    }
}
