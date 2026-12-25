'use client'

/**
 * 채팅방 하나의 글 흐름 — 첫 목록(읽음 표시) · 3초 폴(보일 때만, 서버 updated_at 커서) · 이전 글 · 특정 시각까지 이어 받기(검색·날짜 이동) · 낙관 말풍선 합치기.
 * 사내 표는 브라우저 권한이 없어 실시간 구독 대신 폴(1단계와 같다). 남이 보낸 새 글이 오면 바로 'read'(읽음 숫자가 빨리 줄게).
 */
import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import { canMarkRead, noteDeskRead, onDeskActive } from '@/lib/desk/env'
import type { OfficeIssue, OfficeMessageV2 } from '@/office/lib/office-chat/contract'
import type { MentionHit } from '@/office/lib/office-chat/mentions'

/** edited = 가게 채팅(261118)의 '수정됨' 표시 — 사내 채팅은 쓰지 않는다 */
/** photo_grid = 한 번에 보낸 사진 묶음(유앤미 톡 kakao 판 — 한 말풍선 바둑판) · system_marks = 가운데 줄에서 밑줄 칠 이름(초대 줄) */
/** edited·sender_photo·sender_badge = 가게 채팅(261118 — 수정됨 표시 · 명부 사진 · 사장/점장 알약)만 채운다. 사내 채팅은 비어 있어 예전 그대로 */
export type Msg = OfficeMessageV2 & { pending?: boolean; failed?: boolean; deleted?: boolean; updated_at?: string; edited?: boolean; sender_photo?: string | null; sender_badge?: string | null; activity_tag?: '투입'; settlement_share_id?: string; settlement_locked?: boolean; photo_grid?: string[]; system_marks?: readonly string[] }
type ListResp = {
  messages: Msg[]
  issues: OfficeIssue[]
  cursor: string | null
  has_more?: boolean
  room_rev?: string
  features?: { v2: boolean }
  reads?: Record<string, string | null>
  /** after 폴에 밀린 변화가 너무 많다 — 처음부터 다시 받아라 */
  reset?: boolean
  /** before+from 이어 받기가 from 까지 닿았나(false = 상한에 걸림) */
  reached?: boolean
  /** 첫 목록(mark_read) — 읽음으로 바꾸기 전 안 읽은 멘션 글(방 안 '@' 알약) */
  mention_hits?: MentionHit[]
}

export const POLL_MS = 3000
/** 이어 받기(검색·날짜·캘린더 바로가기) 최대 몇 번 — 한 번 1500개 */
export const FROM_ROUNDS = 3
export const keyOf = (m: Pick<Msg, 'client_id' | 'id'>) => m.client_id || m.id

export function mergeMessages(prev: Msg[], incoming: Msg[]): Msg[] {
  const map = new Map(prev.map((m) => [m.id, m]))
  for (const m of incoming) {
    // 낙관 말풍선(같은 client_id)을 서버 것으로 갈아 끼운다(열쇠 = client_id 라 다시 그려지지 않는다).
    // '실패'로 바뀐 것도 — 응답만 늦고 서버엔 들어간 글이면 다음 폴의 진짜가 실패 말풍선을 거둔다(두 번 보이던 것, 리뷰 J)
    if (m.client_id) for (const [k, p] of map) if ((p.pending || p.failed) && k !== m.id && p.client_id === m.client_id) map.delete(k)
    if (m.deleted) map.delete(m.id)
    else map.set(m.id, m)
  }
  return [...map.values()].sort((a, b) => a.created_at.localeCompare(b.created_at) || a.id.localeCompare(b.id))
}

/**
 * after 폴의 아래 경계(oldest) — 안 받은 옛 글이 남아 있을 때(hasMore)만 화면의 가장 옛 글.
 * 다 받은 방(hasMore=false)이면 경계 없음 — 빈 방에서 내가 막 보낸 글이 경계가 되어, 그보다 조금 먼저 쓴 남의 글을 영영 버리던 것(2차 5).
 * hasMore 일 땐 가장 옛 글이 목록 쪽(60개+ 전) 글이라 막 보낸 글이 그보다 옛일 수 없다.
 */
export function pollFloor(list: Msg[], hasMore: boolean): string | undefined {
  if (!hasMore) return undefined
  return list.find((m) => !m.pending && !m.failed)?.created_at
}

/** 이어 받기 결과 — ok 닿음 · far 상한(3번)까지 못 닿음 · error 네트워크·DB · stale 더 새 바로가기가 대신함 */
export type LoadFromResult = 'ok' | 'far' | 'error' | 'stale'

