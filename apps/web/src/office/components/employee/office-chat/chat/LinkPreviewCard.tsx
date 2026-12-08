'use client'

/**
 * 링크 미리보기 카드(261205 사장 "링크를 공유했을 때 이렇게 나오게끔 · 클릭될 수 있게끔" — 카톡 단톡방 카드 그대로).
 * 글 말풍선 아래 따로 한 장: 그림 2:1 · 제목(굵게) · 설명(회색) · 파란 밑줄 호스트(naver.me) · 옆에 동그란 공유 단추. 누르면 그 주소로.
 * 규칙 = lib/chat/link-preview.ts · 서버 = /api/link-preview(로그인한 사람만).
 *
 * 받은 카드는 이 기기에 기억한다(localStorage · 3일, 카드 없음은 하루) — 방을 다시 열면 첫 그림부터 카드가 있어 목록이 밀리지 않는다.
 * 처음 받는 카드는 onReady(apply) 안에서 동기로 붙인다(사진과 같은 길 — 부르는 쪽이 앞뒤로 재서 스크롤을 맞춘다).
 */
import { useEffect, useState, type CSSProperties } from 'react'
import { flushSync } from 'react-dom'

import type { LinkPreview } from '@/office/lib/chat/link-preview'
import { TossIcon } from './chatKit'
import { copyToClipboard, officeCall } from '@/office/lib/office-chat/client'
import { toast } from 'sonner'

const STORE_KEY = 'k-link-preview:v1'
const HIT_MS = 3 * 86_400_000
const MISS_MS = 86_400_000
const STORE_MAX = 200

type Saved = { at: number; p: LinkPreview | null }
let mem: Map<string, Saved> | null = null
const inflight = new Map<string, Promise<LinkPreview | null>>()

function load(): Map<string, Saved> {
  if (mem) return mem
  mem = new Map()
  try {
    const raw = window.localStorage.getItem(STORE_KEY)
    const obj = raw ? JSON.parse(raw) as Record<string, Saved> : {}
    for (const [k, v] of Object.entries(obj)) if (v && typeof v.at === 'number') mem.set(k, v)
  } catch { /* 저장소 없음 */ }
  return mem
}

function save() {
  if (!mem) return
  while (mem.size > STORE_MAX) mem.delete(mem.keys().next().value as string)
  try { window.localStorage.setItem(STORE_KEY, JSON.stringify(Object.fromEntries(mem))) } catch { /* 가득 참 · 사생활 모드 */ }
}

/** 기억한 카드 — 없거나 오래됐으면 undefined(가져와야 함) · 카드 없음 = null */
function known(url: string): LinkPreview | null | undefined {
  if (typeof window === 'undefined') return undefined
  const s = load().get(url)
  if (!s) return undefined
  if (Date.now() - s.at > (s.p ? HIT_MS : MISS_MS)) return undefined
  return s.p
}

function request(url: string): Promise<LinkPreview | null> {
  let job = inflight.get(url)
  if (job) return job
  job = (async () => {
    try {
      // 프리티풀 이식(261208): 원라인 /api/link-preview 대신 사내 채팅 API 의 link_preview(같은 규칙 · 로그인한 사내 계정만)
      const r = await officeCall<{ preview?: LinkPreview | null }>('', 'link_preview', { url })
      if (!r.data?.ok) return null // 401·429 — 기억하지 않는다(다음에 다시)
      const j = r.data
      const p = j.preview && typeof j.preview.title === 'string' ? j.preview : null
      const m = load()
      m.delete(url)
      m.set(url, { at: Date.now(), p })
      save()
      return p
    } catch {
      return null
    } finally {
      inflight.delete(url)
    }
  })()
  inflight.set(url, job)
  return job
}

