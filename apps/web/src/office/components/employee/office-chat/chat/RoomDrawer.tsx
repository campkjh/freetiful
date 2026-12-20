'use client'

/**
 * 채팅방 서랍(카톡 녹화 f0008~f0023) — 오른쪽에서 밀려 들어오는 판. 머리 = ‹ · [알림 끄기 · 즐겨찾기 · 설정] · 가운데 방 사진 모음 + 방 이름(2줄 굵게).
 * 카드(#1D1D1D r14): ① 사진/동영상(가로 썸네일) · 파일 · 링크 · 일정  ② 게시판 · 공지 / 이슈(카톡 '투표') · 계정정보(카톡 '통화')
 *   ③ AI 정리 beta(카톡 '챗봇 beta')  ④ 대화상대 N · + 초대하기(사내 계정 관리 권한 = StaffAdmin) · 사람 줄(나 표시 · 멘션 단추)
 *   ⑤ 새 채팅방 만들기 · 채팅방 나가기  + 'N월 N일에 대화를 시작했어요 · X님이 만든 채팅방이에요.'
 * 설정(f0024~f0029) = 방 줄(사진 + 이름 + [편집]) · 채팅방 설정(배경화면 · 알림음 · 입력창 잠금) · 채팅방 데이터(크기 · 내보내기) · [채팅방 나가기] 빨강 · [초대 거부 및 나가기].
 * 방 이름 아래 밑줄 탭(261119 사장) = [엘리먼트](위 카드들 · 기본) | [노션](프리티풀 261208: 회사 판 — ../board/OfficeBoard · 할 일(이사별 요청·진행중·완료)·회사 현황·타임라인 · 원라인 QA 보드 대신).
 *   노션 탭이면 아래 떠 있는 유리 단추(가운데 'AI로 정리' · 오른쪽 +)를 앱이 네이티브로 그린다(KPage floating) · 웹은 판이 같은 모양으로. 판 시트가 뜨면 단추를 거두고 머리를 어둡게.
 * 1:1 대화(00390 · 2026-11-23 사장 "갠톡도 되게끔") — 머리 = 상대 아바타·이름·로그인 · 초대·이름 바꾸기·초대 거부·모두에게서 지우기·자동응답·이슈/계정정보 줄 없음 ·
 *   아래 글 '{상대}님과의 1:1 채팅이에요.' · 나가기는 그대로(새 글이 오면 다시 보임). 단체방(features.dm)이면 대화상대 줄을 눌러 프로필 → [1:1 채팅].
 */
import { useEffect, useState } from 'react'
import dynamic from 'next/dynamic'
import { fileSizeLabel, kstTime, officeCall, saveTextFile } from '@/office/lib/office-chat/client'
import { OFFICE_ROOM_NAME_MAX, OFFICE_WALLPAPERS, type OfficeMember, type OfficeRoomDetail, type OfficeRoomPrefs } from '@/office/lib/office-chat/contract'
import { bytesLabel, monthDay, roomView } from '@/office/lib/office-chat/room-logic'
import type { Msg } from './useRoomFeed'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { ImageViewer } from './Sheets'
import { isVideoAttachment } from '@/office/lib/office-chat/video'
import { VideoThumb, VideoViewer } from './VideoBubble'
import { FileBadge } from './FileBadge'
import { FilePreview } from './filePreviewLazy'
import { KAvatar, KPage, KSheet, KToggle, RoomCollage, Spinner, TossIcon, useChatTheme, useKToast, type TossIconName } from './chatKit'
import { glassField } from './ChatSearchField'
import { ProfileSheet } from './ProfileSheet'
import { OfficeBoard } from '../board/OfficeBoard'

const StaffAdmin = dynamic(() => import('@/office/app/(employee)/employee/mypage/_components/StaffAdmin'), { ssr: false })

const noGlassEvent = () => {}
/** 초대(사내 계정 관리) 판 — 화면 전체라 네이티브 유리를 숨긴다(밑의 방 머리 '뒤로'가 눌려 방을 나가던 것, 리뷰 K) */
function InviteOverlay({ employeeId, onClose }: { employeeId: string; onClose: () => void }) {
  const { dark } = useChatTheme()
  useNativeGlass({ dark, hidden: true }, noGlassEvent)
  return <div style={{ position: 'fixed', inset: 0, zIndex: 180 }}><StaffAdmin employeeId={employeeId} onClose={onClose} /></div>
}

/** 배경 색(서버는 id 만) — 나이트 · 라이트 */
export const WALLPAPER_COLOR: Record<string, [string, string]> = {
  default: ['#0B0F15', '#FFFFFF'],
  slate: ['#1B2430', '#E9EEF4'],
  forest: ['#14231B', '#E6F1EA'],
  plum: ['#241A2A', '#F1E9F4'],
  sand: ['#2A2419', '#F6F0E4'],
  ocean: ['#10222E', '#E4F0F6'],
}
const WALL_LABEL: Record<string, string> = { default: '기본', slate: '슬레이트', forest: '숲', plum: '자두', sand: '모래', ocean: '바다' }
export const wallpaperOf = (id: string | null | undefined, dark: boolean) => (WALLPAPER_COLOR[id ?? 'default'] ?? WALLPAPER_COLOR.default)[dark ? 0 : 1]

export type DrawerGo = 'board' | 'notice' | 'issues' | 'account' | 'summary' | 'calendar' | 'newRoom' | 'left'

