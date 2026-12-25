import SwiftUI

/// 홈 묶음 — 웹 (main)/main
@MainActor
enum HomeRoutes {
    static func register() {
        FTRoutes.register("/main", tab: "home") { _ in HomeScreen() }
    }
}
