/**
 * Gemini 작은 클라이언트 — 공용(카톡 제보함 00289 · 주류 영업소통 AI 2026-10-25). 서버 전용(키를 읽는다).
 *   옛 경로 src/lib/dev-inbox/gemini.ts 는 이 파일을 그대로 다시 내보낸다(설계 liqsales §6-3 'callGemini 는 lib/ai 로 옮기고 dev-inbox 는 다시 내보낸다').
 *   주류 AI 는 키 이름 목록만 달리 넘긴다(LIQ_AI_GEMINI_KEY 먼저 — 메인 루프 추가 지시 4). 제보함 키 순서는 그대로다.
 *
 * 사장 "ai는 프리티풀 제미나이 키를 사용해줘" — 프리티풀 api(apps/api/src/ai: ai.service · ai-health · auto-reply-ai)의
 * 호출 방식·모델 순서를 그대로 따른다. SDK 를 더하지 않고 REST(fetch) 하나:
 *   POST https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent · 헤더 x-goog-api-key
 *
 * 모델 순서(프리티풀 261005 auto-reply 기준): GEMINI_MODEL(있으면 맨 앞) → gemini-2.5-flash(thinkingBudget 0) → gemini-flash-lite-latest(생각 설정 없음 —
 *   이 모델은 thinkingBudget 0 을 400 으로 거절). gemini-2.5-flash-lite 는 그 키에서 404 라 쓰지 않는다.
 * 다음 모델로 넘어가는 오류: 503·429·504·500·404·400 · UNAVAILABLE·overloaded·high demand·NOT_FOUND·no longer available·INVALID_ARGUMENT · 빈 답 · 시간 초과(남은 시간이 있으면).
 * **402(선불 크레딧 소진)는 바로 멈춘다** — 같은 키라 모델을 바꿔도 똑같이 막힌다(프리티풀 ai-health isCreditsError).
 * 401·403(키 틀림/권한) 같은 그 밖의 오류도 멈춘다.
 * 키 env(프리티풀): GEMINI_AI_KEY → GEMINI_API_KEY → GOOGLE_API_KEY → GOOGLE_GENERATIVE_AI_API_KEY. **Vercel env 끝 개행 함정** — 앞뒤 공백·글자 그대로의 \n 을 지운다.
 * 오류 문구에 키가 섞이지 않게 AIza… 와 키 값 자체를 [key] 로 가린다. 이 모듈은 키를 로그에 찍지 않는다.
 */

export const GEMINI_ENDPOINT = 'https://generativelanguage.googleapis.com/v1beta/models'
export const GEMINI_DEFAULT_MODELS = ['gemini-2.5-flash', 'gemini-flash-lite-latest'] as const

export type GeminiEnv = { key: string; model: string }

export type GeminiOk = { ok: true; text: string; model: string; tried: string[] }
export type GeminiFail = {
  ok: false
  /** blocked = 답이 비었고 이유가 안전 차단(SAFETY·PROHIBITED_CONTENT·BLOCKLIST…) — 같은 입력이면 또 막힌다(내용 탓 실패) */
  code: 'no_key' | 'credits' | 'http' | 'blocked' | 'timeout' | 'network'
  status: number
  message: string
  model: string | null
  tried: string[]
}
export type GeminiResult = GeminiOk | GeminiFail

type FetchLike = (input: string, init: { method: string; headers: Record<string, string>; body: string; signal?: AbortSignal }) => Promise<{
  ok: boolean
  status: number
  text: () => Promise<string>
}>