function Card({ children, style }: { children: React.ReactNode; style?: React.CSSProperties }) {
  return <div className="k-card k-rise" style={{ margin: '0 12px 10px', ...style }}>{children}</div>
}
function Line({ icon, color, label, sub, onClick, right, danger }: { icon?: TossIconName; color?: string; label: React.ReactNode; sub?: React.ReactNode; onClick?: () => void; right?: React.ReactNode; danger?: boolean }) {
  return (
    <button type="button" className="k-row" onClick={onClick} style={{ height: 43, gap: 8, padding: '0 14px' }}>
      {icon && <span style={{ display: 'flex', color: color ?? 'var(--k-t2)' }}><TossIcon name={icon} size={20} /></span>}
      <span style={{ flex: 1, minWidth: 0, fontSize: 15, fontWeight: 500, color: danger ? 'var(--k-red2-ink)' : 'var(--k-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', textAlign: 'left' }}>{label}</span>
      {sub && <span style={{ fontSize: 13, color: 'var(--k-t3)', letterSpacing: 0 }}>{sub}</span>}
      {right}
    </button>
  )
}

export function RoomDrawer({ employeeId, detail, meId, canInvite, onClose, onPrefs, onGo, onMention, onRename, onDelete, onAutoReply, dm = false, onDm, onDmOpen }: {
  employeeId: string
  detail: OfficeRoomDetail
  meId: string
  canInvite: boolean
  onClose: () => void
  onPrefs: (p: Partial<OfficeRoomPrefs> & { left?: 'leave' | 'reject' }) => Promise<boolean>
  onGo: (k: DrawerGo) => void
  onMention: (m: OfficeMember) => void
  onRename: (name: string) => Promise<boolean>
  onDelete: () => Promise<boolean>
  /** 00372 자동응답 켜고 끄기(사장 계정 — detail.can_auto_reply 일 때만 줄이 보인다) */
  onAutoReply?: (on: boolean) => Promise<boolean>
  /** 1:1 대화(00390) 적용 — 새 채팅 줄 이름 · 단체방 대화상대 줄 누름(프로필) */
  dm?: boolean
  /** 1:1 방 id 받기(null = 못 열었다 · 알림은 부르는 쪽) · 없으면 대화상대 줄은 종전 그대로 */
  onDm?: (memberId: string) => Promise<string | null>
  /** 받은 1:1 방 열기(프로필 시트가 닫히는 움직임 뒤 · 그새 시트·서랍을 닫았으면 안 부름) — 방이 바뀌며 서랍도 함께 사라진다 */
  onDmOpen?: (roomId: string) => void
}) {
  const [images, setImages] = useState<Msg[] | null>(null)
  /** 대화상대 프로필(단체방 · 1:1 입구) */
  const [profile, setProfile] = useState<OfficeMember | null>(null)
  const [media, setMedia] = useState<'image' | 'file' | 'link' | null>(null)
  const [settings, setSettings] = useState(false)
  const [invite, setInvite] = useState(false)
  const [viewer, setViewer] = useState<Msg | null>(null)
  /** 파일 미리보기(사진 아닌 파일 — 모아 보기 '파일' 칸) */
  const [preview, setPreview] = useState<Msg | null>(null)
  const [confirm, setConfirm] = useState<'leave' | 'delete' | null>(null)
  const [bounce, setBounce] = useState<{ k: string; n: number }>({ k: '', n: 0 })
  const [tab, setTab] = useState<'element' | 'notion'>('element')
  /** QA 보드 시트가 떠 있나(앱 떠 있는 단추를 거두고 머리를 어둡게) */
  const [qaSheet, setQaSheet] = useState(false)
  /** 앱 떠 있는 단추 누름 → 보드(n 이 바뀔 때마다 한 번) */
  const [qaCmd, setQaCmd] = useState<{ k: 'analyze' | 'new'; n: number } | null>(null)
  const { dark } = useChatTheme()
  const [toastNode, toast] = useKToast()
  useEffect(() => {
    let alive = true
    // video:true — 동영상도 '사진/동영상' 줄에(261116)
    void officeCall<{ items: Msg[] }>(employeeId, 'media', { room_id: detail.id, kind: 'image', video: true }).then((r) => { if (alive) setImages(r.data?.ok ? (r.data.items ?? []).filter((m) => m.attachment_url).slice(0, 20) : []) })
    return () => { alive = false }
  }, [employeeId, detail.id])
  const p = detail.prefs
  const toggle = async (k: 'muted' | 'favorite') => {
    setBounce((b) => ({ k, n: b.n + 1 }))
    const next = !p[k]
    const ok = await onPrefs({ [k]: next })
    if (ok) toast(k === 'muted' ? (next ? '채팅방 알림을 껐어요' : '채팅방 알림을 켰어요') : next ? '즐겨찾기에 넣었어요' : '즐겨찾기에서 뺐어요')
  }
  const people = detail.members
  /** 1:1 — 상대 아바타·이름(room-logic.roomView: 대화상대 → dm_peer → 서버 이름) */
  const isDm = !!detail.is_dm && !detail.is_memo
  const view = roomView(detail, { meId, members: detail.members })
  const roomTitle = isDm ? view.title : detail.name
  /** 대화상대 줄을 눌러 프로필(1:1 채팅) — 단체방 · features.dm · 연결된 화면만 */
  const canProfile = dm && !!onDm && !!onDmOpen && !isDm && !detail.is_memo
  const go = (k: DrawerGo, close: () => void) => { close(); window.setTimeout(() => onGo(k), 120) }
  const glassBtn = (k: 'muted' | 'favorite' | 'settings', icon: TossIconName, label: string, on: boolean, run: () => void) => (
    <button key={k} type="button" aria-label={label} aria-pressed={on} onClick={run} className="k-circle k-glass">
      <span key={bounce.k === k ? bounce.n : 0} className={bounce.k === k && bounce.n ? 'k-bounce' : undefined} style={{ display: 'flex' }}><TossIcon name={icon} size={20} /></span>
    </button>
  )
  return (
    <KPage onClose={onClose} z={130} bg="var(--k-page)"
      right={<>
        {glassBtn('muted', p.muted ? 'alarmOff' : 'bell', p.muted ? '알림 켜기' : '알림 끄기', p.muted, () => void toggle('muted'))}
        {glassBtn('favorite', p.favorite ? 'star' : 'starLine', p.favorite ? '즐겨찾기 빼기' : '즐겨찾기', p.favorite, () => void toggle('favorite'))}
        {glassBtn('settings', 'setting', '채팅방 설정', false, () => setSettings(true))}
      </>}
      rightGlass={[
        { id: 'drawer.mute', label: p.muted ? '알림 켜기' : '알림 끄기', icon: p.muted ? 'alarmOff' : 'bell', selected: p.muted },
        { id: 'drawer.favorite', label: '즐겨찾기', icon: p.favorite ? 'star' : 'starLine', selected: p.favorite },
        { id: 'drawer.settings', label: '채팅방 설정', icon: 'setting' },
      ]}
      onTap={(id) => {
        if (id === 'drawer.mute') void toggle('muted')
        else if (id === 'drawer.favorite') void toggle('favorite')
        else if (id === 'drawer.settings') setSettings(true)
        else if (id === 'board.analyze' || id === 'board.new') setQaCmd((c) => ({ k: id === 'board.analyze' ? 'analyze' : 'new', n: (c?.n ?? 0) + 1 }))
      }}
      floating={tab === 'notion' && !qaSheet ? {
        center: { id: 'board.analyze', text: 'AI로 정리', label: 'AI로 정리' },
        trailing: { id: 'board.new', icon: 'plus', label: '할 일 넣기' },
      } : undefined}
      dim={!!confirm || !!profile || (tab === 'notion' && qaSheet)}>
      {(close, pad) => (
        <div style={{ paddingTop: pad.top, paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 20px)` }}>
          <div className="k-rise" style={{ display: 'flex', flexDirection: 'column', alignItems: 'center', padding: '8px 24px 14px' }}>
            <RoomCollage people={isDm ? view.people : people.length ? people : [{ id: detail.id, name: detail.name }]} size={64} />
            <div style={{ marginTop: 12, fontSize: 17, fontWeight: 700, textAlign: 'center', lineHeight: 1.35, display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden', wordBreak: 'keep-all' }}>{roomTitle}</div>
            {isDm && view.peer?.login && (
              <span style={{ marginTop: 6, maxWidth: '100%', height: 22, padding: '0 8px', borderRadius: 6, background: 'var(--k-card2)', color: 'var(--k-t2)', fontSize: 11.5, fontWeight: 600, lineHeight: '22px', letterSpacing: 0, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{view.peer.login}</span>
            )}
          </div>

          <DrawerTabs tab={tab} onTab={setTab} />

          {tab === 'notion' ? <OfficeBoard employeeId={employeeId} roomId={detail.id} native={pad.native} cmd={qaCmd} onOverlay={setQaSheet} /> : <>
          <Card style={{ paddingTop: 4 }}>
            <Line icon="picture" color="#2FCB6E" label="사진/동영상" onClick={() => setMedia('image')} />
            <div style={{ display: 'flex', gap: 4, overflowX: 'auto', padding: '0 14px 8px', scrollbarWidth: 'none', minHeight: images && !images.length ? 0 : 72 }}>
              {images === null && [0, 1, 2, 3, 4].map((i) => <span key={i} className="k-skel" style={{ width: 64, height: 64, borderRadius: 5, flexShrink: 0 }} />)}
              {images?.map((m) => (
                <button key={m.id} type="button" aria-label={m.attachment?.name ?? '사진'} onClick={() => setViewer(m)} className="k-press"
                  style={{ width: 64, height: 64, borderRadius: 5, overflow: 'hidden', border: 0, padding: 0, flexShrink: 0, background: 'var(--k-card2)' }}>
                  {isVideoAttachment(m.attachment) ? <VideoThumb url={m.attachment_url} path={m.attachment!.path} dur={m.attachment!.dur} small /> : (
                    // eslint-disable-next-line @next/next/no-img-element
                    <img src={m.attachment_url ?? ''} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                  )}
                </button>
              ))}
            </div>
            <Line icon="file" color="#9DA3AD" label="파일" onClick={() => setMedia('file')} />
            <Line icon="link" color="#4A9DFF" label="링크" onClick={() => setMedia('link')} />
            <Line icon="calendarCheck" color="#3B8BFF" label="일정" onClick={() => go('calendar', close)} />
          </Card>

          <Card style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', padding: '4px 0' }}>
            <Line icon="board" color="#9DA3AD" label="게시판" onClick={() => go('board', close)} />
            <Line icon="loudspeaker" color="#3B8BFF" label="공지" onClick={() => go('notice', close)} />
            {/* 1:1 은 AI 가 읽지 않아(이슈 카드·계정 정리 없음) 늘 비는 두 칸을 뺀다 */}
            {!isDm && <Line icon="vote" color="#A970FF" label="이슈" onClick={() => go('issues', close)} />}
            {!isDm && <Line icon="key" color="#2FCB6E" label="계정정보" onClick={() => go('account', close)} />}
          </Card>

          <Card style={{ padding: '2px 0' }}>
            <Line icon="robot" color="#9DA3AD" label={<span>AI 정리 <i style={{ fontSize: 11, color: 'var(--k-t3)', fontWeight: 600, marginLeft: 2 }}>beta</i></span>} onClick={() => go('summary', close)} />
            {detail.can_auto_reply && onAutoReply && !isDm && <>
              <div style={{ height: .5, background: 'var(--k-line)', margin: '0 14px' }} />
              {/* 00372 자동응답 — 켜면 이 방에서 사장 아닌 사람 글에 내 말투로 대신 답한다(버그 = 되물어 작업으로 · 추가개발 = 할 일) */}
              <div className="k-row" data-office-autoreply style={{ minHeight: 56, gap: 8, padding: '8px 14px', cursor: 'default' }}>
                <span style={{ display: 'flex', color: detail.auto_reply ? '#3B8BFF' : '#9DA3AD' }}><TossIcon name="robot" size={20} /></span>
                <span style={{ flex: 1, minWidth: 0, textAlign: 'left' }}>
                  <span style={{ display: 'block', fontSize: 15, fontWeight: 500, color: 'var(--k-t1)' }}>자동응답</span>
                  <span style={{ display: 'block', marginTop: 1, fontSize: 12, lineHeight: '16px', color: 'var(--k-t3)', letterSpacing: 0 }}>내 말투로 대신 답해요 · 내가 직접 쓰면 5분 쉬어요</span>
                </span>
                <KToggle on={!!detail.auto_reply} label="자동응답" onChange={(v) => void onAutoReply(v).then((ok) => ok && toast(v ? '자동응답을 켰어요' : '자동응답을 껐어요'))} />
              </div>
            </>}
          </Card>

          <Card style={{ padding: '10px 0 6px' }}>
            <div style={{ padding: '0 14px 6px', fontSize: 13, fontWeight: 700 }}>대화상대 <span style={{ letterSpacing: 0 }}>{people.length}</span></div>
            {canInvite && !detail.is_memo && !isDm && (
              <button type="button" className="k-row" onClick={() => setInvite(true)} style={{ height: 50, gap: 10, padding: '0 14px', color: 'var(--k-blue)' }}>
                <span style={{ width: 38, height: 38, borderRadius: 19, background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="plus" size={18} /></span>
                <span style={{ fontSize: 15, fontWeight: 600 }}>초대하기</span>
              </button>
            )}
            {[...people].sort((a, b) => (a.id === meId ? -1 : b.id === meId ? 1 : a.name.localeCompare(b.name, 'ko'))).map((m) => {
              const face = <>
                <KAvatar name={m.name} seed={m.login || m.id} size={38} />
                {m.id === meId && <span style={{ fontSize: 10, fontWeight: 700, width: 15, height: 15, borderRadius: 8, background: 'var(--k-t3)', color: 'var(--k-card)', display: 'flex', alignItems: 'center', justifyContent: 'center', letterSpacing: 0, marginRight: -4 }}>나</span>}
                <span style={{ flex: 1, minWidth: 0, fontSize: 15, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.name}</span>
              </>
              return (
              <div key={m.id} style={{ height: 50, display: 'flex', alignItems: 'center', gap: 10, padding: '0 14px' }}>
                {/* 단체방(features.dm) — 남의 줄을 누르면 프로필 시트([1:1 채팅] · [멘션]) */}
                {canProfile && m.id !== meId ? (
                  <button type="button" aria-label={`${m.name} 프로필`} data-office-member={m.id} onClick={() => setProfile(m)}
                    style={{ flex: 1, minWidth: 0, height: '100%', display: 'flex', alignItems: 'center', gap: 10, border: 0, padding: 0, background: 'transparent', color: 'inherit', cursor: 'pointer', textAlign: 'left' }}>{face}</button>
                ) : face}
                {m.id === meId || isDm ? (
                  <span style={{ height: 24, padding: '0 9px', borderRadius: 6, background: 'var(--k-card2)', color: 'var(--k-t2)', fontSize: 11.5, fontWeight: 600, display: 'flex', alignItems: 'center', letterSpacing: 0 }}>{m.login}</span>
                ) : !detail.is_memo && (
                  <button type="button" aria-label={`${m.name} 멘션`} className="k-press" onClick={() => { close(); window.setTimeout(() => onMention(m), 120) }}
                    style={{ width: 30, height: 26, borderRadius: 6, border: 0, background: 'var(--k-card2)', color: 'var(--k-t2)', display: 'flex', alignItems: 'center', justifyContent: 'center' }}>
                    <TossIcon name="userPlus" size={15} />
                  </button>
                )}
              </div>
              )
            })}
          </Card>

          <Card style={{ padding: '2px 0' }}>
            <Line label={dm ? '새 채팅' : '새 채팅방 만들기'} onClick={() => go('newRoom', close)} />
            {!detail.is_default && <div style={{ height: .5, background: 'var(--k-line)', margin: '0 14px' }} />}
            {!detail.is_default && <Line label={detail.is_memo ? '나와의 채팅 지우기' : '채팅방 나가기'} danger onClick={() => setConfirm(detail.is_memo ? 'delete' : 'leave')} />}
            {/* 1:1 은 한 사람이 둘의 대화를 지우지 못한다(서버도 400 DM) */}
            {detail.can_delete && !detail.is_memo && !isDm && <Line label="채팅방 지우기(모두에게서)" danger onClick={() => setConfirm('delete')} />}
          </Card>

          <div style={{ padding: '4px 22px 10px', fontSize: 12, color: 'var(--k-t3)', lineHeight: 1.6 }}>
            {detail.first_at && <div><b style={{ fontWeight: 700, color: 'var(--k-t2)' }}>{monthDay(detail.first_at)}</b>에 대화를 시작했어요</div>}
            {isDm ? <div><b style={{ fontWeight: 700, color: 'var(--k-t2)' }}>{roomTitle}</b>님과의 1:1 채팅이에요.</div>
              : detail.created_by_name ? <div><b style={{ fontWeight: 700, color: 'var(--k-t2)' }}>{detail.created_by_name}</b>님이 만든 채팅방이에요.</div> : detail.is_default ? <div>모든 사내 계정이 함께 있는 기본 채팅방이에요.</div> : null}
          </div>
          </>}

          {media && <MediaPage employeeId={employeeId} roomId={detail.id} initial={media} onClose={() => setMedia(null)} onOpenFile={(m) => ((m.attachment?.kind === 'image' || isVideoAttachment(m.attachment)) && m.attachment_url ? setViewer(m) : m.attachment && m.attachment.kind !== 'gif' ? setPreview(m) : undefined)} />}
          {settings && (
            <RoomSettings detail={detail} employeeId={employeeId} onClose={() => setSettings(false)} onPrefs={onPrefs} onRename={onRename} onMedia={() => setMedia('file')}
              onLeft={() => { setSettings(false); close(); window.setTimeout(() => onGo('left'), 120) }} />
          )}
          {viewer && (isVideoAttachment(viewer.attachment)
            // 동영상 보기의 '받기' = 파일 미리보기 화면(공유·저장 · 사파리 열기)
            ? <VideoViewer m={viewer} employeeId={employeeId} onClose={() => setViewer(null)} onDownload={() => { const v = viewer; setViewer(null); setPreview(v) }} />
            : <ImageViewer employeeId={employeeId} m={viewer} onClose={() => setViewer(null)} />)}
          {preview && <FilePreview employeeId={employeeId} m={preview} onClose={() => setPreview(null)} />}
          {invite && <InviteOverlay employeeId={employeeId} onClose={() => setInvite(false)} />}
          {profile && (
            <ProfileSheet member={profile} onClose={() => setProfile(null)}
              onDm={onDm ? () => onDm(profile.id) : undefined} onOpen={onDmOpen}
              onMention={() => { const m = profile; close(); window.setTimeout(() => onMention(m), 120) }} />
          )}
          {confirm && (
            <KSheet onClose={() => setConfirm(null)} z={170}>
              {(closeSheet) => (
                <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
                  <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>{confirm === 'leave' ? (isDm ? '1:1 채팅방을 나갈까요?' : '채팅방을 나갈까요?') : '채팅방을 지울까요?'}</div>
                  <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.55, whiteSpace: 'pre-line' }}>
                    {confirm === 'leave' ? (isDm ? `목록에서 사라져요.\n${roomTitle}님이 새 메시지를 보내면 다시 보여요.` : '목록에서 사라져요.\n새 글이 오면 다시 보여요.') : detail.is_memo ? '나와의 채팅 글이 모두 사라져요.' : '모든 대화상대에게서 이 방이 사라져요.\n되돌릴 수 없어요.'}
                  </div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
                    <button type="button" className="k-press" onClick={closeSheet} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15.5, fontWeight: 700 }}>취소</button>
                    <button type="button" className="k-press" onClick={async () => {
                      const which = confirm
                      const ok = which === 'leave' ? await onPrefs({ left: 'leave' }) : await onDelete()
                      if (!ok) return
                      closeSheet()
                      close()
                      window.setTimeout(() => onGo('left'), 150)
                    }} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-red)', color: '#FFFFFF', fontSize: 15.5, fontWeight: 700 }}>{confirm === 'leave' ? '나가기' : '지우기'}</button>
                  </div>
                </div>
              )}
            </KSheet>
          )}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

/** 방 이름 아래 밑줄 탭 — 칸 폭 반반 · 고른 칸 아래 2px 막대가 미끄러져 옮겨 간다 · 아래 테 0.5px */
function DrawerTabs({ tab, onTab }: { tab: 'element' | 'notion'; onTab: (t: 'element' | 'notion') => void }) {
  const items: Array<['element' | 'notion', string]> = [['element', '엘리먼트'], ['notion', '노션']]
  const at = items.findIndex(([k]) => k === tab)
  return (
    <div role="tablist" aria-label="서랍 보기" className="k-rise" style={{ position: 'relative', display: 'flex', margin: '0 0 12px', borderBottom: '.5px solid var(--k-line)' }}>
      {items.map(([k, label]) => (
        <button key={k} type="button" role="tab" aria-selected={tab === k} onClick={() => onTab(k)}
          style={{ flex: 1, height: 44, border: 0, background: 'transparent', cursor: 'pointer', fontSize: 15, fontWeight: tab === k ? 700 : 500,
            color: tab === k ? 'var(--k-t1)' : 'var(--k-t3)', transition: 'color .2s ease' }}>{label}</button>
      ))}
      <span aria-hidden style={{ position: 'absolute', bottom: -0.5, left: 0, width: '50%', height: 2, display: 'flex', justifyContent: 'center',
        transform: `translateX(${at * 100}%)`, transition: 'transform .32s cubic-bezier(.32,.72,0,1)' }}>
        <span style={{ width: 'min(84px, 60%)', height: 2, borderRadius: 1, background: 'var(--k-t1)' }} />
      </span>
    </div>
  )
}

// ── 사진/파일/링크 모아 보기 ───────────────────────────────────────────────────
export function MediaPage({ employeeId, roomId, initial, onClose, onOpenFile }: {
  employeeId: string; roomId: string; initial: 'image' | 'file' | 'link'; onClose: () => void; onOpenFile: (m: Msg) => void
}) {
  const [kind, setKind] = useState(initial)
  const [items, setItems] = useState<Record<string, (Msg & { links?: string[] })[] | undefined>>({})
  useEffect(() => {
    if (items[kind]) return
    let alive = true
    // video:true — 동영상은 '사진/동영상' 칸(파일 칸에서 빠짐, 261116)
    void officeCall<{ items: (Msg & { links?: string[] })[] }>(employeeId, 'media', { room_id: roomId, kind, video: true }).then((r) => { if (alive) setItems((s) => ({ ...s, [kind]: r.data?.ok ? r.data.items : [] })) })
    return () => { alive = false }
  }, [employeeId, roomId, kind, items])
  const list = items[kind]
  const tabs: Array<[typeof kind, string]> = [['image', '사진/동영상'], ['file', '파일'], ['link', '링크']]
  return (
    <KPage title="모아 보기" onClose={onClose} z={150}>
      {(_c, pad) => (
        <div style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          <div style={{ display: 'flex', margin: '0 16px 12px', padding: 3, borderRadius: 12, background: 'var(--k-card2)' }}>
            {tabs.map(([k, label]) => (
              <button key={k} type="button" onClick={() => setKind(k)} style={{ flex: 1, height: 34, borderRadius: 9, border: 0, fontSize: 13.5, fontWeight: kind === k ? 700 : 500, cursor: 'pointer',
                background: kind === k ? 'var(--k-card)' : 'transparent', color: kind === k ? 'var(--k-t1)' : 'var(--k-t3)', boxShadow: kind === k ? '0 1px 4px rgba(0,0,0,.12)' : 'none', transition: 'background-color .2s ease' }}>{label}</button>
            ))}
          </div>
          <div key={kind} className="k-fade">
            {!list ? <div style={{ display: 'flex', justifyContent: 'center', padding: 40 }}><Spinner size={18} /></div>
              : list.length === 0 ? <div style={{ padding: '60px 20px', textAlign: 'center', fontSize: 14, color: 'var(--k-t3)' }}>{kind === 'image' ? '사진·동영상이' : kind === 'file' ? '파일이' : '링크가'} 없어요</div>
                : kind === 'image' ? (
                  <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 2, padding: '0 2px' }}>
                    {list.map((m) => (
                      <button key={m.id} type="button" aria-label={isVideoAttachment(m.attachment) ? '동영상 보기' : undefined} onClick={() => onOpenFile(m)} style={{ aspectRatio: '1', border: 0, padding: 0, background: 'var(--k-card2)', overflow: 'hidden', cursor: 'pointer' }}>
                        {isVideoAttachment(m.attachment) ? <VideoThumb url={m.attachment_url} path={m.attachment!.path} dur={m.attachment!.dur} />
                          // eslint-disable-next-line @next/next/no-img-element
                          : m.attachment_url && <img src={m.attachment_url} alt={m.attachment?.name ?? ''} style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />}
                      </button>
                    ))}
                  </div>
                ) : kind === 'file' ? list.map((m, i) => (
                  <button key={m.id} type="button" className="k-row k-rise" onClick={() => onOpenFile(m)} style={{ minHeight: 60, gap: 12, padding: '6px 18px', animationDelay: `${Math.min(i, 12) * 18}ms` }}>
                    <FileBadge name={m.attachment?.name ?? ''} mime={m.attachment?.mime} size={42} radius={12} />
                    <span style={{ flex: 1, minWidth: 0 }}>
                      <span style={{ display: 'block', fontSize: 14.5, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.attachment?.name}</span>
                      <span style={{ display: 'block', fontSize: 12, color: 'var(--k-t3)', marginTop: 2 }}>{fileSizeLabel(m.attachment?.size ?? 0)} · {m.sender_name} · {monthDay(m.created_at)}</span>
                    </span>
                    <span style={{ display: 'flex', color: 'var(--k-t3)' }}><TossIcon name="download" size={18} /></span>
                  </button>
                )) : list.flatMap((m) => (m.links ?? []).map((u, j) => (
                  <a key={`${m.id}-${j}`} href={u} target="_blank" rel="noreferrer noopener" className="k-row" style={{ minHeight: 60, gap: 12, padding: '6px 18px', textDecoration: 'none' }}>
                    <span style={{ width: 42, height: 42, borderRadius: 12, background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, color: 'var(--k-blue)' }}><TossIcon name="link" size={19} /></span>
                    <span style={{ flex: 1, minWidth: 0 }}>
                      <span style={{ display: 'block', fontSize: 14, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', color: 'var(--k-t1)' }}>{u.replace(/^https?:\/\//, '')}</span>
                      <span style={{ display: 'block', fontSize: 12, color: 'var(--k-t3)', marginTop: 2 }}>{m.sender_name} · {monthDay(m.created_at)} {kstTime(m.created_at)}</span>
                    </span>
                  </a>
                )))}
          </div>
        </div>
      )}
    </KPage>
  )
}

// ── 채팅방 설정 ───────────────────────────────────────────────────────────────
function RoomSettings({ detail, employeeId, onClose, onPrefs, onRename, onMedia, onLeft }: {
  detail: OfficeRoomDetail
  employeeId: string
  onClose: () => void
  onPrefs: (p: Partial<OfficeRoomPrefs> & { left?: 'leave' | 'reject' }) => Promise<boolean>
  onRename: (name: string) => Promise<boolean>
  onMedia: () => void
  onLeft: () => void
}) {
  const [wall, setWall] = useState(false)
  const [rename, setRename] = useState(false)
  const [exporting, setExporting] = useState(false)
  const [confirm, setConfirm] = useState<'leave' | 'reject' | null>(null)
  const [toastNode, toast] = useKToast()
  const p = detail.prefs
  const { dark } = useChatTheme()
  const doExport = async () => {
    if (exporting) return
    setExporting(true)
    const r = await officeCall<{ text: string; name: string; count: number }>(employeeId, 'export', { room_id: detail.id }, 30_000)
    setExporting(false)
    if (!r.data?.ok) { toast(r.data?.error ?? '내보내지 못했어요'); return }
    const how = await saveTextFile(r.data.name, r.data.text)
    if (how === 'downloaded') toast(`대화 ${r.data.count}개를 저장했어요`)
    else if (how === 'failed') toast('저장하지 못했어요')
  }
  /** 1:1 — 상대 아바타·이름 · 편집·초대 거부 없음(서버도 이름 400 · reject 400) */
  const isDm = !!detail.is_dm && !detail.is_memo
  const view = roomView(detail, { meId: employeeId, members: detail.members })
  const label = (t: string) => <div style={{ padding: '18px 20px 6px', fontSize: 11.5, color: 'var(--k-t3)' }}>{t}</div>
  const row = (text: string, right: React.ReactNode, onClick?: () => void) => (
    <button type="button" className="k-row" onClick={onClick} disabled={!onClick} style={{ height: 52, padding: '0 20px', cursor: onClick ? 'pointer' : 'default' }}>
      <span style={{ flex: 1, fontSize: 15 }}>{text}</span>{right}
    </button>
  )
  return (
    <KPage title="채팅방 설정" onClose={onClose} z={150} dim={!!confirm || wall || rename}>
      {(_c, pad) => (
        <div style={{ minHeight: '100%', display: 'flex', flexDirection: 'column', paddingTop: pad.top, paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 16px)` }}>
          <div style={{ display: 'flex', alignItems: 'center', gap: 12, padding: '4px 16px 18px', borderBottom: '.5px solid var(--k-line)' }}>
            <RoomCollage people={isDm ? view.people : detail.members.length ? detail.members : [{ id: detail.id, name: detail.name }]} size={44} />
            <div style={{ flex: 1, minWidth: 0, fontSize: 15.5, fontWeight: 700, lineHeight: 1.35, display: '-webkit-box', WebkitLineClamp: 2, WebkitBoxOrient: 'vertical', overflow: 'hidden' }}>{isDm ? view.title : detail.name}</div>
            {detail.can_rename && !isDm && <button type="button" className="k-press" onClick={() => setRename(true)} style={{ height: 26, padding: '0 9px', borderRadius: 13, border: '.5px solid var(--k-line)', background: 'transparent', color: 'var(--k-t2)', fontSize: 11.5, fontWeight: 600 }}>편집</button>}
          </div>
          {label('채팅방 설정')}
          {row('현재 채팅방 배경화면', <span style={{ width: 18, height: 26, borderRadius: 4, background: wallpaperOf(p.wallpaper, dark), boxShadow: 'inset 0 0 0 1px var(--k-line)' }} />, () => setWall(true))}
          {row('현재 채팅방 알림음', <span style={{ fontSize: 13.5, color: 'var(--k-t3)' }}>{p.muted ? '꺼짐' : '기본'}</span>)}
          {row('현재 채팅방 입력창 잠금', <KToggle on={p.input_locked} label="입력창 잠금" onChange={(v) => void onPrefs({ input_locked: v }).then((ok) => ok && toast(v ? '입력창을 잠갔어요' : '입력창 잠금을 풀었어요'))} />)}
          <div style={{ height: .5, background: 'var(--k-line)', margin: '10px 0 0' }} />
          {label('채팅방 데이터')}
          {row('채팅방 데이터 관리', <span style={{ fontSize: 13.5, color: 'var(--k-t3)', letterSpacing: 0 }}>{bytesLabel(detail.data_bytes)}</span>, onMedia)}
          {row('대화 내용 내보내기', exporting ? <Spinner size={14} /> : <span style={{ display: 'flex', color: 'var(--k-t4)' }}><TossIcon name="arrowRight" size={14} /></span>, () => void doExport())}
          <div style={{ height: .5, background: 'var(--k-line)', margin: '10px 0 0' }} />
          <div style={{ flex: 1, minHeight: 40 }} />
          {detail.is_default ? (
            <div style={{ padding: '0 20px', fontSize: 12.5, color: 'var(--k-t3)', textAlign: 'center' }}>기본 채팅방은 모든 사내 계정이 함께 있어 나갈 수 없어요.</div>
          ) : (
            <div style={{ padding: '0 16px', display: 'flex', flexDirection: 'column', gap: 8 }}>
              <button type="button" className="k-press" onClick={() => setConfirm('leave')} style={{ height: 46, borderRadius: 8, border: 0, background: 'var(--k-red)', color: '#FFFFFF', fontSize: 14, fontWeight: 700 }}>채팅방 나가기</button>
              {!detail.is_memo && !isDm && <button type="button" className="k-press" onClick={() => setConfirm('reject')} style={{ height: 46, borderRadius: 8, border: 0, background: 'var(--k-red2-bg)', color: 'var(--k-red2-ink)', fontSize: 14, fontWeight: 700 }}>초대 거부 및 나가기</button>}
            </div>
          )}
          {wall && <WallpaperSheet current={p.wallpaper} dark={dark} onPick={(id) => void onPrefs({ wallpaper: id })} onClose={() => setWall(false)} />}
          {rename && <RenameSheet name={detail.name} onSave={onRename} onClose={() => setRename(false)} />}
          {confirm && (
            <KSheet onClose={() => setConfirm(null)} z={170}>
              {(closeSheet) => (
                <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
                  <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>{confirm === 'leave' ? (isDm ? '1:1 채팅방을 나갈까요?' : '채팅방을 나갈까요?') : '초대를 거부하고 나갈까요?'}</div>
                  <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.55, whiteSpace: 'pre-line' }}>
                    {confirm === 'leave' ? (isDm ? `목록에서 사라져요.\n${view.title}님이 새 메시지를 보내면 다시 보여요.` : '목록에서 사라져요.\n새 글이 오면 다시 보여요.') : '이 방은 다시 보이지 않아요.\n새 글이 와도 알려 주지 않아요.'}
                  </div>
                  <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
                    <button type="button" className="k-press" onClick={closeSheet} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15.5, fontWeight: 700 }}>취소</button>
                    <button type="button" className="k-press" onClick={async () => {
                      const ok = await onPrefs({ left: confirm })
                      if (!ok) return
                      closeSheet()
                      window.setTimeout(onLeft, 200)
                    }} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-red)', color: '#FFFFFF', fontSize: 15.5, fontWeight: 700 }}>나가기</button>
                  </div>
                </div>
              )}
            </KSheet>
          )}
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

