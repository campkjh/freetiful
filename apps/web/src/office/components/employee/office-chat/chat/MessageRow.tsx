'use client'

/**
 * 말풍선 한 줄(카톡 녹화 그대로) — 상대: 아바타 36 스쿼클(x10) + 이름 12 회색 + 말풍선 #252525(x52) · 나: 파랑 #3182F6 오른쪽(261116 노랑 → 파랑).
 * 묶음(같은 사람·같은 분) 첫 줄에만 아바타·이름·꼬리 모서리(4) · 그 분의 마지막 줄에만 시각 · 안 읽은 사람 수 = 노란 숫자(시각 위).
 * 이모지만 1~3개 = 말풍선 없이 크게 · 답장 = 말풍선 안 위칸(‘X에게 답장’ + 원문, 누르면 원문으로) · 멘션 = 파랑 · 공감 = 아래 알약 + 더하기.
 * 이슈 카드(버그·추가개발)와 이미지 분석 카드는 말풍선 아래. 길게 누르면(또는 오른쪽 클릭) 메뉴.
 */
import { memo, useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { flushSync } from 'react-dom'
import { OFFICE_CATEGORY_LABEL, type OfficeIssue } from '@/office/lib/office-chat/contract'
import { fileSizeLabel, kstTime } from '@/office/lib/office-chat/client'
import { emojiOnlyCount, segments } from '@/office/lib/office-chat/room-logic'
import { gifSources, imageBox, stableSrc } from '@/office/lib/office-chat/media'
import IssueCard from '../IssueCard'
import { catTone } from '../officeKit'
import { previewKindOf } from '@/office/lib/office-chat/file-kind'
import type { Msg } from './useRoomFeed'
import { FileBadge } from './FileBadge'
import { BUBBLE_RADIUS, BUBBLE_TAIL_H, BUBBLE_TAIL_PATH, BUBBLE_TAIL_W, consumeSendFlight } from './sendFlight'
import { KAvatar, Spinner, TossIcon } from './chatKit'
import { isVideoAttachment } from '@/office/lib/office-chat/video'
import { VideoBubble } from './VideoBubble'
import { triggerHaptic } from '@/office/lib/utils/haptics'
import { toast } from 'sonner'
import { KEmoji, KakaoPhotoGrid, KakaoReactRow } from '../store/kakao/KakaoChat'
import { firstPreviewUrl } from '@/office/lib/chat/link-preview'
import { LinkPreviewCard, useLinkPreview } from './LinkPreviewCard'
import { useRouter } from 'next/navigation'
import { goOffice } from '@/lib/desk/env'
import { wsLinkOf } from '@/office/lib/office-chat/ws-link'

export const AVATAR_X = 10
export const BUBBLE_X = 52

export type RowHandlers = {
  onLongPress: (m: Msg, el: HTMLElement) => void
  onReact: (m: Msg, emoji: string) => void
  onAddReaction: (m: Msg, el: HTMLElement) => void
  onReactors: (m: Msg) => void
  onOpenFile: (m: Msg) => void
  onJump: (id: string) => void
  onIssueChanged: () => void
  /** 사진이 다 받아졌다 — apply() 가 자리(200×150)를 실제 크기로 바꾼다(동기). 부르는 쪽이 그 앞뒤로 재서 스크롤을 맞춘다 */
  onImageLoad: (apply: () => void) => void
  onRetry: (m: Msg) => void
  onDiscard: (m: Msg) => void
  /** 남의 말풍선 아바타 누름 → 프로필(사내 채팅 단체방 '1:1 채팅', 00390). 없으면(가게 채팅·1:1·옛 화면) 아바타는 그냥 그림 — 종전 그대로 */
  onProfile?: (m: Msg) => void
  /** 사진 묶음(kakao 판 바둑판)의 한 장을 크게 — 없으면 그 글 첫 장(onOpenFile). urls = 그 말풍선 묶음 전부(뷰어 옆으로 넘기기 · 261206) */
  onOpenPhoto?: (m: Msg, url: string, urls?: readonly string[]) => void
}

export function DayPill({ day, label, onClick }: { day: string; label: string; onClick: () => void }) {
  return (
    <div data-day={day} style={{ display: 'flex', justifyContent: 'center', margin: '18px 0 14px' }}>
      <button type="button" onClick={onClick} className="k-press"
        style={{ height: 26, padding: '0 10px 0 13px', borderRadius: 13, border: 0, background: 'var(--k-pill)', color: 'var(--k-t2)', fontSize: 12, fontWeight: 500, display: 'flex', alignItems: 'center', gap: 2 }}>
        {label}<TossIcon name="arrowRight" size={11} />
      </button>
    </div>
  )
}

/**
 * 글 칠하기 — 멘션 = 파랑(카톡 단톡방 그대로 · 261205 사장 "태그를 했을 때 저런식으로 내 태그가") · **나를 부른 멘션(@내 이름)** = 진한 파랑 바탕 칸 + 흰 글.
 * 링크 = 남의 말풍선은 파랑 밑줄(누르면 열림) · 내 말풍선(파랑 바탕)은 글색 그대로 밑줄.
 */
function Body({ text, names, query, mine, meName }: { text: string; names: readonly string[]; query: string; mine: boolean; meName?: string | null }) {
  const segs = segments(text, { names, query })
  const meTag = meName ? `@${meName}` : null
  return (
    <>
      {segs.map((s, i) => s.kind === 'text' ? <span key={i}>{s.t}</span>
        : s.kind === 'mention' ? (mine ? <span key={i} style={{ color: 'var(--k-on-mine)', fontWeight: 700 }}>{s.t}</span>
          : s.t === meTag ? <span key={i} data-k-mention-me="" style={{ color: 'var(--k-mention-me-ink)', background: 'var(--k-mention-me-bg)', borderRadius: 3, padding: '0 1px', boxDecorationBreak: 'clone', WebkitBoxDecorationBreak: 'clone' }}>{s.t}</span>
            : <span key={i} style={{ color: 'var(--k-link)' }}>{s.t}</span>)
          : s.kind === 'link' ? <a key={i} href={s.t} data-k-link onClick={(e) => e.stopPropagation()} target="_blank" rel="noreferrer noopener" style={{ color: mine ? 'inherit' : 'var(--k-link)', textDecoration: 'underline', textUnderlineOffset: 2, wordBreak: 'break-all' }}>{s.t}</a>
            : <mark key={i} style={{ background: 'var(--k-hit-on)', color: '#191919', borderRadius: 3, padding: '0 1px' }}>{s.t}</mark>)}
    </>
  )
}

function Meta({ mine, unread, time, pending, bookmarked, edited = false, roomy = false }: { mine: boolean; unread: number; time: string | null; pending: boolean; bookmarked: boolean; edited?: boolean; roomy?: boolean }) {
  return (
    <span style={{ display: 'flex', flexDirection: 'column', alignItems: mine ? 'flex-end' : 'flex-start', justifyContent: 'flex-end', gap: 1, flexShrink: 0, paddingBottom: 1, minWidth: 0 }}>
      {pending ? <Spinner size={11} /> : unread > 0 ? <span style={{ fontSize: 10.5, fontWeight: 700, color: 'var(--k-yellow)', lineHeight: '12px', letterSpacing: 0 }}>{unread}</span> : null}
      {(time || bookmarked || edited) && (
        <span style={{ display: 'flex', alignItems: 'center', gap: 2, fontSize: roomy ? 13 : 10.5, color: 'var(--k-time)', whiteSpace: 'nowrap', lineHeight: roomy ? '16px' : '13px', letterSpacing: 0 }}>
          {bookmarked && <span style={{ display: 'flex', color: 'var(--k-yellow)' }}><TossIcon name="bookmark" size={10} /></span>}
          {edited && <span>수정됨</span>}
          {time}
        </span>
      )}
    </span>
  )
}

/** 사진 받기 전 자리 높이(크기를 모르는 옛 사진 — 스켈레톤과 같은 200×150) */
const IMG_HOLD_H = 150
/**
 * 이 화면에서 한 번 받은 사진 주소 — 다시 그려질 때(캡처 들어가고 나오기 = 줄 전부 새로 그림) 자리부터 시작하지 않는다.
 * 자리로 줄었다 다시 커지면 앵커링 없는 엔진에서 보던 자리가 영영 밀렸다(3차 11). 너무 커지면 오래된 것부터 뺀다.
 */
const LOADED_SRC = new Set<string>()
function rememberLoaded(src: string) {
  LOADED_SRC.delete(src)
  LOADED_SRC.add(src)
  while (LOADED_SRC.size > 3000) LOADED_SRC.delete(LOADED_SRC.values().next().value as string)
}
/** 크기 없이 올라온 옛 사진 — 한 번 받으면 경로별 픽셀 크기를 기억해 다음 진입부터 처음부터 제 자리로 */
const DIMS = new Map<string, { w: number; h: number }>()
/** 말풍선 사진 상자 — 예전 CSS(폭 min(230, 60vw) · 최소 120 · 높이 300)와 같은 크기: 비율 유지 · 아주 가는 그림만 잘림(media.imageBox) */
const boxOf = (w: number, h: number) => imageBox(w, h, typeof window === 'undefined' ? 390 : window.innerWidth)
/** 크기를 아는 사진(올릴 때 잰 값 · 전에 받아 본 값)의 상자 — 모르면 null */
export function knownImageBox(path: string, w?: number, h?: number): { w: number; h: number } | null {
  const d = w && h ? { w, h } : DIMS.get(path)
  return d ? boxOf(d.w, d.h) : null
}
/**
 * 말풍선 사진 — 크기를 알면 처음부터 그 상자(목록이 밀리지 않음)에 자리 무늬를 깔고, 다 받으면 스르르 나타난다(뚝 금지, 261116).
 * 크기를 모르는 옛 사진만 200×150 자리 → 실제 크기로 바뀌며, 그 바꾸기는 onReady(apply) 안에서 동기로(flushSync) — 부르는 쪽이 앞뒤로 재서 스크롤을 맞춘다(2차 9·3차 12).
 */
function ChatImage({ src: raw, path, alt, radius, w, h, onReady }: { src: string; path: string; alt: string; radius: string | number; w?: number; h?: number; onReady: (apply: () => void) => void }) {
  const src = stableSrc(path, raw)
  const box = knownImageBox(path, w, h)
  const [ready, setReady] = useState(() => LOADED_SRC.has(src))
  // 처음부터 받아 둔 사진이면 나타나는 움직임 없이(다시 그려질 때 깜빡이지 않게)
  const [instant] = useState(ready)
  const [settled, setSettled] = useState(ready)
  const done = (e: React.SyntheticEvent<HTMLImageElement>) => {
    rememberLoaded(src)
    const img = e.currentTarget
    if (!(w && h) && img.naturalWidth > 0 && img.naturalHeight > 0 && !DIMS.has(path)) {
      DIMS.set(path, { w: img.naturalWidth, h: img.naturalHeight })
      while (DIMS.size > 3000) DIMS.delete(DIMS.keys().next().value as string)
    }
    if (ready) return
    // 상자 크기가 그대로면 목록이 안 밀린다 — 보정 없이 나타나기만
    if (box) setReady(true)
    else onReady(() => flushSync(() => setReady(true)))
  }
  const size: CSSProperties = box ? { width: box.w, height: box.h } : ready ? { maxWidth: 'min(230px, 60vw)', minWidth: 120, maxHeight: 300 } : { width: 200, height: IMG_HOLD_H }
  return (
    <span className={ready ? undefined : 'k-skel'}
      style={{ display: 'block', width: box ? box.w : 'fit-content', height: box?.h, borderRadius: radius, overflow: 'hidden', background: ready && !settled ? 'var(--k-skel)' : undefined }}>
      {/* eslint-disable-next-line @next/next/no-img-element -- 서명 주소(1시간) 이미지라 next/image 최적화를 거치지 않는다 */}
      <img src={src} alt={alt} draggable={false} onLoad={done} onError={done} decoding="async"
        onTransitionEnd={() => setSettled(true)}
        style={{ display: 'block', objectFit: 'cover', ...size, opacity: ready ? 1 : 0, transition: instant ? undefined : 'opacity .32s ease' }} />
    </span>
  )
}

/**
 * GIF(GIPHY) 말풍선 — 크기(w·h)가 늘 있어 처음부터 제 상자에 자리 무늬 → 다 받으면 스르르(뚝 금지 · 목록이 밀리지 않음).
 * 그림 = 같은 GIPHY 폴더의 가벼운 200w.webp(GIPHY 판 격자에서 본 주소라 보통 바로 뜬다) → 안 뜨면 200w.gif → 원래 주소(2MB 대 원본은 맨 끝) → 'GIF' 자리.
 * contain — 세로로 긴 스티커가 300 높이에서 위아래 잘리지 않게(상자가 이미 비율대로라 아주 가는 것만 양옆이 빈다 · 그림만 있는 글은 바탕 투명).
 * 서명 주소가 아니라 stableSrc 를 거치지 않는다.
 */
function GifImage({ url, path, w, h, radius }: { url: string; path: string; w?: number; h?: number; radius: string | number }) {
  const [sources] = useState(() => gifSources(url))
  const [at, setAt] = useState(0)
  const src = sources[at] ?? ''
  const box = gifBox(path, w, h)
  const [ready, setReady] = useState(() => LOADED_SRC.has(src))
  const [instant] = useState(ready)
  const broken = at >= sources.length
  return (
    <span className={ready || broken ? undefined : 'k-skel'} style={{ display: 'block', width: box.w, height: box.h, borderRadius: radius, overflow: 'hidden' }}>
      {broken ? (
        <span style={{ display: 'flex', width: '100%', height: '100%', alignItems: 'center', justifyContent: 'center', background: 'var(--k-card2)', color: 'var(--k-t3)', fontSize: 13, fontWeight: 700, letterSpacing: 0 }}>GIF</span>
      ) : (
        // eslint-disable-next-line @next/next/no-img-element -- GIPHY 움짤(애니메이션)이라 next/image 최적화를 거치지 않는다
        <img src={src} alt="GIF" draggable={false} decoding="async"
          onLoad={() => { rememberLoaded(src); setReady(true) }}
          onError={() => setAt((i) => i + 1)}
          style={{ display: 'block', width: box.w, height: box.h, objectFit: 'contain', opacity: ready ? 1 : 0, transition: instant ? undefined : 'opacity .32s ease' }} />
      )}
    </span>
  )
}
/**
 * 카톡 꼬리(261205 사장 "톡방에 말풍선에 꼬리들 전부 다 추가해줘 · 유앤미나 도깨비 등등은 말풍선 꼬리가 없어") — 카톡 판(유앤미)·사내 채팅처럼
 * 골타(iMessage) 모양이 아닌 말풍선은 묶음 **첫** 말풍선 위 모서리에 카톡 꼬리(상대 = 왼쪽 위 · 나 = 오른쪽 위). 그 모서리는 0(꼬리 윗변과 한 줄).
 * 그림은 왼쪽(상대) 기준 — 오른쪽 1px 은 말풍선 안으로 겹쳐 이음매가 안 보이게. 꼬리 끝이 아바타(오른쪽 끝 46)에 닿지 않게 밖으로 5px 만.
 */
export const KAKAO_TAIL_W = 6
export const KAKAO_TAIL_H = 10
export const KAKAO_TAIL_PATH = 'M6 0H1.5C.45 0 0 1 .65 1.7C2.6 3.9 4.2 6.4 5 10H6Z'

/**
 * 말풍선 꼬리 한 장 — 'imessage' = 골타(묶음 마지막 말풍선 아래 모서리 · 아래로 6px 걸림) · 'kakao' = 카톡(묶음 첫 말풍선 위 모서리).
 * 칠 = 말풍선과 같은 색(부르는 쪽이 같은 변수 — 나이트·모닝·카톡 판 방 배경 변수 그대로 따라간다). 말풍선과 같은 칸(position: relative) 안에 둔다.
 */
export function BubbleTail({ look, mine, fill }: { look: 'imessage' | 'kakao'; mine: boolean; fill: string }) {
  if (look === 'imessage') return (
    <svg data-k-tail="" aria-hidden width={BUBBLE_TAIL_W} height={BUBBLE_TAIL_H} viewBox={`0 0 ${BUBBLE_TAIL_W} ${BUBBLE_TAIL_H}`}
      style={{ position: 'absolute', bottom: -(BUBBLE_TAIL_H - 8), [mine ? 'right' : 'left']: 0, transform: mine ? undefined : 'scaleX(-1)', overflow: 'visible', pointerEvents: 'none' }}>
      <path d={BUBBLE_TAIL_PATH} fill={fill} />
    </svg>
  )
  return (
    <svg data-k-tail="kakao" aria-hidden width={KAKAO_TAIL_W} height={KAKAO_TAIL_H} viewBox={`0 0 ${KAKAO_TAIL_W} ${KAKAO_TAIL_H}`}
      style={{ position: 'absolute', top: 0, [mine ? 'right' : 'left']: -(KAKAO_TAIL_W - 1), transform: mine ? 'scaleX(-1)' : undefined, overflow: 'visible', pointerEvents: 'none' }}>
      <path d={KAKAO_TAIL_PATH} fill={fill} />
    </svg>
  )
}

/** GIF 상자 — 크기는 늘 있다(없으면 예전 자리 200×150) */
const gifBox = (path: string, w?: number, h?: number) => knownImageBox(path, w, h) ?? { w: 200, h: IMG_HOLD_H }

/**
 * 꾹 누르기 판정(가게 채팅 — 옛 가게 화면 그대로): 포인터 이벤트 · ms 동안 누름 · slop(px)보다 움직이면 취소 · pointercancel(스크롤 시작) 취소.
 * 없으면(사내 채팅) 예전 그대로: 터치 430ms · 손가락이 조금이라도 움직이면 취소.
 */
export type LongPressSpec = { ms: number; slop: number }
export const STORE_LONG_PRESS: LongPressSpec = { ms: 450, slop: 10 }

export const MessageRow = memo(function MessageRow({ m, mine, head, tail, fresh, unread, issue, names, query, current, bookmarked, me, canHandoff, employeeId, h, press: pressSpec, hideTime = false, dense = true, noAi = false, imessage = false, kakao = false, meName = null }: {
  m: Msg; mine: boolean; head: boolean; tail: boolean; fresh: boolean; unread: number; issue: OfficeIssue | null
  names: readonly string[]; query: string; current: boolean; bookmarked: boolean; me: string; canHandoff: boolean; employeeId: string; h: RowHandlers
  press?: LongPressSpec
  /** 시각 숨김(가게 채팅 — 아가씨 앱 초이스톡 읽기 전용 옛 화면 그대로). 사내 채팅은 안 넘긴다 */
  hideTime?: boolean
  /** false = 큰 글(회사웹 PC 대시보드 — 옆 칸들이 16·18 이라 옛 크기 그대로: 말풍선 16 · 시각 13). 사내 채팅은 안 넘긴다(기본 true = 15 · 10.5) */
  dense?: boolean
  /** AI 가 읽지 않는 방(사내 채팅 1:1, 00390) — 'AI 가 맞춰 보는 중' 표지를 안 그린다. 기본 false = 종전 그대로 */
  noAi?: boolean
  /** 골든타워 톡방(261128 사장 영상) — iMessage 말풍선: 모서리 17 전부 둥글게 + 묶음 마지막 글에 꼬리 + 보낸 글은 입력칸에서 날아와 앉음(sendFlight) */
  imessage?: boolean
  /** 유앤미 톡(261204 사장 카톡 아이폰 영상) — 리액션 줄 = 알약 하나(이모지 + 합계) · ⊕ · 👤 동그라미, 사진 묶음 = 한 말풍선 바둑판. 'dark'|'light' = 방 바탕 밝기. 기본 false = 종전 그대로 */
  kakao?: false | 'dark' | 'light'
  /** 내 이름 — 글 속 '@내 이름'을 카톡처럼 진한 파랑 칸으로(names 에 있어야 멘션으로 잡힌다). 없으면 칸 없이 파랑 */
  meName?: string | null
}) {
  const bubbleRef = useRef<HTMLDivElement | null>(null)
  const lineRef = useRef<HTMLDivElement | null>(null)
  // 방금 보낸 내 글 = 비행(입력칸 → 제자리)이 이 말풍선을 기다리고 있으면 넘겨준다(칠하기 전에 숨김)
  useLayoutEffect(() => {
    if (!imessage || !mine || !fresh || !m.body || !lineRef.current) return
    const flight = consumeSendFlight(m.body)
    if (!flight) return
    lineRef.current.closest('[data-mid]')?.classList.remove('k-grow') // 비행이 등장을 맡는다(커지기 겹침 방지)
    flight.land(lineRef.current, bubbleRef.current)
  // 처음 붙을 때 한 번만
  // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])
  // 꾹 누름 = 말풍선 크기 그대로 메뉴만(261219 사장 "말풍선 꾹 누르면 스케일다운 되는데 이거 없애줘" — 261205 의 줄어듦을 뺐다).
  // 메뉴 자리는 바깥 칸(anchorRef)으로 잰다. unitRef·unpress 는 남은 표지(data-k-pressed)를 지우는 데만 쓴다.
  const anchorRef = useRef<HTMLDivElement | null>(null)
  const unitRef = useRef<HTMLDivElement | null>(null)
  const unpress = () => {
    unitRef.current?.removeAttribute('data-k-pressed')
  }
  const press = useRef<number | null>(null)
  const pressAt = useRef<{ x: number; y: number } | null>(null)
  const start = (ms: number) => {
    press.current = window.setTimeout(() => {
      press.current = null
      unpress()
      // 진동은 메뉴를 실제로 여는 쪽(StoreChatRoom·ChatRoom onLongPress)이 — 안 열리는 글(보내는 중 등)엔 울리지 않게
      if (anchorRef.current) h.onLongPress(m, anchorRef.current)
    }, ms)
  }
  const cancel = () => { if (press.current) { window.clearTimeout(press.current); press.current = null } pressAt.current = null; unpress() }
  // 줄(memo)이 누르는 도중 내려가도 타이머가 남지 않게
  useEffect(() => () => {
    if (press.current) window.clearTimeout(press.current)
  }, [])
  const pressHandlers = pressSpec ? {
    onPointerDown: (e: React.PointerEvent) => { if (e.button !== 0) return; cancel(); pressAt.current = { x: e.clientX, y: e.clientY }; start(pressSpec.ms) },
    onPointerMove: (e: React.PointerEvent) => { const a = pressAt.current; if (a && Math.hypot(e.clientX - a.x, e.clientY - a.y) > pressSpec.slop) cancel() },
    onPointerUp: cancel, onPointerCancel: cancel, onPointerLeave: cancel,
  } : { onTouchStart: () => start(430), onTouchEnd: cancel, onTouchMove: cancel, onTouchCancel: cancel }
  const att = m.attachment
  const big = !att && !m.reply_to ? emojiOnlyCount(m.body) : 0
  // 동영상(저장 꼴 file · 261116) = 파일 줄 대신 동영상 말풍선
  const video = isVideoAttachment(att)
  const grid = kakao && m.photo_grid && m.photo_grid.length > 1 && !m.deleted ? m.photo_grid : null
  // 사진·GIF·동영상만 있는 글 = 말풍선 바탕 없이 그림만
  const imageOnly = (att?.kind === 'image' || att?.kind === 'gif' || video || !!grid) && !m.body && !m.reply_to
  // 답장 + 그림만(글 없음) — 답장 머리는 말풍선을 넓히지 못한다(폭 0 + 최소 100% = 말풍선 폭 = 그림 폭 · 머리 글은 말줄임).
  // 머리(최대 262)가 그림(GIF 200)보다 넓으면 그림 오른쪽에 말풍선 색(파랑) 띠가 남았다(리뷰). 그림 폭을 몰라도 되어
  // 크기 없는 옛 사진·못 읽은 HEIC·크기 읽기 시간 초과 사진도 같다(받은 뒤 DIMS 를 배워도 memo 줄은 다시 안 그려져 띠가 남던 것) · 동영상도 같다
  const mediaReply = !!m.reply_to && !m.body && (att?.kind === 'image' || (att?.kind === 'gif' && !!att.url) || video)
  const clipLine: CSSProperties = { overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }
  const name = m.sender_name || m.sender_login
  // 골타 = 17 — 꼬리 모양(BUBBLE_TAIL_PATH)이 한 줄 말풍선(높이 34 → 실제 모서리 17)에 맞춰 떠 있어서, 18 이면 두 줄 이상 말풍선에서 꼬리 이음매가 턱진다(261128 사장 "2줄 이상은 꼬리가 살짝 이상해")
  const R = imessage ? BUBBLE_RADIUS : 16
  // 링크 카드(261205 사장 — 카톡 단톡방 카드) — 글의 첫 링크 하나 · 지운 글·보내는 중엔 없음
  // 워크스페이스 업로드 알림(261221) — 주소 줄은 숨기고 글 아래 [바로가기] 단추 · 링크 카드는 안 만든다
  const ws = m.deleted ? null : wsLinkOf(m.body)
  const router = useRouter()
  const preview = useLinkPreview(!m.deleted && !m.pending && !m.failed ? firstPreviewUrl(ws ? ws.text : m.body) : null, h.onImageLoad)
  // 꼬리(261205 — 모든 채팅) — 골타 = 묶음 마지막 아래 · 그 밖(카톡 판·사내 채팅) = 묶음 첫 위 모서리. 바탕 없는 그림·큰 이모지엔 없음
  const tailLook: 'imessage' | 'kakao' | null = big || imageOnly ? null : imessage ? (tail ? 'imessage' : null) : head ? 'kakao' : null
  // 카톡 꼬리가 붙는 모서리 = 0(꼬리 윗변과 이어짐) · 꼬리 없는 첫 줄(그림만)은 예전 그대로 4
  const headCorner = tailLook === 'kakao' ? 0 : 4
  const radius = imessage ? `${R}px` : mine ? `${R}px ${head ? headCorner : R}px ${R}px ${R}px` : `${head ? headCorner : R}px ${R}px ${R}px ${R}px`
  const reactions = Object.entries(m.reactions ?? {}).filter(([, ids]) => ids.length).sort((a, b) => b[1].length - a[1].length)
  const tone = catTone(m.category)
  const showChip = m.category !== 'free' && (m.category_source === 'user' || m.category_source === 'ai') && head
  const time = tail && !hideTime ? kstTime(m.created_at) : null
  const bubbleStyle: CSSProperties = big ? { background: 'transparent' } : imageOnly ? { borderRadius: radius, overflow: 'hidden' } : {
    background: mine ? 'var(--k-mine)' : 'var(--k-bubble)', color: mine ? 'var(--k-on-mine)' : 'var(--k-on-bubble)', borderRadius: radius,
  }
  let inner: ReactNode
  if (big) {
    inner = <div className="k-emoji-pop" style={{ fontSize: big === 1 ? 72 : 48, lineHeight: 1.08, padding: '2px 0', letterSpacing: 2 }}>{m.body.trim()}</div>
  } else {
    inner = (
      <>
        {m.reply_to && (
          <button type="button" onClick={(e) => { e.stopPropagation(); if (!m.reply_to!.deleted) h.onJump(m.reply_to!.id) }}
            style={{ display: 'block', boxSizing: 'border-box', ...(mediaReply ? { width: 0, minWidth: '100%' } : { width: '100%' }), textAlign: 'left', border: 0, background: 'transparent', color: 'inherit', padding: '8px 11px 7px', cursor: 'pointer', borderBottom: `1px solid ${mine ? 'rgba(0,0,0,.12)' : 'var(--k-line)'}` }}>
            <span style={{ display: 'block', fontSize: 12, fontWeight: 700, opacity: 0.92, ...(mediaReply ? clipLine : {}) }}>{m.reply_to.sender_name || '알 수 없음'}에게 답장</span>
            <span style={{ display: 'block', fontSize: 12, marginTop: 2, opacity: 0.62, ...clipLine, maxWidth: mediaReply ? undefined : 240 }}>
              {!m.reply_to.deleted && m.reply_to.video && <TossIcon name="video" size={12} style={{ display: 'inline-block', verticalAlign: -2, marginRight: 3 }} />}
              {m.reply_to.deleted ? '삭제된 메시지예요' : m.reply_to.body || (m.reply_to.kind === 'image' ? '사진' : m.reply_to.kind === 'gif' ? 'GIF' : m.reply_to.video ? '동영상' : m.reply_to.kind === 'file' ? '파일' : '')}
            </span>
          </button>
        )}
        {grid && <KakaoPhotoGrid urls={grid} width={Math.min(246, typeof window === 'undefined' ? 246 : window.innerWidth - 132)} onOpen={(u) => (h.onOpenPhoto ? h.onOpenPhoto(m, u, grid) : h.onOpenFile(m))} />}
        {!grid && att?.kind === 'image' && (
          m.attachment_url ? (
            <button type="button" onClick={(e) => { e.stopPropagation(); h.onOpenFile(m) }} style={{ display: 'block', border: 0, padding: 0, background: 'transparent', cursor: 'zoom-in', lineHeight: 0 }}>
              <ChatImage src={m.attachment_url} path={att.path} alt={att.name} radius={imageOnly ? radius : 0} w={att.w} h={att.h} onReady={h.onImageLoad} />
            </button>
          ) : (() => {
            // 올리는 중(주소 전) — 크기를 알면 그 상자로(주소가 와도 자리 그대로)
            const b = knownImageBox(att.path, att.w, att.h)
            return <div className="k-skel" style={{ width: b?.w ?? 200, height: b?.h ?? 150, borderRadius: imageOnly ? radius : 0 }} />
          })()
        )}
        {att?.kind === 'gif' && att.url && (
          <button type="button" aria-label="GIF 크게 보기" onClick={(e) => { e.stopPropagation(); h.onOpenFile(m) }} style={{ display: 'block', border: 0, padding: 0, background: 'transparent', cursor: 'zoom-in', lineHeight: 0 }}>
            <GifImage key={att.url} url={att.url} path={att.path} w={att.w} h={att.h} radius={imageOnly ? radius : 0} />
          </button>
        )}
        {video && att && <VideoBubble att={att} url={m.attachment_url} radius={imageOnly ? radius : 0} onOpen={() => h.onOpenFile(m)} id={m.pending ? undefined : m.id} employeeId={employeeId} />}
        {att?.kind === 'file' && !video && (
          <button type="button" onClick={(e) => { e.stopPropagation(); h.onOpenFile(m) }} disabled={m.pending}
            style={{ display: 'flex', alignItems: 'center', gap: 11, width: 'min(250px, 64vw)', padding: '11px 12px', border: 0, background: 'transparent', color: 'inherit', cursor: 'pointer', textAlign: 'left' }}>
            <span style={{ display: 'flex', borderRadius: 12, flexShrink: 0, boxShadow: mine ? '0 0 0 1.5px rgba(255,255,255,.55)' : undefined }}>
              <FileBadge name={att.name} mime={att.mime} size={40} radius={12} />
            </span>
            <span style={{ minWidth: 0, flex: 1 }}>
              <span style={{ display: 'block', fontSize: 14, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{att.name}</span>
              <span style={{ display: 'block', fontSize: 12, opacity: 0.6, marginTop: 2 }}>{fileSizeLabel(att.size)} · {previewKindOf(att.name, att.mime) === 'card' ? '받기' : '미리보기'}</span>
            </span>
            <span style={{ display: 'flex', opacity: 0.55 }}><TossIcon name="arrowRight" size={16} /></span>
          </button>
        )}
        {m.body && (
          // 글씨 크기·글꼴 = 채팅 '맞춤 설정'(look/chatLook.ts — 글 목록 칸 변수). 변수가 없으면 예전 그대로(배수 1 · 글꼴은 물려받음)
          <div data-k-msg-text style={{ padding: dense ? '7px 11px' : '8px 12px', fontSize: `calc(${dense ? 15 : 16}px * var(--k-msg-scale, 1))`, lineHeight: `calc(${dense ? 20 : 23}px * var(--k-msg-scale, 1))`,
            fontFamily: 'var(--k-msg-font)', whiteSpace: 'pre-wrap', wordBreak: 'break-word', overflowWrap: 'anywhere' }}>
            {m.activity_tag && <span data-chat-activity="assignment" style={{ display: 'inline-flex', alignItems: 'center', verticalAlign: 'middle', marginRight: 6, padding: '1px 6px', borderRadius: 4, fontSize: 11, lineHeight: '17px', fontWeight: 700, letterSpacing: 0, background: mine ? 'rgba(255,255,255,.22)' : 'var(--k-hit)', color: mine ? 'inherit' : 'var(--k-blue)' }}>{m.activity_tag}</span>}
            <Body text={ws ? ws.head : m.body} names={names} query={query} mine={mine} meName={meName} />
            {ws?.rest && <span data-chat-ws-path style={{ display: 'block', marginTop: 3, fontSize: `calc(13px * var(--k-msg-scale, 1))`, lineHeight: 1.45, opacity: 0.55 }}>{ws.rest}</span>}
            {ws && <button type="button" data-chat-ws-open className="k-press" aria-label="워크스페이스에서 보기"
              onClick={(e) => { e.stopPropagation(); triggerHaptic('light'); goOffice(ws.path, (p) => router.push(p)) }}
              style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 4, width: '100%', minWidth: 200, height: 44, marginTop: 10, marginBottom: 2, border: 0, borderRadius: 14,
                background: mine ? 'rgba(255,255,255,.22)' : 'var(--k-btn2, #E8F3FF)', color: mine ? 'inherit' : 'var(--k-on-btn2, #1B64DA)', fontSize: 15, fontWeight: 600, letterSpacing: '-.2px', cursor: 'pointer', whiteSpace: 'nowrap' }}>
              바로가기<TossIcon name="arrowRight" size={15} />
            </button>}
            {/* 정산 공유 글 = 글 아래 버튼(261128 사장 "위에 있으니 이질적 · 하단에 자연스럽게"). 태그 안 된 사람은 잠금 → 누르면 '열람권한이 없습니다' */}
            {m.settlement_share_id && <button type="button" data-chat-settlement-open data-locked={m.settlement_locked || undefined} className="k-press"
              aria-label={m.settlement_locked ? '정산내역 열람권한 없음' : '정산내역 보기'}
              onClick={(e) => {
                e.stopPropagation()
                if (m.settlement_locked) { triggerHaptic('rigid'); toast('열람권한이 없습니다', { description: '태그된 가게·사람만 정산내역을 볼 수 있어요.' }); return }
                triggerHaptic('light'); window.dispatchEvent(new CustomEvent('golta-tools', { detail: { mode: 'settlements', shareId: m.settlement_share_id } }))
              }}
              style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 6, width: '100%', minWidth: 200, height: 44, marginTop: 10, marginBottom: 2, border: 0, borderRadius: 14,
                background: mine ? 'rgba(255,255,255,.22)' : 'color-mix(in srgb, currentColor 8%, transparent)', color: 'inherit', fontSize: 15, fontWeight: 600, letterSpacing: '-.2px', cursor: 'pointer',
                opacity: m.settlement_locked ? .55 : 1, whiteSpace: 'nowrap' }}>
              {m.settlement_locked
                ? <><svg width="15" height="15" viewBox="0 0 24 24" aria-hidden><path d="M7 10V7.5a5 5 0 0 1 10 0V10M6 10h12a1 1 0 0 1 1 1v9a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-9a1 1 0 0 1 1-1Z" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>열람권한 없음</>
                : <>정산내역 보기<TossIcon name="arrowRight" size={15} /></>}
            </button>}
          </div>
        )}
      </>
    )
  }
  return (
    <div data-mid={m.id} className={fresh ? 'k-grow' : undefined}
      style={{ transformOrigin: mine ? 'bottom right' : 'bottom left', paddingLeft: mine ? 60 : AVATAR_X, paddingRight: mine ? 12 : 16, marginTop: head ? 15 : 8, position: 'relative' }}>
      <div style={{ display: 'flex', alignItems: 'flex-start', gap: 6, flexDirection: mine ? 'row-reverse' : 'row' }}>
        {!mine && (head ? (h.onProfile ? (
          <button type="button" aria-label={`${name} 프로필`} className="k-press" onClick={(e) => { e.stopPropagation(); h.onProfile?.(m) }}
            style={{ display: 'flex', border: 0, padding: 0, background: 'transparent', cursor: 'pointer', flexShrink: 0, borderRadius: 14 }}>
            <KAvatar name={name} seed={m.sender_login || m.sender_id} size={36} photo={m.sender_photo} />
          </button>
        ) : <KAvatar name={name} seed={m.sender_login || m.sender_id} size={36} photo={m.sender_photo} />) : <span style={{ width: 36, flexShrink: 0 }} />)}
        <div style={{ minWidth: 0, flex: 1, display: 'flex', flexDirection: 'column', alignItems: mine ? 'flex-end' : 'flex-start' }}>
          {!mine && head && (
            <span style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 12, color: 'var(--k-name)', padding: '1px 0 6px', lineHeight: '14px', minWidth: 0, maxWidth: '100%' }}>
              <span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', minWidth: 0 }}>{name}</span>
              {/* 가게 채팅 직급 알약(사장·점장 — 261118). 사내 채팅은 없음 */}
              {m.sender_badge && <span style={{ flexShrink: 0, fontSize: 10.5, fontWeight: 700, lineHeight: '15px', padding: '0 5px', borderRadius: 7, background: 'var(--k-hit)', color: 'var(--k-blue)', letterSpacing: 0 }}>{m.sender_badge}</span>}
            </span>
          )}
          {/* 자동응답 말풍선에 '자동응답' 표지를 안 붙인다(261116 사장 "없애줘") — 사장이 직접 쓴 글과 똑같이 보인다 */}
          {showChip && (
            <span title={m.category_source === 'ai' ? '푸리링이 고름' : '직접 고름'}
              style={{ fontSize: 11, height: 20, padding: '0 7px', borderRadius: 10, background: tone.bg, color: tone.fg, fontWeight: 700, whiteSpace: 'nowrap', display: 'inline-flex', alignItems: 'center', gap: 3, marginBottom: 5 }}>
              {m.category_source === 'ai' ? <TossIcon name="twinkle" size={9} /> : <span style={{ width: 5, height: 5, borderRadius: 3, background: tone.dot }} />}{OFFICE_CATEGORY_LABEL[m.category]}
            </span>
          )}
          <div ref={lineRef} style={{ display: 'flex', alignItems: 'flex-end', gap: 5, flexDirection: mine ? 'row-reverse' : 'row', maxWidth: '100%' }}>
            {/* 바깥 칸 = 메뉴가 재는 자리(안 줄어듦) · 안 칸(data-k-unit) = 말풍선 + 꼬리 한 덩이(꾹 = 같이 줄어듦 · 보내는 중 흐림도 같이) — 꼬리는 말풍선 바로 옆 형제(sendFlight 가 찾는다) */}
            <div ref={anchorRef} style={{ position: 'relative', display: 'flex', minWidth: 0, maxWidth: '100%' }}>
            <div ref={unitRef} data-k-unit="" style={{ position: 'relative', display: 'flex', minWidth: 0, maxWidth: '100%', opacity: m.pending ? 0.6 : 1,
              transformOrigin: tailLook === 'kakao' ? (mine ? '100% 0' : '0 0') : mine ? '100% 100%' : '0 100%' }}>
            <div ref={bubbleRef} data-k-bubble {...pressHandlers}
              onContextMenu={(e) => { e.preventDefault(); unpress(); if (anchorRef.current) h.onLongPress(m, anchorRef.current) }}
              style={{ minWidth: 0, maxWidth: 'min(var(--k-bubble-max, 286px), calc(100vw - 132px))', overflow: 'hidden', transition: 'box-shadow .3s ease',
                WebkitUserSelect: 'none', userSelect: 'none', WebkitTouchCallout: 'none', boxShadow: current ? '0 0 0 2px var(--k-hit-ring)' : undefined, ...bubbleStyle }}>
              {inner}
            </div>
            {tailLook && <BubbleTail look={tailLook} mine={mine} fill={mine ? 'var(--k-mine)' : 'var(--k-bubble)'} />}
            </div>
            </div>
            {!m.failed && !preview && <Meta mine={mine} unread={unread} time={time} pending={!!m.pending} bookmarked={bookmarked} edited={!!m.edited} roomy={!dense} />}
            {m.failed && (
              <span style={{ display: 'flex', gap: 4, flexShrink: 0 }}>
                <button type="button" aria-label="다시 보내기" onClick={() => h.onRetry(m)} style={failBtn}><TossIcon name="refresh" size={13} /></button>
                <button type="button" aria-label="보내지 않기" onClick={() => h.onDiscard(m)} style={failBtn}><TossIcon name="close" size={12} /></button>
              </span>
            )}
          </div>
          {preview && <LinkPreviewCard p={preview} mine={mine} side={<Meta mine={mine} unread={unread} time={time} pending={!!m.pending} bookmarked={bookmarked} edited={!!m.edited} roomy={!dense} />} />}
          {reactions.length > 0 && kakao && (
            <KakaoReactRow reactions={reactions} mine={mine} dark={kakao === 'dark'} onPill={() => h.onReactors(m)} onAdd={(el) => h.onAddReaction(m, el)} onWho={() => h.onReactors(m)} />
          )}
          {reactions.length > 0 && !kakao && (
            <div style={{ display: 'flex', flexWrap: 'wrap', gap: 4, marginTop: 4, justifyContent: mine ? 'flex-end' : 'flex-start' }}>
              {reactions.map(([emoji, ids]) => {
                const minePick = ids.includes(me)
                return (
                  <button key={emoji} type="button" className="k-press k-pop" onClick={() => h.onReact(m, emoji)} onContextMenu={(e) => { e.preventDefault(); h.onReactors(m) }}
                    style={{ height: 24, padding: '0 8px 0 6px', borderRadius: 12, border: 0, background: 'var(--k-react)', display: 'flex', alignItems: 'center', gap: 3, fontSize: 13,
                      boxShadow: minePick ? 'inset 0 0 0 1px var(--k-blue)' : undefined }}>
                    {/* 공감 = 원라인 이모지 그림(사내 채팅도 261208) — 꾹 메뉴 공감 줄과 같은 그림 */}
                    <KEmoji e={emoji} size={16} />
                    <span style={{ fontSize: 12, fontWeight: 600, color: minePick ? 'var(--k-blue)' : 'var(--k-t2)', letterSpacing: 0 }}>{ids.length}</span>
                  </button>
                )
              })}
              <button type="button" aria-label="공감 더하기" className="k-press" onClick={(e) => h.onAddReaction(m, e.currentTarget)}
                style={{ width: 28, height: 24, borderRadius: 12, border: 0, background: 'var(--k-react)', color: 'var(--k-t2)', display: 'flex', alignItems: 'center', justifyContent: 'center', position: 'relative' }}>
                <TossIcon name="emoji" size={15} />
                <span style={{ position: 'absolute', right: 3, top: 2, width: 9, height: 9, borderRadius: 5, background: 'var(--k-react)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="plus" size={8} /></span>
              </button>
            </div>
          )}
          {m.image_summary && (
            <div className="k-rise" style={{ marginTop: 6, maxWidth: 'min(300px, calc(100vw - 110px))', background: 'var(--k-card)', borderRadius: 14, padding: '10px 12px', boxShadow: 'inset 0 0 0 .5px var(--k-line)' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 4, fontSize: 12, fontWeight: 700, color: 'var(--k-blue)' }}><TossIcon name="twinkle" size={11} />이미지 분석</div>
              <div style={{ marginTop: 4, fontSize: 13.5, lineHeight: 1.5, color: 'var(--k-t2)', whiteSpace: 'pre-wrap' }}>{m.image_summary}</div>
            </div>
          )}
        </div>
      </div>
      {issue && issue.status !== 'dismissed' && (
        <div style={{ marginTop: 8, display: 'flex', justifyContent: mine ? 'flex-end' : 'flex-start', paddingLeft: mine ? 0 : BUBBLE_X - AVATAR_X }}>
          <div className="k-rise" style={{ width: 'min(100%, 360px)' }}>
            <IssueCard issue={issue} canHandoff={canHandoff} employeeId={employeeId} onChanged={h.onIssueChanged} />
          </div>
        </div>
      )}
      {!noAi && !issue && (m.category === 'bug' || m.category === 'feature') && m.ai_status === 'pending' && !m.pending && !m.scheduled_at && (
        <div className="k-fade" style={{ marginTop: 6, paddingLeft: mine ? 0 : BUBBLE_X - AVATAR_X, textAlign: mine ? 'right' : 'left', fontSize: 12, color: 'var(--k-blue)', display: 'flex', justifyContent: mine ? 'flex-end' : 'flex-start', alignItems: 'center', gap: 4, fontWeight: 600 }}>
          <span className="oc-dot-live" style={{ display: 'flex' }}><TossIcon name="twinkle" size={11} /></span>푸리링이 프리티풀 기능과 맞춰 보는 중
        </div>
      )}
    </div>
  )
})

const failBtn: CSSProperties = { width: 24, height: 24, borderRadius: 12, border: 0, background: 'var(--k-red)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', padding: 0 }

export function ChatSkeleton() {
  const rows: Array<[boolean, number]> = [[false, 46], [false, 30], [true, 40], [false, 58], [true, 26], [false, 36], [true, 48]]
  return (
    <div style={{ padding: '24px 0 0' }}>
      {rows.map(([mine, w], i) => (
        <div key={i} style={{ display: 'flex', justifyContent: mine ? 'flex-end' : 'flex-start', alignItems: 'flex-start', gap: 6, padding: mine ? '0 12px 0 60px' : `0 16px 0 ${AVATAR_X}px`, marginTop: 14 }}>
          {!mine && <span className="k-skel" style={{ width: 36, height: 36, borderRadius: 14, flexShrink: 0 }} />}
          <span className="k-skel" style={{ width: `${w}%`, height: 34, borderRadius: 16, marginTop: mine ? 0 : 20 }} />
        </div>
      ))}
    </div>
  )
}
