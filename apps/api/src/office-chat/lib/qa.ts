/**
 * 사내 채팅 **QA 보드(서랍 '노션' 탭 · 00387)** — 서버·화면이 같이 쓰는 계약 + 순수 함수(시험 = qa.test.ts). 클라이언트 번들에도 들어간다(DB·env 없음).
 *
 * 사장(2026-11-19): 서랍 방 이름 아래 밑줄 탭 [엘리먼트 | 노션] · 노션 = 노션 'QA' 데이터베이스처럼 이슈 처리 상황(상태별 보드) ·
 *   "실제로 해당 버그가 처리되면 완료" → 카드에 걸린 작업(dev_inbox_items)이 done 이 되면 카드가 저절로 '작업 완료'로 옮겨진다.
 *
 * API = POST /api/office-chat (사내 채팅과 같은 세션·권한 — access.ts)
 *   qa_list{}                         → { cards: QaCardSummary[], can_handoff, can_kakao }   (읽을 때 이슈·작업 카드 채우기 + 작업 상태 따라 옮기기)
 *   qa_get{id}                        → { card: QaCard, comments, origin, can_handoff }
 *   qa_save{id?, patch}               → { card }   (id 없음 = 새 카드 · patch = 고칠 칸만)
 *   qa_move{id, status}               → { card }   (손으로 옮김 — 작업 상태가 나중에 바뀌면 그게 이긴다)
 *   qa_delete{id}                     → { ok }     (지움 — 출처 카드도 다시 안 생긴다)
 *   qa_comment{card_id, body} · qa_comment_delete{id}
 *   qa_handoff{id, edited?}           → 사장(master@aa.aa)만 — 작업함 submitted(이슈 카드는 그 이슈의 넘기기 그대로)
 *   사진 = 채팅과 같은 upload_url → 저장소 경로를 photos 에(번호 n 은 '테스트 내용' 몇 번 줄인지).
 */

export const QA_STATUSES = ['todo', 'redo', 'doing', 'done', 'hold'] as const
export type QaStatus = (typeof QA_STATUSES)[number]
/** 보드에 펼쳐 보이는 칸(보류는 '숨긴 그룹' — 녹화의 '그룹 더 불러오기' 자리) */
export const QA_BOARD_STATUSES: readonly QaStatus[] = ['todo', 'redo', 'doing', 'done']

export const QA_STATUS_LABEL: Record<QaStatus, string> = {
  todo: '수정 요청',
  redo: '재수정 요청',
  doing: '진행 중',
  done: '작업 완료',
  hold: '보류',
}

/** 노션 색 이름 — 화면 색은 qaKit 이 라이트/나이트로 고른다(앱 유리 점 색도 여기서 #hex) */
export type QaTone = 'red' | 'orange' | 'yellow' | 'green' | 'blue' | 'purple' | 'pink' | 'brown' | 'gray'
export const QA_STATUS_TONE: Record<QaStatus, QaTone> = { todo: 'red', redo: 'orange', doing: 'yellow', done: 'blue', hold: 'gray' }

export const QA_KINDS = ['bug', 'feature'] as const
export type QaKind = (typeof QA_KINDS)[number]
export const QA_KIND_LABEL: Record<QaKind, string> = { bug: '버그', feature: '추가개발' }

/** 테스트 기기 = 고르는 칸(지어낸 기록 아님). 색 = 녹화의 노션 태그 색(iPhone 노랑 · Galaxy 파랑 · Windows 초록) */
export const QA_DEVICES = [
  { key: 'iphone', label: 'iPhone (iOS)', tone: 'yellow' },
  { key: 'galaxy', label: 'Galaxy (Android)', tone: 'blue' },
  { key: 'win', label: 'Windows (Chrome)', tone: 'green' },
  { key: 'mac', label: 'Mac (Safari)', tone: 'purple' },
  { key: 'ipad', label: 'iPad (iPadOS)', tone: 'pink' },
] as const satisfies ReadonlyArray<{ key: string; label: string; tone: QaTone }>
export type QaDevice = (typeof QA_DEVICES)[number]['key']
export const QA_DEVICE_KEYS: readonly QaDevice[] = QA_DEVICES.map((d) => d.key)
export const qaDeviceOf = (k: string) => QA_DEVICES.find((d) => d.key === k) ?? null

