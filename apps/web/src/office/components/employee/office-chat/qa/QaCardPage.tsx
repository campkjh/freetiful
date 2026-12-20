'use client'

/**
 * QA 카드 상세(사장 녹화의 노션 페이지 프레임별 이식) — 오른쪽에서 밀려 들어오는 판(KPage · 앱이면 네이티브 유리 머리 ‹ · 공유 · ⋯).
 *
 *   표지(아래로 당기면 늘어남) · 고리 아이콘 · 큰 제목(굴리면 머리에 작은 제목)
 *   속성: 상태 · 종류 · 테스트 기기 · 기능 · 테스트일(MM/DD/YYYY) · [세부 정보 더 보기] 하위 기능 · 출처 · 작업 · 만든 사람
 *   작업 칸: 작업 상태(작업 대기 중 · 클로드 작업 중 · 작업 완료) · 사장만 [작업 맡기기](이슈 카드 = 그 이슈 넘기기 그대로)
 *   댓글 · ─ · 1. 프로젝트 정보(회색 상자) · 2. 테스트 내용 <사진마다 번호 참조>(번호 줄 + 사진 번호) · 3. 수정 요청 / 의견 · 4. 재확인 결과(날짜 · 정상/미해결/부분 해결 · 메모)
 * 고치면 그 칸만 바로 저장(qa_save patch). 재확인에 미해결·부분 해결을 적으면 작업 완료 카드는 서버가 '재수정 요청'으로 옮긴다.
 * ⚠ window.alert/confirm/prompt 금지(시트로) · 입력 글자 16px 이상 · 굵기 ≤700.
 */
import { useCallback, useEffect, useLayoutEffect, useRef, useState, type CSSProperties, type ReactNode } from 'react'
import { copyToClipboard, kstTime, officeCall, uploadOfficeFile } from '@/office/lib/office-chat/client'
import {
  QA_DEV_LABEL, QA_DEVICES, QA_KINDS, QA_LIMITS, QA_PROJECT_HINT, QA_PROJECT_KEYS, QA_PROJECT_LABEL, QA_RECHECK_LABEL, QA_RECHECK_RESULTS,
  QA_SOURCE_LABEL, QA_STATUSES, qaCardText,
  type QaCard, type QaCardSummary, type QaComment, type QaDevice, type QaKind, type QaOrigin, type QaPatch, type QaPhoto, type QaRecheckResult, type QaStatus, type QaTone,
} from '@/office/lib/office-chat/qa'
import { useNativeGlass } from '@/office/lib/native-glass/useNativeGlass'
import { GlassCircle, KAvatar, KPage, KSheet, Spinner, TossIcon, useBackHandler, useChatTheme, useKToast, useLeave } from '../chat/chatKit'
import { glassField } from '../chat/ChatSearchField'
import { DeviceTag, KindTag, QA_CSS, QaCover, QaPageIcon, StatusPill, agoLabel, toneOf, usDate } from './qaKit'
import { createPortal } from 'react-dom'

type GetResp = { card: QaCard; comments: QaComment[]; origin: QaOrigin | null; can_handoff: boolean }
type Sheet = null | 'status' | 'kind' | 'devices' | 'more' | 'delete' | 'handoff'
const RECHECK_TONE: Record<QaRecheckResult, QaTone> = { ok: 'green', open: 'red', partial: 'orange' }
const noGlass = () => {}
const strip = (p: QaPhoto): QaPhoto => { const { url: _u, ...rest } = p; void _u; return rest }

