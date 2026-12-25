import SwiftUI

// 서랍 · 정리 판 · 프로필 · 파일 미리보기 · 시트는 다른 담당(j)이 만든다. 합칠 때 이 파일을 지운다
@MainActor enum OtDrawer { static func open(roomId: String) { ofToast("서랍은 합친 뒤에 열려요") } }
@MainActor enum OtBoard { static func open(roomId: String, tab: String) { ofToast("정리 판(\(tab))은 합친 뒤에 열려요") } }
@MainActor enum OtProfile { static func show(_ member: OtMember, roomId: String?) { ofToast("\(member.name) 프로필은 합친 뒤에 열려요") } }
@MainActor enum OtPreview { static func open(_ m: OtMessage) { ofToast("미리보기는 합친 뒤에 열려요") } }
@MainActor enum OtSheets {
    static func ask(_ m: OtMessage) { ofToast("AI에게 묻기는 합친 뒤에 열려요") }
    static func summary(roomId: String) { ofToast("AI 정리는 합친 뒤에 열려요") }
    static func reactors(_ m: OtMessage) { ofToast("공감한 사람은 합친 뒤에 열려요") }
    static func bookmarks(roomId: String) { ofToast("책갈피는 합친 뒤에 열려요") }
}
