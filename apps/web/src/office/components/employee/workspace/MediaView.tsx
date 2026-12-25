'use client'
/**
 * 워크스페이스 사진첩(261221 사장 "이미지나 영상 같은 거 폴더도 워크스페이스에 등록하고 볼 수 있게").
 *  · 화면 전체 판 — 머리(뒤로 · 지금 폴더 이름 · 직함 · 경로 · 구글 드라이브로 열기) → 하위 폴더 줄 → 3칸 정사각 격자(영상 = ▶ 길이)
 *  · 끝까지 내리면 다음 120개(Drive 쪽 넘김) · 하위 폴더는 서버가 준 폴더 열쇠(ft)로만 연다(사진첩 밖은 못 연다)
 *  · 작은 그림 = 구글 그림 서버(서버가 크기 맞춘 주소) — 안 뜨면 서버 대리(tp)
 *  · 누르면 크게 보기(검은 화면 · 좌우로 넘김 · 사진 = 큰 그림 · 영상 = 원본 재생(서버 대리 · Range)) · [원본] = 앱·폰은 사파리/브라우저로 원본 · PC 는 내려받기
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { wsApi, type WsMediaAlbum, type WsMediaFolder, type WsMediaItem, type WsSource } from '@/office/lib/office-chat/workspace'
import { androidIntentUrl } from '@/office/lib/office-chat/file-kind'
import { OFFICE_CSS, useClosing, useOcClass } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { officeShell } from '../office-chat/chat/fileActions'
import { WS_CSS, roleColor } from './wsKit'
import { deskDownload } from '@/lib/desk/env'

const MEDIA_CSS = `
.wsm-grid { display: grid; grid-template-columns: repeat(3, minmax(0, 1fr)); gap: 2px; }
.wsm-cell { position: relative; aspect-ratio: 1 / 1; padding: 0; border: 0; background: var(--oc-fill); overflow: hidden; cursor: pointer; display: block; }
.wsm-cell img { width: 100%; height: 100%; object-fit: cover; display: block; transition: opacity .2s ease; }
.wsm-cell:active img { opacity: .7; }
.wsm-cell .wsm-none { position: absolute; inset: 0; display: flex; align-items: center; justify-content: center; color: var(--oc-t4); }
.wsm-badge { position: absolute; right: 5px; bottom: 5px; display: flex; align-items: center; gap: 2px; height: 20px; padding: 0 6px 0 4px; border-radius: 10px; background: rgba(0,0,0,.55); color: #fff; font-size: 11.5px; font-weight: 600; font-variant-numeric: tabular-nums; }
.wsm-strip { flex: 1; min-height: 0; display: flex; overflow-x: auto; overflow-y: hidden; scroll-snap-type: x mandatory; overscroll-behavior: contain; scrollbar-width: none; -webkit-overflow-scrolling: touch; }
.wsm-strip::-webkit-scrollbar { display: none; }
.wsm-slide { flex: none; width: 100%; height: 100%; scroll-snap-align: center; scroll-snap-stop: always; display: flex; align-items: center; justify-content: center; }
.wsm-slide img, .wsm-slide video { max-width: 100%; max-height: 100%; object-fit: contain; display: block; }
.wsm-vbtn { height: 40px; min-width: 40px; padding: 0 10px; border: 0; border-radius: 20px; background: rgba(255,255,255,.14); color: #fff; display: flex; align-items: center; justify-content: center; gap: 4px; font-size: 14px; font-weight: 600; cursor: pointer; }
.wsm-vbtn:active { background: rgba(255,255,255,.26); }
`

export function durText(sec: number | null): string {
  if (sec == null || !Number.isFinite(sec)) return ''
  const s = Math.max(0, Math.round(sec))
  const h = Math.floor(s / 3600)
  const m = Math.floor((s % 3600) / 60)
  const r = String(s % 60).padStart(2, '0')
  return h ? `${h}:${String(m).padStart(2, '0')}:${r}` : `${m}:${r}`
}

export function albumLine(a: WsMediaAlbum | null | undefined): string {
  if (!a) return '불러오는 중…'
  if (a.error) return a.error
  const parts = [a.images ? `사진 ${a.images.toLocaleString()}${a.more ? '+' : ''}` : null, a.videos ? `영상 ${a.videos.toLocaleString()}` : null, a.folders ? `폴더 ${a.folders}` : null].filter(Boolean)
  return parts.length ? parts.join(' · ') : '비어 있어요'
}

/** 사진첩 표지 — 4장이면 2×2 · 1~3장이면 1장 · 없으면 그림 아이콘 */
export function AlbumCover({ album }: { album: WsMediaAlbum | null | undefined }) {
  const covers = album?.covers ?? []
  const [bad, setBad] = useState<Set<string>>(() => new Set())
  const ok = covers.filter((c) => !bad.has(c))
  const four = ok.length >= 4
  return (
    <span className={`wsm-cover${four ? '' : ' one'}`} aria-hidden>
      {ok.length === 0
        ? <span className="wsm-ph"><TossIcon name="picture" size={22} /></span>
        : (four ? ok.slice(0, 4) : ok.slice(0, 1)).map((c) => (
          <img key={c} src={c} alt="" loading="lazy" decoding="async" referrerPolicy="no-referrer" onError={() => setBad((s) => new Set(s).add(c))} />
        ))}
    </span>
  )
}

