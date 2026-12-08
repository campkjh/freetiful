'use client'

/**
 * 입력창(카톡 iOS 26 녹화) — 유리 알약 48: [+] [메시지 입력 16px] [☺ 옅은 동그라미] [#]. 글이 생기면 # 자리에 노란 보내기(↑) 동그라미가 튀어나온다.
 * 답장 중이면 둥근 판(r24)으로 커진다: 위칸 'X에게 답장' + 원문 + ×, 아래 '답장 메시지 입력' + ☺ (+ 없음).
 * 키보드가 떠 있으면 아래 도구줄: 맞춤법 · 번역 · AI 정리 · # 카테고리 알약 · …
 * '#' = 카테고리 고르기(사내 채팅 1단계 — 기본 자유, AI 가 알아서). 네이티브 유리 입력창이 있으면(앱) 이 웹 입력창은 숨고 같은 단추가 앱에서 온다.
 */
import { useEffect, useLayoutEffect, useRef, useState, type ReactNode, type RefObject } from 'react'
import { OFFICE_CATEGORIES, OFFICE_CATEGORY_LABEL, OFFICE_TEXT_MAX, type OfficeCategory, type OfficeMember } from '@/office/lib/office-chat/contract'
import { mentionCandidates, OFFICE_MENTION_ALL } from '@/office/lib/office-chat/mentions'
import { segments } from '@/office/lib/office-chat/room-logic'
import { catTone } from '../officeKit'
import { KAvatar, TossIcon } from './chatKit'
import { enterSendsNow } from './composerKeys'
import { TokenSpin } from './TokenSpin'

export type CatState = { value: OfficeCategory; picked: boolean; ai: boolean }
export type ComposerInputFormatter = (edit: { prev: string; next: string; start: number; end: number; inputType?: string }) => { value: string; start: number; end: number }

/**
 * 명령 글 그라데이션 — 골타 파랑(#629EF8)에서 보라·분홍으로 흐르는 띠를 글자 모양으로만 칠한다(background-clip:text).
 * 띠 한 장 = 200px(짧은 명령에도 여러 색이 보이게), 한 바퀴에 띠 한 장만큼 옮겨 이음매 없이 흐른다. 커서는 보통 글 색 그대로.
 * 움직임 줄이기 설정과 상관없이 흐른다(사장 지시 — 글자 안 색만 옮겨 가는 작은 움직임 · 앱 GlassTextGlowView 와 같게).
 */
const CMD_GLOW = {
  backgroundImage: 'linear-gradient(90deg, #3B82F6 0%, #629EF8 18%, #A78BFA 38%, #EC4899 50%, #A78BFA 62%, #629EF8 82%, #3B82F6 100%)',
  backgroundSize: '200px 100%', backgroundRepeat: 'repeat', WebkitBackgroundClip: 'text', backgroundClip: 'text',
  color: 'transparent', WebkitTextFillColor: 'transparent', caretColor: 'var(--k-t1)',
} as const
/** 글자(.k-cmd-glow)만 흐른다 — 보내기 단추·입력창 그라데이션은 뺐다(261128 사장 "버튼 그라데이션이랑 인풋 그라데이션 없애줘") */
const CMD_GLOW_CSS = '@keyframes kCmdGlow{from{background-position:0 50%}to{background-position:200px 50%}}'
  + '.k-cmd-glow{animation:kCmdGlow 1.8s linear infinite}'

/**
 * '#' 입력 모드(261201 사장 — 카톡 '#' 녹화 프레임 그대로):
 *   ① # 누름 → + 가 45° 돌아 ✕(옅은 동그라미) · 오른쪽 단추가 접히고 · 글칸 앞에 굵은 '#' · 키보드
 *   ② 그 뒤(약 0.1초) 입력창이 **위로** 커져 둥근 판이 되고 알약이 줄줄이 차오른다(줄 높이 0fr → 1fr)
 *   ③ ✕ → 거꾸로(알약 접힘 · ✕ → + · 단추 다시) — 키보드는 그대로
 * 앱 유리 입력창(iOS)은 판을 품을 수 없어 웹이 같은 폭 판을 입력창 **뒤**에 깐다(StoreChatRoom) — 같은 움직임(useHashMorph)을 쓴다.
 */
