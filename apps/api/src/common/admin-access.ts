import type { PrismaService } from '../prisma/prisma.service';

/**
 * 어드민 출입(261226 사장 '각 소셜계정으로 어드민 허락이 된 계정들만 들어올 수 있게') — 판정은 이 파일 한 곳.
 *   둘 다 맞아야 연다
 *   1. 소셜(카카오 · 네이버 · 구글 · 애플)로 한 로그인 — 토큰의 `via`. 이메일 · 비밀번호, 비회원, 랜딩 로그인으로는 못 연다.
 *   2. 허락 — 사내 계정(office.office_members)의 최고 관리자(is_root)이거나 권한 staff_perms.admin === true.
 *      켜고 끄는 곳 = 사내 계정 관리(최고 관리자만). 역할(role)이나 이메일로는 열리지 않는다.
 */
export const SOCIAL = ['kakao', 'naver', 'google', 'apple'] as const;
/** 토큰에 적는 로그인 방법. old = 알 수 없는 옛 세션 · landing = 견적 신청으로 받은 토큰 */
export type LoginVia = (typeof SOCIAL)[number] | 'email' | 'guest' | 'landing' | 'old';

/** 사내 표가 비거나 잠깐 못 읽어도 문이 통째로 잠기지 않게 — 최고 관리자(김정훈) */
export const OWNER_ID = 'a7c23078-a2cd-4643-87c0-c9292321bc3b';

const isSocial = (v: unknown): boolean => (SOCIAL as readonly unknown[]).includes(v);
const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** 방법이 안 적힌 토큰(이 기능 전에 로그인 · 길어야 30일) — 그 계정이 소셜로만 들어올 수 있었으면 소셜로 본다 */
export function socialLogin(via: unknown, providers: readonly string[]): boolean {
  if (via !== undefined && via !== null) return isSocial(via);
  return providers.length > 0 && providers.every(isSocial);
}

/** 방법이 안 적힌 옛 세션을 새 토큰으로 바꿀 때 적을 값 */
export function inferVia(providers: readonly string[], source?: unknown): LoginVia {
  if (source === 'landing_wedding_mc' || !socialLogin(undefined, providers)) return 'old';
  return providers[0] as LoginVia;
}

export function granted(userId: string, member: { is_root?: unknown; staff_perms?: unknown } | null | undefined): boolean {
  if (userId === OWNER_ID || member?.is_root === true) return true;
  const p = member?.staff_perms;
  return !!p && typeof p === 'object' && !Array.isArray(p) && (p as Record<string, unknown>).admin === true;
}

export type AdminUser = { id: string; email: string | null; role: string };
export type AdminDoor = { ok: true; user: AdminUser } | { ok: false; why: 'gone' | 'social' | 'grant' };

export async function adminDoor(prisma: PrismaService, userId: string, via: unknown): Promise<AdminDoor> {
  const [u, member] = await Promise.all([
    prisma.user.findUnique({
      where: { id: userId },
      select: { id: true, email: true, role: true, isActive: true, isBanned: true, deletedAt: true, authProviders: { select: { provider: true } } },
    }),
    memberOf(prisma, userId),
  ]);
  if (!u || !u.isActive || u.isBanned || u.deletedAt) return { ok: false, why: 'gone' };
  if (!granted(u.id, member)) return { ok: false, why: 'grant' };
  if (!socialLogin(via, u.authProviders.map((a) => a.provider))) return { ok: false, why: 'social' };
  return { ok: true, user: { id: u.id, email: u.email, role: u.role } };
}

async function memberOf(prisma: PrismaService, userId: string) {
  if (!UUID.test(userId)) return null;
  try {
    const rows = await prisma.$queryRaw<Array<{ is_root: boolean; staff_perms: unknown }>>`
      select is_root, staff_perms from office.office_members where id = ${userId}::uuid and is_active = true and deleted_at is null`;
    return rows[0] ?? null;
  } catch {
    return null; // 못 읽으면 허락 없음으로(최고 관리자는 granted 가 따로 연다)
  }
}

/** 화면이 메뉴를 보일지 정하는 값 — 막는 건 늘 AdminGuard */
export async function canOpenAdmin(prisma: PrismaService, userId: string, via: unknown): Promise<boolean> {
  try { return (await adminDoor(prisma, userId, via)).ok; } catch { return false; }
}
