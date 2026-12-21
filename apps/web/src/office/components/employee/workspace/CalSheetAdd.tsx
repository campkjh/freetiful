'use client'
/**
 * 캘린더 [+] › 구글 시트 일정(261221 사장 "+버튼을 통해서 그 구글 시트에 일정을 추가할 수 있게") —
 *  ① 어느 시트(탭)에 넣을지 고르기 = 내가 줄을 넣을 수 있고 날짜 칸이 있는 탭만(ws_cal_targets · 최근 고친 시트가 위 · 많으면 찾기)
 *  ② 그 탭의 '새 줄' 폼 = 워크스페이스와 같은 RowEditor(필수/선택/자동) · 날짜 칸은 캘린더에서 고른 날로 미리 채움
 *  → 구글 시트 맨 아래에 줄이 들어가고, 서버가 1.5초 뒤 캘린더에 맞춘다(onAdded → 캘린더가 다시 읽음).
 */
import { useEffect, useMemo, useState } from 'react'
import { toast } from 'sonner'
import { wsApi, type WsCalTarget, type WsFileView, type WsSheet } from '@/office/lib/office-chat/workspace'
import { OcSheet } from '../office-chat/officeKit'
import { TossIcon } from '../office-chat/TossIcon'
import { WS_CSS } from './wsKit'
import { RowEditor } from './FileView'

type Picked = { target: WsCalTarget; file: WsFileView; sheet: WsSheet }

const mdText = (ymd: string) => {
  const [, m, d] = ymd.split('-').map(Number)
  return `${m}월 ${d}일`
}

