/**
 * iOS WKWebView 에서 <video> 가 전체화면 플레이어로 튀어나가는 것 방지 (2026-09-21 사장 지시
 * "iOS에서 강제로 영상을 비디오플레이어를 풀화면으로 보여주는게 있는데 그거 수정해줘").
 *
 * 우리 앱에서 <video> 는 QR 카메라 프리뷰(html5-qrcode 가 만든다)뿐이다. iPhone 은 두 조건을 **모두** 만족해야
 * 영상이 제자리에서 논다:
 *   1) 네이티브: WKWebViewConfiguration.allowsInlineMediaPlayback = true   (native-app/ios/WebViewConfig.swift)
 *   2) 웹:      <video playsinline webkit-playsinline muted autoplay>
 * html5-qrcode 는 `video.playsInline = true` 프로퍼티만 건드린다 — 옛 WebKit 은 프로퍼티가 아니라 **속성**을 본다.
 * 그래서 리더 컨테이너 안에 생기는 모든 video 에 속성을 직접 박고, 라이브러리가 나중에 video 를 갈아끼워도
 * (재시작·카메라 전환) 다시 박히도록 MutationObserver 로 지킨다.
 *
 * 일반 브라우저에서는 있으나 없으나 같다 — 속성이 이미 있으면 다시 쓰지 않는다.
 */

const INLINE_ATTRS: ReadonlyArray<[string, string]> = [
  ['playsinline', 'true'],
  ['webkit-playsinline', 'true'],
  ['muted', 'true'],
  ['autoplay', 'true'],
  // 롱프레스 시 iOS 가 '공유/저장' 시트를 띄우는 것도 막는다 — 카메라 프리뷰는 저장할 게 아니다
  ['disablepictureinpicture', 'true'],
]

export function markVideoInline(video: HTMLVideoElement) {
  for (const [k, v] of INLINE_ATTRS) {
    if (!video.hasAttribute(k)) video.setAttribute(k, v)
  }
  try { video.playsInline = true; video.muted = true } catch { /* 옛 WebKit — 속성으로 충분 */ }
}

/**
 * container 안의 현재·미래 video 를 전부 inline 으로 표시. 반환 함수로 감시를 끈다.
 * container 가 아직 없으면(렌더 전) no-op 을 돌려준다 — 호출부는 effect 정리에서 무조건 불러도 된다.
 */
export function keepVideosInline(container: Element | null | undefined): () => void {
  if (!container || typeof MutationObserver === 'undefined') return () => {}
  const apply = () => container.querySelectorAll('video').forEach((v) => markVideoInline(v as HTMLVideoElement))
  apply()
  const mo = new MutationObserver((muts) => {
    for (const m of muts) {
      if (m.type === 'childList' && m.addedNodes.length) { apply(); return }
    }
  })
  mo.observe(container, { childList: true, subtree: true })
  return () => mo.disconnect()
}
