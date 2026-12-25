'use client'
/** 가운데 작은 창(PC) — 아래 단추 48 · r14 · 17/600 · #3182F6 / #E8F3FF + #2272EB. Enter = 주 단추 · Esc·바깥 = 닫기 */
import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { useBackHandler } from '@/office/components/employee/office-chat/chat/chatKit'

export default function DeskDialog({ title, children, ok, okDisabled = false, danger = false, onOk, onClose, cancel = '취소' }: {
  title: string
  children?: ReactNode
  ok: string
  okDisabled?: boolean
  danger?: boolean
  onOk: () => void
  onClose: () => void
  cancel?: string
}) {
  const [out, setOut] = useState(false)
  const okRef = useRef<HTMLButtonElement | null>(null)
  const leave = useCallback((then?: () => void) => {
    setOut((v) => {
      if (!v) window.setTimeout(() => { onClose(); then?.() }, 150)
      return true
    })
  }, [onClose])
  useBackHandler(!out, () => leave())
  useEffect(() => { okRef.current?.focus({ preventScroll: true }) }, [])
  return createPortal(
    <div className={`desk-dim${out ? ' out' : ''}`} onMouseDown={() => leave()}>
      <div role="dialog" aria-modal="true" aria-label={title} className={`desk-dialog${out ? ' out' : ''}`} onMouseDown={(e) => e.stopPropagation()}>
        <div className="desk-dialog-title">{title}</div>
        {children && <div className="desk-dialog-body">{children}</div>}
        <div className="desk-dialog-btns">
          <button type="button" className="desk-btn sub" onClick={() => leave()}>{cancel}</button>
          <button ref={okRef} type="button" className={`desk-btn${danger ? ' danger' : ''}`} disabled={okDisabled} onClick={() => leave(onOk)}>{ok}</button>
        </div>
      </div>
    </div>,
    document.body,
  )
}