/** 카톡 입력창 +·# 옅은 동그라미(테마 줄 색 — 밝음 #ECEDEF · 어두움 #303845 · 옛 안드 웹뷰도 보이게 color-mix 안 씀) */
const KAKAO_FAINT = 'var(--k-line)'
export const HASH_CSS = '.k-hash-grow{display:grid;grid-template-rows:0fr;opacity:0;transition:grid-template-rows .36s cubic-bezier(.2,.9,.3,1),opacity .2s ease}'
  + '.k-hash-grow[data-on]{grid-template-rows:1fr;opacity:1}'
  + '.k-hash-in{min-height:0;overflow:hidden}'
  + '@media(prefers-reduced-motion:reduce){.k-hash-grow{transition:none}}'

/** '#' 판 열고 닫기 — mounted = 그릴지(닫은 뒤 접히는 동안 더) · grown = 커진 상태(열고 delay 뒤 — 먼저 ✕·단추가 바뀌고 판이 커진다) */
export function useHashMorph(on: boolean, delay = 90): { mounted: boolean; grown: boolean } {
  const [mounted, setMounted] = useState(on)
  const [grown, setGrown] = useState(false)
  useEffect(() => {
    if (on) {
      setMounted(true)
      const t = window.setTimeout(() => setGrown(true), delay)
      return () => window.clearTimeout(t)
    }
    setGrown(false)
    const t = window.setTimeout(() => setMounted(false), 420)
    return () => window.clearTimeout(t)
  }, [on, delay])
  return { mounted: on || mounted, grown: on && grown }
}

export type ComposerHash = { chips: ReactNode; onClose: () => void }

/** @이름 칠하기 — 입력칸 글자는 투명(커서만), 같은 자리 뒤 판이 같은 글을 그리며 @이름만 파랗게 */
const MARK_TEXT = { color: 'transparent', WebkitTextFillColor: 'transparent', caretColor: 'var(--k-t1)', position: 'relative', zIndex: 1 } as const
function MarkMirror({ taRef, segs }: { taRef: RefObject<HTMLTextAreaElement | null>; segs: ReturnType<typeof segments> }) {
  const ref = useRef<HTMLDivElement | null>(null)
  // 입력칸이 굴러가 있으면(4줄 넘음) 같은 만큼
  useLayoutEffect(() => { const ta = taRef.current; if (ta && ref.current) ref.current.scrollTop = ta.scrollTop })
  return (
    <div ref={ref} aria-hidden data-mark-mirror=""
      style={{ position: 'absolute', inset: 0, overflow: 'hidden', pointerEvents: 'none', color: 'var(--k-t1)', fontSize: 16, lineHeight: '22px', padding: '13px 0',
        whiteSpace: 'pre-wrap', overflowWrap: 'break-word' }}>
      {segs.map((x, i) => (x.kind === 'mention' ? <span key={i} data-mark="" style={{ color: 'var(--k-blue)' }}>{x.t}</span> : <span key={i}>{x.t}</span>))}
      {'\u200b'}
    </div>
  )
}

