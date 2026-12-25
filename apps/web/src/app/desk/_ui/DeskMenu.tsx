'use client'
/** 마우스 자리에 뜨는 오른쪽 클릭 메뉴(PC) — ↑↓ 고르기 · Enter · Esc · 바깥 누르면 닫힘. 창 끝에 닿으면 안쪽으로 민다 */
import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'

export type DeskMenuItem = { key: string; label: string; hint?: string; danger?: boolean; line?: boolean; run: () => void }

export default function DeskMenu({ at, items, onClose, label }: { at: { x: number; y: number }; items: DeskMenuItem[]; onClose: () => void; label: string }) {
  const ref = useRef<HTMLDivElement | null>(null)
  const [pos, setPos] = useState({ left: at.x, top: at.y, up: false })
  const [cur, setCur] = useState(-1)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    const w = el.offsetWidth, h = el.offsetHeight
    const up = at.y + h + 8 > window.innerHeight
    setPos({ left: Math.max(8, Math.min(at.x, window.innerWidth - w - 8)), top: Math.max(8, up ? Math.min(at.y - h, window.innerHeight - h - 8) : at.y), up })
    el.focus({ preventScroll: true })
  }, [at])
  useEffect(() => {
    const close = () => onClose()
    window.addEventListener('blur', close)
    window.addEventListener('resize', close)
    return () => { window.removeEventListener('blur', close); window.removeEventListener('resize', close) }
  }, [onClose])
  const pick = (it: DeskMenuItem) => { onClose(); it.run() }
  return createPortal(
    <div className="desk-menu-back" onMouseDown={onClose} onContextMenu={(e) => { e.preventDefault(); onClose() }}>
      <div ref={ref} role="menu" aria-label={label} tabIndex={-1} className="desk-menu" style={{ left: pos.left, top: pos.top, transformOrigin: pos.up ? '0 100%' : '0 0' }}
        onMouseDown={(e) => e.stopPropagation()} onMouseLeave={() => setCur(-1)}
        onKeyDown={(e) => {
          if (e.key === 'Escape') { e.preventDefault(); e.stopPropagation(); onClose() }
          else if (e.key === 'ArrowDown') { e.preventDefault(); setCur((c) => (c + 1) % items.length) }
          else if (e.key === 'ArrowUp') { e.preventDefault(); setCur((c) => (c <= 0 ? items.length - 1 : c - 1)) }
          else if (e.key === 'Enter' && items[cur]) { e.preventDefault(); pick(items[cur]) }
        }}>
        {items.map((it, i) => (
          <button key={it.key} type="button" role="menuitem" className={`desk-menu-item${it.danger ? ' danger' : ''}${it.line ? ' line' : ''}${cur === i ? ' on' : ''}`}
            onMouseEnter={() => setCur(i)} onClick={() => pick(it)}>
            <span>{it.label}</span>
            {it.hint && <span className="hint">{it.hint}</span>}
          </button>
        ))}
      </div>
    </div>,
    document.body,
  )
}
