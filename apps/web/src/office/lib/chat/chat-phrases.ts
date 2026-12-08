/**
 * 채팅 자주 쓰는 말 + 입력칸 '꾹 눌러 위아래' 스피너(261128 사장 "자주쓰는 말 · 수치들만 조정 · 셔< 퍼 하 도 스피너로").
 * 골든타워 단체방 552,113줄(카톡 내보내기)을 틀(숫자·종목 자리)로 묶어 많이 쓴 순서대로 골랐다.
 * 투입 명령(방번호 + 이름)과 호실 종료(사장 "골든타워는 채팅에 호실종료 메크로는 필요없음")는 넣지 않는다 — 가게 이름만 부르는 줄도 뺐다.
 * 스피너 칸 = 숫자(2인 · 1ㅃ · 4빵 …)와 종목 글자(셔·퍼·하 / 셔츠·퍼블·하퍼). 다른 글은 그대로.
 */

/** custom = 내가 추가한 말(지울 수 있다) */
export type ChatPhraseGroup = { title: string; items: string[]; custom?: boolean }

/** 내가 추가한 말 — 서버(employee_chat_phrases · 00397)가 정답, 이 기기 localStorage 는 바로 보이게 둔 사본. 최대 개수·글자 수 */
export const CUSTOM_PHRASE_MAX = 30
export const CUSTOM_PHRASE_LEN = 200
export const CUSTOM_PHRASE_TITLE = '내가 추가한 말'
const customKey = (owner: string) => `chat-phrases:v1:${owner}`

/** 한 줄 정리 — 앞뒤 공백·연속 빈 줄 정리, 글자 수 상한. 빈 글이면 '' */
export function cleanCustomPhrase(text: string): string {
  return text.replace(/\r/g, '').split('\n').map((l) => l.replace(/\s+$/u, '')).join('\n').replace(/\n{3,}/g, '\n\n').trim().slice(0, CUSTOM_PHRASE_LEN)
}

/** 아무 값 → 정리된 글 배열(글만 · 빈 글·겹친 글 빼고 · 최대 개수) — 서버 저장·기기 읽기 같이 쓴다 */
export function sanitizeCustomPhrases(raw: unknown): string[] {
  if (!Array.isArray(raw)) return []
  const out: string[] = []
  for (const t of raw) {
    const c = typeof t === 'string' ? cleanCustomPhrase(t) : ''
    if (c && !out.includes(c)) out.push(c)
    if (out.length >= CUSTOM_PHRASE_MAX) break
  }
  return out
}

/** 서버 목록 + 이 기기에만 있던 말(서버 저장 전에 추가한 것) — 서버 순서 먼저 */
export function mergeCustomPhrases(server: string[], local: unknown): string[] {
  return sanitizeCustomPhrases([...server, ...sanitizeCustomPhrases(local)])
}

/** 이 기기 사본(서버가 늦거나 안 될 때 바로 보이게) */
export function readCustomPhrases(owner: string): string[] {
  try {
    return sanitizeCustomPhrases(JSON.parse(window.localStorage.getItem(customKey(owner)) || '[]'))
  } catch { return [] }
}

/** 이 기기 말을 서버에 한 번 합쳤다(그 뒤로는 서버가 정답) */
const syncedKey = (owner: string) => `chat-phrases:v1:${owner}:synced`
export function customPhrasesSynced(owner: string): boolean {
  try { return window.localStorage.getItem(syncedKey(owner)) === '1' } catch { return false }
}
export function setCustomPhrasesSynced(owner: string, on: boolean): void {
  try { if (on) window.localStorage.setItem(syncedKey(owner), '1'); else window.localStorage.removeItem(syncedKey(owner)) } catch { /* 이번 화면만 */ }
}

export function writeCustomPhrases(owner: string, list: string[]): void {
  try { window.localStorage.setItem(customKey(owner), JSON.stringify(list.slice(0, CUSTOM_PHRASE_MAX))) } catch { /* 사생활 보호 창 등 — 이번 화면에서만 */ }
}

/** 새 말을 맨 앞에(같은 글이 있으면 앞으로 옮김) */
export function addCustomPhrase(list: string[], text: string): string[] {
  const t = cleanCustomPhrase(text)
  if (!t) return list
  return [t, ...list.filter((x) => x !== t)].slice(0, CUSTOM_PHRASE_MAX)
}

/** 기본 묶음 앞에 '내가 추가한 말' 묶음(있을 때만) */
export function withCustomPhrases(groups: ChatPhraseGroup[], custom: string[]): ChatPhraseGroup[] {
  return custom.length ? [{ title: CUSTOM_PHRASE_TITLE, items: custom, custom: true }, ...groups] : groups
}

