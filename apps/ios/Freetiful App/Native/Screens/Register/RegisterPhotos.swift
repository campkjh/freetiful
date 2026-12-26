import SwiftUI
import UIKit

/// 4단계 — 프로필 사진. 4장부터 다음으로 갈 수 있고 그중 하나가 대표
struct RegisterPhotosScreen: View {
    @State private var draft = RegisterDraft.current
    @State private var adding = false
    @Environment(\.ftNav) private var nav
    private var count: Int { draft.r.photos.count }

    var body: some View {
        RegisterStep(step: 4, title: "프로필사진") {
            (Text("마음에 드는 사진을 자유롭게 등록해주세요\n") + Text("필수").font(.ft(15, .semibold)).foregroundStyle(Color.ftBlue) + Text(" 4장 이상 등록 시 다음 버튼이 활성화됩니다"))
                .ft(15, .regular, .ftHint, lh: 1.5)
        } content: {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: FTLayout.shared.isRoomy ? 3 : 2), spacing: 12) {
                addCell
                ForEach(Array(draft.r.photos.enumerated()), id: \.element) { i, name in
                    cell(name, i).transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }
            .mySlide(0)
        } bar: {
            FTButton("다음 (\(count)/4)", enabled: count >= 4) { nav.push("/pro-register/profile") }
        }
    }

    /// 사진 추가 — 회색 면 + 흰 동그라미 파란 더하기
    private var addCell: some View {
        Button(action: add) {
            VStack(spacing: 10) {
                ZStack {
                    Circle().fill(.white).shadow(color: .black.opacity(0.06), radius: 1.5, y: 1)
                    if adding { ProgressView().tint(.ftBlue) } else { FTIcon("lu-Plus", 22, .ftBlue) }
                }
                .frame(width: 44, height: 44)
                (Text("\(count)").foregroundStyle(Color.ftBlue) + Text("/4+").foregroundStyle(Color.ftHint)).font(.ft(13, .semibold)).monospacedDigit()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .aspectRatio(1, contentMode: .fit)
            .ftButtonGlass(Color.ftFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.98))
        .disabled(adding)
        .accessibilityLabel("사진 추가")
        .accessibilityValue("\(count)장")
    }

    private func cell(_ name: String, _ i: Int) -> some View {
        let main = i == draft.mainIndex
        return Color.ftFill.aspectRatio(1, contentMode: .fit)
            .overlay { if let image = draft.thumbs[name] { Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).transition(.opacity) } }
            .animation(.ftOut(0.25), value: draft.thumbs[name] != nil)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            .accessibilityElement().accessibilityLabel(main ? "사진 \(i + 1), 대표" : "사진 \(i + 1)")
            .overlay(alignment: .topLeading) {
                if main {
                    Text("대표").ft(12, .semibold, .white).padding(.horizontal, 10).frame(height: 24).background(Color.ftBlue, in: Capsule())
                        .padding(10).transition(.scale).accessibilityHidden(true)
                }
            }
            .overlay(alignment: .topTrailing) {
                RegisterCross(label: "사진 삭제") { draft.remove(name) }.padding(2)
            }
            .overlay(alignment: .bottom) {
                HStack(spacing: 8) {
                    if !main {
                        Button { FTHaptic.select(); withAnimation(.ftSpring) { draft.r.main = name } } label: {
                            Text("대표설정").ft(12, .semibold, .ftInk2).padding(.horizontal, 12).frame(height: 28).ftButtonGlass(.white.opacity(0.95), in: Capsule())
                                .padding(.vertical, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(FTPress(scale: 0.95))
                        .transition(.scale(scale: 0.8).combined(with: .opacity))
                    }
                    Button { crop(name) } label: {
                        FTIcon("lu-Crop", 13, .ftInk2).frame(width: 28, height: 28).ftButtonGlass(.white.opacity(0.95), in: Circle())
                            .padding(8).contentShape(Rectangle())
                    }
                    .buttonStyle(FTPress(scale: 0.95))
                    .padding(.horizontal, -8)
                    .accessibilityLabel("사진 자르기")
                }
                .padding(.bottom, 2)
            }
    }

    private func add() {
        FTHaptic.tap()
        Task {
            defer { adding = false }
            let picked = await registerPicking({ adding = true }) { await FTPhotos.choose(limit: 30, maxSide: 1200) }
            guard !picked.isEmpty else { return }
            adding = true
            if await !draft.add(picked.map(\.image)) { full() }
        }
    }
    private func crop(_ name: String) {
        FTHaptic.tap()
        guard let image = draft.full(name) else { return }
        RegisterCrop.open(image) { cut in
            Task { if await !draft.replace(name, cut) { full() } }
        }
    }
    private func full() { nav.toast("사진 저장 공간이 부족합니다. 사진을 줄이거나 다시 시도해주세요.", error: true) }
}

/// 사진 · 영상 · 기사 카드 모서리의 검은 동그라미 ×(보이는 것 28 · 누르는 칸 44)
struct RegisterCross: View {
    var size: CGFloat = 28
    let label: String
    let action: () -> Void
    var body: some View {
        Button { FTHaptic.tap(); action() } label: {
            Image(systemName: "xmark").font(.system(size: size * 0.4, weight: .bold)).foregroundStyle(.white)
                .frame(width: size, height: size).ftPhotoGlass(.black.opacity(0.55), in: Circle())
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(FTPress(scale: 0.9))
        .accessibilityLabel(label)
    }
}