export function Composer({ text, setText, taRef, reply, onCancelReply, locked, onUnlock, cat, onPlus, onEmoji, onCat, onSend, onFocus, onBlur, emojiOn = false, placeholder, maxLength = OFFICE_TEXT_MAX, sendLabel = '보내기', replyLabel, enterSends = false, inputFormatter, spin, glow = false, phraseButton = false, modeToggle, hash, marks }: {
  text: string
  setText: (v: string) => void
  taRef: RefObject<HTMLTextAreaElement | null>
  reply: { name: string; body: string } | null
  onCancelReply: () => void
  locked: boolean
  onUnlock: () => void
  /** 없으면 '#'(카테고리 — AI 분류) 단추를 안 그린다: 가게 채팅(261118) — 보내기 단추만 글이 생길 때 스프링으로 나온다 */
  cat?: CatState
  /** 없으면 '+' 단추 없음 */
  onPlus?: () => void
  /** 없으면 ☺ 단추 없음 */
  onEmoji?: () => void
  onCat?: () => void
  onSend: () => void
  onFocus: () => void
  onBlur: () => void
  emojiOn?: boolean
  placeholder?: string
  maxLength?: number
  /** 보내기 단추 이름(수정 · 예약 등) */
  sendLabel?: string
  /** 답장 판 위칸 제목(기본 'X에게 답장') — 가게 채팅 '메시지 수정' 판 */
  replyLabel?: string
  /** 폰에서도 Enter = 보내기 + 키보드 'send' 단추(가게 채팅 옛 입력칸 그대로 — 261118). 기본 false = 사내 채팅: PC 만 Enter 보내기 */
  enterSends?: boolean
  /** Opt-in formatting after IME commits; other chat inputs remain unchanged. */
  inputFormatter?: ComposerInputFormatter
  /** 숫자·종목 칸 꾹 눌러 위아래(골든타워 자주 쓰는 말 — ./TokenSpin). setText = 돌린 글을 넣는 곳 */
  spin?: { setText: (v: string) => void }
  /** 투입 명령으로 읽히는 글 — 글자에 그라데이션이 흐른다(261128 사장 "명령어는 인풋에서 그라데이션이 글자에 움직이게") */
  glow?: boolean
  /** ☺ 자리 단추 = '자주 쓰는 말'(핀 아이콘 · 이모티콘 없음 — 261128 사장 골든타워) */
  phraseButton?: boolean
  /** 입력칸 오른쪽 '명령어 모드' 켜고 끄기(261129 사장 골든타워·일번지 — 켜면 대기·빵꾸 글이 초이스로 세진다) · 있으면 ☺/핀 단추는 안 그린다(261130) */
  modeToggle?: { on: boolean; onToggle: () => void; label?: string; count?: number }
  /** '#' 입력 모드 — 있으면 입력창이 위로 커져 chips(알약 판)를 품고 + 자리가 ✕(onClose). 위 HASH_CSS 설명 */
  hash?: ComposerHash | null
  /** 입력칸에서 파랗게 칠할 '@이름'(유앤미 톡 멘션 · 261204) — 글자는 뒤 판이 그리고 입력칸은 커서만(같은 글꼴·줄바꿈) */
  marks?: readonly string[]
}) {
  const hashOn = !!hash
  const lastHash = useRef<ComposerHash | null>(hash ?? null)
  if (hash) lastHash.current = hash
  const morph = useHashMorph(hashOn)
  const hashView = morph.mounted ? (hash ?? lastHash.current) : null
  const sendsOnEnter = enterSends || hashOn
  const composing = useRef(false)
  const compositionBefore = useRef('')
  const pendingSelection = useRef<ReturnType<ComposerInputFormatter> | null>(null)
  const updateText = (ta: HTMLTextAreaElement, inputType?: string, prev = text) => {
    if (!inputFormatter || composing.current) { setText(ta.value); return }
    const result = inputFormatter({ prev, next: ta.value, start: ta.selectionStart, end: ta.selectionEnd, inputType })
    if (result.value !== ta.value) pendingSelection.current = result
    setText(result.value)
  }
  useLayoutEffect(() => {
    const ta = taRef.current
    if (!ta) return
    ta.style.height = '0px'
    ta.style.height = `${Math.min(Math.max(ta.scrollHeight, 22), 120)}px`
    const pending = pendingSelection.current
    if (pending && ta.value === pending.value) ta.setSelectionRange(pending.start, pending.end)
    pendingSelection.current = null
  }, [text, taRef, reply])
  const sendable = text.trim() !== ''
  const tone = catTone(cat?.value ?? 'free')
  if (locked) {
    return (
      <button type="button" className="k-glass k-press" onClick={onUnlock}
        style={{ width: '100%', height: 48, borderRadius: 24, border: 0, display: 'flex', alignItems: 'center', gap: 10, padding: '0 18px', color: 'var(--k-t3)', fontSize: 15, background: 'var(--k-composer)' }}>
        <TossIcon name="lock" size={18} />
        <span style={{ flex: 1, textAlign: 'left' }}>입력창이 잠겨 있어요</span>
        <span style={{ fontSize: 13, fontWeight: 600, color: 'var(--k-t2)' }}>풀기</span>
      </button>
    )
  }
  // @이름 칠하기 — 글에 대화상대 이름이 실제로 있을 때만(아니면 종전 입력칸 그대로) · 명령 그라데이션·스피너와는 같이 안 쓴다
  const markSegs = marks && marks.length && !glow && !spin && text.includes('@') ? segments(text, { names: marks }) : null
  const marked = markSegs !== null && markSegs.some((x) => x.kind === 'mention')
  const textarea = (
    <textarea ref={taRef} value={text} rows={1} maxLength={maxLength} aria-label={hashOn ? '초이스 요청 입력' : '메시지 입력'}
      placeholder={placeholder ?? (reply ? '답장 메시지 입력' : '메시지 입력')}
      enterKeyHint={sendsOnEnter ? 'send' : undefined}
      onCompositionStart={() => { composing.current = true; compositionBefore.current = text }}
      onCompositionEnd={(e) => { composing.current = false; if (inputFormatter) updateText(e.currentTarget, 'insertFromComposition', compositionBefore.current) }}
      onChange={(e) => { const event = e.nativeEvent as InputEvent; if (event.isComposing) setText(e.target.value); else updateText(e.target, event.inputType) }} onFocus={onFocus} onBlur={onBlur}
      onKeyDown={(e) => { if (enterSendsNow(e, sendsOnEnter)) { e.preventDefault(); onSend() } }}
      className={glow ? 'k-cmd-glow' : undefined}
      onScroll={marked ? (e) => { const m = e.currentTarget.previousElementSibling; if (m instanceof HTMLElement && m.dataset.markMirror !== undefined) m.scrollTop = e.currentTarget.scrollTop } : undefined}
      style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', backgroundColor: 'transparent', color: 'var(--k-t1)', fontSize: 16, lineHeight: '22px', padding: '13px 0', resize: 'none', height: 22, maxHeight: 120, display: 'block', ...(glow ? CMD_GLOW : null),
        ...(marked ? MARK_TEXT : null) }} />
  )
  const field = (
    <>
      {glow && <style>{CMD_GLOW_CSS}</style>}
      {/* marks 가 있으면 늘 같은 겹(칠할 때만 뒤 판) — 칠하기가 켜지고 꺼질 때 입력칸이 새로 붙어 키보드가 내려가지 않게 */}
      {marks && !glow && !spin ? (
        <div style={{ position: 'relative', flex: 1, minWidth: 0, display: 'flex' }}>
          {marked && <MarkMirror taRef={taRef} segs={markSegs ?? []} />}
          {textarea}
        </div>
      ) : spin ? (
        <div style={{ position: 'relative', flex: 1, minWidth: 0, display: 'flex' }}>
          {textarea}
          <TokenSpin taRef={taRef} text={text} setText={spin.setText} />
        </div>
      ) : textarea}
    </>
  )
  // 명령어 모드가 있는 방은 ☺/핀(자주 쓰는 말) 자리를 명령어 단추가 차지한다(261130 사장 "자주쓰는말 빼고 인풋에")
  const emojiBtn = onEmoji && !modeToggle && (
    <button type="button" aria-label={phraseButton ? '자주 쓰는 말' : '이모티콘'} onMouseDown={(e) => e.preventDefault()} onClick={onEmoji}
      style={{ width: 34, height: 34, borderRadius: 17, border: 0, padding: 0, background: emojiOn ? 'var(--k-glass-press)' : 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }}>
      <span style={{ width: 26, height: 26, borderRadius: 13, background: 'var(--k-emoji-bg)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <TossIcon name={emojiOn ? 'text' : phraseButton ? 'pushPin' : 'emoji'} size={emojiOn ? 15 : phraseButton ? 16 : 17} />
      </span>
    </button>
  )
  // # = 카톡 입력창 그대로(261201 사장 "이모지 아이콘 빼고 완전 똑같이"): + 와 같은 옅은 32 동그라미 · 작은 # · 파란 불 없음
  const modeBtn = modeToggle && (
    <button type="button" aria-label={modeToggle.label ?? '명령어 모드'} aria-pressed={modeToggle.on} data-cmd-mode={modeToggle.on ? 'on' : 'off'}
      onMouseDown={(e) => e.preventDefault()} onClick={modeToggle.onToggle} className="k-press"
      style={{ width: 36, height: 36, borderRadius: 18, border: 0, padding: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }}>
      <span style={{ position: 'relative', width: 32, height: 32, borderRadius: 16, background: KAKAO_FAINT, display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
        <TossIcon name="hashtag" size={16} />
        {/* 떠 있는 요청 수 = 오른쪽 위 빨간 숫자(261201 사장) */}
        {!!modeToggle.count && modeToggle.count > 0 && (
          <span aria-hidden data-cmd-count="" style={{ position: 'absolute', top: -3, right: -4, minWidth: 16, height: 16, padding: '0 4px', boxSizing: 'border-box', borderRadius: 8,
            background: '#F04452', color: '#FFFFFF', fontSize: 11, fontWeight: 700, lineHeight: '16px', textAlign: 'center', fontVariantNumeric: 'tabular-nums', boxShadow: '0 0 0 1.5px var(--k-composer)' }}>
            {modeToggle.count > 99 ? '99+' : modeToggle.count}
          </span>
        )}
      </span>
    </button>
  )
  // # ↔ 보내기 — 같은 자리에서 바뀐다(스프링). '#' 이 없으면(가게 채팅) 칸 폭이 0 ↔ 40 으로 열리며 보내기만 튀어나온다
  const tail = (
    <span style={{ position: 'relative', width: cat || sendable ? 40 : 0, height: 40, flexShrink: 0, transition: cat ? undefined : 'width .22s cubic-bezier(.2,.9,.3,1)' }}>
      {cat && <button type="button" aria-label="카테고리" onMouseDown={(e) => e.preventDefault()} onClick={onCat} tabIndex={sendable ? -1 : 0}
        style={{ position: 'absolute', inset: 0, border: 0, padding: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer',
          transform: sendable ? 'scale(.4)' : 'scale(1)', opacity: sendable ? 0 : 1, pointerEvents: sendable ? 'none' : 'auto', transition: 'transform .26s cubic-bezier(.2,.9,.3,1.3), opacity .18s ease' }}>
        <TossIcon name="hashtag" size={20} />
        {cat.value !== 'free' && <span style={{ position: 'absolute', right: 7, top: 7, width: 8, height: 8, borderRadius: 4, background: tone.dot, boxShadow: '0 0 0 2px var(--k-composer)' }} />}
      </button>}
      <button type="button" aria-label={sendLabel} onMouseDown={(e) => e.preventDefault()} onClick={onSend} tabIndex={sendable ? 0 : -1}
        style={{ position: 'absolute', left: 2, top: 2, width: 36, height: 36, borderRadius: 18, border: 0, padding: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer',
          transform: sendable ? 'scale(1)' : 'scale(.3)', opacity: sendable ? 1 : 0, pointerEvents: sendable ? 'auto' : 'none', transition: 'transform .3s cubic-bezier(.2,.9,.3,1.45), opacity .16s ease' }}>
        <TossIcon name="arrowUp" size={19} />
      </button>
    </span>
  )
  if (reply && !hashView) {
    return (
      <div className="k-glass" style={{ borderRadius: 24, background: 'var(--k-composer)', animation: 'kReply .32s cubic-bezier(.2,.9,.3,1) both', overflow: 'hidden' }}>
        <div style={{ display: 'flex', alignItems: 'flex-start', gap: 8, padding: '12px 12px 4px 18px' }}>
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ fontSize: 12.5, fontWeight: 700, color: 'var(--k-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{replyLabel ?? `${reply.name}에게 답장`}</div>
            <div style={{ fontSize: 12, color: 'var(--k-t3)', marginTop: 3, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{reply.body}</div>
          </div>
          <button type="button" aria-label="답장 취소" onMouseDown={(e) => e.preventDefault()} onClick={onCancelReply}
            style={{ width: 22, height: 22, borderRadius: 11, border: 0, padding: 0, background: 'var(--k-emoji-bg)', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0, marginTop: 2 }}>
            <TossIcon name="close" size={12} />
          </button>
        </div>
        <div style={{ display: 'flex', alignItems: 'flex-end', gap: 4, padding: '0 6px 0 18px' }}>
          {field}
          {modeBtn && <span style={{ display: 'flex', alignItems: 'center', height: 48 }}>{modeBtn}</span>}
          {emojiBtn && <span style={{ display: 'flex', alignItems: 'center', height: 48 }}>{emojiBtn}</span>}
          {sendable && <span style={{ display: 'flex', alignItems: 'center', height: 48 }}>{tail}</span>}
        </div>
      </div>
    )
  }
  // + ↔ ✕(# 모드) — 같은 단추가 45° 돈다. 옅은 동그라미는 # 모드에서만 튀어나온다(카톡 ✕ 원)
  // # 단추가 있는 방(골타 — 카톡 입력창 그대로)은 + 도 늘 옅은 32 동그라미 안 작은 + · # 모드면 동그라미가 진해진다
  const kakao = !!modeToggle
  const lead = (onPlus || hashView) && (
    <button type="button" aria-label={hashOn ? '# 닫기' : '더하기'} data-guide={hashOn ? undefined : 'chat-plus'} data-hash-close={hashOn ? '' : undefined}
      onMouseDown={(e) => e.preventDefault()} onClick={hashOn ? hash?.onClose : onPlus}
      style={{ position: 'relative', width: 40, height: 48, border: 0, padding: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }}>
      <span aria-hidden style={kakao
        ? { position: 'absolute', left: 4, top: 8, width: 32, height: 32, borderRadius: 16, background: hashOn ? 'var(--k-emoji-bg)' : KAKAO_FAINT, transition: 'background-color .2s ease' }
        : { position: 'absolute', left: 3, top: 7, width: 34, height: 34, borderRadius: 17, background: 'var(--k-emoji-bg)',
          transform: hashOn ? 'scale(1)' : 'scale(.4)', opacity: hashOn ? 1 : 0, transition: 'transform .3s cubic-bezier(.2,.9,.3,1.3), opacity .18s ease' }} />
      <span style={{ position: 'relative', display: 'flex', transform: hashOn ? 'rotate(45deg) scale(.88)' : 'none', transition: 'transform .32s cubic-bezier(.2,.9,.3,1.25)' }}>
        <TossIcon name="plus" size={kakao ? 18 : 21} />
      </span>
    </button>
  )
  return (
    <div className="k-glass" data-guide="chat-input" data-hash={hashOn ? 'on' : undefined}
      style={{ minHeight: 48, borderRadius: 24, background: 'var(--k-composer)', display: 'flex', flexDirection: 'column' }}>
      {hashView?.chips && <style>{HASH_CSS}</style>}
      {hashView?.chips && (
        <div className="k-hash-grow" data-on={morph.grown ? '' : undefined} data-hash-board="">
          <div className="k-hash-in">{hashView.chips}</div>
        </div>
      )}
      <div style={{ display: 'flex', alignItems: 'flex-end', padding: lead ? '0 4px 0 6px' : '0 4px 0 18px' }}>
        {lead}
        {lead && <span style={{ width: 4, flexShrink: 0 }} />}
        {/* # 모드 = 글칸 앞 굵은 '#'(카톡 '# 검색어 입력') */}
        <span aria-hidden style={{ alignSelf: 'stretch', display: 'flex', alignItems: 'center', width: hashOn ? 21 : 0, opacity: hashOn ? 1 : 0, overflow: 'hidden', flexShrink: 0,
          fontSize: 18, fontWeight: 700, color: 'var(--k-t1)', transition: 'width .24s cubic-bezier(.2,.9,.3,1), opacity .18s ease' }}>#</span>
        {field}
        <span style={{ display: 'flex', alignItems: 'center', gap: 2, height: 48, flexShrink: 0 }}>
          {(modeBtn || emojiBtn) && (
            <span {...((hashOn ? { inert: '' } : {}) as object)} style={{ display: 'flex', alignItems: 'center', gap: 2, overflow: 'hidden', maxWidth: hashOn ? 0 : 80, opacity: hashOn ? 0 : 1,
              transform: hashOn ? 'scale(.6)' : 'none', transition: 'max-width .26s cubic-bezier(.2,.9,.3,1), opacity .16s ease, transform .22s ease' }}>
              {modeBtn}
              {emojiBtn}
            </span>
          )}
          {tail}
        </span>
      </div>
    </div>
  )
}

/** 키보드 위 도구줄(카톡 '✓맞춤법 ⇄번역 🤖챗봇 +ChatGPT …') */
export function KeyboardToolbar({ cat, onSpell, onTranslate, onSummary, onCat, onMore }: {
  cat: CatState; onSpell: () => void; onTranslate: () => void; onSummary: () => void; onCat: () => void; onMore: () => void
}) {
  const tone = catTone(cat.value)
  const item = (icon: 'spell' | 'translate' | 'robot', label: string, run: () => void) => (
    <button key={label} type="button" onMouseDown={(e) => e.preventDefault()} onClick={run} className="k-press"
      style={{ height: 32, border: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', gap: 4, fontSize: 13, fontWeight: 500, padding: '0 4px', flexShrink: 0 }}>
      <TossIcon name={icon} size={15} />{label}
    </button>
  )
  return (
    <div className="k-fade" style={{ height: 40, display: 'flex', alignItems: 'center', gap: 10, padding: '0 8px 0 12px', overflowX: 'auto' }}>
      {item('spell', '맞춤법', onSpell)}
      {item('translate', '번역', onTranslate)}
      {item('robot', 'AI 정리', onSummary)}
      <button type="button" onMouseDown={(e) => e.preventDefault()} onClick={onCat} className="k-press"
        style={{ height: 28, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: cat.value === 'free' ? 'var(--k-t1)' : tone.fg, display: 'flex', alignItems: 'center', gap: 4, fontSize: 12.5, fontWeight: 600, padding: '0 10px', flexShrink: 0 }}>
        {cat.ai && !cat.picked ? <TossIcon name="twinkle" size={11} /> : <TossIcon name="hashtag" size={12} />}AI 분류 · {OFFICE_CATEGORY_LABEL[cat.value]}
      </button>
      <span style={{ flex: 1 }} />
      <button type="button" aria-label="더 보기" onMouseDown={(e) => e.preventDefault()} onClick={onMore}
        style={{ width: 32, height: 32, border: 0, background: 'transparent', color: 'var(--k-t2)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }}>
        <TossIcon name="dots" size={18} />
      </button>
    </div>
  )
}

/** '#' → 카테고리 툴팁 메뉴(작게→정비율 · 항목 차례) */
export function CategoryMenu({ cat, onPick, onAuto, onClose, bottom, right = 16 }: {
  cat: CatState; onPick: (c: OfficeCategory) => void; onAuto: () => void; onClose: () => void; bottom: number | string; right?: number
}) {
  return (
    <>
      <div onClick={onClose} style={{ position: 'fixed', inset: 0, zIndex: 40 }} />
      <div role="menu" className="k-pop" style={{ position: 'absolute', right, bottom, zIndex: 41, width: 236, background: 'var(--k-menu)', borderRadius: 18, boxShadow: 'var(--k-shadow)', padding: '8px 6px', transformOrigin: 'calc(100% - 20px) calc(100% + 20px)' }}>
        <div style={{ fontSize: 12, fontWeight: 600, color: 'var(--k-t3)', padding: '4px 12px 6px' }}>카테고리 골라 보내기</div>
        {OFFICE_CATEGORIES.map((c, i) => {
          const t = catTone(c)
          const on = cat.value === c
          return (
            <button key={c} type="button" role="menuitem" className="k-item" onMouseDown={(e) => e.preventDefault()} onClick={() => onPick(c)}
              style={{ animationDelay: `${30 + i * 26}ms`, width: '100%', height: 44, display: 'flex', alignItems: 'center', gap: 12, padding: '0 12px', border: 0, borderRadius: 12, background: on ? 'var(--k-card2)' : 'transparent', cursor: 'pointer', textAlign: 'left', color: 'var(--k-t1)' }}>
              <span style={{ width: 9, height: 9, borderRadius: 5, background: t.dot, flexShrink: 0 }} />
              <span style={{ flex: 1, fontSize: 15, fontWeight: on ? 700 : 500 }}>{OFFICE_CATEGORY_LABEL[c]}</span>
              {on && <span style={{ display: 'flex', color: 'var(--k-yellow)' }}><TossIcon name="check" size={16} /></span>}
            </button>
          )
        })}
        {cat.picked && (
          <button type="button" className="k-item" onMouseDown={(e) => e.preventDefault()} onClick={onAuto}
            style={{ animationDelay: `${30 + OFFICE_CATEGORIES.length * 26}ms`, width: '100%', height: 42, marginTop: 4, border: 0, borderTop: '1px solid var(--k-menu-line)', background: 'transparent', color: 'var(--k-blue)', fontSize: 14, fontWeight: 600, cursor: 'pointer', display: 'flex', alignItems: 'center', gap: 6, padding: '0 12px' }}>
            <TossIcon name="twinkle" size={13} /> AI 에게 맡기기
          </button>
        )}
      </div>
    </>
  )
}

/**
 * '@' 입력 중 대화상대 고르기 — memberCount(나 포함 대화상대 수)가 3 이상이면 맨 위에 '전체'(@전체 = 서버가 그 방 대화상대 전원으로 펼친다).
 * 거르기 규칙 = lib/office-chat/mentions.mentionCandidates(웹 입력창·앱 유리 입력창 같은 목록).
 */
export function MentionList({ members, query, onPick, bottom, memberCount = 0 }: { members: OfficeMember[]; query: string; onPick: (m: OfficeMember) => void; bottom: number | string; memberCount?: number }) {
  const list = mentionCandidates(members, query, { memberCount })
  if (!list.length) return null
  return (
    <div className="k-pop" role="listbox" aria-label="멘션할 대화상대" style={{ position: 'absolute', left: 16, right: 16, bottom, zIndex: 41, background: 'var(--k-menu)', borderRadius: 16, boxShadow: 'var(--k-shadow)', padding: 6, transformOrigin: '30px 100%' }}>
      {list.map((c, i) => {
        const m: OfficeMember = c.kind === 'all' ? MENTION_ALL_PICK : c.m
        return (
          <button key={c.kind === 'all' ? '@all' : m.id} type="button" role="option" aria-selected={false} className="k-item" data-mention-option={c.kind} onMouseDown={(e) => e.preventDefault()} onClick={() => onPick(m)}
            style={{ animationDelay: `${i * 22}ms`, width: '100%', height: 46, display: 'flex', alignItems: 'center', gap: 10, padding: '0 10px', border: 0, borderRadius: 11, background: 'transparent', cursor: 'pointer', textAlign: 'left', color: 'var(--k-t1)' }}>
            {c.kind === 'all' ? (
              <span aria-hidden style={{ width: 30, height: 30, borderRadius: 11, background: 'var(--k-blue)', color: '#FFFFFF', fontSize: 15, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>@</span>
            ) : <KAvatar name={m.name} seed={m.login || m.id} size={30} />}
            <span style={{ fontSize: 15, fontWeight: 600 }}>{m.name}</span>
            <span style={{ fontSize: 12.5, color: 'var(--k-t4)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', minWidth: 0 }}>{c.kind === 'all' ? `대화상대 ${c.count}명 모두에게 알림` : m.login}</span>
          </button>
        )
      })}
    </div>
  )
}

/** '전체' 를 고르면 넘기는 자리표(이름만 쓴다 — 글에 '@전체 ' 를 넣는다) */
export const MENTION_ALL_PICK: OfficeMember = { id: 'mention-all', login: '', name: OFFICE_MENTION_ALL }
