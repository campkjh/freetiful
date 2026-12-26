'use client'

/**
 * 채팅 정리 판(서랍 '게시판'·'공지'·'이슈'·'계정정보', + 시트) — 오른쪽에서 밀려 들어오는 카톡형 판(KPage · 네이티브 유리 머리). 위 탭 = 계정정보·AI 이슈·파일 + 카테고리(건수).
 *  · 탭 줄(261116 사장: '탭부분도 ios 글래스 버튼 탭으로' → '네이티브 리퀴드 글래스가 아니다 — 뒤 요소가 굴절되어 보이지 않음')
 *    새 앱(ack caps 'tabs') = 앱이 웹뷰 위에 진짜 유리(UIGlassEffect 칸마다 한 장)로 그린다 — KPage tabs(id 'board.tab.<key>') · 누름 = tap → setTab ·
 *      웹은 줄을 안 그리고 본문이 탭 알약 아래 12px 에서 시작(머리 그늘은 머리줄까지만 — 탭 뒤엔 본문만 있어 굴절이 보인다).
 *    그 밖(안드·브라우저·옛 앱·ack 전) = 웹이 그리는 유리 알약 흉내(.k-gtab) — 머리 밑에 떠 있고 뒤 띠 없음(글이 그 밑으로 지나가며 비친다).
 *    머리 그늘은 머리만 덮고 본문을 굴렸을 때만 보인다(KPage) — 맨 위에선 탭·첫 카드를 아무것도 안 가린다('채팅 정리 헤더가 컨텐츠를 가린다').
 *    그늘 꼬리 = 탭 줄 위 틈(fadeTail 6) — 기본 28 이면 굴렸을 때 알약 위쪽 절반 뒤만 뿌옇고 아래는 선명해 탭 뒤가 위아래로 갈라졌다(리뷰).
 *  · 계정정보공유: 같은 로그인+비번은 이미 서버에서 한 줄(N회 공유) · 폴더(세미 회사웹 …)별로 접기 · 비번은 가린 채 [보기]=서버에서 하나 받아 표시 · [복사]
 *    아이디만 공유된 계정(secret_masked '') = '비번 없음'(보기·복사 단추 없음)
 *  · 판이 열려 있는 동안 BOARD_POLL_MS 마다 다시 읽는다(261116 사장: '계정공유 했는데 리스트에 안 뜸' — 분석이 판을 연 뒤에 끝나면 닫았다 열기 전엔 안 보였다).
 *    화면이 가려져 있으면(백그라운드) 쉬고, 돌아오면 바로 한 번 · 늦게 온 옛 응답은 버린다(seq)
 *  · 파일: 올린 파일 전부 — 이미지는 썸네일 · 누르면 사진 = 크게 보기, 그 밖 = 파일 미리보기(chat/FilePreview — 받기·사파리 열기는 그 판 아래)
 *  · 이슈: AI 설명 카드 모음(작업 맡기기 그대로)
 *  · 그 밖: 그 카테고리 글 최신순 40개
 * roomId 를 주면 그 방 것만(2단계 · 00369). 아이콘 = 사장 첨부 토스 mono. 라이트/나이트 = 마스터 설정.
 */
import { useCallback, useEffect, useRef, useState } from 'react'
import { OFFICE_CATEGORY_LABEL, type OfficeBoard, type OfficeCredential, type OfficeIssue, type OfficeMessage } from '@/office/lib/office-chat/contract'
import { boardChips, boardGlassTabs, boardTabFromId, type BoardTab } from '@/office/lib/office-chat/board-tabs'
import { copyToClipboard, fileSizeLabel, kstTime, kstYmd, officeCall } from '@/office/lib/office-chat/client'
import { gifSources, stableSrc } from '@/office/lib/office-chat/media'
import IssueCard from './IssueCard'
import { Avatar, catTone, EmptyState, NotReady } from './officeKit'
import { TossIcon } from './TossIcon'
import { KPage, useChatTheme, useKToast } from './chat/chatKit'
import { glassField } from './chat/ChatSearchField'
import { isVideoAttachment } from '@/office/lib/office-chat/video'
import { VideoThumb } from './chat/VideoBubble'
import { FileBadge } from './chat/FileBadge'