export function useRoomFeed(employeeId: string, roomId: string, opts: { onFresh?: (list: Msg[]) => void } = {}) {
  const [messages, setMessages] = useState<Msg[]>([])
  const [issues, setIssues] = useState<Map<string, OfficeIssue>>(new Map())
  const [reads, setReads] = useState<Record<string, string | null>>({})
  /** 방을 열 때 서버가 준 안 읽은 멘션 — reset 으로 첫 목록을 다시 받아도(이미 읽음이라 빈 값) 처음 것을 지키려고 합친다 */
  const [mentionHits, setMentionHits] = useState<MentionHit[]>([])
  const [loaded, setLoaded] = useState(false)
  const [notReady, setNotReady] = useState(false)
  const [gone, setGone] = useState(false)
  const [authError, setAuthError] = useState(false)
  const [hasMore, setHasMoreState] = useState(false)
  /** 폴 경계(pollFloor)용 — 상태와 늘 같이 바꾼다 */
  const hasMoreRef = useRef(false)
  const setHasMore = useCallback((v: boolean) => { hasMoreRef.current = v; setHasMoreState(v) }, [])
  const [v2, setV2] = useState(true)
  const [rev, setRev] = useState('')
  const cursor = useRef<string | null>(null)
  /** 목록을 통째로 바꾼 횟수(첫 목록·reset) — 그 전에 떠난 이전 글·이어 받기 응답은 버린다(옛 머리 아래 글을 새 창에 붙이면 사이가 영영 빈다, 3차 5) */
  const epoch = useRef(0)
  /**
   * 이전 글·이어 받기 페이지를 받은 시각(서버가 SELECT 전에 잡은 now)과 그 페이지 맨 앞 글 — 다음 폴이 그 시각부터 다시 읽어,
   * 받는 동안(합치기 전 폴은 옛 경계로 그 글들을 뺐다) 달린 공감·AI 변화를 잡는다(3차 6). 그 페이지까지 덮는 경계로 한 번 읽으면 지운다.
   */
  const rewind = useRef<{ at: string; floor: string; ids: Set<string> } | null>(null)
  const noteRewind = useCallback((at: string | null | undefined, list: Msg[]) => {
    if (!at || !list.length) return
    const floor = list[0].created_at
    const cur = rewind.current
    const ids = new Set(list.map((m) => m.id))
    if (!cur) { rewind.current = { at, floor, ids }; return }
    rewind.current = { at: at < cur.at ? at : cur.at, floor: floor < cur.floor ? floor : cur.floor, ids }
  }, [])
  const polling = useRef(false)
  /** PC 프로그램만: 창이 뒤에 있는 동안 온 글 = 아직 안 읽음 → 창이 앞으로 나오면 그때 읽음(보통 웹·앱은 canMarkRead 가 늘 참이라 안 쓴다) */
  const unreadHeld = useRef(false)
  /** 처음 불러온 글·이전 글 = 등장 모션 없음(새로 온 것만 bubbleGrow) */
  const staticKeys = useRef<Set<string>>(new Set())
  const onFresh = useRef(opts.onFresh)
  useEffect(() => { onFresh.current = opts.onFresh })
  const msgsRef = useRef<Msg[]>([])
  useEffect(() => { msgsRef.current = messages }, [messages])

  const applyIssues = useCallback((list: OfficeIssue[] | undefined) => {
    if (!list?.length) return
    setIssues((prev) => {
      const next = new Map(prev)
      for (const i of list) next.set(i.message_id, i)
      return next
    })
  }, [])

  const poll = useCallback(async (first = false) => {
    if (polling.current) return
    polling.current = true
    try {
      let restart = first
      // 두 바퀴까지 — 서버가 reset(밀린 변화 넘침)을 주면 커서를 비우고 첫 목록으로 한 번 더(리뷰 L)
      for (let round = 0; round < 2; round++) {
        // 첫 목록이 한 번도 성공 못 했으면(커서 없음) 몇 번째 폴이든 '첫 목록'으로 — 이전 글(hasMore)이 영영 안 열리던 것(리뷰 P)
        const initial = restart || !cursor.current
        const params: Record<string, unknown> = { room_id: roomId }
        const rw = initial ? null : rewind.current
        let rwCovered = false
        if (initial) { if (canMarkRead()) params.mark_read = true; else unreadHeld.current = true }
        else {
          params.after = rw && rw.at < cursor.current! ? rw.at : cursor.current
          // reset 을 알아듣는다고 알린다(옛 화면은 이 표시가 없어 서버가 종전대로 앞 200개를 준다)
          params.can_reset = true
          // 화면이 가진 가장 옛 글 — 그보다 옛 글의 공감·다시 분석은 받지 않는다(리뷰 F). 다 받은 방이면 보내지 않는다(2차 5)
          const oldest = pollFloor(msgsRef.current, hasMoreRef.current)
          if (oldest) params.oldest = oldest
          rwCovered = !!rw && (!oldest || oldest <= rw.floor || msgsRef.current.some((m) => rw.ids.has(m.id)))
        }
        const r = await officeCall<ListResp>(employeeId, 'list', params)
        if (r.data?.code === 'NOT_READY') { setNotReady(true); setLoaded(true); return }
        if (r.status === 404 || r.data?.code === 'NO_ROOM') { setGone(true); setLoaded(true); return }
        if (r.status === 401) { setAuthError(true); return }
        if (!r.data?.ok) return
        if (params.mark_read) noteDeskRead(roomId)
        const d = r.data
        if (d.reset) { cursor.current = null; rewind.current = null; restart = true; continue }
        if (d.cursor) cursor.current = d.cursor
        if (initial) rewind.current = null
        // 되감아 읽은 폴의 경계가 그 페이지까지 덮었으면 되감기 끝(경계가 아직 옛 머리면 다음 폴이 한 번 더)
        else if (rw && rewind.current === rw && rwCovered) rewind.current = null
        if (d.features) setV2(!!d.features.v2)
        if (d.room_rev) setRev(d.room_rev)
        if (d.reads) setReads(d.reads)
        if (initial && d.mention_hits?.length) { const add = d.mention_hits; setMentionHits((prev) => [...prev, ...add.filter((h) => !prev.some((p) => p.id === h.id))]) }
        let incoming = d.messages ?? []
        if (initial) {
          epoch.current++
          setHasMore(!!d.has_more)
          for (const m of incoming) staticKeys.current.add(keyOf(m))
        } else {
          const cur = msgsRef.current
          const known = new Set(cur.map(keyOf))
          const oldest = pollFloor(cur, hasMoreRef.current)
          // 가진 범위 밖(더 옛) 글이 바뀌어 왔으면 버린다 — '새 글'로 맨 위에 끼어 이전 글 사이에 구멍을 내던 것(리뷰 F). 이전 글을 받을 때 최신 상태로 온다
          if (oldest) incoming = incoming.filter((m) => known.has(keyOf(m)) || m.created_at >= oldest)
          const fresh = incoming.filter((m) => !m.deleted && !known.has(keyOf(m)) && m.sender_id !== employeeId)
          if (fresh.length) {
            onFresh.current?.(fresh)
            if (canMarkRead()) {
              if (document.visibilityState === 'visible') void officeCall(employeeId, 'read', { room_id: roomId }, 6000).then(() => noteDeskRead(roomId))
              setReads((prev) => ({ ...prev, [employeeId]: new Date().toISOString() }))
            } else unreadHeld.current = true
          }
        }
        setMessages((prev) => mergeMessages(initial ? prev.filter((m) => m.pending || m.failed) : prev, incoming))
        applyIssues(d.issues)
        setLoaded(true)
        return
      }
    } finally {
      polling.current = false
    }
  }, [employeeId, roomId, applyIssues, setHasMore])

  useEffect(() => {
    void poll(true)
    const t = window.setInterval(() => { if (document.visibilityState === 'visible') void poll() }, POLL_MS)
    const onShow = () => { if (document.visibilityState === 'visible') void poll() }
    document.addEventListener('visibilitychange', onShow)
    return () => { window.clearInterval(t); document.removeEventListener('visibilitychange', onShow) }
  }, [poll])

  // PC 프로그램만: 창이 앞으로 나오면 밀린 글을 읽음으로
  useEffect(() => onDeskActive(() => {
    void poll()
    if (!unreadHeld.current) return
    unreadHeld.current = false
    void officeCall(employeeId, 'read', { room_id: roomId }, 6000).then(() => noteDeskRead(roomId))
    setReads((prev) => ({ ...prev, [employeeId]: new Date().toISOString() }))
  }), [poll, employeeId, roomId])

  /** 이전 글 60개 */
  const loadOlder = useCallback(async (): Promise<boolean> => {
    const e = epoch.current
    const first = msgsRef.current.find((m) => !m.pending && !m.failed)
    if (!first) return false
    const r = await officeCall<ListResp>(employeeId, 'list', { room_id: roomId, before: first.created_at })
    if (!r.data?.ok) return false
    // 받는 동안 목록이 통째로 바뀌었으면(reset) 버린다
    if (e !== epoch.current) return false
    for (const m of r.data.messages) staticKeys.current.add(keyOf(m))
    // 서버가 경계를 1ms 겹쳐 읽어(4차) 머리가 한 번 더 온다 — 새 글이 하나도 없으면 더 받을 게 없다(같은 ms 글이 60개 넘을 때 같은 페이지를 되풀이하지 않게)
    const have = new Set(msgsRef.current.map((m) => m.id))
    setHasMore(r.data.messages.length >= 60 && r.data.messages.some((m) => !have.has(m.id)))
    const anchor = first.id
    setMessages((prev) => (prev.some((m) => m.id === anchor) ? mergeMessages(prev, r.data!.messages) : prev))
    applyIssues(r.data.issues)
    noteRewind(r.data.cursor, r.data.messages)
    return true
  }, [employeeId, roomId, applyIssues, setHasMore, noteRewind])

  /**
   * 그 시각(포함)부터 지금 가진 가장 옛 글까지 이어 받기 — 검색 결과·날짜로 이동·캘린더 바로가기(?m=).
   * 한 번 1500개 상한이라 그보다 멀면 서버가 reached:false — 받은 것의 가장 옛 글부터 FROM_ROUNDS 번까지 더 받고, 그래도 못 닿으면 false(리뷰 E: 조용히 아무 일도 안 일어나던 것).
   */
  const loadFrom = useCallback(async (atIso: string, isCurrent: () => boolean = () => true): Promise<LoadFromResult> => {
    const e = epoch.current
    const first = msgsRef.current.find((m) => !m.pending && !m.failed)
    if (first && first.created_at <= atIso) return 'ok'
    let before = first ? first.created_at : new Date(Date.now() + 60_000).toISOString()
    let anchor: string | null = first ? first.id : null
    const from = new Date(new Date(atIso).getTime() - 1000).toISOString()
    for (let round = 0; round < FROM_ROUNDS; round++) {
      const r = await officeCall<ListResp>(employeeId, 'list', { room_id: roomId, before, from }, 20_000)
      // 더 새 바로가기가 대신했으면 1500개씩 더 받지 않는다(2차 10)
      if (!isCurrent()) return 'stale'
      // 오프라인·시간 초과·DB 흔들림은 '너무 오래전'과 다르게 알린다(2차 20)
      if (!r.data?.ok) return 'error'
      // 받는 동안 목록이 통째로 바뀌었으면(reset) 버린다 — 다시 해 달라고 알린다(3차 5)
      if (e !== epoch.current) return 'error'
      const list = r.data.messages ?? []
      for (const m of list) staticKeys.current.add(keyOf(m))
      const a = anchor
      setMessages((prev) => (!a || prev.some((m) => m.id === a) ? mergeMessages(prev, list) : prev))
      applyIssues(r.data.issues)
      noteRewind(r.data.cursor, list)
      if (r.data.reached !== false || !list.length) return 'ok'
      before = list[0].created_at
      anchor = list[0].id
    }
    setHasMore(true)
    return 'far'
  }, [employeeId, roomId, applyIssues, setHasMore, noteRewind])

  const merge = useCallback((list: Msg[]) => setMessages((prev) => mergeMessages(prev, list)), [])
  /**
   * 보낸 결과 끼우기 — 다시 보내기가 서버의 옛 글(duplicate)을 돌려줬는데 그게 화면 범위보다 옛이면 끼우지 않고 낙관·실패 말풍선만 거둔다.
   * 끼우면 이전 글 받기·이어 받기의 기준이 그 옛 글이 되어 사이 글을 영영 못 받았다(2차 13). 옛 글은 이전 글 받기 때 제자리로 온다.
   */
  const mergeSent = useCallback((m: Msg) => setMessages((prev) => {
    const first = prev.find((x) => !x.pending && !x.failed)
    if (first && hasMoreRef.current && m.created_at < first.created_at) {
      return prev.filter((x) => !((x.pending || x.failed) && x.client_id && x.client_id === m.client_id))
    }
    return mergeMessages(prev, [m])
  }), [])
  const addLocal = useCallback((m: Msg) => setMessages((prev) => [...prev, m]), [])
  const dropLocal = useCallback((id: string) => setMessages((prev) => prev.filter((x) => x.id !== id)), [])
  const patch = useCallback((id: string, fn: (m: Msg) => Msg) => setMessages((prev) => prev.map((x) => (x.id === id ? fn(x) : x))), [])

  // 한 벌로 묶어 둔다 — 그릴 때마다 새 객체면 feed 를 deps 로 쓰는 콜백(jumpTo 등)이 매번 바뀌어 효과가 되돌았다(리뷰 I·R)
  return useMemo(() => ({
    messages, issues, reads, loaded, notReady, gone, authError, hasMore, v2, rev, staticKeys, mentionHits,
    poll, loadOlder, loadFrom, merge, mergeSent, addLocal, dropLocal, patch, setReads,
  }), [messages, issues, reads, loaded, notReady, gone, authError, hasMore, v2, rev, mentionHits, poll, loadOlder, loadFrom, merge, mergeSent, addLocal, dropLocal, patch])
}
