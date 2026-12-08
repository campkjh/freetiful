'use client'

/**
 * 친구 화면에 딸린 판들 — 카톡 아이폰 친구 탭 녹화(261205 사장 "친구부분 ui 를 이거랑 100% 일치하게") 그대로:
 *  · 검색(전체 화면 · 최근 검색 칩 · 전체삭제 · 자동저장 끄기)
 *  · 친구 추가(위에서 내려오는 판 + 가운데 내 QR 카드 + 공유)
 *  · QR 코드(아래 [코드스캔 | 내 프로필] · 앨범 · 내 카드 새로고침/공유/저장)
 *  · 친구 코드로 추가(카톡 'ID로 추가' 자리) · 추천친구(나를 추가한 사람)
 *  · 친구 관리(톱니 › 친구 관리 — 숨긴·차단 친구 관리 · 같은 가게 보기) · 친구 설정(프로필 ⋯ › 친구 설정 — 이름 · 숨기기 · 차단 · 삭제)
 *  · 유리 메뉴(톱니 · 프로필 ⋯ · 소식 ⋯)
 * 카톡에만 있는 것(연락처 · 송금코드 · 멀티프로필 · 캐릭터 그림)은 뺐다. 아이콘은 토스 mono 만. alert/confirm/prompt 대신 화면 안 판.
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { createPortal } from 'react-dom'
import { QRCodeSVG } from 'qrcode.react'
import type { Html5Qrcode } from 'html5-qrcode'
import { GlassCircle, KAvatar, KPage, KToggle, Spinner, TossIcon, useBackHandler, useChatTheme, useChatZLift, useKToast, useLeave } from '@/office/components/employee/office-chat/chat/chatKit'
import { keepVideosInline } from '@/office/lib/utils/inline-video'
import { readLocal, writeLocal, type FriendPerson } from './friendsData'
import { friendCodeFromQr, friendQrText } from './friendsView'

/** 친구 줄에 그릴 사람(목록·검색·관리 공용) */
export type LinePerson = { id: string; name: string; photo: string | null; status?: string | null }

