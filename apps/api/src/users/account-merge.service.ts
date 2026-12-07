import { BadRequestException, ForbiddenException, HttpException, HttpStatus, Injectable, Logger } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { createHash, randomInt } from 'crypto';
import { PrismaService } from '../prisma/prisma.service';
import { BizTalkService } from '../biztalk/biztalk.service';
import { checkGuestMerge, mergeGuestAccount, type GuestInfo, type MergeRefusal } from './account-merge';

/* ─────────────────────────────────────────────────────────────
 * '같은 번호로 쓰던 계정이 있어요 — 합칠까요?'(261207 사장 '같은 전화번호일 때 병합하시겠냐 팝업 · 다른 계정들도')
 *  본인 확인 없이 번호만 보고 합치면 남의 번호를 적어 그 사람 견적·채팅을 가져갈 수 있다 → 둘 중 하나로 확인한다.
 *   ① 이 기기에 그 비회원 계정 토큰이 있다(계정 전환 목록 freetiful-accounts-v1 — 퀵매칭으로 생긴 비회원이 그대로 남아 있다).
 *   ② 그 번호로 보낸 카카오 알림톡 인증번호(A0011)를 맞혔다.
 *  합치는 쪽(지금 로그인한 계정)은 로그인 수단이 있는 일반 회원, 합쳐지는 쪽은 로그인 수단 없는 비회원만(account-merge.ts).
 * ──────────────────────────────────────────────────────────── */

const CODE_TTL_MS = 5 * 60_000;
const CODE_MAX_TRIES = 5;
const SEND_WINDOW_MS = 60 * 60_000;
const SEND_MAX_PER_WINDOW = 5;
const SEND_GAP_MS = 30_000;

type PendingCode = { phone: string; guestId: string; hash: string; exp: number; tries: number };

const REFUSAL_TEXT: Record<MergeRefusal, string> = {
  same_account: '이미 같은 계정이에요',
  guest_missing: '합칠 기록이 없어요',
  not_guest: '로그인 수단이 있는 계정은 여기서 합칠 수 없어요 — 고객센터로 문의해 주세요',
  target_not_member: '카카오·네이버·이메일로 로그인한 일반 회원 계정에서만 합칠 수 있어요',
  phone_mismatch: '이 계정에 등록된 번호와 달라 합칠 수 없어요',
};

const digitsOf = (v: unknown) => String(v ?? '').replace(/\D/g, '').replace(/^82(?=10)/, '0');
const maskPhone = (p: string | null) => (p ? p.replace(/\D/g, '').replace(/^(\d{3})\d+(\d{4})$/, '$1-****-$2') : null);

export type GuestSummary = {
  name: string;
  phone: string | null;
  createdAt: string;
  counts: GuestInfo['counts'];
};

@Injectable()
export class AccountMergeService {
  private readonly logger = new Logger(AccountMergeService.name);
  private readonly codes = new Map<string, PendingCode>(); // 지금 계정 id → 보낸 인증번호
  private readonly sends = new Map<string, number[]>(); // 'u:계정' · 'p:번호' → 보낸 시각들

  constructor(
    private readonly prisma: PrismaService,
    private readonly jwt: JwtService,
    private readonly biztalk: BizTalkService,
  ) {}

  private summary(guest: GuestInfo): GuestSummary {
    return { name: guest.name, phone: maskPhone(guest.phone), createdAt: guest.createdAt.toISOString(), counts: guest.counts };
  }

  /** 기기에 저장된 비회원 토큰 → 비회원 id(서명·만료 확인). 머지된 별칭은 따라가지 않는다 — 비회원 본인 토큰이어야 한다 */
  private guestIdFromToken(token: unknown): string {
    const raw = typeof token === 'string' ? token.trim() : '';
    if (!raw || raw.length > 4096) throw new BadRequestException('확인할 계정 정보가 없어요');
    try {
      const sub = (this.jwt.verify(raw) as { sub?: string })?.sub;
      if (sub) return sub;
    } catch {}
    throw new ForbiddenException('저장된 계정 정보가 만료됐어요');
  }

  /** ① 기기 토큰 — 합칠 수 있는지와 옮겨질 내용 */
  async checkByToken(targetId: string, guestToken: unknown) {
    const guestId = this.guestIdFromToken(guestToken);
    const check = await checkGuestMerge(this.prisma, guestId, targetId);
    if (check.ok === false) return { eligible: false as const, reason: (check as { reason: MergeRefusal }).reason };
    return { eligible: true as const, guest: this.summary(check.guest) };
  }

  /** ① 기기 토큰 — 합치기 */
  async mergeByToken(targetId: string, guestToken: unknown) {
    const guestId = this.guestIdFromToken(guestToken);
    return this.run(guestId, targetId, 'device');
  }

  /** ② 번호 — 이 번호로 합칠 비회원 기록이 있는지(내용은 인증 뒤에만 보여 준다) */
  async phoneCandidate(targetId: string, phoneInput: unknown) {
    const guestId = await this.guestIdByPhone(phoneInput);
    if (!guestId) return { candidate: false };
    const check = await checkGuestMerge(this.prisma, guestId, targetId);
    return { candidate: check.ok, phone: check.ok ? maskPhone(digitsOf(phoneInput)) : null };
  }