export type { BoardTab }

const stagger = (i: number): React.CSSProperties => ({ animationDelay: `${Math.min(i, 10) * 35}ms` })
const mmdd = (iso: string) => kstYmd(iso).slice(5).replace('-', '/')
type Toast = (t: string) => void

/** 탭 줄 위 여백 — 웹 머리는 단추 아래 8px 이 이미 머리 칸 안이라 6 · 네이티브 머리는 알약 아래 끝 = glass.top 이라 14(둘 다 단추 아래 14px · 탭 그림자가 줄 위에서 안 잘림).
 *  머리 그늘 꼬리도 TAB_GAP_WEB — 웹에선 그늘이 탭 알약 위 끝에서 끝나고, 네이티브에선 그보다 8px 위에서 끝난다(탭 뒤엔 그늘 없음) */
const TAB_GAP_WEB = 6
const TAB_GAP_NATIVE = 14
/** 앱이 탭 줄을 그릴 때 탭 알약 아래 끝(pad.top) ~ 첫 카드 틈 — 웹 줄 아래 여백(12)과 같다 */
const NATIVE_TABS_BODY_GAP = 12
/** 판이 열려 있는 동안 다시 읽는 간격 — 채팅 폴링(3초)보다 느슨하게(판 질의가 무겁다). AI 분석(수 초) 뒤 새 계정·건수가 저절로 들어온다 */
export const BOARD_POLL_MS = 8000