export default function CalSheetAdd({ date, targets: initial, onClose, onAdded }: {
  /** 미리 채울 날짜(YYYY-MM-DD) */
  date: string
  /** 캘린더가 미리 받아 둔 목록(없으면 여기서 받는다) */
  targets: WsCalTarget[] | null
  onClose: () => void
  onAdded: () => void
}) {
  const [targets, setTargets] = useState<WsCalTarget[] | null>(initial)
  const [q, setQ] = useState('')
  const [busy, setBusy] = useState<string | null>(null)
  const [picked, setPicked] = useState<Picked | null>(null)

  useEffect(() => {
    let alive = true
    // 미리 받은 게 있어도 한 번 새로(다른 사람이 막 붙인 시트)
    void wsApi.calTargets().then((r) => {
      if (!alive) return
      if (r.data?.ok) setTargets(r.data.targets)
      else if (!initial) { setTargets([]); toast.error(r.data?.error ?? '시트 목록을 못 불러왔어요') }
    })
    return () => { alive = false }
  }, []) // eslint-disable-line react-hooks/exhaustive-deps

  // 시트(파일) 하나 = 줄 하나 · 날짜 탭이 여럿이면 줄 아래 탭 칩(누른 탭에 넣는다)
  const rows = useMemo(() => {
    const needle = q.trim().toLowerCase()
    return (targets ?? []).filter((t) => !needle || `${t.title} ${t.sheets.map((s) => s.name).join(' ')} ${t.folder ?? ''} ${t.roles.join(' ')}`.toLowerCase().includes(needle))
  }, [targets, q])

  const pick = async (t: WsCalTarget, sheetName: string) => {
    if (busy) return
    setBusy(`${t.file_id}|${sheetName}`)
    const r = await wsApi.file(t.file_id)
    setBusy(null)
    const sheet = r.data?.ok ? r.data.sheets.find((s) => s.name === sheetName) : null
    if (!r.data?.ok || !sheet) { toast.error(r.data?.ok ? '그 탭을 찾지 못했어요' : r.data?.error ?? '시트를 열지 못했어요'); return }
    if (!sheet.can_edit) { toast.error('이 시트에는 줄을 넣을 수 없어요'); return }
    setPicked({ target: t, file: r.data, sheet })
  }

  if (picked) {
    const { sheet } = picked
    const ncol = Math.max(sheet.headers.length, 1)
    const dc = Number(Object.entries(sheet.kinds).find(([, k]) => k === 'date')?.[0] ?? -1)
    const preset: Record<number, string> = dc >= 0 && dc < ncol ? { [dc]: date } : {}
    return (
      <>
        <style>{WS_CSS}</style>
        <RowEditor fileId={picked.target.file_id} sheet={sheet} row={null} editable canDelete={false} fileUrl={picked.target.url}
          preset={preset} addTitle="새 일정" kicker={`${picked.target.title}${picked.target.sheets.length > 1 ? ` › ${sheet.name}` : ''}`}
          addedText={`구글 시트에 ${mdText(date)} 일정을 넣었어요`}
          onSaved={() => onAdded()} onConflict={() => {}} onDeleted={() => {}} onClose={onClose} />
      </>
    )
  }

  return (
    <OcSheet onClose={onClose} z={140}>
      {(close) => (
        <div>
          <style>{WS_CSS}</style>
          <div style={{ fontSize: 12.5, fontWeight: 600, color: 'var(--oc-t3)' }}>{mdText(date)} · 구글 시트 일정</div>
          <div style={{ marginTop: 3, fontSize: 20, fontWeight: 700, letterSpacing: '-0.4px' }}>어느 시트에 넣을까요?</div>
          {(targets?.length ?? 0) > 6 && (
            <input className="oc-field" value={q} onChange={(e) => setQ(e.target.value)} placeholder="시트 이름 찾기" style={{ marginTop: 14, height: 46 }} />
          )}
          <div className="ws-list" style={{ marginTop: 8, maxHeight: '56vh', overflowY: 'auto', WebkitOverflowScrolling: 'touch' }}>
            {targets == null && <div style={{ padding: '28px 0', textAlign: 'center', color: 'var(--oc-t3)', fontSize: 14.5 }}>불러오는 중…</div>}
            {targets != null && rows.length === 0 && (
              <div style={{ padding: '28px 4px', textAlign: 'center', color: 'var(--oc-t3)', fontSize: 14.5, lineHeight: 1.6, whiteSpace: 'pre-line' }}>
                {q.trim() ? '찾는 시트가 없어요' : '일정을 넣을 수 있는 시트가 없어요.\n워크스페이스에 날짜 칸이 있는 내 직함 시트가 있어야 해요.'}
              </div>
            )}
            {rows.map((t) => {
              const one = t.sheets.length === 1
              const key0 = `${t.file_id}|${t.sheets[0].name}`
              const mine = busy?.startsWith(`${t.file_id}|`)
              const sub = [t.roles.join('·'), t.folder].filter(Boolean).join(' · ')
              const head = (
                <>
                  <span className="ws-fileico" style={{ background: 'rgba(15,157,88,.12)', color: '#0F9D58' }}><TossIcon name="excel" size={22} /></span>
                  <span style={{ flex: 1, minWidth: 0 }}>
                    <b>{t.title}</b>
                    {sub && <small>{sub}</small>}
                  </span>
                  {one && (busy === key0
                    ? <span style={{ flex: 'none', fontSize: 13, color: 'var(--oc-t3)' }}>여는 중…</span>
                    : <span style={{ flex: 'none', display: 'flex', color: 'var(--oc-t4)' }}><TossIcon name="arrowRight" size={16} /></span>)}
                </>
              )
              return one ? (
                <button key={t.file_id} type="button" className="ws-item" disabled={!!busy} onClick={() => void pick(t, t.sheets[0].name)} style={{ opacity: busy && !mine ? 0.5 : 1 }}>{head}</button>
              ) : (
                <div key={t.file_id} className="ws-item" style={{ display: 'block', cursor: 'default', opacity: busy && !mine ? 0.5 : 1 }}>
                  <div style={{ display: 'flex', alignItems: 'center', gap: 12 }}>{head}</div>
                  <div style={{ display: 'flex', flexWrap: 'wrap', gap: 6, marginTop: 10, paddingLeft: 54 }}>
                    {t.sheets.map((sh) => {
                      const k = `${t.file_id}|${sh.name}`
                      return (
                        <button key={k} type="button" className={`ws-chip soft${busy === k ? ' on' : ''}`} disabled={!!busy} onClick={() => void pick(t, sh.name)}>
                          {busy === k ? '여는 중…' : sh.name}
                        </button>
                      )
                    })}
                  </div>
                </div>
              )
            })}
          </div>
          <button type="button" className="oc-btn secondary oc-press" style={{ marginTop: 14, width: '100%' }} onClick={close}>닫기</button>
        </div>
      )}
    </OcSheet>
  )
}