  /** ② 번호 — 인증번호 알림톡 보내기 */
  async sendPhoneCode(targetId: string, phoneInput: unknown) {
    const phone = digitsOf(phoneInput);
    const guestId = await this.guestIdByPhone(phone);
    const check = guestId ? await checkGuestMerge(this.prisma, guestId, targetId) : null;
    if (!guestId || !check) throw new BadRequestException(REFUSAL_TEXT.guest_missing);
    if (check.ok === false) throw new BadRequestException(REFUSAL_TEXT[(check as { reason: MergeRefusal }).reason]);

    const now = Date.now();
    const prev = this.codes.get(targetId);
    if (prev && prev.phone === phone && now < prev.exp && now - (prev.exp - CODE_TTL_MS) < SEND_GAP_MS) {
      throw new HttpException('조금 뒤에 다시 받아 주세요', HttpStatus.TOO_MANY_REQUESTS);
    }
    for (const key of [`u:${targetId}`, `p:${phone}`]) {
      const recent = (this.sends.get(key) || []).filter((at) => now - at < SEND_WINDOW_MS);
      if (recent.length >= SEND_MAX_PER_WINDOW) throw new HttpException('인증번호를 너무 많이 받았어요. 한 시간 뒤에 다시 해 주세요', HttpStatus.TOO_MANY_REQUESTS);
      recent.push(now);
      this.sends.set(key, recent);
    }
    if (this.sends.size > 5000) for (const [k, list] of this.sends) if (!list.some((at) => now - at < SEND_WINDOW_MS)) this.sends.delete(k);

    const code = String(randomInt(0, 1_000_000)).padStart(6, '0');
    const result = await this.biztalk.sendAuthCode(phone, code).catch(() => ({ sent: false, reason: 'error' }));
    if (!result?.sent) {
      this.logger.warn(`[계정 합치기] 인증번호 발송 실패 target=${targetId.slice(0, 8)} reason=${(result as { reason?: string })?.reason}`);
      throw new HttpException('지금은 인증번호를 보낼 수 없어요. 고객센터로 문의해 주세요', HttpStatus.SERVICE_UNAVAILABLE);
    }
    this.codes.set(targetId, { phone, guestId, hash: this.hash(targetId, phone, code), exp: now + CODE_TTL_MS, tries: 0 });
    return { sent: true, phone: maskPhone(phone), expiresIn: CODE_TTL_MS / 1000 };
  }

  /** ② 번호 — 인증번호 맞히면 합치기 */
  async verifyPhoneCode(targetId: string, phoneInput: unknown, codeInput: unknown) {
    const phone = digitsOf(phoneInput);
    const code = String(codeInput ?? '').replace(/\D/g, '');
    const pending = this.codes.get(targetId);
    if (!pending || pending.phone !== phone || Date.now() > pending.exp) {
      this.codes.delete(targetId);
      throw new BadRequestException('인증번호가 만료됐어요. 다시 받아 주세요');
    }
    if (pending.hash !== this.hash(targetId, phone, code)) {
      pending.tries += 1;
      if (pending.tries >= CODE_MAX_TRIES) {
        this.codes.delete(targetId);
        throw new BadRequestException('인증번호를 여러 번 틀렸어요. 다시 받아 주세요');
      }
      throw new BadRequestException(`인증번호가 맞지 않아요 (${CODE_MAX_TRIES - pending.tries}번 남음)`);
    }
    this.codes.delete(targetId);
    return this.run(pending.guestId, targetId, 'phone_code');
  }

  private hash(targetId: string, phone: string, code: string) {
    return createHash('sha256').update(`${targetId}:${phone}:${code}`).digest('hex');
  }

  private async guestIdByPhone(phoneInput: unknown): Promise<string | null> {
    const phone = digitsOf(phoneInput);
    if (!/^01\d{8,9}$/.test(phone)) return null;
    const hyphen = phone.replace(/^(\d{3})(\d{3,4})(\d{4})$/, '$1-$2-$3');
    const user = await this.prisma.user.findFirst({
      where: { phone: { in: [phone, hyphen] }, mergedToUserId: null },
      select: { id: true },
    });
    return user?.id ?? null;
  }

  private async run(guestId: string, targetId: string, via: 'device' | 'phone_code') {
    try {
      const result = await mergeGuestAccount(this.prisma, guestId, targetId);
      this.logger.log(`[계정 합치기] via=${via} guest=${guestId.slice(0, 8)} → ${targetId.slice(0, 8)} phoneMoved=${result.phoneMoved} moved=${JSON.stringify(result.moved)}`);
      const user = await this.prisma.user.findUnique({ where: { id: targetId } });
      return {
        merged: true,
        phoneMoved: result.phoneMoved,
        moved: {
          requests: result.moved['match_requests.userId'] || 0,
          chats: result.moved['chat_rooms.userId'] || 0,
          quotations: result.moved['quotations.userId'] || 0,
          payments: result.moved['payments.userId'] || 0,
        },
        user,
      };
    } catch (e) {
      const msg = String((e as Error)?.message || '');
      if (msg.startsWith('merge_refused:')) {
        const reason = msg.slice('merge_refused:'.length) as MergeRefusal;
        throw new BadRequestException(REFUSAL_TEXT[reason] || '합칠 수 없어요');
      }
      this.logger.error(`[계정 합치기] 실패 guest=${guestId.slice(0, 8)} target=${targetId.slice(0, 8)} ${msg}`);
      throw new HttpException('합치지 못했어요. 잠시 뒤 다시 해 주세요', HttpStatus.INTERNAL_SERVER_ERROR);
    }
  }
}