export default function BoardPanel({ employeeId, canHandoff, onClose, onOpenFile, initialTab = 'account', roomId, onJump }: {
  employeeId: string
  canHandoff: boolean
  onClose: () => void
  onOpenFile: (m: OfficeMessage) => void
  initialTab?: BoardTab
  roomId?: string
  /** 글 카드를 누르면 채팅방 그 자리로 */
  onJump?: (m: OfficeMessage) => void
}) {
  const [tab, setTab] = useState<BoardTab>(initialTab)
  const { dark } = useChatTheme()
  // 고른 칩이 줄 밖이면 가운데로(서랍 '게시판'·'공지'로 들어오면 오른쪽 칩이 골라져 있다) — 웹 줄이 있을 때만(앱이 그리면 앱이 굴린다)
  const [chipRow, setChipRow] = useState<HTMLDivElement | null>(null)
  useEffect(() => {
    const on = chipRow?.querySelector<HTMLElement>('[data-on="1"]')
    if (chipRow && on) chipRow.scrollTo({ left: Math.max(0, on.offsetLeft - (chipRow.clientWidth - on.offsetWidth) / 2), behavior: 'smooth' })
  }, [tab, chipRow])
  const [board, setBoard] = useState<OfficeBoard | null>(null)
  const [issues, setIssues] = useState<OfficeIssue[] | null>(null)
  const [notReady, setNotReady] = useState(false)
  const [toastNode, toast] = useKToast()

  // 늦게 온 옛 응답이 새 응답을 덮지 않게(폴링·손으로 고친 뒤 다시 읽기가 겹칠 수 있다)
  const seq = useRef(0)
  const load = useCallback(async () => {
    const my = ++seq.current
    const scope = roomId ? { room_id: roomId } : {}
    const [b, i] = await Promise.all([
      officeCall<{ board: OfficeBoard }>(employeeId, 'board', scope),
      officeCall<{ issues: OfficeIssue[] }>(employeeId, 'issues', scope),
    ])
    if (my !== seq.current) return
    if (b.data?.code === 'NOT_READY') { setNotReady(true); return }
    if (b.data?.ok) setBoard(b.data.board)
    if (i.data?.ok) setIssues(i.data.issues)
  }, [employeeId, roomId])
  // eslint-disable-next-line react-hooks/set-state-in-effect -- 열 때 한 번 서버에서 읽는다(setState 는 응답 뒤)
  useEffect(() => { void load() }, [load])
  // 열려 있는 동안 다시 읽기 — 보이는 동안만 · 앞 읽기가 안 끝났으면 건너뜀 · 돌아오면(앱 전환·화면 켜짐) 바로 한 번
  useEffect(() => {
    let busy = false
    const tick = () => {
      if (busy || (typeof document !== 'undefined' && document.visibilityState === 'hidden')) return
      busy = true
      void load().finally(() => { busy = false })
    }
    const iv = window.setInterval(tick, BOARD_POLL_MS)
    const onVis = () => { if (document.visibilityState === 'visible') tick() }
    document.addEventListener('visibilitychange', onVis)
    return () => { window.clearInterval(iv); document.removeEventListener('visibilitychange', onVis) }
  }, [load])

  const openIssues = (issues ?? []).filter((x) => x.status !== 'dismissed')
  const chips = boardChips(board, openIssues.length)
  // 앱 유리 탭 줄에 보낼 칸(새 앱만 그린다 — 옛 앱은 이 칸을 모르고 버린다)
  const glassTabs = boardGlassTabs(chips, tab, dark)

  return (
    <KPage title="채팅 정리" onClose={onClose} z={150} bg="var(--k-page)" fadeTail={TAB_GAP_WEB}
      tabs={glassTabs} onTab={(id) => { const k = boardTabFromId(id); if (k) setTab(k) }}>
      {(close, pad) => (
        <div style={{ paddingTop: pad.top, paddingBottom: pad.bottom }}>
          {pad.nativeTabs ? (
            // 앱이 탭 줄을 그린다 — 웹은 탭 알약 아래 틈만(본문이 그 밑으로 지나가며 진짜 유리에 굴절돼 비친다)
            <div aria-hidden style={{ height: NATIVE_TABS_BODY_GAP }} />
          ) : (
            // 유리 탭 줄 — 머리 밑에 떠 있다(z 6 · 바탕 없음). 맨 위에선 첫 카드가 그 아래에서 시작하고, 굴리면 글이 탭 밑으로 지나가며 유리로 비친다
            <div ref={setChipRow} role="tablist" aria-label="채팅 정리 탭"
              style={{ position: 'sticky', top: pad.top, zIndex: 6, display: 'flex', gap: 8, overflowX: 'auto', padding: `${pad.native ? TAB_GAP_NATIVE : TAB_GAP_WEB}px 16px 12px`, scrollbarWidth: 'none' }}>
              {chips.map((c) => {
                const on = tab === c.key
                return (
                  <button key={c.key} type="button" role="tab" aria-selected={on} data-on={on ? '1' : undefined} onClick={() => setTab(c.key)} className={`k-gtab${on ? ' on' : ''}`}>
                    {c.cat && <span className="k-gtab-dot" style={{ background: catTone(c.cat).dot }} />}
                    {c.label}
                    <span className="k-gtab-n">{c.n}</span>
                  </button>
                )
              })}
            </div>
          )}
          <div key={tab} className="k-fade" style={{ padding: '0 12px 28px' }}>
            {notReady ? <NotReady what="사내 채팅" /> : !board ? <PanelSkeleton /> : tab === 'account' ? (
              <Accounts employeeId={employeeId} folders={board.folders} onChanged={load} toast={toast} />
            ) : tab === 'issues' ? (
              openIssues.length === 0 ? <EmptyState icon={<TossIcon name="twinkle" size={26} />} title="푸리링이 짚은 이슈가 없어요" desc="버그제보·추가개발 글을 보내면 여기에 모여요" /> : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                  {openIssues.map((i, n) => <div key={i.id} className="k-rise" style={stagger(n)}><IssueCard issue={i} canHandoff={canHandoff} employeeId={employeeId} onChanged={load} compact /></div>)}
                </div>
              )
            ) : tab === 'files' ? (
              board.files.length === 0 ? <EmptyState icon={<TossIcon name="file" size={26} />} title="올린 파일이 없어요" /> : (
                <div className="k-card" style={{ padding: '6px 0' }}>
                  {board.files.map((m, n) => <FileRow key={m.id} m={m} i={n} onOpen={() => onOpenFile(m)} />)}
                </div>
              )
            ) : (
              (board.recent[tab] ?? []).length === 0 ? <EmptyState icon={<TossIcon name="chat" size={26} />} title={`${OFFICE_CATEGORY_LABEL[tab]} 글이 없어요`} /> : (
                <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
                  {board.recent[tab].map((m, n) => <MsgRow key={m.id} m={m} i={n} onOpenFile={() => onOpenFile(m)} onJump={onJump ? () => { close(); window.setTimeout(() => onJump(m), 200) } : undefined} />)}
                </div>
              )
            )}
          </div>
          {toastNode}
        </div>
      )}
    </KPage>
  )
}

