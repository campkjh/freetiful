'use client'
/**
 * 사내 워크스페이스 공용 조각 — 색은 사내 키트 CSS 변수(.oc-root · 나이트 따라감), 굵기 최대 700.
 * 톤(261221 사장 "프리티풀 톤앤매너가 아님") = 흰 바탕 · 프리티풀 파랑(#3180F7) 한 색 · 직함 = 홈 머리 같은 글자 탭.
 * 머리 = 원라인 노션 판 이사 카드처럼(사장 "원라인처럼 깔끔하게") — 이름 + 직함 꼬리표 · 한 줄 숫자(놓친 업무 · 이번 주 · 나에게 온 업무) · 새로고침 단추 없음.
 */
import type { ReactNode } from 'react'
import type { WsColKind, WsRow, WsSheet } from '@/office/lib/office-chat/workspace'

export const WS_CSS = `
.oc-root { --ws-blue: #3180F7; --ws-blue-soft: #EDF4FF; --ws-line: #EEF0F3; --ws-card2: #F7F8FA; }
.oc-root.oc-night { --ws-blue-soft: #1A2C47; --ws-line: #262D38; --ws-card2: var(--oc-card); }
.ws-root { height: 100%; display: flex; flex-direction: column; background: var(--oc-bg); }
.ws-top { flex: none; display: flex; align-items: center; gap: 4px; padding: 2px 8px 4px 16px; background: var(--oc-bg); }
.ws-tabs { flex: 1; min-width: 0; display: flex; gap: 18px; overflow-x: auto; scrollbar-width: none; padding-right: 14px; -webkit-mask-image: linear-gradient(90deg, #000 calc(100% - 22px), transparent); mask-image: linear-gradient(90deg, #000 calc(100% - 22px), transparent); }
.ws-tabs::-webkit-scrollbar { display: none; }
.ws-tab { position: relative; flex: none; height: 40px; padding: 0; border: 0; background: none; color: var(--oc-t4); font-size: 17px; font-weight: 600; letter-spacing: -0.3px; cursor: pointer; font-family: inherit; -webkit-tap-highlight-color: transparent; transition: color .18s ease; }
.ws-tab.on { color: var(--oc-t1); font-weight: 700; }
.ws-tab.off { opacity: .45; }
.ws-tab i { position: absolute; top: 7px; right: -7px; width: 5px; height: 5px; border-radius: 3px; background: var(--ws-blue); }
.ws-top .oc-ibtn { color: var(--oc-t3); }
.ws-chips { flex: 1; min-width: 0; display: flex; gap: 6px; overflow-x: auto; scrollbar-width: none; }
.ws-chips::-webkit-scrollbar { display: none; }
.ws-chip { flex: none; height: 34px; padding: 0 14px; border-radius: 17px; border: 0; background: var(--oc-fill); color: var(--oc-t2); font-size: 14.5px; font-weight: 600; cursor: pointer; display: inline-flex; align-items: center; gap: 6px; transition: transform .12s ease, background-color .15s ease; }
.ws-chip:active { transform: scale(.95); }
.ws-chip.on { background: var(--oc-t1); color: var(--oc-bg); font-weight: 700; }
.ws-chip.soft { height: 30px; padding: 0 12px; font-size: 13.5px; border-radius: 15px; }
.ws-chip.soft.on { background: var(--ws-blue-soft); color: var(--ws-blue); }
/* 모달 안 칩(캘린더 [+] 시트 고르기 탭 등) — .oc-root button 의 font:inherit 에 굵기가 400 으로 눌리던 것(261222) */
.oc-sheet .ws-chip:not(.on) { font-weight: 600; }
.ws-ibtn { width: 38px; height: 38px; border-radius: 19px; border: 0; background: var(--oc-fill); color: var(--oc-t2); display: flex; align-items: center; justify-content: center; cursor: pointer; flex: none; transition: transform .12s ease; }
.ws-ibtn:active { transform: scale(.9); }
.ws-body { flex: 1; min-height: 0; overflow-y: auto; -webkit-overflow-scrolling: touch; padding: 4px 16px calc(28px + env(safe-area-inset-bottom, 0px)); }
.ws-card { background: var(--oc-card); border-radius: 20px; padding: 18px; border: 1px solid var(--ws-line); }
.ws-head { margin-top: 6px; border-radius: 16px; background: var(--ws-card2); padding: 16px 18px; }
.ws-head-t { display: flex; align-items: center; gap: 7px; min-width: 0; }
.ws-head-t b { min-width: 0; font-size: 18px; font-weight: 700; letter-spacing: -0.4px; color: var(--oc-t1); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.ws-tag { flex: none; height: 20px; padding: 0 6px; border-radius: 5px; background: var(--oc-fill2); color: var(--oc-t2); font-size: 11.5px; font-weight: 700; line-height: 20px; letter-spacing: 0; }
.ws-tag.me { background: var(--ws-blue-soft); color: var(--ws-blue); }
.ws-head-s { margin-top: 4px; font-size: 13px; color: var(--oc-t3); white-space: nowrap; overflow: hidden; text-overflow: ellipsis; }
.ws-head-n { display: flex; flex-wrap: wrap; gap: 6px 16px; margin-top: 12px; font-size: 13.5px; color: var(--oc-t3); }
.ws-head-n button { border: 0; background: none; padding: 0; font: inherit; color: inherit; cursor: pointer; -webkit-tap-highlight-color: transparent; }
.ws-head-n b { margin-left: 4px; font-weight: 700; color: var(--oc-t4); }
.ws-sec { margin-top: 28px; }
.ws-sec-h { display: flex; align-items: center; gap: 6px; padding: 0 2px 4px; font-size: 17px; font-weight: 700; letter-spacing: -0.3px; color: var(--oc-t1); }
.ws-sec-h small { font-size: 15px; font-weight: 700; color: var(--ws-blue); }
.ws-list { background: transparent; }
.ws-item { width: 100%; display: flex; align-items: center; gap: 12px; padding: 13px 2px; border: 0; background: transparent; text-align: left; cursor: pointer; border-radius: 12px; transition: background-color .15s ease; }
.ws-item + .ws-item { border-top: 1px solid var(--ws-line); border-radius: 0; }
.ws-item:active { background: var(--oc-fill); }
.ws-item b { display: block; font-size: 15.5px; font-weight: 600; color: var(--oc-t1); line-height: 1.35; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; }
.ws-item small { display: block; margin-top: 3px; font-size: 13px; color: var(--oc-t3); overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.ws-date { flex: none; width: 46px; height: 50px; border-radius: 14px; background: var(--oc-fill); display: flex; flex-direction: column; align-items: center; justify-content: center; line-height: 1.1; }
.ws-date b { font-size: 16px; font-weight: 700; color: var(--oc-t1); -webkit-line-clamp: unset; display: block; }
.ws-date small { margin-top: 2px; font-size: 11.5px; font-weight: 600; color: var(--oc-t3); }
.ws-date.red { background: var(--oc-red-soft); }
.ws-date.red b, .ws-date.red small { color: var(--oc-red); }
.ws-date.today { background: var(--ws-blue-soft); }
.ws-date.today b, .ws-date.today small { color: var(--ws-blue); }
.ws-pill { flex: none; display: inline-flex; align-items: center; height: 24px; padding: 0 9px; border-radius: 8px; font-size: 12.5px; font-weight: 700; white-space: nowrap; max-width: 120px; overflow: hidden; text-overflow: ellipsis; }
.ws-fileico { flex: none; width: 42px; height: 42px; border-radius: 13px; display: flex; align-items: center; justify-content: center; background: var(--ws-blue-soft); color: var(--ws-blue); }
.ws-row { width: 100%; display: block; text-align: left; border: 1px solid var(--ws-line); background: var(--oc-card); border-radius: 18px; padding: 15px 16px; cursor: pointer; transition: transform .12s ease; }
.ws-row + .ws-row { margin-top: 10px; }
.ws-row:active { transform: scale(.985); }
.ws-row-t { display: flex; align-items: flex-start; gap: 10px; }
.ws-row-t b { flex: 1; min-width: 0; font-size: 16px; font-weight: 700; line-height: 1.38; color: var(--oc-t1); word-break: break-word; }
.ws-meta { display: flex; flex-wrap: wrap; gap: 6px 12px; margin-top: 8px; font-size: 13.5px; color: var(--oc-t2); }
.ws-meta span { display: inline-flex; align-items: center; gap: 4px; }
.ws-kv { margin-top: 8px; display: grid; grid-template-columns: auto 1fr; gap: 3px 10px; font-size: 13px; line-height: 1.45; }
.ws-kv dt { color: var(--oc-t3); white-space: nowrap; }
.ws-kv dd { margin: 0; color: var(--oc-t2); min-width: 0; overflow: hidden; text-overflow: ellipsis; display: -webkit-box; -webkit-line-clamp: 2; -webkit-box-orient: vertical; word-break: break-word; }
.ws-search { position: relative; }
.ws-search input { width: 100%; height: 46px; border-radius: 14px; border: 0; background: var(--oc-fill); color: var(--oc-t1); font-size: 16px; padding: 0 14px 0 40px; outline: none; caret-color: var(--ws-blue); }
.ws-search svg { position: absolute; left: 13px; top: 50%; transform: translateY(-50%); color: var(--oc-t3); }
/* 모달 아래 줄 휴지통(261222 사장 견본 — 회색 아이콘만 · 한 번 누르면 빨강 = 확인 중 · 색은 인라인: .oc-root button 의 color:inherit 가 이김) · 지우기 확정 = 빨강 채움 */
.ws-del-ibtn { flex: none; width: 48px; height: 56px; margin-right: 2px; border: 0; border-radius: 17px; background: transparent; color: var(--oc-t3); display: flex; align-items: center; justify-content: center; cursor: pointer; transition: transform .12s ease, color .15s ease, background-color .15s ease; }
.ws-del-ibtn:active:not(:disabled) { background: var(--oc-fill); }
.ws-del-ibtn:disabled { opacity: .45; cursor: default; }
.oc-btn.ws-del-fill { background: var(--oc-red); color: #FFFFFF; }
.ws-note { display: flex; gap: 8px; align-items: flex-start; padding: 12px 14px; border-radius: 14px; background: var(--oc-fill); color: var(--oc-t2); font-size: 13.5px; line-height: 1.5; }
/* 줄 추가 = 동그란 + 단추(261221 사장 "+ 줄 추가 말고 + 동그라미") */
/* 사진첩 표지(직함 홈 줄 · MediaView AlbumCover) */
.wsm-cover { flex: none; width: 52px; height: 52px; border-radius: 14px; overflow: hidden; display: grid; grid-template-columns: 1fr 1fr; grid-template-rows: 1fr 1fr; gap: 1px; background: var(--ws-blue-soft); }
.wsm-cover.one { grid-template-columns: 1fr; grid-template-rows: 1fr; }
.wsm-cover img { width: 100%; height: 100%; object-fit: cover; display: block; }
.wsm-cover .wsm-ph { grid-column: 1 / -1; grid-row: 1 / -1; display: flex; align-items: center; justify-content: center; color: var(--ws-blue); }
.ws-fab { position: absolute; right: 18px; bottom: calc(18px + env(safe-area-inset-bottom, 0px)); width: 56px; height: 56px; padding: 0; border-radius: 28px; border: 0; background: var(--ws-blue); color: #fff;
  display: flex; align-items: center; justify-content: center; box-shadow: 0 6px 18px rgba(49,128,247,.32); z-index: 5; cursor: pointer; transition: transform .14s ease; -webkit-tap-highlight-color: transparent; }
.ws-fab:active { transform: scale(.95); }
.ws-lbl { display: block; margin: 16px 2px 7px; font-size: 13.5px; font-weight: 600; color: var(--oc-t3); }
.ws-lbl em { font-style: normal; color: var(--oc-t4); margin-left: 4px; font-weight: 500; }
.ws-lbl .ws-need { display: inline-block; margin-left: 6px; padding: 0 6px; height: 19px; line-height: 19px; border-radius: 6px; font-size: 11.5px; font-weight: 700; vertical-align: 1px; background: var(--ws-blue-soft); color: var(--ws-blue); }
.ws-lbl .ws-need.opt { background: var(--oc-fill); color: var(--oc-t3); font-weight: 600; }
.ws-lbl .ws-need.auto { background: var(--oc-fill); color: var(--oc-t2); font-weight: 600; }
.ws-lbl.miss, .ws-lbl.miss .ws-need { color: var(--oc-red); }
.ws-lbl.miss .ws-need { background: var(--oc-red-soft); }
.ws-ta { width: 100%; min-height: 96px; resize: vertical; font-size: 16px; line-height: 1.5; padding: 13px 16px; border-radius: 14px; border: 1.5px solid transparent; background: var(--oc-input); color: var(--oc-t1); outline: none; }
.ws-ta:focus { border-color: var(--oc-accent-fill); background: var(--oc-card); }
.ws-step { display: flex; gap: 12px; padding: 14px 0; }
.ws-step + .ws-step { border-top: 1px solid var(--oc-line2); }
.ws-step i { flex: none; width: 26px; height: 26px; border-radius: 13px; background: var(--ws-blue-soft); color: var(--ws-blue); font-style: normal; font-size: 13.5px; font-weight: 700; display: flex; align-items: center; justify-content: center; }
.ws-step p { margin: 0; font-size: 14.5px; line-height: 1.55; color: var(--oc-t2); }
.ws-step p b { color: var(--oc-t1); font-weight: 700; }
.ws-spin { animation: wsSpin .9s linear infinite; }
@keyframes wsSpin { to { transform: rotate(360deg); } }
.ws-rise { animation: ocRise .42s cubic-bezier(.16,1,.3,1) both; }
@media (min-width: 1024px) { .ws-body { padding-left: max(24px, calc(50% - 380px)); padding-right: max(24px, calc(50% - 380px)); } .ws-top { padding-left: 20px; padding-right: 20px; } }
@media (prefers-reduced-motion: reduce) { .ws-rise, .ws-spin { animation: none; } }
`

