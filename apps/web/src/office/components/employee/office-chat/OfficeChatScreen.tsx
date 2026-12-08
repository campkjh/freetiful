'use client'

/**
 * 원라인 사내 채팅 (00368 · 2026-11-16 카톡형 2단계 00369) — 마스터 하단 탭 '채팅'.
 * 첫 화면 = 방 목록(ChatList, 카톡 '채팅' 탭 꼴) · 방을 누르면 그 위로 채팅방(ChatRoom — body 포털 · 네비 숨김)이 오른쪽에서 밀려 들어온다.
 * 주소 ?room=<id> 로 바로 열 수 있다(replaceState — 새로고침해도 그 방). 방 목록은 5초마다(보일 때만) 다시 읽어 안 읽은 수·머리 ‹ N 을 맞춘다.
 * 사장 디자인 = iOS 26 카톡 녹화(나이트) · 라이트 = 흰 무대 + 옅은 회색 말풍선 · 테마는 마스터 라이트/나이트 설정.
 * 00369 미적용이면 서버가 features.v2=false → 기본 방 하나 + 1단계 기능만(공감·답장·예약·새 방 숨김).
 * 1:1 대화(00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘") — features.dm 이면 입구(목록 '새 채팅' · 서랍 대화상대 · 말풍선 아바타)를 연다.
 *   openDm = dm_open{member_id}(같은 두 사람 = 늘 같은 방) → 방 목록 다시 → 방 id(여는 건 부르는 쪽 — 시트가 닫히는 움직임 뒤).
 *   새 1:1 이 아직 목록에 없는 동안은 상대로 만든 임시 요약을 방 머리에 준다(이름이 '채팅'으로 깜빡이지 않게). 오류는 화면 알림(useKToast)만.
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeFeatures, OfficeMember, OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import type { EmployeeSession } from '@/office/lib/employee/session'
import { hasStaffPerm } from '@/office/lib/platform/staff-perms'
import { useStaffPerms } from '@/office/lib/platform/use-staff-perms'
import ChatList from './chat/ChatList'
import ChatRoom from './chat/ChatRoom'
import { useKToast } from './chat/chatKit'
import { useChatSurface } from '@/office/components/employee/ChatSurface'

type RoomsResp = { rooms: OfficeRoomSummary[]; members: OfficeMember[]; features?: OfficeFeatures }

/** dm_open 오류 → 화면 알림 글(서버 글이 있으면 그걸로) */
function dmOpenError(code: string | undefined, error: string | undefined): string {
  if (code === 'SELF') return '나와는 1:1 채팅을 할 수 없어요'
  if (code === 'NO_MEMBER') return '사내 채팅을 쓰지 않는 계정이에요'
  if (code === 'NOT_READY_DM') return '1:1 채팅은 준비 중이에요'
  return error || '1:1 채팅방을 열지 못했어요'
}
const ROOMS_POLL_MS = 5000

function readRoomParam(): string | null {
  if (typeof window === 'undefined') return null
  const v = new URLSearchParams(window.location.search).get('room')
  return v && /^[0-9a-f-]{36}$/i.test(v) ? v : null
}
function readMessageParam(): string | null {
  if (typeof window === 'undefined') return null
  const v = new URLSearchParams(window.location.search).get('m')
  return v && /^[0-9a-f-]{36}$/i.test(v) ? v : null
}
function writeRoomParam(id: string | null) {
  try {
    const u = new URL(window.location.href)
    if (id) u.searchParams.set('room', id)
    else u.searchParams.delete('room')
    u.searchParams.delete('m')
    window.history.replaceState(window.history.state, '', `${u.pathname}${u.search}${u.hash}`)
  } catch { /* 주소만 못 바꿈 */ }
}

