'use client'

/**
 * '+' 시트(카톡 녹화 f0064~f0103) — 처음엔 화면 46% 높이, 위로 끌면 머리줄 아래까지 펼침. 맨 위 '최근 사진'(카메라 칸 + 이 방 사진, 골라 [전송]),
 * 아래 묶음 줄(아이콘 20 색 + 글 14) 사이 가는 선, 끝에 '맞춤법, 번역 그리고 AI 분류까지! 툴바 써보기 ›' 카드.
 * 카톡 칸 → 사내 칸: 통화→계정정보 · 선물하기→공지 · 송금→책갈피 · 지도/친구위치/뮤직/미니게임→일정/게시판/AI 정리/AI 이슈 ·
 *   톡클라우드/연락처/음성메시지/캡처/일정→사내 파일함/대화상대/문서 스캔/캡처/날짜로 이동.
 * + '파일' 시트(f0105~f0109): 파일에서 · 앨범에서 · 사내 파일함에서 · 문서 스캔 + 최근에 보낸 파일(이 기기 기록 · 전체 삭제).
 */
import { useEffect, useState } from 'react'
import { clearRecentFiles, fileSizeLabel, officeCall, readRecentFiles, recentFileAttachment, type OfficeRecentFile } from '@/office/lib/office-chat/client'
import type { OfficeAttachment } from '@/office/lib/office-chat/contract'
import type { Msg } from './useRoomFeed'
import { KSheet, Spinner, TossIcon, type TossIconName } from './chatKit'
import { isVideoAttachment } from '@/office/lib/office-chat/video'
import { VideoThumb } from './VideoBubble'

export type PlusKey = 'photo' | 'file' | 'schedule' | 'account' | 'notice' | 'bookmarks' | 'calendar' | 'board' | 'summary' | 'issues'
  | 'files' | 'members' | 'scan' | 'capture' | 'days' | 'toolbar' | 'camera'

const GROUPS: Array<Array<{ key: PlusKey; label: string; icon: TossIconName; color: string }>> = [
  [
    { key: 'photo', label: '사진', icon: 'picture', color: '#2FCB6E' },
    { key: 'file', label: '파일', icon: 'file', color: '#9DA3AD' },
    { key: 'schedule', label: '예약메시지', icon: 'calendarClock', color: '#A970FF' },
  ],
  [
    { key: 'account', label: '계정정보', icon: 'key', color: '#2FCB6E' },
    { key: 'notice', label: '공지', icon: 'loudspeaker', color: '#FF5F6D' },
    { key: 'bookmarks', label: '책갈피', icon: 'bookmark', color: '#F5B800' },
  ],
  [
    { key: 'calendar', label: '일정', icon: 'calendarCheck', color: '#3B8BFF' },
    { key: 'board', label: '게시판', icon: 'board', color: '#3B8BFF' },
    { key: 'summary', label: '푸리링 정리', icon: 'robot', color: '#2FCB6E' },
    { key: 'issues', label: '푸리링 이슈', icon: 'twinkle', color: '#FF5F6D' },
  ],
  [
    { key: 'files', label: '사내 파일함', icon: 'folderCloud', color: '#3B8BFF' },
    { key: 'members', label: '대화상대', icon: 'userTwo', color: '#2FCB6E' },
    { key: 'scan', label: '문서 스캔', icon: 'scan', color: '#FF5F6D' },
    { key: 'capture', label: '캡처', icon: 'crop', color: '#9DA3AD' },
    { key: 'days', label: '날짜로 이동', icon: 'calendar31', color: '#3B8BFF' },
  ],
]

/** + 시트 줄(아이콘 색 + 글) — 가게 채팅 + 시트(261118)도 같은 줄 */
export function PlusRow({ icon, color, label, onClick, i }: { icon: TossIconName; color: string; label: string; onClick: () => void; i: number }) {
  return (
    <button type="button" className="k-row k-rise" onClick={onClick} style={{ height: 46, gap: 14, padding: '0 20px', animationDelay: `${Math.min(i, 14) * 14}ms` }}>
      <span style={{ display: 'flex', color }}><TossIcon name={icon} size={20} /></span>
      <span style={{ fontSize: 14.5, fontWeight: 500 }}>{label}</span>
    </button>
  )
}

/** 이 방에 올라온 사진(최근 것부터) */
function useRoomImages(employeeId: string, roomId: string) {
  const [list, setList] = useState<Msg[] | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ items: Msg[] }>(employeeId, 'media', { room_id: roomId, kind: 'image' }).then((r) => { if (alive) setList(r.data?.ok ? r.data.items.filter((m) => m.attachment_url).slice(0, 24) : []) })
    return () => { alive = false }
  }, [employeeId, roomId])
  return list
}

