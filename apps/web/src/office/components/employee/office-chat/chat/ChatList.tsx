'use client'

/**
 * 사내 채팅 방 목록(카톡 '채팅' 탭 꼴) — 마스터 하단 탭 '채팅'의 첫 화면.
 * 줄 = 방 사진(대화상대 모음) · 이름 + 인원 · 알림 끔 표시 · 마지막 글 두 줄 · 시각 · 안 읽은 수(빨간 알약, 알림 끈 방은 회색).
 * 위 = '채팅' 제목 · 검색 · 새 채팅방. 즐겨찾기 방은 맨 위(서버 정렬). 길게 누르면 즐겨찾기·알림·나가기.
 * 1:1 대화(00390 · 2026-11-23 사장 "사내 채팅 이거 갠톡도 되게끔 해줘", features.dm) — 머리 단추가 '새 채팅'(NewChatSheet: 검색 · 단체 채팅방 만들기 · 1:1 채팅 명단).
 *   1:1 줄 = 상대 아바타 하나 · 이름 = 상대(서버가 보는 사람 기준으로 채움) · 인원 숫자 없음 · 길게 누르면 '1:1 채팅' + 즐겨찾기·알림·나가기. 규칙 한 곳 = room-logic.roomView.
 *   features.dm=false(00390 전)면 종전 그대로('새 채팅방' → 이름만).
 */
import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react'
import { OFFICE_ROOM_NAME_MAX, type OfficeMember, type OfficeRoomSummary } from '@/office/lib/office-chat/contract'
import { dmCandidates, dmPeerIds, listTime, roomView } from '@/office/lib/office-chat/room-logic'
import { ChatStyles, GlassCircle, KAvatar, KSheet, RoomCollage, SheetRow, Spinner, TossIcon, useChatTheme } from './chatKit'
import { MentionBadge } from './MentionChip'
import { BusyLabel } from '../../BusyLabel'
import { MasterGlassHeader } from '../../master-ui/MasterGlassHeader'
import { OFFICE_EMBEDDED_UNDER_CHIPS } from '@/office/freetiful/embed'
import { ChatListAd } from '../../ChatListAd'

export function previewOf(r: OfficeRoomSummary): string {
  if (!r.last) return r.is_memo ? '나에게 보낸 메시지가 여기에 모여요' : r.is_dm ? '1:1 대화를 시작해 보세요' : '아직 대화가 없어요'
  if (r.last.kind === 'image' && !r.last.body) return '사진을 보냈습니다.'
  if (r.last.kind === 'gif' && !r.last.body) return 'GIF를 보냈습니다.'
  if (r.last.kind === 'file' && r.last.video && !r.last.body) return '동영상을 보냈습니다.'
  if (r.last.kind === 'file' && !r.last.body) return '파일을 보냈습니다.'
  return r.last.body
}

