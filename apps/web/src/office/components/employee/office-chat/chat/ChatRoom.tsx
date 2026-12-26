'use client'

/**
 * 채팅방(카톡 iOS 26 녹화 그대로, 2026-11-16 사장 지시) — 화면 전체를 덮는 판(body 포털 · 네이티브 탭바 숨김 data-native-nav-blocked).
 *
 * 머리(유리): [‹ N](다른 방 안 읽은 수 · 0 이면 동그라미) · 방 이름 17 굵게 + 인원 회색 · [검색 · 메뉴] 알약 · 아래로 그늘.
 * 입력창(유리 알약 48): [+] [메시지 입력] [☺] [#](글 생기면 노란 ↑) · 답장 중이면 둥근 판 · 키보드 위 도구줄(맞춤법 · 번역 · AI 정리 · AI 분류 · …).
 * 앱(iOS 원라인 26.11+)이면 머리·입력창은 **네이티브 Liquid Glass**(useNativeGlass)가 그리고 웹은 같은 자리를 비운다. 검색·이모지/맞춤법/번역 판·캡처
 * 고르기 동안은 네이티브를 숨기고(hidden) 웹이 그린다(키보드 자리 판은 웹 몫) — 돌아올 때 지금 글을 앱 입력창에 다시 넣는다(setText token).
 * 덮개(시트·메뉴·사진 보기·파일 미리보기·서랍·정리판 …)가 하나라도 떠 있으면 입력칸을 숨긴다 — 앱 = 평소 spec + hidden, 웹 = 입력 줄 투명·누름 없음 + 포커스 내림
 * (261116 · 규칙 = lib/native-glass/cover.ts · 예전 dim 은 앱 입력창이 시트 위에 어둡게 남았다). 서랍·설정·예약 판은 KPage 가 자기 유리 머리를 쌓는다(맨 위 것이 앱에 간다).
 *
 * 말풍선 = MessageRow(묶음 · 안 읽은 수 · 공감 · 답장 · 멘션 · 큰 이모지 · 이슈 카드). 길게 누르면 ContextMenu(공감 줄 + 메뉴 — 말풍선 위에 겹침, 뒤 어둡게 없음).
 * 갱신 = useRoomFeed 3초 폴. 방 정보(이름·공지·대화상대·읽음·내 설정) = 'room' (room_rev 가 바뀌면 다시).
 *
 * 1:1 대화(00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘") = isDm — 머리 이름 = 상대(대화상대에서 · 닉네임 바뀌면 바로) · 인원 숫자 없음 ·
 * @ 고르기·멘션·@전체 없음 · 치는 글 AI 분류 추천 안 함(나와의 채팅처럼 규칙만) · 'AI 다시 분석'·남의 글 삭제(사장)·계정정보/AI 이슈 칸 없음 · 빈 방 글 '두 사람만'.
 * 단체방(features.dm)이면 말풍선 아바타 → 프로필 → [1:1 채팅] · 서랍 '새 채팅' = 방 목록과 같은 NewChatSheet(1:1 포함).
 */