export function PlusSheet({ employeeId, roomId, maxTop, onPick, onResend, onClose, hide }: {
  employeeId: string
  roomId: string
  maxTop: number
  onClose: () => void
  onPick: (k: PlusKey) => void
  /** 최근 사진에서 고른 것 다시 보내기(같은 첨부) */
  onResend: (atts: OfficeAttachment[]) => void
  /** 빼는 칸 — 1:1 대화(00390)는 늘 비는 계정정보·AI 이슈를 뺀다(AI 분석 안 함). 없으면 종전 그대로 */
  hide?: readonly PlusKey[]
}) {
  const images = useRoomImages(employeeId, roomId)
  const groups = hide?.length ? GROUPS.map((g) => g.filter((it) => !hide.includes(it.key))).filter((g) => g.length) : GROUPS
  const [picked, setPicked] = useState<string[]>([])
  return (
    <KSheet onClose={onClose} height={0.46} expandable maxTop={maxTop} z={140}>
      {(close) => {
        const go = (k: PlusKey) => { close(); window.setTimeout(() => onPick(k), 160) }
        let n = 0
        return (
          <div style={{ paddingBottom: 18 }}>
            <div style={{ display: 'flex', alignItems: 'center', padding: '2px 16px 10px 20px' }}>
              <span style={{ flex: 1, fontSize: 14.5, fontWeight: 700 }}>최근 사진</span>
              <button type="button" className="k-press" disabled={!picked.length}
                onClick={() => {
                  const atts = picked.map((id) => images?.find((m) => m.id === id)?.attachment).filter((a): a is OfficeAttachment => !!a)
                  if (!atts.length) return
                  close()
                  window.setTimeout(() => onResend(atts), 160)
                }}
                style={{ height: 26, padding: '0 11px', borderRadius: 13, border: 0, fontSize: 12, fontWeight: 700, background: picked.length ? 'var(--k-mine)' : 'var(--k-card2)', color: picked.length ? 'var(--k-on-mine)' : 'var(--k-t4)', transition: 'background-color .2s ease, color .2s ease' }}>
                전송{picked.length ? ` ${picked.length}` : ''}
              </button>
            </div>
            <div style={{ display: 'flex', gap: 4, overflowX: 'auto', padding: '0 12px 12px', scrollbarWidth: 'none' }}>
              <button type="button" aria-label="사진 찍기" className="k-press" onClick={() => go('camera')}
                style={{ width: 104, height: 104, borderRadius: 6, border: 0, background: 'var(--k-tile)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
                <TossIcon name="camera" size={30} />
              </button>
              {images === null && [0, 1, 2].map((i) => <span key={i} className="k-skel" style={{ width: 104, height: 104, borderRadius: 6, flexShrink: 0 }} />)}
              {images?.length === 0 && (
                <button type="button" className="k-press" onClick={() => go('photo')}
                  style={{ width: 104, height: 104, borderRadius: 6, border: '1px dashed var(--k-line)', background: 'transparent', color: 'var(--k-t3)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 6, flexShrink: 0, fontSize: 12 }}>
                  <TossIcon name="picture" size={22} />앨범 열기
                </button>
              )}
              {images?.map((m) => {
                const at = picked.indexOf(m.id)
                return (
                  <button key={m.id} type="button" aria-label={`${m.attachment?.name ?? '사진'} 고르기`} aria-pressed={at >= 0}
                    onClick={() => setPicked((p) => (p.includes(m.id) ? p.filter((x) => x !== m.id) : [...p, m.id].slice(0, 10)))}
                    style={{ position: 'relative', width: 104, height: 104, borderRadius: 6, border: 0, padding: 0, overflow: 'hidden', flexShrink: 0, cursor: 'pointer', background: 'var(--k-card2)' }}>
                    {/* eslint-disable-next-line @next/next/no-img-element -- 서명 주소 */}
                    <img src={m.attachment_url ?? ''} alt="" draggable={false} style={{ width: '100%', height: '100%', objectFit: 'cover', transform: at >= 0 ? 'scale(.92)' : 'none', borderRadius: at >= 0 ? 6 : 0, transition: 'transform .2s cubic-bezier(.2,.9,.3,1.2)' }} />
                    <span style={{ position: 'absolute', right: 5, top: 5, width: 22, height: 22, borderRadius: 11, border: at >= 0 ? 0 : '1.5px solid rgba(255,255,255,.9)', background: at >= 0 ? 'var(--k-mine)' : 'rgba(0,0,0,.18)',
                      color: 'var(--k-on-mine)', fontSize: 12, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', letterSpacing: 0 }}>{at >= 0 ? at + 1 : ''}</span>
                  </button>
                )
              })}
            </div>
            {groups.map((g, gi) => (
              <div key={gi} style={{ borderTop: '.5px solid var(--k-line)', padding: '6px 0' }}>
                {g.map((it) => <PlusRow key={it.key} icon={it.icon} color={it.color} label={it.label} onClick={() => go(it.key)} i={n++} />)}
              </div>
            ))}
            <button type="button" className="k-press" onClick={() => go('toolbar')}
              style={{ display: 'flex', alignItems: 'center', gap: 10, width: 'calc(100% - 24px)', margin: '6px 12px 0', padding: '12px 14px', borderRadius: 12, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', textAlign: 'left' }}>
              <span style={{ flex: 1, minWidth: 0 }}>
                <span style={{ display: 'block', fontSize: 13, fontWeight: 700 }}>맞춤법, 번역 그리고 푸리링 분류까지!</span>
                <span style={{ display: 'flex', alignItems: 'center', gap: 2, fontSize: 11.5, color: 'var(--k-t3)', marginTop: 3 }}>툴바 써보기 <TossIcon name="arrowRight" size={10} /></span>
              </span>
              <span aria-hidden style={{ position: 'relative', width: 46, height: 30, flexShrink: 0 }}>
                <span style={{ position: 'absolute', left: 0, top: 2, color: '#9DA3AD', display: 'flex' }}><TossIcon name="spell" size={18} /></span>
                <span style={{ position: 'absolute', left: 13, top: 6, color: '#3B8BFF', display: 'flex' }}><TossIcon name="robot" size={22} /></span>
                <span style={{ position: 'absolute', right: 0, top: 10, color: '#2FCB6E', display: 'flex' }}><TossIcon name="translate" size={16} /></span>
              </span>
            </button>
          </div>
        )
      }}
    </KSheet>
  )
}

/** 파일 시트 — 고르는 길 넷 + 최근에 보낸 파일(이 기기) / 사내 파일함에서 고르기 */
export function FileSheet({ employeeId, roomId, onPickDevice, onPickAlbum, onScan, onResend, onClose }: {
  employeeId: string
  roomId: string
  onPickDevice: () => void
  onPickAlbum: () => void
  onScan: () => void
  onResend: (att: OfficeAttachment) => void
  onClose: () => void
}) {
  const [recent, setRecent] = useState<OfficeRecentFile[]>(() => (typeof window === 'undefined' ? [] : readRecentFiles(employeeId)))
  const [cloud, setCloud] = useState<Msg[] | null | 'off'>('off')
  const openCloud = () => {
    setCloud(null)
    void Promise.all([
      officeCall<{ items: Msg[] }>(employeeId, 'media', { room_id: roomId, kind: 'file' }),
      officeCall<{ items: Msg[] }>(employeeId, 'media', { room_id: roomId, kind: 'image' }),
    ]).then(([a, b]) => {
      const all = [...(a.data?.ok ? a.data.items : []), ...(b.data?.ok ? b.data.items : [])].filter((m) => m.attachment)
      setCloud(all.sort((x, y) => y.created_at.localeCompare(x.created_at)))
    })
  }
  const line = (icon: TossIconName, label: string, run: () => void, i: number) => (
    <button key={label} type="button" className="k-row k-rise" onClick={run} style={{ height: 52, gap: 14, padding: '0 18px 0 20px', animationDelay: `${i * 22}ms` }}>
      <span style={{ display: 'flex', color: 'var(--k-t1)' }}><TossIcon name={icon} size={20} /></span>
      <span style={{ flex: 1, fontSize: 14.5, fontWeight: 500 }}>{label}</span>
      <span style={{ display: 'flex', color: 'var(--k-t4)' }}><TossIcon name="arrowRight" size={14} /></span>
    </button>
  )
  return (
    <KSheet onClose={onClose} title={cloud === 'off' ? '파일' : '사내 파일함'} height={0.56} expandable>
      {(close) => {
        const then = (fn: () => void) => { close(); window.setTimeout(fn, 160) }
        if (cloud !== 'off') {
          return (
            <div style={{ padding: '0 0 16px' }}>
              <button type="button" className="k-row" onClick={() => setCloud('off')} style={{ height: 40, gap: 6, color: 'var(--k-t3)', fontSize: 13 }}>
                <TossIcon name="back" size={14} />파일 고르기로
              </button>
              {cloud === null ? <div style={{ display: 'flex', justifyContent: 'center', padding: 30 }}><Spinner size={18} /></div>
                : cloud.length === 0 ? <div style={{ padding: '30px 20px', textAlign: 'center', fontSize: 13.5, color: 'var(--k-t3)' }}>이 방에 올라온 파일이 없어요</div>
                  : cloud.map((m, i) => (
                    <button key={m.id} type="button" className="k-row k-rise" onClick={() => then(() => onResend(m.attachment!))} style={{ minHeight: 58, gap: 12, padding: '6px 20px', animationDelay: `${Math.min(i, 12) * 18}ms` }}>
                      <span style={{ width: 40, height: 40, borderRadius: 10, overflow: 'hidden', background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, color: 'var(--k-t2)' }}>
                        {m.attachment?.kind === 'image' && m.attachment_url
                          // eslint-disable-next-line @next/next/no-img-element
                          ? <img src={m.attachment_url} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
                          : isVideoAttachment(m.attachment) && m.attachment_url ? <VideoThumb url={m.attachment_url} path={m.attachment!.path} dur={m.attachment!.dur} small />
                            : <TossIcon name="file" size={19} />}
                      </span>
                      <span style={{ flex: 1, minWidth: 0 }}>
                        <span style={{ display: 'block', fontSize: 14, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.attachment?.name}</span>
                        <span style={{ display: 'block', fontSize: 12, color: 'var(--k-t3)', marginTop: 2 }}>{fileSizeLabel(m.attachment?.size ?? 0)} · {m.sender_name}</span>
                      </span>
                    </button>
                  ))}
            </div>
          )
        }
        return (
          <div style={{ paddingBottom: 18 }}>
            {line('file', '파일에서 선택', () => then(onPickDevice), 0)}
            {line('picture', '앨범에서 선택', () => then(onPickAlbum), 1)}
            {line('folderCloud', '사내 파일함에서 선택', openCloud, 2)}
            {line('scan', '문서 스캔', () => then(onScan), 3)}
            <div style={{ borderTop: '.5px solid var(--k-line)', margin: '8px 0 0', padding: '14px 16px 6px 20px', display: 'flex', alignItems: 'center' }}>
              <span style={{ flex: 1, fontSize: 13, fontWeight: 700 }}>최근에 보낸 파일</span>
              <button type="button" className="k-press" disabled={!recent.length} onClick={() => { clearRecentFiles(employeeId); setRecent([]) }}
                style={{ height: 24, padding: '0 10px', borderRadius: 12, border: '.5px solid var(--k-line)', background: 'transparent', color: 'var(--k-t3)', fontSize: 11.5, fontWeight: 600, opacity: recent.length ? 1 : 0.6 }}>전체 삭제</button>
            </div>
            {recent.length === 0 ? (
              <div style={{ padding: '34px 20px 10px', textAlign: 'center', fontSize: 13, color: 'var(--k-t4)' }}>최근에 보낸 파일이 없습니다.</div>
            ) : recent.map((f, i) => (
              <button key={`${f.path}-${i}`} type="button" className="k-row k-rise" onClick={() => then(() => onResend(recentFileAttachment(f)))}
                style={{ minHeight: 54, gap: 12, padding: '6px 20px', animationDelay: `${Math.min(i, 12) * 18}ms` }}>
                <span style={{ width: 38, height: 38, borderRadius: 10, background: 'var(--k-card2)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, color: 'var(--k-t2)' }}>
                  <TossIcon name={f.kind === 'image' ? 'picture' : isVideoAttachment({ kind: f.kind, mime: f.mime, name: f.name }) ? 'video' : /xlsx?$|csv$/i.test(f.name) ? 'excel' : 'file'} size={18} />
                </span>
                <span style={{ flex: 1, minWidth: 0 }}>
                  <span style={{ display: 'block', fontSize: 14, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{f.name}</span>
                  <span style={{ display: 'block', fontSize: 12, color: 'var(--k-t3)', marginTop: 2 }}>{fileSizeLabel(f.size)}</span>
                </span>
                <span style={{ display: 'flex', color: 'var(--k-t4)' }}><TossIcon name="paperPlane" size={16} /></span>
              </button>
            ))}
          </div>
        )
      }}
    </KSheet>
  )
}