export function QaCardPage({ employeeId, id, seed, canHandoff, onClose, onChanged, onDeleted }: {
  employeeId: string
  id: string
  seed: QaCardSummary | null
  canHandoff: boolean
  onClose: () => void
  onChanged: (c: QaCard) => void
  onDeleted: (id: string) => void
}) {
  const { dark } = useChatTheme()
  const [card, setCard] = useState<QaCard | null>(null)
  const [comments, setComments] = useState<QaComment[]>([])
  const [origin, setOrigin] = useState<QaOrigin | null>(null)
  const [canHand, setCanHand] = useState(canHandoff)
  const [state, setState] = useState<'loading' | 'ok' | 'error' | 'gone'>('loading')
  const [sheet, setSheet] = useState<Sheet>(null)
  const [viewer, setViewer] = useState<number | null>(null)
  const [more, setMore] = useState(false)
  const [scrolled, setScrolled] = useState(false)
  const [uploading, setUploading] = useState(0)
  const [toastNode, toast] = useKToast()
  const bodyRef = useRef<HTMLDivElement | null>(null)
  const coverRef = useRef<HTMLDivElement | null>(null)
  const fileRef = useRef<HTMLInputElement | null>(null)
  const seq = useRef(0)
  const cardRef = useRef<QaCard | null>(null)
  useEffect(() => { cardRef.current = card }, [card])

  const load = useCallback(async () => {
    const r = await officeCall<GetResp>(employeeId, 'qa_get', { id }, 20_000)
    if (r.data?.ok) {
      setCard(r.data.card); setComments(r.data.comments); setOrigin(r.data.origin); setCanHand(!!r.data.can_handoff); setState('ok')
    } else if (r.status === 404) setState('gone')
    else setState((s) => (s === 'ok' ? 'ok' : 'error'))
  }, [employeeId, id])
  // eslint-disable-next-line react-hooks/set-state-in-effect -- 열 때 한 번 서버에서 읽는다(setState 는 응답 뒤)
  useEffect(() => { void load() }, [load])

  // 굴리면 머리에 작은 제목 · 아래로 당기면(iOS 고무줄) 표지가 늘어나 위 틈을 채운다
  useEffect(() => {
    const el = bodyRef.current
    if (!el) return
    const on = () => {
      const st = el.scrollTop
      setScrolled(st > 120)
      const cv = coverRef.current
      if (cv) cv.style.transform = st < 0 ? `translateY(${st}px) scale(${1 + -st / Math.max(1, cv.offsetHeight)})` : ''
    }
    el.addEventListener('scroll', on, { passive: true })
    return () => el.removeEventListener('scroll', on)
  }, [])

  /** 고친 칸만 저장 — 화면 먼저 바꾸고, 늦게 온 앞 응답이 새 편집을 덮지 않게 마지막 것만 적용 */
  const save = useCallback(async (patch: QaPatch, local?: Partial<QaCard>) => {
    const cur = cardRef.current
    if (!cur) return false
    const mine = ++seq.current
    // 사진은 서명 주소를 지닌 채로(저장 응답이 올 때까지 그림이 빈칸으로 깜빡이지 않게)
    const photos = patch.photos?.map((p) => ({ ...p, url: cur.photos.find((x) => x.path === p.path)?.url ?? null }))
    setCard({ ...cur, ...patch, ...(photos ? { photos } : {}), ...(local ?? {}) } as QaCard)
    const r = await officeCall<{ card: QaCard | null }>(employeeId, 'qa_save', { id: cur.id, patch })
    if (r.data?.ok && r.data.card) {
      onChanged(r.data.card)
      if (mine === seq.current) setCard(r.data.card)
      return true
    }
    toast(r.data?.error ?? '저장하지 못했어요')
    if (mine === seq.current) void load()
    return false
  }, [employeeId, onChanged, toast, load])

  const share = async () => {
    if (!card) return
    const text = qaCardText(card)
    try {
      if (typeof navigator.share === 'function') { await navigator.share({ title: card.title, text }); return }
    } catch (e) { if ((e as Error)?.name === 'AbortError') return }
    toast((await copyToClipboard(text)) ? '내용을 복사했어요' : '복사하지 못했어요')
  }

  const addPhotos = async (files: FileList | null) => {
    const list = Array.from(files ?? []).filter((f) => f.type.startsWith('image/'))
    if (!list.length || !cardRef.current) return
    const room = QA_LIMITS.photos - cardRef.current.photos.length
    if (room <= 0) { toast(`사진은 ${QA_LIMITS.photos}장까지예요`); return }
    const picked = list.slice(0, room)
    setUploading((n) => n + picked.length)
    const made: QaPhoto[] = []
    for (const f of picked) {
      try {
        const a = await uploadOfficeFile(employeeId, f)
        if (a.kind === 'image') made.push({ path: a.path, name: a.name, size: a.size, mime: a.mime, ...(a.w && a.h ? { w: a.w, h: a.h } : {}), n: Math.max(1, cardRef.current?.steps.length ?? 1) })
      } catch (e) { toast((e as Error)?.message || '사진을 올리지 못했어요') }
      setUploading((n) => n - 1)
    }
    const cur = cardRef.current
    if (made.length && cur) await save({ photos: [...cur.photos.map(strip), ...made] }, { photo_count: cur.photos.length + made.length })
  }

  const linked = card?.dev_status === 'submitted' || card?.dev_status === 'in_progress'
  const dimmed = !!sheet
  const title = scrolled && card ? card.title : ''

  return (
    <KPage title={title} onClose={onClose} z={150} bg="var(--k-bg)" bodyRef={bodyRef} dim={dimmed}
      right={<>
        <GlassCircle icon="share" label="공유" onClick={() => void share()} iconSize={20} />
        <GlassCircle icon="dots" label="더 보기" onClick={() => card && setSheet('more')} iconSize={20} />
      </>}
      rightGlass={[{ id: 'qa.share', label: '공유', icon: 'share' }, { id: 'qa.more', label: '더 보기', icon: 'dots' }]}
      onTap={(tid) => { if (tid === 'qa.share') void share(); else if (tid === 'qa.more' && card) setSheet('more') }}>
      {(close, pad) => {
        const top = typeof pad.top === 'number' ? `${pad.top}px` : pad.top
        return (
          <div data-qa-page style={{ paddingBottom: `calc(${typeof pad.bottom === 'number' ? `${pad.bottom}px` : pad.bottom} + 28px)` }}>
            <style>{QA_CSS}</style>
            <div ref={coverRef} style={{ transformOrigin: 'top center', willChange: 'transform' }}>
              <QaCover height={0} dark={dark} style={{ height: `calc(${top} + 62px)` }} />
            </div>
            <div style={{ padding: '0 18px', marginTop: -26, position: 'relative' }}>
              <span aria-hidden style={{ width: 52, height: 52, borderRadius: 13, background: 'var(--k-card)', display: 'flex', alignItems: 'center', justifyContent: 'center', boxShadow: '0 0 0 .5px var(--qa-card-line), 0 2px 10px var(--qa-card-drop)' }}>
                <QaPageIcon size={30} dark={dark} />
              </span>
            </div>

            {state === 'gone' ? (
              <div style={{ padding: '40px 24px', textAlign: 'center' }}>
                <div style={{ fontSize: 16, fontWeight: 700 }}>지워졌거나 볼 수 없는 항목이에요</div>
                <button type="button" className="k-press" onClick={close} style={{ marginTop: 16, height: 42, padding: '0 18px', borderRadius: 12, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15, fontWeight: 600 }}>돌아가기</button>
              </div>
            ) : state === 'error' && !card ? (
              <div style={{ padding: '40px 24px', textAlign: 'center' }}>
                <div style={{ fontSize: 16, fontWeight: 700 }}>불러오지 못했어요</div>
                <button type="button" className="k-press" onClick={() => { setState('loading'); void load() }} style={{ marginTop: 16, height: 42, padding: '0 18px', borderRadius: 12, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15, fontWeight: 600 }}>다시 시도</button>
              </div>
            ) : !card ? (
              <PageSkeleton seed={seed} dark={dark} />
            ) : (
              <div className="k-fade">
                <div style={{ padding: '12px 18px 0' }}>
                  <AutoText value={card.title} max={QA_LIMITS.title} label="제목" singleLine
                    style={{ fontSize: 26, fontWeight: 700, lineHeight: 1.3, letterSpacing: -0.6 }}
                    onCommit={(v) => { if (v.trim() && v.trim() !== card.title) void save({ title: v.trim() }) }} />
                </div>

                {/* 작업이 옮긴 칸 알림(사장 '처리되면 완료') */}
                {card.auto && (card.status === 'done' || card.status === 'redo') && (
                  <div className="k-rise" style={{ margin: '12px 18px 0', padding: '10px 12px', borderRadius: 10, background: toneOf(card.status === 'done' ? 'blue' : 'orange', dark).bg, display: 'flex', gap: 8, alignItems: 'flex-start' }}>
                    <span style={{ display: 'flex', color: toneOf(card.status === 'done' ? 'blue' : 'orange', dark).text, paddingTop: 1 }}><TossIcon name={card.status === 'done' ? 'checkCircle' : 'warning'} size={17} /></span>
                    <span style={{ fontSize: 13.5, lineHeight: 1.5, wordBreak: 'keep-all' }}>
                      {card.status === 'done' ? '작업이 끝나서 저절로 ‘작업 완료’로 옮겨졌어요.' : '작업이 실패해서 ‘재수정 요청’으로 옮겨졌어요.'}
                      {card.dev_finished_at && <span style={{ color: 'var(--k-t3)' }}> · {agoLabel(card.dev_finished_at)}</span>}
                      {card.dev_result && <span style={{ display: 'block', marginTop: 4, color: 'var(--k-t2)', whiteSpace: 'pre-wrap' }}>{card.dev_result}</span>}
                    </span>
                  </div>
                )}

                {/* 속성 */}
                <div style={{ padding: '12px 16px 0' }}>
                  <Prop icon="checkCircleLine" label="상태" onClick={() => setSheet('status')}><StatusPill status={card.status} dark={dark} /></Prop>
                  <Prop icon="tag" label="종류" onClick={() => setSheet('kind')}><KindTag kind={card.kind} dark={dark} /></Prop>
                  <Prop icon="phone" label="테스트 기기" onClick={() => setSheet('devices')}>
                    {card.devices.length ? <span style={{ display: 'flex', flexWrap: 'wrap', gap: 4 }}>{card.devices.map((d) => <DeviceTag key={d} device={d} dark={dark} />)}</span> : <Empty />}
                  </Prop>
                  <Prop icon="listLines" label="기능">
                    <AutoText value={card.feature} max={QA_LIMITS.feature} label="기능" singleLine placeholder="비어 있음" style={{ fontSize: 16 }} onCommit={(v) => { if (v.trim() !== card.feature) void save({ feature: v.trim() }) }} />
                  </Prop>
                  <Prop icon="calendar31" label="테스트일">
                    <DateField value={card.test_date} label="테스트일" onChange={(v) => void save({ test_date: v })} />
                  </Prop>
                  {more && <>
                    <Prop icon="enterRight" label="하위 기능">
                      <AutoText value={card.sub_feature} max={QA_LIMITS.feature} label="하위 기능" singleLine placeholder="비어 있음" style={{ fontSize: 16 }} onCommit={(v) => { if (v.trim() !== card.sub_feature) void save({ sub_feature: v.trim() }) }} />
                    </Prop>
                    <Prop icon="inbox" label="출처"><span style={{ fontSize: 15 }}>{QA_SOURCE_LABEL[card.source]}</span></Prop>
                    <Prop icon="robot" label="작업"><span style={{ fontSize: 15, color: card.dev_status ? 'var(--k-t1)' : 'var(--k-t4)' }}>{card.dev_status ? QA_DEV_LABEL[card.dev_status] ?? card.dev_status : '맡기기 전'}</span></Prop>
                    <Prop icon="user" label="만든 사람"><span style={{ fontSize: 15 }}>{card.created_by_name || (card.source === 'manual' ? '—' : '자동')}</span><span style={{ fontSize: 13, color: 'var(--k-t3)', marginLeft: 8 }}>{agoLabel(card.created_at)}</span></Prop>
                  </>}
                  <button type="button" className="qa-prop" onClick={() => setMore((v) => !v)} style={{ color: 'var(--k-t3)', minHeight: 36 }}>
                    <span style={{ display: 'flex', transform: more ? 'rotate(180deg)' : 'none', transition: 'transform .2s ease' }}><TossIcon name="arrowDown" size={14} /></span>
                    <span style={{ fontSize: 14 }}>{more ? '세부 정보 접기' : '세부 정보 더 보기'}</span>
                  </button>
                </div>

                {/* 작업 */}
                {(card.dev_status || (canHand && card.source !== 'dev_inbox')) && (
                  <div style={{ margin: '8px 16px 0', padding: '12px 14px', borderRadius: 12, background: 'var(--qa-box)', display: 'flex', alignItems: 'center', gap: 10 }}>
                    <span style={{ display: 'flex', color: linked ? 'var(--k-blue)' : 'var(--k-t2)' }}>{linked ? <Spinner size={16} color="var(--k-blue)" /> : <TossIcon name="robot" size={20} />}</span>
                    <span style={{ flex: 1, minWidth: 0 }}>
                      <span style={{ display: 'block', fontSize: 14.5, fontWeight: 600 }}>{card.dev_status ? QA_DEV_LABEL[card.dev_status] ?? card.dev_status : '아직 작업으로 넘기지 않았어요'}</span>
                      <span style={{ display: 'block', marginTop: 2, fontSize: 12.5, color: 'var(--k-t3)', lineHeight: 1.45, wordBreak: 'keep-all' }}>
                        {card.handed_at ? `${agoLabel(card.handed_at)} 맡김 · ` : ''}
                        {card.dev_status === 'done' ? (card.dev_finished_at ? `${agoLabel(card.dev_finished_at)} 끝남` : '끝났어요')
                          : card.dev_status === 'failed' || card.dev_status === 'dismissed' ? '다시 맡기면 새 작업으로 넘어가요'
                            : '작업이 끝나면 저절로 \u2018작업 완료\u2019로 옮겨져요'}
                      </span>
                    </span>
                    {canHand && card.source !== 'dev_inbox' && card.can_handoff_state && (
                      <button type="button" className="k-press" onClick={() => setSheet('handoff')}
                        style={{ height: 36, padding: '0 12px', borderRadius: 10, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 14, fontWeight: 600, flexShrink: 0 }}>
                        {card.dev_status ? '다시 맡기기' : '작업 맡기기'}
                      </button>
                    )}
                  </div>
                )}

                {/* 댓글 */}
                <Comments employeeId={employeeId} cardId={card.id} list={comments} canDeleteAny={canHand}
                  onChange={(l) => { setComments(l); const c = cardRef.current; if (c) { const next = { ...c, comment_count: l.length }; setCard(next); onChanged(next) } }} toast={toast} />

                <div style={{ height: .5, background: 'var(--k-line)', margin: '14px 18px 4px' }} />

                {/* 1. 프로젝트 정보 */}
                <Section n={1} title="프로젝트 정보">
                  <div style={{ borderRadius: 10, background: 'var(--qa-box)', padding: '8px 14px' }}>
                    {QA_PROJECT_KEYS.map((k) => (
                      <div key={k} style={{ display: 'flex', alignItems: 'flex-start', gap: 8, minHeight: 36, padding: '6px 0' }}>
                        <span aria-hidden style={{ width: 5, height: 5, borderRadius: 3, background: 'var(--k-t2)', marginTop: 10, flexShrink: 0 }} />
                        <span style={{ fontSize: 15, fontWeight: 600, flexShrink: 0, lineHeight: '24px' }}>{QA_PROJECT_LABEL[k]}:</span>
                        <AutoText value={card.project[k] ?? ''} max={QA_LIMITS.project} label={QA_PROJECT_LABEL[k]} singleLine placeholder={QA_PROJECT_HINT[k]} style={{ fontSize: 16 }}
                          onCommit={(v) => { if (v.trim() !== (card.project[k] ?? '')) void save({ project: { ...card.project, [k]: v.trim() } }) }} />
                      </div>
                    ))}
                  </div>
                </Section>

                {/* 2. 테스트 내용 */}
                <Section n={2} title="테스트 내용" sub="<사진마다 번호 참조>">
                  <LinesEditor value={card.steps} numbered placeholder="무엇을 눌렀고 무엇이 보였는지 한 줄씩" onCommit={(v) => void save({ steps: v })} />
                  <div style={{ display: 'grid', gridTemplateColumns: 'repeat(3, 1fr)', gap: 6, marginTop: 10 }}>
                    {card.photos.map((p, i) => (
                      <button key={p.path} type="button" className="k-press" onClick={() => setViewer(i)} aria-label={`사진 ${p.n}번 보기`}
                        style={{ position: 'relative', aspectRatio: '1', border: 0, padding: 0, borderRadius: 8, overflow: 'hidden', background: 'var(--k-card2)' }}>
                        {p.url
                          // eslint-disable-next-line @next/next/no-img-element -- 저장소 서명 주소(1시간)라 next/image 최적화를 거치지 않는다
                          ? <img src={p.url} alt="" style={{ width: '100%', height: '100%', objectFit: 'cover', display: 'block' }} />
                          : <span style={{ position: 'absolute', inset: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', color: 'var(--k-t4)' }}><TossIcon name="picture" size={22} /></span>}
                        <span style={{ position: 'absolute', left: 5, top: 5, minWidth: 22, height: 22, borderRadius: 11, background: 'rgba(0,0,0,.62)', color: '#FFFFFF', fontSize: 12, fontWeight: 700, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: '0 6px', letterSpacing: 0 }}>{p.n}</span>
                      </button>
                    ))}
                    {Array.from({ length: uploading }, (_, i) => <span key={`u${i}`} className="k-skel" style={{ aspectRatio: '1', borderRadius: 8, display: 'flex', alignItems: 'center', justifyContent: 'center' }}><Spinner size={16} /></span>)}
                    {card.photos.length + uploading < QA_LIMITS.photos && (
                      <button type="button" className="k-press" onClick={() => fileRef.current?.click()} aria-label="사진 추가"
                        style={{ aspectRatio: '1', border: '1px dashed var(--k-line)', borderRadius: 8, background: 'transparent', color: 'var(--k-t3)', display: 'flex', flexDirection: 'column', alignItems: 'center', justifyContent: 'center', gap: 4, fontSize: 12.5 }}>
                        <TossIcon name="camera" size={22} />사진 추가
                      </button>
                    )}
                  </div>
                  <input ref={fileRef} type="file" accept="image/*" multiple hidden onChange={(e) => { const f = e.currentTarget.files; void addPhotos(f); e.currentTarget.value = '' }} />
                </Section>

                {/* 3. 수정 요청 / 의견 */}
                <Section n={3} title="수정 요청 / 의견">
                  <LinesEditor value={card.requests} placeholder="어떻게 고쳐지면 좋을지" onCommit={(v) => void save({ requests: v })} />
                </Section>

                {/* 4. 재확인 결과 */}
                <Section n={4} title="재확인 결과">
                  <div style={{ borderRadius: 10, background: 'var(--qa-box)', padding: '8px 14px 12px' }}>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 40 }}>
                      <span style={{ fontSize: 15, fontWeight: 600, width: 76, flexShrink: 0 }}>테스트 날짜</span>
                      <DateField value={card.recheck.date ?? null} label="재확인 날짜" onChange={(v) => void save({ recheck: { ...card.recheck, date: v } })} />
                    </div>
                    <div style={{ display: 'flex', alignItems: 'center', gap: 8, minHeight: 44 }}>
                      <span style={{ fontSize: 15, fontWeight: 600, width: 76, flexShrink: 0 }}>결과</span>
                      <span style={{ display: 'flex', gap: 6, flexWrap: 'wrap' }}>
                        {QA_RECHECK_RESULTS.map((r) => {
                          const on = card.recheck.result === r
                          const t = toneOf(RECHECK_TONE[r], dark)
                          return (
                            <button key={r} type="button" aria-pressed={on} className="k-press" onClick={() => void save({ recheck: { ...card.recheck, result: on ? null : r } })}
                              style={{ height: 32, padding: '0 12px', borderRadius: 8, border: 0, background: on ? t.tag : 'var(--k-card)', color: on ? t.ink : 'var(--k-t2)', fontSize: 14, fontWeight: on ? 600 : 500,
                                boxShadow: on ? `inset 0 0 0 1.5px ${t.text}` : 'inset 0 0 0 .5px var(--k-line)' }}>{QA_RECHECK_LABEL[r]}</button>
                          )
                        })}
                      </span>
                    </div>
                    <div style={{ display: 'flex', alignItems: 'flex-start', gap: 8, paddingTop: 6 }}>
                      <span style={{ fontSize: 15, fontWeight: 600, width: 76, flexShrink: 0, lineHeight: '24px' }}>메모</span>
                      <AutoText value={card.recheck.memo ?? ''} max={QA_LIMITS.memo} label="재확인 메모" placeholder="다시 해 보니 어땠는지" style={{ fontSize: 16 }}
                        onCommit={(v) => { if (v.trim() !== (card.recheck.memo ?? '')) void save({ recheck: { ...card.recheck, memo: v.trim() } }) }} />
                    </div>
                    {card.status === 'done' && <div style={{ marginTop: 8, fontSize: 12.5, color: 'var(--k-t3)', lineHeight: 1.45, wordBreak: 'keep-all' }}>미해결·부분 해결을 고르면 &lsquo;재수정 요청&rsquo;으로 옮겨요.</div>}
                  </div>
                </Section>

                {/* 원문(이슈·작업함에서 온 카드) */}
                {origin && (
                  <Section title={origin.kind === 'issue' ? '채팅 원문' : '작업함 원문'}>
                    <div style={{ borderRadius: 10, boxShadow: 'inset 0 0 0 .5px var(--k-line)', padding: '10px 14px' }}>
                      <div style={{ fontSize: 12.5, color: 'var(--k-t3)', letterSpacing: 0 }}>{[origin.place, origin.who, origin.at ? `${agoLabel(origin.at)} ${kstTime(origin.at)}` : ''].filter(Boolean).join(' · ')}</div>
                      {origin.text && <div style={{ marginTop: 6, fontSize: 15, lineHeight: 1.55, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{origin.text}</div>}
                      {origin.explanation && <div style={{ marginTop: 8, fontSize: 13.5, lineHeight: 1.5, color: 'var(--k-t2)', whiteSpace: 'pre-wrap' }}>{origin.explanation}</div>}
                    </div>
                  </Section>
                )}

                <div style={{ padding: '18px 18px 0', fontSize: 12, color: 'var(--k-t4)' }}>마지막 수정 {agoLabel(card.updated_at)}</div>
              </div>
            )}

            {sheet === 'status' && card && (
              <KSheet onClose={() => setSheet(null)} title="상태" z={170}>
                {(c) => (
                  <div style={{ padding: '0 0 12px' }}>
                    {linked && <div style={{ padding: '0 20px 6px', fontSize: 12.5, color: 'var(--k-t3)' }}>작업 중이에요. 작업 상태가 바뀌면 그 칸으로 다시 옮겨져요.</div>}
                    {QA_STATUSES.map((s) => (
                      <button key={s} type="button" className="k-row" aria-pressed={card.status === s} onClick={() => { if (s !== card.status) void save({ status: s }, { auto: false }); c() }} style={{ height: 48, padding: '0 20px' }}>
                        <StatusPill status={s as QaStatus} dark={dark} /><span style={{ flex: 1 }} />
                        {card.status === s && <span style={{ display: 'flex', color: 'var(--k-blue)' }}><TossIcon name="check" size={18} /></span>}
                      </button>
                    ))}
                  </div>
                )}
              </KSheet>
            )}
            {sheet === 'kind' && card && (
              <KSheet onClose={() => setSheet(null)} title="종류" z={170}>
                {(c) => (
                  <div style={{ padding: '0 0 12px' }}>
                    {QA_KINDS.map((k) => (
                      <button key={k} type="button" className="k-row" aria-pressed={card.kind === k} onClick={() => { if (k !== card.kind) void save({ kind: k as QaKind }); c() }} style={{ height: 48, padding: '0 20px' }}>
                        <KindTag kind={k} dark={dark} /><span style={{ flex: 1 }} />
                        {card.kind === k && <span style={{ display: 'flex', color: 'var(--k-blue)' }}><TossIcon name="check" size={18} /></span>}
                      </button>
                    ))}
                  </div>
                )}
              </KSheet>
            )}
            {sheet === 'devices' && card && (
              <KSheet onClose={() => setSheet(null)} title="테스트 기기" z={170}>
                {(c) => (
                  <div style={{ padding: '0 16px 16px' }}>
                    <div style={{ fontSize: 12.5, color: 'var(--k-t3)', marginBottom: 10 }}>테스트한 기기를 모두 고르세요</div>
                    <div style={{ display: 'flex', flexWrap: 'wrap', gap: 8 }}>
                      {QA_DEVICES.map((d) => {
                        const on = card.devices.includes(d.key)
                        const t = toneOf(d.tone, dark)
                        return (
                          <button key={d.key} type="button" aria-pressed={on} className="k-press" onClick={() => void save({ devices: on ? card.devices.filter((x) => x !== d.key) : [...card.devices, d.key as QaDevice] })}
                            style={{ height: 38, padding: '0 12px', borderRadius: 10, border: 0, background: on ? t.tag : 'var(--k-chip)', color: on ? t.ink : 'var(--k-t2)', fontSize: 14.5, fontWeight: on ? 600 : 500,
                              display: 'flex', alignItems: 'center', gap: 6, boxShadow: on ? `inset 0 0 0 1.5px ${t.text}` : 'none' }}>
                            {on && <TossIcon name="check" size={14} />}{d.label}
                          </button>
                        )
                      })}
                    </div>
                    <button type="button" className="k-press" onClick={c} style={{ width: '100%', height: 50, marginTop: 18, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15.5, fontWeight: 700 }}>닫기</button>
                  </div>
                )}
              </KSheet>
            )}
            {sheet === 'more' && card && (
              <KSheet onClose={() => setSheet(null)} z={170}>
                {(c) => (
                  <div style={{ padding: '0 0 12px' }}>
                    <MoreRow icon="copy" label="내용 복사" onClick={async () => { c(); toast((await copyToClipboard(qaCardText(card))) ? '내용을 복사했어요' : '복사하지 못했어요') }} />
                    <MoreRow icon="refresh" label="새로 고침" onClick={() => { c(); void load() }} />
                    <div style={{ height: .5, background: 'var(--k-line)', margin: '6px 20px' }} />
                    <MoreRow icon="bin" label="지우기" danger onClick={() => { setSheet('delete') }} />
                  </div>
                )}
              </KSheet>
            )}
            {sheet === 'delete' && card && (
              <KSheet onClose={() => setSheet(null)} z={170}>
                {(c) => (
                  <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
                    <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>이 항목을 지울까요?</div>
                    <div style={{ fontSize: 14, color: 'var(--k-t3)', marginTop: 6, lineHeight: 1.55, whiteSpace: 'pre-line' }}>{card.source === 'manual' ? '보드에서 사라져요.' : '보드에서 사라지고 다시 올라오지 않아요.\n원래 이슈·작업은 그대로예요.'}</div>
                    <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
                      <button type="button" className="k-press" onClick={c} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15.5, fontWeight: 700 }}>취소</button>
                      <button type="button" className="k-press" onClick={async () => {
                        const r = await officeCall(employeeId, 'qa_delete', { id: card.id })
                        if (!r.data?.ok) { toast(r.data?.error ?? '지우지 못했어요'); return }
                        c(); onDeleted(card.id); window.setTimeout(close, 160)
                      }} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-red)', color: '#FFFFFF', fontSize: 15.5, fontWeight: 700 }}>지우기</button>
                    </div>
                  </div>
                )}
              </KSheet>
            )}
            {sheet === 'handoff' && card && (
              <HandoffSheet employeeId={employeeId} card={card} onClose={() => setSheet(null)} toast={toast}
                onDone={(c) => { setCard(c); onChanged(c); toast('작업으로 넘겼어요') }} />
            )}
            {viewer != null && card?.photos[viewer] && (
              <PhotoViewer photo={card.photos[viewer]} maxN={Math.max(1, card.steps.length)} onClose={() => setViewer(null)}
                onNumber={(n) => void save({ photos: card.photos.map((p, i) => strip(i === viewer ? { ...p, n } : p)) })}
                onNote={(note) => void save({ photos: card.photos.map((p, i) => strip(i === viewer ? { ...p, note } : p)) })}
                onDelete={() => { const v = viewer; setViewer(null); void save({ photos: card.photos.filter((_, i) => i !== v).map(strip) }, { photo_count: card.photos.length - 1 }) }} />
            )}
            {toastNode}
          </div>
        )
      }}
    </KPage>
  )
}

