import SwiftUI

/// 색·단추 — 프리티풀 공통(차가운 회색 · 파랑 #3182F6 · 단추 48 / r14 / 17 / 600)
enum Tone {
    static let t1 = Color(hex: 0x191F28)
    static let t2 = Color(hex: 0x4E5968)
    static let t3 = Color(hex: 0x8B95A1)
    static let fill = Color(hex: 0xF2F4F6)
    static let line = Color(hex: 0xE5E8EB)
    static let blue = Color(hex: 0x3182F6)
    static let blueDown = Color(hex: 0x2272EB)
    static let soft = Color(hex: 0xE8F3FF)
    static let red = Color(hex: 0xF04452)
}

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}

struct MainButton: ButtonStyle {
    var sub = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 17, weight: .semibold))
            .foregroundStyle(sub ? Tone.blueDown : .white)
            .frame(maxWidth: .infinity).frame(height: 48)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(sub ? Tone.soft : (c.isPressed ? Tone.blueDown : Tone.blue)))
            .scaleEffect(c.isPressed ? 0.985 : 1)
            .animation(.easeOut(duration: 0.12), value: c.isPressed)
            .contentShape(Rectangle())
    }
}

/// 줄 안의 작은 단추
struct SmallButton: ButtonStyle {
    var main = false
    func makeBody(configuration c: Configuration) -> some View {
        c.label.font(.system(size: 13, weight: .semibold))
            .foregroundStyle(main ? .white : Tone.t2)
            .padding(.horizontal, 12).frame(height: 30)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(main ? Tone.blue : Tone.fill))
            .opacity(c.isPressed ? 0.7 : 1)
            .contentShape(Rectangle())
    }
}