/** 카톡 친구 줄 — 스쿼클 42 · 이름 16 · 상태메시지 13(있을 때) · 줄 높이 ≈ 58 */
export function FriendLine({ p, onOpen, right, size = 42, nameSize = 16, sub, dot = false }: {
  p: LinePerson; onOpen?: () => void; right?: ReactNode; size?: number; nameSize?: number; sub?: string | null; dot?: boolean
}) {
  const line = sub !== undefined ? sub : p.status ?? null
  return (
    <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '0 16px 0 0' }}>
      <button type="button" className="k-row" onClick={onOpen} data-friend-row={p.id}
        style={{ flex: 1, minWidth: 0, minHeight: size + 16, padding: '8px 0 8px 16px', gap: 12, cursor: onOpen ? 'pointer' : 'default' }}>
        <span style={{ position: 'relative', flexShrink: 0, width: size, height: size }}>
          <KAvatar name={p.name} seed={p.id} size={size} photo={p.photo} />
          {dot && <span aria-label="새 소식" style={{ position: 'absolute', top: -1, right: -1, width: 7, height: 7, borderRadius: 4, background: '#FF4B33', boxShadow: '0 0 0 2px var(--k-bg)' }} />}
        </span>
        <span style={{ flex: 1, minWidth: 0 }}>
          <span style={{ display: 'block', fontSize: nameSize, fontWeight: 500, letterSpacing: '-0.3px', lineHeight: 1.3, color: 'var(--k-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{p.name}</span>
          {line ? <span style={{ display: 'block', marginTop: 3, fontSize: 13, lineHeight: 1.3, color: 'var(--k-t3)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{line}</span> : null}
        </span>
      </button>
      {right}
    </div>
  )
}

/** 작은 알약 단추(추가 · 차단 해제 …) */
export function PillButton({ children, onClick, busy = false, tone = 'chip', ...rest }: { children: ReactNode; onClick: () => void; busy?: boolean; tone?: 'chip' | 'blue' } & Record<`data-${string}`, string>) {
  return (
    <button type="button" className="k-press" disabled={busy} onClick={onClick} {...rest}
      style={{ height: 32, padding: '0 14px', borderRadius: 16, border: 0, flexShrink: 0, cursor: 'pointer', fontSize: 14, fontWeight: 600,
        background: tone === 'blue' ? 'var(--k-blue)' : 'var(--k-chip)', color: tone === 'blue' ? '#FFFFFF' : 'var(--k-t1)', opacity: busy ? 0.5 : 1, display: 'inline-flex', alignItems: 'center', gap: 6 }}>
      {busy && <Spinner size={12} color="currentColor" />}{children}
    </button>
  )
}

// ── 유리 메뉴(카톡 톱니 · ⋯) ────────────────────────────────────────────────────

export type GlassMenuItem = { key: string; label: string; danger?: boolean; onClick: () => void }

/** 누른 단추 밑 오른쪽에 붙는 유리 메뉴 — 바깥 누름·뒤로 = 닫힘 */
export function GlassMenu({ pos, items, onClose, z = 240, forceDark }: { pos: { top: number | string; right: number }; items: GlassMenuItem[]; onClose: () => void; z?: number; forceDark?: boolean }) {
  const { cls, dark: themeDark } = useChatTheme()
  const dark = forceDark ?? themeDark
  const zLift = useChatZLift()
  const [out, leave] = useLeave(onClose, 170)
  const [shown, setShown] = useState(false)
  useLayoutEffect(() => { const id = requestAnimationFrame(() => requestAnimationFrame(() => setShown(true))); return () => cancelAnimationFrame(id) }, [])
  useBackHandler(!out, leave)
  if (typeof document === 'undefined') return null
  const on = shown && !out
  return createPortal(
    <div className={cls} data-native-nav-blocked="true" data-pull-refresh-ignore="" onClick={leave}
      style={{ position: 'fixed', inset: 0, zIndex: z + zLift, background: 'transparent', pointerEvents: out ? 'none' : undefined }}>
      <div role="menu" data-glass-menu="" onClick={(e) => e.stopPropagation()}
        style={{ position: 'absolute', top: pos.top, right: pos.right, minWidth: 214, padding: '9px 0', borderRadius: 26,
          background: dark ? 'rgba(86,86,92,.58)' : 'rgba(250,250,252,.80)', color: dark ? '#FFFFFF' : '#191919',
          WebkitBackdropFilter: 'blur(26px) saturate(180%)', backdropFilter: 'blur(26px) saturate(180%)',
          boxShadow: dark ? '0 22px 50px rgba(0,0,0,.45), inset 0 .5px 0 rgba(255,255,255,.25), inset 0 0 0 .5px rgba(255,255,255,.08)' : '0 22px 50px rgba(0,0,0,.16), inset 0 .5px 0 rgba(255,255,255,.95)',
          transformOrigin: 'top right', transform: on ? 'scale(1)' : 'scale(.82)', opacity: on ? 1 : 0,
          transition: out ? 'transform .16s ease, opacity .14s ease' : 'transform .26s cubic-bezier(.2,.9,.3,1.12), opacity .16s ease' }}>
        {items.map((it) => (
          <button key={it.key} type="button" role="menuitem" data-glass-menu-item={it.key}
            onClick={() => { leave(); it.onClick() }}
            style={{ display: 'block', width: '100%', height: 45, padding: '0 26px', border: 0, background: 'transparent', textAlign: 'left', cursor: 'pointer', whiteSpace: 'nowrap',
              fontSize: 16, fontWeight: 500, letterSpacing: '-0.3px', color: it.danger ? '#FF5A4A' : 'inherit', WebkitTapHighlightColor: 'transparent' }}>{it.label}</button>
        ))}
      </div>
    </div>,
    document.body,
  )
}

// ── 가운데 확인 판(window.confirm 대신 — 안드 WebView 무동작) ────────────────────────

export function KAlert({ title, body, ok, danger = false, onOk, onClose }: { title: string; body?: string; ok: string; danger?: boolean; onOk: () => void | Promise<unknown>; onClose: () => void }) {
  const { cls } = useChatTheme()
  const zLift = useChatZLift()
  const [out, leave] = useLeave(onClose, 160)
  const [busy, setBusy] = useState(false)
  useBackHandler(!out, leave)
  if (typeof document === 'undefined') return null
  const btn: CSSProperties = { flex: 1, height: 52, border: 0, background: 'transparent', fontSize: 17, cursor: 'pointer' }
  return createPortal(
    <div className={cls} data-native-nav-blocked="true" role="alertdialog" aria-modal="true" aria-label={title}
      style={{ position: 'fixed', inset: 0, zIndex: 320 + zLift, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 40, background: 'var(--k-scrim)', opacity: out ? 0 : 1, transition: 'opacity .16s ease' }}
      onClick={() => { if (!busy) leave() }}>
      <div className="k-pop" onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 290, borderRadius: 18, background: 'var(--k-sheet)', overflow: 'hidden', boxShadow: 'var(--k-shadow)' }}>
        <div style={{ padding: '22px 20px 18px', textAlign: 'center' }}>
          <div style={{ fontSize: 17, fontWeight: 700, color: 'var(--k-t1)', wordBreak: 'keep-all' }}>{title}</div>
          {body && <div style={{ marginTop: 8, fontSize: 14, lineHeight: 1.5, color: 'var(--k-t2)', wordBreak: 'keep-all' }}>{body}</div>}
        </div>
        <div style={{ display: 'flex', borderTop: '1px solid var(--k-line)' }}>
          <button type="button" disabled={busy} onClick={leave} style={{ ...btn, color: 'var(--k-t2)', fontWeight: 500 }}>취소</button>
          <span aria-hidden style={{ width: 1, background: 'var(--k-line)' }} />
          <button type="button" disabled={busy} data-alert-ok="" onClick={async () => {
            if (busy) return
            setBusy(true)
            try { await onOk(); leave() } catch { setBusy(false) }
          }} style={{ ...btn, color: danger ? 'var(--k-red)' : 'var(--k-blue)', fontWeight: 700 }}>{busy ? <Spinner size={16} color="currentColor" /> : ok}</button>
        </div>
      </div>
    </div>,
    document.body,
  )
}

// ── 검색(카톡: 전체 화면 · 최근 검색) ──────────────────────────────────────────────

type Recent = { kind: 'person'; id: string; name: string; photo: string | null } | { kind: 'text'; q: string }
const recentKey = (me: string) => `chat-friends-recent:${me}`
const recentOffKey = (me: string) => `chat-friends-recent-off:${me}`

export function FriendSearch({ me, people, topInset, bottomPad = 'calc(24px + var(--oneline-native-nav-h, 0px))', onOpen, onScan, onClose }: {
  me: string
  people: Array<LinePerson & { realName?: string; sub?: string | null }>
  /** 판 위 띠(상태바) 높이 — 가게 머리와 같은 값 */
  topInset: string
  /** 목록 밑 여백 — 아래 탭바에 마지막 줄이 가리지 않게(친구 화면과 같은 값) */
  bottomPad?: string
  onOpen: (id: string) => void
  onScan: () => void
  onClose: () => void
}) {
  const [q, setQ] = useState('')
  const [recent, setRecent] = useState<Recent[]>(() => readLocal<Recent[]>(recentKey(me), []))
  const [off, setOff] = useState<boolean>(() => readLocal<boolean>(recentOffKey(me), false))
  const inputRef = useRef<HTMLInputElement | null>(null)
  useBackHandler(true, onClose)
  useEffect(() => { const t = window.setTimeout(() => inputRef.current?.focus(), 60); return () => window.clearTimeout(t) }, [])
  const saveRecent = (r: Recent) => {
    if (off) return
    const same = (x: Recent) => (x.kind === 'person' && r.kind === 'person' ? x.id === r.id : x.kind === 'text' && r.kind === 'text' ? x.q === r.q : false)
    const next = [r, ...recent.filter((x) => !same(x))].slice(0, 12)
    setRecent(next); writeLocal(recentKey(me), next)
  }
  const drop = (i: number) => { const next = recent.filter((_, j) => j !== i); setRecent(next); writeLocal(recentKey(me), next) }
  const t = q.trim().toLowerCase()
  const hits = t ? people.filter((p) => p.name.toLowerCase().includes(t) || (p.realName ?? '').toLowerCase().includes(t) || (p.sub ?? '').toLowerCase().includes(t) || (p.status ?? '').toLowerCase().includes(t)) : []
  return (
    <div data-friend-search="" style={{ position: 'absolute', inset: 0, zIndex: 30, background: 'var(--k-bg)', display: 'flex', flexDirection: 'column' }}>
      <div style={{ flexShrink: 0, display: 'flex', alignItems: 'center', gap: 12, padding: `calc(10px + ${topInset}) 16px 10px` }}>
        <label style={{ flex: 1, minWidth: 0, height: 38, borderRadius: 12, background: 'var(--k-input)', display: 'flex', alignItems: 'center', gap: 6, padding: '0 8px 0 10px', color: 'var(--k-t3)' }}>
          <TossIcon name="search" size={18} />
          <input ref={inputRef} value={q} onChange={(e) => setQ(e.target.value)} placeholder="검색" aria-label="친구 검색" enterKeyHint="search"
            onKeyDown={(e) => { if (e.key === 'Enter' && q.trim()) saveRecent({ kind: 'text', q: q.trim() }) }}
            style={{ flex: 1, minWidth: 0, height: '100%', border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
          {q ? (
            <button type="button" aria-label="지우기" onClick={() => { setQ(''); inputRef.current?.focus() }} style={{ width: 28, height: 28, border: 0, borderRadius: 14, background: 'transparent', color: 'var(--k-t3)', display: 'grid', placeItems: 'center', cursor: 'pointer' }}>
              <span style={{ width: 18, height: 18, borderRadius: 9, background: 'var(--k-t4)', color: 'var(--k-bg)', display: 'grid', placeItems: 'center' }}><TossIcon name="close" size={12} /></span>
            </button>
          ) : (
            <button type="button" aria-label="QR 코드 스캔" onClick={onScan} style={{ width: 30, height: 30, border: 0, background: 'transparent', color: 'var(--k-t2)', display: 'grid', placeItems: 'center', cursor: 'pointer' }}>
              <TossIcon name="scan" size={20} />
            </button>
          )}
        </label>
        <button type="button" onClick={onClose} data-friend-search-cancel="" style={{ border: 0, background: 'transparent', padding: 0, fontSize: 16, color: 'var(--k-t1)', cursor: 'pointer', flexShrink: 0 }}>취소</button>
      </div>
      <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', paddingBottom: bottomPad }}>
        {!t ? (
          <div style={{ margin: '6px 12px 0', borderRadius: 18, background: 'var(--k-card)', padding: '15px 14px 14px' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
              <span style={{ flex: 1, fontSize: 15, fontWeight: 700, color: 'var(--k-t1)' }}>최근 검색</span>
              {recent.length > 0 && !off && <button type="button" onClick={() => { setRecent([]); writeLocal(recentKey(me), []) }} style={linkBtn}>전체삭제</button>}
              {recent.length > 0 && !off && <span aria-hidden style={{ width: 1, height: 11, background: 'var(--k-line)' }} />}
              <button type="button" data-recent-toggle="" onClick={() => { const v = !off; setOff(v); writeLocal(recentOffKey(me), v) }} style={linkBtn}>{off ? '자동저장 켜기' : '자동저장 끄기'}</button>
            </div>
            {off ? <div style={{ marginTop: 12, fontSize: 13, color: 'var(--k-t4)' }}>검색어 자동저장 기능이 꺼져 있습니다.</div>
              : recent.length === 0 ? <div style={{ marginTop: 12, fontSize: 13, color: 'var(--k-t4)' }}>최근 검색 내역이 없습니다.</div>
              : (
                <div style={{ marginTop: 12, display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                  {recent.map((r, i) => (
                    <span key={r.kind === 'person' ? `p:${r.id}` : `t:${r.q}`} style={{ height: 32, borderRadius: 16, background: 'var(--k-chip)', display: 'inline-flex', alignItems: 'center', gap: 6, padding: r.kind === 'person' ? '0 4px 0 5px' : '0 4px 0 12px', maxWidth: '100%' }}>
                      <button type="button" onClick={() => { if (r.kind === 'person') onOpen(r.id); else setQ(r.q) }}
                        style={{ border: 0, background: 'transparent', padding: 0, display: 'inline-flex', alignItems: 'center', gap: 6, minWidth: 0, cursor: 'pointer', color: 'var(--k-t1)', fontSize: 14 }}>
                        {r.kind === 'person' && <KAvatar name={r.name} seed={r.id} size={22} photo={r.photo} />}
                        <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', maxWidth: 140 }}>{r.kind === 'person' ? r.name : r.q}</span>
                      </button>
                      <button type="button" aria-label="최근 검색에서 지우기" onClick={() => drop(i)} style={{ width: 24, height: 24, border: 0, background: 'transparent', color: 'var(--k-t3)', display: 'grid', placeItems: 'center', cursor: 'pointer' }}><TossIcon name="close" size={13} /></button>
                    </span>
                  ))}
                </div>
              )}
          </div>
        ) : (
          <>
            <div style={{ padding: '14px 16px 6px', fontSize: 14, fontWeight: 600, color: 'var(--k-t2)' }}>친구 {hits.length}</div>
            {hits.length === 0 ? <div style={{ padding: '40px 16px', textAlign: 'center', fontSize: 14, color: 'var(--k-t4)' }}>&lsquo;{q.trim()}&rsquo; 검색 결과가 없습니다.</div>
              : hits.map((p) => <FriendLine key={p.id} p={p} onOpen={() => { saveRecent({ kind: 'person', id: p.id, name: p.name, photo: p.photo }); onOpen(p.id) }} />)}
          </>
        )}
      </div>
    </div>
  )
}
const linkBtn: CSSProperties = { border: 0, background: 'transparent', padding: 0, fontSize: 13, color: 'var(--k-t3)', cursor: 'pointer' }

// ── 내 QR 카드(카톡 노란 카드 자리 — 캐릭터 대신 내 사진) ─────────────────────────────

const CARD_BG = '#F7E8CB'
function MyQrCard({ me, code, big = false, onClick }: { me: LinePerson; code: string | null; big?: boolean; onClick?: () => void }) {
  const qr = code ? <QRCodeSVG value={friendQrText(code)} size={big ? 104 : 176} level="M" fgColor="#191919" bgColor="#FFFFFF" /> : <Spinner size={18} color="#191919" />
  if (!big) {
    return (
      <button type="button" onClick={onClick} data-my-qr-card="" aria-label="내 QR 코드 크게 보기"
        style={{ width: 236, border: 0, borderRadius: 18, background: CARD_BG, padding: '16px 16px 16px', textAlign: 'left', cursor: 'pointer', boxShadow: '0 16px 40px rgba(0,0,0,.35)' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 8 }}>
          <span style={{ flex: 1, minWidth: 0 }}>
            <span style={{ display: 'block', fontSize: 16, fontWeight: 700, color: '#191919', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{me.name}</span>
            <span data-my-friend-code="" style={{ display: 'block', marginTop: 2, fontSize: 13, color: '#4A4A4A', letterSpacing: '.3px' }}>{code ?? '······'}</span>
          </span>
          <KAvatar name={me.name} seed={me.id} size={40} photo={me.photo} />
        </div>
        <div style={{ marginTop: 12, borderRadius: 12, background: '#FFFFFF', padding: 14, display: 'grid', placeItems: 'center', minHeight: 204 }}>{qr}</div>
      </button>
    )
  }
  return (
    <div data-my-qr-card="" style={{ position: 'relative', width: 272, height: 334, borderRadius: 22, background: CARD_BG, overflow: 'hidden' }}>
      <div style={{ position: 'absolute', left: 24, top: 24, right: 24 }}>
        <div style={{ fontSize: 19, fontWeight: 700, color: '#191919', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{me.name}</div>
        <div data-my-friend-code="" style={{ marginTop: 3, fontSize: 14, color: '#3A3A3A', letterSpacing: '.3px' }}>{code ?? '······'}</div>
      </div>
      <div style={{ position: 'absolute', left: 34, top: 108 }}><KAvatar name={me.name} seed={me.id} size={132} photo={me.photo} /></div>
      <div style={{ position: 'absolute', right: 14, bottom: 14, borderRadius: 10, background: '#FFFFFF', padding: 8 }}>{qr}</div>
    </div>
  )
}

async function shareCode(code: string | null, toast: (t: string) => void) {
  if (!code) return
  const text = `원라인 친구 코드 ${code}\n채팅 › 친구 › 친구 추가 › 친구 코드로 추가에 넣어 주세요.`
  try {
    const nav = navigator as Navigator & { share?: (d: ShareData) => Promise<void> }
    if (nav.share) { await nav.share({ text }); return }
  } catch (e) { if ((e as Error)?.name === 'AbortError') return }
  try { await navigator.clipboard.writeText(code); toast('친구 코드를 복사했어요') } catch { toast(`내 친구 코드 ${code}`) }
}

// ── 친구 추가(위에서 내려오는 판) ────────────────────────────────────────────────

export function AddFriendTop({ me, code, recommendN, onQr, onCode, onRecommend, onClose }: {
  me: LinePerson; code: string | null; recommendN: number
  onQr: (mode: 'scan' | 'me') => void; onCode: () => void; onRecommend: () => void; onClose: () => void
}) {
  const { cls } = useChatTheme()
  const zLift = useChatZLift()
  const [out, leave] = useLeave(onClose, 240)
  const [shown, setShown] = useState(false)
  const [toastNode, toast] = useKToast()
  useLayoutEffect(() => { const id = requestAnimationFrame(() => requestAnimationFrame(() => setShown(true))); return () => cancelAnimationFrame(id) }, [])
  useBackHandler(!out, leave)
  if (typeof document === 'undefined') return null
  const on = shown && !out
  const go = (f: () => void) => { leave(); window.setTimeout(f, 0) }
  const item = (icon: 'scan' | 'key' | 'userPlus', label: string, run: () => void, badge = 0, key = label) => (
    <button key={key} type="button" className="k-press" onClick={run} data-friend-add-item={icon}
      style={{ flex: 1, minWidth: 0, height: 78, border: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 9, cursor: 'pointer' }}>
      <span style={{ position: 'relative', display: 'flex' }}>
        <TossIcon name={icon} size={27} />
        {badge > 0 && <span style={{ position: 'absolute', top: -4, right: -9, minWidth: 16, height: 16, borderRadius: 8, padding: '0 4px', background: '#FF4B33', color: '#FFFFFF', fontSize: 10.5, fontWeight: 700, display: 'grid', placeItems: 'center' }}>{badge > 99 ? '99+' : badge}</span>}
      </span>
      <span style={{ fontSize: 13.5, fontWeight: 500, letterSpacing: '-0.3px' }}>{label}</span>
    </button>
  )
  return createPortal(
    <div className={cls} data-native-nav-blocked="true" data-pull-refresh-ignore="" data-friend-add-top="" style={{ position: 'fixed', inset: 0, zIndex: 200 + zLift, pointerEvents: out ? 'none' : undefined }}>
      <div onClick={leave} style={{ position: 'absolute', inset: 0, background: 'rgba(0,0,0,.62)', opacity: on ? 1 : 0, transition: 'opacity .24s ease' }} />
      <div role="dialog" aria-modal="true" aria-label="친구 추가"
        style={{ position: 'absolute', left: 0, right: 0, top: 0, background: 'var(--k-sheet)', paddingTop: 'env(safe-area-inset-top, 0px)',
          transform: on ? 'translate3d(0,0,0)' : 'translate3d(0,-100%,0)', transition: out ? 'transform .2s cubic-bezier(.45,0,.85,.45)' : 'transform .3s cubic-bezier(.2,.85,.25,1)' }}>
        <div style={{ position: 'relative', height: 60, display: 'flex', alignItems: 'center', padding: '0 16px' }}>
          <GlassCircle icon="close" label="닫기" size={44} iconSize={22} onClick={leave} />
          <span style={{ position: 'absolute', left: 80, right: 80, textAlign: 'center', fontSize: 17, fontWeight: 700, color: 'var(--k-t1)', pointerEvents: 'none' }}>친구 추가</span>
        </div>
        <div style={{ display: 'flex', padding: '4px 8px 14px' }}>
          {item('scan', 'QR코드', () => go(() => onQr('scan')))}
          {item('key', '친구 코드', () => go(onCode))}
          {item('userPlus', '추천친구', () => go(onRecommend), recommendN)}
        </div>
      </div>
      <div style={{ position: 'absolute', left: 0, right: 0, top: 'calc(env(safe-area-inset-top, 0px) + 168px)', bottom: 0, display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 22, pointerEvents: 'none',
        opacity: on ? 1 : 0, transform: on ? 'scale(1)' : 'scale(.94)', transition: 'opacity .24s ease, transform .3s cubic-bezier(.2,.85,.25,1)' }}>
        <div style={{ pointerEvents: 'auto' }}><MyQrCard me={me} code={code} onClick={() => go(() => onQr('me'))} /></div>
        <button type="button" aria-label="내 친구 코드 공유" onClick={() => void shareCode(code, toast)}
          style={{ pointerEvents: 'auto', width: 58, height: 58, borderRadius: 29, border: 0, background: 'rgba(20,20,22,.88)', color: '#FFFFFF', display: 'grid', placeItems: 'center', cursor: 'pointer', boxShadow: 'inset 0 0 0 .5px rgba(255,255,255,.12)' }}>
          <TossIcon name="share" size={24} />
        </button>
      </div>
      {toastNode}
    </div>,
    document.body,
  )
}

// ── QR 코드(카톡: 코드스캔 · 내 프로필) ─────────────────────────────────────────────

const READER_ID = 'friend-qr-reader'
async function createScanner(elementId: string): Promise<Html5Qrcode> {
  const { Html5Qrcode, Html5QrcodeSupportedFormats } = await import('html5-qrcode')
  return new Html5Qrcode(elementId, { verbose: false, formatsToSupport: [Html5QrcodeSupportedFormats.QR_CODE] })
}
function stopScanner(s: Html5Qrcode | null) {
  if (!s) return
  // stop() 은 카메라가 안 켜졌으면 약속 없이 바로 던진다(BarQrScanner 머리) — 동기 예외까지 삼킨다
  try { void s.stop().then(() => s.clear()).catch(() => {}) } catch { try { s.clear() } catch { /* 그만 */ } }
}

export function FriendQrScreen({ initial, me, code, onAdd, onDm, onRefresh, onClose }: {
  initial: 'scan' | 'me'
  me: LinePerson; code: string | null
  onAdd: (code: string) => Promise<FriendPerson>
  onDm: (p: FriendPerson) => void
  onRefresh: () => void
  onClose: () => void
}) {
  const zLift = useChatZLift()
  const { cls } = useChatTheme()
  const [mode, setMode] = useState<'scan' | 'me'>(initial)
  const [out, leave] = useLeave(onClose, 220)
  const [shown, setShown] = useState(false)
  const [phase, setPhase] = useState<'starting' | 'scanning' | 'camera_error'>('starting')
  const [found, setFound] = useState<FriendPerson | null>(null)
  const [busy, setBusy] = useState(false)
  const [spin, setSpin] = useState(0)
  const [toastNode, toast] = useKToast()
  const scannerRef = useRef<Html5Qrcode | null>(null)
  const doneRef = useRef(false)
  const qrBox = useRef<HTMLDivElement | null>(null)
  useLayoutEffect(() => { const id = requestAnimationFrame(() => requestAnimationFrame(() => setShown(true))); return () => cancelAnimationFrame(id) }, [])
  useBackHandler(!out, () => { if (found) setFound(null); else leave() })

  const resume = () => {
    doneRef.current = false
    try { scannerRef.current?.resume() } catch { /* 사진으로 읽은 뒤면 카메라가 없다 */ }
  }
  const hit = useCallback(async (text: string) => {
    if (doneRef.current) return
    doneRef.current = true
    try { scannerRef.current?.pause(true) } catch { /* 이미 멈춤 */ }
    const c = friendCodeFromQr(text)
    if (!c) { toast('친구 QR 코드가 아니에요'); window.setTimeout(resume, 900); return }
    setBusy(true)
    try { setFound(await onAdd(c)) } catch (e) { toast(e instanceof Error ? e.message : '추가하지 못했어요'); window.setTimeout(resume, 900) } finally { setBusy(false) }
  }, [onAdd, toast])

  useEffect(() => {
    if (mode !== 'scan' || !shown) return
    let cancelled = false
    doneRef.current = false
    setPhase('starting')
    const stopInline = keepVideosInline(document.getElementById(READER_ID))
    void (async () => {
      try {
        const inst = await createScanner(READER_ID)
        if (cancelled) return
        scannerRef.current = inst
        await inst.start({ facingMode: 'environment' }, { fps: 10, qrbox: { width: 240, height: 240 } }, (d) => { void hit(d) }, () => {})
        if (!cancelled) setPhase('scanning')
      } catch { if (!cancelled) setPhase('camera_error') }
    })()
    return () => { cancelled = true; stopInline(); const s = scannerRef.current; scannerRef.current = null; stopScanner(s) }
  }, [mode, shown, hit])

  const onPick = async (file: File) => {
    try {
      const s = scannerRef.current ?? await createScanner(READER_ID)
      scannerRef.current = s
      doneRef.current = false
      await hit(await s.scanFile(file, false))
    } catch { toast('사진에서 QR 코드를 찾지 못했어요') }
  }

  const saveQr = async () => {
    const svg = qrBox.current?.querySelector('svg')
    if (!svg || !code) return
    try {
      const xml = new XMLSerializer().serializeToString(svg)
      const img = new Image()
      img.src = `data:image/svg+xml;charset=utf-8,${encodeURIComponent(xml)}`
      await img.decode()
      const c = document.createElement('canvas')
      c.width = 720; c.height = 720
      const g = c.getContext('2d')
      if (!g) return
      g.fillStyle = '#FFFFFF'; g.fillRect(0, 0, 720, 720); g.drawImage(img, 40, 40, 640, 640)
      const blob: Blob | null = await new Promise((r) => c.toBlob(r, 'image/png'))
      if (!blob) return
      const file = new File([blob], `friend-qr-${code}.png`, { type: 'image/png' })
      const nav = navigator as Navigator & { canShare?: (d: ShareData) => boolean; share?: (d: ShareData) => Promise<void> }
      if (nav.canShare?.({ files: [file] }) && nav.share) { await nav.share({ files: [file] }); return }
      const a = document.createElement('a')
      a.href = URL.createObjectURL(blob); a.download = file.name
      document.body.appendChild(a); a.click(); a.remove()
      window.setTimeout(() => URL.revokeObjectURL(a.href), 4000)
      toast('QR 코드를 저장했어요')
    } catch (e) { if ((e as Error)?.name !== 'AbortError') toast('저장하지 못했어요') }
  }

  if (typeof document === 'undefined') return null
  const on = shown && !out
  const glassBtn: CSSProperties = { border: 0, cursor: 'pointer', color: '#FFFFFF', background: 'rgba(255,255,255,.10)', WebkitBackdropFilter: 'blur(14px)', backdropFilter: 'blur(14px)', boxShadow: 'inset 0 .5px 0 rgba(255,255,255,.28), inset 0 0 0 .5px rgba(255,255,255,.10)' }
  return createPortal(
    <div className={cls} data-native-nav-blocked="true" data-pull-refresh-ignore="" data-friend-qr={mode}
      style={{ position: 'fixed', inset: 0, zIndex: 230 + zLift, background: '#000000', color: '#FFFFFF', display: 'flex', flexDirection: 'column',
        transform: on ? 'translate3d(0,0,0)' : 'translate3d(0,100%,0)', transition: out ? 'transform .2s cubic-bezier(.45,0,.85,.45)' : 'transform .3s cubic-bezier(.2,.85,.25,1)' }}>
      <div style={{ position: 'relative', zIndex: 2, flexShrink: 0, height: 'calc(64px + env(safe-area-inset-top, 0px))', paddingTop: 'env(safe-area-inset-top, 0px)', display: 'flex', alignItems: 'center', padding: '0 16px' }}>
        <button type="button" aria-label="닫기" onClick={leave} style={{ ...glassBtn, width: 44, height: 44, borderRadius: 22, display: 'grid', placeItems: 'center', marginTop: 'env(safe-area-inset-top, 0px)' }}><TossIcon name="close" size={22} /></button>
        <span style={{ position: 'absolute', left: 80, right: 80, top: 'env(safe-area-inset-top, 0px)', height: 64, display: 'flex', alignItems: 'center', justifyContent: 'center', fontSize: 17, fontWeight: 700, pointerEvents: 'none' }}>QR 코드</span>
        {mode === 'scan' && (
          <label style={{ ...glassBtn, marginLeft: 'auto', marginTop: 'env(safe-area-inset-top, 0px)', height: 36, borderRadius: 18, padding: '0 14px', display: 'inline-flex', alignItems: 'center', gap: 6, fontSize: 14, fontWeight: 600 }}>
            <TossIcon name="picture" size={17} />앨범
            <input type="file" accept="image/*" style={{ display: 'none' }} onChange={(e) => { const f = e.target.files?.[0]; e.target.value = ''; if (f) void onPick(f) }} />
          </label>
        )}
      </div>

      {mode === 'scan' ? (
        <div style={{ position: 'relative', flex: 1, minHeight: 0, overflow: 'hidden', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <div id={READER_ID} style={{ width: '100%', maxWidth: 520 }} />
          {phase !== 'camera_error' && (
            <div aria-hidden style={{ position: 'absolute', left: '50%', top: '46%', width: 244, height: 244, transform: 'translate(-50%,-50%)', pointerEvents: 'none' }}>
              {(['tl', 'tr', 'bl', 'br'] as const).map((k) => (
                <span key={k} style={{ position: 'absolute', width: 38, height: 38, borderColor: '#FFFFFF', borderStyle: 'solid', borderWidth: 0,
                  ...(k[0] === 't' ? { top: 0, borderTopWidth: 4 } : { bottom: 0, borderBottomWidth: 4 }), ...(k[1] === 'l' ? { left: 0, borderLeftWidth: 4 } : { right: 0, borderRightWidth: 4 }),
                  [`border${k[0] === 't' ? 'Top' : 'Bottom'}${k[1] === 'l' ? 'Left' : 'Right'}Radius`]: 22 } as CSSProperties} />
              ))}
            </div>
          )}
          <div style={{ position: 'absolute', left: 24, right: 24, top: 'calc(46% + 148px)', textAlign: 'center', fontSize: 15, lineHeight: 1.5, color: 'rgba(255,255,255,.9)', wordBreak: 'keep-all', pointerEvents: 'none' }}>
            {phase === 'camera_error' ? '카메라를 열지 못했어요. 앨범에서 QR 이미지를 골라 주세요.' : busy ? '친구를 찾는 중…' : 'QR코드를 스캔하거나 QR 이미지를 업로드 해보세요.'}
          </div>
        </div>
      ) : (
        <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', display: 'flex', flexDirection: 'column', alignItems: 'center', padding: '22px 24px 0' }}>
          <div style={{ fontSize: 14.5, color: 'rgba(255,255,255,.86)', textAlign: 'center', wordBreak: 'keep-all' }}>아래 코드로 상대방이 나를 친구로 추가할 수 있습니다.</div>
          <div ref={qrBox} style={{ marginTop: 'clamp(28px, 9vh, 84px)' }}><MyQrCard big me={me} code={code} /></div>
          <div style={{ marginTop: 40, display: 'flex', gap: 44 }}>
            <button type="button" aria-label="새로고침" onClick={() => { setSpin((n) => n + 1); onRefresh() }} style={qrIcon}>
              <span style={{ display: 'flex', transform: `rotate(${spin * 360}deg)`, transition: 'transform .6s ease' }}><TossIcon name="refresh" size={26} /></span>
            </button>
            <button type="button" aria-label="공유" onClick={() => void shareCode(code, toast)} style={qrIcon}><TossIcon name="share" size={26} /></button>
            <button type="button" aria-label="QR 코드 저장" onClick={() => void saveQr()} style={qrIcon}><TossIcon name="download" size={26} /></button>
          </div>
        </div>
      )}

      <div style={{ position: 'relative', zIndex: 2, flexShrink: 0, display: 'flex', justifyContent: 'center', padding: '14px 0 calc(22px + env(safe-area-inset-bottom, 0px))' }}>
        <div role="tablist" aria-label="QR 코드" style={{ height: 48, borderRadius: 24, padding: 4, display: 'flex', gap: 2, background: 'rgba(255,255,255,.10)', boxShadow: 'inset 0 .5px 0 rgba(255,255,255,.16)', WebkitBackdropFilter: 'blur(16px)', backdropFilter: 'blur(16px)' }}>
          {([['scan', '코드스캔'], ['me', '내 프로필']] as const).map(([k, label]) => (
            <button key={k} type="button" role="tab" aria-selected={mode === k} data-qr-mode={k} onClick={() => { if (mode !== k) { setFound(null); setMode(k) } }}
              style={{ height: 40, padding: '0 20px', borderRadius: 20, border: 0, cursor: 'pointer', fontSize: 15, fontWeight: mode === k ? 700 : 500, color: mode === k ? '#FFFFFF' : 'rgba(255,255,255,.78)',
                background: mode === k ? 'rgba(255,255,255,.16)' : 'transparent', transition: 'background .18s ease' }}>{label}</button>
          ))}
        </div>
      </div>

      {found && (
        <div role="dialog" aria-label="친구 추가됨" onClick={() => { setFound(null); resume() }}
          style={{ position: 'absolute', inset: 0, zIndex: 5, background: 'rgba(0,0,0,.55)', display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 32 }}>
          <div className="k-pop" onClick={(e) => e.stopPropagation()} style={{ width: '100%', maxWidth: 300, borderRadius: 22, background: '#1E1F22', padding: '26px 20px 18px', textAlign: 'center' }}>
            <div style={{ display: 'flex', justifyContent: 'center' }}><KAvatar name={found.name} seed={found.id} size={76} photo={found.photo} /></div>
            <div style={{ marginTop: 12, fontSize: 18, fontWeight: 700 }}>{found.name}</div>
            <div style={{ marginTop: 4, fontSize: 14, color: 'rgba(255,255,255,.7)' }}>친구로 추가했어요</div>
            <div style={{ marginTop: 20, display: 'flex', gap: 8 }}>
              <button type="button" onClick={() => { setFound(null); resume() }} style={{ flex: 1, height: 48, borderRadius: 14, border: 0, background: 'rgba(255,255,255,.12)', color: '#FFFFFF', fontSize: 16, fontWeight: 600, cursor: 'pointer' }}>계속 스캔</button>
              <button type="button" data-qr-found-dm="" onClick={() => { const p = found; leave(); window.setTimeout(() => onDm(p), 0) }} style={{ flex: 1, height: 48, borderRadius: 14, border: 0, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 16, fontWeight: 700, cursor: 'pointer' }}>1:1 채팅</button>
            </div>
          </div>
        </div>
      )}
      {toastNode}
    </div>,
    document.body,
  )
}
const qrIcon: CSSProperties = { width: 48, height: 48, border: 0, background: 'transparent', color: '#FFFFFF', display: 'grid', placeItems: 'center', cursor: 'pointer' }

// ── 친구 코드로 추가(카톡 'ID로 추가' 자리) ─────────────────────────────────────────

export function CodeAddPage({ code, onAdd, onDm, onClose }: { code: string | null; onAdd: (code: string) => Promise<FriendPerson>; onDm: (p: FriendPerson) => void; onClose: () => void }) {
  const [v, setV] = useState('')
  const [busy, setBusy] = useState(false)
  const [err, setErr] = useState<string | null>(null)
  const [found, setFound] = useState<FriendPerson | null>(null)
  const [copied, setCopied] = useState(false)
  const len = v.replace(/[\s-]/g, '').length
  const submit = async () => {
    if (len !== 8 || busy) return
    setBusy(true); setErr(null)
    try { setFound(await onAdd(v)); setV('') } catch (e) { setErr(e instanceof Error ? e.message : '추가하지 못했어요') } finally { setBusy(false) }
  }
  return (
    <KPage title="친구 코드로 추가" onClose={onClose} z={210}>
      {(close, pad) => (
        <div data-friend-code-page="" style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          <div style={{ padding: '22px 20px 0' }}>
            <div style={{ display: 'flex', alignItems: 'center', gap: 8, borderBottom: '2px solid var(--k-t1)', paddingBottom: 8 }}>
              <input value={v} onChange={(e) => { setV(e.target.value.toUpperCase()); setErr(null); setFound(null) }} placeholder="친구 코드 8자리" aria-label="친구 코드" maxLength={12}
                autoCapitalize="characters" autoCorrect="off" spellCheck={false} enterKeyHint="done" onKeyDown={(e) => { if (e.key === 'Enter') void submit() }}
                style={{ flex: 1, minWidth: 0, height: 40, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 20, fontWeight: 600, letterSpacing: 1 }} />
              <span style={{ fontSize: 13, color: 'var(--k-t4)', fontVariantNumeric: 'tabular-nums' }}>{Math.min(len, 8)}/8</span>
              <button type="button" aria-label="친구 추가" data-friend-add-submit="" disabled={len !== 8 || busy} onClick={() => void submit()}
                style={{ width: 36, height: 36, border: 0, borderRadius: 18, background: 'transparent', color: len === 8 ? 'var(--k-t1)' : 'var(--k-t4)', display: 'grid', placeItems: 'center', cursor: 'pointer' }}>
                {busy ? <Spinner size={16} /> : <TossIcon name="search" size={22} />}
              </button>
            </div>
            <div style={{ marginTop: 12, display: 'flex', alignItems: 'center', gap: 8, fontSize: 13.5, color: 'var(--k-t3)' }}>
              <span>내 친구 코드</span><b style={{ fontWeight: 600, color: 'var(--k-t2)', letterSpacing: '.3px' }}>{code ?? '······'}</b>
              {code && <button type="button" onClick={() => { void navigator.clipboard?.writeText(code).then(() => { setCopied(true); window.setTimeout(() => setCopied(false), 1500) }).catch(() => {}) }}
                style={{ border: 0, background: 'transparent', padding: 0, color: 'var(--k-blue)', fontSize: 13.5, fontWeight: 600, cursor: 'pointer' }}>{copied ? '복사됨' : '복사'}</button>}
            </div>
            {err && <div role="status" style={{ marginTop: 18, fontSize: 14, fontWeight: 500, color: 'var(--k-red)' }}>{err}</div>}
          </div>
          {found && (
            <div role="status" style={{ marginTop: 56, display: 'flex', flexDirection: 'column', alignItems: 'center' }}>
              <KAvatar name={found.name} seed={found.id} size={96} photo={found.photo} />
              <div style={{ marginTop: 14, fontSize: 19, fontWeight: 700, color: 'var(--k-t1)' }}>{found.name}</div>
              <div style={{ marginTop: 4, fontSize: 14, color: 'var(--k-t3)' }}>친구로 추가했어요</div>
              <button type="button" onClick={() => { const p = found; close(); window.setTimeout(() => onDm(p), 0) }}
                style={{ marginTop: 22, height: 48, padding: '0 28px', borderRadius: 17, border: 0, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 17, fontWeight: 700, cursor: 'pointer' }}>1:1 채팅</button>
            </div>
          )}
          {!found && <div style={{ padding: '28px 20px', fontSize: 13, lineHeight: 1.6, color: 'var(--k-t4)', wordBreak: 'keep-all' }}>친구의 [채팅 › 친구 › 친구 추가]에 보이는 8자리 코드를 넣으면 다른 가게 사람도 친구로 추가할 수 있어요.</div>}
        </div>
      )}
    </KPage>
  )
}

// ── 추천친구(나를 추가한 사람) ──────────────────────────────────────────────────────

export function RecommendPage({ people, onAddBack, onOpen, onClose }: { people: FriendPerson[]; onAddBack: (id: string) => Promise<void>; onOpen: (p: FriendPerson) => void; onClose: () => void }) {
  const [busy, setBusy] = useState<string | null>(null)
  const [toastNode, toast] = useKToast()
  return (
    <KPage title="추천친구" onClose={onClose} z={210}>
      {(_close, pad) => (
        <div data-recommend-page="" style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          <div style={{ padding: '10px 16px 8px', fontSize: 13, lineHeight: 1.5, color: 'var(--k-t3)', wordBreak: 'keep-all' }}>나를 친구로 추가한 사람이에요. 추가하면 서로 친구가 돼요.</div>
          {people.length === 0 ? <div style={{ padding: '60px 16px', textAlign: 'center', fontSize: 14, color: 'var(--k-t4)' }}>추천친구가 없습니다.</div>
            : people.map((p) => (
              <FriendLine key={p.id} p={p} sub={p.status ?? (p.same_company ? '같은 가게' : '다른 가게')} onOpen={() => onOpen(p)}
                right={<PillButton busy={busy === p.id} data-friend-add-back={p.id} onClick={() => {
                  setBusy(p.id)
                  void onAddBack(p.id).then(() => toast(`${p.name}님을 친구로 추가했어요`)).catch((e: unknown) => toast(e instanceof Error ? e.message : '추가하지 못했어요')).finally(() => setBusy(null))
                }}>추가</PillButton>} />
            ))}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

// ── 친구 관리(톱니 › 친구 관리) ──────────────────────────────────────────────────────

export function SettingLabel({ children }: { children: ReactNode }) {
  return <div style={{ padding: '22px 16px 6px', fontSize: 13, color: 'var(--k-t3)' }}>{children}</div>
}
export function SettingRow({ title, sub, right, onClick, danger = false }: { title: ReactNode; sub?: ReactNode; right?: ReactNode; onClick?: () => void; danger?: boolean }) {
  const inner = (
    <>
      <span style={{ flex: 1, minWidth: 0 }}>
        <span style={{ display: 'block', fontSize: 16.5, fontWeight: 500, letterSpacing: '-0.3px', color: danger ? 'var(--k-red)' : 'var(--k-t1)' }}>{title}</span>
        {sub && <span style={{ display: 'block', marginTop: 5, fontSize: 13, lineHeight: 1.5, color: 'var(--k-t3)', whiteSpace: 'pre-line', wordBreak: 'keep-all' }}>{sub}</span>}
      </span>
      {right}
    </>
  )
  const style: CSSProperties = { display: 'flex', alignItems: 'center', gap: 14, width: '100%', minHeight: 58, padding: '13px 16px', border: 0, background: 'transparent', textAlign: 'left', color: 'var(--k-t1)' }
  return onClick ? <button type="button" className="k-row" onClick={onClick} style={{ ...style, height: 'auto' }}>{inner}</button> : <div style={style}>{inner}</div>
}
const Divider = () => <div aria-hidden style={{ height: 1, margin: '12px 0 0', background: 'var(--k-line)' }} />

export function FriendsManagePage({ code, coworkerLabel, showCoworkers, onShowCoworkers, hidden, blocked, onUnhide, onUnblock, onRefresh, refreshedAt, onOpen, onClose }: {
  code: string | null
  coworkerLabel: string
  showCoworkers: boolean
  onShowCoworkers: (v: boolean) => void
  hidden: LinePerson[]
  blocked: LinePerson[]
  onUnhide: (id: string) => Promise<void>
  onUnblock: (id: string) => Promise<void>
  onRefresh: () => void
  refreshedAt: number | null
  onOpen: (id: string) => void
  onClose: () => void
}) {
  const [sub, setSub] = useState<'hidden' | 'blocked' | null>(null)
  const [spin, setSpin] = useState(0)
  const [toastNode, toast] = useKToast()
  const when = refreshedAt ? new Date(refreshedAt).toLocaleString('ko-KR', { month: 'long', day: 'numeric', hour: 'numeric', minute: '2-digit' }) : null
  return (
    <>
      <KPage title="친구" onClose={onClose} z={210}>
        {(_close, pad) => (
          <div data-friends-manage="" style={{ paddingTop: pad.top, paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 24px)` }}>
            <SettingLabel>친구 추가</SettingLabel>
            <SettingRow title="내 친구 코드" sub="이 코드를 알려 주면 다른 가게 사람도 나를 친구로 추가할 수 있습니다."
              right={<button type="button" aria-label="친구 코드 복사" onClick={() => { if (code) void navigator.clipboard?.writeText(code).then(() => toast('친구 코드를 복사했어요')).catch(() => toast(code)) }}
                style={{ border: 0, background: 'transparent', display: 'inline-flex', alignItems: 'center', gap: 6, color: 'var(--k-t2)', fontSize: 14, fontWeight: 600, cursor: 'pointer', flexShrink: 0 }}>
                {code ?? '······'}<TossIcon name="copy" size={18} /></button>} />
            <SettingRow title="친구 목록 새로고침" sub={`친구의 프로필 등 변경된 정보를 업데이트합니다.${when ? `\n최종 업데이트 시간 ${when}` : ''}`}
              right={<button type="button" aria-label="친구 목록 새로고침" data-friends-refresh="" onClick={() => { setSpin((n) => n + 1); onRefresh() }}
                style={{ width: 36, height: 36, border: 0, background: 'transparent', color: 'var(--k-t2)', display: 'grid', placeItems: 'center', cursor: 'pointer', flexShrink: 0 }}>
                <span style={{ display: 'flex', transform: `rotate(${spin * 360}deg)`, transition: 'transform .6s ease' }}><TossIcon name="refresh" size={22} /></span></button>} />
            <Divider />
            <SettingLabel>친구 관리</SettingLabel>
            <SettingRow title="숨긴 친구 관리" onClick={() => setSub('hidden')} right={hidden.length ? <span style={{ fontSize: 14, color: 'var(--k-t3)' }}>{hidden.length}</span> : undefined} />
            <SettingRow title="차단 친구 관리" onClick={() => setSub('blocked')} right={blocked.length ? <span style={{ fontSize: 14, color: 'var(--k-t3)' }}>{blocked.length}</span> : undefined} />
            <Divider />
            <SettingLabel>친구 보기 설정</SettingLabel>
            <SettingRow title={`${coworkerLabel} 사람 보기`} sub={`${coworkerLabel}에서 일하는 사람을 친구 목록에 보여줍니다.`}
              right={<KToggle on={showCoworkers} onChange={onShowCoworkers} label={`${coworkerLabel} 사람 보기`} />} />
            {toastNode}
          </div>
        )}
      </KPage>
      {sub && (
        <KPage title={sub === 'hidden' ? '숨긴 친구 관리' : '차단 친구 관리'} onClose={() => setSub(null)} z={220}>
          {(_close, pad) => (
            <div data-friends-sub={sub} style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
              {(sub === 'hidden' ? hidden : blocked).length === 0
                ? <div style={{ padding: '70px 16px', textAlign: 'center', fontSize: 14, color: 'var(--k-t4)' }}>{sub === 'hidden' ? '숨긴 친구가 없습니다.' : '차단한 친구가 없습니다.'}</div>
                : (sub === 'hidden' ? hidden : blocked).map((p) => (
                  <ManagedRow key={p.id} p={p} label={sub === 'hidden' ? '친구 목록으로' : '차단 해제'} onOpen={sub === 'hidden' ? () => onOpen(p.id) : undefined}
                    run={() => (sub === 'hidden' ? onUnhide(p.id) : onUnblock(p.id))} />
                ))}
            </div>
          )}
        </KPage>
      )}
    </>
  )
}
function ManagedRow({ p, label, run, onOpen }: { p: LinePerson; label: string; run: () => Promise<void>; onOpen?: () => void }) {
  const [busy, setBusy] = useState(false)
  return <FriendLine p={p} sub={null} onOpen={onOpen} right={<PillButton busy={busy} data-friend-unmanage={p.id} onClick={() => { setBusy(true); void run().catch(() => {}).finally(() => setBusy(false)) }}>{label}</PillButton>} />
}

// ── 친구 설정(프로필 ⋯ › 친구 설정) ────────────────────────────────────────────────

export function FriendSettingsPage({ p, realName, alias, hidden, blocked, canDelete, onAlias, onHide, onBlock, onDelete, onDone, onClose }: {
  p: LinePerson
  realName: string
  alias: string | null
  hidden: boolean
  blocked: boolean
  /** 코드로 추가한 친구만(같은 가게 사람은 기본 친구라 지울 수 없다 — 숨기기·차단만) */
  canDelete: boolean
  onAlias: (alias: string | null) => Promise<void>
  onHide: (v: boolean) => Promise<void>
  onBlock: (v: boolean) => Promise<void>
  onDelete: () => Promise<void>
  /** 숨김·차단·삭제 뒤 — 이 판과 프로필을 같이 닫는다 */
  onDone: () => void
  onClose: () => void
}) {
  const [editing, setEditing] = useState(false)
  const [name, setName] = useState(alias ?? realName)
  const [ask, setAsk] = useState<'hide' | 'block' | 'delete' | null>(null)
  const [busy, setBusy] = useState(false)
  const [toastNode, toast] = useKToast()
  const saveName = async () => {
    const t = name.replace(/\s+/g, ' ').trim()
    setBusy(true)
    try { await onAlias(!t || t === realName ? null : t); setEditing(false) } catch (e) { toast(e instanceof Error ? e.message : '저장하지 못했어요') } finally { setBusy(false) }
  }
  return (
    <KPage title="친구 설정" from="bottom" closeIcon="close" onClose={onClose} z={240}>
      {(close, pad) => (
        <div data-friend-settings={p.id} style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          <div style={{ display: 'flex', justifyContent: 'center', padding: '26px 0 34px' }}><KAvatar name={p.name} seed={p.id} size={118} photo={p.photo} /></div>
          {editing ? (
            <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '6px 16px 6px' }}>
              <input autoFocus value={name} onChange={(e) => setName(e.target.value)} maxLength={20} aria-label="친구 이름" placeholder={realName} enterKeyHint="done"
                onKeyDown={(e) => { if (e.key === 'Enter') void saveName() }}
                style={{ flex: 1, minWidth: 0, height: 46, borderRadius: 12, border: 0, outline: 'none', background: 'var(--k-input)', color: 'var(--k-t1)', padding: '0 14px', fontSize: 16 }} />
              <PillButton tone="blue" busy={busy} data-friend-alias-save="" onClick={() => void saveName()}>완료</PillButton>
            </div>
          ) : (
            <SettingRow title="이름" onClick={() => { setName(alias ?? realName); setEditing(true) }} right={<span data-friend-alias="" style={{ fontSize: 15, color: 'var(--k-t2)', maxWidth: '55%', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{alias ?? realName}</span>} />
          )}
          {alias && !editing && <div style={{ padding: '0 16px', marginTop: -6, fontSize: 12.5, color: 'var(--k-t4)' }}>친구가 설정한 이름 {realName}</div>}
          <div aria-hidden style={{ height: 1, margin: '16px 0 0', background: 'var(--k-line)' }} />
          <SettingLabel>상태 설정</SettingLabel>
          <SettingRow title={hidden ? '숨김 해제' : '숨기기'} onClick={() => { if (hidden) void onHide(false).then(() => { close(); onDone() }).catch(() => toast('바꾸지 못했어요')); else setAsk('hide') }} />
          <SettingRow title={blocked ? '차단 해제' : '차단'} onClick={() => { if (blocked) void onBlock(false).then(() => { close(); onDone() }).catch(() => toast('바꾸지 못했어요')); else setAsk('block') }} />
          {canDelete && <SettingRow title="삭제" danger onClick={() => setAsk('delete')} />}
          {ask === 'hide' && <KAlert title="친구를 숨길까요?" body="숨긴 친구는 친구 관리 › 숨긴 친구 관리에서 다시 볼 수 있어요." ok="숨기기"
            onOk={async () => { await onHide(true); close(); onDone() }} onClose={() => setAsk(null)} />}
          {ask === 'block' && <KAlert title={`${p.name}님을 차단할까요?`} body="차단하면 친구 목록에서 빠지고 서로 1:1 메시지를 보낼 수 없어요. 친구 관리 › 차단 친구 관리에서 풀 수 있어요." ok="차단" danger
            onOk={async () => { await onBlock(true); close(); onDone() }} onClose={() => setAsk(null)} />}
          {ask === 'delete' && <KAlert title="친구를 삭제할까요?" body="삭제하면 내 친구 목록에서 빠져요. 친구 코드로 다시 추가할 수 있어요." ok="삭제" danger
            onOk={async () => { await onDelete(); close(); onDone() }} onClose={() => setAsk(null)} />}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}
