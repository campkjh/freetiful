'use client'

/**
 * 키보드 자리 판(카톡 녹화 f0059) — 맞춤법 · 번역. 위 줄 = ‹ + 범례(•철자 빨강 •띄어쓰기 파랑 •통합교정 초록), 가운데 = 고친 글(갈래 색 밑줄),
 * 고칠 게 없으면 '교정된 내용이 없습니다.' 알약, 아래 = [입력창에 적용하기]. 범례를 누르면 그 갈래를 빼고/넣고 적용한다.
 * 서버 = spell/translate(Gemini · 비번은 가려 보내고 돌아온 글엔 되돌림 · 키 없으면 '검사하지 못했어요').
 */
import { useEffect, useState, type ReactNode } from 'react'
import { officeCall } from '@/office/lib/office-chat/client'
import type { OfficeSpellEdit, OfficeSpellResult } from '@/office/lib/office-chat/contract'
import { applySpell } from '@/office/lib/office-chat/ai-tools'
import { Spinner, TossIcon } from './chatKit'

const TYPE_COLOR: Record<OfficeSpellEdit['type'], string> = { spell: '#FF4D4D', space: '#4A9DFF', style: '#2FCB6E' }
const TYPE_LABEL: Record<OfficeSpellEdit['type'], string> = { spell: '철자', space: '띄어쓰기', style: '통합교정' }

function PanelFrame({ height, onBack, right, children, footer }: { height: number; onBack: () => void; right?: ReactNode; children: ReactNode; footer: ReactNode }) {
  return (
    <div className="k-fade" style={{ height, display: 'flex', flexDirection: 'column', background: 'var(--k-bg)', borderTop: '.5px solid var(--k-line2)' }}>
      <div style={{ height: 40, display: 'flex', alignItems: 'center', padding: '0 12px 0 4px', flexShrink: 0 }}>
        <button type="button" aria-label="키보드로 돌아가기" onMouseDown={(e) => e.preventDefault()} onClick={onBack}
          style={{ width: 36, height: 36, border: 0, background: 'transparent', color: 'var(--k-t1)', display: 'flex', alignItems: 'center', justifyContent: 'center', cursor: 'pointer' }}>
          <TossIcon name="back" size={18} />
        </button>
        <span style={{ flex: 1 }} />
        {right}
      </div>
      <div style={{ flex: 1, minHeight: 0, overflowY: 'auto', padding: '4px 16px 8px' }}>{children}</div>
      <div style={{ padding: '6px 12px calc(10px + var(--k-sb))', flexShrink: 0 }}>{footer}</div>
    </div>
  )
}

const applyBtn = (disabled: boolean, run: () => void) => (
  <button type="button" className="k-press" disabled={disabled} onMouseDown={(e) => e.preventDefault()} onClick={run}
    style={{ width: '100%', height: 40, borderRadius: 10, border: 0, background: 'var(--k-card)', color: 'var(--k-t1)', fontSize: 13.5, fontWeight: 700, opacity: disabled ? 0.45 : 1, boxShadow: 'inset 0 0 0 .5px var(--k-line)' }}>
    입력창에 적용하기
  </button>
)

const centerPill = (text: ReactNode) => (
  <div style={{ display: 'flex', justifyContent: 'center', marginTop: 34 }}>
    <span style={{ height: 36, padding: '0 16px', borderRadius: 18, background: 'var(--k-card2)', color: 'var(--k-t3)', fontSize: 12.5, fontWeight: 600, display: 'flex', alignItems: 'center', gap: 8 }}>{text}</span>
  </div>
)

