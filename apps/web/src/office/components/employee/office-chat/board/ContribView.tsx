'use client'

/**
 * 노션 판 '기여도' 칸(261208 사장 — "기여 항목 이사진별 그래프 · 활동 성과지표 · 실제 투여한 인력금 요약").
 *  데이터 = office_board_briefs.overview.contrib(카톡 글·할 일 판·타임라인에서 계산한 숫자 + 대화 근거로 고른 성과지표·인력비).
 *  위에서부터: 요약 → 큰 숫자 4칸 → 이사진별 일 처리(완료·진행 중 막대) → 활동량(글 수/활동일) → 달마다 활동(열 지도)
 *            → 분야별 일(표 겸 열 지도) → 이사진별 성과지표(칩으로 사람 고르기) → 인력금 → 숫자 표(접기). ※ 261222 금액 숨김(SHOW_WON) — 인력금·돈 칸은 지금 안 보인다.
 *  인력금(261208 사장 '일당 말고 실제 인건비 — 개발사 인건비 같은 게 전혀 안 잡혀 있음'):
 *   이사별 = 본인 노동(일한 날 × KOSA 직무 단가) + 회사·전문 인력(이사 회사 직원이 한 일 · 이사가 직접 한 사회·콘텐츠 시장가).
 *   항목마다 측정/추정/금액 없음 표시 — 추정은 실제 숫자를 받으면 바꾼다(계산은 스크립트, 화면은 보여 주기만).
 *  그래프 규칙: 색은 판의 상태색(완료 초록·진행 파랑, 밝은/어두운 판 따로 검사)·크기는 파랑 한 색 단계 · 글자는 글자색만 · 누르면(마우스는 올리면) 그 칸 숫자를 보여 준다.
 */
import { useMemo, useState } from 'react'

export type ContribPerson = {
  person: string; role: string; title: string; period: string; left?: boolean
  msgs: number; days: number; first: string | null; last: string | null
  monthly: number[]; todo: { done: number; doing: number; open: number; dropped: number }
  area: number[]; asked: number; events: number
  labor?: PersonLabor; labor_won?: number
  kpis: Array<{ label: string; value: string; date?: string; note?: string }>
}
export type LaborItem = { item: string; basis: string; won: number | null; kind: '측정' | '추정' | '금액 없음'; src: string }
export type PersonLabor = {
  role: string; rate: number; org: string | null; full_days: number; half_days: number; work_days: number
  own_won: number; items: LaborItem[]; items_won: number; total_won: number
}
export type ContribPaid = { item: string; who: string; amount: string; period: string; won: number | null; sure: boolean; note?: string }
export type Contrib = {
  as_of: string; basis: string; summary?: string; msgs_total?: number
  months: string[]; areas: string[]; people: ContribPerson[]
  labor: {
    exec_total: number; paid: ContribPaid[]; paid_total: number; notes: string[]
    method?: string[]; rates?: Array<{ role: string; daily: number; monthly: number }>; rate_src?: string
    own_total?: number; org_total?: number; support?: Array<{ who: string; item: string; note: string }>
    rate?: number; rate_note?: string
  }
}
/** 옛 모양(labor_won 하나)도 읽는다 — 화면이 먼저 배포되거나 숫자가 먼저 바뀌어도 안 깨지게 */
const lab = (p: ContribPerson): PersonLabor => p.labor ?? { role: '', rate: 0, org: null, full_days: 0, half_days: p.days, work_days: p.days, own_won: p.labor_won ?? 0, items: [], items_won: 0, total_won: p.labor_won ?? 0 }