export default function ChatList({ rooms, members, meId, meName, notReady, onOpen, onCreate, onPrefs, v2, dm = false, onOpenDm, covered = false, title = '채팅' }: {
  rooms: OfficeRoomSummary[] | null
  members: OfficeMember[]
  meId: string
  meName: string
  notReady: boolean
  v2: boolean
  onOpen: (id: string) => void
  onCreate: (name: string) => Promise<string | null>
  onPrefs: (id: string, p: Record<string, unknown>) => void
  /** 1:1 대화(00390) 적용 — false 면 1:1 입구를 다 숨긴다(종전 그대로) */
  dm?: boolean
  /** 1:1 방 열기(없으면 만들기) → 방 id · 못 열면 null(알림은 부르는 쪽) */
  onOpenDm?: (memberId: string) => Promise<string | null>
  /** 위에 방이 열려 덮여 있음(목록은 밑에 남는다) — 광고 영상 멈춤 */
  covered?: boolean
  /** 머리 제목(프리티풀 이식 261208 — 채팅 탭 칩 '사내 채팅' 아래라 '사내 채팅') */
  title?: string
}) {
  const { cls, dark } = useChatTheme()
  const [q, setQ] = useState('')
  const [searching, setSearching] = useState(false)
  /** 새 채팅 시트 — 누른 순간의 모양으로 고정('dm' = 1:1 + 단체 · 'room' = 이름 칸). 열린 채 features.dm 이 바뀌어도 시트가 바뀌어 끼우지 않게 */
  const [creating, setCreating] = useState<false | 'dm' | 'room'>(false)
  const [menu, setMenu] = useState<OfficeRoomSummary | null>(null)
  const [scrolled, setScrolled] = useState(false)
  const dmOn = dm && !!onOpenDm && v2
  const others = useMemo(() => members.filter((m) => m.id !== meId), [members, meId])
  /** 줄 보기(이름·사진·인원·머리 아래 줄) — 1:1 이면 상대(room-logic.roomView) */
  const viewOf = (r: OfficeRoomSummary) => roomView(r, { meId, meName, groupPeople: others })
  const list = useMemo(() => {
    const t = q.trim().toLowerCase()
    // 1:1 은 상대 이름·로그인으로도 찾는다
    return (rooms ?? []).filter((r) => !t || r.name.toLowerCase().includes(t) || (r.last?.body ?? '').toLowerCase().includes(t)
      || (!!r.is_dm && !!r.dm_peer && ((r.dm_peer.name ?? '').toLowerCase().includes(t) || (r.dm_peer.login ?? '').toLowerCase().includes(t))))
  }, [rooms, q])
  const peopleFor = (r: OfficeRoomSummary) => (r.is_memo ? [{ id: meId, name: meName }] : r.is_dm ? viewOf(r).people : others.length ? others : [{ id: r.id, name: r.name }])

  return (
    // 스크롤 주인 = 아래 방 목록 칸 하나. data-emp-fill = 원라인 iOS 앱 떠 있는 탭바일 때 main 대신 목록 칸 끝을 막대 몫만큼 비운다
    // (앱의 main::after 때문에 main 도 같이 스크롤되던 이중 스크롤 — (employee)/employee-native-nav.css, 2026-11-16)
    <div className={cls} data-pull-refresh-ignore data-emp-fill style={{ height: '100%', display: 'flex', flexDirection: 'column', background: 'var(--k-bg)', position: 'relative', overflow: 'hidden' }}>
      <ChatStyles />
      {/* 앱이면 제목·검색·새 채팅 = 네이티브 유리(웹 머리 자리는 높이만).
          프리티풀은 이 목록이 칩 줄 아래 끼워져 있어(OFFICE_EMBEDDED_UNDER_CHIPS) 앱 머리 유리를 끄고 웹 머리 그대로 —
          검색·새 채팅 GlassCircle 제자리에 InlineGlass 가 네이티브 유리를 얹는다(261208) */}
      <MasterGlassHeader
        enabled={!OFFICE_EMBEDDED_UNDER_CHIPS}
        title={title}
        night={dark}
        trailing={[
          { id: 'oc.list.search', label: '채팅방 검색', icon: 'search', selected: searching },
          { id: 'oc.list.new', label: dmOn ? '새 채팅' : '새 채팅방', icon: 'chat' },
        ]}
        onTap={(tid) => {
          if (tid === 'oc.list.search') { setSearching((v) => !v); setQ('') }
          else if (tid === 'oc.list.new') setCreating(dmOn ? 'dm' : 'room')
        }}
        style={{ flexShrink: 0, height: 60, display: 'flex', alignItems: 'center', gap: 8, padding: '0 16px 0 20px', zIndex: 2,
          boxShadow: scrolled ? '0 1px 0 var(--k-line2)' : 'none', transition: 'box-shadow .2s ease' }}
      >
        <div style={{ flex: 1, fontSize: 22, fontWeight: 700, letterSpacing: '-0.5px' }}>{title}</div>
        <GlassCircle icon="search" label="채팅방 검색" size={40} iconSize={20} on={searching} onClick={() => { setSearching((v) => !v); setQ('') }} />
        <GlassCircle label={dmOn ? '새 채팅' : '새 채팅방'} size={40} onClick={() => setCreating(dmOn ? 'dm' : 'room')}>
          <span style={{ position: 'relative', display: 'flex' }}>
            <TossIcon name="chat" size={20} />
            <span style={{ position: 'absolute', right: -5, top: -5, width: 13, height: 13, borderRadius: 7, background: 'var(--k-bg)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
              <TossIcon name="plus" size={10} />
            </span>
          </span>
        </GlassCircle>
      </MasterGlassHeader>
      {searching && (
        <div className="k-rise" style={{ padding: '2px 16px 10px', flexShrink: 0 }}>
          <div style={{ height: 40, borderRadius: 20, background: 'var(--k-input)', display: 'flex', alignItems: 'center', gap: 8, padding: '0 14px', color: 'var(--k-t3)' }}>
            <TossIcon name="search" size={17} />
            <input autoFocus value={q} onChange={(e) => setQ(e.target.value)} placeholder="채팅방 이름, 메시지 검색" aria-label="채팅방 검색어"
              style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
            {q && <button type="button" aria-label="지우기" onClick={() => setQ('')} style={{ border: 0, background: 'var(--k-t4)', width: 18, height: 18, borderRadius: 9, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--k-bg)', cursor: 'pointer', padding: 0 }}><TossIcon name="close" size={11} /></button>}
          </div>
        </div>
      )}
      <div onScroll={(e) => setScrolled(e.currentTarget.scrollTop > 2)} style={{ flex: 1, minHeight: 0, overflowY: 'auto', overscrollBehavior: 'contain', WebkitOverflowScrolling: 'touch', paddingBottom: 'calc(24px + var(--oneline-native-nav-h, 0px))' }}>
        {/* 제트콜 영상 광고(261206 사장 "모든 채팅리스트에 zcall 광고배너") — 톡방 목록 맨 위 · 검색 중엔 뺀다 */}
        {!notReady && rooms !== null && !q && <ChatListAd paused={covered} />}
        {notReady ? (
          <Empty icon="chat" title="사내 채팅 준비 중이에요" desc="잠시 뒤 다시 열어 주세요." />
        ) : rooms === null ? (
          <ListSkeleton />
        ) : list.length === 0 ? (
          <Empty icon={q ? 'search' : 'chat'} title={q ? '찾는 채팅방이 없어요' : '채팅방이 없어요'} desc={q ? undefined : dmOn ? '오른쪽 위에서 새 채팅을 시작해 보세요' : '오른쪽 위에서 새 채팅방을 만들어 보세요'} />
        ) : list.map((r, i) => (
          <RoomRow key={r.id} r={r} i={i} people={peopleFor(r)} name={r.is_dm ? viewOf(r).title : r.name} onOpen={() => onOpen(r.id)} onMenu={() => setMenu(r)} />
        ))}
      </div>

      {creating === 'dm' && onOpenDm && (
        <NewChatSheet members={members} meId={meId} rooms={rooms} v2={v2} onClose={() => setCreating(false)} onCreate={onCreate} onOpenDm={onOpenDm} onOpen={onOpen} />
      )}
      {creating === 'room' && (
        <KSheet title="새 채팅방" onClose={() => setCreating(false)}>
          {(close) => <CreateRoom v2={v2} count={members.length} onCreate={async (name) => { const id = await onCreate(name); if (id) { close(); window.setTimeout(() => onOpen(id), 260) } }} />}
        </KSheet>
      )}
      {menu && (
        <KSheet onClose={() => setMenu(null)}>
          {(close) => (
            <div style={{ padding: '4px 0 12px' }}>
              <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '4px 20px 14px' }}>
                <RoomCollage people={peopleFor(menu)} size={44} />
                <div style={{ minWidth: 0, flex: 1 }}>
                  <div style={{ fontSize: 16, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{menu.is_dm ? viewOf(menu).title : menu.name}</div>
                  <div style={{ fontSize: 13, color: 'var(--k-t3)', marginTop: 2 }}>{menu.is_memo ? '나만 보는 채팅방' : menu.is_dm ? '1:1 채팅' : `대화상대 ${menu.member_count}명`}</div>
                </div>
              </div>
              {v2 && <SheetRow icon={menu.favorite ? 'star' : 'starLine'} iconColor={menu.favorite ? '#3182F6' : undefined} label={menu.favorite ? '즐겨찾기 해제' : '즐겨찾기 추가'} onClick={() => { onPrefs(menu.id, { favorite: !menu.favorite }); close() }} height={52} />}
              {v2 && <SheetRow icon={menu.muted ? 'bell' : 'alarmOff'} label={menu.muted ? '채팅방 알림 켜기' : '채팅방 알림 끄기'} onClick={() => { onPrefs(menu.id, { muted: !menu.muted }); close() }} height={52} />}
              {v2 && !menu.is_default && <SheetRow icon="exit" iconColor="var(--k-red)" label="채팅방 나가기" danger onClick={() => { onPrefs(menu.id, { left: 'leave' }); close() }} height={52} />}
              {!v2 && <div style={{ padding: '6px 20px 10px', fontSize: 14, color: 'var(--k-t3)' }}>방 설정은 준비 중이에요.</div>}
            </div>
          )}
        </KSheet>
      )}
    </div>
  )
}

function RoomRow({ r, i, people, name, onOpen, onMenu }: { r: OfficeRoomSummary; i: number; people: Array<{ id: string; name: string }>; name: string; onOpen: () => void; onMenu: () => void }) {
  return (
    // 1:1 은 서버가 인원을 잘못 보내도 숫자 없음
    <ChatRoomRow i={i} people={people} name={name} count={!r.is_memo && !r.is_dm && r.member_count > 2 ? r.member_count : null} memo={r.is_memo} favorite={r.favorite} muted={r.muted}
      preview={previewOf(r)} time={r.last ? listTime(r.last.at) : ''} unread={r.unread} badge={<MentionBadge n={r.mention_unread} />} onOpen={onOpen} onMenu={onMenu} />
  )
}

/**
 * 방 목록 한 줄(카톡 '채팅' 탭) — 사내 채팅 RoomRow 와 가게 채팅 목록(직원앱 메시지·일반바 단체방·프리랜서 방 채팅, 261118)이 같이 쓴다.
 * 방 사진(RoomCollage 또는 icon) · 이름 + 인원 · 알림 끔 · 마지막 글 두 줄 · 시각 · 안 읽은 수(빨간 알약, 알림 끈 방은 회색). 길게 누르면 onMenu(있으면).
 */
export function ChatRoomRow({ i, people, icon, name, count, memo = false, pinned = false, favorite = false, muted = false, preview, time, unread, badge, tag, mention = false, onOpen, onMenu }: {
  i: number
  people?: Array<{ id: string; name: string; photo?: string | null }>
  /** people 대신 그리는 방 사진(건물 아이콘 등) */
  icon?: ReactNode
  name: string
  count?: number | null
  memo?: boolean
  /** 상단 고정(톡방 밀기 · 261129) */
  pinned?: boolean
  favorite?: boolean
  muted?: boolean
  preview: string
  time: string
  unread: number
  badge?: ReactNode
  /** 안 읽은 수와 따로 늘 그리는 표(골타 초이스 요청 수 — 261201) */
  tag?: ReactNode
  /** 안 읽은 글 중 나를 @멘션한 글이 있다 — 빨간 수 앞에 '@'('@1' · 261206 PDF 4번). 방 알림을 꺼도 빨강(멘션은 알림 끔과 상관없이 간다) */
  mention?: boolean
  onOpen: () => void
  onMenu?: () => void
}) {
  const press = useRef<number | null>(null)
  const fired = useRef(false)
  const start = () => { fired.current = false; if (!onMenu) return; press.current = window.setTimeout(() => { press.current = null; fired.current = true; onMenu() }, 480) }
  const cancel = () => { if (press.current) { window.clearTimeout(press.current); press.current = null } }
  useEffect(() => () => { if (press.current) window.clearTimeout(press.current) }, [])
  return (
    <button type="button" className="k-row k-rise" onClick={() => { if (!fired.current) onOpen() }}
      onTouchStart={start} onTouchEnd={cancel} onTouchMove={cancel} onTouchCancel={cancel} onContextMenu={(e) => { if (!onMenu) return; e.preventDefault(); onMenu() }}
      style={{ height: 76, padding: '0 20px', gap: 14, animationDelay: `${Math.min(i, 12) * 28}ms`, WebkitUserSelect: 'none', userSelect: 'none', WebkitTouchCallout: 'none' }}>
      {icon ?? <RoomCollage people={people ?? [{ id: name, name }]} size={50} />}
      <span style={{ flex: 1, minWidth: 0, display: 'flex', flexDirection: 'column', gap: 3 }}>
        <span style={{ display: 'flex', alignItems: 'center', gap: 5, minWidth: 0 }}>
          <span style={{ fontSize: 15.5, fontWeight: 700, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', minWidth: 0 }}>{name}</span>
          {count != null && <span style={{ fontSize: 14.5, color: 'var(--k-t3)', flexShrink: 0 }}>{count}</span>}
          {memo && <span style={{ fontSize: 11, fontWeight: 700, color: 'var(--k-t2)', background: 'var(--k-chip)', borderRadius: 6, padding: '2px 5px', flexShrink: 0 }}>나</span>}
          {pinned && <span aria-label="상단 고정" style={{ display: 'flex', color: 'var(--k-t4)', flexShrink: 0 }}><TossIcon name="pushPin" size={13} /></span>}
          {favorite && <span style={{ display: 'flex', color: '#3182F6', flexShrink: 0 }}><TossIcon name="star" size={13} /></span>}
          {muted && <span style={{ display: 'flex', color: 'var(--k-t4)', flexShrink: 0 }}><TossIcon name="alarmOff" size={13} /></span>}
        </span>
        <span style={{ fontSize: 13.5, lineHeight: '18px', color: 'var(--k-t3)', display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden', wordBreak: 'break-all' }}>{preview}</span>
      </span>
      <span style={{ alignSelf: 'stretch', display: 'flex', flexDirection: 'column', alignItems: 'flex-end', justifyContent: 'center', gap: 7, flexShrink: 0, paddingBottom: 2 }}>
        <span style={{ fontSize: 12, color: 'var(--k-t4)', whiteSpace: 'nowrap' }}>{time}</span>
        {unread > 0 || tag ? (
          <span style={{ display: 'flex', alignItems: 'center', gap: 4, minHeight: 20 }}>
            {tag}
            {/* 나를 언급한 안 읽은 글 = '@'(태그) */}
            {unread > 0 && badge}
            {unread > 0 && <span key={unread} className="k-pop" data-unread-mention={mention ? '' : undefined} style={{ minWidth: 20, height: 20, borderRadius: 10, padding: '0 6px', background: muted && !mention ? 'var(--k-t4)' : 'var(--k-red)', color: '#FFFFFF',
              fontSize: 12, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', letterSpacing: 0 }}>{mention ? '@' : ''}{unread > 300 ? '300+' : unread}</span>}
          </span>
        ) : <span style={{ height: 20 }} />}
      </span>
    </button>
  )
}

function CreateRoom({ onCreate, v2, count }: { onCreate: (name: string) => Promise<void>; v2: boolean; count: number }) {
  const [name, setName] = useState('')
  const [busy, setBusy] = useState(false)
  if (!v2) return <div style={{ padding: '10px 24px 28px', fontSize: 15, color: 'var(--k-t3)', lineHeight: 1.6 }}>새 채팅방은 준비 중이에요. 잠시 뒤 다시 열어 주세요.</div>
  return (
    <div style={{ padding: '8px 20px 20px' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, height: 52, borderRadius: 14, background: 'var(--k-input)', padding: '0 14px' }}>
        <input autoFocus value={name} maxLength={OFFICE_ROOM_NAME_MAX} onChange={(e) => setName(e.target.value)} placeholder="채팅방 이름" aria-label="채팅방 이름"
          onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing && name.trim() && !busy) { setBusy(true); void onCreate(name.trim()).finally(() => setBusy(false)) } }}
          style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
        <span style={{ fontSize: 12.5, color: 'var(--k-t4)' }}>{name.length}/{OFFICE_ROOM_NAME_MAX}</span>
      </div>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 12, fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5 }}>
        <TossIcon name="userTwo" size={16} />사내 채팅을 쓰는 {count}명 모두 대화상대예요
      </div>
      <button type="button" className="k-press" disabled={!name.trim() || busy} onClick={() => { setBusy(true); void onCreate(name.trim()).finally(() => setBusy(false)) }}
        style={{ marginTop: 18, width: '100%', height: 52, borderRadius: 14, border: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', fontSize: 16, fontWeight: 700, opacity: !name.trim() || busy ? 0.4 : 1 }}>
        {busy ? <BusyLabel text="만드는 중" /> : '만들기'}
      </button>
    </div>
  )
}

/**
 * 새 채팅 시트(1:1 대화 00390 — 카톡 '새로운 채팅' 꼴) — 방 목록 머리 '새 채팅'과 채팅방 서랍 '새 채팅'이 같이 쓴다.
 * 검색(16px) · [단체 채팅방 만들기](→ 이름 칸 = 종전 CreateRoom) · '1:1 채팅' 명단(나 빼고 · 이미 1:1 있는 사람 = '대화 중').
 * 사람을 누르면 onOpenDm(만들거나 있던 방) → 시트를 닫고 delay 뒤 onOpen(방). 못 열면 시트는 그대로(알림은 onOpenDm 쪽).
 */
export function NewChatSheet({ members, meId, rooms, v2, onClose, onCreate, onOpenDm, onOpen, z, delay = 260 }: {
  /** 사내 채팅을 쓰는 전체 명단(방 목록 응답 members) */
  members: OfficeMember[]
  meId: string
  /** '대화 중' 표지용 — 내 방 목록(없으면 표지 없음) */
  rooms: OfficeRoomSummary[] | null | undefined
  v2: boolean
  onClose: () => void
  onCreate: (name: string) => Promise<string | null>
  onOpenDm: (memberId: string) => Promise<string | null>
  onOpen: (id: string) => void
  z?: number
  /** 시트가 닫히는 움직임 뒤 방 열기까지(목록 260 · 방 안 280 — 종전 새 방 만들기와 같은 값) */
  delay?: number
}) {
  const [step, setStep] = useState<'pick' | 'group'>('pick')
  const [q, setQ] = useState('')
  const [busy, setBusy] = useState<string | null>(null)
  /** 사용자가 시트를 닫기 시작했거나 시트가 없어졌다 — 늦게 온 1:1 답으로 방을 열지 않는다(마운트 때 다시 끈다: 개발 StrictMode 가 효과를 껐다 켠다) */
  const left = useRef(false)
  useEffect(() => { left.current = false; return () => { left.current = true } }, [])
  const talking = useMemo(() => dmPeerIds(rooms), [rooms])
  const list = useMemo(() => dmCandidates(members, meId, q), [members, meId, q])
  const total = useMemo(() => members.filter((m) => m.id !== meId).length, [members, meId])
  return (
    <KSheet title={step === 'group' ? '단체 채팅방 만들기' : '새 채팅'} height={step === 'pick' ? 0.62 : 'auto'} expandable={step === 'pick'} z={z} onClose={onClose} onLeave={() => { left.current = true }}>
      {(close) => step === 'group' ? (
        <div className="k-fade">
          <button type="button" className="k-press" onClick={() => setStep('pick')}
            style={{ display: 'flex', alignItems: 'center', gap: 2, height: 32, margin: '0 0 0 12px', padding: '0 8px', border: 0, borderRadius: 16, background: 'transparent', color: 'var(--k-t2)', fontSize: 13.5, fontWeight: 600 }}>
            <TossIcon name="back" size={16} />1:1 채팅 고르기
          </button>
          <CreateRoom v2={v2} count={members.length} onCreate={async (name) => { const id = await onCreate(name); if (id && !left.current) { close(); window.setTimeout(() => onOpen(id), delay) } }} />
        </div>
      ) : (
        <div style={{ paddingBottom: 16 }}>
          <div style={{ padding: '2px 16px 8px' }}>
            <div style={{ height: 42, borderRadius: 21, background: 'var(--k-input)', display: 'flex', alignItems: 'center', gap: 8, padding: '0 14px', color: 'var(--k-t3)' }}>
              <TossIcon name="search" size={17} />
              <input value={q} onChange={(e) => setQ(e.target.value)} placeholder="이름, 아이디 검색" aria-label="대화상대 검색" enterKeyHint="search"
                style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
              {q && <button type="button" aria-label="지우기" onClick={() => setQ('')} style={{ border: 0, background: 'var(--k-t4)', width: 18, height: 18, borderRadius: 9, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--k-bg)', cursor: 'pointer', padding: 0 }}><TossIcon name="close" size={11} /></button>}
            </div>
          </div>
          {!q && (
            <button type="button" className="k-row k-rise" onClick={() => setStep('group')} disabled={!!busy} style={{ height: 62, padding: '0 20px', gap: 12 }}>
              <span style={{ width: 40, height: 40, borderRadius: 16, background: 'var(--k-card2)', color: 'var(--k-blue)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><TossIcon name="userTwo" size={20} /></span>
              <span style={{ flex: 1, minWidth: 0 }}>
                <span style={{ display: 'block', fontSize: 15, fontWeight: 700 }}>단체 채팅방 만들기</span>
                <span style={{ display: 'block', fontSize: 12.5, color: 'var(--k-t3)', marginTop: 2 }}>사내 채팅을 쓰는 {members.length}명 모두와</span>
              </span>
              <span style={{ display: 'flex', color: 'var(--k-t4)' }}><TossIcon name="arrowRight" size={14} /></span>
            </button>
          )}
          <div style={{ padding: '14px 20px 4px', fontSize: 12.5, fontWeight: 700, color: 'var(--k-t3)' }}>1:1 채팅 <span style={{ letterSpacing: 0 }}>{q ? list.length : total}</span></div>
          {list.length === 0 ? (
            <div style={{ padding: '28px 20px', textAlign: 'center', fontSize: 14, color: 'var(--k-t3)' }}>{q ? '찾는 사람이 없어요' : '함께 대화할 사람이 아직 없어요'}</div>
          ) : list.map((m, i) => {
            const on = talking.has(m.id)
            return (
              <button key={m.id} type="button" className="k-row k-rise" data-office-dm-member={m.id} disabled={!!busy}
                onClick={async () => {
                  if (busy) return
                  setBusy(m.id)
                  const id = await onOpenDm(m.id)
                  if (left.current) return
                  setBusy(null)
                  if (!id) return
                  close()
                  window.setTimeout(() => onOpen(id), delay)
                }}
                style={{ height: 60, padding: '0 20px', gap: 12, animationDelay: `${Math.min(i, 12) * 18}ms`, opacity: busy && busy !== m.id ? 0.5 : 1 }}>
                <KAvatar name={m.name} seed={m.login || m.id} size={40} />
                <span style={{ flex: 1, minWidth: 0 }}>
                  <span style={{ display: 'block', fontSize: 15, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.name || m.login}</span>
                  {m.login && <span style={{ display: 'block', fontSize: 12.5, color: 'var(--k-t3)', marginTop: 2, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', letterSpacing: 0 }}>{m.login}</span>}
                </span>
                {busy === m.id ? <Spinner size={15} /> : on && (
                  <span style={{ flexShrink: 0, height: 22, padding: '0 8px', borderRadius: 6, background: 'var(--k-chip)', color: 'var(--k-t2)', fontSize: 11.5, fontWeight: 600, display: 'flex', alignItems: 'center' }}>대화 중</span>
                )}
              </button>
            )
          })}
        </div>
      )}
    </KSheet>
  )
}

export function ListSkeleton() {
  return (
    <div style={{ padding: '6px 20px' }}>
      {[0, 1, 2, 3].map((i) => (
        <div key={i} style={{ height: 76, display: 'flex', alignItems: 'center', gap: 14 }}>
          <span className="k-skel" style={{ width: 50, height: 50, borderRadius: 19 }} />
          <span style={{ flex: 1 }}>
            <span className="k-skel" style={{ display: 'block', width: `${50 + i * 9}%`, height: 14, borderRadius: 7 }} />
            <span className="k-skel" style={{ display: 'block', width: `${70 - i * 6}%`, height: 12, borderRadius: 6, marginTop: 8 }} />
          </span>
        </div>
      ))}
    </div>
  )
}

export function Empty({ icon, title, desc }: { icon: 'chat' | 'search' | 'picture' | 'file' | 'link' | 'bookmark' | 'clock' | 'key' | 'twinkle' | 'board'; title: string; desc?: string }) {
  return (
    <div className="k-rise" style={{ padding: '72px 24px', textAlign: 'center' }}>
      <div style={{ width: 60, height: 60, borderRadius: 30, margin: '0 auto', background: 'var(--k-card2)', color: 'var(--k-t3)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name={icon} size={26} /></div>
      <div style={{ marginTop: 14, fontSize: 16, fontWeight: 700 }}>{title}</div>
      {desc && <div style={{ marginTop: 6, fontSize: 14, color: 'var(--k-t3)', lineHeight: 1.55, whiteSpace: 'pre-line' }}>{desc}</div>}
    </div>
  )
}

export { KAvatar }
