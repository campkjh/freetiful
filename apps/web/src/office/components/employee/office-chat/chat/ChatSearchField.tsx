'use client'

import { useCallback, useEffect, useRef, useState, type ReactNode } from 'react'
import { flushSync } from 'react-dom'
import { X } from 'lucide-react'
import { Search } from '@/office/components/employee/jj-mono-icons'

export const CHAT_SEARCH_EXIT_MS = 180

/** iOS 앱 제자리 유리 다리(onelineInlineGlass)가 있나 */
export function hasInlineGlass(): boolean {
  return typeof window !== 'undefined' && !!(window as unknown as { webkit?: { messageHandlers?: { onelineInlineGlass?: unknown } } }).webkit?.messageHandlers?.onelineInlineGlass
}

/**
 * 한 줄 글칸을 iOS 앱 유리 글칸으로(261219 사장 "인풋이나 버튼 등등을 전부 네이티브 리퀴드 글래스로") — input 에 펼쳐 쓴다.
 * 보이는 칸(배경·모서리)이 input 을 감싼 div 면 그 div 에 data-native-search-shell 을 단다(앱 유리가 그 칸을 덮고 웹 칸은 숨김).
 * autoFocus = 앱이면 웹 커서 대신 앱 글칸에 커서(웹 키보드가 먼저 떴다 바뀌지 않게). 앱이 글칸 능력(compose)이 없으면 웹 글칸 그대로.
 * 리턴 키 글은 input 의 enterKeyHint(send·next · 그 밖 완료)를 따른다.
 */
export function glassField(kind: 'field' | 'compose' = 'field', autoFocus = false) {
  return { 'data-native-glass': kind, 'data-native-search-autofocus': autoFocus ? 'true' : undefined, autoFocus: autoFocus && !hasInlineGlass() }
}

/** Keep the search mounted until its exit finishes; cancel a pending exit on reopen. */
export function useChatSearch<T>() {
  const [search, setSearch] = useState<T | null>(null)
  const [closing, setClosing] = useState(false)
  const timer = useRef<ReturnType<typeof setTimeout> | null>(null)
  const previousFocus = useRef<HTMLElement | null>(null)
  useEffect(() => () => { if (timer.current) clearTimeout(timer.current) }, [])
  const open = useCallback((value: T) => {
    if (!timer.current && document.activeElement instanceof HTMLElement) previousFocus.current = document.activeElement
    if (timer.current) clearTimeout(timer.current)
    timer.current = null
    flushSync(() => { setClosing(false); setSearch(value) })
  }, [])
  const close = useCallback((after?: () => void) => {
    if (timer.current) return
    setClosing(true)
    const reduced = window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    timer.current = setTimeout(() => {
      timer.current = null
      setSearch(null)
      setClosing(false)
      after?.()
      if (previousFocus.current?.isConnected) previousFocus.current.focus({ preventScroll: true })
    }, reduced ? 0 : CHAT_SEARCH_EXIT_MS)
  }, [])
  return { search, setSearch, closing, open, close }
}

export function ChatSearchMotion({ closing, children }: { closing: boolean; children: ReactNode }) {
  return <div className="chat-search-motion" data-phase={closing ? 'out' : 'in'} {...((closing ? { inert: '' } : {}) as object)}>
    <style>{`
      .chat-search-motion{display:flex;align-items:center;gap:12px;min-width:0;width:100%;animation:chatSearchIn .2s cubic-bezier(.2,.7,.3,1) both}
      .chat-search-motion[data-phase=out]{animation:chatSearchOut ${CHAT_SEARCH_EXIT_MS}ms ease both;pointer-events:none}
      @keyframes chatSearchIn{from{opacity:0}to{opacity:1}}
      @keyframes chatSearchOut{from{opacity:1}to{opacity:0}}
      @media(prefers-reduced-motion:reduce){.chat-search-motion,.chat-search-motion[data-phase=out]{animation:none}}
    `}</style>
    {children}
  </div>
}

export function ChatSearchField({ value, onChange, label, placeholder = label, autoFocus = false, disabled = false, onNext, onClose, busy = false }: {
  value: string; onChange: (value: string) => void; label: string; placeholder?: string
  autoFocus?: boolean; disabled?: boolean; onNext?: () => void; onClose?: () => void; busy?: boolean
}) {
  const input = useRef<HTMLInputElement>(null)
  const composing = useRef(false)
  const bridge = typeof window !== 'undefined' && !!(window as unknown as { webkit?: { messageHandlers?: { onelineInlineGlass?: unknown } } }).webkit?.messageHandlers?.onelineInlineGlass
  return <div data-native-search-shell className="k-glass chat-search-field" style={{ flex: 1, minWidth: 0, height: 44, borderRadius: 22, display: 'flex', alignItems: 'center', gap: 8, padding: '0 14px', color: 'var(--k-t3)' }}>
    <Search size={18} aria-hidden="true" style={{ flexShrink: 0 }} />
    <input ref={input} data-native-glass="search" data-native-search-autofocus={autoFocus ? 'true' : undefined} type="text" autoFocus={autoFocus && !bridge} disabled={disabled} value={value}
      aria-label={label} placeholder={placeholder} enterKeyHint="search" autoComplete="off" aria-busy={busy}
      onChange={(e) => onChange(e.target.value)}
      onCompositionStart={() => { composing.current = true }} onCompositionEnd={() => { composing.current = false }}
      onKeyDown={(e) => {
        if (composing.current || e.nativeEvent.isComposing || e.keyCode === 229) { e.stopPropagation(); return }
        if (e.key === 'Enter') { e.preventDefault(); onNext?.() }
        if (e.key === 'Escape' && onClose) { e.preventDefault(); e.stopPropagation(); input.current?.blur(); onClose() }
      }}
      style={{ flex: 1, width: 0, minWidth: 0, height: '100%', border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16, letterSpacing: 0 }} />
    <style>{`.chat-search-field:focus-within{outline:2px solid var(--k-blue);outline-offset:2px}`}</style>
    {value && <button type="button" aria-label="검색 지우기" disabled={disabled}
      onMouseDown={(e) => e.preventDefault()} onClick={() => { onChange(''); input.current?.focus() }}
      style={{ flexShrink: 0, border: 0, background: 'transparent', width: 28, height: 32, color: 'var(--k-t3)', display: 'grid', placeItems: 'center', cursor: 'pointer', padding: 0 }}><X size={18} /></button>}
  </div>
}
