'use client'

/**
 * 캘린더 모션 도우미 — 스프링(손 놓은 속도 이어받기) · 덮개 열고 닫기 · 모달 잠금(탭바 숨김) · 기기 저장.
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'

/** 스프링 — x 를 to 로(속도 v0 이어받음). 멈추면 onDone. 반환 = 취소. */
export function spring(
  from: number, to: number, v0: number,
  onUpdate: (x: number) => void, onDone?: () => void,
  { stiffness = 380, damping = 36, precision = 0.0006 }: { stiffness?: number; damping?: number; precision?: number } = {},
): () => void {
  let x = from
  let v = v0
  let last = 0
  let raf = 0
  const reduce = typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
  if (reduce) { onUpdate(to); onDone?.(); return () => {} }
  const step = (now: number) => {
    const dt = last ? Math.min(0.034, (now - last) / 1000) : 1 / 60
    last = now
    for (let i = 0; i < 4; i++) {
      const h = dt / 4
      const a = -stiffness * (x - to) - damping * v
      v += a * h
      x += v * h
    }
    if (Math.abs(x - to) < precision && Math.abs(v) < precision * 20) { onUpdate(to); onDone?.(); return }
    onUpdate(x)
    raf = requestAnimationFrame(step)
  }
  raf = requestAnimationFrame(step)
  return () => cancelAnimationFrame(raf)
}

/** 최근 손가락 위치로 속도(px/ms) */
export class Velocity {
  private s: Array<{ t: number; v: number }> = []
  push(v: number) { const t = performance.now(); this.s.push({ t, v }); while (this.s.length > 2 && t - this.s[0].t > 90) this.s.shift() }
  get(): number {
    if (this.s.length < 2) return 0
    const a = this.s[0], b = this.s[this.s.length - 1]
    const dt = b.t - a.t
    return dt > 0 ? (b.v - a.v) / dt : 0
  }
  reset() { this.s = [] }
}

/** 덮개 등장·퇴장 — on 은 마운트 다음 프레임에 true(트랜지션), close() 는 퇴장 뒤 onClosed */
export function useEnterExit(onClosed: () => void, ms = 320): [boolean, () => void] {
  const [on, setOn] = useState(false)
  const t = useRef<number | null>(null)
  const closedRef = useLatest(onClosed)
  useEffect(() => {
    let r2 = 0
    const r1 = requestAnimationFrame(() => { r2 = requestAnimationFrame(() => setOn(true)) })
    return () => { cancelAnimationFrame(r1); cancelAnimationFrame(r2); if (t.current) window.clearTimeout(t.current) }
  }, [])
  const close = useCallback(() => {
    if (t.current) return
    setOn(false)
    t.current = window.setTimeout(() => closedRef.current(), ms)
  }, [ms, closedRef])
  return [on, close]
}

/** 마지막 값을 늘 가리키는 ref(렌더 중엔 안 쓴다 — 레이아웃 효과에서 갱신) */
export function useLatest<T>(v: T) {
  const r = useRef(v)
  useLayoutEffect(() => { r.current = v })
  return r
}

/** 전체 덮개가 떠 있는 동안 직원앱 하단 탭(웹·앱 네이티브)을 숨긴다 — 레이아웃 data-native-nav-blocked 가 modalCount 를 본다 */
export function useModalLock(active = true) {
  useEffect(() => {
    if (!active) return
    const s = useEmployeeUiStore.getState()
    s.pushModal()
    return () => useEmployeeUiStore.getState().popModal()
  }, [active])
}

/** 기기 저장(localStorage) — 못 읽으면 기본값, 못 써도 화면은 돈다 */
export function useDeviceState<T>(key: string, initial: T, valid: (v: unknown) => v is T): [T, (v: T | ((p: T) => T)) => void] {
  const [val, setVal] = useState<T>(initial)
  useEffect(() => {
    try {
      const raw = window.localStorage.getItem(key)
      if (raw) {
        const parsed = JSON.parse(raw) as unknown
        // eslint-disable-next-line react-hooks/set-state-in-effect -- 기기 저장값 복원(첫 렌더는 기본값 — SSR 과 같게)
        if (valid(parsed)) setVal(parsed)
      }
    } catch { /* 저장소 막힘 */ }
  }, [key, valid])
  const set = useCallback((v: T | ((p: T) => T)) => {
    setVal((prev) => {
      const next = typeof v === 'function' ? (v as (p: T) => T)(prev) : v
      try { window.localStorage.setItem(key, JSON.stringify(next)) } catch { /* 저장소 막힘 */ }
      return next
    })
  }, [key])
  return [val, set]
}