const CSS = `
.ob-viz { --v-done: #1F9E6E; --v-doing: #3182F6; --v-bar: #3182F6; --v-own: #3182F6; --v-org: #F47230; --v-h0: var(--k-card2); --v-h1: #cce3fd; --v-h2: #84b9f3; --v-h3: #338ced; --v-h4: #1b64be; --v-h5: #0e3d7e; --v-i1: #191919; --v-i2: #191919; --v-i3: #FFFFFF; --v-i4: #FFFFFF; --v-i5: #FFFFFF; }
.oc-night .ob-viz { --v-done: #22B07D; --v-doing: #4A9DFF; --v-bar: #4A9DFF; --v-own: #4A9DFF; --v-org: #E76624; --v-h0: var(--k-card2); --v-h1: #0f4a96; --v-h2: #1b64be; --v-h3: #338ced; --v-h4: #84b9f3; --v-h5: #cce3fd; --v-i1: #FFFFFF; --v-i2: #FFFFFF; --v-i3: #FFFFFF; --v-i4: #0B0F15; --v-i5: #0B0F15; }
.ob-viz .v-lg { display: flex; flex-wrap: wrap; gap: 12px; font-size: 12.5px; color: var(--k-t2); font-weight: 600; }
.ob-viz .v-lg i { display: inline-block; width: 10px; height: 10px; border-radius: 3px; margin-right: 5px; vertical-align: -1px; }
.ob-viz .v-row { display: grid; grid-template-columns: 62px 1fr auto; align-items: center; gap: 8px; width: 100%; padding: 6px 0; border: 0; background: transparent; text-align: left; border-radius: 8px; }
.ob-viz .v-row.on { background: var(--k-glass-press); }
.ob-viz .v-name { font-size: 13.5px; font-weight: 600; color: var(--k-t1); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.ob-viz .v-name small { display: block; font-size: 11px; font-weight: 600; color: var(--k-t3); }
.ob-viz .v-track { display: flex; gap: 2px; height: 10px; min-width: 0; }
.ob-viz .v-seg { height: 10px; min-width: 2px; }
.ob-viz .v-seg:last-child { border-radius: 0 4px 4px 0; }
.ob-viz .v-num { font-size: 12.5px; font-weight: 600; color: var(--k-t2); font-variant-numeric: tabular-nums; white-space: nowrap; }
.ob-viz .v-read { margin-top: 8px; min-height: 36px; padding: 8px 12px; border-radius: 10px; background: var(--k-card2); font-size: 12.5px; line-height: 1.45; color: var(--k-t2); }
.ob-viz .v-read b { color: var(--k-t1); }
.ob-viz .v-heat { display: grid; gap: 2px; align-items: center; }
.ob-viz .v-cell { aspect-ratio: 1; border-radius: 3px; border: 0; padding: 0; }
.ob-viz .v-cell.on { outline: 2px solid var(--k-t1); outline-offset: 1px; }
.ob-viz .v-grid { display: grid; grid-template-columns: 50px repeat(8, minmax(0, 1fr)); gap: 2px; }
.ob-viz .v-gc { height: 30px; border-radius: 5px; display: flex; align-items: center; justify-content: center; font-size: 12px; font-weight: 700; font-variant-numeric: tabular-nums; border: 0; padding: 0; }
.ob-viz .v-gh { font-size: 10.5px; font-weight: 700; color: var(--k-t3); text-align: center; letter-spacing: -0.4px; white-space: nowrap; overflow: hidden; }
.ob-viz .v-tile { border-radius: 12px; background: var(--k-card2); padding: 10px 12px; min-width: 0; }
.ob-viz .v-tile .k { font-size: 12px; color: var(--k-t3); font-weight: 600; }
.ob-viz .v-tile .v { margin-top: 3px; font-size: 17px; font-weight: 700; color: var(--k-t1); word-break: keep-all; letter-spacing: -0.4px; }
.ob-viz .v-tile .n { margin-top: 3px; font-size: 11.5px; color: var(--k-t3); line-height: 1.4; word-break: keep-all; }
.ob-viz .v-tg { display: flex; gap: 6px; }
.ob-viz .v-tg button { height: 30px; padding: 0 12px; border: 0; border-radius: 999px; background: var(--k-chip); color: var(--k-t2); font-size: 13px; font-weight: 600; }
.ob-viz .v-tg button.on { background: var(--k-t1); color: var(--k-bg); font-weight: 700; }
.ob-viz table { width: 100%; border-collapse: collapse; font-size: 12.5px; font-variant-numeric: tabular-nums; }
.ob-viz th { text-align: right; font-weight: 700; color: var(--k-t3); padding: 6px 4px; border-bottom: .5px solid var(--k-line); white-space: nowrap; }
.ob-viz td { text-align: right; color: var(--k-t1); padding: 7px 4px; border-bottom: .5px solid var(--k-line); white-space: nowrap; }
.ob-viz th:first-child, .ob-viz td:first-child { text-align: left; }
.ob-viz .v-badge { display: inline-block; height: 18px; padding: 0 5px; border-radius: 5px; font-size: 11px; font-weight: 700; line-height: 18px; background: var(--k-chip); color: var(--k-t2); }
.ob-viz .v-badge.sure { background: var(--k-hit); color: var(--k-t1); }
.ob-viz .v-li { padding: 10px 0; border-top: .5px solid var(--k-line); }
.ob-viz .v-li:first-child { border-top: 0; }
.ob-viz .v-li .t { display: flex; align-items: center; gap: 6px; }
.ob-viz .v-li .t > span:first-child { flex: 1; min-width: 0; font-size: 14px; font-weight: 600; color: var(--k-t1); word-break: keep-all; }
.ob-viz .v-li .w { font-size: 14px; font-weight: 700; color: var(--k-t1); font-variant-numeric: tabular-nums; white-space: nowrap; }
.ob-viz .v-li .b { margin-top: 3px; font-size: 12.5px; color: var(--k-t2); line-height: 1.45; word-break: keep-all; }
.ob-viz .v-li .s { margin-top: 2px; font-size: 12px; color: var(--k-t3); line-height: 1.45; word-break: keep-all; }
`