function PanelSkeleton() {
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {[0, 1, 2].map((i) => <div key={i} className="k-skel" style={{ height: i === 0 ? 132 : 88, borderRadius: 14 }} />)}
    </div>
  )
}

function MsgRow({ m, i, onOpenFile, onJump }: { m: OfficeMessage; i: number; onOpenFile: () => void; onJump?: () => void }) {
  const tone = catTone(m.category)
  // GIF 그릴 차례 — 200w.webp → 200w.gif → 원래 주소(말풍선과 같음 · 원본 2MB 는 맨 끝)
  const gifs = m.attachment?.kind === 'gif' ? gifSources(m.attachment.url) : []
  const [gi, setGi] = useState(0)
  return (
    <div className="k-rise k-card" onClick={onJump} style={{ ...stagger(i), padding: '14px 16px', cursor: onJump ? 'pointer' : undefined }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <Avatar name={m.sender_name} seed={m.sender_login || m.sender_id} size={30} />
        <div style={{ flex: 1, minWidth: 0 }}>
          <div style={{ fontSize: 14, fontWeight: 700, color: 'var(--oc-t1)' }}>{m.sender_name || m.sender_login}</div>
          <div style={{ fontSize: 12, color: 'var(--oc-t3)', marginTop: 1 }}>{mmdd(m.created_at)} {kstTime(m.created_at)}</div>
        </div>
        <span style={{ fontSize: 12, height: 24, padding: '0 9px', borderRadius: 12, background: tone.bg, color: tone.fg, fontWeight: 700, display: 'inline-flex', alignItems: 'center' }}>{OFFICE_CATEGORY_LABEL[m.category]}</span>
      </div>
      {m.body && <div style={{ marginTop: 10, fontSize: 15, lineHeight: 1.55, whiteSpace: 'pre-wrap', wordBreak: 'break-word', color: 'var(--oc-t1)' }}>{m.body}</div>}
      {m.attachment?.kind === 'gif' && m.attachment.url ? (
        // GIF — 파일 줄 대신 작은 움짤(누르면 크게 보기). 크기를 알아 처음부터 제 자리
        <button type="button" aria-label="GIF 크게 보기" onClick={(e) => { e.stopPropagation(); onOpenFile() }} className="k-press"
          style={{ marginTop: 10, display: 'block', border: 'none', padding: 0, borderRadius: 12, overflow: 'hidden', background: 'var(--oc-fill)', cursor: 'zoom-in', lineHeight: 0,
            width: 120, height: Math.round(Math.min(160, Math.max(60, (120 * (m.attachment.h ?? 120)) / (m.attachment.w ?? 120)))) }}>
          {gi < gifs.length && (
            // eslint-disable-next-line @next/next/no-img-element -- GIPHY 움짤
            <img src={gifs[gi]} alt="GIF" loading="lazy" draggable={false} onError={() => setGi((x) => x + 1)}
              style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
          )}
        </button>
      ) : m.attachment && (
        <button type="button" onClick={(e) => { e.stopPropagation(); onOpenFile() }} className="k-press" style={{ marginTop: 10, border: 'none', background: 'var(--oc-fill)', borderRadius: 12, height: 40, padding: '0 12px', cursor: 'pointer', fontSize: 14, fontWeight: 600, display: 'flex', gap: 8, alignItems: 'center', maxWidth: '100%', color: 'var(--oc-t2)' }}>
          <TossIcon name={isVideoAttachment(m.attachment) ? 'video' : 'file'} size={17} /><span style={{ overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{m.attachment.name}</span>
        </button>
      )}
      {m.image_summary && (
        <div style={{ marginTop: 10, fontSize: 13.5, lineHeight: 1.5, color: 'var(--oc-t2)', whiteSpace: 'pre-wrap', background: 'var(--oc-accent-soft)', borderRadius: 12, padding: '10px 12px' }}>
          <span style={{ color: 'var(--oc-accent)', fontWeight: 700, display: 'inline-flex', alignItems: 'center', gap: 4 }}><TossIcon name="twinkle" size={10} />이미지 분석</span>{'\n'}{m.image_summary}
        </div>
      )}
    </div>
  )
}

function FileRow({ m, i, onOpen }: { m: OfficeMessage; i: number; onOpen: () => void }) {
  const a = m.attachment!
  return (
    <button type="button" onClick={onOpen} className="k-press k-rise"
      style={{ ...stagger(i), display: 'flex', alignItems: 'center', gap: 14, width: '100%', textAlign: 'left', border: 'none', background: 'transparent', padding: '10px 16px', cursor: 'pointer' }}>
      <div style={{ width: 52, height: 52, borderRadius: 14, overflow: 'hidden', background: 'var(--oc-fill)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0, color: 'var(--oc-accent)' }}>
        {a.kind === 'image' && m.attachment_url
          // eslint-disable-next-line @next/next/no-img-element
          ? <img src={stableSrc(a.path, m.attachment_url)} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover' }} />
          : isVideoAttachment(a) && m.attachment_url ? <VideoThumb url={m.attachment_url} path={a.path} dur={a.dur} small />
            : <FileBadge name={a.name} mime={a.mime} size={52} radius={14} />}
      </div>
      <div style={{ minWidth: 0, flex: 1 }}>
        <div style={{ fontSize: 15.5, fontWeight: 600, overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap', color: 'var(--oc-t1)' }}>{a.name}</div>
        <div style={{ fontSize: 13, color: 'var(--oc-t3)', marginTop: 3 }}>{fileSizeLabel(a.size)} · {m.sender_name} · {mmdd(m.created_at)}</div>
      </div>
      <span style={{ width: 36, height: 36, borderRadius: 18, background: 'var(--oc-accent-soft)', color: 'var(--oc-accent)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><TossIcon name="eyeOn" size={17} /></span>
    </button>
  )
}

function Accounts({ employeeId, folders, onChanged, toast }: { employeeId: string; folders: OfficeBoard['folders']; onChanged: () => void; toast: Toast }) {
  const [open, setOpen] = useState<Record<string, boolean>>({})
  if (folders.length === 0) return <EmptyState icon={<TossIcon name="key" size={26} />} title="공유된 계정 정보가 없어요" desc={'채팅에 아이디·비번을 보내면\n서비스별 폴더로 정리돼요'} />
  return (
    <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      {folders.map((f, n) => {
        const isOpen = open[f.folder] ?? true
        return (
          <div key={f.folder} className="k-rise k-card" style={stagger(n)}>
            <button type="button" onClick={() => setOpen((o) => ({ ...o, [f.folder]: !isOpen }))}
              style={{ width: '100%', display: 'flex', alignItems: 'center', gap: 12, padding: '14px 16px', border: 'none', background: 'transparent', cursor: 'pointer', textAlign: 'left' }}>
              <span style={{ width: 40, height: 40, borderRadius: 13, background: 'var(--oc-cat-account-bg)', color: 'var(--oc-cat-account-dot)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><TossIcon name="folder" size={21} /></span>
              <span style={{ flex: 1, minWidth: 0 }}>
                <span style={{ display: 'block', fontSize: 16.5, fontWeight: 700, color: 'var(--oc-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{f.folder}</span>
                <span style={{ display: 'block', fontSize: 13, color: 'var(--oc-t3)', marginTop: 1 }}>계정 {f.items.length}개</span>
              </span>
              <span style={{ transform: isOpen ? 'rotate(180deg)' : 'none', transition: 'transform .25s cubic-bezier(.2,.9,.3,1)', color: 'var(--oc-t3)', display: 'flex' }}><TossIcon name="arrowDown" size={18} /></span>
            </button>
            {isOpen && <div className="oc-fade" style={{ padding: '0 12px 12px', display: 'flex', flexDirection: 'column', gap: 8 }}>{f.items.map((c) => <CredRow key={c.id} c={c} employeeId={employeeId} onChanged={onChanged} toast={toast} />)}</div>}
          </div>
        )
      })}
    </div>
  )
}

async function copyText(s: string, toast: Toast) {
  // WebView 에서 클립보드가 막히면(execCommand 도 실패) 알려만 준다
  toast((await copyToClipboard(s)) ? '복사했어요' : '복사가 막혀 있어요 — 길게 눌러 복사해 주세요')
}

const roundBtn: React.CSSProperties = { width: 34, height: 34, borderRadius: 17, border: 'none', background: 'var(--oc-card)', color: 'var(--oc-t2)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer', flexShrink: 0 }

function CredRow({ c, employeeId, onChanged, toast }: { c: OfficeCredential; employeeId: string; onChanged: () => void; toast: Toast }) {
  const [secret, setSecret] = useState<string | null>(null)
  const [busy, setBusy] = useState(false)
  const reveal = async () => {
    if (secret !== null) { setSecret(null); return }
    setBusy(true)
    const r = await officeCall<{ secret: string }>(employeeId, 'reveal', { id: c.id })
    setBusy(false)
    if (r.data?.ok) setSecret(r.data.secret)
    else toast(r.data?.error ?? '못 불러왔어요')
  }
  const copySecret = async () => {
    let s = secret
    if (s === null) {
      const r = await officeCall<{ secret: string }>(employeeId, 'reveal', { id: c.id })
      s = r.data?.ok ? r.data.secret : null
    }
    if (s) await copyText(s, toast)
  }
  // 폴더 이름 바꾸기 = 인앱 칸(안드 WebView 는 window.prompt 가 동작하지 않는다)
  const [editing, setEditing] = useState(false)
  const [folder, setFolder] = useState(c.folder)
  // 아이디만 공유된 계정 — 비번 칸 대신 '비번 없음'
  const noSecret = c.secret_masked === ''
  // 목록에서 지우기(잘못 잡힌 줄) — 인앱 두 번 누름 확인(window.confirm 금지). 서버 credential_delete = deleted_at(같은 계정을 다시 공유하면 되살아난다)
  const [delArmed, setDelArmed] = useState(false)
  const removeCred = async () => {
    if (!delArmed) { setDelArmed(true); return }
    const r = await officeCall(employeeId, 'credential_delete', { id: c.id })
    setDelArmed(false)
    if (r.data?.ok) { setEditing(false); toast('목록에서 지웠어요'); onChanged() } else toast(r.data?.error ?? '못 지웠어요')
  }
  return (
    <div style={{ background: 'var(--oc-fill)', borderRadius: 16, padding: '12px 12px 10px 14px' }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 8 }}>
        <span style={{ color: 'var(--oc-t3)', display: 'flex', flexShrink: 0 }}><TossIcon name="key" size={17} /></span>
        <div style={{ flex: 1, minWidth: 0, fontSize: 15.5, fontWeight: 600, color: 'var(--oc-t1)', overflow: 'hidden', textOverflow: 'ellipsis', whiteSpace: 'nowrap' }}>{c.login}</div>
        <button type="button" aria-label="아이디 복사" className="oc-press" style={roundBtn} onClick={() => void copyText(c.login, toast)}><TossIcon name="copy" size={15} /></button>
      </div>
      {noSecret ? (
        <div data-cred-no-secret="1" style={{ marginTop: 8, height: 38, display: 'flex', alignItems: 'center', padding: '0 12px', borderRadius: 11, background: 'var(--oc-card)', fontSize: 14, color: 'var(--oc-t3)' }}>
          비번 없음 · 아이디만 공유됐어요
        </div>
      ) : (
      <div style={{ display: 'flex', alignItems: 'center', gap: 8, marginTop: 8 }}>
        <div style={{ flex: 1, minWidth: 0, height: 38, display: 'flex', alignItems: 'center', padding: '0 12px', borderRadius: 11, background: 'var(--oc-card)', fontSize: 15, fontFamily: 'ui-monospace, SFMono-Regular, Menlo, monospace', letterSpacing: secret !== null ? 0 : 2,
          color: secret !== null ? 'var(--oc-t1)' : 'var(--oc-t3)', userSelect: secret !== null ? 'text' : 'none', overflow: 'hidden', whiteSpace: 'nowrap', textOverflow: 'ellipsis' }}>
          {secret ?? c.secret_masked}
        </div>
        <button type="button" aria-label={secret !== null ? '비번 가리기' : '비번 보기'} className="oc-press" style={{ ...roundBtn, opacity: busy ? 0.5 : 1, color: secret !== null ? 'var(--oc-accent)' : 'var(--oc-t2)' }} onClick={() => void reveal()}><TossIcon name={secret !== null ? 'eyeOff' : 'eyeOn'} size={16} /></button>
        <button type="button" aria-label="비번 복사" className="oc-press" style={roundBtn} onClick={() => void copySecret()}><TossIcon name="copy" size={15} /></button>
      </div>
      )}
      <div style={{ marginTop: 8, display: 'flex', gap: 8, alignItems: 'center', fontSize: 12.5, color: 'var(--oc-t3)' }}>
        <span>{c.count > 1 ? `${c.count}번 공유 · ` : ''}{mmdd(c.last_seen)}{c.folder_source === 'ai' ? ' · 푸리링 분류' : ''}</span>
        <button type="button" onClick={() => { if (!editing) setFolder(c.folder); setDelArmed(false); setEditing((v) => !v) }} style={{ marginLeft: 'auto', border: 'none', background: 'none', color: 'var(--oc-accent)', fontSize: 13, fontWeight: 600, cursor: 'pointer', padding: '4px 0' }}>{editing ? '닫기' : '폴더 바꾸기'}</button>
      </div>
      {editing && (
        <div className="oc-rise" style={{ marginTop: 8, display: 'flex', gap: 8 }}>
          <input {...glassField('field')} aria-label="폴더 이름" value={folder} onChange={(e) => setFolder(e.target.value)} maxLength={60} className="oc-field" style={{ flex: 1, minWidth: 0, height: 44, background: 'var(--oc-card)' }} />
          <button type="button" className="oc-btn sm primary" style={{ flex: '0 0 auto', padding: '0 16px', height: 44 }} onClick={async () => {
            const r = await officeCall(employeeId, 'credential_folder', { id: c.id, folder })
            if (r.data?.ok) { setEditing(false); onChanged() } else toast(r.data?.error ?? '못 바꿨어요')
          }}>저장</button>
        </div>
      )}
      {editing && (
        <button type="button" data-cred-delete={delArmed ? 'armed' : undefined} onClick={() => void removeCred()}
          style={{ marginTop: 8, border: 'none', background: 'none', padding: '6px 0', cursor: 'pointer', fontSize: 13, fontWeight: 600, color: delArmed ? 'var(--oc-cat-bug-dot)' : 'var(--oc-t3)' }}>
          {delArmed ? '한 번 더 누르면 목록에서 지워요' : '이 계정 목록에서 지우기'}
        </button>
      )}
    </div>
  )
}
