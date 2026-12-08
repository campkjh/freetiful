/**
 * 버튼 처리 중 표시(261128 사장 "…하는중 말고 점이 촤라락 도는 로딩").
 * 골든타워(GoltaWorkStyles 가 붙은 화면)에서만 글자를 숨기고 점 3개 물결을 보인다.
 * 다른 가게는 이 CSS 가 없으니 예전 글자 그대로 — 공용 화면에 넣어도 안전.
 * 글자는 화면 읽기용으로 남는다.
 */
export function BusyLabel({ text }: { text: string }) {
  return (
    <span data-busy-label>
      <span className="busy-label-text">{text}…</span>
      <span className="busy-dots" hidden aria-hidden><i /><i /><i /></span>
    </span>
  )
}

export const BUSY_LABEL_CSS = `
[data-busy-label] { display: inline-flex; align-items: center; justify-content: center; }
[data-busy-label] .busy-label-text { position: absolute; width: 1px; height: 1px; overflow: hidden; clip-path: inset(50%); white-space: nowrap; }
[data-busy-label] .busy-dots { display: inline-flex !important; align-items: center; gap: 5px; height: 1em; }
[data-busy-label] .busy-dots i { width: 7px; height: 7px; border-radius: 50%; background: currentColor; opacity: .35; animation: busyDotWave 1s cubic-bezier(.45,0,.55,1) infinite; }
[data-busy-label] .busy-dots i:nth-child(2) { animation-delay: .14s; }
[data-busy-label] .busy-dots i:nth-child(3) { animation-delay: .28s; }
@keyframes busyDotWave { 0%, 70%, 100% { transform: translateY(0) scale(.8); opacity: .35; } 30% { transform: translateY(-4px) scale(1); opacity: 1; } }
@media (prefers-reduced-motion: reduce) { [data-busy-label] .busy-dots i { animation-duration: 2s; } }
`