export const QA_RECHECK_RESULTS = ['ok', 'open', 'partial'] as const
export type QaRecheckResult = (typeof QA_RECHECK_RESULTS)[number]
export const QA_RECHECK_LABEL: Record<QaRecheckResult, string> = { ok: '정상', open: '미해결', partial: '부분 해결' }

export type QaSource = 'manual' | 'issue' | 'dev_inbox'
export const QA_SOURCE_LABEL: Record<QaSource, string> = { manual: '직접 등록', issue: '사내 채팅 이슈', dev_inbox: '작업함' }

/** 한도 — 서버가 자르고 화면 입력칸도 같은 값 */
export const QA_LIMITS = {
  title: 200, feature: 40, project: 80, lines: 30, line: 500, photos: 20, photoNote: 120, memo: 500, comment: 1000, edited: 8000,
} as const

export const QA_PROJECT_KEYS = ['device', 'app_version', 'account', 'network'] as const
export type QaProjectKey = (typeof QA_PROJECT_KEYS)[number]
/** device = 기기 모델(글) — 고르는 '테스트 기기'(devices 태그)와 다른 칸 */
export const QA_PROJECT_LABEL: Record<QaProjectKey, string> = { device: '기기 모델', app_version: '앱 버전', account: '계정 유형', network: '네트워크' }
export const QA_PROJECT_HINT: Record<QaProjectKey, string> = { device: '예: 아이폰 15 · 갤럭시 S23', app_version: '예: iOS 앱 2.3', account: '예: 마스터 · 직원 · 프리랜서', network: '예: Wi-Fi · LTE' }

export type QaProject = Partial<Record<QaProjectKey, string>>
export type QaPhoto = { path: string; name: string; size: number; mime: string; w?: number; h?: number; n: number; note?: string; url?: string | null }
export type QaRecheck = { date?: string | null; result?: QaRecheckResult | null; memo?: string }

/** 작업(dev_inbox_items) 상태 → 카드 칸. 없는 값(new·seen) = 그대로 둔다 */
export const QA_DEV_TO_STATUS: Record<string, QaStatus> = { submitted: 'doing', in_progress: 'doing', done: 'done', failed: 'redo', dismissed: 'hold' }

/** 작업 상태 글(IssueCard DEV_LABEL 과 같은 말) */
export const QA_DEV_LABEL: Record<string, string> = {
  submitted: '작업 대기 중', in_progress: '클로드 작업 중', done: '작업 완료', failed: '작업 실패', dismissed: '작업함에서 무시됨', new: '작업함 확인 전', seen: '작업함 확인 전',
}

export interface QaCardSummary {
  id: string
  title: string
  kind: QaKind
  status: QaStatus
  feature: string
  sub_feature: string
  devices: QaDevice[]
  test_date: string | null
  source: QaSource
  dev_status: string | null
  /** 작업 상태가 옮긴 칸(손으로 옮긴 것 아님) */
  auto: boolean
  photo_count: number
  comment_count: number
  recheck_result: QaRecheckResult | null
  created_by_name: string
  created_at: string
  updated_at: string
}

export interface QaCard extends QaCardSummary {
  project: QaProject
  steps: string[]
  photos: QaPhoto[]
  requests: string[]
  recheck: QaRecheck
  handed_by_login: string | null
  handed_at: string | null
  status_by_login: string | null
  status_at: string | null
  dev_result: string | null
  dev_finished_at: string | null
  /** 사장이 지금 작업 맡기기를 누를 수 있나(권한 빼고 상태만) */
  can_handoff_state: boolean
}

export interface QaComment { id: string; author_id: string; author_name: string; body: string; created_at: string; mine: boolean }

