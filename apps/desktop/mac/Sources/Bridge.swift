import Foundation
import WebKit

/// 프로그램 ↔ 웹 다리(Mac 쪽) — 약속은 apps/web/src/app/desk/bridge.ts 한 곳에 적혀 있다(바꾸면 Windows 의 Bridge.cs 와 셋을 같이 고친다).
///
/// 지키는 것
///  · 다리는 freetiful.com 의 **최상위 문서**에만 심는다. iframe·다른 사이트·로그인 화면(카카오·네이버)에는 없다.
///  · 받는 쪽도 다시 본다: 보낸 문서(출처·최상위) → 종류 → 방 번호(uuid) → 글자 길이. 하나라도 어긋나면 버린다.
///  · 웹뷰의 원래 통로(window.webkit)는 우리만 쓰는 따로 떨어진 세계(WKContentWorld)에 있어 페이지 스크립트가 못 본다 —
///    그래서 웹이 이 프로그램을 아이폰 앱(webkit.messageHandlers 로 판정)으로 잘못 알지도 않는다.
///  · 로그인 정보는 어느 쪽으로도 오가지 않는다.
struct NewMessage { let roomId, room, sender, body: String; let count: Int; let mention: Bool }
struct Perms { let talk, calendar, workspace, admin: Bool; let name: String }

enum DeskMessage {
    case ready(page: String, signedIn: Bool)
    case perms(Perms)
    case unread(Int)
    case message(NewMessage)
    case read(roomId: String)
    case openRoom(id: String, name: String, window: Bool)
    case title(id: String?, title: String, sub: String)
    case section(Section, query: String)
    case find, pin, close
    case external(URL)

    static func parse(_ raw: Any) -> DeskMessage? {
        guard let s = raw as? String, s.utf8.count <= 20_000,
              let d = (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any],
              let type = d["type"] as? String else { return nil }
        switch type {
        case "ready":
            let page = d["page"] as? String ?? ""
            guard ["talk", "calendar", "workspace", "admin", "room", "login"].contains(page) else { return nil }
            return .ready(page: page, signedIn: d["signedIn"] as? Bool ?? false)
        case "perms":
            func on(_ k: String) -> Bool { d[k] as? Bool ?? false }
            return .perms(Perms(talk: on("talk"), calendar: on("calendar"), workspace: on("workspace"), admin: on("admin"), name: Clean.text(d["name"], 40)))
        case "unread": return .unread(count(d["count"]))
        case "message":
            guard let id = Clean.room(d["roomId"]) else { return nil }
            return .message(NewMessage(roomId: id, room: Clean.text(d["room"], 80), sender: Clean.text(d["sender"], 60), body: Clean.text(d["body"], 300),
                                       count: max(1, count(d["count"])), mention: d["mention"] as? Bool ?? false))
        case "read":
            guard let id = Clean.room(d["roomId"]) else { return nil }
            return .read(roomId: id)
        case "openRoom":
            guard let id = Clean.room(d["id"]) else { return nil }
            return .openRoom(id: id, name: Clean.text(d["name"], 80), window: d["mode"] as? String == "window")
        case "title":
            return .title(id: Clean.room(d["id"]), title: Clean.text(d["title"], 80), sub: Clean.text(d["sub"], 40))
        case "section":
            guard let s = (d["section"] as? String).flatMap(Section.init(rawValue:)) else { return nil }
            return .section(s, query: String((d["query"] as? String ?? "").prefix(500)))
        case "find": return .find
        case "pin": return .pin
        case "close": return .close
        case "external":
            guard let u = (d["url"] as? String).flatMap({ $0.count <= 4000 ? URL(string: $0) : nil }), ["http", "https"].contains(u.scheme?.lowercased() ?? ""), u.host != nil else { return nil }
            return .external(u)
        default: return nil
        }
    }

    private static func count(_ v: Any?) -> Int { min(9999, max(0, (v as? NSNumber)?.intValue ?? 0)) }
}

enum Clean {
    /// 방·글 번호 = uuid 꼴만
    static func room(_ v: Any?) -> String? {
        guard let s = v as? String, s.count == 36, UUID(uuidString: s) != nil else { return nil }
        return s.lowercased()
    }
    /// 줄바꿈은 빈칸으로 · 보이지 않는 조종 글자(글 방향 뒤집기 포함)는 지움 · 길이 제한
    static func text(_ v: Any?, _ max: Int) -> String {
        guard let s = v as? String else { return "" }
        let out = s.unicodeScalars.compactMap { u -> Character? in
            if u.properties.generalCategory == .control { return " " }
            if (0x202A...0x202E).contains(u.value) || (0x2066...0x2069).contains(u.value) || u.value == 0x200E || u.value == 0x200F { return nil }
            return Character(u)
        }
        return String(String(out).trimmingCharacters(in: .whitespaces).prefix(max))
    }
}

enum Bridge {
    private static let world = WKContentWorld.world(name: "ft-desk")
    private static let limit = 20_000

    static func install(on c: WKUserContentController, handler: WKScriptMessageHandler) {
        // ① 페이지가 보는 것 — __ftDesk(있으면 프로그램 안) · 새 창 열기는 프로그램이 받는다(window.open 이 막힌 것으로 보이지 않게)
        let page = """
        (function () {
          if (location.origin !== \(quoted(Site.origin))) return;
          var say = function (m) { try { window.dispatchEvent(new CustomEvent('ftdesk:post', { detail: JSON.stringify(m) })); } catch (e) {} };
          Object.defineProperty(window, '__ftDesk', { value: Object.freeze({ os: 'mac', version: \(quoted(App.version)), post: say }) });
          var open = window.open;
          window.open = function (url) {
            try {
              var u = new URL(String(url || ''), location.href);
              if (u.protocol === 'https:' || u.protocol === 'http:') {
                say({ type: 'external', url: u.href });
                return { closed: false, opener: null, close: function () {}, focus: function () {}, blur: function () {}, postMessage: function () {} };
              }
            } catch (e) {}
            return open.apply(window, arguments);
          };
        })();
        """
        // ② 우리 세계 — 페이지가 던진 말을 프로그램으로 넘긴다
        let relay = """
        (function () {
          if (location.origin !== \(quoted(Site.origin))) return;
          var h = window.webkit.messageHandlers.desk;
          window.addEventListener('ftdesk:post', function (e) { if (typeof e.detail === 'string' && e.detail.length <= \(limit)) h.postMessage(e.detail); });
        })();
        """
        c.add(handler, contentWorld: world, name: "desk")
        c.addUserScript(WKUserScript(source: relay, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: world))
        c.addUserScript(WKUserScript(source: page, injectionTime: .atDocumentStart, forMainFrameOnly: true, in: .page))
    }

    private static func quoted(_ s: String) -> String {
        let d = (try? JSONSerialization.data(withJSONObject: [s])) ?? Data("[\"\"]".utf8)
        return String(String(decoding: d, as: UTF8.self).dropFirst().dropLast())
    }
}