/** 글의 링크 → 카드(없으면 null). 새로 받은 카드는 onReady(apply) 안에서 붙인다 */
export function useLinkPreview(url: string | null, onReady: (apply: () => void) => void): LinkPreview | null {
  const [p, setP] = useState<LinkPreview | null>(() => (url ? known(url) ?? null : null))
  useEffect(() => {
    if (!url) return
    const k = known(url)
    if (k !== undefined) return
    let alive = true
    void request(url).then((got) => {
      if (!alive || !got) return
      onReady(() => flushSync(() => setP(got)))
    })
    return () => { alive = false }
  // onReady 는 줄마다 새로 오는 함수 — 주소가 바뀔 때만 다시 가져온다
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [url])
  return url && p?.url === url ? p : null
}

async function shareLink(url: string) {
  try {
    const nav = navigator as Navigator & { share?: (d: { url: string }) => Promise<void> }
    if (typeof nav.share === 'function') { await nav.share({ url }); return }
  } catch (e) {
    if ((e as Error)?.name === 'AbortError') return
  }
  const ok = await copyToClipboard(url)
  toast(ok ? '링크를 복사했어요' : '복사하지 못했어요')
}

/** 카톡 카드 실측(261205 · 3배 화면): 폭 = 화면 − 130 · 그림 2:1 · 안쪽 10 · 제목 16 굵게 · 설명·주소 14.5 · 공유 원 30(바탕 #2D2D2D) */
export function LinkPreviewCard({ p, mine, side }: { p: LinkPreview; mine: boolean; side?: React.ReactNode }) {
  const [broken, setBroken] = useState(false)
  const clamp = (lines: number): CSSProperties => ({ display: '-webkit-box', WebkitLineClamp: lines, WebkitBoxOrient: 'vertical', overflow: 'hidden' })
  return (
    <div data-k-link-preview="" style={{ display: 'flex', alignItems: 'stretch', gap: 8, marginTop: 4, flexDirection: mine ? 'row-reverse' : 'row', maxWidth: '100%' }}>
      <a href={p.url} target="_blank" rel="noopener noreferrer" className="k-press" onClick={(e) => e.stopPropagation()} aria-label={`${p.title} — ${p.host} 열기`}
        style={{ display: 'block', width: 'min(300px, calc(100vw - 132px))', flexShrink: 0, borderRadius: 14, overflow: 'hidden', background: 'var(--k-bubble)', color: 'var(--k-on-bubble)', textDecoration: 'none',
          WebkitTouchCallout: 'none', WebkitTapHighlightColor: 'transparent' }}>
        {p.image && (
          <span style={{ display: 'block', aspectRatio: '2 / 1', background: 'var(--k-skel, rgba(127,127,127,.15))', overflow: 'hidden' }}>
            {!broken && (
              // eslint-disable-next-line @next/next/no-img-element -- 남의 사이트 그림(og:image)이라 next/image 최적화를 거치지 않는다
              <img src={p.image} alt="" referrerPolicy="no-referrer" loading="lazy" decoding="async" draggable={false} onError={() => setBroken(true)}
                style={{ display: 'block', width: '100%', height: '100%', objectFit: 'cover' }} />
            )}
          </span>
        )}
        <span style={{ display: 'block', padding: '10px 12px 11px' }}>
          <span style={{ ...clamp(2), fontSize: 16, fontWeight: 700, lineHeight: '22px', letterSpacing: '-.2px', wordBreak: 'break-word' }}>{p.title}</span>
          {p.description && <span style={{ ...clamp(2), marginTop: 2, fontSize: 14.5, lineHeight: '21px', color: 'var(--k-t3)', wordBreak: 'break-word' }}>{p.description}</span>}
          <span style={{ display: 'block', marginTop: 3, fontSize: 14.5, lineHeight: '21px', color: 'var(--k-link, #63A6F1)', textDecoration: 'underline', textUnderlineOffset: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{p.host}</span>
        </span>
      </a>
      <span style={{ display: 'flex', flexDirection: 'column', alignItems: mine ? 'flex-end' : 'flex-start', justifyContent: 'center', position: 'relative', minWidth: 30 }}>
        <button type="button" aria-label="링크 공유" className="k-press" onClick={(e) => { e.stopPropagation(); void shareLink(p.url) }}
          style={{ width: 30, height: 30, borderRadius: 15, border: 0, padding: 0, background: 'var(--k-react, #2D2D2D)', color: 'var(--k-t1)', display: 'grid', placeItems: 'center', cursor: 'pointer', flexShrink: 0 }}>
          <TossIcon name="share" size={15} />
        </button>
        {side && <span style={{ position: 'absolute', bottom: 0, [mine ? 'right' : 'left']: 0, display: 'flex' }}>{side}</span>}
      </span>
    </div>
  )
}