function WallpaperSheet({ current, dark, onPick, onClose }: { current: string | null; dark: boolean; onPick: (id: string) => void; onClose: () => void }) {
  const [cur, setCur] = useState(current ?? 'default')
  return (
    <KSheet onClose={onClose} title="배경화면" z={170}>
      {() => (
        <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 10, padding: '8px 16px 18px' }}>
          {OFFICE_WALLPAPERS.map((id, i) => {
            const on = cur === id
            return (
              <button key={id} type="button" aria-pressed={on} className="k-press k-rise" onClick={() => { setCur(id); onPick(id) }}
                style={{ animationDelay: `${i * 30}ms`, border: 0, padding: 0, background: 'transparent', cursor: 'pointer', display: 'flex', flexDirection: 'column', alignItems: 'center', gap: 6 }}>
                <span style={{ position: 'relative', width: '100%', aspectRatio: '0.62', borderRadius: 12, background: wallpaperOf(id, dark), boxShadow: on ? '0 0 0 2.5px var(--k-mine)' : 'inset 0 0 0 1px var(--k-line)', display: 'flex', flexDirection: 'column', justifyContent: 'center', gap: 6, padding: 10, transition: 'box-shadow .2s ease' }}>
                  <span style={{ alignSelf: 'flex-start', width: '62%', height: 12, borderRadius: 6, background: dark ? '#1F2631' : '#F1F2F4', boxShadow: dark ? 'none' : '0 0 0 .5px rgba(0,0,0,.06)' }} />
                  <span style={{ alignSelf: 'flex-end', width: '48%', height: 12, borderRadius: 6, background: '#3182F6' }} />
                  <span style={{ alignSelf: 'flex-start', width: '40%', height: 12, borderRadius: 6, background: dark ? '#1F2631' : '#F1F2F4' }} />
                  {on && <span className="k-pop" style={{ position: 'absolute', right: 6, top: 6, width: 20, height: 20, borderRadius: 10, background: 'var(--k-mine)', color: '#191919', display: 'flex', alignItems: 'center', justifyContent: 'center' }}><TossIcon name="check" size={12} /></span>}
                </span>
                <span style={{ fontSize: 12.5, fontWeight: on ? 700 : 500, color: on ? 'var(--k-t1)' : 'var(--k-t2)' }}>{WALL_LABEL[id]}</span>
              </button>
            )
          })}
        </div>
      )}
    </KSheet>
  )
}