/**
 * 금액 보이기 — 261222 사장 "기여도는 일단 금액은 숨겨줘" → 끔.
 *  끄면: 돈 타일 2칸 · 사람별 '인건비' 칸 · 인력금 칸 통째 · 숫자 표의 금액 3칸 · 요약의 '인력금' 문단 · 성과지표 속 금액 조각을 안 보인다. 다시 켤 땐 true.
 */
const SHOW_WON = false
/** 금액 낌새(…원 · 3천만 · 1억 · 110만) */
const MONEY_RX = /\d[\d,.]*\s*(?:억|천만|만|천)\s*원?|\d[\d,.]*\s*원/
/** ' · ' 로 나뉜 조각 중 금액 조각을 뺀다(다 금액이면 '') */
const dropWon = (t: string | undefined) => (t ?? '').split(/\s*·\s*/).filter((x) => x && !MONEY_RX.test(x)).join(' · ')
/** 요약 — '인력금' 문단부터 끝까지 빼고, 남은 글의 금액 괄호는 지우고 그 밖 금액은 가린다 */
const summaryNoWon = (t: string) => t.split(/\n\s*인력금/)[0]
  .replace(/\s*\([^()]*\)/g, (m) => (MONEY_RX.test(m) ? '' : m))
  .replace(new RegExp(MONEY_RX.source, 'g'), '••')
  .trim()
const wonExact = (n: number) => `${n.toLocaleString()}원`
const won = (n: number, approx = false) => {
  let man = Math.round(n / 10000)
  if (approx && man >= 1000) man = Math.round(man / 10) * 10
  if (man >= 10000) { const eok = Math.floor(man / 10000); const rest = man % 10000; return `${eok}억${rest ? ` ${rest.toLocaleString()}만` : ''}원` }
  return `${man.toLocaleString()}만원`
}
const ym = (s: string) => `${s.slice(2, 4)}.${Number(s.slice(5, 7))}`
const AREA_SHORT = ['개발', '기획', '마케팅', '영업', '행사', '운영', '재무', '기타']
/** 달마다 글 수 → 단계(0 = 없음). 대표가 달 700개 넘게 쓰고 신입은 한 자리라 넓게 자른다 */
const monthStep = (n: number) => (n <= 0 ? 0 : n < 20 ? 1 : n < 80 ? 2 : n < 200 ? 3 : n < 400 ? 4 : 5)
const areaStep = (n: number) => (n <= 0 ? 0 : n < 5 ? 1 : n < 15 ? 2 : n < 30 ? 3 : n < 60 ? 4 : 5)
const heatBg = (s: number) => `var(--v-h${s})`
/** 칸 글자색 — 밝은 판은 진한 칸에 흰 글자, 어두운 판은 밝은 칸에 검은 글자(단계별 변수) */
const heatInk = (s: number) => (s === 0 ? 'var(--k-t4)' : `var(--v-i${s})`)

