'use client'

/**
 * AI 이슈 카드 — 버그제보·추가개발 글 아래(채팅) · 햄버거 '이슈' 칸.
 * "이런 기능이 문제가 있는 것 같다" 설명 + 관련 기능 칩 → [맞아요, 작업 맡기기](AI 지시문 그대로) · [설명 보강](고쳐서 맡기기) · [아니에요](닫기).
 * 맡기기 = 서버가 카톡 제보함(dev_inbox_items)에 **submitted** 로 넣는다 → 맥 예약 작업 러너가 5분 안에 가져가 작업한다(진행은 제보함 종에서도 보인다).
 * 버튼은 사장 계정(master@aa.aa)만 — 다른 사내 계정엔 설명만 보인다.
 * 모양(2026-11-16 고도화) = r20 카드 · 위 'AI 분석' 알약 + 카테고리 알약 · 상태 줄 = 점(작업 중이면 깜빡임) · 버튼 = 토스 44/r13.
 */
import { useState } from 'react'
import { toast } from 'sonner'
import { OFFICE_CATEGORY_LABEL, type OfficeIssue } from '@/office/lib/office-chat/contract'
import { officeCall } from '@/office/lib/office-chat/client'
import { catTone } from './officeKit'
import { TossIcon } from './TossIcon'

const DEV_LABEL: Record<string, string> = {
  submitted: '작업 대기 중', in_progress: '클로드 작업 중', done: '작업 완료', failed: '작업 실패 — 다시 맡길 수 있어요', dismissed: '제보함에서 무시됨', new: '제보함 새 항목', seen: '제보함 확인됨',
}