/** 직함 글자 색 — 프리티풀 파랑 한 색(직함마다 다른 색은 프리티풀 톤이 아님 · 캘린더 일정 색은 서버 roleColor 그대로) */
export const FT_BLUE = '#3180F7'
export const roleColor = (role: string) => { void role; return FT_BLUE }

const DOW = ['일', '월', '화', '수', '목', '금', '토']

/** 'YYYY-MM-DD…' → { md: '12.24', dow: '수' } */
export function dateParts(ymd: string): { md: string; dow: string; y: number } {
  const [y, m, d] = ymd.slice(0, 10).split('-').map(Number)
  const dt = new Date(Date.UTC(y, (m || 1) - 1, d || 1))
  return { md: `${m}.${d}`, dow: DOW[dt.getUTCDay()], y }
}

/** 오늘 기준 말(오늘 · 내일 · 3일 뒤 · 2일 지남) */
export function relDayText(ymd: string, today: string): string {
  const a = Date.UTC(+ymd.slice(0, 4), +ymd.slice(5, 7) - 1, +ymd.slice(8, 10))
  const b = Date.UTC(+today.slice(0, 4), +today.slice(5, 7) - 1, +today.slice(8, 10))
  const n = Math.round((a - b) / 86_400_000)
  if (n === 0) return '오늘'
  if (n === 1) return '내일'
  if (n === -1) return '어제'
  return n > 0 ? `${n}일 뒤` : `${-n}일 지남`
}

