'use client'

/**
 * 캘린더 덮개 공용 — 포털 층(Layer) · 아래 시트(BSheet: 스크림 · 위로 스르르 · 손잡이 끌어 내리기) · 날짜/시각 바퀴 시트 · 고르기 시트.
 * 녹화 실측: 바퀴 시트 #1D1D1D · 위 r20 · 바퀴 216 · '확인' 46pt(좌우 16 · r6 · 파랑 #3182F6 · 글자 흰색 15 — 261116 노랑 → 파랑).
 */
import { useRef, useState, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { useOcClass } from '@/office/components/employee/office-chat/officeKit'
import { TossIcon } from '@/office/components/employee/office-chat/TossIcon'
import { daysInMonth, ymd } from '@/office/lib/office-chat/calendar'
import { useEnterExit, useModalLock, Velocity } from './motion'
import { Wheel } from './WheelPicker'

export function Layer({ children, z = 140 }: { children: ReactNode; z?: number }) {
  const cls = useOcClass()
  if (typeof document === 'undefined') return null
  return createPortal(
    // role=dialog·aria-modal = 프리티풀 iOS 네이티브 탭바가 '웹 팝업 떠 있음'으로 보고 숨는 표시(다이얼·서랍·일정 폼 위로 탭바가 뜨던 것, 261208)
    <div role="dialog" aria-modal="true" className={`${cls} cal-root cal-layer`} data-pull-refresh-ignore style={{ background: 'transparent', zIndex: z }}>{children}</div>,
    document.body,
  )
}

/** 아래에서 올라오는 시트 — children(close) */
export function BSheet({ onClose, children, z = 150, handle = true, lock = true, maxHeight }: {
  onClose: () => void; children: (close: () => void) => ReactNode; z?: number; handle?: boolean; lock?: boolean; maxHeight?: string
}) {
  const [on, close] = useEnterExit(onClose, 340)
  useModalLock(lock)
  const [dy, setDy] = useState(0)
  const [dragging, setDragging] = useState(false)
  const st = useRef<{ y0: number; id: number } | null>(null)
  const vel = useRef(new Velocity())
  return (
    <Layer z={z}>
      <div className={`cal-scrim${on ? ' on' : ''}`} onClick={close} />
      <div role="dialog" aria-modal="true" className={`cal-bsheet${on ? ' on' : ''}${dragging ? ' drag' : ''}`}
        style={{ ...(on && dy ? { transform: `translateY(${dy}px)` } : null), ...(maxHeight ? { maxHeight } : null) }}>
        <div className="cal-handle-zone" style={{ height: handle ? 20 : 0 }}
          onPointerDown={(e) => { e.currentTarget.setPointerCapture(e.pointerId); st.current = { y0: e.clientY, id: e.pointerId }; vel.current.reset(); vel.current.push(e.clientY); setDragging(true) }}
          onPointerMove={(e) => {
            if (!st.current || st.current.id !== e.pointerId) return
            const d = e.clientY - st.current.y0
            vel.current.push(e.clientY)
            setDy(d >= 0 ? d : -Math.pow(-d, 0.6))
          }}
          onPointerUp={() => {
            if (!st.current) return
            st.current = null
            setDragging(false)
            const v = vel.current.get()
            if (dy > 90 || v > 0.55) { close(); window.setTimeout(() => setDy(0), 360) } else setDy(0)
          }}
          onPointerCancel={() => { st.current = null; setDragging(false); setDy(0) }}>
          {handle && <div className="cal-handle" />}
        </div>
        {children(close)}
      </div>
    </Layer>
  )
}

const pad2 = (n: number) => String(n).padStart(2, '0')

/** 연·월·일 바퀴 + 노랑 확인 */
export function DatePickerSheet({ value, onPick, onClose, z }: { value: string; onPick: (d: string) => void; onClose: () => void; z?: number }) {
  const [y0, m0, d0] = value.split('-').map(Number)
  const [y, setY] = useState(y0)
  const [m, setM] = useState(m0)
  const [d, setD] = useState(d0)
  const base = new Date().getFullYear() - 30
  const years = Array.from({ length: 61 }, (_, i) => base + i)
  const dim = daysInMonth(y, m)
  const day = Math.min(d, dim)
  return (
    <BSheet onClose={onClose} z={z} handle={false}>
      {(close) => (
        <>
          <Wheel columns={[
            { key: 'y', items: years.map((v) => `${v}년`), index: Math.max(0, years.indexOf(y)), onChange: (i) => setY(years[i]), width: 96, align: 'right', label: '연도' },
            { key: 'm', items: Array.from({ length: 12 }, (_, i) => `${i + 1}월`), index: m - 1, onChange: (i) => setM(i + 1), width: 60, loop: true, label: '월' },
            { key: 'd', items: Array.from({ length: dim }, (_, i) => `${i + 1}일`), index: day - 1, onChange: (i) => setD(i + 1), width: 92, align: 'left', inset: 18, loop: true, label: '일' },
          ]} />
          <button type="button" className="cal-confirm" onClick={() => { onPick(ymd(y, m, day)); close() }}>확인</button>
        </>
      )}
    </BSheet>
  )
}

/** 오전/오후 · 시 · 분(5분) 바퀴 — clearLabel 이 있으면 '없음' 단추 */
export function TimePickerSheet({ value, onPick, onClose, clearLabel, z }: { value: string | null; onPick: (t: string | null) => void; onClose: () => void; clearLabel?: string; z?: number }) {
  const [h0, mm0] = (value ?? '09:00').split(':').map(Number)
  const [ap, setAp] = useState(h0 >= 12 ? 1 : 0)
  const [h, setH] = useState(h0 % 12 === 0 ? 12 : h0 % 12)
  const [mi, setMi] = useState(Math.min(11, Math.round(mm0 / 5)))
  const hh = (h % 12) + (ap ? 12 : 0)
  return (
    <BSheet onClose={onClose} z={z} handle={false}>
      {(close) => (
        <>
          <Wheel columns={[
            { key: 'ap', items: ['오전', '오후'], index: ap, onChange: setAp, width: 70, align: 'right', label: '오전 오후' },
            { key: 'h', items: Array.from({ length: 12 }, (_, i) => `${i + 1}`), index: h - 1, onChange: (i) => setH(i + 1), width: 56, loop: true, label: '시' },
            { key: 'm', items: Array.from({ length: 12 }, (_, i) => pad2(i * 5)), index: mi, onChange: setMi, width: 56, align: 'left', loop: true, label: '분' },
          ]} />
          {clearLabel && <button type="button" className="cal-sub-btn" onClick={() => { onPick(null); close() }}>{clearLabel}</button>}
          <button type="button" className="cal-confirm" onClick={() => { onPick(`${pad2(hh)}:${pad2(mi * 5)}`); close() }}>확인</button>
        </>
      )}
    </BSheet>
  )
}

export type Choice<T extends string | number | null> = { value: T; label: string; sub?: string; color?: string }

/** 하나 고르기 — 고른 줄엔 체크 */
export function ChoiceSheet<T extends string | number | null>({ title, options, value, onPick, onClose, z }: {
  title: string; options: Array<Choice<T>>; value: T; onPick: (v: T) => void; onClose: () => void; z?: number
}) {
  return (
    <BSheet onClose={onClose} z={z}>
      {(close) => (
        <>
          <div className="cal-sheet-title" style={{ paddingTop: 4 }}>{title}</div>
          <div style={{ overflowY: 'auto', paddingBottom: 18 }}>
            {options.map((o) => (
              <button key={String(o.value)} type="button" className="cal-list-row" onClick={() => { onPick(o.value); close() }}>
                {o.color && <span style={{ width: 12, height: 12, borderRadius: 6, background: o.color, flexShrink: 0 }} />}
                <span style={{ flex: 1, minWidth: 0 }}>
                  <span style={{ display: 'block', fontWeight: o.value === value ? 700 : 500 }}>{o.label}</span>
                  {o.sub && <span style={{ display: 'block', marginTop: 2, fontSize: 12.5, color: 'var(--c-t3)' }}>{o.sub}</span>}
                </span>
                {o.value === value && <TossIcon name="check" size={20} color="var(--c-blue)" />}
              </button>
            ))}
          </div>
        </>
      )}
    </BSheet>
  )
}

/** 켜고 끄기 단추(iOS) */
export function Switch({ on, onChange, label }: { on: boolean; onChange: (v: boolean) => void; label: string }) {
  return (
    <button type="button" role="switch" aria-checked={on} aria-label={label} className={`cal-switch${on ? ' on' : ''}`} onClick={(e) => { e.stopPropagation(); onChange(!on) }}>
      <i />
    </button>
  )
}