/** 출처 원문(이슈 = 채팅 글 + AI 설명 · 작업함 = 요약) — 읽기 전용 */
export interface QaOrigin { kind: 'issue' | 'dev_inbox'; who: string; at: string | null; place: string; text: string; explanation: string }

export const isQaStatus = (v: unknown): v is QaStatus => typeof v === 'string' && (QA_STATUSES as readonly string[]).includes(v)
export const isQaKind = (v: unknown): v is QaKind => typeof v === 'string' && (QA_KINDS as readonly string[]).includes(v)
const isYmd = (v: unknown): v is string => typeof v === 'string' && /^\d{4}-\d{2}-\d{2}$/.test(v) && Number.isFinite(new Date(`${v}T00:00:00Z`).getTime())
const clean = (v: unknown, max: number) => String(v ?? '').replace(/\u0000/g, '').replace(/\r\n/g, '\n').trim().slice(0, max)
const oneLineOf = (v: unknown, max: number) => clean(v, max * 2).replace(/\s*\n+\s*/g, ' ').slice(0, max)

/**
 * 작업 상태가 바뀌었으면 카드를 옮긴다(순수). seen = 마지막으로 반영한 작업 상태.
 *  · 작업 없음 → 그대로 · 같은 상태 → 그대로(손으로 옮긴 칸을 지킨다) · 새 상태 → 매핑된 칸(매핑 없는 new·seen 은 칸은 그대로, seen 만 갱신)
 */
export function qaFollowDev(status: QaStatus, seen: string | null, dev: string | null): { status: QaStatus; seen: string | null; changed: boolean } {
  if (!dev || dev === seen) return { status, seen, changed: false }
  const next = QA_DEV_TO_STATUS[dev] ?? status
  return { status: next, seen: dev, changed: true }
}

/** 이 상태의 작업이면 (다시) 맡길 수 있다 — 없음 · 실패 · 무시됨 */
export const qaCanRehand = (dev: string | null | undefined) => !dev || dev === 'failed' || dev === 'dismissed'

/** 줄 목록 정리 — 빈 줄 버림 · 줄 수·길이 자름 */
export function qaLines(v: unknown): string[] {
  if (!Array.isArray(v)) return []
  return v.map((x) => clean(x, QA_LIMITS.line)).filter(Boolean).slice(0, QA_LIMITS.lines)
}

export function qaDevices(v: unknown): QaDevice[] {
  if (!Array.isArray(v)) return []
  const out: QaDevice[] = []
  for (const x of v) if (typeof x === 'string' && (QA_DEVICE_KEYS as readonly string[]).includes(x) && !out.includes(x as QaDevice)) out.push(x as QaDevice)
  return out
}

export function qaProject(v: unknown): QaProject {
  const o = (v && typeof v === 'object' && !Array.isArray(v) ? v : {}) as Record<string, unknown>
  const out: QaProject = {}
  for (const k of QA_PROJECT_KEYS) {
    const s = oneLineOf(o[k], QA_LIMITS.project)
    if (s) out[k] = s
  }
  return out
}

export function qaRecheck(v: unknown): QaRecheck {
  const o = (v && typeof v === 'object' && !Array.isArray(v) ? v : {}) as Record<string, unknown>
  const out: QaRecheck = {}
  if (isYmd(o.date)) out.date = o.date
  if (typeof o.result === 'string' && (QA_RECHECK_RESULTS as readonly string[]).includes(o.result)) out.result = o.result as QaRecheckResult
  const memo = clean(o.memo, QA_LIMITS.memo)
  if (memo) out.memo = memo
  return out
}

/** 사진 경로 = 사내 채팅 업로드 경로 꼴만(남의 버킷·다른 폴더 경로 거절) — server.ts PATH_RX 와 같은 꼴 */
export const QA_PHOTO_PATH_RX = /^office\/\d{4}-\d{2}\/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\/[A-Za-z0-9_.-]{1,140}$/

