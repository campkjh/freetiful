/* 우리 어드민이면 TM 로그인 없이(261226 사장) — TM 관리자가 구글로 한 번 연결해 두면 서버가 대신 쓴다.
 *  · 앱 · 웹은 머리글 x-tm-token 에 SHARED 를 보낸다. 우리 관리자인지는 AdminGuard 가 이미 봤다.
 *  · 토큰(main)과 그 계정(account)을 JWT_SECRET 으로 잠가서 두 줄로 둔다(DB 만 새어 나가서는 못 연다). 계정은 밖으로 내보내지 않는다.
 *  · 구글로 연결하면 토큰만 둔다(비밀번호가 없다). 끊기면 연결 카드에서 구글 버튼을 한 번 더.
 *  · 이메일로 연결했으면 토큰이 끊겨도 그 계정으로 스스로 다시 연결한다. 비밀번호가 바뀌어 안 되면 계정 줄을 지우고 연결 카드로.
 *  · Railway 에 TM_LOGIN_EMAIL · TM_LOGIN_PASSWORD 를 넣어 두면 그것을 먼저 쓴다(카드도 필요 없다). */
import { createCipheriv, createDecipheriv, createHash, randomBytes } from 'node:crypto';
import { Injectable, Logger } from '@nestjs/common';
import { PrismaService } from '../prisma/prisma.service';
import type { TmDone, TmLoad, TmLoginResult, TmPing } from './contract';
import { TmError } from './rpc';
import { TmService } from './tm.service';

export const SHARED = 'freetiful-shared';
const ROW = 'main';
const ACCOUNT = 'account';
/** 서버가 여럿이어도 이만큼 안에는 새 연결을 따라간다 */
const KEEP_MS = 30_000;
/** 스스로 다시 연결하다 안 되면 이만큼 쉰다 — 틀린 비밀번호로 계속 두드리지 않게 */
const REST_MS = 10 * 60_000;
type Body = Record<string, unknown>;
type Account = { email: string; password: string; sealed?: string };

const key = () => {
  const secret = process.env.JWT_SECRET;
  if (!secret) throw new Error('JWT_SECRET 이 없어요');
  return createHash('sha256').update(`tm-link:${secret}`).digest();
};
export function seal(plain: string) {
  const iv = randomBytes(12);
  const c = createCipheriv('aes-256-gcm', key(), iv);
  const body = Buffer.concat([c.update(plain, 'utf8'), c.final()]);
  return [iv, c.getAuthTag(), body].map((b) => b.toString('base64url')).join('.');
}
/** 열지 못하면(열쇠가 바뀜 · 깨짐) null */
export function unseal(sealed: string): string | null {
  try {
    const [iv, tag, body] = sealed.split('.').map((x) => Buffer.from(x, 'base64url'));
    if (tag.length !== 16) return null;
    const d = createDecipheriv('aes-256-gcm', key(), iv);
    d.setAuthTag(tag);
    return Buffer.concat([d.update(body), d.final()]).toString('utf8') || null;
  } catch { return null; }
}

const none = () => new TmError('tm_auth', 'TM 관리자의 구글 계정으로 한 번만 연결해 주세요. 그다음부터는 프리티풀 관리자 모두 TM 로그인 없이 열려요');
const lost = (e: unknown) => e instanceof TmError && e.code === 'tm_auth';
const noTable = (e: unknown) => (e as { code?: string })?.code === 'P2021';

@Injectable()
export class TmShared {
  private readonly log = new Logger('TM');
  private held: { token: string | null; until: number } | null = null;
  private linking: Promise<string | null> | null = null;
  private restUntil = 0;

  constructor(private readonly prisma: PrismaService, private readonly tm: TmService) {}

  /** share = 이 계정으로 우리 관리자 모두를 연결한다(TM 관리자 자리만) */
  async login(body: Body): Promise<TmLoginResult> {
    const r = await this.tm.login(body);
    if (body?.share !== true || !r.me.admin || r.me.must) return { ...r, shared: false };
    try {
      await this.save(r.token);
      // 구글로 연결했으면 옛 비밀번호 계정은 치운다 — 끊겼을 때 다른 계정으로 몰래 이어지지 않게
      if (body.google !== undefined) await this.prisma.tmLink.deleteMany({ where: { id: ACCOUNT } });
      else await this.put(ACCOUNT, seal(JSON.stringify([body.email, body.password])));
      return { ...r, shared: true };
    } catch (e) {
      this.log.error(`연결을 저장하지 못했어요: ${(e as Error)?.name || '오류'}`); // 이 기기만이라도 쓰게 한다
      return { ...r, shared: false };
    }
  }

