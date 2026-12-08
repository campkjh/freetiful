/**
 * 사내 채팅 DB 손잡이 — 원라인 src/lib/dev-inbox/db.ts 를 프리티풀로 옮긴 것(같은 모양: q · withTx · DiDb · pgCode · isTableMissing · iso · DiTimeoutError).
 * 서버 전용. Prisma 를 거치지 않는 raw SQL(pg) — 표는 전용 스키마 office(prisma/office/0001_office_chat.sql)에 있어 Prisma 가 보지도 지우지도 않는다.
 *
 * 풀: 프로세스에 하나(max 4) · 처음 쓸 때 만든다 · DATABASE_URL(Railway 사설망 — 로컬 시험은 DATABASE_PUBLIC_URL 을 DATABASE_URL 로 넣는다).
 *   세션 SET 금지(설정은 트랜잭션 안 SET LOCAL 만) · 연결은 짧게(Gemini 를 기다리는 동안 연결을 쥐지 않는다) · 질의마다 시간 상한.
 * 시험: globalThis.__devInboxDb 에 가짜 손잡이를 끼우면 그걸 쓴다(원라인과 같은 이름).
 */
import { Pool } from 'pg'

export type DiRows = { rows: Record<string, unknown>[]; rowCount?: number | null }
export interface DiQueryable {
  query: (text: string, values?: unknown[]) => Promise<DiRows>
}
export interface DiClient extends DiQueryable {
  release: (err?: Error | boolean) => void
}
export interface DiDb extends DiQueryable {
  connect?: () => Promise<DiClient>
}

let pool: Pool | null = null

/** 사설망(*.railway.internal)·로컬은 SSL 없이, 그 밖(Railway TCP 프록시 등)은 SSL(자체 서명 허용). URL 의 sslmode 는 우리가 정한다 */
function poolConfig(raw: string): { connectionString: string; ssl: false | { rejectUnauthorized: boolean } } {
  const cleaned = raw.replace(/\\n/g, '').trim()
  let host = ''
  let sslmode = ''
  let connectionString = cleaned
  try {
    const u = new URL(cleaned)
    host = u.hostname
    sslmode = (u.searchParams.get('sslmode') ?? '').toLowerCase()
    u.searchParams.delete('sslmode')
    // Prisma 전용 꼬리(schema·connection_limit·pgbouncer)는 pg 가 모른다 — 떼어 낸다
    for (const k of ['schema', 'connection_limit', 'pool_timeout', 'pgbouncer', 'statement_cache_size']) u.searchParams.delete(k)
    connectionString = u.toString()
  } catch { /* 이상한 값 = 그대로(연결 때 실패) */ }
  const local = /(^|\.)railway\.internal$/i.test(host) || host === 'localhost' || host === '127.0.0.1' || host === '::1'
  const ssl = sslmode === 'disable' || (local && sslmode !== 'require') ? false : { rejectUnauthorized: false }
  return { connectionString, ssl }
}

export function getOfficeDb(): DiDb | null {
  const g = globalThis as unknown as { __devInboxDb?: DiDb }
  if (g.__devInboxDb) return g.__devInboxDb
  const url = process.env.DATABASE_URL || process.env.DIRECT_URL || ''
  if (!url) return null
  if (!pool) {
    pool = new Pool({ ...poolConfig(url), max: 4, idleTimeoutMillis: 10_000, connectionTimeoutMillis: 8_000 })
    pool.on('error', (e) => { console.warn('[office-chat/db] 유휴 연결 오류', (e as Error)?.message) })
  }
  return pool as unknown as DiDb
}

/** 원라인 이름 그대로(getDevInboxDb) — 옮겨 온 코드가 부르는 곳이 있으면 같은 풀 */
export const getDevInboxDb = getOfficeDb

export const QUERY_TIMEOUT_MS = 6000

export class DiTimeoutError extends Error {
  constructor(label: string) { super(`timeout: ${label}`); this.name = 'DiTimeoutError' }
}

/** 질의 하나 — 시간 상한(Promise.race). 늦으면 DiTimeoutError. */
export async function q(db: DiQueryable, text: string, values: unknown[] = [], ms = QUERY_TIMEOUT_MS): Promise<DiRows> {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    return await Promise.race([
      db.query(text, values),
      new Promise<never>((_, reject) => { timer = setTimeout(() => reject(new DiTimeoutError(text.slice(0, 40))), ms) }),
    ])
  } finally {
    if (timer) clearTimeout(timer)
  }
}

/** 짧은 트랜잭션 하나 — 연결 하나를 잡고 BEGIN · SET LOCAL statement_timeout · fn · COMMIT(실패면 ROLLBACK). */
export async function withTx<T>(db: DiDb, fn: (c: DiQueryable) => Promise<T>, statementTimeout = '8s'): Promise<T> {
  const client: DiClient = db.connect ? await withConnectTimeout(db.connect()) : { query: db.query.bind(db), release: () => {} }
  let broken = false
  try {
    await q(client, 'begin')
    await q(client, `set local statement_timeout = '${statementTimeout.replace(/[^0-9a-z]/gi, '')}'`)
    const v = await fn(client)
    await q(client, 'commit')
    return v
  } catch (e) {
    try { await q(client, 'rollback', [], 3000) } catch { broken = true }
    throw e
  } finally {
    client.release(broken ? true : undefined)
  }
}

async function withConnectTimeout(p: Promise<DiClient>): Promise<DiClient> {
  let timer: ReturnType<typeof setTimeout> | undefined
  try {
    return await Promise.race([
      p,
      new Promise<never>((_, reject) => {
        timer = setTimeout(() => {
          // 늦게라도 연결이 오면 돌려준다(풀에서 새지 않게)
          p.then((c) => c.release(), () => {})
          reject(new DiTimeoutError('connect'))
        }, QUERY_TIMEOUT_MS)
      }),
    ])
  } finally {
    if (timer) clearTimeout(timer)
  }
}

export function pgCode(e: unknown): string {
  return String((e as { code?: unknown } | null)?.code ?? '')
}

/** 표 없음(0001_office_chat.sql 미적용) */
export function isTableMissing(e: unknown): boolean {
  return pgCode(e) === '42P01'
}

export function iso(v: unknown): string | null {
  if (v === null || v === undefined || v === '') return null
  const d = v instanceof Date ? v : new Date(String(v))
  return Number.isFinite(d.getTime()) ? d.toISOString() : null
}