export function qaPhotos(v: unknown): QaPhoto[] {
  if (!Array.isArray(v)) return []
  const out: QaPhoto[] = []
  for (const raw of v) {
    if (!raw || typeof raw !== 'object') continue
    const p = raw as Record<string, unknown>
    const path = String(p.path ?? '')
    if (!QA_PHOTO_PATH_RX.test(path) || out.some((x) => x.path === path)) continue
    const mime = String(p.mime ?? '')
    if (!mime.startsWith('image/')) continue
    const n = Number(p.n)
    const dim = (x: unknown) => (typeof x === 'number' && Number.isInteger(x) && x >= 1 && x <= 20000 ? x : undefined)
    const photo: QaPhoto = {
      path,
      name: clean(p.name, 140) || 'photo',
      size: Math.max(0, Math.min(Number(p.size) || 0, 200 * 1024 * 1024)),
      mime: mime.slice(0, 80),
      n: Number.isInteger(n) && n >= 1 && n <= 99 ? n : out.length + 1,
    }
    const w = dim(p.w)
    const h = dim(p.h)
    if (w && h) { photo.w = w; photo.h = h }
    const note = oneLineOf(p.note, QA_LIMITS.photoNote)
    if (note) photo.note = note
    out.push(photo)
    if (out.length >= QA_LIMITS.photos) break
  }
  return out
}

export type QaPatch = Partial<{
  title: string; kind: QaKind; status: QaStatus; feature: string; sub_feature: string; devices: QaDevice[]; test_date: string | null
  project: QaProject; steps: string[]; photos: QaPhoto[]; requests: string[]; recheck: QaRecheck
}>

/**
 * 화면이 보낸 patch → 저장할 칸만(모르는 칸 버림 · 값 정리). title 이 빈 글이면 bad.
 * status 는 qa_save 에서도 받는다(새 카드를 그 칸에 만들기) — 손으로 옮긴 것으로 적힌다.
 */
export function qaCleanPatch(raw: unknown): { patch: QaPatch; bad: string | null } {
  const o = (raw && typeof raw === 'object' && !Array.isArray(raw) ? raw : {}) as Record<string, unknown>
  const patch: QaPatch = {}
  if ('title' in o) {
    const t = oneLineOf(o.title, QA_LIMITS.title)
    if (!t) return { patch, bad: '제목을 적어 주세요' }
    patch.title = t
  }
  if ('kind' in o) { if (!isQaKind(o.kind)) return { patch, bad: '종류가 틀렸어요' }; patch.kind = o.kind }
  if ('status' in o) { if (!isQaStatus(o.status)) return { patch, bad: '상태가 틀렸어요' }; patch.status = o.status }
  if ('feature' in o) patch.feature = oneLineOf(o.feature, QA_LIMITS.feature)
  if ('sub_feature' in o) patch.sub_feature = oneLineOf(o.sub_feature, QA_LIMITS.feature)
  if ('devices' in o) patch.devices = qaDevices(o.devices)
  if ('test_date' in o) {
    if (o.test_date === null || o.test_date === '') patch.test_date = null
    else if (isYmd(o.test_date)) patch.test_date = o.test_date
    else return { patch, bad: '날짜가 틀렸어요' }
  }
  if ('project' in o) patch.project = qaProject(o.project)
  if ('steps' in o) patch.steps = qaLines(o.steps)
  if ('requests' in o) patch.requests = qaLines(o.requests)
  if ('photos' in o) patch.photos = qaPhotos(o.photos)
  if ('recheck' in o) patch.recheck = qaRecheck(o.recheck)
  return { patch, bad: null }
}

/**
 * 재확인 결과를 적으면 칸도 맞춘다 — 작업 완료 카드에 '미해결'·'부분 해결' = 재수정 요청(QA 흐름: 고쳤다는데 아직 남음).
 * 정상이면 그대로. 다른 칸이면 그대로.
 */