export default function OfficeChatScreen({ session, listTitle }: { session: EmployeeSession; listTitle?: string }) {
  useChatSurface()
  const employeeId = session.employee_id
  const perms = useStaffPerms(session)
  const canInvite = hasStaffPerm(perms, 'manage_staff')
  // 이 화면은 세션을 읽은 뒤(브라우저)에만 그려진다 — 주소의 방을 첫 값으로
  const [roomId, setRoomId] = useState<string | null>(readRoomParam)
  const [rooms, setRooms] = useState<OfficeRoomSummary[] | null>(null)
  const [members, setMembers] = useState<OfficeMember[]>([])
  const [v2, setV2] = useState(true)
  /** 1:1 대화(00390) 적용 — 서버 features.dm(옛 서버·00390 전 = 없음/false → 입구 숨김) */
  const [dm, setDm] = useState(false)
  /** 방금 연 1:1 — 목록에 아직 없을 때 방 머리에 줄 임시 요약(상대 이름·인원 2) */
  const [pendingDm, setPendingDm] = useState<OfficeRoomSummary | null>(null)
  /** 1:1 열기 차례 번호 — 마지막 요청만 결과를 쓴다(openDm) */
  const dmSeq = useRef(0)
  const [toastNode, toast] = useKToast()
  const [notReady, setNotReady] = useState(false)
  const [tick, setTick] = useState(0)
  const refresh = useCallback(() => setTick((n) => n + 1), [])
  // 캘린더 '채팅에서 보기'(?m=<글 id>) — 그 글의 방을 찾아 열고 그 글로 간다
  const [jump, setJump] = useState<{ id: string; at: string | null } | null>(null)
  /** 글 찾기 답을 아직 기다린다 — 그사이 사용자가 방을 열거나 닫으면 늦은 답은 버린다(2차 12) */
  const locatePending = useRef(false)
  useEffect(() => {
    const mid = readMessageParam()
    if (!mid) return
    let alive = true
    locatePending.current = true
    void officeCall<{ room_id: string; at: string | null }>(employeeId, 'locate', { id: mid }).then((r) => {
      if (!alive || !locatePending.current) return
      locatePending.current = false
      if (!r.data?.ok) { writeRoomParam(readRoomParam()); return }
      setJump({ id: mid, at: r.data.at })
      setRoomId(r.data.room_id)
      writeRoomParam(r.data.room_id)
    })
    return () => { alive = false }
  }, [employeeId])

  useEffect(() => {
    let alive = true
    const load = async () => {
      const r = await officeCall<RoomsResp>(employeeId, 'rooms')
      if (!alive) return
      if (r.data?.code === 'NOT_READY') { setNotReady(true); setRooms([]); return }
      if (!r.data?.ok) { setRooms((cur) => cur ?? []); return }
      setNotReady(false)
      setRooms(r.data.rooms)
      setMembers(r.data.members ?? [])
      setV2(r.data.features?.v2 !== false)
      setDm(r.data.features?.dm === true)
    }
    void load()
    const t = window.setInterval(() => { if (document.visibilityState === 'visible') void load() }, ROOMS_POLL_MS)
    const onShow = () => { if (document.visibilityState === 'visible') void load() }
    document.addEventListener('visibilitychange', onShow)
    return () => { alive = false; window.clearInterval(t); document.removeEventListener('visibilitychange', onShow) }
  }, [employeeId, tick])

  const open = (id: string) => { locatePending.current = false; setJump(null); setRoomId(id); writeRoomParam(id) }
  const close = () => { locatePending.current = false; setJump(null); setRoomId(null); writeRoomParam(null); refresh() }
  const create = async (name: string): Promise<string | null> => {
    const r = await officeCall<{ room_id: string }>(employeeId, 'room_create', { name })
    if (!r.data?.ok) return null
    refresh()
    return r.data.room_id
  }
  /** 1:1 열기 — 만들거나 있던 방 id(못 열면 알림 + null). 방 열기는 부르는 쪽이(시트가 닫히는 움직임 뒤 · 그새 시트를 닫았으면 안 연다).
   *  **마지막 누름만 산다**: A 를 누르고(느린 연결) 시트를 닫은 뒤 B 를 누르면 A 의 늦은 답은 버린다(null · 알림 없음) — 엉뚱한 사람 방으로 끌려가지 않게.
   *  같은 시트 안 겹 누름은 시트가 busy 로 막는다(서버 dm_open 도 같은 두 사람이면 같은 방). */
  const openDm = async (memberId: string): Promise<string | null> => {
    const seq = ++dmSeq.current
    const r = await officeCall<{ room_id: string; created: boolean }>(employeeId, 'dm_open', { member_id: memberId })
    if (seq !== dmSeq.current) return null
    if (!r.data?.ok || !r.data.room_id) {
      // 00390 전 서버 — 입구를 거둔다(다음 목록 읽기도 dm=false)
      if (r.data?.code === 'NOT_READY_DM') setDm(false)
      toast(r.status === 0 ? '연결이 불안정해요 — 잠시 뒤 다시 해 주세요' : dmOpenError(r.data?.code, r.data?.error))
      return null
    }
    const peer = members.find((m) => m.id === memberId) ?? null
    if (peer) {
      setPendingDm({
        id: r.data.room_id, name: peer.name, is_default: false, is_memo: false, is_dm: true, dm_peer: peer, member_count: 2,
        last: null, unread: 0, favorite: false, muted: false, created_at: new Date().toISOString(), created_by_name: null, rev: '',
      })
    }
    refresh()
    return r.data.room_id
  }
  const prefs = (id: string, p: Record<string, unknown>) => {
    // 목록에서 바로 바꾼 것처럼(즐겨찾기·알림·나가기) — 서버 답이 오면 다시 읽는다
    setRooms((list) => {
      if (!list) return list
      if (p.left) return list.filter((r) => r.id !== id)
      return list.map((r) => (r.id === id ? { ...r, ...(typeof p.favorite === 'boolean' ? { favorite: p.favorite } : {}), ...(typeof p.muted === 'boolean' ? { muted: p.muted } : {}) } : r))
    })
    void officeCall(employeeId, 'prefs', { room_id: id, ...p }).then(refresh)
  }
  const otherUnread = (rooms ?? []).filter((r) => r.id !== roomId && !r.muted).reduce((a, r) => a + r.unread, 0)

  return (
    <>
      <ChatList rooms={rooms} members={members} meId={employeeId} meName={session.nickname ?? ''} notReady={notReady} v2={v2}
        onOpen={open} onCreate={create} onPrefs={prefs} dm={dm} onOpenDm={openDm} covered={!!roomId} title={listTitle} />
      {roomId && (
        <ChatRoom key={roomId} session={session} roomId={roomId} initial={rooms?.find((r) => r.id === roomId) ?? (pendingDm?.id === roomId ? pendingDm : null)} jump={jump} otherUnread={otherUnread} canInvite={canInvite}
          onClose={close} onOpenRoom={open} onRoomsChanged={refresh} onCreateRoom={create}
          dm={dm} onOpenDm={openDm} directory={members} rooms={rooms} />
      )}
      {toastNode}
    </>
  )
}