/** ISO → '방금 · 3분 전 · 2시간 전 · 3일 전 · 12.21' */
export function agoText(iso: string | null | undefined, nowMs: number): string {
  if (!iso) return ''
  const t = new Date(iso).getTime()
  if (!Number.isFinite(t)) return ''
  const s = Math.max(0, Math.round((nowMs - t) / 1000))
  if (s < 60) return '방금'
  if (s < 3600) return `${Math.floor(s / 60)}분 전`
  if (s < 86_400) return `${Math.floor(s / 3600)}시간 전`
  if (s < 86_400 * 7) return `${Math.floor(s / 86_400)}일 전`
  const d = new Date(t)
  return `${d.getMonth() + 1}.${d.getDate()}`
}

/** 'HH:MM' → '오후 2:00' */
export function timeText(hm: string | null | undefined): string {
  if (!hm) return ''
  const m = /^(\d{1,2}):(\d{2})/.exec(hm)
  if (!m) return hm
  const h = +m[1]
  return `${h < 12 ? '오전' : '오후'} ${h % 12 === 0 ? 12 : h % 12}:${m[2]}`
}

/** 상태 알약 색 — 끝남 초록 · 진행 파랑 · 대기/확인 주황 · 보류/취소 빨강 · 그 밖 회색 */
export function statusTone(s: string): { bg: string; fg: string } {
  const t = s.trim().toLowerCase()
  const has = (...w: string[]) => w.some((x) => t.includes(x))
  if (has('완료', '끝', '종료', '확정', 'done', '운영 중', '계약 완료')) return { bg: 'rgba(3,166,106,.12)', fg: 'var(--oc-ok)' }
  if (has('보류', '취소', '중단', '지연', '실패')) return { bg: 'var(--oc-red-soft)', fg: 'var(--oc-red)' }
  if (has('진행', '협의', '모집', '검토', 'doing', 'progress')) return { bg: 'var(--oc-accent-soft)', fg: 'var(--oc-accent)' }
  if (has('대기', '예정', '확인', '필요', '요청', 'todo')) return { bg: 'rgba(232,131,12,.12)', fg: 'var(--oc-warn)' }
  return { bg: 'var(--oc-fill)', fg: 'var(--oc-t2)' }
}