export function qaStatusAfterRecheck(status: QaStatus, before: QaRecheckResult | null | undefined, after: QaRecheckResult | null | undefined): QaStatus {
  if (status !== 'done' || !after || after === before) return status
  return after === 'open' || after === 'partial' ? 'redo' : status
}

/** 카드 → 글(공유·작업 지시문 본문). 사진은 개수만(서명 주소는 1시간이라 넣지 않는다) */
export function qaCardText(c: Pick<QaCard, 'title' | 'kind' | 'status' | 'feature' | 'sub_feature' | 'devices' | 'test_date' | 'project' | 'steps' | 'photos' | 'requests' | 'recheck'>): string {
  const lines: string[] = [`[${QA_KIND_LABEL[c.kind]}] ${c.title}`, `상태: ${QA_STATUS_LABEL[c.status]}`]
  if (c.feature || c.sub_feature) lines.push(`기능: ${[c.feature, c.sub_feature].filter(Boolean).join(' › ')}`)
  if (c.devices.length) lines.push(`테스트 기기: ${c.devices.map((d) => qaDeviceOf(d)?.label ?? d).join(', ')}`)
  if (c.test_date) lines.push(`테스트일: ${c.test_date}`)
  const proj = QA_PROJECT_KEYS.filter((k) => c.project[k]).map((k) => `${QA_PROJECT_LABEL[k]}: ${c.project[k]}`)
  if (proj.length) lines.push('', '프로젝트 정보', ...proj.map((x) => `- ${x}`))
  if (c.steps.length) lines.push('', '테스트 내용', ...c.steps.map((s, i) => `${i + 1}. ${s}`))
  if (c.photos.length) lines.push(`(사진 ${c.photos.length}장 — 번호 = 테스트 내용 줄)`)
  if (c.requests.length) lines.push('', '수정 요청 / 의견', ...c.requests.map((s) => `- ${s}`))
  const rc = c.recheck
  if (rc.date || rc.result || rc.memo) {
    lines.push('', '재확인 결과')
    if (rc.date) lines.push(`- 테스트 날짜: ${rc.date}`)
    if (rc.result) lines.push(`- 결과: ${QA_RECHECK_LABEL[rc.result]}`)
    if (rc.memo) lines.push(`- 메모: ${rc.memo}`)
  }
  return lines.join('\n')
}

/** 보드 검색 — 제목·기능·기기 이름에 글이 들어 있나(대소문자 무시) */
export function qaMatches(c: Pick<QaCardSummary, 'title' | 'feature' | 'sub_feature' | 'devices'>, query: string): boolean {
  const q = query.trim().toLowerCase()
  if (!q) return true
  const hay = [c.title, c.feature, c.sub_feature, ...c.devices.map((d) => qaDeviceOf(d)?.label ?? '')].join(' ').toLowerCase()
  return q.split(/\s+/).every((w) => hay.includes(w))
}

export type QaSort = 'updated' | 'created' | 'test_date'
export const QA_SORT_LABEL: Record<QaSort, string> = { updated: '최근 고친 순', created: '최근 만든 순', test_date: '테스트일 순' }

export function qaSorted<T extends Pick<QaCardSummary, 'updated_at' | 'created_at' | 'test_date'>>(list: readonly T[], sort: QaSort): T[] {
  const by = (c: T) => (sort === 'created' ? c.created_at : sort === 'test_date' ? c.test_date ?? '' : c.updated_at)
  return [...list].sort((a, b) => (by(a) < by(b) ? 1 : by(a) > by(b) ? -1 : 0))
}

/** 상태별로 묶기(보드 칸) — 칸 안 순서는 정렬 그대로 */
export function qaGroups<T extends Pick<QaCardSummary, 'status'>>(list: readonly T[]): Record<QaStatus, T[]> {
  const out = Object.fromEntries(QA_STATUSES.map((s) => [s, [] as T[]])) as Record<QaStatus, T[]>
  for (const c of list) (out[c.status] ?? out.todo).push(c)
  return out
}
