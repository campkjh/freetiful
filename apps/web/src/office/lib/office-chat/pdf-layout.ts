/**
 * PDF 미리보기(chat/PdfView) 쪽 자리·확대 기준점 — 순수 계산(시험: file-preview.test).
 *
 * 확대할 때 손가락(또는 가운데) 밑 지점을 **(쪽 번호, 쪽 안 비율)** 로 잡았다가 새 배율의 쪽 자리로 되돌린다.
 * 예전엔 굴림 위치 전체를 배율로 곱해, 배율과 상관없는 쪽 사이 틈(12px)·위 여백까지 곱해져 뒤쪽 쪽일수록 수백 px 밀렸다(30쪽 2배 ≈ 356px, 리뷰 고침).
 */

/** 쪽 자리 — tops/heights 는 안쪽 판(inner) 기준 · width = 쪽 폭 · offLeft/offTop = 굴림 판 안에서 안쪽 판의 자리(가운데 맞춤 여백) · side = 쪽 왼쪽 여백 */
export type PdfGeo = { tops: number[]; heights: number[]; width: number; offLeft: number; offTop: number; side: number }
/** 기준점 — 쪽 i 의 세로 비율 fy(+ 쪽 밖이면 픽셀 gapY) · 가로 비율 fx(+ 쪽 밖이면 gapX) */
export type PdfAnchor = { i: number; fy: number; gapY: number; fx: number; gapX: number }

/** 쪽 자리 계산 — 쪽 크기(1배 기준 w·h) · 쪽 폭 · 위 여백 · 틈 */
export function pdfTops(sizes: Array<{ w: number; h: number }>, pageW: number, padTop: number, gap: number): { tops: number[]; heights: number[] } {
  const tops: number[] = []
  const heights: number[] = []
  let y = padTop + 8
  for (const s of sizes) {
    const h = (pageW * s.h) / s.w
    tops.push(y)
    heights.push(h)
    y += h + gap
  }
  return { tops, heights }
}

/** 굴림 판 안 좌표(cx = scrollLeft + x, cy = scrollTop + y) → 기준점 */
export function pdfAnchorAt(g: PdfGeo, cx: number, cy: number): PdfAnchor | null {
  if (!g.tops.length || g.width <= 0) return null
  const y = cy - g.offTop
  let i = 0
  for (let k = 0; k < g.tops.length; k++) if (g.tops[k] <= y) i = k
  const top = g.tops[i]
  const h = Math.max(1, g.heights[i])
  let fy: number
  let gapY = 0
  if (y < top) { fy = 0; gapY = y - top } else if (y > top + h) { fy = 1; gapY = y - (top + h) } else fy = (y - top) / h
  const x = cx - g.offLeft - g.side
  let fx: number
  let gapX = 0
  if (x < 0) { fx = 0; gapX = x } else if (x > g.width) { fx = 1; gapX = x - g.width } else fx = x / g.width
  return { i, fy, gapY, fx, gapX }
}

/** 기준점 → 새 배율 자리에서 그 지점의 굴림 판 안 좌표 */
export function pdfPointOf(g: PdfGeo, a: PdfAnchor): { x: number; y: number } {
  const i = Math.min(a.i, g.tops.length - 1)
  return {
    x: g.offLeft + g.side + a.fx * g.width + a.gapX,
    y: g.offTop + (g.tops[i] ?? 0) + a.fy * (g.heights[i] ?? 0) + a.gapY,
  }
}