export function StatusPill({ s }: { s: string | null | undefined }) {
  if (!s || !s.trim()) return null
  const tone = statusTone(s)
  return <span className="ws-pill" style={{ background: tone.bg, color: tone.fg }}>{s.trim()}</span>
}

export function Section({ id, title, sub, children, right }: { id?: string; title: string; sub?: string; children: ReactNode; right?: ReactNode }) {
  return (
    <section id={id} className="ws-sec ws-rise" style={{ scrollMarginTop: 8 }}>
      <div className="ws-sec-h"><span>{title}</span>{sub && <small>{sub}</small>}{right && <span style={{ marginLeft: 'auto' }}>{right}</span>}</div>
      {children}
    </section>
  )
}

/** 줄 하나의 대표 값들(카드 제목 · 상태 · 날짜 …) */
export function rowSummary(sheet: WsSheet, row: WsRow) {
  const colOf = (k: WsColKind) => {
    for (const [c, kind] of Object.entries(sheet.kinds)) if (kind === k) return Number(c)
    return -1
  }
  const tc = colOf('title')
  const cells = row.cells
  let titleCol = tc >= 0 && (cells[tc] ?? '').trim() ? tc : -1
  if (titleCol < 0) titleCol = cells.findIndex((v, i) => (v ?? '').trim() && !['date', 'end_date', 'time', 'status'].includes(sheet.kinds[i] ?? ''))
  if (titleCol < 0) titleCol = cells.findIndex((v) => (v ?? '').trim())
  const dc = colOf('date'), ec = colOf('end_date'), tmc = colOf('time'), sc = colOf('status'), oc = colOf('owner'), pc = colOf('priority')
  const dateIso = dc >= 0 ? row.d?.[dc] ?? null : null
  const endIso = ec >= 0 ? row.d?.[ec] ?? null : null
  const time = tmc >= 0 ? (cells[tmc] ?? '').trim() || null : dateIso && dateIso.length > 10 ? dateIso.slice(11, 16) : null
  return {
    titleCol,
    title: titleCol >= 0 ? (cells[titleCol] ?? '').trim() : '',
    date: dateIso ? dateIso.slice(0, 10) : null,
    dateText: dc >= 0 ? (cells[dc] ?? '').trim() : '',
    end: endIso ? endIso.slice(0, 10) : null,
    time,
    status: sc >= 0 ? (cells[sc] ?? '').trim() : '',
    owner: oc >= 0 ? (cells[oc] ?? '').trim() : '',
    priority: pc >= 0 ? (cells[pc] ?? '').trim() : '',
    used: new Set([titleCol, dc, ec, tmc, sc, oc, pc].filter((c) => c >= 0)),
  }
}