export function SpellPanel({ employeeId, text, height, onApply, onClose }: { employeeId: string; text: string; height: number; onApply: (t: string) => void; onClose: () => void }) {
  const [res, setRes] = useState<OfficeSpellResult | null>(null)
  const [note, setNote] = useState<string | null>(null)
  const [types, setTypes] = useState<Set<OfficeSpellEdit['type']>>(new Set(['spell', 'space', 'style']))
  const [tick, setTick] = useState(0)
  useEffect(() => {
    let alive = true
    void officeCall<{ result: OfficeSpellResult; note?: string }>(employeeId, 'spell', { text }, 16_000).then((r) => {
      if (!alive) return
      if (r.data?.ok) { setRes(r.data.result); setNote(r.data.note ?? null) } else { setRes({ original: text, corrected: text, edits: [], ai: false }); setNote(r.data?.error ?? '검사하지 못했어요') }
    })
    return () => { alive = false }
  }, [employeeId, text, tick])
  const edits = res?.edits ?? []
  // 서버가 앞부분만 봤다면(옛 서버 2000자 자르기) 뒤는 그대로 붙인다 — 고친 게 없으면 out === text 라 '적용'이 꺼진다(리뷰 D)
  const tail = res && text.startsWith(res.original) ? text.slice(res.original.length) : ''
  const out = res ? applySpell(res.original, edits, types) + tail : text
  // 원문을 훑으며 고친 조각마다 색 밑줄(켠 갈래는 고친 글, 끈 갈래는 원래 글)
  const pieces: ReactNode[] = []
  if (res) {
    let at = 0
    const src = res.original
    const spans = edits.map((e) => ({ e, i: src.indexOf(e.from) })).filter((x) => x.i >= 0).sort((a, b) => a.i - b.i)
    for (const { e, i } of spans) {
      if (i < at) continue
      if (i > at) pieces.push(<span key={`t${at}`}>{src.slice(at, i)}</span>)
      const on = types.has(e.type)
      pieces.push(<span key={`e${i}`} style={{ color: on ? TYPE_COLOR[e.type] : 'inherit', textDecoration: 'underline', textDecorationColor: TYPE_COLOR[e.type], textUnderlineOffset: 4, textDecorationThickness: 2 }}>{on ? e.to : e.from}</span>)
      at = i + e.from.length
    }
    if (at < src.length) pieces.push(<span key="tail">{src.slice(at)}</span>)
  }
  const legend = (
    <span style={{ display: 'flex', gap: 10 }}>
      {(['spell', 'space', 'style'] as const).map((t) => {
        const on = types.has(t)
        return (
          <button key={t} type="button" onMouseDown={(e) => e.preventDefault()} onClick={() => setTypes((s) => { const n = new Set(s); if (n.has(t)) n.delete(t); else n.add(t); return n })}
            style={{ border: 0, background: 'transparent', padding: '4px 0', display: 'flex', alignItems: 'center', gap: 4, fontSize: 11.5, fontWeight: 600, color: TYPE_COLOR[t], opacity: on ? 1 : 0.4, cursor: 'pointer', textDecoration: 'underline', textUnderlineOffset: 2 }}>
            <span style={{ width: 5, height: 5, borderRadius: 3, background: TYPE_COLOR[t] }} />{TYPE_LABEL[t]}
          </button>
        )
      })}
    </span>
  )
  return (
    <PanelFrame height={height} onBack={onClose} right={legend} footer={applyBtn(!res || out === text, () => onApply(out))}>
      {!res ? centerPill(<><Spinner size={13} />맞춤법을 보고 있어요</>) : (
        <>
          <div style={{ fontSize: 15, lineHeight: 1.6, color: 'var(--k-t1)', whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{pieces}</div>
          <button type="button" onMouseDown={(e) => e.preventDefault()} onClick={() => { setRes(null); setTick((n) => n + 1) }}
            style={{ marginTop: 8, border: 0, background: 'transparent', padding: 0, color: 'var(--k-t3)', fontSize: 12, display: 'flex', alignItems: 'center', gap: 2, cursor: 'pointer' }}>
            다시 검사 <TossIcon name="arrowRight" size={10} />
          </button>
          {edits.length === 0 && centerPill(note ?? '교정된 내용이 없습니다.')}
        </>
      )}
    </PanelFrame>
  )
}

export function TranslatePanel({ employeeId, text, height, onApply, onClose }: { employeeId: string; text: string; height: number; onApply: (t: string) => void; onClose: () => void }) {
  const [res, setRes] = useState<{ text: string; to: 'en' | 'ko' } | null>(null)
  const [err, setErr] = useState<string | null>(null)
  useEffect(() => {
    let alive = true
    void officeCall<{ text: string; to: 'en' | 'ko' }>(employeeId, 'translate', { text }, 16_000).then((r) => {
      if (!alive) return
      if (r.data?.ok) setRes({ text: r.data.text, to: r.data.to })
      else setErr(r.data?.error ?? '번역하지 못했어요')
    })
    return () => { alive = false }
  }, [employeeId, text])
  const dir = res ? (res.to === 'en' ? '한국어 → English' : 'English → 한국어') : '자동 번역'
  return (
    <PanelFrame height={height} onBack={onClose} right={<span style={{ fontSize: 12, fontWeight: 600, color: 'var(--k-t2)', display: 'flex', alignItems: 'center', gap: 4 }}><TossIcon name="translate" size={13} />{dir}</span>}
      footer={applyBtn(!res, () => res && onApply(res.text))}>
      <div style={{ fontSize: 13, color: 'var(--k-t3)', lineHeight: 1.5, whiteSpace: 'pre-wrap', overflow: 'hidden', display: '-webkit-box', WebkitLineClamp: 3, WebkitBoxOrient: 'vertical' }}>{text}</div>
      <div style={{ height: .5, background: 'var(--k-line)', margin: '10px 0' }} />
      {err ? centerPill(err) : !res ? centerPill(<><Spinner size={13} />번역하는 중</>) : (
        <div className="k-rise" style={{ fontSize: 15, lineHeight: 1.6, whiteSpace: 'pre-wrap', wordBreak: 'break-word' }}>{res.text}</div>
      )}
    </PanelFrame>
  )
}
