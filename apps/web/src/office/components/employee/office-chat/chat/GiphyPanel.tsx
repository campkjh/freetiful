'use client'

/**
 * 이모티콘 판 = **GIPHY**(261116 사장: "채팅에 이모티콘 부분 누르면 이모지 말고 GIPHY 가 뜨게") — 키보드 자리(웹 입력창 아래 · 앱 네이티브 입력창이면 웹이 그 자리를 그린다).
 *  위 줄 = [GIF · 스티커] 탭 + Powered by GIPHY · 빠른 검색 칩(인기 = 요즘 뜨는 것) · 벽돌 격자(열 수 = 판 폭/170, 2~6 — PC 에서 칸이 600px 대로 늘어 흐릿하던 것 · 가로세로 비율 그대로 → 그림이 와도 자리가 안 들썩임) ·
 *  받는 동안 자리 무늬 · 그림은 스르르 · 끝에 닿으면 다음 쪽 · 없음/실패 안내. 누르면 바로 보낸다(판은 열린 채 — 인스타 DM 처럼).
 * 검색칸은 일부러 없다 — 판이 키보드 자리라 글칸을 누르면 키보드가 판을 덮고, 앱 네이티브 입력창과도 엉킨다(앱에서 확인 못 함). 칩으로 고른다.
 * 서버 = gifs(바방 서버 경유 · 서버 5분 캐시). 받은 쪽은 이 기기 메모리에 5분 기억해 칩·탭을 오가도 다시 안 받는다.
 * 그림 = 같은 GIPHY 폴더의 200w.webp(200w.gif 의 ⅓ 무게) — 안 뜨면 원래 preview. 보낸 말풍선도 같은 주소라 보통 바로 뜬다.
 */
import { useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import { giphySibling, OFFICE_GIF_PATH_PREFIX, type OfficeAttachment, type OfficeGif, type OfficeGifKind } from '@/office/lib/office-chat/contract'
import { gifColumnCount, masonry } from '@/office/lib/office-chat/media'
import { Spinner, TossIcon } from './chatKit'

/** 빠른 검색(label = 칩 글자 · q = GIPHY 검색어 · 빈 q = 요즘 뜨는 것) */
export const GIF_CHIPS: ReadonlyArray<{ label: string; q: string }> = [
  { label: '인기', q: '' },
  { label: 'ㅋㅋ', q: 'ㅋㅋㅋ' },
  { label: '축하', q: '축하' },
  { label: '감사', q: '감사' },
  { label: '좋아요', q: '좋아요' },
  { label: '화이팅', q: '화이팅' },
  { label: '안녕', q: '안녕' },
  { label: '사랑', q: '사랑' },
  { label: '슬퍼', q: '슬퍼' },
  { label: '화나', q: '화나' },
  { label: '놀람', q: '놀람' },
  { label: '졸려', q: '졸려' },
  { label: '배고파', q: '배고파' },
  { label: '미안', q: '미안' },
]

type Feed = { items: OfficeGif[]; next: number | null; error: string | null; more: 'idle' | 'busy' | 'error' }
const MEMO = new Map<string, { feed: Feed; at: number }>()
const MEMO_TTL = 5 * 60_000

function memoGet(key: string): Feed | undefined {
  const hit = MEMO.get(key)
  if (!hit) return undefined
  if (Date.now() - hit.at > MEMO_TTL) { MEMO.delete(key); return undefined }
  return hit.feed
}
function memoSet(key: string, feed: Feed) {
  if (feed.error) return
  MEMO.delete(key)
  MEMO.set(key, { feed: { ...feed, more: 'idle' }, at: Date.now() })
  while (MEMO.size > 40) MEMO.delete(MEMO.keys().next().value as string)
}

/** 자리 무늬 — 판 바탕이 카드색이라(나이트 #1B212B = k-skel) 한 단 밝은 카드2·칩 색으로 반짝인다 */
const SKEL: CSSProperties = { background: 'linear-gradient(90deg, var(--k-card2) 25%, var(--k-chip) 50%, var(--k-card2) 75%)', backgroundSize: '200% 100%', animation: 'ocShimmer 1.3s ease-in-out infinite' }

/** 칸 비율(세로/가로) — 너무 길거나 납작한 것은 잘라 보인다(cover) */
const ratioOf = (g: OfficeGif) => Math.max(0.45, Math.min(1.8, g.height / g.width))

export function gifToAttachment(g: OfficeGif): OfficeAttachment {
  return { kind: 'gif', path: `${OFFICE_GIF_PATH_PREFIX}${g.id}`, name: 'GIF', size: 0, mime: 'image/gif', url: g.url, w: g.width, h: g.height }
}

export function GiphyPanel({ employeeId, onPick }: { employeeId: string; onPick: (a: OfficeAttachment) => void }) {
  const [kind, setKind] = useState<OfficeGifKind>('gifs')
  const [chip, setChip] = useState(0)
  const q = GIF_CHIPS[chip].q
  const key = `${kind}\n${q}`
  const [store, setStore] = useState<Record<string, Feed>>(() => {
    const m = memoGet(key)
    return m ? { [key]: m } : {}
  })
  const feed = store[key] ?? memoGet(key)
  const keyRef = useRef(key)
  useEffect(() => { keyRef.current = key })
  const inflight = useRef(new Set<string>())
  const scroller = useRef<HTMLDivElement | null>(null)
  const chipRow = useRef<HTMLDivElement | null>(null)

  const put = (k: string, f: Feed) => { memoSet(k, f); setStore((s) => ({ ...s, [k]: f })) }
  /** 한 쪽 받기 — offset 0 = 처음(실패면 error) · 그 뒤 = 이어 붙이기 */
  const fetchPage = async (k: string, kd: OfficeGifKind, qq: string, offset: number, prev?: Feed) => {
    const tag = `${k}\n${offset}`
    if (inflight.current.has(tag)) return
    inflight.current.add(tag)
    if (prev) setStore((s) => ({ ...s, [k]: { ...prev, more: 'busy' } }))
    try {
      const r = await officeCall<{ items: OfficeGif[]; next: number | null }>(employeeId, 'gifs', { kind: kd, q: qq, offset }, 12_000)
      if (!r.data?.ok) {
        const err = r.data?.error ?? (r.status === 0 ? '인터넷 연결을 확인해 주세요' : 'GIF 를 불러오지 못했어요')
        if (prev) setStore((s) => ({ ...s, [k]: { ...prev, more: 'error' } }))
        else setStore((s) => ({ ...s, [k]: { items: [], next: null, error: err, more: 'idle' } }))
        return
      }
      const got = Array.isArray(r.data.items) ? r.data.items : []
      if (prev) {
        const seen = new Set(prev.items.map((x) => x.id))
        put(k, { items: [...prev.items, ...got.filter((x) => !seen.has(x.id))], next: r.data.next ?? null, error: null, more: 'idle' })
      } else put(k, { items: got, next: r.data.next ?? null, error: null, more: 'idle' })
    } finally {
      inflight.current.delete(tag)
    }
  }

  // 칩·탭이 바뀌면 — 기억한 게 없을 때만 받는다(setState 는 응답 뒤)
  useEffect(() => {
    if (store[key] || memoGet(key)) return
    void fetchPage(key, kind, q, 0)
    // eslint-disable-next-line react-hooks/exhaustive-deps -- fetchPage 는 그릴 때마다 새 함수(같은 일을 한다) · 쪽 열쇠가 바뀔 때만
  }, [key, store[key]])

  const loadMore = () => {
    const f = store[key] ?? memoGet(key)
    if (!f || f.error || f.next == null || f.more === 'busy') return
    void fetchPage(key, kind, q, f.next, f)
  }
  const onScroll = () => {
    const el = scroller.current
    if (el && el.scrollHeight - el.scrollTop - el.clientHeight < 420 && feed?.more === 'idle') loadMore()
  }
  // 첫 쪽이 판을 다 못 채우면 바로 다음 쪽
  useEffect(() => {
    const el = scroller.current
    if (!el || !feed || feed.error || feed.more !== 'idle' || feed.next == null) return
    if (el.scrollHeight <= el.clientHeight + 60) loadMore()
    // eslint-disable-next-line react-hooks/exhaustive-deps -- loadMore 는 지금 쪽 열쇠로 같은 일
  }, [feed])

  const pick = (k: OfficeGifKind, c: number) => {
    if (k === kind && c === chip) { scroller.current?.scrollTo({ top: 0, behavior: 'smooth' }); return }
    setKind(k)
    setChip(c)
    if (scroller.current) scroller.current.scrollTop = 0
  }
  // 고른 칩이 줄 밖이면 가운데로
  useEffect(() => {
    const row = chipRow.current
    const on = row?.querySelector<HTMLElement>('[data-on="1"]')
    if (row && on) row.scrollTo({ left: Math.max(0, on.offsetLeft - (row.clientWidth - on.offsetWidth) / 2), behavior: 'smooth' })
  }, [chip])

  // 열 수 = 격자 폭/170(2~6) — 판 폭이 바뀌면(PC 창 크기·회전) 다시 잰다. 그리기 전에 재서 2열로 한 번 그렸다가 바뀌는 깜빡임이 없게
  const [ncol, setNcol] = useState(2)
  useLayoutEffect(() => {
    const el = scroller.current
    if (!el) return
    const read = () => setNcol(gifColumnCount(el.clientWidth - 20)) // 좌우 안쪽 여백 10+10
    read()
    const ro = new ResizeObserver(read)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  // 벽돌 쌓기 — 차례대로 가장 낮은 열에(이어 붙여도 앞 칸 자리는 그대로)
  const cols = useMemo(() => masonry(feed?.items ?? [], ncol, ratioOf), [feed?.items, ncol])

  // 보내기 — 같은 것을 0.7초 안에 또 누르면 한 번만(실수로 두 번). 누른 칸은 잠깐 체크
  const lastPick = useRef<{ id: string; at: number } | null>(null)
  const [sent, setSent] = useState<string | null>(null)
  const sentTimer = useRef<number | null>(null)
  useEffect(() => () => { if (sentTimer.current) window.clearTimeout(sentTimer.current) }, [])
  const send = (g: OfficeGif) => {
    const now = Date.now()
    if (lastPick.current && lastPick.current.id === g.id && now - lastPick.current.at < 700) return
    lastPick.current = { id: g.id, at: now }
    try { navigator.vibrate?.(8) } catch { /* 진동 없음 */ }
    setSent(g.id)
    if (sentTimer.current) window.clearTimeout(sentTimer.current)
    sentTimer.current = window.setTimeout(() => setSent(null), 900)
    onPick(gifToAttachment(g))
  }

  const sticker = kind === 'stickers'
  const loading = !feed
  return (
    <div style={{ height: '100%', display: 'flex', flexDirection: 'column', minHeight: 0 }}>
      {/* 탭 + 출처 */}
      <div style={{ height: 42, flexShrink: 0, display: 'flex', alignItems: 'center', gap: 2, padding: '0 14px 0 10px' }}>
        {([['gifs', 'GIF'], ['stickers', '스티커']] as const).map(([k, label]) => {
          const on = kind === k
          return (
            <button key={k} type="button" aria-pressed={on} onMouseDown={(e) => e.preventDefault()} onClick={() => pick(k, chip)} className="k-press"
              style={{ position: 'relative', height: 34, padding: '0 8px', border: 0, background: 'transparent', fontSize: 15, fontWeight: on ? 700 : 500, color: on ? 'var(--k-t1)' : 'var(--k-t3)', transition: 'color .18s ease' }}>
              {label}
              <span aria-hidden style={{ position: 'absolute', left: 8, right: 8, bottom: 2, height: 2, borderRadius: 1, background: 'var(--k-t1)', transform: on ? 'scaleX(1)' : 'scaleX(0)', transition: 'transform .24s cubic-bezier(.2,.9,.3,1)' }} />
            </button>
          )
        })}
        <span style={{ flex: 1 }} />
        <span style={{ fontSize: 10.5, color: 'var(--k-t4)', letterSpacing: 0, whiteSpace: 'nowrap' }}>Powered by <b style={{ fontWeight: 700, letterSpacing: 0.4, color: 'var(--k-t3)' }}>GIPHY</b></span>
      </div>

      {/* 빠른 검색 칩 */}
      <div ref={chipRow} style={{ height: 44, flexShrink: 0, display: 'flex', alignItems: 'center', gap: 6, overflowX: 'auto', padding: '0 12px 6px', scrollbarWidth: 'none' }}>
        {GIF_CHIPS.map((c, i) => {
          const on = i === chip
          return (
            <button key={c.label} type="button" data-on={on ? '1' : undefined} aria-pressed={on} onMouseDown={(e) => e.preventDefault()} onClick={() => pick(kind, i)} className="k-press"
              style={{ flexShrink: 0, height: 32, padding: '0 13px', borderRadius: 16, border: 0, fontSize: 13.5, fontWeight: on ? 700 : 500, letterSpacing: 0,
                background: on ? 'var(--k-t1)' : 'var(--k-chip)', color: on ? 'var(--k-bg)' : 'var(--k-t2)', transition: 'background-color .18s ease, color .18s ease', display: 'flex', alignItems: 'center', gap: 4 }}>
              {i === 0 && <TossIcon name="emojiFire" size={14} />}{c.label}
            </button>
          )
        })}
      </div>

      {/* 격자 */}
      <div ref={scroller} onScroll={onScroll} style={{ flex: 1, minHeight: 0, overflowY: 'auto', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain', padding: '0 10px 10px' }}>
        {loading ? <GridSkeleton n={ncol} /> : feed.error && !feed.items.length ? (
          <div className="k-fade" style={{ padding: '30px 20px', textAlign: 'center' }}>
            <div style={{ fontSize: 14, color: 'var(--k-t2)', fontWeight: 600 }}>{feed.error}</div>
            <button type="button" className="k-press" onMouseDown={(e) => e.preventDefault()}
              onClick={() => { setStore((s) => { const n = { ...s }; delete n[key]; return n }) }}
              style={{ marginTop: 12, height: 36, padding: '0 16px', borderRadius: 18, border: 0, background: 'var(--k-chip)', color: 'var(--k-t1)', fontSize: 13.5, fontWeight: 700, display: 'inline-flex', alignItems: 'center', gap: 6 }}>
              <TossIcon name="refresh" size={14} />다시 시도
            </button>
          </div>
        ) : !feed.items.length ? (
          <div className="k-fade" style={{ padding: '36px 20px', textAlign: 'center', fontSize: 14, color: 'var(--k-t3)' }}>{sticker ? '스티커가' : 'GIF 가'} 없어요</div>
        ) : (
          <div key={key} className="k-fade" style={{ display: 'flex', gap: 6, alignItems: 'flex-start' }}>
            {cols.map((col, ci) => (
              <div key={ci} style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 6 }}>
                {col.map((g) => <GifTile key={g.id} g={g} sticker={sticker} sent={sent === g.id} onPick={send} />)}
              </div>
            ))}
          </div>
        )}
        {feed && feed.items.length > 0 && (feed.more === 'busy' || feed.more === 'error') && (
          <div style={{ display: 'flex', justifyContent: 'center', padding: '12px 0 4px' }}>
            {feed.more === 'busy' ? <Spinner size={16} /> : (
              <button type="button" className="k-press" onMouseDown={(e) => e.preventDefault()} onClick={loadMore}
                style={{ height: 32, padding: '0 14px', borderRadius: 16, border: 0, background: 'var(--k-chip)', color: 'var(--k-t2)', fontSize: 13, fontWeight: 600, display: 'inline-flex', alignItems: 'center', gap: 5 }}>
                <TossIcon name="refresh" size={13} />더 불러오기
              </button>
            )}
          </div>
        )}
      </div>
    </div>
  )
}

function GifTile({ g, sticker, sent, onPick }: { g: OfficeGif; sticker: boolean; sent: boolean; onPick: (g: OfficeGif) => void }) {
  const [src, setSrc] = useState(() => giphySibling(g.preview, '200w.webp') ?? g.preview)
  const [ready, setReady] = useState(false)
  return (
    <button type="button" aria-label={sticker ? '스티커 보내기' : 'GIF 보내기'} onMouseDown={(e) => e.preventDefault()} onClick={() => onPick(g)}
      className="k-press"
      style={{ position: 'relative', display: 'block', width: '100%', aspectRatio: String(1 / ratioOf(g)), border: 0, padding: 0, borderRadius: 10, overflow: 'hidden', cursor: 'pointer',
        ...(ready ? { background: 'transparent' } : SKEL) }}>
      {/* eslint-disable-next-line @next/next/no-img-element -- GIPHY 움짤(애니메이션)이라 next/image 최적화를 거치지 않는다 */}
      <img src={src} alt="" loading="lazy" decoding="async" draggable={false}
        onLoad={() => setReady(true)} onError={() => { if (src !== g.preview) setSrc(g.preview); else setReady(true) }}
        style={{ display: 'block', width: '100%', height: '100%', objectFit: sticker ? 'contain' : 'cover', opacity: ready ? 1 : 0, transition: 'opacity .3s ease' }} />
      {sent && (
        <span className="k-pop" aria-hidden style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', background: 'rgba(0,0,0,.28)', color: '#FFFFFF' }}>
          <span style={{ width: 34, height: 34, borderRadius: 17, background: 'var(--k-mine)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="check" size={18} /></span>
        </span>
      )}
    </button>
  )
}

function GridSkeleton({ n }: { n: number }) {
  const shapes = [[118, 86, 140, 96], [92, 132, 80, 120], [104, 140, 90, 110], [130, 96, 120, 84], [88, 120, 104, 136], [122, 90, 132, 98]]
  return (
    <div style={{ display: 'flex', gap: 6 }} aria-hidden>
      {shapes.slice(0, Math.max(2, n)).map((col, ci) => (
        <div key={ci} style={{ flex: 1, display: 'flex', flexDirection: 'column', gap: 6 }}>
          {col.map((h, i) => <span key={i} style={{ display: 'block', height: h, borderRadius: 10, ...SKEL }} />)}
        </div>
      ))}
    </div>
  )
}
