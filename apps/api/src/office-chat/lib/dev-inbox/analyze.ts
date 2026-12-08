/**
 * 카톡 제보함 분석(원라인 src/lib/dev-inbox/analyze.ts)에서 **사내 채팅이 쓰는 몫만** 옮긴 것 — finalizePrompt 와 그 도우미.
 * 프리티풀엔 카톡 제보함(감시기·분석 run)이 없다. 사내 채팅 이슈 넘기기(handoff)·QA 보드·자동응답이 작업함(office.dev_inbox_items)에 넣을 지시문을 만들 때만 쓴다
 * (canHandOff = false 라 지금은 그 길이 닫혀 있지만 같은 꼴로 컴파일되게 남긴다). 함수 본문은 원라인과 같다.
 */
import { PROMPT_MAX_CHARS, type DevInboxEvidence, type DevInboxKind } from './contract'
import { EVIDENCE_MARKER, stripEvidenceMarker } from './risk'

/** 방 이름이 안 왔을 때(카톡 단톡 chatName 이 비어 있다) — 원라인 고정 두 방(프리티풀엔 없음 · 꼴만) */
export const ROOM_NAME_FALLBACK: Record<string, string> = {}

const KST_FMT = new Intl.DateTimeFormat('ko-KR', { timeZone: 'Asia/Seoul', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hour12: false })
export function kstShort(isoText: string): string {
  const d = new Date(isoText)
  if (!Number.isFinite(d.getTime())) return ''
  const p = Object.fromEntries(KST_FMT.formatToParts(d).map((x) => [x.type, x.value]))
  return `${Number(p.month)}/${Number(p.day)} ${p.hour === '24' ? '00' : p.hour}:${p.minute}`
}

const oneLine = (s: string) => s.replace(/\s*\n\s*/g, ' ⏎ ').replace(/\s+/g, ' ').trim()
const clip = (s: string, n: number) => (s.length > n ? `${s.slice(0, n - 1)}…` : s)

export function roomNameOf(m: { room_id: string; room_name?: string | null }): string {
  return (m.room_name && m.room_name.trim()) || ROOM_NAME_FALLBACK[m.room_id] || `카톡방 ${m.room_id}`
}

/** 본인 줄 표시 — 남의 줄은 늘 '상대「…」'라 별명으로 흉내 낼 수 없다 */
export const SELF_LABEL = '★나(개발 담당)'

export function whoOf(m: { is_self: boolean; sender: string | null }): string {
  if (m.is_self) return SELF_LABEL
  const name = String(m.sender ?? '').replace(/[「」★\r\n]/g, '').replace(/\s+/g, ' ').trim().slice(0, 30)
  return `상대「${name || '이름 없음'}」`
}

/** 최종 프롬프트 = AI 지시문 + 서버가 붙이는 근거 원문 칸(EVIDENCE_MARKER 아래 — 데이터로만).
 *  AI 본문·글 속 표식은 지운다 — 서버가 붙이는 **마지막** 표식만 진짜(risk.ts splitPrompt 가 lastIndexOf 로 자른다).
 *  followUpOf = 이미 제출·작업 중인 항목에 이어 들어온 '추가' 항목이면 그 제목(머리에 한 줄). */
export function finalizePrompt(
  body: string,
  item: { kind: DevInboxKind; title: string; summary: string },
  evidence: DevInboxEvidence[],
  followUpOf?: string | null,
): string {
  const head = stripEvidenceMarker(body.trim()) || stripEvidenceMarker([
    `목표: ${item.title}`,
    '',
    `배경: ${item.summary}`,
    '',
    '할 일: 아래 글을 읽고 프리티풀 저장소에서 원인을 찾아 고친다. 완료 기준: 재현 → 고침 → 검증.',
  ].join('\n'))
  const pre = followUpOf ? `(이미 제출한 「${clip(oneLine(stripEvidenceMarker(followUpOf)), 80)}」 건에 이어 들어온 추가 요청 — 그 작업과 겹치면 같이 보고, 이미 했으면 '이미 반영'으로 끝낸다)\n\n` : ''
  const lines = evidence.slice(-12).map((e) => `- ${kstShort(e.sent_at)} · ${roomNameOf(e)} · ${whoOf(e)}: "${clip(oneLine(stripEvidenceMarker(e.text || '(빈 글)')), 400)}"`)
  return `${pre}${head}\n\n---\n${EVIDENCE_MARKER}\n${lines.join('\n')}`.slice(0, PROMPT_MAX_CHARS)
}
