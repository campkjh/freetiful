/**
 * 원라인 **카톡 제보함**(dev inbox) — 서버·화면·맥 도구가 함께 쓰는 계약 (00289, 2026-10-20 사장 지시).
 * 이 파일은 순수 TS(노드 모듈 없음) — 클라이언트 번들에도 들어간다.
 *
 * ── API 계약(맥 감시기 devwatch.mjs · 러너 CLI runner-claim.mjs 가 이 꼴로 부른다) ───────────────────────────────
 *
 * ① POST /api/dev-inbox/ingest        헤더 `Authorization: Bearer <DEV_INBOX_TOKEN>`
 *    body {
 *      messages: [{ room_id, room_name?, log_id, sender?, is_self?, type?, text, sent_at }],   // 방 섞여도 됨
 *      watcher?: { version?, host? }                                                           // 감시기 정보(선택)
 *    }
 *    · log_id = 카톡 logId **문자열**(19자리 — JS 숫자로 보내면 정밀도가 깨진다. 숫자만 허용).
 *    · sent_at = ISO 문자열 또는 유닉스 초(카톡 sentAt 그대로)·밀리초.
 *    · 이름 바꿔 보내도 받는다: chat_id·chatId→room_id · logId→log_id · sentAt→sent_at · author·sender_name→sender · message→text · isSelf→is_self.
 *    · `{ room_id, room_name, messages:[…] }`(방 하나 묶음) · `{ rooms:[{ room_id, room_name, messages }] }` 도 받는다.
 *    · 같은 방 같은 log_id 는 다시 보내도 무시(멱등). 한 번에 최대 INGEST_MAX_MESSAGES 줄.
 *    · messages 가 비어도 200(감시기 살아 있음 신호로 쓴다).
 *    응답 200 { ok, received, inserted, duplicates, invalid, analysis: 'scheduled'|'none' }
 *         401 토큰 틀림 · 503 { code:'NOT_CONFIGURED' }(서버에 토큰 없음) · 503 { code:'NOT_READY' }(00289 미적용) · 400 모양 틀림 · 413 너무 큼
 *
 * ② POST /api/dev-inbox/runner        헤더 `Authorization: Bearer <DEV_INBOX_RUNNER_TOKEN>`  ← 감시기 토큰과 **다른** 토큰
 *    (감시기 토큰이 새도 제출된 프롬프트·근거를 읽거나 결과를 거짓 보고할 수 없게 둘을 가른다. 두 값이 같으면 503 NOT_CONFIGURED)
 *    { action:'peek' }                         → { ok, submitted, in_progress, stale }        (상태 안 바꿈 — 빈 실행은 이것만)
 *    { action:'claim' }                        → { ok, item: RunnerItem | null, busy?: { id, title, claimed_at } }
 *                                                 submitted 가장 오래된 1건을 in_progress 로 **원자적으로** 잡는다(작업 중은 늘 하나).
 *                                                 lease(RUNNER_LEASE_MINUTES) 넘게 신호 없는 작업 중 건은 다시 준다(reclaimed:true, attempts+1) ·
 *                                                 RUNNER_MAX_ATTEMPTS 번 넘게 끊긴 건은 failed 로 닫는다.
 *                                                 item.evidence = master 가 [확인]할 때 본 근거 그대로(제출 뒤 들어온 카톡은 새 항목이 된다).
 *    { action:'heartbeat', id, attempts }     → { ok }  (작업이 길면 lease 연장)
 *    { action:'report', id, attempts, status:'done'|'failed', note } → { ok }   (note 대신 result_note 도 받는다 · 최대 8000자)
 *         attempts = claim 이 준 item.attempts — **필수**. lease 가 끝나 다시 잡힌 건(attempts 가 늘어남)에 옛 세션이 늦게 보고·도장을 못 찍게.
 *         400 attempts 없음 · 404 없는 id · 409 작업 중이 아님(NOT_IN_PROGRESS) 또는 다른 세션이 다시 잡음(STALE_CLAIM)
 *
 * ③ POST /api/dev-inbox               master@aa.aa 화면 전용 — body { action, employee_id, session_token, … }
 *    count · list{filter?} · get{id} · seen{id|ids} · dismiss{id} · submit{id, edited_prompt?, expected_updated_at?} · reanalyze{id?}
 *    submit 의 expected_updated_at = 화면이 읽은 항목의 updated_at — 그 사이 근거가 더해졌거나 다시 분석됐으면 409 CHANGED(다시 보고 내게).
 *    401 다시 로그인 · 403 master@aa.aa 아님 · 503 DB 흔들림/00289 미적용
 */

export const DEV_INBOX_MASTER_LOGIN = 'master@aa.aa'
/** Vercel env 이름 — 감시기(ingest) 토큰 · 러너 토큰(따로) */
export const DEV_INBOX_TOKEN_ENV = 'DEV_INBOX_TOKEN'
export const DEV_INBOX_RUNNER_TOKEN_ENV = 'DEV_INBOX_RUNNER_TOKEN'

export const DEV_INBOX_KINDS = ['bug', 'request', 'other'] as const
export type DevInboxKind = (typeof DEV_INBOX_KINDS)[number]