export function ContribView({ c }: { c: Contrib | undefined }) {
  const [barOn, setBarOn] = useState<string | null>(null)
  const [actKind, setActKind] = useState<'msgs' | 'days'>('msgs')
  const [actOn, setActOn] = useState<string | null>(null)
  const [cell, setCell] = useState<{ p: string; i: number } | null>(null)
  const [gcell, setGcell] = useState<{ p: string; i: number } | null>(null)
  const [who, setWho] = useState<string | null>(null)
  const [laborOn, setLaborOn] = useState<string | null>(null)
  const [laborSel, setLaborSel] = useState<string | null>(null)

  const people = c?.people ?? []
  const byDone = useMemo(() => [...people].sort((a, b) => (b.todo.done + b.todo.doing) - (a.todo.done + a.todo.doing)), [people])
  const byAct = useMemo(() => [...people].sort((a, b) => b[actKind] - a[actKind]), [people, actKind])
  const byLabor = useMemo(() => [...people].sort((a, b) => lab(b).total_won - lab(a).total_won), [people])
  if (!c || !people.length) return <div className="ob-empty" style={{ textAlign: 'center', padding: '40px 20px' }}>아직 계산된 기여도가 없어요</div>

  const maxTodo = Math.max(1, ...people.map((p) => p.todo.done + p.todo.doing))
  const maxAct = Math.max(1, ...people.map((p) => p[actKind]))
  const maxLabor = Math.max(1, ...people.map((p) => lab(p).total_won))
  const ownTotal = c.labor.own_total ?? c.labor.exec_total
  const orgTotal = c.labor.org_total ?? 0
  const totalDone = people.reduce((a, p) => a + p.todo.done, 0)
  const totalMsgs = people.reduce((a, p) => a + p.msgs, 0)
  const sel = people.find((p) => p.person === (who ?? people[0].person)) ?? people[0]
  const barP = people.find((p) => p.person === barOn)
  const actP = people.find((p) => p.person === actOn)
  const laborP = people.find((p) => p.person === laborOn)
  const lsel = people.find((p) => p.person === laborSel) ?? byLabor[0]
  const L = lab(lsel)
  const cellP = cell ? people.find((p) => p.person === cell.p) : null
  const gcellP = gcell ? people.find((p) => p.person === gcell.p) : null
  const months = c.months
  const yearMarks = months.map((m, i) => (i === 0 || m.endsWith('-01') || i === months.length - 1 ? i : -1)).filter((i) => i >= 0)
  const hover = (set: (v: string | null) => void, v: string) => ({ onMouseEnter: () => set(v), onFocus: () => set(v), onClick: () => set(v) })

  return (
    <div className="ob-viz">
      <style>{CSS}</style>
      {c.summary && (
        <div className="ob-card" style={{ padding: '16px 18px' }}>
          <div className="ob-h">기여도 요약 · {c.as_of.slice(2).replace(/-/g, '.')} 기준</div>
          <div className="ob-p" style={{ marginTop: 8, fontSize: 14, whiteSpace: 'pre-line' }}>{SHOW_WON ? c.summary : summaryNoWon(c.summary)}</div>
          <div style={{ marginTop: 10, fontSize: 12, color: 'var(--k-t3)', lineHeight: 1.45 }}>근거 · {c.basis}</div>
        </div>
      )}

      <div className="ob-card" style={{ padding: 12, display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8 }}>
        <div className="v-tile"><div className="k">끝낸 일</div><div className="v">{totalDone.toLocaleString()}건</div><div className="n">할 일 판 완료 기준</div></div>
        <div className="v-tile"><div className="k">이사진 글</div><div className="v">{totalMsgs.toLocaleString()}개</div><div className="n">{c.msgs_total ? `단톡방 전체 ${c.msgs_total.toLocaleString()}개 중` : `이사진 ${people.length}명`}</div></div>
        {SHOW_WON && <>
        <div className="v-tile"><div className="k">실제 인력비</div><div className="v">약 {won(c.labor.paid_total, true)}</div><div className="n">직원·알바·외주(추정 포함)</div></div>
        <div className="v-tile"><div className="k">이사진 투입 인건비</div><div className="v">약 {won(c.labor.exec_total, true)}</div><div className="n">본인 노동 + 회사·전문 인력(받은 돈 없음)</div></div>
        </>}
      </div>

      {/* 이사진별 일 처리 — 가로 쌓은 막대(완료·진행 중) */}
      <div className="ob-card" style={{ padding: '14px 16px' }}>
        <div style={{ display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 8 }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>이사진별 일 처리</div>
          <div className="v-lg"><span><i style={{ background: 'var(--v-done)' }} />완료</span><span><i style={{ background: 'var(--v-doing)' }} />진행 중</span></div>
        </div>
        <div style={{ marginTop: 8 }} onMouseLeave={() => setBarOn(null)}>
          {byDone.map((p) => {
            const w = (n: number) => `${(n / maxTodo) * 100}%`
            return (
              <button key={p.person} type="button" className={`v-row${barOn === p.person ? ' on' : ''}`} {...hover(setBarOn, p.person)}
                aria-label={`${p.person} 완료 ${p.todo.done}건, 진행 중 ${p.todo.doing}건`}>
                <span className="v-name">{p.person}<small>{p.role}</small></span>
                <span className="v-track">
                  {p.todo.done > 0 && <span className="v-seg" style={{ width: w(p.todo.done), background: 'var(--v-done)' }} />}
                  {p.todo.doing > 0 && <span className="v-seg" style={{ width: w(p.todo.doing), background: 'var(--v-doing)' }} />}
                </span>
                <span className="v-num">{p.todo.done}{p.todo.doing > 0 ? ` · ${p.todo.doing}` : ''}</span>
              </button>
            )
          })}
        </div>
        <div className="v-read">
          {barP ? <><b>{barP.person}</b> · 완료 <b>{barP.todo.done}</b> · 진행 중 <b>{barP.todo.doing}</b> · 요청 {barP.todo.open} · 보류 {barP.todo.dropped} · 남에게 맡긴 일 {barP.asked}</>
            : '막대를 누르면 요청·보류·맡긴 일까지 보여요'}
        </div>
      </div>

      {/* 활동량 — 글 수 / 활동일 (한 번에 한 가지 잣대) */}
      <div className="ob-card" style={{ padding: '14px 16px' }}>
        <div style={{ display: 'flex', alignItems: 'center', justifyContent: 'space-between', gap: 8 }}>
          <div style={{ fontSize: 15, fontWeight: 700 }}>활동량</div>
          <div className="v-tg" role="tablist" aria-label="잣대">
            {([['msgs', '글 수'], ['days', '활동일']] as const).map(([k, l]) => (
              <button key={k} type="button" role="tab" aria-selected={actKind === k} className={actKind === k ? 'on' : ''} onClick={() => setActKind(k)}>{l}</button>
            ))}
          </div>
        </div>
        <div style={{ marginTop: 8 }} onMouseLeave={() => setActOn(null)}>
          {byAct.map((p) => (
            <button key={p.person} type="button" className={`v-row${actOn === p.person ? ' on' : ''}`} {...hover(setActOn, p.person)}
              aria-label={`${p.person} ${actKind === 'msgs' ? `글 ${p.msgs}개` : `활동일 ${p.days}일`}`}>
              <span className="v-name">{p.person}<small>{p.role}</small></span>
              <span className="v-track"><span className="v-seg" style={{ width: `${(p[actKind] / maxAct) * 100}%`, background: 'var(--v-bar)' }} /></span>
              <span className="v-num">{p[actKind].toLocaleString()}{actKind === 'msgs' ? '개' : '일'}</span>
            </button>
          ))}
        </div>
        <div className="v-read">
          {actP ? <><b>{actP.person}</b> · 글 <b>{actP.msgs.toLocaleString()}</b>개 · 활동일 <b>{actP.days}</b>일 · {actP.first ? actP.first.slice(2).replace(/-/g, '.') : ''} ~ {actP.last ? actP.last.slice(2).replace(/-/g, '.') : ''} · 타임라인 사건 {actP.events}건</>
            : '활동일 = 단톡방에 글을 쓴 날 수'}
        </div>
      </div>

      {/* 달마다 활동 — 사람 × 달 열 지도 */}
      <div className="ob-card" style={{ padding: '14px 16px' }}>
        <div style={{ fontSize: 15, fontWeight: 700 }}>달마다 얼마나 움직였나</div>
        <div className="v-heat" style={{ marginTop: 10, gridTemplateColumns: `46px repeat(${months.length}, minmax(0, 1fr))` }} onMouseLeave={() => setCell(null)}>
          {people.map((p) => (
            <div key={p.person} style={{ display: 'contents' }}>
              <span style={{ fontSize: 12, fontWeight: 600, color: 'var(--k-t2)', whiteSpace: 'nowrap', overflow: 'hidden' }}>{p.person}</span>
              {p.monthly.map((n, i) => {
                const s = monthStep(n)
                const on = cell?.p === p.person && cell.i === i
                return <button key={i} type="button" className={`v-cell${on ? ' on' : ''}`} style={{ background: heatBg(s) }} aria-label={`${p.person} ${ym(months[i])} 글 ${n}개`}
                  onMouseEnter={() => setCell({ p: p.person, i })} onFocus={() => setCell({ p: p.person, i })} onClick={() => setCell({ p: p.person, i })} />
              })}
            </div>
          ))}
          <span />
          {months.map((m, i) => <span key={m} style={{ minWidth: 0, width: 0, fontSize: 10, color: 'var(--k-t3)', whiteSpace: 'nowrap', overflow: 'visible', textAlign: 'left', ...(i === months.length - 1 ? { direction: 'rtl' as const, justifySelf: 'end' as const } : {}) }}>{yearMarks.includes(i) ? ym(m) : ''}</span>)}
        </div>
        <div style={{ display: 'flex', alignItems: 'center', gap: 4, marginTop: 10, fontSize: 11.5, color: 'var(--k-t3)' }}>
          <span>글 적음</span>{[0, 1, 2, 3, 4, 5].map((s) => <i key={s} style={{ width: 12, height: 12, borderRadius: 3, background: heatBg(s), display: 'inline-block' }} />)}<span>많음(달 400개+)</span>
        </div>
        <div className="v-read">{cellP && cell ? <><b>{cellP.person}</b> · {months[cell.i].slice(0, 4)}년 {Number(months[cell.i].slice(5))}월 · 글 <b>{cellP.monthly[cell.i].toLocaleString()}</b>개</> : '칸을 누르면 그 달 글 수가 보여요'}</div>
      </div>

      {/* 분야별 일 — 숫자가 들어간 열 지도(표로도 읽힘) */}
      <div className="ob-card" style={{ padding: '14px 16px' }}>
        <div style={{ fontSize: 15, fontWeight: 700 }}>어떤 분야 일을 했나</div>
        <div style={{ marginTop: 4, fontSize: 12, color: 'var(--k-t3)' }}>할 일 판의 완료·진행·요청 건수(보류 뺌)</div>
        <div className="v-grid" style={{ marginTop: 10 }} onMouseLeave={() => setGcell(null)}>
          <span />
          {AREA_SHORT.map((a, i) => <span key={a} className="v-gh" title={c.areas[i]}>{a}</span>)}
          {people.map((p) => (
            <div key={p.person} style={{ display: 'contents' }}>
              <span style={{ fontSize: 12, fontWeight: 600, color: 'var(--k-t2)', whiteSpace: 'nowrap', overflow: 'hidden', alignSelf: 'center' }}>{p.person}</span>
              {p.area.map((n, i) => {
                const s = areaStep(n)
                const on = gcell?.p === p.person && gcell.i === i
                return <button key={i} type="button" className={`v-gc${on ? ' v-cell on' : ''}`} style={{ background: heatBg(s), color: heatInk(s) }} aria-label={`${p.person} ${c.areas[i]} ${n}건`}
                  onMouseEnter={() => setGcell({ p: p.person, i })} onFocus={() => setGcell({ p: p.person, i })} onClick={() => setGcell({ p: p.person, i })}>{n || ''}</button>
              })}
            </div>
          ))}
        </div>
        <div className="v-read">{gcellP && gcell ? <><b>{gcellP.person}</b> · {c.areas[gcell.i]} <b>{gcellP.area[gcell.i]}</b>건 (이 사람 일의 {Math.round((gcellP.area[gcell.i] / Math.max(1, gcellP.area.reduce((a, b) => a + b, 0))) * 100)}%)</> : `분야: ${c.areas.join(' · ')}`}</div>
      </div>

      {/* 이사진별 성과지표 */}
      <div className="ob-card" style={{ padding: '14px 0 16px' }}>
        <div style={{ padding: '0 16px', fontSize: 15, fontWeight: 700 }}>이사진별 성과지표</div>
        <div className="ob-seg" role="tablist" aria-label="이사" style={{ paddingTop: 10 }}>
          {people.map((p) => (
            <button key={p.person} type="button" role="tab" aria-selected={sel.person === p.person} className={`ob-chip${sel.person === p.person ? ' on' : ''}`} onClick={() => setWho(p.person)}>{p.person}</button>
          ))}
        </div>
        <div style={{ padding: '12px 16px 0' }}>
          <div style={{ display: 'flex', alignItems: 'baseline', gap: 6, flexWrap: 'wrap' }}>
            <span style={{ fontSize: 17, fontWeight: 700 }}>{sel.person}</span>
            <span className="ob-tag">{sel.role}</span>
            <span style={{ fontSize: 12.5, color: 'var(--k-t3)' }}>{sel.title} · {sel.period}</span>
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: `repeat(${SHOW_WON ? 4 : 3}, 1fr)`, gap: 6, marginTop: 10 }}>
            {([['완료', `${sel.todo.done}건`], ['글', sel.msgs.toLocaleString()], ['일한 날', `${lab(sel).work_days}일`], ...(SHOW_WON ? [['인건비', won(lab(sel).total_won)]] : [])] as Array<[string, string]>).map(([k, v]) => (
              <div key={k} className="v-tile" style={{ padding: '8px 8px' }}><div className="k" style={{ fontSize: 11 }}>{k}</div><div className="v" style={{ fontSize: 14 }}>{v}</div></div>
            ))}
          </div>
          <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginTop: 8 }}>
            {(SHOW_WON ? sel.kpis : sel.kpis.map((k) => ({ ...k, value: dropWon(k.value), note: dropWon(k.note) })).filter((k) => k.value)).map((k, i) => (
              <div key={i} className="v-tile">
                <div className="k">{k.label}</div>
                <div className="v" style={{ fontSize: 15.5 }}>{k.value}</div>
                {(k.date || k.note) && <div className="n">{[k.date, k.note].filter(Boolean).join(' · ')}</div>}
              </div>
            ))}
          </div>
        </div>
      </div>

      {/* 인력금 — 이사별 실제 인건비(본인 노동 + 회사·전문 인력) · 금액 숨김이면 통째로 안 보인다 */}
      {SHOW_WON && <div className="ob-card" style={{ padding: '14px 16px' }}>
        <div style={{ fontSize: 15, fontWeight: 700 }}>투여한 인력금</div>
        <div style={{ display: 'grid', gridTemplateColumns: '1fr 1fr', gap: 8, marginTop: 10 }}>
          <div className="v-tile"><div className="k">이사진 투입 인건비</div><div className="v">약 {won(c.labor.exec_total, true)}</div><div className="n">본인 {won(ownTotal, true)} · 회사·전문 {won(orgTotal, true)}</div></div>
          <div className="v-tile"><div className="k">실제로 나간 인력비</div><div className="v">약 {won(c.labor.paid_total, true)}</div><div className="n">합치면 약 {won(c.labor.paid_total + c.labor.exec_total, true)}</div></div>
        </div>

        <div style={{ marginTop: 14, display: 'flex', alignItems: 'baseline', justifyContent: 'space-between', gap: 8, flexWrap: 'wrap' }}>
          <div style={{ fontSize: 13.5, fontWeight: 700 }}>이사진별 실제 인건비</div>
          <div className="v-lg"><span><i style={{ background: 'var(--v-own)' }} />본인 노동</span><span><i style={{ background: 'var(--v-org)' }} />회사·전문 인력</span></div>
        </div>
        <div style={{ marginTop: 4 }} onMouseLeave={() => setLaborOn(null)}>
          {byLabor.map((p) => {
            const l = lab(p)
            return (
              <button key={p.person} type="button" className={`v-row${(laborOn ?? lsel.person) === p.person ? ' on' : ''}`}
                onMouseEnter={() => setLaborOn(p.person)} onFocus={() => setLaborOn(p.person)} onClick={() => { setLaborOn(p.person); setLaborSel(p.person) }}
                aria-label={`${p.person} 본인 노동 ${won(l.own_won)}, 회사·전문 인력 ${won(l.items_won)}, 합계 ${won(l.total_won)}`}>
                <span className="v-name">{p.person}<small>{p.role}</small></span>
                <span className="v-track">
                  <span className="v-seg" style={{ width: `${(l.own_won / maxLabor) * 100}%`, background: 'var(--v-own)' }} />
                  {l.items_won > 0 && <span className="v-seg" style={{ width: `${(l.items_won / maxLabor) * 100}%`, background: 'var(--v-org)' }} />}
                </span>
                <span className="v-num">{won(l.total_won)}</span>
              </button>
            )
          })}
        </div>
        <div className="v-read">
          {laborP ? (() => { const l = lab(laborP); return l.role
            ? <><b>{laborP.person}</b> · 본인 <b>{l.work_days}</b>일 × {l.role} {wonExact(l.rate)} = <b>{won(l.own_won)}</b>{l.items_won > 0 && <> + 회사·전문 <b>{won(l.items_won)}</b></>} = <b>{won(l.total_won)}</b></>
            : <><b>{laborP.person}</b> · <b>{won(l.total_won)}</b></> })()
            : '막대를 누르면 그 이사의 계산과 항목이 아래에 나와요'}
        </div>

        {/* 고른 이사의 항목 */}
        <div style={{ marginTop: 12, borderRadius: 12, background: 'var(--k-card2)', padding: '10px 12px' }}>
          <div style={{ display: 'flex', alignItems: 'baseline', gap: 6, flexWrap: 'wrap' }}>
            <span style={{ fontSize: 15, fontWeight: 700 }}>{lsel.person}</span>
            <span style={{ fontSize: 12.5, color: 'var(--k-t3)' }}>{L.org ?? lsel.title}</span>
            <span style={{ marginLeft: 'auto', fontSize: 15, fontWeight: 700, fontVariantNumeric: 'tabular-nums' }}>{won(L.total_won)}</span>
          </div>
          <div style={{ marginTop: 6 }}>
            <div className="v-li">
              <div className="t"><span><i style={{ display: 'inline-block', width: 8, height: 8, borderRadius: 2, background: 'var(--v-own)', marginRight: 6, verticalAlign: 1 }} />본인 노동</span><span className="v-badge sure">측정</span><span className="w">{won(L.own_won)}</span></div>
              {L.role ? (
                <div className="b">{L.full_days > 0 ? `코드 올린 날 ${L.full_days}일 + ` : ''}단톡방 글 쓴 날 {L.half_days}일 × 반나절 = {L.work_days}일 × {L.role} 일당 {wonExact(L.rate)}</div>
              ) : <div className="b">활동일 {lsel.days}일 기준</div>}
            </div>
            {L.items.map((x, i) => (
              <div key={i} className="v-li">
                <div className="t"><span><i style={{ display: 'inline-block', width: 8, height: 8, borderRadius: 2, background: 'var(--v-org)', marginRight: 6, verticalAlign: 1 }} />{x.item}</span><span className={`v-badge${x.kind === '측정' ? ' sure' : ''}`}>{x.kind}</span><span className="w">{x.won == null ? '—' : won(x.won)}</span></div>
                <div className="b">{x.basis}</div>
                <div className="s">{x.src}</div>
              </div>
            ))}
            {!L.items.length && <div className="v-li"><div className="s">회사·전문 인력으로 잡힌 항목이 아직 없어요 — 대화에 기록이 있으면 넣어요</div></div>}
          </div>
        </div>

        {c.labor.method?.length ? (
          <div style={{ marginTop: 12, display: 'flex', flexDirection: 'column', gap: 5 }}>
            {c.labor.method.map((n, i) => <div key={i} className="ob-li" style={{ fontSize: 13, color: 'var(--k-t2)' }}>{n}</div>)}
          </div>
        ) : null}
        {c.labor.rates?.length ? (
          <div style={{ marginTop: 10, overflowX: 'auto' }}>
            <table>
              <thead><tr><th>직무 단가</th><th>하루</th><th>한 달</th></tr></thead>
              <tbody>{c.labor.rates.map((r) => <tr key={r.role}><td>{r.role}</td><td>{wonExact(r.daily)}</td><td>{wonExact(r.monthly)}</td></tr>)}</tbody>
            </table>
            {c.labor.rate_src && <div style={{ marginTop: 6, fontSize: 12, color: 'var(--k-t3)' }}>출처 · {c.labor.rate_src}</div>}
          </div>
        ) : null}

        {c.labor.support?.length ? (
          <>
            <div style={{ marginTop: 16, fontSize: 13.5, fontWeight: 700 }}>인건비 밖에서 보탠 것</div>
            <div style={{ marginTop: 6 }}>
              {c.labor.support.map((x, i) => (
                <div key={i} className="v-li">
                  <div className="t"><span>{x.item}</span><span className="v-badge">금액 없음</span><span className="w" style={{ fontWeight: 600, color: 'var(--k-t2)' }}>{x.who}</span></div>
                  <div className="s">{x.note}</div>
                </div>
              ))}
            </div>
          </>
        ) : null}

        <div style={{ marginTop: 16, fontSize: 13.5, fontWeight: 700 }}>실제로 나간 인력비</div>
        <div style={{ marginTop: 6 }}>
          {c.labor.paid.map((x, i) => (
            <div key={i} className="v-li">
              <div className="t"><span>{x.item}</span><span className={`v-badge${x.sure ? ' sure' : ''}`}>{x.sure ? '확인' : x.won == null ? '금액 없음' : '추정'}</span><span className="w">{x.won == null ? '—' : won(x.won)}</span></div>
              <div className="b">{x.who} · {x.amount} · {x.period}</div>
              {x.note && <div className="s">{x.note}</div>}
            </div>
          ))}
        </div>
        <div style={{ marginTop: 10, display: 'flex', flexDirection: 'column', gap: 5 }}>
          {c.labor.notes.map((n, i) => <div key={i} className="ob-li" style={{ fontSize: 13, color: 'var(--k-t2)' }}>{n}</div>)}
        </div>
      </div>}

      {/* 숫자 표 — 그래프의 숫자를 한 번에 */}
      <details className="ob-card" style={{ padding: '12px 16px' }}>
        <summary style={{ fontSize: 14, fontWeight: 700, color: 'var(--k-t1)', cursor: 'pointer' }}>숫자 표로 보기</summary>
        <div style={{ overflowX: 'auto', marginTop: 8 }}>
          <table>
            <thead><tr><th>이사</th><th>글</th><th>활동일</th><th>완료</th><th>진행</th><th>요청</th><th>보류</th><th>맡김</th><th>일한 날</th>{SHOW_WON && <><th>본인 노동</th><th>회사·전문</th><th>인건비</th></>}</tr></thead>
            <tbody>
              {people.map((p) => (
                <tr key={p.person}><td>{p.person} <span style={{ color: 'var(--k-t3)' }}>{p.role}</span></td><td>{p.msgs.toLocaleString()}</td><td>{p.days}</td><td>{p.todo.done}</td><td>{p.todo.doing}</td><td>{p.todo.open}</td><td>{p.todo.dropped}</td><td>{p.asked}</td><td>{lab(p).work_days}</td>{SHOW_WON && <><td>{won(lab(p).own_won)}</td><td>{won(lab(p).items_won)}</td><td>{won(lab(p).total_won)}</td></>}</tr>
              ))}
            </tbody>
          </table>
        </div>
      </details>
    </div>
  )
}