/** 칸 이름(머리글 없으면 A · B · C …) */
export function colName(sheet: WsSheet, c: number): string {
  const h = (sheet.headers[c] ?? '').trim()
  if (h) return h
  let n = c + 1
  let s = ''
  while (n > 0) { const m = (n - 1) % 26; s = String.fromCharCode(65 + m) + s; n = Math.floor((n - 1) / 26) }
  return `${s}열`
}

/** 시트에 보이는 날짜 글자 → 'YYYY-MM-DD'(시각 있으면 'YYYY-MM-DDTHH:mm') · 못 읽으면 null(서버가 d 를 안 준 줄 — 충돌 최신값 등) */
export function parseSheetDate(text: string | null | undefined): string | null {
  const t = String(text ?? '').trim()
  const m = /^(\d{4})\s*[.\-/년]\s*(\d{1,2})\s*[.\-/월]\s*(\d{1,2})\s*[.일]?(?:\s*\([^)]*\))?(?:\s+(?:(오전|오후)\s*)?(\d{1,2}):(\d{2}))?/.exec(t)
  if (!m) return null
  const ymd = `${m[1]}-${m[2].padStart(2, '0')}-${m[3].padStart(2, '0')}`
  if (!m[5]) return ymd
  let h = Number(m[5])
  if (m[4] === '오후' && h < 12) h += 12
  if (m[4] === '오전' && h === 12) h = 0
  return `${ymd}T${String(h).padStart(2, '0')}:${m[6]}`
}

/** 칸 글자만 있는 줄에 날짜 칸(d)을 채운다 */
export function rowWithDates(sheet: WsSheet, r: number, cells: string[]): WsRow {
  const d: Record<number, string> = {}
  for (const [c, k] of Object.entries(sheet.kinds)) {
    if (k !== 'date' && k !== 'end_date') continue
    const v = parseSheetDate(cells[Number(c)])
    if (v) d[Number(c)] = v
  }
  return Object.keys(d).length ? { r, cells, d } : { r, cells }
}