export const DEV_INBOX_STATUSES = ['new', 'seen', 'submitted', 'in_progress', 'done', 'failed', 'dismissed'] as const
export type DevInboxStatus = (typeof DEV_INBOX_STATUSES)[number]
/** 열린 상태 — 같은 dedupe_key 는 이 안에서 하나만(00289 uq_dev_inbox_items_dedupe_open) */
export const DEV_INBOX_OPEN_STATUSES: readonly DevInboxStatus[] = ['new', 'seen', 'submitted', 'in_progress']
/** master 가 [확인](제출)할 수 있는 상태 — 실패·무시한 건도 다시 낼 수 있다 */
export const DEV_INBOX_SUBMITTABLE: readonly DevInboxStatus[] = ['new', 'seen', 'failed', 'dismissed']
/** master 가 [무시]할 수 있는 상태 */
export const DEV_INBOX_DISMISSABLE: readonly DevInboxStatus[] = ['new', 'seen', 'failed']
/** 다시 분석(항목 하나)할 수 있는 상태 — 러너가 가져간 뒤에는 바꾸지 않는다 */
export const DEV_INBOX_REANALYZABLE: readonly DevInboxStatus[] = ['new', 'seen', 'failed', 'dismissed']

export const INGEST_MAX_MESSAGES = 500
export const RUNNER_LEASE_MINUTES = 180
export const RUNNER_MAX_ATTEMPTS = 2
export const PROMPT_MAX_CHARS = 30000
export const NOTE_MAX_CHARS = 8000

export type DevInboxEvidence = {
  room_id: string
  room_name: string | null
  log_id: string
  sender: string | null
  is_self: boolean
  sent_at: string
  text: string
}

export type DevInboxWarning = { code: 'secret' | 'external' | 'destructive'; label: string; match: string }

export type DevInboxRelevance = { relevant: boolean | null; reason: string }

export type DevInboxItemSummary = {
  id: string
  kind: DevInboxKind
  title: string
  summary: string
  status: DevInboxStatus
  room_name: string | null
  evidence_count: number
  relevant: boolean | null
  warning_count: number
  needs_clarification: boolean
  created_at: string
  updated_at: string
  submitted_at: string | null
  finished_at: string | null
  /** 결과가 나왔는데 master 가 아직 안 봤다 — 종 빨간 점에 들어간다 */
  result_unseen: boolean
}

export type DevInboxItemDetail = DevInboxItemSummary & {
  evidence: DevInboxEvidence[]
  relevance: DevInboxRelevance
  prompt: string
  edited_prompt: string | null
  warnings: DevInboxWarning[]
  model: string | null
  seen_at: string | null
  submitted_by_login: string | null
  claimed_at: string | null
  heartbeat_at: string | null
  attempts: number
  result_note: string | null
  dismissed_at: string | null
}

export type DevInboxRunInfo = {
  id: string
  trigger: 'ingest' | 'reanalyze' | 'item'
  status: 'running' | 'ok' | 'failed'
  error_code: string | null
  error: string | null
  model: string | null
  message_count: number
  skipped_count: number
  item_count: number
  merged_count: number
  /** AI 가 낸 항목 중 새 카톡 근거가 없어 버린 수 */
  dropped_count: number
  started_at: string
  finished_at: string | null
}

export type DevInboxState = {
  ready: boolean
  last_run: DevInboxRunInfo | null
  /** 마지막으로 끝난 분석이 실패면 그 분석 — 화면 띠 · 종 점 */
  failing: DevInboxRunInfo | null
  running: boolean
  pending_messages: number
  watcher_seen_at: string | null
  /** 지난 24시간 분석 없이 맥락으로만 넘긴 카톡 — old = 7일 지난 글 · failed = 분석이 거듭 실패해 건너뜀 */
  skipped_recent: { old: number; failed: number }
}

export type DevInboxCount = {
  ready: boolean
  unread: number
  new_count: number
  failing: Pick<DevInboxRunInfo, 'error_code' | 'error' | 'finished_at'> | null
  running: boolean
}

/** 러너가 claim 으로 받는 한 건 */
export type RunnerItem = {
  id: string
  kind: DevInboxKind
  title: string
  summary: string
  /** 실제로 작업할 프롬프트 = master 가 고친 것(있으면) 아니면 AI 프롬프트 */
  prompt: string
  prompt_edited: boolean
  evidence: DevInboxEvidence[]
  relevance: DevInboxRelevance
  warnings: DevInboxWarning[]
  needs_clarification: boolean
  room_name: string | null
  submitted_by_login: string | null
  submitted_at: string | null
  attempts: number
  reclaimed: boolean
  lease_seconds: number
}

export type DevInboxListFilter = 'all' | 'open' | 'bug' | 'request' | 'work' | 'done' | 'dismissed'
export const DEV_INBOX_FILTERS: readonly DevInboxListFilter[] = ['all', 'open', 'bug', 'request', 'work', 'done', 'dismissed']

export const KIND_LABEL: Record<DevInboxKind, string> = { bug: '버그', request: '요청', other: '기타' }
export const STATUS_LABEL: Record<DevInboxStatus, string> = {
  new: '새 제보',
  seen: '확인함',
  submitted: '제출됨',
  in_progress: '작업 중',
  done: '완료',
  failed: '실패',
  dismissed: '무시함',
}
/** 분석 실패 코드 → 사람 말 */
export const RUN_ERROR_LABEL: Record<string, string> = {
  no_key: 'AI 키(GEMINI_API_KEY)가 서버에 없어요',
  credits: 'Gemini 크레딧이 바닥났어요(402)',
  http: 'Gemini 가 오류를 돌려줬어요',
  blocked: 'Gemini 가 이 카톡 묶음에 답하지 않았어요(안전 차단)',
  timeout: 'Gemini 응답이 너무 늦어요',
  network: 'Gemini 에 연결하지 못했어요',
  parse: 'AI 답을 읽지 못했어요',
  db: '분석 결과를 저장하지 못했어요',
}
