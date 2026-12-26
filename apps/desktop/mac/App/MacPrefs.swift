import CoreGraphics
import Foundation
import UIKit

/// 이 맥에만 남는 설정. 이름은 1.x 와 같아 그대로 이어진다
@MainActor
enum MacPrefs {
    private static let d = UserDefaults.standard
    static func setUp() {
        d.set(false, forKey: "NSQuitAlwaysKeepsWindows")   // 맥의 창 되살리기는 끈다 — 다시 열 창은 우리가 안다(openRooms)
        d.register(defaults: ["notify": true, "notifySound": true, "notifyBody": true, "autoCheck": true, "textZoom": 1.0]) }

    static var notify: Bool { get { d.bool(forKey: "notify") } set { d.set(newValue, forKey: "notify") } }
    static var sound: Bool { get { d.bool(forKey: "notifySound") } set { d.set(newValue, forKey: "notifySound") } }
    /// 알림에 글 내용을 보일까(끄면 "새 메시지가 왔어요")
    static var preview: Bool { get { d.bool(forKey: "notifyBody") } set { d.set(newValue, forKey: "notifyBody") } }
    static var autoCheck: Bool { get { d.bool(forKey: "autoCheck") } set { d.set(newValue, forKey: "autoCheck") } }

    /// 마지막에 보던 칸 — 다시 켜면 그대로
    static var place: String { get { d.string(forKey: "place") ?? "chat" } set { d.set(newValue, forKey: "place") } }
    static func folded(_ id: String) -> Bool { (d.stringArray(forKey: "folded") ?? []).contains(id) }
    static func fold(_ id: String, _ on: Bool) {
        var all = Set(d.stringArray(forKey: "folded") ?? [])
        if on { all.insert(id) } else { all.remove(id) }
        d.set(all.sorted(), forKey: "folded")
    }
    /// 따로 띄워 둔 톡방 창
    static var openRooms: [String] { get { d.stringArray(forKey: "openRooms") ?? [] } set { d.set(Array(newValue.prefix(12)), forKey: "openRooms") } }
    static var pinned: Set<String> { get { Set(d.stringArray(forKey: "pinnedRooms") ?? []) } set { d.set(Array(newValue.prefix(60)), forKey: "pinnedRooms") } }
    /// 글자 크기(0.9 ~ 1.3)
    static var zoom: Double { get { min(1.3, max(0.9, d.double(forKey: "textZoom"))) } set { d.set(newValue, forKey: "textZoom") } }
    /// 창 자리 · 크기
    static func frame(_ key: String) -> CGRect? {
        guard let s = d.string(forKey: "frame." + key) else { return nil }
        let f = NSCoder.cgRect(for: s)
        return f.width > 200 && f.height > 200 ? f : nil
    }
    static func setFrame(_ key: String, _ f: CGRect) { if f.width > 200, f.height > 200 { d.set(NSCoder.string(for: f), forKey: "frame." + key) } }
}