type Crumb = { folder: WsMediaFolder | null; name: string }

/** start = 바로 열 하위 폴더(채팅 업로드 알림 [바로가기]) — 뒤로 누르면 사진첩 맨 위로 */
export default function MediaView({ source, album, start = null, onClose }: { source: WsSource; album: WsMediaAlbum | null; start?: { folder: WsMediaFolder; name: string } | null; onClose: () => void }) {
  const cls = useOcClass()
  const [closing, close] = useClosing(onClose, 260)
  const [stack, setStack] = useState<Crumb[]>(() => (start ? [{ folder: null, name: source.title }, { folder: start.folder, name: start.name }] : [{ folder: null, name: source.title }]))
  const [folders, setFolders] = useState<WsMediaFolder[]>([])
  const [items, setItems] = useState<WsMediaItem[]>([])
  const [folderId, setFolderId] = useState<string>(source.drive_id)
  const [next, setNext] = useState<string | null>(null)
  const [loading, setLoading] = useState(true)
  const [err, setErr] = useState<string | null>(null)
  const [viewer, setViewer] = useState<number | null>(null)
  const scrollRef = useRef<HTMLDivElement>(null)
  const endRef = useRef<HTMLDivElement>(null)
  const reqRef = useRef(0)
  const busyRef = useRef(false)
  const cur = stack[stack.length - 1]

  const load = useCallback(async (crumb: Crumb, cursor: string | null) => {
    const my = ++reqRef.current
    busyRef.current = true
    setLoading(true)
    if (!cursor) setErr(null)
    const r = await wsApi.mediaList(source.id, crumb.folder, cursor)
    if (my !== reqRef.current) return
    busyRef.current = false
    setLoading(false)
    if (!r.data?.ok) { setErr(r.data?.error ?? '사진을 불러오지 못했어요'); return }
    const d = r.data
    setFolderId(d.folder_id)
    if (cursor) {
      setItems((xs) => { const have = new Set(xs.map((x) => x.id)); return [...xs, ...d.items.filter((x) => !have.has(x.id))] })
      setFolders((fs) => { const have = new Set(fs.map((x) => x.id)); return [...fs, ...d.folders.filter((x) => !have.has(x.id))] })
    } else {
      setItems(d.items)
      setFolders(d.folders)
    }
    setNext(d.next)
  }, [source.id])

  useEffect(() => {
    // eslint-disable-next-line react-hooks/set-state-in-effect -- 폴더 바뀔 때 서버에서 읽기
    setItems([])
    setFolders([])
    setNext(null)
    scrollRef.current?.scrollTo({ top: 0 })
    void load(cur, null)
  }, [cur, load])

  const more = useCallback(() => {
    if (!next || busyRef.current) return
    void load(cur, next)
  }, [next, cur, load])

  // 끝까지 내리면 다음 쪽
  useEffect(() => {
    const el = endRef.current
    const root = scrollRef.current
    if (!el || !root || !next) return
    const io = new IntersectionObserver((es) => { if (es.some((e) => e.isIntersecting)) more() }, { root, rootMargin: '800px 0px' })
    io.observe(el)
    return () => io.disconnect()
  }, [next, more])

  const back = () => {
    if (viewer != null) { setViewer(null); return }
    if (stack.length > 1) setStack((s) => s.slice(0, -1))
    else close()
  }

  const images = items.filter((x) => x.kind === 'image').length
  const videos = items.length - images
  const sub = stack.length > 1
    ? stack.slice(0, -1).map((c) => c.name).join(' › ')
    : albumLine(album)

  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={`${cls} oc-panel`} role="dialog" aria-modal="true" aria-label={cur.name} data-pull-refresh-ignore
      style={{ position: 'fixed', inset: 0, zIndex: 120, display: 'flex', flexDirection: 'column', background: 'var(--oc-bg)', animation: closing ? 'ocOut .26s cubic-bezier(.4,0,1,1) forwards' : undefined }}>
      <style>{OFFICE_CSS}</style>
      <style>{WS_CSS}</style>
      <style>{MEDIA_CSS}</style>

      <div style={{ flex: 'none', background: 'var(--oc-bg)', paddingTop: 'var(--ft-sat, 0px)' }}>
        <div style={{ height: 56, display: 'flex', alignItems: 'center', gap: 4, padding: '0 8px' }}>
          <button type="button" className="oc-ibtn" aria-label="뒤로" onClick={back}><TossIcon name="back" size={24} /></button>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 17, fontWeight: 700, whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>{cur.name}</div>
            <div style={{ fontSize: 12, color: 'var(--oc-t3)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis' }}>
              <span style={{ color: roleColor(source.role), fontWeight: 700 }}>{source.role}</span> · {sub}
            </div>
          </div>
          <a className="oc-ibtn" aria-label="구글 드라이브로 열기" href={`https://drive.google.com/drive/folders/${encodeURIComponent(folderId)}`} target="_blank" rel="noopener noreferrer">
            <TossIcon name="share" size={21} />
          </a>
        </div>
      </div>

      <div ref={scrollRef} style={{ flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', WebkitOverflowScrolling: 'touch', paddingBottom: 'calc(24px + env(safe-area-inset-bottom, 0px))' }}>
        {folders.length > 0 && (
          <div className="ws-list" style={{ padding: '0 20px 8px' }}>
            {folders.map((f) => (
              <button key={f.id} type="button" className="ws-item" onClick={() => setStack((s) => [...s, { folder: f, name: f.name }])}>
                <span className="ws-fileico"><TossIcon name="folder" size={20} /></span>
                <span style={{ flex: 1, minWidth: 0 }}><b>{f.name}</b></span>
                <span style={{ color: 'var(--oc-t4)', display: 'flex' }}><TossIcon name="arrowRight" size={18} /></span>
              </button>
            ))}
          </div>
        )}

        {items.length > 0 && (
          <>
            <div style={{ padding: '6px 20px 10px', fontSize: 13.5, fontWeight: 600, color: 'var(--oc-t3)' }}>
              {[images ? `사진 ${images.toLocaleString()}` : null, videos ? `영상 ${videos.toLocaleString()}` : null].filter(Boolean).join(' · ')}{next ? '+' : ''}
            </div>
            <div className="wsm-grid">
              {items.map((it, i) => <Cell key={it.id} it={it} onOpen={() => setViewer(i)} />)}
            </div>
          </>
        )}

        {loading && items.length === 0 && folders.length === 0 && (
          <div className="wsm-grid" style={{ marginTop: 34 }}>
            {Array.from({ length: 12 }, (_, i) => <span key={i} className="oc-skel" style={{ aspectRatio: '1 / 1', borderRadius: 0 }} />)}
          </div>
        )}
        {err && (
          <div style={{ padding: '24px 20px' }}>
            <div className="ws-note">{err}</div>
            <button type="button" className="oc-btn secondary sm oc-press" style={{ marginTop: 12, width: '100%' }} onClick={() => void load(cur, null)}>다시 불러오기</button>
          </div>
        )}
        {!loading && !err && items.length === 0 && folders.length === 0 && (
          <div style={{ padding: '60px 20px', textAlign: 'center', fontSize: 14.5, color: 'var(--oc-t3)' }}>이 폴더엔 사진·영상이 없어요</div>
        )}
        <div ref={endRef} style={{ height: 1 }} />
        {loading && items.length > 0 && <div style={{ padding: 16, textAlign: 'center', fontSize: 13, color: 'var(--oc-t4)' }}>더 불러오는 중…</div>}
      </div>

      {viewer != null && items[viewer] && (
        <MediaViewer items={items} start={viewer} hasMore={!!next} onMore={more} onClose={() => setViewer(null)} />
      )}
    </div>,
    document.body,
  )
}

function Cell({ it, onOpen }: { it: WsMediaItem; onOpen: () => void }) {
  const [src, setSrc] = useState<string | null>(it.thumb ?? it.tp)
  const onError = () => setSrc((s) => (s && s !== it.tp ? it.tp : null))
  return (
    <button type="button" className="wsm-cell" onClick={onOpen} aria-label={`${it.kind === 'video' ? '영상' : '사진'} ${it.name}`}>
      {src ? <img src={src} alt="" loading="lazy" decoding="async" referrerPolicy="no-referrer" onError={onError} />
        : <span className="wsm-none"><TossIcon name={it.kind === 'video' ? 'video' : 'picture'} size={22} /></span>}
      {it.kind === 'video' && (
        <span className="wsm-badge"><TossIcon name="play" size={12} color="#fff" />{durText(it.dur) || '영상'}</span>
      )}
    </button>
  )
}

/** 크게 보기 — 검은 화면 · 좌우로 넘김(scroll-snap) · 지금 장 ±2 만 그린다 · 영상은 지금 장만 재생기 */
function MediaViewer({ items, start, hasMore, onMore, onClose }: { items: WsMediaItem[]; start: number; hasMore: boolean; onMore: () => void; onClose: () => void }) {
  const [idx, setIdx] = useState(start)
  const ref = useRef<HTMLDivElement>(null)
  const it = items[Math.min(idx, items.length - 1)]

  useLayoutEffect(() => {
    const el = ref.current
    if (el) el.scrollLeft = start * el.clientWidth
    // eslint-disable-next-line react-hooks/exhaustive-deps -- 처음 한 번만 그 장으로
  }, [])

  useEffect(() => { if (hasMore && idx >= items.length - 4) onMore() }, [idx, items.length, hasMore, onMore])

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const el = ref.current
      if (e.key === 'Escape') onClose()
      else if (el && (e.key === 'ArrowRight' || e.key === 'ArrowLeft')) el.scrollBy({ left: (e.key === 'ArrowRight' ? 1 : -1) * el.clientWidth, behavior: 'smooth' })
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  const onScroll = () => {
    const el = ref.current
    if (!el || !el.clientWidth) return
    const i = Math.round(el.scrollLeft / el.clientWidth)
    if (i !== idx && i >= 0 && i < items.length) setIdx(i)
  }

  const original = () => {
    if (!it) return
    const shell = officeShell()
    const touch = typeof window.matchMedia === 'function' && window.matchMedia('(pointer: coarse)').matches
    if (shell === 'android-app') {
      const intent = androidIntentUrl(it.src)
      if (intent) window.location.href = intent
      return
    }
    if (shell === 'browser' && !touch) {
      if (deskDownload(it.dl)) return
      const a = document.createElement('a')
      a.href = it.dl
      a.rel = 'noopener'
      document.body.appendChild(a)
      a.click()
      a.remove()
      return
    }
    // iOS 앱 = 사파리로(길게 눌러 사진에 저장) · 폰 브라우저 = 새 탭
    const w = window.open(it.src, '_blank')
    if (w) { try { w.opener = null } catch { /* 다른 출처 */ } }
  }

  return createPortal(
    <div role="dialog" aria-modal="true" aria-label="사진·영상 크게 보기"
      style={{ position: 'fixed', inset: 0, zIndex: 140, background: '#000', color: '#fff', display: 'flex', flexDirection: 'column' }}>
      <style>{MEDIA_CSS}</style>
      <div style={{ flex: 'none', paddingTop: 'var(--ft-sat, 0px)' }}>
        <div style={{ height: 56, display: 'flex', alignItems: 'center', gap: 8, padding: '0 12px' }}>
          <button type="button" className="wsm-vbtn" aria-label="닫기" onClick={onClose}><TossIcon name="close" size={20} color="#fff" /></button>
          <div style={{ flex: 1, textAlign: 'center', fontSize: 15, fontWeight: 600, fontVariantNumeric: 'tabular-nums' }}>
            {Math.min(idx, items.length - 1) + 1} / {items.length}{hasMore ? '+' : ''}
          </div>
          <button type="button" className="wsm-vbtn" onClick={original}><TossIcon name="download" size={18} color="#fff" />원본</button>
        </div>
      </div>
      <div ref={ref} className="wsm-strip" onScroll={onScroll}>
        {items.map((x, i) => (
          <div key={x.id} className="wsm-slide">
            {Math.abs(i - idx) > 2 ? null
              : x.kind === 'video' && i === idx
                ? <video key={x.id} src={x.src} poster={x.view ?? x.thumb ?? undefined} controls playsInline preload="metadata" style={{ width: '100%', background: '#000' }} />
                : <Big it={x} />}
          </div>
        ))}
      </div>
      <div style={{ flex: 'none', padding: '10px 20px calc(14px + env(safe-area-inset-bottom, 0px))', minHeight: 44 }}>
        <div style={{ fontSize: 13.5, fontWeight: 600, color: 'rgba(255,255,255,.86)', textAlign: 'center', fontVariantNumeric: 'tabular-nums' }}>
          {it ? [atText(it.at), sizeText(it.size), it.kind === 'video' ? durText(it.dur) : null].filter(Boolean).join(' · ') : ''}
        </div>
        <div style={{ marginTop: 3, fontSize: 12, color: 'rgba(255,255,255,.5)', whiteSpace: 'nowrap', overflow: 'hidden', textOverflow: 'ellipsis', textAlign: 'center' }}>
          {it?.name ?? ''}
        </div>
      </div>
    </div>,
    document.body,
  )
}

function Big({ it }: { it: WsMediaItem }) {
  const first = it.view ?? it.thumb ?? it.tp
  const [src, setSrc] = useState<string | null>(first)
  const onError = () => setSrc((s) => (s === it.view && it.thumb ? it.thumb : s !== it.tp ? it.tp : null))
  if (!src) return <TossIcon name={it.kind === 'video' ? 'video' : 'picture'} size={34} color="rgba(255,255,255,.5)" />
  return (
    <span style={{ position: 'relative', display: 'flex', alignItems: 'center', justifyContent: 'center', width: '100%', height: '100%' }}>
      <img src={src} alt={it.name} decoding="async" referrerPolicy="no-referrer" onError={onError} />
      {it.kind === 'video' && (
        <span style={{ position: 'absolute', width: 64, height: 64, borderRadius: 32, background: 'rgba(0,0,0,.45)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
          <TossIcon name="play" size={28} color="#fff" />
        </span>
      )}
    </span>
  )
}

/** 찍은 때 — 사진 EXIF('2025:12:20 18:30:11' = 찍은 곳 시각 그대로) · 아니면 올린 때(ISO → 한국 시각) */
function atText(at: string | null): string | null {
  if (!at) return null
  const exif = at.match(/^(\d{4}):(\d{2}):(\d{2}) (\d{2}):(\d{2})/)
  if (exif) return `${exif[1]}.${exif[2]}.${exif[3]} ${exif[4]}:${exif[5]}`
  const t = Date.parse(at)
  if (!Number.isFinite(t)) return null
  const k = new Date(t + 9 * 3600_000).toISOString()
  return `${k.slice(0, 4)}.${k.slice(5, 7)}.${k.slice(8, 10)} ${k.slice(11, 16)}`
}

function sizeText(n: number): string | null {
  if (!n) return null
  if (n >= 1e9) return `${(n / 1e9).toFixed(1)}GB`
  if (n >= 1e6) return `${(n / 1e6).toFixed(n >= 1e8 ? 0 : 1)}MB`
  return `${Math.max(1, Math.round(n / 1e3))}KB`
}