// ── 조각 ────────────────────────────────────────────────────────────────────

function Empty() { return <span style={{ fontSize: 15, color: 'var(--k-t4)' }}>비어 있음</span> }

function Prop({ icon, label, onClick, children }: { icon: Parameters<typeof TossIcon>[0]['name']; label: string; onClick?: () => void; children: ReactNode }) {
  const inner = (
    <>
      <span style={{ display: 'flex', alignItems: 'center', gap: 8, width: 112, flexShrink: 0, color: 'var(--k-t3)', alignSelf: 'flex-start', minHeight: 28 }}>
        <TossIcon name={icon} size={16} /><span style={{ fontSize: 14.5 }}>{label}</span>
      </span>
      <span style={{ flex: 1, minWidth: 0, display: 'flex', alignItems: 'center', minHeight: 28 }}>{children}</span>
    </>
  )
  return onClick
    ? <button type="button" className="qa-prop" onClick={onClick}>{inner}</button>
    : <div className="qa-prop" style={{ cursor: 'default' }}>{inner}</div>
}

function Section({ n, title, sub, children }: { n?: number; title: string; sub?: string; children: ReactNode }) {
  return (
    <section style={{ padding: '16px 18px 0' }}>
      <div style={{ display: 'flex', alignItems: 'baseline', gap: 8, flexWrap: 'wrap', marginBottom: 8 }}>
        <span style={{ fontSize: 18, fontWeight: 700, letterSpacing: -0.3 }}>{n ? `${n}. ` : ''}{title}</span>
        {sub && <span style={{ fontSize: 13, color: 'var(--k-t3)' }}>{sub}</span>}
      </div>
      {children}
    </section>
  )
}