/** env 값 정리 — Vercel 말미 개행(실제 개행·글자 그대로의 \n)·따옴표 */
export function cleanEnvValue(v: string | undefined | null): string {
  return String(v ?? '').replace(/\\n/g, '').replace(/^["']|["']$/g, '').trim()
}

/** 키를 찾는 env 이름(앞에서부터 첫 값) — 제보함 기본 */
/** 프리티풀 이식(261208): 프리티풀 env 이름 GEMINI_AI_KEY 를 먼저, 없으면 GEMINI_API_KEY … */
export const GEMINI_KEY_ENV_NAMES = ['GEMINI_AI_KEY', 'GEMINI_API_KEY', 'GOOGLE_API_KEY', 'GOOGLE_GENERATIVE_AI_API_KEY'] as const

export function readGeminiEnv(env: Record<string, string | undefined> = process.env, keyNames: readonly string[] = GEMINI_KEY_ENV_NAMES): GeminiEnv {
  const key = keyNames.map((n) => cleanEnvValue(env[n])).find(Boolean) ?? ''
  return { key, model: cleanEnvValue(env.GEMINI_MODEL) }
}

export function geminiModelOrder(env: GeminiEnv): string[] {
  const list = [env.model, ...GEMINI_DEFAULT_MODELS].filter(Boolean)
  return [...new Set(list)]
}

/** thinkingBudget 0 을 받는 모델 — 2.5 flash 계열(lite 제외). lite-latest 는 400 으로 거절한다. */
export function supportsThinkingBudgetZero(model: string): boolean {
  return /gemini-2\.5-flash(?!-lite)/.test(model)
}

export function maskKey(s: string, key?: string): string {
  let out = String(s ?? '').replace(/AIza[\w-]+/g, '[key]')
  if (key && key.length >= 8) out = out.split(key).join('[key]')
  return out
}

export function isCreditsText(s: string): boolean {
  return /\b402\b|Payment Required|prepayment credits/i.test(s)
}

const FALLTHROUGH_STATUS = new Set([400, 404, 429, 500, 503, 504])
const FALLTHROUGH_TEXT = /UNAVAILABLE|overloaded|high demand|NOT_FOUND|no longer available|INVALID_ARGUMENT|RESOURCE_EXHAUSTED/i

export type CallGeminiOptions = {
  system: string
  user: string
  env?: GeminiEnv
  fetchImpl?: FetchLike
  /** 전체 시간 예산(ms) — 모델을 바꿔 가며 이 안에서. 기본 48초(라우트 maxDuration 60 안). */
  budgetMs?: number
  /** 모델 하나의 최대 대기(ms) — 기본 35초 */
  perModelMs?: number
  temperature?: number
  maxOutputTokens?: number
  json?: boolean
  /** 다음 모델로 넘어갈 때 남아 있어야 하는 시간(ms) — 기본 4초(제보함). 짧은 예산(답장 추천 3.5초)은 낮춰 넘긴다 */
  minLeftMs?: number
  /** 이미지(사내 채팅 이미지 분석) — inlineData 로 글 앞에 붙인다. 없으면 종전 그대로 글 하나 */
  images?: Array<{ mimeType: string; data: string }>
}

export async function callGemini(opts: CallGeminiOptions): Promise<GeminiResult> {
  const env = opts.env ?? readGeminiEnv()
  const tried: string[] = []
  if (!env.key) return { ok: false, code: 'no_key', status: 0, message: 'GEMINI_API_KEY 없음', model: null, tried }
  const doFetch: FetchLike = opts.fetchImpl ?? (fetch as unknown as FetchLike)
  const budget = opts.budgetMs ?? 48_000
  const perModel = opts.perModelMs ?? 35_000
  const started = Date.now()
  let last: GeminiFail | null = null

  for (const model of geminiModelOrder(env)) {
    const remaining = budget - (Date.now() - started)
    if (remaining < (opts.minLeftMs ?? 4_000)) break
    tried.push(model)
    const generationConfig: Record<string, unknown> = {
      temperature: opts.temperature ?? 0.2,
      topP: 0.9,
      maxOutputTokens: opts.maxOutputTokens ?? 8192,
    }
    if (opts.json !== false) generationConfig.responseMimeType = 'application/json'
    if (supportsThinkingBudgetZero(model)) generationConfig.thinkingConfig = { thinkingBudget: 0 }
    const body = JSON.stringify({
      systemInstruction: { parts: [{ text: opts.system }] },
      contents: [{ role: 'user', parts: [...(opts.images ?? []).map((im) => ({ inlineData: { mimeType: im.mimeType, data: im.data } })), { text: opts.user }] }],
      generationConfig,
    })
    const ctrl = new AbortController()
    const waitMs = Math.min(perModel, remaining)
    const timer = setTimeout(() => ctrl.abort(), waitMs)
    try {
      const res = await doFetch(`${GEMINI_ENDPOINT}/${encodeURIComponent(model)}:generateContent`, {
        method: 'POST',
        headers: { 'Content-Type': 'application/json', 'x-goog-api-key': env.key },
        body,
        signal: ctrl.signal,
      })
      const raw = await res.text().catch(() => '')
      if (!res.ok) {
        const msg = maskKey(raw, env.key).replace(/\s+/g, ' ').slice(0, 300)
        if (res.status === 402 || isCreditsText(raw)) {
          return { ok: false, code: 'credits', status: res.status, message: msg || 'Payment Required', model, tried }
        }
        last = { ok: false, code: 'http', status: res.status, message: msg || `HTTP ${res.status}`, model, tried }
        if (FALLTHROUGH_STATUS.has(res.status) || FALLTHROUGH_TEXT.test(raw)) continue
        return last
      }
      const text = extractText(raw)
      if (!text) {
        const why = finishReasonOf(raw)
        const blocked = /SAFETY|PROHIBITED|BLOCKLIST|SPII|RECITATION|OTHER/i.test(why)
        last = { ok: false, code: blocked ? 'blocked' : 'http', status: res.status, message: `빈 답(${why || 'no text'})`, model, tried }
        continue
      }
      return { ok: true, text, model, tried }
    } catch (e) {
      const aborted = ctrl.signal.aborted || (e as Error)?.name === 'AbortError'
      last = aborted
        ? { ok: false, code: 'timeout', status: 0, message: `${Math.round(waitMs / 1000)}초 안에 답이 없었어요`, model, tried }
        : { ok: false, code: 'network', status: 0, message: maskKey(String((e as Error)?.message ?? e), env.key).slice(0, 200), model, tried }
      continue
    } finally {
      clearTimeout(timer)
    }
  }
  return last ?? { ok: false, code: 'timeout', status: 0, message: '시간 예산을 다 썼어요', model: null, tried }
}

function extractText(raw: string): string {
  try {
    const j = JSON.parse(raw) as { candidates?: Array<{ content?: { parts?: Array<{ text?: unknown; thought?: unknown }> } }> }
    const parts = j.candidates?.[0]?.content?.parts ?? []
    return parts.filter((p) => p && p.thought !== true && typeof p.text === 'string').map((p) => String(p.text)).join('').trim()
  } catch {
    return ''
  }
}

function finishReasonOf(raw: string): string {
  try {
    const j = JSON.parse(raw) as { candidates?: Array<{ finishReason?: string }>; promptFeedback?: { blockReason?: string } }
    return j.candidates?.[0]?.finishReason || j.promptFeedback?.blockReason || ''
  } catch {
    return ''
  }
}