function RenameSheet({ name, onSave, onClose }: { name: string; onSave: (n: string) => Promise<boolean>; onClose: () => void }) {
  const [v, setV] = useState(name)
  const [busy, setBusy] = useState(false)
  return (
    <KSheet onClose={onClose} title="채팅방 이름" z={170}>
      {(close) => (
        <div style={{ padding: '6px 16px 16px' }}>
          <div data-native-search-shell style={{ display: 'flex', alignItems: 'center', gap: 8, height: 50, padding: '0 14px', borderRadius: 12, background: 'var(--k-input)' }}>
            <input value={v} onChange={(e) => setV(e.target.value)} maxLength={OFFICE_ROOM_NAME_MAX} {...glassField('field', true)} aria-label="채팅방 이름"
              style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: 'var(--k-t1)', fontSize: 16 }} />
            <span style={{ fontSize: 12, color: 'var(--k-t4)', letterSpacing: 0 }}>{v.length}/{OFFICE_ROOM_NAME_MAX}</span>
          </div>
          <button type="button" className="k-press" disabled={!v.trim() || busy} onClick={async () => { setBusy(true); const ok = await onSave(v.trim()); setBusy(false); if (ok) close() }}
            style={{ width: '100%', height: 50, marginTop: 12, borderRadius: 14, border: 0, background: 'var(--k-mine)', color: 'var(--k-on-mine)', fontSize: 15.5, fontWeight: 700, opacity: !v.trim() || busy ? 0.45 : 1 }}>저장</button>
        </div>
      )}
    </KSheet>
  )
}