export const GOLTA_PHRASES: ChatPhraseGroup[] = [
  {
    title: '대기 부탁',
    items: [
      '셔 2인 새방 대기 부탁드립니다',
      '셔 2인 대기자 부탁합니다',
      '퍼 3인 1ㅃ 대기 부탁드립니다',
      '셔 신규 2인 대기 부탁드립니다',
      '셔츠 4인 2빵 대기 부탁드립니다',
      '퍼 하퍼 2인 1ㅃ 대기 부탁드립니다',
      '퍼 하퍼 2인 새방 대기 부탁드립니다',
      '퍼 하퍼 4인 2ㅃ 안본인원 대기 부탁드립니다',
      '셔 3인 1ㅃㄲ 대기 부탁드려요',
      '셔 2인 1ㅃ 대기 부탁드립니다 일행추가요',
      '셔 4인 다시맞추는방 대기 부탁드립니다',
      '셔 땁 대기 부탁해요',
    ],
  },
  {
    title: '초이스',
    items: [
      '셔츠 3인 초이스 있어요',
      '셔츠 2인 초이스 있습니다 대기 부탁드립니다',
      '셔 땁 초이스 있어요',
      '퍼 신규 2인 초이스요',
      '셔츠 초이스요',
    ],
  },
  {
    title: '짧게',
    items: ['셔 대기 있어요', '퍼셔 상관없이 4인 1빵', 'ㄱㅇ', '가요'],
  },
]

export type SpinToken = { start: number; end: number; kind: 'num' | 'tag'; text: string }

const SHORT = ['셔', '퍼', '하']
const LONG = ['셔츠', '퍼블', '하퍼']
const LONG_FULL = ['셔츠', '퍼블릭', '하퍼']
const TAG = '셔츠|퍼블릭|퍼블|하퍼|셔|퍼|하'
/** 종목 글자 묶음 — 줄 처음·띄어쓰기·쉼표 뒤에서 시작해 숫자·띄어쓰기·끝 앞에서 끝나는 것만('하세요'·'퍼셔상관없이' 같은 낱말 속 글자는 아니다) */
const TAG_RUN = new RegExp(`(^|[\\s,./·(])((?:${TAG})+)(?=$|[\\s,./·)\\d])`, 'g')
const TAG_ONE = new RegExp(TAG, 'g')

export function tagFamily(tag: string): string[] {
  if (tag.length === 1) return SHORT
  return tag === '퍼블릭' ? LONG_FULL : LONG
}

/** 글 속 스피너 칸들(앞에서부터) */
export function spinTokens(text: string): SpinToken[] {
  const out: SpinToken[] = []
  TAG_RUN.lastIndex = 0
  for (let m = TAG_RUN.exec(text); m; m = TAG_RUN.exec(text)) {
    const base = m.index + m[1].length
    TAG_ONE.lastIndex = 0
    for (let t = TAG_ONE.exec(m[2]); t; t = TAG_ONE.exec(m[2])) {
      out.push({ start: base + t.index, end: base + t.index + t[0].length, kind: 'tag', text: t[0] })
    }
  }
  const num = /\d+/g
  for (let m = num.exec(text); m; m = num.exec(text)) {
    if (m[0].length > 3) continue
    out.push({ start: m.index, end: m.index + m[0].length, kind: 'num', text: m[0] })
  }
  return out.sort((a, b) => a.start - b.start)
}

function numRange(text: string, tok: SpinToken) {
  const after = text.slice(tok.end, tok.end + 1)
  const min = after === '인' ? 1 : 0
  const max = tok.text.length >= 3 ? 999 : 99
  return { min, max }
}

/** steps 만큼(위로 = +) 돌린 값 — 숫자는 끝에서 멈추고, 종목은 셔→퍼→하→셔 로 돈다 */
export function spinValue(text: string, tok: SpinToken, steps: number): string {
  if (tok.kind === 'tag') {
    const fam = tagFamily(tok.text)
    const i = fam.indexOf(tok.text)
    if (i < 0) return tok.text
    return fam[(((i + steps) % fam.length) + fam.length) % fam.length]
  }
  const { min, max } = numRange(text, tok)
  const n = Number(tok.text)
  return String(Math.min(max, Math.max(min, n + steps)))
}

/** 한 칸을 steps 만큼 돌린 새 글과 그 칸의 새 자리 */
export function spinApply(text: string, tok: SpinToken, steps: number): { text: string; token: SpinToken } {
  const v = spinValue(text, tok, steps)
  return {
    text: text.slice(0, tok.start) + v + text.slice(tok.end),
    token: { ...tok, end: tok.start + v.length, text: v },
  }
}

/** 칸 위·아래에 보여 줄 다음·앞 값(끝이면 null) */
export function spinNeighbors(text: string, tok: SpinToken): { up: string | null; down: string | null } {
  const up = spinValue(text, tok, 1)
  const down = spinValue(text, tok, -1)
  return { up: up === tok.text ? null : up, down: down === tok.text ? null : down }
}

/** 판에서 고른 말을 입력칸에 — 비었거나 판이 넣은 글 그대로면 바꾸고, 직접 쓴 글이 있으면 다음 줄에 붙인다 */
export function placePhrase(current: string, phrase: string, fromPanel: boolean, maxLength?: number): string {
  const next = !current.trim() || fromPanel ? phrase : `${current.replace(/\s+$/, '')}\n${phrase}`
  return maxLength ? next.slice(0, maxLength) : next
}
