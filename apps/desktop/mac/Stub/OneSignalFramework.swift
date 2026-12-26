// 맥에는 OneSignal(폰 푸시)이 없다 — 네이티브 공용 코드가 부르는 이름만 맞춰 둔 빈 껍데기. 맥의 새 글 알림은 App/MacNotifier.swift
import Foundation
public enum OneSignal {
    public static func login(_ id: String) {}
    public static func logout() {}
    public static func setConsentGiven(_ on: Bool) {}
    public enum User { public enum pushSubscription { public static var id: String? { nil }; public static func optIn() {}; public static func optOut() {} } }
    public enum Notifications {
        public static var permission: Bool { false }
        public static func requestPermission(_ block: ((Bool) -> Void)? = nil, fallbackToSettings: Bool = false) { block?(false) }
    }
}