  async run(token: string | undefined, body: Body): Promise<TmLoad | TmDone | TmPing> {
    if (token !== SHARED) return this.tm.run(token, body);
    // 함께 쓰는 계정의 비밀번호를 아무나 바꾸면 모두가 끊긴다
    if (body?.action === 'password') throw new TmError('denied', '비밀번호는 내 TM 계정으로 로그인한 뒤 바꿀 수 있어요');
    const now = await this.token();
    if (!now) throw none();
    try { return await this.tm.run(now, body); } catch (e) {
      if (!lost(e)) throw e;
      await this.forget(now);
      const next = await this.token();
      if (!next || next === now) throw none();
      // 바꾸는 일은 어디까지 됐는지 모르니 다시 보내지 않는다
      if (body?.action !== 'load' && body?.action !== 'ping') throw new TmError('unsure', 'TM 상담을 새로 연결했어요. 화면을 확인한 뒤 다시 눌러주세요');
      return this.tm.run(next, body);
    }
  }

  /* ── 토큰 ── */

  private async token(): Promise<string | null> {
    if (this.held?.token && this.held.until > Date.now()) return this.held.token;
    let row: { sealed: string } | null = null;
    try { row = await this.prisma.tmLink.findUnique({ where: { id: ROW }, select: { sealed: true } }); } catch (e) {
      if (!noTable(e)) throw new TmError('down', 'TM 연결을 확인하지 못했어요. 잠시 뒤 다시 시도해주세요');
    }
    const token = (row && unseal(row.sealed)) || (await this.relink());
    this.held = { token, until: Date.now() + KEEP_MS };
    return token;
  }

  /** 다시 연결할 계정 — Railway 에 넣어 둔 것 먼저, 없으면 연결할 때 잠가 둔 것 */
  private async account(): Promise<Account | null> {
    const email = process.env.TM_LOGIN_EMAIL, password = process.env.TM_LOGIN_PASSWORD;
    if (email && password) return { email, password };
    const row = await this.prisma.tmLink.findUnique({ where: { id: ACCOUNT }, select: { sealed: true } }).catch(() => null);
    const open = row && unseal(row.sealed);
    if (!row || !open) return null;
    const [e, p] = JSON.parse(open) as string[];
    return { email: e, password: p, sealed: row.sealed };
  }

  /** 스스로 다시 — 여럿이 한꺼번에 불러도 한 번만 */
  private relink(): Promise<string | null> {
    if (this.restUntil > Date.now()) return Promise.resolve(null);
    this.linking ??= (async () => {
      const who = await this.account();
      if (!who) return null;
      try {
        const r = await this.tm.login({ email: who.email, password: who.password });
        if (!r.me.admin || r.me.must) { this.restUntil = Date.now() + REST_MS; this.log.warn('넣어 둔 TM 계정은 관리자 자리가 아니에요'); return null; }
        await this.save(r.token).catch(() => undefined);
        return r.token;
      } catch (e) {
        // 비밀번호가 바뀌었다 — 틀린 것을 갖고 있지 않는다
        if (who.sealed && e instanceof TmError && e.code === 'login') await this.prisma.tmLink.deleteMany({ where: { id: ACCOUNT, sealed: who.sealed } }).catch(() => undefined);
        else this.restUntil = Date.now() + REST_MS;
        this.log.warn(`TM 다시 연결 실패: ${e instanceof TmError ? e.code : (e as Error)?.name || '오류'}`);
        return null;
      }
    })().finally(() => { this.linking = null; });
    return this.linking;
  }

  private async save(token: string) {
    await this.put(ROW, seal(token));
    this.held = { token, until: Date.now() + KEEP_MS };
    this.restUntil = 0;
  }
  private async put(id: string, sealed: string) {
    const put = () => this.prisma.tmLink.upsert({ where: { id }, create: { id, sealed }, update: { sealed } });
    try { await put(); } catch (e) {
      if (!noTable(e)) throw e;
      // 배포 때 표를 만들지 않으므로(Dockerfile) 처음 저장할 때 만든다. 공개 API(PostgREST)로는 못 보게 잠근다
      await this.prisma.$executeRawUnsafe('CREATE TABLE IF NOT EXISTS "tm_link" ("id" TEXT PRIMARY KEY, "sealed" TEXT NOT NULL, "updated_at" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP)');
      await this.prisma.$executeRawUnsafe('ALTER TABLE "tm_link" ENABLE ROW LEVEL SECURITY');
      await put();
    }
  }

  /** 끊긴 토큰만 지운다 — 그사이 누가 새로 연결했으면 그대로 둔다 */
  private async forget(token: string) {
    if (this.held?.token === token) this.held = null;
    try {
      const row = await this.prisma.tmLink.findUnique({ where: { id: ROW }, select: { sealed: true } });
      if (row && unseal(row.sealed) === token) await this.prisma.tmLink.deleteMany({ where: { id: ROW, sealed: row.sealed } });
    } catch { /* 다음에 다시 */ }
  }
}