export default function IssueCard({ issue, canHandoff, employeeId, onChanged, compact = false }: {
  issue: OfficeIssue
  canHandoff: boolean
  employeeId: string
  onChanged: () => void
  compact?: boolean
}) {
  const [editing, setEditing] = useState(false)
  const [draft, setDraft] = useState('')
  const [busy, setBusy] = useState(false)
  if (issue.status === 'dismissed') return null
  const submitted = issue.status === 'submitted'
  const reHandoff = submitted && (issue.dev_inbox_status === 'failed' || issue.dev_inbox_status === 'dismissed')
  const dev = issue.dev_inbox_status ?? 'submitted'
  const devColor = dev === 'done' ? 'var(--oc-ok)' : dev === 'failed' ? 'var(--oc-red)' : dev === 'in_progress' ? 'var(--oc-accent)' : 'var(--oc-warn)'
  const live = dev === 'in_progress' || dev === 'submitted'
  const tone = catTone(issue.category)

  const handoff = async (edited?: string) => {
    if (busy) return
    setBusy(true)
    const r = await officeCall<{ dev_inbox_item_id: string }>(employeeId, 'handoff', { id: issue.id, ...(edited ? { edited } : {}) })
    setBusy(false)
    if (!r.data?.ok) { toast.error(r.data?.error ?? '맡기지 못했어요'); return }
    toast.success('클로드에게 작업을 맡겼어요 — 5분 안에 시작해요')
    setEditing(false)
    onChanged()
  }
  const dismiss = async () => {
    setBusy(true)
    await officeCall(employeeId, 'dismiss_issue', { id: issue.id })
    setBusy(false)
    onChanged()
  }

  return (
    <div style={{ background: 'var(--oc-card)', border: '1px solid var(--oc-line)', borderRadius: 20, padding: compact ? 16 : 18, boxShadow: compact ? 'none' : 'var(--oc-shadow-sm)', maxWidth: 520 }}>
      <div style={{ display: 'flex', alignItems: 'center', gap: 6, flexWrap: 'wrap' }}>
        <span style={{ height: 24, padding: '0 9px', borderRadius: 12, background: 'var(--oc-accent-soft)', color: 'var(--oc-accent)', fontSize: 12.5, fontWeight: 700, display: 'inline-flex', alignItems: 'center', gap: 4 }}>
          <TossIcon name="twinkle" size={11} />푸리링 분석
        </span>
        <span style={{ height: 24, padding: '0 9px', borderRadius: 12, background: tone.bg, color: tone.fg, fontSize: 12.5, fontWeight: 700, display: 'inline-flex', alignItems: 'center' }}>{OFFICE_CATEGORY_LABEL[issue.category]}</span>
        {!issue.ai && <span style={{ fontSize: 12, color: 'var(--oc-t3)' }}>규칙 분석</span>}
      </div>
      <div style={{ marginTop: 12, fontSize: 17, fontWeight: 700, lineHeight: 1.42, letterSpacing: '-0.3px' }}>{issue.title}</div>
      {issue.explanation && <div style={{ marginTop: 6, fontSize: 15, lineHeight: 1.6, color: 'var(--oc-t2)', whiteSpace: 'pre-wrap' }}>{issue.explanation}</div>}
      {issue.features.length > 0 && (
        <div style={{ marginTop: 12, display: 'flex', flexWrap: 'wrap', gap: 6 }}>
          {issue.features.map((f) => (
            <span key={f} style={{ fontSize: 13, height: 28, padding: '0 10px', borderRadius: 9, background: 'var(--oc-fill)', color: 'var(--oc-t2)', fontWeight: 600, display: 'inline-flex', alignItems: 'center' }}>{f}</span>
          ))}
        </div>
      )}
      {submitted && (
        <div style={{ marginTop: 14, padding: '10px 12px', borderRadius: 12, background: 'var(--oc-fill)', display: 'flex', alignItems: 'center', gap: 8, fontSize: 14, fontWeight: 600, color: devColor }}>
          <span className={live ? 'oc-dot-live' : undefined} style={{ width: 8, height: 8, borderRadius: 4, background: devColor, flexShrink: 0 }} />
          <span style={{ flex: 1, minWidth: 0 }}>{DEV_LABEL[dev] ?? '작업 대기 중'}</span>
          {issue.submitted_by_login && <span style={{ fontSize: 12.5, color: 'var(--oc-t3)', fontWeight: 500 }}>{issue.submitted_by_login}</span>}
        </div>
      )}
      {canHandoff && (!submitted || reHandoff) && !editing && (
        <div className="oc-fade">
          <div style={{ marginTop: 16, display: 'flex', gap: 8 }}>
            <button type="button" className="oc-btn sm primary" disabled={busy} onClick={() => void handoff()}>맞아요, 작업 맡기기</button>
            <button type="button" className="oc-btn sm secondary" style={{ flex: '0 0 auto', padding: '0 16px' }} disabled={busy} onClick={() => { setDraft(issue.prompt || issue.explanation); setEditing(true) }}>설명 보강</button>
          </div>
          {!submitted && (
            <button type="button" onClick={() => void dismiss()} disabled={busy} className="oc-press"
              style={{ marginTop: 4, width: '100%', height: 38, border: 'none', background: 'transparent', color: 'var(--oc-t3)', fontSize: 14, fontWeight: 500, cursor: 'pointer' }}>
              아니에요
            </button>
          )}
        </div>
      )}
      {editing && (
        <div className="oc-rise" style={{ marginTop: 14 }}>
          <div style={{ fontSize: 13.5, fontWeight: 600, color: 'var(--oc-t2)', marginBottom: 8 }}>클로드에게 줄 설명을 고치거나 보태 주세요</div>
          <textarea value={draft} onChange={(e) => setDraft(e.target.value)} rows={7} className="oc-field"
            style={{ height: 'auto', padding: 14, lineHeight: 1.55, resize: 'vertical' }} />
          <div style={{ marginTop: 10, display: 'flex', gap: 8 }}>
            <button type="button" className="oc-btn sm secondary" style={{ flex: '0 0 auto', padding: '0 18px' }} disabled={busy} onClick={() => setEditing(false)}>취소</button>
            <button type="button" className="oc-btn sm primary" disabled={busy || !draft.trim()} onClick={() => void handoff(draft.trim())}>보강해서 맡기기</button>
          </div>
        </div>
      )}
    </div>
  )
}