import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { useRouter } from 'next/navigation'
import { goOffice } from '@/lib/desk/env'
import { canHandOff } from '@/office/lib/office-chat/access'
import { newClientId, officeCall, rememberSentFile, uploadOfficeFile, copyToClipboard, kstTime } from '@/office/lib/office-chat/client'
import { attachmentLabel, OFFICE_AI_TEXT_MAX, OFFICE_CATEGORY_LABEL, OFFICE_DEFAULT_PREFS, OFFICE_ROOM_NAME_MAX, type OfficeAttachment, type OfficeCategory, type OfficeMember, type OfficeMessage, type OfficeRoomDetail, type OfficeRoomPrefs, type OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import { classifyCategory } from '@/office/lib/office-chat/rules'
import { dayLabel, effTime, groupRows, kstDay, mentionQuery, roomView, toggleReaction, unreadCount } from '@/office/lib/office-chat/room-logic'
import { insertMentionText, mentionsMe, OFFICE_MENTION_ALL, OFFICE_MENTION_ALL_MIN_MEMBERS } from '@/office/lib/office-chat/mentions'
import type { EmployeeSession } from '@/office/lib/employee/session'
import type { GlassEvent } from '@/office/lib/native-glass/contract'
import { useNativeGlass, type GlassButtonInput, type GlassSpecInput } from '@/office/lib/native-glass/useNativeGlass'
import { blurInside, chatComposerChrome, countChatCovers, coveredComposerStyle } from '@/office/lib/native-glass/cover'
import { useEmployeeUiStore } from '@/office/stores/employeeUiStore'
import { triggerHaptic } from '@/office/lib/utils/haptics'
import BoardPanel, { type BoardTab } from '../BoardPanel'
import { NotReady } from '../officeKit'
import { useChatViewport } from '../useChatViewport'
import { CategoryMenu, Composer, KeyboardToolbar, MentionList, type CatState } from './Composer'
import { ContextMenu, type MenuItem } from './ContextMenu'
import { FilePreview } from './filePreviewLazy'
import { GiphyPanel } from './GiphyPanel'
import { ChatSkeleton, DayPill, MessageRow, type RowHandlers } from './MessageRow'
import { FileSheet, PlusSheet, type PlusKey } from './PlusSheet'
import { RoomDrawer, wallpaperOf, type DrawerGo } from './RoomDrawer'
import { ScheduledList, SchedulePage } from './SchedulePage'
import { AiAnswerSheet, BookmarksSheet, CapturePreview, DayJumpSheet, ImageViewer, MoreReactionSheet, NoticeBanner, ReactorsSheet, SelectCopyPage, SummarySheet, UnlockSheet } from './Sheets'
import { SpellPanel, TranslatePanel } from './ToolPanels'
import { keyOf, useRoomFeed, type Msg } from './useRoomFeed'
import { isVideoAttachment } from '@/office/lib/office-chat/video'
import { dropVideos, VideoViewer } from './VideoBubble'
import { MENTION_CHIP_PAD, MENTION_ROW_CLASS, MentionChip, mentionSendExtras, useMentionHits } from './MentionChip'
import { ChatStyles, HeadFade, KAvatar, KSheet, Spinner, TossIcon, useBackHandler, useChatTheme, useKToast, useLeave } from './chatKit'
import { ChatSearchField, ChatSearchMotion, glassField, useChatSearch } from './ChatSearchField'
import { NewChatSheet } from './ChatList'
import { ProfileSheet } from './ProfileSheet'
import { BusyLabel } from '../../BusyLabel'

type Sheet =
  | { k: 'plus' } | { k: 'file' } | { k: 'ai'; m: Msg } | { k: 'summary' } | { k: 'days' } | { k: 'reactors'; m: Msg } | { k: 'moreReact'; m: Msg }
  | { k: 'selectCopy'; m: Msg } | { k: 'capture'; url: string } | { k: 'bookmarks' } | { k: 'unlock' } | { k: 'board'; tab: BoardTab }
  | { k: 'schedule'; edit?: Msg | null } | { k: 'scheduled' } | { k: 'drawer' } | { k: 'newRoom'; dm: boolean } | { k: 'delete'; m: Msg } | { k: 'profile'; m: OfficeMember }
type Panel = { k: 'emoji' } | { k: 'spell'; text: string } | { k: 'translate'; text: string }
type Search = { q: string; hits: Array<{ id: string; at: string }>; idx: number; busy: boolean }

const quoteOf = (m: Msg) => m.body || attachmentLabel(m.attachment)
/** 1:1 + 시트에서 빼는 칸 — AI 가 읽지 않아(00390) 늘 비는 계정정보·AI 이슈 */
const DM_PLUS_HIDE: readonly PlusKey[] = ['account', 'issues']
const isBubbleKind = (m: Msg): 'text' | 'image' | 'file' | 'gif' => m.attachment?.kind ?? 'text'
/** 크게 보기로 여는 첨부(사진·GIF·동영상 — 동영상은 VideoViewer) — 나머지 파일은 미리보기(FilePreview) */
const isViewable = (m: Msg) => (m.attachment?.kind === 'image' || m.attachment?.kind === 'gif' || isVideoAttachment(m.attachment)) && !!m.attachment_url

const DESK_VP = { kb: false, top: 0, height: 0 }
/** 오른쪽 클릭 메뉴 자리(PC) — 마우스 끝에서 열린다(메뉴가 말풍선 안쪽 11px 에서 여는 셈을 거꾸로) */
function deskMenuRect(at: { x: number; y: number } | null, el: HTMLElement): DOMRect {
  return at ? new DOMRect(at.x - 11, at.y, 22, 0) : el.getBoundingClientRect()
}

/** PC 프로그램·/desk 전용(app/desk) — 폰·앱·보통 웹은 이 값을 안 준다(그러면 전부 예전 그대로) */
export type ChatRoomDesk = {
  /** 머리를 프로그램 창 툴바가 그린다(Mac) — 웹 머리 자리는 검색·캡처 중에만 연다 */
  nativeHead: boolean
  /** 웹이 그리는 PC 머리(윈도·브라우저) — 뒤로 단추 없음 */
  head: (x: { title: string; count: number; onSearch: () => void; onDrawer: () => void }) => React.ReactNode
  /** 방 이름·인원(1:1·나와의 채팅은 0) — 창 제목 */
  onTitle: (title: string, count: number) => void
  /** 프로그램 메뉴·툴바·끌어 놓기가 부르는 손잡이 */
  api: React.MutableRefObject<ChatRoomDeskApi | null>
  /** 쓰다 만 글 — 방을 닫거나 옮겨도 남는다 */
  draft: string
  onDraft: (text: string) => void
  /** 오른쪽 클릭한 마우스 자리(메뉴를 그 자리에) — 없으면 말풍선 자리 */
  menuAt: () => { x: number; y: number } | null
}
export type ChatRoomDeskApi = { search: () => void; drawer: () => void; focus: () => void; sendFiles: (files: File[]) => void; canSend: () => 'ok' | 'locked' | 'busy' }

export default function ChatRoom({ session, roomId, initial, jump, otherUnread, canInvite, onClose, onOpenRoom, onRoomsChanged, onCreateRoom, dm = false, onOpenDm, directory, rooms, desk }: {
  session: EmployeeSession
  roomId: string
  initial: OfficeRoomSummary | null
  /** 캘린더 '채팅에서 보기'(?m=) — 방을 열고 첫 목록이 그려진 뒤 그 글로 한 번 간다 */
  jump?: { id: string; at: string | null } | null
  /** 다른 방 안 읽은 수 합(알림 끈 방 빼고) — 머리 ‹ 옆 숫자 */
  otherUnread: number
  canInvite: boolean
  onClose: () => void
  onOpenRoom: (id: string) => void
  onRoomsChanged: () => void
  onCreateRoom: (name: string) => Promise<string | null>
  /** 1:1 대화(00390) 적용(features.dm) — false 면 1:1 입구(프로필·새 채팅 1:1)를 다 숨긴다 */
  dm?: boolean
  /** 1:1 방 열기(없으면 만들기) → 방 id · 못 열면 null(알림은 부르는 쪽) */
  onOpenDm?: (memberId: string) => Promise<string | null>
  /** 사내 채팅 전체 명단(서랍 '새 채팅' 1:1 목록) */
  directory?: OfficeMember[]
  /** 내 방 목록('대화 중' 표지) */
  rooms?: OfficeRoomSummary[] | null
  /** PC 프로그램·/desk 화면(app/desk/_ui/DeskRoom)만 준다 */
  desk?: ChatRoomDesk
}) {
  const employeeId = session.employee_id
  const meName = session.nickname ?? ''
  const handoff = canHandOff(session.login_id)
  const router = useRouter()
  const { cls, dark } = useChatTheme()
  const [out, leave] = useLeave(onClose, 300)
  const [toastNode, toast] = useKToast()
  const listRef = useRef<HTMLDivElement | null>(null)
  const rootRef = useRef<HTMLDivElement | null>(null)
  const taRef = useRef<HTMLTextAreaElement | null>(null)
  const fileRef = useRef<HTMLInputElement | null>(null)
  const nearRef = useRef(true)
  const firstScroll = useRef(true)
  const [unseen, setUnseen] = useState<Msg[]>([])
  const [away, setAway] = useState(false)
  const feed = useRoomFeed(employeeId, roomId, { onFresh: (list) => { if (!nearRef.current) setUnseen((u) => [...u, ...list].slice(-30)) } })
  const v2 = feed.v2

  // ── 방 정보 ──
  const [detail, setDetail] = useState<OfficeRoomDetail | null>(null)
  const [detailTick, setDetailTick] = useState(0)
  useEffect(() => {
    let alive = true
    void officeCall<{ room: OfficeRoomDetail }>(employeeId, 'room', { room_id: roomId }).then((r) => {
      if (!alive) return
      if (r.data?.ok) setDetail(r.data.room)
      else if (r.status === 404) { toast('없어진 채팅방이에요'); window.setTimeout(leave, 600) }
    })
    return () => { alive = false }
  }, [employeeId, roomId, feed.rev, detailTick, toast, leave])
  const reloadDetail = () => setDetailTick((n) => n + 1)
  const members: OfficeMember[] = useMemo(() => detail?.members ?? [], [detail])
  const memberIds = useMemo(() => members.map((m) => m.id), [members])
  /** 나와의 채팅 — 방 정보가 오기 전·못 받았을 때도 목록 요약으로 안다(메뉴·AI 추천을 막는 자리, 2차 3·4) */
  const isMemo = detail?.is_memo ?? initial?.is_memo ?? false
  /** 1:1 대화(00390) — 방 정보 전엔 목록 요약(방금 연 1:1 이면 화면이 만든 임시 요약)으로 안다 */
  const isDm = (detail?.is_dm ?? initial?.is_dm ?? false) && !isMemo
  /** 1:1 이면 말풍선 멘션 파랑도 없다(멘션 자체가 없는 방) */
  const names = useMemo(() => (isDm ? [] : [...members.map((m) => m.name).filter(Boolean), ...(members.length >= OFFICE_MENTION_ALL_MIN_MEMBERS ? [OFFICE_MENTION_ALL] : [])]), [members, isDm])
  // 말풍선 칠하기 이름 = 위 + 나(남의 글 속 '@내 이름' = 카톡처럼 진한 파랑 칸, 261205)
  const rowNames = useMemo(() => (names.length && meName && !names.includes(meName) ? [...names, meName] : names), [names, meName])
  const prefs: OfficeRoomPrefs = detail?.prefs ?? OFFICE_DEFAULT_PREFS
  const reads = useMemo(() => ({ ...(detail?.reads ?? {}), ...feed.reads }), [detail, feed.reads])
  const bookmarks = useMemo(() => new Set(prefs.bookmarks), [prefs.bookmarks])
  const roomSrc = detail ?? initial
  /** 1:1 이름 = 상대(대화상대 → dm_peer → 서버 이름 — room-logic.roomView) */
  const dmView = isDm && roomSrc ? roomView({ ...roomSrc, is_dm: true, dm_peer: detail?.dm_peer ?? initial?.dm_peer ?? null }, { meId: employeeId, members: detail?.members }) : null
  const title = dmView?.title ?? detail?.name ?? initial?.name ?? '채팅'
  const count = detail ? members.length : initial?.member_count ?? 0
  /** 1:1 입구(말풍선 아바타 프로필 · 서랍 대화상대 · 새 채팅) — features.dm · 연결된 화면 · 2단계 서버만 */
  const dmOn = dm && !!onOpenDm && v2
  /** 받은 1:1 방으로(시트가 닫히는 움직임 뒤 시트가 부름 · 그새 닫았으면 안 부름). 지금 방이면 그대로 */
  const goDmRoom = (id: string) => { if (id !== roomId) onOpenRoom(id) }
  const bg = wallpaperOf(prefs.wallpaper, dark)
  const locked = prefs.input_locked
  /** 잠금 최신값 — 앱 이벤트·GIF 고르기 콜백이 지난 그림의 값을 붙잡지 않게 */
  const lockedRef = useRef(locked)
  useLayoutEffect(() => { lockedRef.current = locked })
  useEffect(() => { if (feed.gone) { toast('없어졌거나 나간 채팅방이에요'); const t = window.setTimeout(leave, 700); return () => window.clearTimeout(t) } }, [feed.gone, toast, leave])

  // ── 네비 숨김(직원앱 하단 탭·네이티브 탭바) ──
  useEffect(() => {
    const ui = useEmployeeUiStore.getState()
    ui.pushModal()
    return () => useEmployeeUiStore.getState().popModal()
  }, [])

  // ── 입력 · 카테고리(치는 동안 규칙 → 멈추면 AI) ──
  const [text, setText] = useState(desk?.draft ?? '')
  const [picked, setPicked] = useState<OfficeCategory | null>(null)
  const [aiCat, setAiCat] = useState<{ text: string; value: OfficeCategory; ai: boolean } | null>(null)
  const trimmed = text.trim()
  const cat: CatState = picked ? { value: picked, picked: true, ai: false }
    : aiCat && aiCat.text === trimmed ? { value: aiCat.value, picked: false, ai: aiCat.ai }
      : { value: classifyCategory(trimmed), picked: false, ai: false }
  useEffect(() => {
    // 나와의 채팅·1:1 은 치는 글도 AI(Gemini)로 보내지 않는다 — 규칙 분류만(2차 3, 서버도 room_id 로 한 번 더 막는다 · 1:1 = 00390)
    if (picked || isMemo || isDm || trimmed.length < 6) return
    let alive = true
    const timer = window.setTimeout(async () => {
      const r = await officeCall<{ category: OfficeCategory; source: string }>(employeeId, 'suggest', { text: trimmed, room_id: roomId }, 6000)
      if (alive && r.data?.ok) setAiCat({ text: trimmed, value: r.data.category, ai: r.data.source === 'ai' })
    }, 900)
    return () => { alive = false; window.clearTimeout(timer) }
  }, [trimmed, picked, isMemo, isDm, employeeId, roomId])
  const [catMenu, setCatMenu] = useState(false)
  const [reply, setReply] = useState<Msg | null>(null)
  const [panel, setPanel] = useState<Panel | null>(null)
  const [focused, setFocused] = useState(false)
  const [sheet, setSheet] = useState<Sheet | null>(null)
  const closeSheet = (k: Sheet['k']) => setSheet((s) => (s?.k === k ? null : s))
  const [menu, setMenu] = useState<{ m: Msg; rect: DOMRect } | null>(null)
  /** 길게 누르기 메뉴가 떠 있는 동안은 새 글이 와도 목록을 내리지 않는다(메뉴가 그 말풍선 위에 붙어 있게) */
  const menuOpen = useRef(false)
  useEffect(() => { menuOpen.current = !!menu }, [menu])
  const [viewer, setViewer] = useState<Msg | null>(null)
  /** 파일 미리보기(261116 사장: 엑셀·PPT·PDF 미리보기) — 받기·사파리 열기도 그 판 아래 단추로(앱에서 location.href 받기가 조용히 씹히던 것) */
  const [preview, setPreview] = useState<OfficeMessage | null>(null)
  const searchMotion = useChatSearch<Search>()
  const { search, setSearch } = searchMotion
  const [capture, setCapture] = useState<string[] | null>(null)
  const [flash, setFlash] = useState<string | null>(null)
  const [uploading, setUploading] = useState<string | null>(null)
  const [accept, setAccept] = useState<{ a: string; cap?: boolean }>({ a: '*/*' })
  const [scheduleReload, setScheduleReload] = useState(0)

  // ── 네이티브 유리 ──
  const [nativeSet, setNativeSet] = useState<{ text: string; token: number } | undefined>(undefined)
  const [nativeFocus, setNativeFocus] = useState<{ on: boolean; token: number } | undefined>(undefined)
  const webOverride = !!search || !!panel || !!capture
  /**
   * 덮개(시트·판·길게 누르기 메뉴·사진/동영상 보기·파일 미리보기) — 하나라도 떠 있으면 입력칸을 숨긴다(261116 사장 "모달이 나올 때 채팅인풋이 사라져야").
   * 규칙 한 곳 = lib/native-glass/cover.ts. 카테고리 메뉴·멘션 목록·키보드 자리 판은 입력칸과 한 몸이라 덮개가 아니다
   * (카테고리 메뉴는 키보드가 그대로 있어야 한다 — 앱이 키보드를 내리면 data-glass-keep-focus 가 죽은 값이 됐다, 2차 15·X5).
   * 새 덮개 상태를 만들면 **이 배열에 넣을 것**(시험 cover.test.ts 가 덮개 상태 목록을 소스로 본다).
   */
  const coverCount = countChatCovers([sheet, menu, viewer, preview])
  const chrome = chatComposerChrome(coverCount, webOverride)
  /**
   * 방의 판(검색·이모지·맞춤법·번역·캡처)·덮개가 화면을 덮는 동안 — 앱 크롬은 숨기되 spec 은 평소 것(머리·입력창)에 hidden 만 얹어 보낸다.
   * 앱이 hidden 판에서도 '보였다면 이랬을' layout 을 알려 줘(맨몸 {hidden} 은 문서별 기억값이라 사이에 서랍 KPage 가 떴다 가면 틀렸다), 밑 목록 여백이 들썩이지 않는다(W1).
   * hidden 동안엔 setText·focus 토큰을 싣지 않는다 — 앱이 숨긴 채 토큰을 써 버리면 닫힌 뒤 글 되돌림·키보드 올림이 먹지 않는다(리뷰 O).
   * 예전엔 시트·메뉴 동안 dim 만 보내 앱 입력창(웹뷰 위 층)이 시트 아래쪽 위에 어둡게 그대로 그려졌다 — 이제 hidden.
   */
  // 사진 보기 — 시트(채팅 정리 KPage 등)가 떠 있으면 방 판은 그 밑이라 앱에 안 가므로 사진 보기가 자기 맨몸 hidden 을 맨 위에 쌓는다
  // (ownGlass, 4차: 채팅 정리에서 연 사진 위에 앱 머리가 남아 X 가 게시판을 닫던 것). 방 판의 hidden 은 그와 상관없이 같이 건다(해롭지 않음).
  const glassHidden = chrome.glassHidden
  // 덮개가 열리는 순간 방 안 포커스(웹 입력칸·검색칸)를 내린다 — 안드 WebView 는 키보드가 떠도 뷰포트가 안 줄어 fixed 시트 아래가 키보드 뒤로 숨었다
  // (도구줄 'AI 정리'·검색 '날짜로 이동'·말풍선 공감 칩처럼 먼저 blur 하지 않고 시트를 여는 길). 앱 유리 입력창은 hidden 판을 받으면 앱이 키보드를 내린다.
  useLayoutEffect(() => {
    if (chrome.covered) blurInside(rootRef.current, document.activeElement)
  }, [chrome.covered])
  const plusBtn: GlassButtonInput = { id: 'composer.plus', label: '더하기', icon: 'plus' }
  const emojiBtn: GlassButtonInput = { id: 'composer.emoji', label: '이모티콘', icon: 'emoji' }
  const hashBtn: GlassButtonInput = { id: 'composer.category', label: `카테고리 ${OFFICE_CATEGORY_LABEL[cat.value]}`, icon: 'hashtag', selected: cat.value !== 'free' }
  const roomSpec: GlassSpecInput = {
    dark,
    top: {
      leading: [{ id: 'room.back', label: '뒤로', icon: 'back', ...(otherUnread > 0 ? { text: otherUnread > 999 ? '999+' : String(otherUnread) } : {}) }],
      title,
      // 머리엔 '자동응답'을 안 적는다(261116 사장 "자동응답 이렇게 되어있는게 없애줘" — 켜짐은 방 서랍 스위치에서만)
      // 1:1 은 인원 숫자 없음(카톡)
      subtitle: count > 1 && !isDm ? String(count) : undefined,
      align: 'leading',
      trailing: [{ id: 'room.search', label: '대화 검색', icon: 'search' }, { id: 'room.menu', label: '채팅방 서랍', icon: 'menu' }],
      // 머리 아래 그늘은 웹이 그린다(HeadFade) — 앱 그늘은 웹뷰 위층이라 공지 띠가 그 밑에 깔렸다(261116 사장: 공지는 그늘 위에)
      fade: false,
    },
    composer: {
      placeholder: locked ? '입력창이 잠겨 있어요' : reply ? '답장 메시지 입력' : '메시지 입력',
      reply: reply ? { title: `${reply.sender_name || '알 수 없음'}에게 답장`, body: quoteOf(reply).slice(0, 120) } : null,
      locked,
      // 녹화: 답장 중엔 + 와 # 가 빠지고 ☺ 만 남는다(앱은 보낸 단추만 그린다 — 계약상 leading 은 필수라 빈 값으로 보낸다)
      leading: reply ? undefined : plusBtn,
      trailing: reply ? [emojiBtn] : [emojiBtn, hashBtn],
      sendTint: '#3182F6',
      sendForeground: '#FFFFFF',
      accessory: [
        { id: 'acc.spell', label: '맞춤법', text: '맞춤법', icon: 'spell' },
        { id: 'acc.translate', label: '번역', text: '번역', icon: 'translate' },
        { id: 'acc.summary', label: '푸리링 정리', text: '푸리링 정리', icon: 'robot' },
        { id: 'acc.category', label: '푸리링 분류', text: `분류 · ${OFFICE_CATEGORY_LABEL[cat.value]}`, icon: cat.ai && !cat.picked ? 'twinkle' : 'hashtag' },
      ],
      // 덮개·웹 판 동안엔 setText·focus 토큰을 보내지 않는다 — 앱이 hidden 중에 받은 focus 토큰은 쓰지도 않고 '본 것'으로 삼아, 시트·서랍이 닫히는 중에 부른
      // 도구줄 단축·서랍 @멘션이 키보드를 못 올렸다(리뷰 O). 닫힌 뒤 첫 spec 에 실려 가면 새 토큰이라 바로 적용된다(이미 나간 앱 그대로 동작).
      ...(nativeSet && chrome.tokens ? { setText: nativeSet } : {}),
      ...(nativeFocus && chrome.tokens ? { focus: nativeFocus } : {}),
    },
  }
  const spec: GlassSpecInput = glassHidden ? { ...roomSpec, hidden: true } : roomSpec
  const textRef = useRef(text)
  useLayoutEffect(() => { textRef.current = text })
  const glass = useNativeGlass(spec, (e: GlassEvent) => {
    if (e.type === 'text') { setText(e.text); return }
    // 카테고리 메뉴는 dim 이 아니라 앱 크롬이 눌린다 — 글칸 누름·보내기·다른 단추면 닫는다(웹 막에 닿지 않아 열린 채 남던 것, 3차 10)
    if (e.type === 'focus') { setFocused(e.focused); setCatMenu(false); return }
    if (e.type === 'send') { setCatMenu(false); void sendNow(e.text); return }
    if (e.type !== 'tap') return
    const cur = e.text ?? textRef.current
    if (e.id !== 'composer.category' && e.id !== 'acc.category') setCatMenu(false)
    switch (e.id) {
      case 'room.back': leave(); break
      case 'room.search': openSearch(); break
      case 'room.menu': openDrawer(); break
      case 'composer.plus': setSheet({ k: 'plus' }); break
      case 'composer.emoji': setText(cur); if (!lockedRef.current) setPanel({ k: 'emoji' }); break
      case 'composer.category': case 'acc.category': setCatMenu((v) => !v); break
      case 'composer.reply.cancel': setReply(null); break
      case 'acc.spell': setText(cur); openPanel('spell', cur); break
      case 'acc.translate': setText(cur); openPanel('translate', cur); break
      case 'acc.summary': setSheet({ k: 'summary' }); break
    }
  })
  const native = glass.active && !webOverride
  /** 웹 판이 닫혀 네이티브로 돌아갈 때 — 지금 글을 앱 입력창에 */
  const pushNativeText = (t: string, focus = false) => {
    if (!glass.active) return
    setNativeSet({ text: t, token: Date.now() })
    if (focus) setNativeFocus({ on: true, token: Date.now() + 1 })
  }
  const focusComposer = () => {
    if (glass.active && !webOverride) setNativeFocus({ on: true, token: Date.now() })
    else window.setTimeout(() => taRef.current?.focus(), 30)
  }

  // ── 키보드 · 크기 ──
  const kbVp = useChatViewport()
  // PC 창은 위아래로 줄여도 키보드가 뜬 게 아니다(프로그램·/desk 만)
  const vp = desk ? DESK_VP : kbVp
  const kbSeen = useRef(0)
  useEffect(() => { if (vp.kb) kbSeen.current = Math.max(kbSeen.current, window.innerHeight - vp.height) }, [vp])
  // 앱 키보드 높이도 기억 — 판을 열면 hidden spec 이라 앱이 키보드를 내리고 keyboard 0 을 보내도 판 높이는 진짜 키보드 높이로(W2)
  useEffect(() => { if (glass.keyboard > 0) kbSeen.current = Math.max(kbSeen.current, glass.keyboard) }, [glass.keyboard])
  const panelH = Math.max(280, Math.min(380, kbSeen.current || (glass.keyboard || 300)))
  // GIPHY 판은 키보드 자리보다 크게(261116 사장 "창이 높이가 낮게 열려서 불편") — 화면 높이의 58%(키보드 자리보다 작아지진 않음 · 620 넘지 않음).
  // 화면 높이 = 같은 폭에서 본 가장 큰 innerHeight(안드 웹뷰가 키보드로 줄어든 값을 안 쓰게 · 회전하면 다시 잰다)
  // 지금 창 높이(curH)로도 상한 — 폭은 그대로 창만 줄이거나(PC 창 끌기·DevTools·안드 화면 분할) 하면 판이 머리·입력창을 덮던 것(검토).
  // 판이 열려 있을 땐 키보드가 내려가 있어(글칸을 누르면 판이 닫힘) curH = 실제 창 높이.
  const [screenH, setScreenH] = useState(0)
  const [curH, setCurH] = useState(0)
  useEffect(() => {
    let w = 0
    let h = 0
    const read = () => {
      if (window.innerWidth !== w) { w = window.innerWidth; h = 0 }
      h = Math.max(h, window.innerHeight)
      setScreenH(h)
      setCurH(window.innerHeight)
    }
    read()
    window.addEventListener('resize', read)
    return () => window.removeEventListener('resize', read)
  }, [])
  const headRef = useRef<HTMLDivElement | null>(null)
  const bottomRef = useRef<HTMLDivElement | null>(null)
  const [headH, setHeadH] = useState(100)
  const [bottomH, setBottomH] = useState(80)
  useEffect(() => {
    const ro = new ResizeObserver(() => {
      if (headRef.current) setHeadH(headRef.current.getBoundingClientRect().height)
      if (bottomRef.current) setBottomH(bottomRef.current.getBoundingClientRect().height)
    })
    if (headRef.current) ro.observe(headRef.current)
    if (bottomRef.current) ro.observe(bottomRef.current)
    return () => ro.disconnect()
  }, [native, search, capture, locked])
  const padTop = native ? glass.top : headH
  /** GIPHY 판 높이 = 화면의 58%(≤620) · 지금 창에서 머리 + 입력창(≈64) + 대화 최소(≈170)를 남김 · 키보드 자리보다 작아지진 않음 */
  const gifH = Math.max(panelH, Math.min(620, Math.round(screenH * 0.58), curH > 0 ? Math.round(curH - headH - 234) : 620))
  const padBottom = native ? glass.bottom : bottomH
  const headerBottom = native ? glass.top : headH
  // 태그(언급) — 안 읽은 멘션 알약(MentionChip)
  const mention = useMentionHits({ serverHits: feed.mentionHits, unseen, me: employeeId, listRef, loaded: feed.loaded, messages: feed.messages, insetTop: padTop, insetBottom: padBottom })
  // 알약이 떠 있는 동안 목록 아래 여백을 늘린다 — 맨 아래에서도 마지막 말풍선·시각을 덮지 않게(아래 '계속 아래' 효과가 따라 내린다)
  const mentionPad = !search && !capture && mention.hits.length > 0 ? MENTION_CHIP_PAD : 0

  // ── 스크롤 ──
  /**
   * 이전 글을 받는 동안 기준 말풍선과 그 위치 — 받은 뒤 그 말풍선을 같은 자리에 되돌린다(앞에 붙은 높이만 보정).
   * scrollHeight 차이로 맞추면 그사이 아래에 붙은 새 글·사진 높이까지 '위에 붙은 것'으로 쳐서 화면이 튀었다(리뷰 Q).
   * 위치는 받는 동안 스크롤마다 다시 잰다 — 시작 때 한 번만 재면 그사이 사용자가 민 만큼·점프가 되돌려졌다(2차 8·18).
   */
  const olderAnchor = useRef<{ id: string; off: number; done: boolean } | null>(null)
  const [olderTick, setOlderTick] = useState(0)
  /** 받는 중인 기준 말풍선의 지금 위치를 다시 잰다 — 스크롤·바로가기 직후 */
  const remeasureAnchor = useCallback(() => {
    const a = olderAnchor.current
    const el = listRef.current
    if (!a || !el) return
    const ae = el.querySelector<HTMLElement>(`[data-mid="${a.id}"]`)
    if (ae) a.off = ae.getBoundingClientRect().top - el.getBoundingClientRect().top
  }, [])
  const olderBusy = useRef(false)
  // ── 그 글로 가기 상태(아래 '그 글로 가기'가 쓴다 — 맨 아래로·보내기가 취소해야 해서 여기 둔다) ──
  const pendingJump = useRef<string | null>(null)
  /** 이어 받기가 끝났다 — 다음 커밋에서도 그 글이 없으면 '못 찾음'(멀리 있는 글로 가기가 조용히 실패하던 것, 리뷰 E) */
  const jumpCheck = useRef<string | null>(null)
  /** 바로가기 차례 — 새 바로가기가 앞 것을 늘 대신한다(앞 것이 늦게 받아져 화면을 끌어가던 것, 2차 10) */
  const jumpSeq = useRef(0)
  /** 받는 중인 바로가기를 거둔다 — 맨 아래로·보내기 뒤 늦게 온 이어 받기가 화면을 옛 글로 끌어가지 않게(3차 13). 이어 받기는 stale 로 끝나 합치지 않는다 */
  const cancelJump = useCallback(() => { jumpSeq.current++; pendingJump.current = null; jumpCheck.current = null }, [])
  /** 맨 아래로(부드럽게) 도는 중(끝 시각) — 그동안은 '아래에 있음'으로 치고 이전 글을 받지 않는다. 손가락·휠이 닿으면 끝(4차) */
  const bottomRun = useRef(0)
  const toBottom = useCallback((smooth = false) => {
    const el = listRef.current
    if (!el) return
    olderAnchor.current = null
    cancelJump()
    nearRef.current = true
    // 이전 글을 받는 중이면 바로 — 부드럽게 가는 도중 60개가 위에 붙으면 옛 맨 아래(지금 기준 60개 위)에서 멈췄다(3차 14)
    if (smooth && !olderBusy.current) { bottomRun.current = performance.now() + 1500; el.scrollTo({ top: el.scrollHeight, behavior: 'smooth' }) }
    else { bottomRun.current = 0; el.scrollTop = el.scrollHeight }
    setUnseen([])
  }, [cancelJump])
  useLayoutEffect(() => {
    const el = listRef.current
    if (!el || !feed.loaded) return
    if (firstScroll.current) { el.scrollTop = el.scrollHeight; firstScroll.current = false; return }
    if (nearRef.current && !menuOpen.current) el.scrollTop = el.scrollHeight
  }, [feed.messages, feed.issues, feed.loaded])
  // 메뉴가 닫히면 — 아래에 있었으면 그동안 온 글까지 내린다
  useLayoutEffect(() => {
    const el = listRef.current
    if (!menu && el && nearRef.current) el.scrollTop = el.scrollHeight
  }, [menu])
  // 키보드·입력창·네이티브 아래 칸이 바뀌면 — 아래에 있었으면 계속 아래
  useLayoutEffect(() => {
    const el = listRef.current
    if (el && nearRef.current) el.scrollTop = el.scrollHeight
  }, [vp.kb, vp.height, padBottom, panel, mentionPad])
  const onScroll = () => {
    const el = listRef.current
    if (!el) return
    remeasureAnchor()
    const gap = el.scrollHeight - el.scrollTop - el.clientHeight
    // 맨 아래로 가는 도중엔 첫 프레임부터 '아래에 있음' — 도중에 이전 글 받기가 시작되거나 사진이 커져 중간에 멈추던 것(4차)
    const pinned = performance.now() < bottomRun.current
    nearRef.current = gap < 120 || pinned
    setAway(gap > 420)
    if (gap < 120 && unseen.length) setUnseen([])
    if (el.scrollTop < 240 && feed.hasMore && !olderBusy.current && !pinned) {
      olderBusy.current = true
      const box = el.getBoundingClientRect().top
      const firstSeen = [...el.querySelectorAll<HTMLElement>('[data-mid]')].find((x) => x.getBoundingClientRect().bottom > box)
      olderAnchor.current = firstSeen?.dataset.mid ? { id: firstSeen.dataset.mid, off: firstSeen.getBoundingClientRect().top - box, done: false } : null
      void feed.loadOlder().then((ok) => {
        if (!ok || !olderAnchor.current) { olderAnchor.current = null; olderBusy.current = false; return }
        olderAnchor.current.done = true
        setOlderTick((n) => n + 1)
      })
    }
  }
  // 이전 글이 붙은 커밋마다 기준 말풍선을 제자리로(같은 커밋에 두 번 돌아도 차이 0) — 받기가 끝난 뒤 첫 커밋에서 놓는다
  useLayoutEffect(() => {
    const a = olderAnchor.current
    const list = listRef.current
    if (!a || !list) return
    const el = list.querySelector<HTMLElement>(`[data-mid="${a.id}"]`)
    // 아래를 따라가는 중이면(보냄·맨 아래로 — 위 효과가 이미 맨 아래로 내렸다) 되돌리지 않는다
    if (el && !nearRef.current) list.scrollTop += el.getBoundingClientRect().top - list.getBoundingClientRect().top - a.off
    if (a.done) { olderAnchor.current = null; olderBusy.current = false }
  }, [feed.messages, olderTick])

  // ── 그 글로 가기(답장 원문 · 검색 · 공지 · 책갈피 · 날짜) ──
  const [jumpTick, setJumpTick] = useState(0)
  /** 첫 목록 전에 누른 바로가기 — 그려진 뒤 한 번 다시(뼈대만 있을 때 '못 찾음'이 뜨고 받은 글이 첫 목록에 버려지던 것, 2차 11) */
  const deferredJump = useRef<(() => void) | null>(null)
  const loadFailToast = (res: 'far' | 'error', what: '글이라' | '날짜라') => toast(res === 'far' ? `너무 오래전 ${what} 불러오지 못했어요` : '불러오지 못했어요 — 잠시 뒤 다시 해 주세요')
  const jumpTo = useCallback(async (id: string, at?: string | null) => {
    const seq = ++jumpSeq.current
    pendingJump.current = null
    jumpCheck.current = null
    if (!feed.loaded) { deferredJump.current = () => void jumpRef.current(id, at); return }
    const find = () => listRef.current?.querySelector<HTMLElement>(`[data-mid="${id}"]`)
    const go = (el: HTMLElement) => {
      nearRef.current = false
      bottomRun.current = 0
      // 이전 글을 받는 중이거나 아직 덜 받은 사진(자리)이 있으면 바로 옮긴다 — 부드럽게 가는 도중 붙은 글·커진 사진 보정이
      // 이동을 끊어 그 글에 못 미치던 것(2차 18 · 4차). 깜빡 강조가 그 글을 알려 준다
      el.scrollIntoView({ block: 'center', behavior: olderAnchor.current || listRef.current?.querySelector('img.k-skel') ? 'auto' : 'smooth' })
      remeasureAnchor()
      setFlash(id)
      window.setTimeout(() => setFlash((f) => (f === id ? null : f)), 1800)
    }
    const el = find()
    if (el) { go(el); return }
    const iso = at ?? feed.messages.find((m) => m.id === id)?.created_at
    if (!iso) { toast('원문을 찾지 못했어요'); return }
    pendingJump.current = id
    const res = await feed.loadFrom(iso, () => seq === jumpSeq.current)
    if (seq !== jumpSeq.current || res === 'stale' || pendingJump.current !== id) return
    if (res !== 'ok') { pendingJump.current = null; loadFailToast(res, '글이라'); return }
    jumpCheck.current = id
    setJumpTick((n) => n + 1)
  // eslint-disable-next-line react-hooks/exhaustive-deps -- loadFailToast 는 toast 만 쓰는 그릴 때마다 새 도우미
  }, [feed, toast])
  useLayoutEffect(() => {
    const id = pendingJump.current
    if (!id) return
    const el = listRef.current?.querySelector<HTMLElement>(`[data-mid="${id}"]`)
    if (!el) {
      // 다 받았는데도 없다(지워졌거나 범위 밖) — 예약을 거두고 알린다(나중 이전 글 받기에 뜬금없이 튀지 않게)
      if (jumpCheck.current === id) { pendingJump.current = null; jumpCheck.current = null; toast('원문을 찾지 못했어요') }
      return
    }
    pendingJump.current = null
    jumpCheck.current = null
    nearRef.current = false
    requestAnimationFrame(() => { el.scrollIntoView({ block: 'center' }); remeasureAnchor(); setFlash(id); window.setTimeout(() => setFlash((f) => (f === id ? null : f)), 1800) })
  }, [feed.messages, jumpTick, toast, remeasureAnchor])
  // jumpTo 는 그릴 때마다 새 함수 — 예약한 한 번이 다시 그리기에 지워지지 않게 최신 것을 ref 로 부른다
  const jumpDone = useRef(false)
  const jumpRef = useRef(jumpTo)
  useEffect(() => { jumpRef.current = jumpTo })
  useEffect(() => {
    if (!jump || jumpDone.current || !feed.loaded || firstScroll.current) return
    jumpDone.current = true
    window.setTimeout(() => void jumpRef.current(jump.id, jump.at), 120)
  }, [jump, feed.loaded, feed.messages])
  useEffect(() => {
    if (!feed.loaded || firstScroll.current || !deferredJump.current) return
    const run = deferredJump.current
    deferredJump.current = null
    window.setTimeout(run, 120)
  }, [feed.loaded, feed.messages])
  const jumpToDay = async (iso: string, day: string) => {
    const seq = ++jumpSeq.current
    pendingJump.current = null
    jumpCheck.current = null
    if (!feed.loaded) { deferredJump.current = () => void dayRef.current(iso, day); return }
    const hit = feed.messages.find((m) => !m.pending && kstDay(effTime(m)) === day)
    if (hit) { void jumpTo(hit.id); return }
    const res = await feed.loadFrom(iso, () => seq === jumpSeq.current)
    if (seq !== jumpSeq.current || res === 'stale') return
    if (res !== 'ok') { loadFailToast(res, '날짜라'); return }
    // 받은 글이 그려질 때까지 몇 프레임 기다린다 — 끝내 그날이 없으면 알린다(리뷰 E). 그사이 다른 바로가기를 누르면 그만
    let tries = 0
    const look = () => {
      if (seq !== jumpSeq.current) return
      const el = listRef.current?.querySelector<HTMLElement>(`[data-day="${day}"]`)
      if (el) { nearRef.current = false; el.scrollIntoView({ block: 'start' }); remeasureAnchor(); return }
      if (++tries < 20) requestAnimationFrame(look)
      else toast('그날 대화를 찾지 못했어요')
    }
    requestAnimationFrame(look)
  }
  const dayRef = useRef(jumpToDay)
  useEffect(() => { dayRef.current = jumpToDay })

  // ── 보내기 ──
  const failed = useRef<Map<string, { text: string; att?: OfficeAttachment; reply: Msg | null; cat: CatState; clientId: string }>>(new Map())
  /**
   * 보내기. opts 없이 부르면 입력창 보내기(웹 ↑ · 앱 send) — 그때만 입력 글·답장·카테고리를 비운다.
   * AI 정리 보내기·다시 보내기·파일은 opts 를 주므로 쓰던 글과 답장 대상이 남는다(리뷰 N).
   * 다시 보내기는 처음 client_id 를 그대로(리뷰 J) — 서버에 이미 들어갔으면 on conflict 로 같은 글이 돌아와 두 번 안 올라간다.
   */
  const sendNow = async (textArg?: string, attachment?: OfficeAttachment, opts: { reply?: Msg | null; cat?: CatState; clientId?: string; background?: boolean } = {}) => {
    const content = attachment ? '' : (textArg ?? text).trim()
    if (!content && !attachment) return
    const chosen = opts.cat ?? cat
    const rep = opts.reply !== undefined ? opts.reply : reply
    const fromComposer = opts.reply === undefined && opts.cat === undefined && opts.clientId === undefined
    const clientId = opts.clientId ?? newClientId()
    // 멘션 — 가장 긴 이름 하나씩 · '@전체' 면 mention_all(서버가 펼침, 대화상대 3명부터) · 이 기기 id(알림에서 내 기기만 뺀다)
    // 1:1 은 멘션이 없다 — '@전체' 를 적어도 아무것도 안 싣는다(서버도 무시 · 00390). 방 정보 전이면 목록 인원으로
    const mx = content && !isDm ? mentionSendExtras(content, members.filter((m) => m.id !== employeeId), { memberCount: detail ? members.length : initial?.member_count }) : null
    const mentions = mx?.mentions ?? []
    const local: Msg = {
      id: `local-${clientId}`, room_id: roomId, sender_id: employeeId, sender_login: session.login_id ?? '', sender_name: meName,
      body: content, category: attachment ? 'free' : chosen.value, category_source: chosen.picked ? 'user' : 'default', attachment: attachment ?? null,
      // GIF 는 GIPHY 주소를 바로(서명 없음) — 보내는 중에도 말풍선이 그려지고 눌러 크게 볼 수 있다
      attachment_url: attachment?.kind === 'gif' ? attachment.url ?? null : null, image_summary: null, ai_status: 'pending', created_at: new Date().toISOString(), client_id: clientId, pending: true,
      reply_to: rep ? { id: rep.id, sender_id: rep.sender_id, sender_name: rep.sender_name, body: quoteOf(rep).slice(0, 120), kind: isBubbleKind(rep), ...(isVideoAttachment(rep.attachment) ? { video: true } : {}) } : null,
      reactions: {}, mentions,
    }
    feed.addLocal(local)
    // 파일은 고른 뒤 올리기가 끝날 때마다 늦게 보내진다 — 그사이 사용자가 시작한 바로가기(공지·검색 원문)는 거두지 않는다(4차)
    if (!opts.background || !pendingJump.current) {
      nearRef.current = true
      olderAnchor.current = null
      cancelJump()
    }
    if (fromComposer) {
      if (!attachment) { setText(''); setPicked(null); setAiCat(null) }
      setReply(null)
    }
    const r = await officeCall<{ message: Msg }>(employeeId, 'send', {
      room_id: roomId,
      text: content,
      category: chosen.value,
      category_source: chosen.picked && !attachment ? 'user' : 'auto',
      client_id: clientId,
      ...(attachment ? { attachment } : {}),
      ...(v2 && rep ? { reply_to_id: rep.id } : {}),
      ...(v2 && mx ? mx : {}),
    })
    if (!r.data?.ok) {
      failed.current.set(local.id, { text: content, att: attachment, reply: rep, cat: chosen, clientId })
      feed.patch(local.id, (m) => ({ ...m, pending: false, failed: true }))
      toast(r.data?.error ?? '전송이 확인되지 않았어요')
      return
    }
    // 서버가 돌려준 첨부로 기억 — 크기 없이 다시 보낸 사진도 서버가 같은 경로 옛 글에서 크기를 채워 준다(다음 다시 보내기부터 크기까지)
    if (attachment && attachment.kind !== 'gif') rememberSentFile(employeeId, r.data.message.attachment?.path === attachment.path ? r.data.message.attachment : attachment)
    // 다시 보내기인데 서버가 이미 받아 둔 옛 글을 돌려줬고 그게 화면 범위보다 옛이면 — 말풍선이 말없이 사라지지 않게 알린다(3차 7)
    const head = feed.messages.find((m) => !m.pending && !m.failed)
    if ((r.data as { duplicate?: boolean }).duplicate && feed.hasMore && head && r.data.message.created_at < head.created_at) toast('이미 보내진 글이에요 — 위쪽 원래 자리에 있어요')
    feed.mergeSent(r.data.message)
  }
  const sendFiles = async (fileList: FileList | File[] | null) => {
    // 입력칸을 비우기 전에 복사 — value='' 는 같은 FileList 를 제자리에서 비워, 고른 사진·파일이 하나도 안 보내졌다(4차)
    const files = fileList ? [...fileList] : []
    if (fileRef.current) fileRef.current.value = ''
    if (!files.length || uploading) return
    for (const f of files.slice(0, 10)) {
      setUploading(f.name)
      try {
        const att = await uploadOfficeFile(employeeId, f)
        await sendNow(undefined, att, { reply: null, background: true })
      } catch (e) {
        toast(e instanceof Error ? e.message : '파일을 올리지 못했어요')
      }
    }
    setUploading(null)
  }
  const pickFiles = (a: string, cap = false) => { setAccept({ a, cap }); window.setTimeout(() => fileRef.current?.click(), 0) }
  /** 첨부 열기 — 사진·GIF = 크게 보기 · 그 밖 파일 = 미리보기(말풍선 · 채팅 정리 '파일' 공용) */
  const openFile = (m: OfficeMessage) => {
    const x = m as Msg
    if (isViewable(x)) setViewer(x)
    else if (m.attachment && m.attachment.kind !== 'gif') setPreview(m)
  }

  // ── 글 동작 ──
  const react = async (m: Msg, emoji: string) => {
    if (!v2 || m.pending) return
    triggerHaptic('light') // 공감 넣고 빼기 = 톡 진동(261205 사장 "공감표시 했을때도 추가해주고 진동")
    feed.patch(m.id, (x) => ({ ...x, reactions: toggleReaction(x.reactions, emoji, employeeId) }))
    const r = await officeCall<{ reactions: Record<string, string[]> }>(employeeId, 'react', { id: m.id, emoji })
    if (r.data?.ok) feed.patch(m.id, (x) => ({ ...x, reactions: r.data!.reactions }))
    else { feed.patch(m.id, (x) => ({ ...x, reactions: toggleReaction(x.reactions, emoji, employeeId) })); toast(r.data?.error ?? '공감하지 못했어요') }
  }
  const setPrefs = async (p: Partial<OfficeRoomPrefs> & { left?: 'leave' | 'reject' }): Promise<boolean> => {
    const r = await officeCall<{ prefs: OfficeRoomPrefs }>(employeeId, 'prefs', { room_id: roomId, ...p })
    if (!r.data?.ok) { toast(r.data?.error ?? '바꾸지 못했어요'); return false }
    setDetail((d) => (d ? { ...d, prefs: r.data!.prefs, muted: r.data!.prefs.muted, favorite: r.data!.prefs.favorite } : d))
    onRoomsChanged()
    return true
  }
  const toggleBookmark = async (m: Msg) => {
    const on = !bookmarks.has(m.id)
    const r = await officeCall<{ bookmarks: string[] }>(employeeId, 'bookmark', { room_id: roomId, id: m.id, on })
    if (!r.data?.ok) { toast(r.data?.error ?? '책갈피를 바꾸지 못했어요'); return }
    setDetail((d) => (d ? { ...d, prefs: { ...d.prefs, bookmarks: r.data!.bookmarks } } : d))
    toast(on ? '책갈피를 설정했어요' : '책갈피를 해제했어요')
  }
  const setNotice = async (m: Msg | null) => {
    const r = await officeCall(employeeId, 'room_update', { room_id: roomId, notice_message_id: m ? m.id : null })
    if (!r.data?.ok) { toast(r.data?.error ?? '공지를 바꾸지 못했어요'); return }
    toast(m ? '공지로 올렸어요' : '공지를 내렸어요')
    reloadDetail()
  }
  const share = async (m: Msg) => {
    // GIF 는 GIPHY 주소를 나눈다('GIF' 글자만 가면 받는 쪽이 못 연다)
    const body = m.attachment?.kind === 'gif' && m.attachment.url ? m.attachment.url : quoteOf(m)
    try {
      if (navigator.share) { await navigator.share({ text: body }); return }
    } catch { return }
    if (await copyToClipboard(body)) toast('복사했어요 — 붙여 넣어 공유하세요')
  }
  const memo = async (m: Msg) => {
    const r = await officeCall(employeeId, 'memo', { id: m.id })
    if (!r.data?.ok) { toast(r.data?.error ?? '보내지 못했어요'); return }
    toast('나와의 채팅에 보냈어요')
    onRoomsChanged()
  }
  const removeMsg = async (m: Msg) => {
    const r = await officeCall(employeeId, 'delete', { id: m.id })
    if (!r.data?.ok) { toast(r.data?.error ?? '지우지 못했어요'); return }
    feed.dropLocal(m.id)
    if (detail?.notice?.id === m.id) reloadDetail()
  }
  const reanalyze = async (m: Msg) => {
    const r = await officeCall(employeeId, 'reanalyze', { id: m.id })
    if (r.data?.ok) toast('푸리링이 다시 볼게요')
    else toast(r.data?.error ?? '다시 분석하지 못했어요')
  }

  // ── 캡처(고른 말풍선을 이미지로) ──
  const doCapture = async (ids: string[]) => {
    const list = listRef.current
    const root = rootRef.current
    if (!list || !root || !ids.length) return
    const order = feed.messages.filter((m) => ids.includes(m.id)).map((m) => m.id)
    const node = document.createElement('div')
    node.style.cssText = `position:fixed;left:-20000px;top:0;width:${list.clientWidth}px;background:${bg};padding:14px 0 18px;`
    for (const id of order) {
      const el = list.querySelector<HTMLElement>(`[data-mid="${id}"]`)
      if (el) node.appendChild(el.cloneNode(true))
    }
    // <video>(동영상 첫 장면)는 뺀다 — 서명 주소 영상은 캔버스에 못 그려 캡처 전체가 실패하고, 복제본도 플레이어를 만든다(어두운 카드 + 재생 단추로 남음)
    dropVideos(node)
    root.appendChild(node)
    try {
      const { toPng } = await import('html-to-image')
      const url = await toPng(node, { pixelRatio: 2, backgroundColor: bg, cacheBust: true })
      setCapture(null)
      setSheet({ k: 'capture', url })
    } catch {
      toast('캡처하지 못했어요')
    } finally {
      node.remove()
    }
  }

  // ── 검색 ──
  const openSearch = () => { setPanel(null); setCatMenu(false); searchMotion.open({ q: '', hits: [], idx: 0, busy: false }) }
  const closeSearch = () => { searchMotion.close(() => pushNativeText(textRef.current)) }
  const searchQ = search?.q ?? ''
  useEffect(() => {
    if (!searchQ.trim()) return
    let alive = true
    const t = window.setTimeout(async () => {
      setSearch((s) => (s && !s.busy ? { ...s, busy: true } : s))
      const r = await officeCall<{ hits: Array<{ id: string; at: string }> }>(employeeId, 'search', { room_id: roomId, q: searchQ })
      if (!alive) return
      const hits = r.data?.ok ? r.data.hits : []
      setSearch((s) => (s && s.q === searchQ ? { ...s, hits, idx: 0, busy: false } : s))
      if (hits[0]) void jumpRef.current(hits[0].id, hits[0].at)
    }, 320)
    return () => { alive = false; window.clearTimeout(t) }
    // jumpTo 는 deps 에 넣지 않는다(ref 로 최신 것) — 넣으면 그릴 때마다 효과가 되돌아 검색이 끝없이 다시 돌고 결과가 안 붙었다(리뷰 I)
  }, [searchQ, employeeId, roomId])
  const stepSearch = (d: 1 | -1) => {
    if (!search?.hits.length) return
    const idx = Math.max(0, Math.min(search.hits.length - 1, search.idx + d))
    setSearch({ ...search, idx })
    const h = search.hits[idx]
    void jumpTo(h.id, h.at)
  }

  // ── 판(키보드 자리) ──
  function openPanel(k: 'spell' | 'translate', t: string) {
    if (!t.trim()) { toast(k === 'spell' ? '검사할 글을 먼저 적어 주세요' : '번역할 글을 먼저 적어 주세요'); return }
    // 서버는 2000자까지만 본다 — 잘린 결과로 '적용'하면 뒤가 지워져서 처음부터 막는다(리뷰 D)
    if (t.length > OFFICE_AI_TEXT_MAX) { toast(`${OFFICE_AI_TEXT_MAX}자까지 ${k === 'spell' ? '검사' : '번역'}할 수 있어요`); return }
    taRef.current?.blur()
    setCatMenu(false)
    setPanel({ k, text: t })
  }
  const closePanel = (focus = true) => {
    setPanel(null)
    if (glass.active) pushNativeText(textRef.current, focus)
    else if (focus) window.setTimeout(() => taRef.current?.focus(), 30)
  }
  // 입력창이 잠기면(채팅방 설정·다른 기기) 열린 판을 닫는다 — GIPHY 판은 누르면 바로 보내서, 열린 채 남으면 잠금을 비켜 GIF 가 나갔다(리뷰)
  const closePanelRef = useRef(closePanel)
  useLayoutEffect(() => { closePanelRef.current = closePanel })
  useEffect(() => { if (locked && panel) closePanelRef.current(false) }, [locked, panel])
  /** GIPHY 판에서 고름 — 잠긴 입력창이면 보내지 않는다(판이 닫히기 전 한 틈도 막음) */
  const onGifPick = (a: OfficeAttachment) => {
    if (lockedRef.current) return
    void sendNow(undefined, a)
  }
  function openDrawer() {
    if (!detail) { toast('채팅방 정보를 불러오는 중이에요'); return }
    taRef.current?.blur()
    setSheet({ k: 'drawer' })
  }

  // ── 멘션 ──
  // 1:1 은 @ 고르기 목록이 없다(멘션 없는 방)
  const mq = !locked && !panel && !isDm ? mentionQuery(text) : null
  const insertMention = (m: OfficeMember, replaceQuery: boolean) => {
    // 커서를 모르는 앱 입력창과 같은 규칙(글 끝) — mentions.insertMentionText
    const next = insertMentionText(text, m.name, replaceQuery)
    setText(next)
    if (glass.active && !webOverride) { setNativeSet({ text: next, token: Date.now() }); setNativeFocus({ on: true, token: Date.now() + 1 }) }
    else window.setTimeout(() => taRef.current?.focus(), 30)
  }

  // ── 뒤로(안드 하드웨어) ──
  useBackHandler(!out, () => {
    if (menu) setMenu(null)
    else if (catMenu) setCatMenu(false)
    else if (search) closeSearch()
    else if (panel) closePanel(false)
    else if (capture) setCapture(null)
    else leave()
  })

  // ── 줄 ──
  const rows = useMemo(() => groupRows(feed.messages, { breakAfter: (m) => !!feed.issues.get(m.id) }), [feed.messages, feed.issues])
  // 말풍선 손잡이 — 최신 것은 ref 에 두고 말풍선엔 한 벌만 준다(deps 가 매번 바뀌어 글자 칠 때·폴마다 모든 말풍선이 다시 그려지던 것, 리뷰 R)
  const hRef = useRef<RowHandlers | null>(null)
  /** 꾹 메뉴를 연 글·때 — 타이머와 contextmenu(안드 길게 누르기)가 같이 와도 진동은 한 번 */
  const pressedAt = useRef<{ id: string; at: number }>({ id: '', at: 0 })
  useLayoutEffect(() => {
    hRef.current = {
      onLongPress: (m, el) => {
        if (m.pending || m.failed) return
        // 꾹 = 진동(261205 사장 "꾹 눌렀을 때 진동 추가해줘")
        const now = performance.now()
        if (pressedAt.current.id !== m.id || now - pressedAt.current.at > 700) triggerHaptic('medium')
        pressedAt.current = { id: m.id, at: now }
        taRef.current?.blur(); setCatMenu(false); setMenu({ m, rect: desk ? deskMenuRect(desk.menuAt(), el) : el.getBoundingClientRect() })
      },
      onReact: (m, e) => void react(m, e),
      onAddReaction: (m) => setSheet({ k: 'moreReact', m }),
      onReactors: (m) => setSheet({ k: 'reactors', m }),
      onOpenFile: (m) => openFile(m),
      onJump: (id) => void jumpTo(id),
      onIssueChanged: () => void feed.poll(),
      onImageLoad: (apply) => {
        const el = listRef.current
        if (!el) { apply(); return }
        if (nearRef.current) { apply(); el.scrollTop = el.scrollHeight; return }
        // 사진이 자리(200×150)에서 실제 크기로 바뀌는 앞뒤로 보던 줄(화면 위 끝 아래 첫 줄)의 위치를 재서 그만큼 되돌린다 —
        // 엔진과 상관없이(크롬은 크기 바뀜이 앵커링을 끄는 경우가, WKWebView 는 앵커링이 없다) 보던 자리가 그대로(2차 9·3차 12)
        const V = el.getBoundingClientRect().top + padTop
        const a = [...el.querySelectorAll<HTMLElement>('[data-mid]')].find((x) => x.getBoundingClientRect().top >= V)
        const t0 = a ? a.getBoundingClientRect().top : 0
        apply()
        if (a) { const d = a.getBoundingClientRect().top - t0; if (d) el.scrollTop += d }
      },
      onRetry: (m) => {
        const f = failed.current.get(m.id)
        feed.dropLocal(m.id)
        failed.current.delete(m.id)
        if (f) void sendNow(f.text, f.att, { reply: f.reply, cat: f.cat, clientId: f.clientId })
      },
      onDiscard: (m) => { feed.dropLocal(m.id); failed.current.delete(m.id) },
      // 단체방 말풍선 아바타 → 프로필([1:1 채팅] · [멘션]) — 대화상대에 없으면(나간 사람) 글의 이름으로
      onProfile: (m) => {
        const who = members.find((x) => x.id === m.sender_id) ?? { id: m.sender_id, login: m.sender_login ?? '', name: m.sender_name || m.sender_login || '' }
        taRef.current?.blur()
        setCatMenu(false)
        setSheet({ k: 'profile', m: who })
      },
    }
  })
  /** 말풍선 아바타 프로필 — 단체방 + 1:1 켜짐일 때만(가게 채팅·1:1·나와의 채팅은 아바타가 그냥 그림) */
  const profileOn = dmOn && !isDm && !isMemo
  const handlers: RowHandlers = useMemo(() => ({
    onLongPress: (m, el) => hRef.current?.onLongPress(m, el),
    onReact: (m, e) => hRef.current?.onReact(m, e),
    onAddReaction: (m, el) => hRef.current?.onAddReaction(m, el),
    onReactors: (m) => hRef.current?.onReactors(m),
    onOpenFile: (m) => hRef.current?.onOpenFile(m),
    onJump: (id) => hRef.current?.onJump(id),
    onIssueChanged: () => hRef.current?.onIssueChanged(),
    onImageLoad: (apply) => (hRef.current ? hRef.current.onImageLoad(apply) : apply()),
    onRetry: (m) => hRef.current?.onRetry(m),
    onDiscard: (m) => hRef.current?.onDiscard(m),
    ...(profileOn ? { onProfile: (m: Msg) => hRef.current?.onProfile?.(m) } : {}),
  }), [profileOn])

  const menuItems = (m: Msg): MenuItem[] => {
    const mine = m.sender_id === employeeId
    const items: MenuItem[] = []
    if (m.body) {
      items.push({ key: 'copy', label: '복사', icon: 'copy', run: () => void copyToClipboard(m.body).then((ok) => toast(ok ? '복사했어요' : '복사가 막혀 있어요')) })
      items.push({ key: 'select', label: '선택 복사', icon: 'text', run: () => setSheet({ k: 'selectCopy', m }) })
    }
    if (v2 && !locked) items.push({ key: 'reply', label: '답장', icon: 'enterRight', run: () => { setReply(m); focusComposer() } })
    items.push({ key: 'share', label: '공유', icon: 'share', run: () => void share(m) })
    if (v2 && !isMemo) items.push({ key: 'memo', label: '나에게', icon: 'user', run: () => void memo(m) })
    // GIF 만 있는 글은 AI 가 볼 게 없다(GIF 는 AI 로 보내지 않는다)
    if (m.body || m.attachment?.kind !== 'gif') items.push({ key: 'ai', label: '푸리링에게 묻기', icon: 'twinkle', run: () => setSheet({ k: 'ai', m }) })
    if (v2) items.push({ key: 'notice', label: detail?.notice?.id === m.id ? '공지 내리기' : '공지', icon: 'loudspeaker', run: () => void setNotice(detail?.notice?.id === m.id ? null : m) })
    if (v2) items.push({ key: 'bookmark', label: bookmarks.has(m.id) ? '책갈피 해제' : '책갈피 설정', icon: 'bookmark', run: () => void toggleBookmark(m) })
    // 판을 닫을 땐 closePanel — 판에서 넣은 글(이모지)·웹에서 보낸 뒤 빈 글을 앱 입력창에 다시 넣는다(2차 7)
    items.push({ key: 'capture', label: '캡처', icon: 'crop', run: () => { if (panel) closePanel(false); setCapture([m.id]) } })
    // 나와의 채팅·1:1 은 AI 가 읽지 않는다(서버도 거절 — 1:1 = 400 PRIVATE) — 리뷰 A
    if (!isMemo && !isDm && (m.category === 'bug' || m.category === 'feature' || m.attachment?.kind === 'image')) items.push({ key: 'reanalyze', label: '푸리링 다시 분석', icon: 'refresh', run: () => void reanalyze(m) })
    // 사장이 남의 글을 지우는 건 단체방만 — 나와의 채팅·1:1(두 사람만 보는 방)은 보낸 사람만(서버 actDelete 와 같은 규칙)
    if (mine || (handoff && !isMemo && !isDm)) items.push({ key: 'delete', label: '삭제', icon: 'bin', danger: true, run: () => setSheet({ k: 'delete', m }) })
    return items
  }

  const onPlus = (k: PlusKey) => {
    switch (k) {
      case 'photo': pickFiles('image/*,video/*'); break
      case 'camera': case 'scan': pickFiles('image/*', true); break
      case 'file': setSheet({ k: 'file' }); break
      case 'schedule': if (v2) setSheet({ k: 'schedule' }); else toast('예약 메시지는 준비 중이에요'); break
      case 'account': setSheet({ k: 'board', tab: 'account' }); break
      case 'notice': goNotice(); break
      case 'bookmarks': if (v2) setSheet({ k: 'bookmarks' }); else toast('책갈피는 준비 중이에요'); break
      case 'calendar': goOffice('/chat?office=schedule&from=chat', (p) => router.push(p)); break
      case 'board': setSheet({ k: 'board', tab: 'free' }); break
      case 'summary': setSheet({ k: 'summary' }); break
      case 'issues': setSheet({ k: 'board', tab: 'issues' }); break
      case 'files': setSheet({ k: 'board', tab: 'files' }); break
      case 'members': openDrawer(); break
      case 'capture': setCapture([]); break
      case 'days': setSheet({ k: 'days' }); break
      case 'toolbar': focusComposer(); break
    }
  }
  function goNotice() {
    if (detail?.notice) void jumpTo(detail.notice.id, detail.notice.created_at)
    else setSheet({ k: 'board', tab: 'notice' })
  }
  const onDrawer = (k: DrawerGo) => {
    switch (k) {
      case 'board': setSheet({ k: 'board', tab: 'free' }); break
      case 'notice': goNotice(); break
      case 'issues': setSheet({ k: 'board', tab: 'issues' }); break
      case 'account': setSheet({ k: 'board', tab: 'account' }); break
      case 'summary': setSheet({ k: 'summary' }); break
      case 'calendar': goOffice('/chat?office=schedule&from=chat', (p) => router.push(p)); break
      // 1:1 켜짐이면 NewChatSheet(1:1 + 단체), 아니면 종전 이름 칸 — 누른 순간 정해 열린 채 바뀌지 않게
      case 'newRoom': setSheet({ k: 'newRoom', dm: dmOn && !!onOpenDm }); break
      case 'left': onRoomsChanged(); leave(); break
    }
  }

  // ── PC 프로그램(/desk) 손잡이 — 폰·앱·보통 웹은 desk 가 없어 아무 일도 안 한다 ──
  const deskCount = !isDm && count > 1 ? count : 0
  const onDeskTitle = desk?.onTitle
  useEffect(() => { onDeskTitle?.(title, deskCount) }, [onDeskTitle, title, deskCount])
  const onDraft = desk?.onDraft
  useEffect(() => { onDraft?.(text) }, [onDraft, text])
  useLayoutEffect(() => {
    if (!desk) return
    desk.api.current = {
      search: openSearch, drawer: openDrawer, focus: () => taRef.current?.focus({ preventScroll: true }),
      sendFiles: (files) => void sendFiles(files), canSend: () => (locked ? 'locked' : uploading ? 'busy' : 'ok'),
    }
  })

  // ── 그리기 ──
  const lastUnseen = unseen[unseen.length - 1]
  // PC(프로그램)는 도구줄이 늘 보인다 — 다른 곳을 누를 때마다 입력창이 오르내리지 않게
  const showToolbar = !native && !panel && !search && !capture && !locked && (focused || vp.kb || !!desk)
  const composerBottomGap = panel || showToolbar || vp.kb ? 6 : 'max(calc(var(--k-sb) - 6px), 10px)'
  /** PC 프로그램(Mac 툴바) — 웹 머리를 접는다(검색·캡처 중엔 편다) */
  const bareHead = !!desk?.nativeHead && !search && !capture
  const frame: React.CSSProperties = !native && vp.kb ? { top: vp.top, height: vp.height } : { top: 0, bottom: 0 }
  const floatBottom = (native ? glass.bottom : bottomH) + 10
  /** 서랍 '새 채팅' 모양 — 누른 순간 고정(sheet.dm): 1:1 켜짐이면 NewChatSheet(1:1 + 단체), 아니면 종전 NewRoomSheet(이름만) */
  const newChatDm = sheet?.k === 'newRoom' && sheet.dm
  const plainNewRoom = sheet?.k === 'newRoom' && !sheet.dm
  if (typeof document === 'undefined') return null
  return createPortal(
    <div ref={rootRef} className={`${cls} k-page${out ? ' out' : ''}`} data-native-nav-blocked="true" data-pull-refresh-ignore role="dialog" aria-label={title}
      style={{ position: 'fixed', left: 0, right: 0, ...frame, zIndex: 60, background: bg, overflow: 'hidden', transition: 'background-color .3s ease' }}>
      <ChatStyles />

      {/* 글 목록 — 머리·입력창 밑으로 지나간다 */}
      <div ref={listRef} data-desk-log={desk ? '' : undefined} onScroll={onScroll} onTouchStart={() => { bottomRun.current = 0 }} onWheel={() => { bottomRun.current = 0 }} onClick={() => { if (catMenu) setCatMenu(false) }}
        style={{ position: 'absolute', inset: 0, overflowY: 'auto', WebkitOverflowScrolling: 'touch', overscrollBehavior: 'contain', paddingTop: padTop + (detail?.notice && !search ? 56 : 0), paddingBottom: padBottom + 12 + mentionPad }}>
        {feed.notReady ? <NotReady what="사내 채팅" /> : feed.authError ? (
          <div style={{ padding: '80px 24px', textAlign: 'center', color: 'var(--k-t3)', fontSize: 15 }}>다시 로그인해 주세요</div>
        ) : !feed.loaded ? <ChatSkeleton /> : (
          <>
            {feed.hasMore && <div style={{ display: 'flex', justifyContent: 'center', padding: '10px 0' }}><Spinner size={16} /></div>}
            {feed.messages.length === 0 && (
              <div className="k-rise" style={{ padding: '90px 30px', textAlign: 'center' }}>
                <div style={{ width: 64, height: 64, borderRadius: 32, margin: '0 auto', background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--k-t3)' }}><TossIcon name="chat" size={28} /></div>
                <div style={{ fontSize: 16, fontWeight: 700, marginTop: 14 }}>{isMemo ? '나에게 보낸 메시지가 여기에 모여요' : isDm ? `${title}님과 1:1 대화를 시작해 보세요` : '첫 메시지를 남겨 보세요'}</div>
                <div style={{ fontSize: 13.5, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.6, whiteSpace: 'pre-line' }}>
                  {isMemo ? '나만 보는 메모예요\n푸리링(AI)이 읽거나 정리하지 않아요' : isDm ? '두 사람만 볼 수 있어요' : '버그·추가개발·미팅 일정·계정 정보를 보내면\nAI 가 알아서 정리해요'}
                </div>
              </div>
            )}
            {rows.map((r) => r.type === 'day' ? (
              <DayPill key={r.key} day={r.day} label={dayLabel(r.day)} onClick={() => setSheet({ k: 'days' })} />
            ) : (() => {
              const m = r.m
              const mine = m.sender_id === employeeId
              const unread = m.pending || m.failed ? 0 : unreadCount(effTime(m), m.sender_id, memberIds, reads, employeeId)
              const sel = capture?.includes(m.id) ?? false
              const row = (
                <MessageRow m={m} mine={mine} head={r.head} tail={r.tail} fresh={!feed.staticKeys.current.has(keyOf(m))} unread={unread}
                  issue={feed.issues.get(m.id) ?? null} names={rowNames} meName={meName || null} query={search?.q.trim() ?? ''} current={flash === m.id}
                  bookmarked={bookmarks.has(m.id)} me={employeeId} canHandoff={handoff} employeeId={employeeId} h={handlers} noAi={isDm} />
              )
              if (!capture) return <div key={r.key} className={mentionsMe(m, employeeId) ? MENTION_ROW_CLASS : undefined} style={{ animation: flash === m.id ? 'kFlash 1.6s ease' : undefined }}>{row}</div>
              return (
                <div key={r.key} role="checkbox" aria-checked={sel} onClick={() => !m.pending && setCapture((c) => (c ? (c.includes(m.id) ? c.filter((x) => x !== m.id) : [...c, m.id]) : c))}
                  style={{ position: 'relative', cursor: 'pointer', background: sel ? 'var(--k-hit)' : 'transparent', transition: 'background-color .2s ease' }}>
                  <span style={{ position: 'absolute', left: 8, top: '50%', marginTop: -11, width: 22, height: 22, borderRadius: 11, zIndex: 1,
                    border: sel ? 0 : '1.5px solid var(--k-t4)', background: sel ? 'var(--k-mine)' : 'transparent', color: '#191919', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                    {sel && <TossIcon name="check" size={13} />}
                  </span>
                  <div style={{ pointerEvents: 'none', transform: 'translateX(26px)', transition: 'transform .25s cubic-bezier(.2,.9,.3,1)' }}>{row}</div>
                </div>
              )
            })())}
          </>
        )}
      </div>

      {/* 머리 아래 그늘(늘 있음) — 공지 띠(z 6)가 이 위에 온다 */}
      <HeadFade bottom={headerBottom} color={bg} dark={dark} solid={!!desk} />

      {/* 공지 띠 */}
      {detail?.notice && !search && !capture && (
        <NoticeBanner key={detail.notice.id} notice={detail.notice} top={headerBottom + 4} onJump={() => void jumpTo(detail.notice!.id, detail.notice!.created_at)} onRemove={() => void setNotice(null)} />
      )}

      {/* 머리(웹 — 앱 네이티브 유리가 있으면 숨김) */}
      {!native && (
        <div ref={headRef} style={{ position: 'absolute', left: 0, right: 0, top: 0, zIndex: 8, paddingTop: 'max(var(--k-st), 8px)', pointerEvents: 'none' }}>
          <div style={{ height: bareHead ? 0 : 60, display: 'flex', alignItems: 'center', gap: 12, padding: bareHead ? 0 : '0 20px 16px', pointerEvents: 'auto' }}>
            {search ? (
              <ChatSearchMotion closing={searchMotion.closing}>
                <button type="button" aria-label="검색 닫기" className="k-circle k-glass" onClick={closeSearch}><TossIcon name="back" size={22} /></button>
                <ChatSearchField autoFocus disabled={searchMotion.closing} label="대화 내용 검색" value={search.q} busy={search.busy}
                  onChange={(q) => setSearch({ ...search, q, idx: 0, hits: q.trim() ? search.hits : [] })} onNext={() => stepSearch(1)} onClose={closeSearch} />
              </ChatSearchMotion>
            ) : capture ? (
              <>
                <button type="button" aria-label="캡처 그만" className="k-circle k-glass" onClick={() => setCapture(null)}><TossIcon name="close" size={20} /></button>
                <div style={{ flex: 1, textAlign: 'center', fontSize: 17, fontWeight: 700 }}>캡처할 말풍선 고르기</div>
                <span style={{ width: 44 }} />
              </>
            ) : desk ? (
              bareHead ? null : desk.head({ title, count: count > 1 && !isDm ? count : 0, onSearch: openSearch, onDrawer: openDrawer })
            ) : (
              <>
                <button type="button" aria-label={otherUnread > 0 ? `뒤로 · 다른 방 안 읽은 ${otherUnread}개` : '뒤로'} onClick={leave}
                  className={otherUnread > 0 ? 'k-glass k-capsule k-press' : 'k-circle k-glass'}
                  style={otherUnread > 0 ? { border: 0, gap: 4, padding: '0 16px 0 10px', color: 'var(--k-t1)', cursor: 'pointer', fontSize: 17, fontWeight: 500, letterSpacing: 0 } : undefined}>
                  <TossIcon name="back" size={22} />{otherUnread > 0 && <span>{otherUnread > 999 ? '999+' : otherUnread}</span>}
                </button>
                <div style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'baseline', gap: 6 }}>
                  <span style={{ fontSize: 18, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', minWidth: 0 }}>{title}</span>
                  {count > 1 && !isDm && <span style={{ fontSize: 17, color: 'var(--k-t3)', flexShrink: 0, letterSpacing: 0 }}>{count}</span>}
                </div>
                <div className="k-glass k-capsule" style={{ padding: '0 2px' }}>
                  <button type="button" aria-label="대화 검색" onClick={openSearch} style={{ width: 42 }}><TossIcon name="search" size={21} /></button>
                  <button type="button" aria-label="채팅방 서랍" onClick={openDrawer} style={{ width: 42 }}><TossIcon name="menu" size={21} /></button>
                </div>
              </>
            )}
          </div>
        </div>
      )}

      {/* 떠 있는 알약(새 메시지 · 맨 아래로 · 올리는 중) */}
      <div data-glass-keep-focus style={{ position: 'absolute', left: 16, right: 16, bottom: floatBottom, zIndex: 7, display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 8, pointerEvents: 'none' }}>
        {uploading && (
          <div className="k-glass k-rise" style={{ maxWidth: '100%', height: 36, padding: '0 14px', borderRadius: 18, display: 'flex', gap: 8, alignItems: 'center', fontSize: 13, color: 'var(--k-t2)' }}>
            <Spinner size={13} /><span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{uploading}</span><span style={{ flexShrink: 0, color: 'var(--k-t3)' }}>올리는 중</span>
          </div>
        )}
        <MentionChip count={mentionPad ? mention.hits.length : 0} onJump={() => { const h = mention.hits[0]; if (h) { mention.consume(h.id); void jumpTo(h.id, h.at) } }} />
        {!search && !capture && lastUnseen ? (
          <button type="button" className="k-glass k-pop k-press" onClick={() => toBottom(true)}
            style={{ pointerEvents: 'auto', maxWidth: '100%', height: 44, borderRadius: 22, border: 0, padding: '0 14px 0 6px', display: 'flex', alignItems: 'center', gap: 8, color: 'var(--k-t1)' }}>
            <KAvatar name={lastUnseen.sender_name} seed={lastUnseen.sender_login || lastUnseen.sender_id} size={32} />
            <span style={{ fontSize: 13, fontWeight: 700, flexShrink: 0 }}>{lastUnseen.sender_name}</span>
            <span style={{ fontSize: 13, color: 'var(--k-t2)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', minWidth: 0 }}>{quoteOf(lastUnseen)}</span>
            <span style={{ display: 'flex', color: 'var(--k-t3)', flexShrink: 0 }}><TossIcon name="arrowDown" size={16} /></span>
          </button>
        ) : !search && !capture && away && (
          <button type="button" aria-label="맨 아래로" className="k-circle k-glass k-pop" data-native-glass="icon" data-native-glass-surface onClick={() => toBottom(true)} style={{ pointerEvents: 'auto', alignSelf: 'flex-end', width: 40, height: 40 }}>
            <TossIcon name="arrowDown" size={19} />
          </button>
        )}
      </div>

      {/* 아래(웹): 입력창 · 도구줄/판 — 앱 네이티브면 입력창은 앱이, 판은 웹이. 덮개가 떠 있으면 입력 줄만 투명·누름 없음(자리 유지 — cover.ts) ·
          키보드 자리 판(GIPHY·맞춤법·번역)은 그대로 — 판까지 걷으면 화면 아래 최대 58% 가 빈 배경으로 남았다(검토). 판은 꾹 메뉴 막(z 120)·시트 아래라 눌리지 않는다 */}
      {(!native || panel) && (
        <div ref={bottomRef} data-oc-composer-dock style={{ position: 'absolute', left: 0, right: 0, bottom: 0, zIndex: 9 }}>
          <div aria-hidden style={{ position: 'absolute', left: 0, right: 0, top: -24, bottom: 0, background: `linear-gradient(${bg}00, ${bg} 40%)`, pointerEvents: 'none', opacity: chrome.webHidden && !panel ? 0 : 1, transition: 'opacity .16s ease' }} />
          <div style={{ position: 'relative' }}>
            {/* 입력 줄(카테고리 메뉴·멘션 목록·검색/캡처/입력창·도구줄) — 위치 없는 칸이라 메뉴·목록의 bottom: calc(100% + 8px) 기준은 그대로 바깥 relative 칸 */}
            <div data-oc-composer-row aria-hidden={chrome.webHidden || undefined} style={coveredComposerStyle(chrome.webHidden)}>
            {catMenu && !native && (
              <CategoryMenu cat={cat} bottom="calc(100% + 8px)" onClose={() => setCatMenu(false)}
                onPick={(c) => { setPicked(c); setCatMenu(false) }} onAuto={() => { setPicked(null); setCatMenu(false) }} />
            )}
            {mq !== null && !catMenu && !native && <MentionList members={members.filter((m) => m.id !== employeeId)} memberCount={isMemo ? 1 : members.length} query={mq} bottom="calc(100% + 8px)" onPick={(m) => insertMention(m, true)} />}
            {search ? (
              <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: '0 20px', marginBottom: 'max(calc(var(--k-sb) - 6px), 10px)' }}>
                <div className="k-glass" style={{ flex: 1, height: 44, borderRadius: 22, display: 'flex', alignItems: 'center', padding: '0 16px', fontSize: 14, color: 'var(--k-t2)', letterSpacing: 0 }}>
                  {search.q.trim() ? (search.hits.length ? `${search.idx + 1} / ${search.hits.length}` : search.busy ? '찾는 중' : '결과 없음') : '검색어를 입력하세요'}
                  <span style={{ flex: 1 }} />
                  <button type="button" aria-label="날짜로 이동" onClick={() => setSheet({ k: 'days' })} style={{ border: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', cursor: 'pointer', padding: 4 }}><TossIcon name="calendar31" size={19} /></button>
                </div>
                <div className="k-glass k-capsule" style={{ padding: '0 2px' }}>
                  <button type="button" aria-label="이전 결과" disabled={!search.hits.length || search.idx >= search.hits.length - 1} onClick={() => stepSearch(1)} style={{ width: 42, opacity: !search.hits.length || search.idx >= search.hits.length - 1 ? 0.35 : 1 }}><span style={{ display: 'flex', transform: 'rotate(180deg)' }}><TossIcon name="arrowDown" size={20} /></span></button>
                  <button type="button" aria-label="다음 결과" disabled={search.idx <= 0} onClick={() => stepSearch(-1)} style={{ width: 42, opacity: search.idx <= 0 ? 0.35 : 1 }}><TossIcon name="arrowDown" size={20} /></button>
                </div>
              </div>
            ) : capture ? (
              <div style={{ display: 'flex', gap: 8, padding: '0 16px', marginBottom: 'max(calc(var(--k-sb) - 6px), 10px)' }}>
                <button type="button" className="k-glass k-press" onClick={() => setCapture(null)} style={{ flex: 1, height: 50, borderRadius: 25, border: 0, color: 'var(--k-t1)', fontSize: 15, fontWeight: 700 }}>취소</button>
                <button type="button" className="k-press" disabled={!capture.length} onClick={() => void doCapture(capture)}
                  style={{ flex: 2, height: 50, borderRadius: 25, border: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', fontSize: 15, fontWeight: 700, opacity: capture.length ? 1 : 0.45 }}>
                  {capture.length ? `${capture.length}개 캡처` : '말풍선을 골라 주세요'}
                </button>
              </div>
            ) : (
              <div style={{ padding: '0 20px', marginBottom: composerBottomGap }}>
                <Composer text={text} setText={setText} taRef={taRef} locked={locked} onUnlock={() => setSheet({ k: 'unlock' })}
                  reply={reply ? { name: reply.sender_name || '알 수 없음', body: quoteOf(reply) } : null} onCancelReply={() => setReply(null)}
                  cat={cat} emojiOn={panel?.k === 'emoji'}
                  onPlus={() => { taRef.current?.blur(); if (panel) closePanel(false); setSheet({ k: 'plus' }) }}
                  onEmoji={() => { if (panel?.k === 'emoji') closePanel(true); else if (!locked) { taRef.current?.blur(); setCatMenu(false); setPanel({ k: 'emoji' }) } }}
                  onCat={() => setCatMenu((v) => !v)}
                  onSend={() => void sendNow()}
                  onFocus={() => { setFocused(true); setCatMenu(false); if (panel) closePanel(true) }}
                  onBlur={() => window.setTimeout(() => setFocused(document.activeElement === taRef.current), 60)} />
              </div>
            )}
            {showToolbar && (
              <KeyboardToolbar cat={cat} onSpell={() => openPanel('spell', text)} onTranslate={() => openPanel('translate', text)} onSummary={() => setSheet({ k: 'summary' })}
                onCat={() => setCatMenu((v) => !v)} onMore={() => { taRef.current?.blur(); setSheet({ k: 'plus' }) }} />
            )}
            </div>
            {/* 이모티콘 판 = GIPHY(261116 사장) — 누르면 바로 보내고 판은 열린 채(인스타 DM 처럼). 공감 고르기 등 다른 이모지 판은 EmojiGrid 그대로 */}
            {panel?.k === 'emoji' && !locked && (
              <div className="k-rise" style={{ height: gifH, background: 'var(--k-card)', paddingBottom: 'var(--k-sb)', borderTop: '.5px solid var(--k-line)' }}>
                <GiphyPanel employeeId={employeeId} onPick={onGifPick} />
              </div>
            )}
            {panel?.k === 'spell' && <SpellPanel employeeId={employeeId} text={panel.text} height={panelH} onClose={() => closePanel(true)} onApply={(t) => { setText(t); textRef.current = t; closePanel(true) }} />}
            {panel?.k === 'translate' && <TranslatePanel employeeId={employeeId} text={panel.text} height={panelH} onClose={() => closePanel(true)} onApply={(t) => { setText(t); textRef.current = t; closePanel(true) }} />}
          </div>
        </div>
      )}
      {/* 앱 네이티브 입력창일 때 카테고리 메뉴 · 멘션 목록(웹이 그 위에) — 입력창과 한 몸이라 덮개가 뜨면 같이 숨는다 */}
      {native && catMenu && !chrome.covered && (
        <div data-glass-keep-focus style={{ position: 'absolute', left: 0, right: 0, bottom: glass.bottom, zIndex: 9 }}>
          <div style={{ position: 'relative' }}>
            <CategoryMenu cat={cat} bottom={8} onClose={() => setCatMenu(false)} onPick={(c) => { setPicked(c); setCatMenu(false) }} onAuto={() => { setPicked(null); setCatMenu(false) }} />
          </div>
        </div>
      )}
      {native && mq !== null && !catMenu && !chrome.covered && (
        <div data-glass-keep-focus style={{ position: 'absolute', left: 0, right: 0, bottom: glass.bottom, zIndex: 9 }}>
          <div style={{ position: 'relative' }}><MentionList members={members.filter((m) => m.id !== employeeId)} memberCount={isMemo ? 1 : members.length} query={mq} bottom={8} onPick={(m) => insertMention(m, true)} /></div>
        </div>
      )}

      <input ref={fileRef} type="file" hidden multiple={!accept.cap} accept={accept.a} {...(accept.cap ? { capture: 'environment' as const } : {})} onChange={(e) => void sendFiles(e.target.files)} />

      {menu && (
        <ContextMenu rect={menu.rect} mine={menu.m.sender_id === employeeId} items={menuItems(menu.m)} myReaction={Object.entries(menu.m.reactions ?? {}).find(([, ids]) => ids.includes(employeeId))?.[0] ?? null}
          onReact={(e) => void react(menu.m, e)} onMoreReact={() => setSheet({ k: 'moreReact', m: menu.m })} onClose={() => setMenu(null)}
          topLimit={headerBottom + 4} bottomLimit={(native ? glass.bottom : bottomH) + 8} />
      )}

      {sheet?.k === 'plus' && <PlusSheet employeeId={employeeId} roomId={roomId} maxTop={headerBottom} onClose={() => closeSheet('plus')} onPick={onPlus} hide={isDm ? DM_PLUS_HIDE : undefined}
        onResend={(atts) => { void (async () => { for (const a of atts) await sendNow(undefined, a, { reply: null }) })() }} />}
      {sheet?.k === 'file' && <FileSheet employeeId={employeeId} roomId={roomId} onClose={() => closeSheet('file')}
        onPickDevice={() => pickFiles('*/*')} onPickAlbum={() => pickFiles('image/*,video/*')} onScan={() => pickFiles('image/*', true)} onResend={(a) => void sendNow(undefined, a, { reply: null })} />}
      {sheet?.k === 'ai' && <AiAnswerSheet employeeId={employeeId} m={sheet.m} toast={toast} onClose={() => closeSheet('ai')} />}
      {sheet?.k === 'summary' && <SummarySheet employeeId={employeeId} roomId={roomId} toast={toast} onClose={() => closeSheet('summary')} onSend={(t) => void sendNow(t, undefined, { reply: null, cat: { value: 'free', picked: true, ai: false } })} />}
      {sheet?.k === 'days' && <DayJumpSheet employeeId={employeeId} roomId={roomId} onClose={() => closeSheet('days')} onPick={(iso, day) => void jumpToDay(iso, day)} />}
      {sheet?.k === 'reactors' && <ReactorsSheet m={sheet.m} members={members} onClose={() => closeSheet('reactors')} />}
      {sheet?.k === 'moreReact' && <MoreReactionSheet onClose={() => closeSheet('moreReact')} onPick={(e) => void react(sheet.m, e)} />}
      {sheet?.k === 'selectCopy' && <SelectCopyPage m={sheet.m} toast={toast} onClose={() => closeSheet('selectCopy')} />}
      {sheet?.k === 'capture' && <CapturePreview dataUrl={sheet.url} toast={toast} onClose={() => closeSheet('capture')} />}
      {sheet?.k === 'bookmarks' && <BookmarksSheet employeeId={employeeId} roomId={roomId} onClose={() => closeSheet('bookmarks')} onJump={(m) => void jumpTo(m.id, m.created_at)} />}
      {sheet?.k === 'unlock' && <UnlockSheet onClose={() => closeSheet('unlock')} onUnlock={() => void setPrefs({ input_locked: false }).then((ok) => ok && toast('입력창 잠금을 풀었어요'))} />}
      {sheet?.k === 'board' && <BoardPanel employeeId={employeeId} canHandoff={handoff} roomId={v2 ? roomId : undefined} initialTab={sheet.tab} onClose={() => closeSheet('board')}
        onOpenFile={openFile} onJump={(m) => void jumpTo(m.id, m.created_at)} />}
      {sheet?.k === 'schedule' && (
        <SchedulePage employeeId={employeeId} roomId={roomId} roomName={title} members={members} edit={sheet.edit} onClose={() => closeSheet('schedule')}
          onOpenList={sheet.edit ? undefined : () => setSheet({ k: 'scheduled' })}
          onDone={(_m, msg) => { toast(msg); setScheduleReload((n) => n + 1); if (sheet.edit) window.setTimeout(() => setSheet({ k: 'scheduled' }), 320) }} />
      )}
      {sheet?.k === 'scheduled' && <ScheduledList employeeId={employeeId} roomId={roomId} reloadKey={scheduleReload} onClose={() => closeSheet('scheduled')} onEdit={(m) => setSheet({ k: 'schedule', edit: m })} />}
      {sheet?.k === 'drawer' && detail && (
        <RoomDrawer employeeId={employeeId} detail={detail} meId={employeeId} canInvite={canInvite} onClose={() => closeSheet('drawer')} onPrefs={setPrefs} onGo={onDrawer}
          onMention={(m) => insertMention(m, false)} dm={dmOn} onDm={dmOn ? onOpenDm : undefined} onDmOpen={goDmRoom}
          onRename={async (name) => {
            const r = await officeCall(employeeId, 'room_update', { room_id: roomId, name })
            if (!r.data?.ok) { toast(r.data?.error ?? '이름을 바꾸지 못했어요'); return false }
            reloadDetail(); onRoomsChanged(); return true
          }}
          onDelete={async () => {
            const r = await officeCall(employeeId, 'room_delete', { room_id: roomId })
            if (!r.data?.ok) { toast(r.data?.error ?? '지우지 못했어요'); return false }
            return true
          }}
          onAutoReply={async (on) => {
            const r = await officeCall(employeeId, 'room_update', { room_id: roomId, auto_reply: on })
            if (!r.data?.ok) { toast(r.data?.error ?? '바꾸지 못했어요'); return false }
            reloadDetail(); return true
          }} />
      )}
      {/* 서랍 '새 채팅' — 1:1 켜짐이면 방 목록과 같은 시트(1:1 명단 + 단체 채팅방 만들기), 아니면 종전 이름 칸 */}
      {sheet?.k === 'newRoom' && newChatDm && onOpenDm && (
        <NewChatSheet members={directory ?? []} meId={employeeId} rooms={rooms} v2={v2} z={170} delay={280} onClose={() => closeSheet('newRoom')}
          onCreate={onCreateRoom} onOpenDm={onOpenDm} onOpen={(id) => { if (id !== roomId) onOpenRoom(id) }} />
      )}
      {sheet?.k === 'newRoom' && plainNewRoom && <NewRoomSheet onClose={() => closeSheet('newRoom')} onCreate={async (name) => {
        const id = await onCreateRoom(name)
        if (id) window.setTimeout(() => onOpenRoom(id), 280)
        return !!id
      }} />}
      {sheet?.k === 'profile' && (
        <ProfileSheet member={sheet.m} onClose={() => closeSheet('profile')}
          onDm={dmOn && onOpenDm ? () => onOpenDm(sheet.m.id) : undefined} onOpen={goDmRoom}
          onMention={() => { const m = sheet.m; window.setTimeout(() => insertMention(m, false), 120) }} />
      )}
      {sheet?.k === 'delete' && (
        <KSheet onClose={() => closeSheet('delete')} z={170}>
          {(close) => (
            <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
              <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>메시지를 지울까요?</div>
              <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.55 }}>{isDm ? '상대방 화면에서도 사라져요.' : '모든 대화상대에게서 사라져요.'}</div>
              <div style={{ margin: '12px 0 0', padding: '10px 12px', borderRadius: 12, background: 'var(--k-card2)', fontSize: 13, color: 'var(--k-t2)', textAlign: 'left', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>
                {sheet.m.sender_name} · {kstTime(sheet.m.created_at)} · {quoteOf(sheet.m)}
              </div>
              <div style={{ display: 'flex', gap: 8, marginTop: 16 }}>
                <button type="button" className="k-press" onClick={close} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: 'var(--k-btn2)', color: 'var(--k-on-btn2)', fontSize: 17, fontWeight: 600 }}>취소</button>
                <button type="button" className="k-press" onClick={() => { const m = sheet.m; close(); void removeMsg(m) }} style={{ flex: 1, height: 56, borderRadius: 17, border: 0, background: '#F04452', color: '#FFFFFF', fontSize: 17, fontWeight: 600 }}>삭제</button>
              </div>
            </div>
          )}
        </KSheet>
      )}
      {viewer && (isVideoAttachment(viewer.attachment)
        // 동영상 보기의 '받기' = 파일 미리보기 화면(공유·저장 · 사파리 열기 — 앱 웹뷰에서도 됨)
        ? <VideoViewer m={viewer} employeeId={employeeId} ownGlass={!!sheet} onClose={() => setViewer(null)} onDownload={() => { const v = viewer; setViewer(null); setPreview(v) }} />
        : <ImageViewer employeeId={employeeId} m={viewer} ownGlass={!!sheet} onClose={() => setViewer(null)} />)}
      {preview && <FilePreview employeeId={employeeId} m={preview} onClose={() => setPreview(null)} />}
      {toastNode}
    </div>,
    document.body,
  )
}

function NewRoomSheet({ onCreate, onClose }: { onCreate: (name: string) => Promise<boolean>; onClose: () => void }) {
  const [name, setName] = useState('')
  const [busy, setBusy] = useState(false)
  return (
    <KSheet title="새 채팅방" onClose={onClose} z={170}>
      {(close) => (
        <div style={{ padding: '8px 20px 20px' }}>
          <div data-native-search-shell style={{ display: 'flex', alignItems: 'center', gap: 8, height: 52, borderRadius: 14, background: 'var(--k-input)', padding: '0 14px' }}>
            <input {...glassField('field', true)} value={name} maxLength={OFFICE_ROOM_NAME_MAX} onChange={(e) => setName(e.target.value)} placeholder="채팅방 이름" aria-label="채팅방 이름"
              style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
            <span style={{ fontSize: 12.5, color: 'var(--k-t4)', letterSpacing: 0 }}>{name.length}/{OFFICE_ROOM_NAME_MAX}</span>
          </div>
          <button type="button" className="k-press" disabled={!name.trim() || busy} onClick={async () => { setBusy(true); const ok = await onCreate(name.trim()); setBusy(false); if (ok) close() }}
            style={{ marginTop: 16, width: '100%', height: 56, borderRadius: 17, border: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', fontSize: 17, fontWeight: 600, opacity: !name.trim() || busy ? 0.4 : 1 }}>
            {busy ? <BusyLabel text="만드는 중" /> : '만들기'}
          </button>
        </div>
      )}
    </KSheet>
  )
}