function MoreRow({ icon, label, onClick, danger }: { icon: Parameters<typeof TossIcon>[0]['name']; label: string; onClick: () => void; danger?: boolean }) {
  return (
    <button type="button" className="k-row" onClick={onClick} style={{ height: 50, padding: '0 20px', gap: 12 }}>
      <span style={{ display: 'flex', color: danger ? 'var(--k-red)' : 'var(--k-t2)' }}><TossIcon name={icon} size={20} /></span>
      <span style={{ fontSize: 15.5, fontWeight: 500, color: danger ? 'var(--k-red)' : 'var(--k-t1)' }}>{label}</span>
    </button>
  )
}

/** 글 칸(높이 저절로) — 포커스가 빠질 때 onCommit. singleLine = 줄바꿈 대신 저장 */
function AutoText({ value, onCommit, max, label, placeholder, singleLine, style }: {
  value: string; onCommit: (v: string) => void; max: number; label: string; placeholder?: string; singleLine?: boolean; style?: CSSProperties
}) {
  const [v, setV] = useState(value)
  const ref = useRef<HTMLTextAreaElement | null>(null)
  const focused = useRef(false)
  // eslint-disable-next-line react-hooks/set-state-in-effect -- 저장 응답(서버 값)을 칸에 다시 맞춘다 · 쓰는 중이면 그대로
  useEffect(() => { if (!focused.current) setV(value) }, [value])
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${el.scrollHeight}px`
  }, [v])
  return (
    <textarea ref={ref} className="qa-in" rows={1} value={v} maxLength={max} aria-label={label} placeholder={placeholder} enterKeyHint={singleLine ? 'done' : undefined}
      onChange={(e) => setV(singleLine ? e.target.value.replace(/\n/g, ' ') : e.target.value)}
      onFocus={() => { focused.current = true }}
      onBlur={() => { focused.current = false; onCommit(v) }}
      onKeyDown={(e) => { if (singleLine && e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); e.currentTarget.blur() } }}
      style={{ display: 'block', overflow: 'hidden', ...style }} />
  )
}

/** 날짜 칸 — 보이는 꼴은 녹화처럼 MM/DD/YYYY, 누르면 기기 날짜 고르기 */
function DateField({ value, label, onChange }: { value: string | null; label: string; onChange: (v: string | null) => void }) {
  return (
    <span style={{ position: 'relative', display: 'inline-flex', alignItems: 'center', minHeight: 28 }}>
      <span style={{ fontSize: 15.5, color: value ? 'var(--k-t1)' : 'var(--k-t4)', letterSpacing: 0 }}>{value ? usDate(value) : '비어 있음'}</span>
      <input type="date" aria-label={label} value={value ?? ''} onChange={(e) => onChange(e.target.value || null)}
        onClick={(e) => { try { (e.currentTarget as HTMLInputElement & { showPicker?: () => void }).showPicker?.() } catch { /* 지원 안 함 */ } }}
        style={{ position: 'absolute', inset: 0, opacity: 0, width: '100%', fontSize: 16, border: 0, cursor: 'pointer' }} />
    </span>
  )
}

/** 줄 목록(번호 · 점) — Enter = 새 줄 · 빈 줄에서 지우기 = 줄 빼기 · 목록 밖으로 나가면 저장 */
function LinesEditor({ value, numbered, placeholder, onCommit }: { value: string[]; numbered?: boolean; placeholder: string; onCommit: (v: string[]) => void }) {
  const [lines, setLines] = useState<string[]>(value.length ? value : [''])
  const wrap = useRef<HTMLDivElement | null>(null)
  const focusAt = useRef<{ i: number; end: boolean } | null>(null)
  const inside = useRef(false)
  // eslint-disable-next-line react-hooks/set-state-in-effect -- 저장 응답(서버 값)을 줄에 다시 맞춘다 · 쓰는 중이면 그대로
  useEffect(() => { if (!inside.current) setLines(value.length ? value : ['']) }, [value])
  useLayoutEffect(() => {
    const f = focusAt.current
    if (!f) return
    focusAt.current = null
    const el = wrap.current?.querySelectorAll('textarea')[f.i] as HTMLTextAreaElement | undefined
    if (el) { el.focus(); const n = f.end ? el.value.length : 0; el.setSelectionRange(n, n) }
  })
  const commit = (ls: string[]) => {
    const clean = ls.map((x) => x.trim()).filter(Boolean)
    if (clean.join('\n') !== value.join('\n')) onCommit(clean)
  }
  return (
    <div ref={wrap} onFocus={() => { inside.current = true }}
      onBlur={(e) => { if (!wrap.current?.contains(e.relatedTarget as Node | null)) { inside.current = false; commit(lines) } }}>
      {lines.map((ln, i) => (
        <div key={i} style={{ display: 'flex', alignItems: 'flex-start', gap: 6, minHeight: 30 }}>
          <span aria-hidden style={{ width: 22, flexShrink: 0, fontSize: 16, lineHeight: '24px', color: 'var(--k-t2)', textAlign: numbered ? 'right' : 'center', letterSpacing: 0, paddingTop: 3 }}>{numbered ? `${i + 1}.` : '•'}</span>
          <LineText value={ln} placeholder={i === 0 && lines.length === 1 ? placeholder : ''} label={`${numbered ? `${i + 1}번` : `${i + 1}째`} 줄`}
            onChange={(t) => setLines((ls) => ls.map((x, j) => (j === i ? t : x)))}
            onEnter={() => { if (lines.length >= QA_LIMITS.lines) return; focusAt.current = { i: i + 1, end: false }; setLines((ls) => [...ls.slice(0, i + 1), '', ...ls.slice(i + 1)]) }}
            onBackEmpty={() => { if (lines.length <= 1) return; focusAt.current = { i: Math.max(0, i - 1), end: true }; setLines((ls) => ls.filter((_, j) => j !== i)) }} />
        </div>
      ))}
    </div>
  )
}

function LineText({ value, placeholder, label, onChange, onEnter, onBackEmpty }: { value: string; placeholder: string; label: string; onChange: (v: string) => void; onEnter: () => void; onBackEmpty: () => void }) {
  const ref = useRef<HTMLTextAreaElement | null>(null)
  useLayoutEffect(() => {
    const el = ref.current
    if (!el) return
    el.style.height = 'auto'
    el.style.height = `${el.scrollHeight}px`
  }, [value])
  return (
    <textarea ref={ref} className="qa-in" rows={1} value={value} maxLength={QA_LIMITS.line} aria-label={label} placeholder={placeholder}
      onChange={(e) => onChange(e.target.value.replace(/\n/g, ' '))}
      onKeyDown={(e) => {
        if (e.nativeEvent.isComposing) return
        if (e.key === 'Enter') { e.preventDefault(); onEnter() }
        else if (e.key === 'Backspace' && !value) { e.preventDefault(); onBackEmpty() }
      }}
      style={{ display: 'block', overflow: 'hidden', paddingTop: 3, paddingBottom: 3 }} />
  )
}

function Comments({ employeeId, cardId, list, canDeleteAny, onChange, toast }: {
  employeeId: string; cardId: string; list: QaComment[]; canDeleteAny: boolean; onChange: (l: QaComment[]) => void; toast: (t: string) => void
}) {
  const [text, setText] = useState('')
  const [busy, setBusy] = useState(false)
  const send = async () => {
    const body = text.trim()
    if (!body || busy) return
    setBusy(true)
    const r = await officeCall<{ comments: QaComment[] }>(employeeId, 'qa_comment', { card_id: cardId, body })
    setBusy(false)
    if (r.data?.ok) { onChange(r.data.comments); setText('') } else toast(r.data?.error ?? '댓글을 올리지 못했어요')
  }
  const del = async (id: string) => {
    const r = await officeCall<{ comments: QaComment[] }>(employeeId, 'qa_comment_delete', { id })
    if (r.data?.ok) onChange(r.data.comments); else toast(r.data?.error ?? '지우지 못했어요')
  }
  return (
    <div style={{ padding: '12px 18px 0' }}>
      {list.map((c) => (
        <div key={c.id} className="k-rise" style={{ display: 'flex', gap: 10, padding: '6px 0' }}>
          <KAvatar name={c.author_name} seed={c.author_id} size={26} />
          <div style={{ flex: 1, minWidth: 0 }}>
            <div style={{ display: 'flex', alignItems: 'baseline', gap: 6 }}>
              <span style={{ fontSize: 14, fontWeight: 600 }}>{c.author_name || '사내 계정'}</span>
              <span style={{ fontSize: 12, color: 'var(--k-t3)', letterSpacing: 0 }}>{agoLabel(c.created_at)}</span>
              <span style={{ flex: 1 }} />
              {(c.mine || canDeleteAny) && <button type="button" onClick={() => void del(c.id)} style={{ border: 0, background: 'transparent', color: 'var(--k-t4)', fontSize: 12.5, padding: '2px 4px', cursor: 'pointer' }}>지우기</button>}
            </div>
            <div style={{ marginTop: 2, fontSize: 15, lineHeight: 1.5, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{c.body}</div>
          </div>
        </div>
      ))}
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, minHeight: 44 }}>
        <span aria-hidden style={{ width: 26, height: 26, borderRadius: 13, background: 'var(--k-card2)', color: 'var(--k-t3)', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}><TossIcon name="user" size={15} /></span>
        <input {...glassField('field')} className="qa-in" value={text} onChange={(e) => setText(e.target.value)} maxLength={QA_LIMITS.comment} placeholder="댓글 추가" aria-label="댓글 추가" enterKeyHint="send"
          onKeyDown={(e) => { if (e.key === 'Enter' && !e.nativeEvent.isComposing) { e.preventDefault(); void send() } }} />
        {text.trim() && (
          <button type="button" aria-label="댓글 올리기" className="k-press" onClick={() => void send()} disabled={busy}
            style={{ width: 32, height: 32, borderRadius: 16, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', display: 'flex', alignItems: 'center', justifyContent: 'center', flexShrink: 0 }}>
            {busy ? <Spinner size={12} color="#FFFFFF" /> : <TossIcon name="arrowUp" size={16} />}
          </button>
        )}
      </div>
    </div>
  )
}

function HandoffSheet({ employeeId, card, onClose, onDone, toast }: { employeeId: string; card: QaCard; onClose: () => void; onDone: (c: QaCard) => void; toast: (t: string) => void }) {
  const base = qaCardText(card)
  const [text, setText] = useState(base)
  const [busy, setBusy] = useState(false)
  return (
    <KSheet onClose={onClose} title={card.dev_status ? '다시 맡기기' : '작업 맡기기'} z={170} height={0.82}>
      {(close) => (
        <div style={{ padding: '0 16px 16px' }}>
          <div style={{ fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5, wordBreak: 'keep-all' }}>
            {card.source === 'issue' ? '이 이슈를 작업함으로 넘겨요.' : '이 내용을 작업함으로 넘겨요.'} 작업이 끝나면 이 카드가 저절로 &lsquo;작업 완료&rsquo;로 옮겨져요.
          </div>
          <div style={{ marginTop: 12, borderRadius: 12, background: 'var(--k-input)', padding: '10px 12px' }}>
            <textarea className="qa-in" value={text} onChange={(e) => setText(e.target.value)} maxLength={QA_LIMITS.edited} rows={12} aria-label="작업 지시 내용" style={{ fontSize: 16, lineHeight: 1.55 }} />
          </div>
          <div style={{ display: 'flex', gap: 8, marginTop: 14 }}>
            <button type="button" className="k-press" onClick={close} style={{ flex: 1, height: 52, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 16, fontWeight: 700 }}>취소</button>
            <button type="button" className="k-press" disabled={busy || !text.trim()} onClick={async () => {
              setBusy(true)
              const edited = text.trim() !== base.trim() ? text.trim() : undefined
              const r = await officeCall<{ card: QaCard | null }>(employeeId, 'qa_handoff', { id: card.id, ...(edited ? { edited } : {}) }, 30_000)
              setBusy(false)
              if (r.data?.ok && r.data.card) { onDone(r.data.card); close() } else toast(r.data?.error ?? '넘기지 못했어요')
            }} style={{ flex: 2, height: 52, borderRadius: 14, border: 0, background: 'var(--k-mine)', color: '#FFFFFF', fontSize: 16, fontWeight: 700, opacity: busy || !text.trim() ? 0.5 : 1, display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 8 }}>
              {busy && <Spinner size={14} color="#FFFFFF" />}맡기기
            </button>
          </div>
        </div>
      )}
    </KSheet>
  )
}

/** 사진 크게 보기 — 화면 전체라 네이티브 유리를 숨긴다(밑 판 '뒤로'가 눌리지 않게) */
function PhotoViewer({ photo, maxN, onClose, onNumber, onNote, onDelete }: {
  photo: QaPhoto; maxN: number; onClose: () => void; onNumber: (n: number) => void; onNote: (note: string) => void; onDelete: () => void
}) {
  const { cls, dark } = useChatTheme()
  const [out, leave] = useLeave(onClose, 220)
  const [note, setNote] = useState(photo.note ?? '')
  const [confirm, setConfirm] = useState(false)
  useBackHandler(!out, leave)
  useNativeGlass({ dark, hidden: true }, noGlass)
  const nums = Array.from({ length: Math.max(maxN, photo.n) }, (_, i) => i + 1)
  if (typeof document === 'undefined') return null
  return createPortal(
    <div className={cls} role="dialog" aria-modal="true" data-pull-refresh-ignore data-native-nav-blocked="true"
      style={{ position: 'fixed', inset: 0, zIndex: 175, background: 'rgba(0,0,0,.96)', display: 'flex', flexDirection: 'column', color: '#FFFFFF', animation: out ? 'kFadeOut .22s ease forwards' : 'kFade .22s ease both' }}>
      <style>{QA_CSS}</style>
      <div style={{ display: 'flex', alignItems: 'center', gap: 10, padding: 'max(var(--k-st), 8px) 16px 8px' }}>
        <GlassCircle native={false} icon="close" label="닫기" onClick={leave} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
        <div style={{ flex: 1, textAlign: 'center', fontSize: 15, fontWeight: 700 }}>사진 {photo.n}번</div>
        <GlassCircle native={false} icon="bin" label="사진 빼기" onClick={() => setConfirm(true)} iconSize={20} color="#FFFFFF" style={{ background: 'rgba(255,255,255,.14)' }} />
      </div>
      <div style={{ flex: 1, minHeight: 0, display: 'flex', alignItems: 'center', justifyContent: 'center', padding: 12 }}>
        {photo.url
          // eslint-disable-next-line @next/next/no-img-element -- 저장소 서명 주소
          ? <img src={photo.url} alt={photo.note || `사진 ${photo.n}번`} style={{ maxWidth: '100%', maxHeight: '100%', objectFit: 'contain', borderRadius: 4 }} />
          : <Spinner size={22} color="#FFFFFF" />}
      </div>
      <div style={{ padding: '10px 16px calc(var(--k-sb) + 14px)' }}>
        <div style={{ fontSize: 12.5, color: 'rgba(255,255,255,.6)', marginBottom: 8 }}>테스트 내용 몇 번 줄의 사진인가요?</div>
        <div style={{ display: 'flex', gap: 6, overflowX: 'auto', scrollbarWidth: 'none' }}>
          {nums.map((n) => (
            <button key={n} type="button" aria-pressed={photo.n === n} className="k-press" onClick={() => onNumber(n)}
              style={{ minWidth: 38, height: 34, borderRadius: 17, border: 0, background: photo.n === n ? '#3182F6' : 'rgba(255,255,255,.14)', color: '#FFFFFF', fontSize: 14, fontWeight: photo.n === n ? 700 : 500, letterSpacing: 0, flexShrink: 0 }}>{n}</button>
          ))}
        </div>
        <div style={{ marginTop: 10, height: 44, borderRadius: 12, background: 'rgba(255,255,255,.12)', display: 'flex', alignItems: 'center', padding: '0 12px' }}>
          <input value={note} onChange={(e) => setNote(e.target.value)} onBlur={() => { if (note.trim() !== (photo.note ?? '')) onNote(note.trim()) }} maxLength={QA_LIMITS.photoNote}
            placeholder="사진 설명(선택)" aria-label="사진 설명" style={{ flex: 1, minWidth: 0, border: 0, outline: 'none', background: 'transparent', color: '#FFFFFF', fontSize: 16 }} />
        </div>
      </div>
      {confirm && (
        <KSheet onClose={() => setConfirm(false)} z={190}>
          {(c) => (
            <div style={{ padding: '6px 22px 16px', textAlign: 'center' }}>
              <div style={{ fontSize: 17, fontWeight: 700, marginTop: 6 }}>이 사진을 뺄까요?</div>
              <div style={{ display: 'flex', gap: 8, marginTop: 18 }}>
                <button type="button" className="k-press" onClick={c} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-card2)', color: 'var(--k-t1)', fontSize: 15.5, fontWeight: 700 }}>취소</button>
                <button type="button" className="k-press" onClick={() => { c(); window.setTimeout(onDelete, 120) }} style={{ flex: 1, height: 50, borderRadius: 14, border: 0, background: 'var(--k-red)', color: '#FFFFFF', fontSize: 15.5, fontWeight: 700 }}>빼기</button>
              </div>
            </div>
          )}
        </KSheet>
      )}
    </div>,
    document.body,
  )
}

/** 뼈대(녹화: 카드 누름 → 회색 줄 → 내용) — 보드 카드 값이 있으면 제목·상태는 먼저 보인다 */
function PageSkeleton({ seed, dark }: { seed: QaCardSummary | null; dark: boolean }) {
  return (
    <div aria-busy="true" aria-label="불러오는 중" style={{ padding: '14px 18px 0' }}>
      {seed ? <div style={{ fontSize: 26, fontWeight: 700, lineHeight: 1.3, letterSpacing: -0.6 }}>{seed.title}</div> : <span className="k-skel" style={{ display: 'block', height: 30, width: '70%', borderRadius: 6 }} />}
      <div style={{ marginTop: 16, display: 'flex', flexDirection: 'column', gap: 14 }}>
        <span style={{ display: 'flex', gap: 10, alignItems: 'center' }}><span className="k-skel" style={{ width: 90, height: 16, borderRadius: 4 }} />{seed ? <StatusPill status={seed.status} dark={dark} /> : <span className="k-skel" style={{ width: 80, height: 22, borderRadius: 11 }} />}</span>
        {seed ? <span style={{ display: 'flex', gap: 10, alignItems: 'center' }}><span className="k-skel" style={{ width: 90, height: 16, borderRadius: 4 }} /><KindTag kind={seed.kind} dark={dark} /></span> : null}
        {[0, 1, 2, 3].map((i) => <span key={i} className="k-skel" style={{ height: 16, width: `${80 - i * 12}%`, borderRadius: 4 }} />)}
      </div>
    </div>
  )
}
