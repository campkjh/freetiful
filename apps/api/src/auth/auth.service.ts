import {
  Injectable,
  Logger,
  UnauthorizedException,
  ConflictException,
  BadRequestException,
} from '@nestjs/common';
import { createHash, createPublicKey, createVerify } from 'crypto';
import { generalProfileImage, isPlaceholderProfileImage, toSecureImageUrl } from '../common/default-avatar';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../prisma/prisma.service';
import { NotificationService } from '../notification/notification.service';
import * as bcrypt from 'bcrypt';
import { v4 as uuid } from 'uuid';
import axios from 'axios';
import { AuthProvider, User } from '@prisma/client';
import { newRefreshToken, readRefreshToken } from './session-token';
import { canOpenAdmin, inferVia, type LoginVia } from '../common/admin-access';

// 리프레시 토큰 TTL 60일 — 액세스 토큰(30일)보다 길게 둬서 만료 역전 방지
const REFRESH_TOKEN_TTL_MS = 60 * 24 * 60 * 60 * 1000;

export interface SocialUserInfo {
  providerUserId: string;
  providerEmail?: string;
  /**
   * false = 제공자가 이 이메일을 확인하지 않았다(카카오 is_email_verified/is_email_valid) — 같은 이메일 계정에 이어 붙이지 않는다.
   * 남이 확인 안 된 이메일로 만든 카카오 계정이 그 이메일 주인 계정(어드민 포함)에 붙는 길을 막는다(261006).
   */
  emailVerified?: boolean;
  name?: string;
  profileImageUrl?: string;
}

/** Apple 로그인 토큰을 받는 앱(aud) — iOS 번들. 다른 앱(서비스 ID 등)을 쓰게 되면 APPLE_CLIENT_IDS(쉼표)로 더한다 */
const APPLE_DEFAULT_AUDIENCES = ['freetiful-inc.Freetiful-App'];

export interface LoginDeviceInfo {
  platform?: string;
  source?: string;
  userAgent?: string;
  ipAddress?: string;
}

@Injectable()
export class AuthService {
  private readonly logger = new Logger(AuthService.name);
  private appleKeys: { at: number; keys: any[] } | null = null;
  constructor(
    private prisma: PrismaService,
    private jwt: JwtService,
    private config: ConfigService,
    private notificationService: NotificationService,
  ) {}

  private generateReferralCode(): string {
    return `FT${uuid().replace(/-/g, '').slice(0, 8).toUpperCase()}`;
  }

  /**
   * 소셜 합성 이메일 도메인(@kakao.freetiful.com · naver/google/apple) — 이메일 로그인·가입에서 막는다.
   * ⚠ 예전(9f919620)엔 'kakao_X@kakao.freetiful.com' 꼴이면 비밀번호 확인 없이 그 소셜(native) 회원으로 로그인시켜 줬다 →
   *   소셜 회원 번호만 알면 누구 계정이든 열리던 구멍(261006 닫음). 지금 앱(iOS·안드)은 소셜 토큰으로만 로그인한다.
   *   가입도 막는 이유: 옛 계정 이어 붙이기(kakaoLegacyIdentifiers)가 'X@kakao.freetiful.com' 이메일을 찾아
   *   그 카카오 회원의 첫 로그인을 미리 만든 계정에 붙여 버린다.
   */
  private static isSyntheticProviderEmail(email: string) {
    return /@(kakao|naver|google|apple)\.freetiful\.com$/i.test(email);
  }

  /** 이메일 정규화 — 대소문자·앞뒤 공백 차이로 같은 사람이 두 계정이 되거나 로그인이 안 되는 것 방지 */
  private static normalizeEmail(email?: string | null) {
    return String(email || '').trim().toLowerCase();
  }

  private normalizeDevicePlatform(value?: string, userAgent?: string) {
    const raw = `${value || ''} ${userAgent || ''}`.toLowerCase();
    if (/iphone|ipad|ipod|\bios\b/.test(raw)) return 'ios';
    if (/android/.test(raw)) return 'android';
    if (/web|browser|chrome|safari|firefox|edge|mozilla/.test(raw)) return 'web';
    if (/native|app/.test(raw)) return 'app';
    return 'web';
  }

  private buildSessionDeviceInfo(deviceInfo?: LoginDeviceInfo | null) {
    const platform = this.normalizeDevicePlatform(deviceInfo?.platform, deviceInfo?.userAgent);
    return {
      platform,
      source: deviceInfo?.source || 'web',
      userAgent: deviceInfo?.userAgent || null,
    };
  }

  /**
   * 레거시 합성 이메일 유저(fromUserId)의 데이터를 현재 유저(toUserId) 로 이관.
   * 카카오 앱 초기 /auth/kakao/mobile 쉼이 만든 별도 유저가 native 로그인 후
   * 새 유저로 분리된 경우, 채팅방/멤버/결제 내역 등이 끊기지 않도록 병합.
   */
  private async mergeLegacyUserData(fromUserId: string, toUserId: string) {
    if (fromUserId === toUserId) return;
    // ChatRoom.userId 재매핑 (고객 측)
    await this.prisma.chatRoom.updateMany({
      where: { userId: fromUserId },
      data: { userId: toUserId },
    });
    // ChatRoomMember 재매핑 — 중복(toUserId 가 이미 멤버) 은 먼저 삭제
    const dupMembers = await this.prisma.chatRoomMember.findMany({
      where: { userId: fromUserId },
      select: { roomId: true },
    });
    if (dupMembers.length > 0) {
      const roomIds = dupMembers.map((m) => m.roomId);
      const existingToMembers = await this.prisma.chatRoomMember.findMany({
        where: { userId: toUserId, roomId: { in: roomIds } },
        select: { roomId: true },
      });
      const alreadyIn = new Set(existingToMembers.map((m) => m.roomId));
      // to 가 이미 멤버인 룸에 대해서는 from 의 레코드를 제거
      if (alreadyIn.size > 0) {
        await this.prisma.chatRoomMember.deleteMany({
          where: { userId: fromUserId, roomId: { in: Array.from(alreadyIn) } },
        });
      }
      // 나머지는 userId 를 toUserId 로 교체
      await this.prisma.chatRoomMember.updateMany({
        where: { userId: fromUserId },
        data: { userId: toUserId },
      });
    }
    // Message.senderId 재매핑
    await this.prisma.message.updateMany({
      where: { senderId: fromUserId },
      data: { senderId: toUserId },
    });
    // Payment.userId / Quotation.userId / Review.reviewerId / Notification.userId
    // / MatchRequest.userId / AuthProviderRecord.userId
    // / Session.userId 등 가능한 모든 user 참조를 to 로 옮김 (스키마에 없는 모델은 catch 로 무시)
    await this.prisma.payment.updateMany({ where: { userId: fromUserId }, data: { userId: toUserId } }).catch(() => {});
    await this.prisma.quotation.updateMany({ where: { userId: fromUserId }, data: { userId: toUserId } }).catch(() => {});
    await this.prisma.review.updateMany({ where: { reviewerId: fromUserId }, data: { reviewerId: toUserId } }).catch(() => {});
    await this.prisma.notification.updateMany({ where: { userId: fromUserId }, data: { userId: toUserId } }).catch(() => {});
    await this.prisma.matchRequest.updateMany({ where: { userId: fromUserId }, data: { userId: toUserId } }).catch(() => {});
    await this.prisma.authProviderRecord.updateMany({ where: { userId: fromUserId }, data: { userId: toUserId } }).catch(() => {});
    // 세션은 삭제 (재발급)
    await this.prisma.session.deleteMany({ where: { userId: fromUserId } }).catch(() => {});

    // 데이터 이관 완료 → 레거시 유저 레코드 archive (이메일 무효화 + 비활성화 + mergedToUserId 설정)
    // mergedToUserId 가 있으면 해당 유저의 토큰으로 API 호출 시 본 계정으로 자동 redirect
    try {
      const legacy = await this.prisma.user.findUnique({
        where: { id: fromUserId },
        select: { email: true },
      });
      if (legacy) {
        const archivedEmail = legacy.email
          ? `merged-${Date.now()}-${legacy.email}`.slice(0, 200)
          : null;
        await this.prisma.user.update({
          where: { id: fromUserId },
          data: {
            email: archivedEmail,
            isActive: false,
            mergedToUserId: toUserId,
            name: legacy.email ? `[merged] ${legacy.email.slice(0, 50)}` : '[merged]',
          },
        });
      }
    } catch {}
  }

  private kakaoLegacyIdentifiers(providerUserId: string) {
    const raw = providerUserId.trim();
    const local = raw.startsWith('kakao_') ? raw : `kakao_${raw}`;
    return Array.from(new Set([
      raw,
      `${raw}@kakao.freetiful.com`,
      local,
      `${local}@kakao.freetiful.com`,
    ])).filter(Boolean);
  }

  /**
   * 비회원 로그인 — 랜딩(quick-request)으로 가입돼 로그인 수단이 없는 계정을
   * '전화번호 + 이름' 일치로 확인해 토큰을 발급한다.
   *
   * 안전장치(중요):
   *  - role='general' 만 허용 → 사회자/사업자/관리자 계정은 이 경로로 절대 로그인 불가
   *  - authProviders 가 하나라도 있으면 거부 → 카카오/구글/이메일 등 실제 로그인 수단이
   *    있는 계정을 전화번호+이름이라는 약한 조합으로 열어주지 않는다(계정 강도 하락 방지)
   *  - 실패 사유를 구분하지 않는 동일 메시지 → 번호 존재 여부(가입 여부) 노출 방지
   *  - 전화번호당 실패 횟수 제한 → 이름 대입 시도 차단
   */
  private guestLoginFails = new Map<string, { count: number; until: number }>();
  private static readonly GUEST_MAX_FAILS = 5;
  private static readonly GUEST_LOCK_MS = 10 * 60 * 1000;

  private static normalizeGuestName(v?: string | null) {
    return String(v || '')
      .normalize('NFC')
      .replace(/\s+/g, '')
      .toLowerCase();
  }

  async guestLogin(phoneInput: string, nameInput: string, deviceInfo?: LoginDeviceInfo) {
    const phone = String(phoneInput || '').replace(/[^0-9]/g, '');
    const name = AuthService.normalizeGuestName(nameInput);
    // 사유를 구분하지 않는 단일 메시지(가입 여부 노출 방지)
    const deny = () => new UnauthorizedException('전화번호 또는 이름이 일치하지 않습니다');

    if (phone.length < 9 || phone.length > 13 || name.length < 1) throw deny();

    const lock = this.guestLoginFails.get(phone);
    if (lock && lock.count >= AuthService.GUEST_MAX_FAILS && Date.now() < lock.until) {
      throw new UnauthorizedException('시도 횟수를 초과했습니다. 잠시 후 다시 시도해주세요');
    }

    const fail = () => {
      const cur = this.guestLoginFails.get(phone);
      const count = cur && Date.now() < cur.until ? cur.count + 1 : 1;
      this.guestLoginFails.set(phone, { count, until: Date.now() + AuthService.GUEST_LOCK_MS });
      return deny();
    };

    let user = await this.prisma.user.findUnique({
      where: { phone },
      include: { authProviders: { select: { id: true } } },
    });
    // 병합된 계정이면 실제 계정으로 이동
    if (user?.mergedToUserId) {
      user = await this.prisma.user.findUnique({
        where: { id: user.mergedToUserId },
        include: { authProviders: { select: { id: true } } },
      });
    }

    if (!user || !user.isActive) throw fail();
    if (user.role !== 'general') throw fail();
    if (user.authProviders.length > 0) throw fail();
    if (AuthService.normalizeGuestName(user.name) !== name) throw fail();

    this.guestLoginFails.delete(phone);
    const tokens = await this.issueTokens(user.id, deviceInfo, 'guest');
    return {
      ...tokens,
      user: { id: user.id, name: user.name, phone: user.phone, role: user.role },
    };
  }

  /** via = 로그인 방법 — 토큰과 세션에 적어 둔다(어드민은 소셜 로그인으로만 열린다) */
  private async issueTokens(userId: string, deviceInfo: LoginDeviceInfo | null | undefined, via: LoginVia) {
    // 액세스 토큰 30일 고정 — 프로덕션 env(JWT_EXPIRES_IN)가 짧게 설정돼 있어도
    // 무시하고 항상 30일로 발급(모바일 앱 로그인 유지). 하루 만에 풀리는 문제 해결.
    const accessToken = this.jwt.sign(
      { sub: userId, via },
      { expiresIn: '30d' },
    );
    const { id, refreshToken, refreshTokenHash } = await newRefreshToken();
    const normalizedDeviceInfo = this.buildSessionDeviceInfo(deviceInfo);

    await this.prisma.session.create({
      data: {
        id,
        userId,
        refreshTokenHash,
        deviceInfo: { ...normalizedDeviceInfo, via },
        ipAddress: deviceInfo?.ipAddress,
        expiresAt: new Date(Date.now() + REFRESH_TOKEN_TTL_MS),
      },
    });

    return { accessToken, refreshToken, expiresIn: 900 };
  }

  // 갱신 토큰에 맞는 살아 있는 세션 번호(없으면 null). userId = 이 사람 것만 · owner = 이 사람 것부터
  private async findSessionId(refreshToken: string, userId?: string, owner?: string): Promise<string | null> {
    const alive = { expiresAt: { gt: new Date() } };
    const pick = { id: true, refreshTokenHash: true };
    const token = readRefreshToken(refreshToken);
    if (!token) return null;
    if (token !== 'old') {
      const session = await this.prisma.session.findFirst({ where: { id: token.id, ...(userId ? { userId } : {}), ...alive }, select: pick });
      return session && (await bcrypt.compare(token.secret, session.refreshTokenHash)) ? session.id : null;
    }
    // 번호 없는 옛 토큰(261225 전에 로그인한 기기 · 60일이면 사라진다) — 주인을 알면 그 사람 것부터 맞춰 본다.
    // 갱신은 출입증(30일)이 끝난 뒤에 오므로 오래된 세션부터.
    const scopes = userId ? [{ userId }] : owner ? [{ userId: owner }, { userId: { not: owner } }] : [{}];
    for (const scope of scopes) {
      const sessions = await this.prisma.session.findMany({ where: { ...scope, ...alive }, select: pick, orderBy: { createdAt: 'asc' } });
      for (let i = 0; i < sessions.length; i += 8) {
        const part = sessions.slice(i, i + 8);
        const same = await Promise.all(part.map((s) => bcrypt.compare(refreshToken, s.refreshTokenHash)));
        const hit = part[same.indexOf(true)];
        if (hit) return hit.id;
      }
    }
    return null;
  }

  private async createUser(
    provider: AuthProvider,
    info: SocialUserInfo,
    extras: { email?: string; phone?: string; passwordHash?: string } = {},
  ): Promise<User> {
    return this.prisma.user.create({
      data: {
        name: info.name ?? extras.email ?? '',
        email: extras.email,
        phone: extras.phone,
        // 신규 가입은 일반 유저 — 사진이 없거나 카카오 기본 이미지면 동물 프로필 랜덤 부여.
        profileImageUrl: generalProfileImage(info.profileImageUrl),
        referralCode: this.generateReferralCode(),
        authProviders: {
          create: {
            provider,
            providerUserId: info.providerUserId,
            providerEmail: extras.email,
            ...(extras.passwordHash ? { accessToken: extras.passwordHash } : {}),
          },
        },
        notificationSettings: { create: {} },
      },
    });
  }

  /** user.adminAccess = 이 로그인으로 어드민에 들어올 수 있는가(화면이 메뉴를 보일지 정한다 · 막는 건 AdminGuard) */
  private async buildLoginResponse(
    user: User,
    tokens: Awaited<ReturnType<typeof this.issueTokens>>,
    isNewUser: boolean,
    via: LoginVia,
  ) {
    const adminAccess = await canOpenAdmin(this.prisma, user.id, via);
    // 로그인 수단(비밀번호 해시가 들어 있다)은 밖으로 내보내지 않는다
    const { authProviders: _hidden, ...safe } = user as User & { authProviders?: unknown };
    return { user: { ...safe, adminAccess }, tokens, isNewUser, needsPhone: !user.phone, needsName: !user.name };
  }

  private resolveOAuthRedirectUri(configKey: string, redirectUri?: string) {
    const fallback = this.config.get<string>(configKey);
    const candidate = redirectUri?.trim() || fallback;
    if (!candidate) return fallback;

    try {
      const url = new URL(candidate);
      if (url.protocol !== 'http:' && url.protocol !== 'https:') return fallback;
      return candidate.replace(/\/+$/, '');
    } catch {
      return fallback;
    }
  }

  private async socialLogin(provider: AuthProvider, info: SocialUserInfo, deviceInfo?: LoginDeviceInfo) {
    // 이메일 정규화 (대소문자/공백 차이로 중복 유저가 생기는 문제 방지).
    // 제공자가 확인 안 한 이메일(emailVerified false)은 아예 쓰지 않는다 — 이어 붙이기·새 계정 이메일 모두(261006)
    const normalizedEmail = info.emailVerified === false ? undefined : info.providerEmail?.trim().toLowerCase() || undefined;

    const authRecord = await this.prisma.authProviderRecord.findUnique({
      where: { provider_providerUserId: { provider, providerUserId: info.providerUserId } },
      include: { user: true },
    });

    let isNewUser = false;
    let user: User;

    if (authRecord) {
      user = authRecord.user;
      // 모든 후처리(이메일 정정 + 레거시 머지) 는 try-catch 로 감싸 로그인 자체가 절대 실패하지 않게.
      // 데이터 정합성 문제로 머지가 부분 실패해도 로그인은 성공해야 함.
      try {
        // 레거시 합성 이메일이 아직 남아있으면 실제 이메일로 정정
        const isLegacyEmail =
          provider === AuthProvider.kakao &&
          user.email === `kakao_${info.providerUserId}@kakao.freetiful.com`;
        if (isLegacyEmail && normalizedEmail) {
          const conflict = await this.prisma.user.findUnique({ where: { email: normalizedEmail } });
          if (!conflict || conflict.id === user.id) {
            user = await this.prisma.user.update({
              where: { id: user.id },
              data: { email: normalizedEmail },
            });
          }
        }
        // 구 /auth/kakao/mobile 쉼 이후 native 로그인으로 별도 유저가 만들어진 케이스 →
        // 레거시 유저(synthetic email)에 남아있는 채팅방/멤버 레코드를 현재 유저로 이관
        if (provider === AuthProvider.kakao) {
          const identifiers = this.kakaoLegacyIdentifiers(info.providerUserId);
          // 이미 archive 된 유저 (`merged-...` prefix 또는 isActive=false) 는 제외해 무한 매칭 방지
          const legacyUsers = await this.prisma.user.findMany({
            where: {
              id: { not: user.id },
              isActive: true,
              email: { not: { startsWith: 'merged-' } },
              OR: [
                { id: { in: identifiers } },
                { email: { in: identifiers } },
                { name: { in: identifiers } },
              ],
            },
            select: { id: true },
            take: 20,
          });
          for (const legacyUser of legacyUsers) {
            await this.mergeLegacyUserData(legacyUser.id, user.id).catch(() => {});
          }
        }
      } catch (e) {
        // 후처리 실패는 로그인 자체를 막지 않음 — 오류는 무시하고 계속
      }
    } else {
      // 구 /auth/kakao/mobile 쉼(shim)이 만든 합성 이메일 유저를 먼저 찾아 실제 이메일로 마이그레이션
      // (kakao_{providerUserId}@kakao.freetiful.com 형식)
      const legacyIdentifiers =
        provider === AuthProvider.kakao
          ? this.kakaoLegacyIdentifiers(info.providerUserId)
          : [];
      const legacyUser = legacyIdentifiers.length > 0
        ? await this.prisma.user.findFirst({
            where: {
              OR: [
                { id: { in: legacyIdentifiers } },
                { email: { in: legacyIdentifiers } },
                { name: { in: legacyIdentifiers } },
              ],
            },
          })
        : null;

      if (legacyUser) {
        user = await this.prisma.user.update({
          where: { id: legacyUser.id },
          data: {
            email: normalizedEmail ?? null,
            ...(info.name && !legacyUser.name ? { name: info.name } : {}),
            ...(info.profileImageUrl && !isPlaceholderProfileImage(info.profileImageUrl) && !legacyUser.profileImageUrl
              ? { profileImageUrl: toSecureImageUrl(info.profileImageUrl) }
              : {}),
          },
        });
        await this.prisma.authProviderRecord.create({
          data: {
            userId: user.id,
            provider,
            providerUserId: info.providerUserId,
            providerEmail: normalizedEmail,
          },
        });
      } else if (normalizedEmail) {
        // 1차: 정규화된 이메일로 정확히 일치하는 유저 검색
        let existing = await this.prisma.user.findUnique({ where: { email: normalizedEmail } });
        // 2차: 대소문자 무관하게 검색 (기존 DB 의 대소문자 혼재 대응)
        if (!existing) {
          existing = await this.prisma.user.findFirst({
            where: { email: { equals: normalizedEmail, mode: 'insensitive' } },
          });
        }
        // 이메일 가입(메일 인증 없음)만 있는 계정에는 소셜 로그인을 붙이지 않는다 — 남의 이메일로 먼저 가입해 두고
        // 그 사람이 처음 소셜 로그인하길 기다렸다 계정을 가로채는 길을 막는다(261006). 그럴 땐 이메일 없이 새 계정.
        const records = existing
          ? await this.prisma.authProviderRecord.findMany({ where: { userId: existing.id }, select: { provider: true } })
          : [];
        // 로그인 수단이 아예 없는 계정(랜딩 비회원 등)은 예전처럼 붙인다 — 이메일 가입 하나뿐일 때만 막음
        const emailOnly = records.length > 0 && records.every((r) => r.provider === AuthProvider.email);
        if (existing && emailOnly) {
          user = await this.createUser(provider, { ...info, providerEmail: normalizedEmail });
          isNewUser = true;
        } else if (existing) {
          await this.prisma.authProviderRecord.create({
            data: { userId: existing.id, provider, providerUserId: info.providerUserId, providerEmail: normalizedEmail },
          });
          user = existing;
        } else {
          user = await this.createUser(provider, { ...info, providerEmail: normalizedEmail }, { email: normalizedEmail });
          isNewUser = true;
        }
      } else {
        user = await this.createUser(provider, info);
        isNewUser = true;
      }
    }

    const tokens = await this.issueTokens(user.id, deviceInfo, provider);
    if (isNewUser) {
      this.notificationService.createNotification(
        user.id, 'system' as any,
        '프리티풀에 오신 것을 환영합니다! 🎉',
        '전문 사회자를 쉽고 빠르게 찾아보세요.',
      ).catch(() => {});
    }
    return this.buildLoginResponse(user, tokens, isNewUser, provider);
  }

  async kakaoLogin(code: string, redirectUri?: string, deviceInfo?: LoginDeviceInfo) {
    const params: Record<string, string | undefined> = {
      grant_type: 'authorization_code',
      client_id: this.config.get('KAKAO_CLIENT_ID') || 'dca1b472188890116c81a55eff590885',
      redirect_uri: this.resolveOAuthRedirectUri('KAKAO_REDIRECT_URI', redirectUri),
      code,
    };
    const clientSecret = this.config.get<string>('KAKAO_CLIENT_SECRET');
    if (clientSecret) params.client_secret = clientSecret;

    const { data: tokenData } = await axios.post('https://kauth.kakao.com/oauth/token', null, {
      params,
    });
    // secure_resource — 프로필 사진을 https 로 받는다(없으면 http 주소라 안드로이드 WebView 에서 막힘, 261008)
    const { data: kakaoUser } = await axios.get('https://kapi.kakao.com/v2/user/me', {
      headers: { Authorization: `Bearer ${tokenData.access_token}` },
      params: { secure_resource: true },
    });
    return this.socialLogin(AuthProvider.kakao, {
      providerUserId: String(kakaoUser.id),
      providerEmail: kakaoUser.kakao_account?.email,
      // 카카오는 확인 안 된 이메일도 돌려줄 수 있다 — 둘 다 true 일 때만 '확인된 이메일'
      emailVerified: kakaoUser.kakao_account?.is_email_verified === true && kakaoUser.kakao_account?.is_email_valid !== false,
      name: kakaoUser.kakao_account?.profile?.nickname,
      profileImageUrl: kakaoUser.kakao_account?.profile?.profile_image_url,
    }, deviceInfo);
  }

  async kakaoNativeLogin(accessToken: string, deviceInfo?: LoginDeviceInfo) {
    const { data: kakaoUser } = await axios.get('https://kapi.kakao.com/v2/user/me', {
      headers: { Authorization: `Bearer ${accessToken}` },
      params: { secure_resource: true },
    });
    return this.socialLogin(AuthProvider.kakao, {
      providerUserId: String(kakaoUser.id),
      providerEmail: kakaoUser.kakao_account?.email,
      // 카카오는 확인 안 된 이메일도 돌려줄 수 있다 — 둘 다 true 일 때만 '확인된 이메일'
      emailVerified: kakaoUser.kakao_account?.is_email_verified === true && kakaoUser.kakao_account?.is_email_valid !== false,
      name: kakaoUser.kakao_account?.profile?.nickname,
      profileImageUrl: kakaoUser.kakao_account?.profile?.profile_image_url,
    }, deviceInfo);
  }

  async googleLogin(idToken: string, deviceInfo?: LoginDeviceInfo) {
    const { data } = await axios.get(`https://oauth2.googleapis.com/tokeninfo?id_token=${idToken}`);
    return this.socialLogin(AuthProvider.google, {
      providerUserId: data.sub,
      providerEmail: data.email,
      emailVerified: data.email_verified === true || data.email_verified === 'true',
      name: data.name,
      profileImageUrl: data.picture,
    }, deviceInfo);
  }

  async naverLogin(code: string, state: string, redirectUri?: string, deviceInfo?: LoginDeviceInfo) {
    const { data: tokenData } = await axios.get('https://nid.naver.com/oauth2.0/token', {
      params: {
        grant_type: 'authorization_code',
        client_id: this.config.get('NAVER_CLIENT_ID'),
        client_secret: this.config.get('NAVER_CLIENT_SECRET'),
        code,
        state,
        redirect_uri: this.resolveOAuthRedirectUri('NAVER_REDIRECT_URI', redirectUri),
      },
    });
    return this.naverProfileLogin(tokenData.access_token, deviceInfo);
  }

  /** iOS/Android 네이티브 SDK에서 이미 발급받은 access token으로 로그인 */
  async naverNativeLogin(accessToken: string, deviceInfo?: LoginDeviceInfo) {
    return this.naverProfileLogin(accessToken, deviceInfo);
  }

  private async naverProfileLogin(accessToken: string, deviceInfo?: LoginDeviceInfo) {
    const { data: profile } = await axios.get('https://openapi.naver.com/v1/nid/me', {
      headers: { Authorization: `Bearer ${accessToken}` },
    });
    const u = profile.response;
    return this.socialLogin(AuthProvider.naver, {
      providerUserId: u.id,
      providerEmail: u.email,
      name: u.name,
      profileImageUrl: u.profile_image,
    }, deviceInfo);
  }

  async appleLogin(identityToken: string, fullName?: string, deviceInfo?: LoginDeviceInfo) {
    const payload = await this.verifyAppleIdentityToken(identityToken);
    return this.socialLogin(AuthProvider.apple, {
      providerUserId: payload.sub,
      providerEmail: payload.email,
      emailVerified: payload.email_verified === true || payload.email_verified === 'true',
      name: fullName,
    }, deviceInfo);
  }

  /**
   * Apple identityToken 확인 — Apple 공개키(JWKS) 서명 · 발급자 · 받는 앱(aud) · 만료.
   * ⚠ 예전엔 서명 확인 없이 내용만 풀어 써서, 남의 이메일을 넣은 가짜 토큰으로 그 이메일 계정에 이어 붙어 로그인할 수 있었다(261006 닫음).
   */
  private async verifyAppleIdentityToken(token: string): Promise<any> {
    const fail = (why: string) => {
      this.logger.warn(`Apple 토큰 거절: ${why}`);
      return new UnauthorizedException('Apple 로그인 정보를 확인하지 못했어요');
    };
    const parts = String(token || '').split('.');
    if (parts.length !== 3) throw fail('형식');
    let header: any;
    let payload: any;
    try {
      header = JSON.parse(Buffer.from(parts[0], 'base64url').toString('utf8'));
      payload = JSON.parse(Buffer.from(parts[1], 'base64url').toString('utf8'));
    } catch {
      throw fail('해석');
    }
    if (header?.alg !== 'RS256' || !header?.kid) throw fail(`alg=${header?.alg}`);
    let jwk = (await this.appleJwks()).find((k) => k.kid === header.kid);
    if (!jwk) jwk = (await this.appleJwks(true)).find((k) => k.kid === header.kid); // Apple 이 키를 바꿨으면 새로 받아 한 번 더
    if (!jwk) throw fail('키 없음');
    let valid = false;
    try {
      const key = createPublicKey({ key: jwk, format: 'jwk' });
      valid = createVerify('RSA-SHA256').update(`${parts[0]}.${parts[1]}`).verify(key, Buffer.from(parts[2], 'base64url'));
    } catch {
      valid = false;
    }
    if (!valid) throw fail('서명');
    if (payload?.iss !== 'https://appleid.apple.com') throw fail('발급자');
    if (!payload?.exp || Number(payload.exp) * 1000 < Date.now() - 60_000) throw fail('만료');
    const allowed = [
      ...APPLE_DEFAULT_AUDIENCES,
      ...String(this.config.get<string>('APPLE_CLIENT_IDS') || '').split(',').map((s) => s.trim()).filter(Boolean),
    ];
    const aud = Array.isArray(payload?.aud) ? payload.aud : [payload?.aud];
    if (!aud.some((a: unknown) => typeof a === 'string' && allowed.includes(a))) throw fail(`aud=${String(payload?.aud).slice(0, 60)}`);
    if (!payload?.sub) throw fail('sub 없음');
    return payload;
  }

  /** Apple 공개키 — 6시간 기억(키 교체 땐 위에서 한 번 새로 받는다) */
  private async appleJwks(force = false): Promise<any[]> {
    if (!force && this.appleKeys && Date.now() - this.appleKeys.at < 6 * 3600000) return this.appleKeys.keys;
    try {
      const { data } = await axios.get('https://appleid.apple.com/auth/keys', { timeout: 8000 });
      const keys = Array.isArray(data?.keys) ? data.keys : [];
      if (keys.length) this.appleKeys = { at: Date.now(), keys };
      return keys.length ? keys : this.appleKeys?.keys || [];
    } catch (e: any) {
      this.logger.warn(`Apple 공개키 받기 실패: ${String(e?.message || e).slice(0, 120)}`);
      return this.appleKeys?.keys || [];
    }
  }

  async emailRegister(dto: { email: string; password: string; name: string; phone?: string }, deviceInfo?: LoginDeviceInfo) {
    const email = AuthService.normalizeEmail(dto.email);
    const name = String(dto.name || '').trim();
    if (AuthService.isSyntheticProviderEmail(email)) throw new BadRequestException('사용할 수 없는 이메일이에요');
    // 소셜 옛 계정 이어 붙이기(kakaoLegacyIdentifiers)가 이름으로도 찾는다 — 숫자만·'kakao_' 꼴 이름은 받지 않는다
    if (!name || name.length > 30 || /^(kakao|naver|google|apple)_/i.test(name) || /^\d+$/.test(name)) {
      throw new BadRequestException('이름을 확인해 주세요');
    }

    const existing = await this.prisma.user.findFirst({
      where: { email: { equals: email, mode: 'insensitive' } },
      select: { id: true },
    });
    if (existing) throw new ConflictException('Email already registered');

    const passwordHash = await bcrypt.hash(dto.password, 12);
    const user = await this.createUser(
      AuthProvider.email,
      { providerUserId: email, name },
      { email, phone: dto.phone, passwordHash },
    );
    this.notificationService.createNotification(
      user.id, 'system' as any,
      '프리티풀에 오신 것을 환영합니다! 🎉',
      '전문 사회자를 쉽고 빠르게 찾아보세요.',
    ).catch(() => {});
    return this.buildLoginResponse(user, await this.issueTokens(user.id, deviceInfo, 'email'), true, 'email');
  }

  /** 이메일 로그인 실패 제한 — 이메일당 5번 틀리면 10분 잠금(비밀번호 대입 차단, 비회원 로그인과 같은 규칙) */
  private emailLoginFails = new Map<string, { count: number; until: number }>();
  private static readonly EMAIL_MAX_FAILS = 5;
  private static readonly EMAIL_LOCK_MS = 10 * 60 * 1000;

  async emailLogin(emailInput: string, password: string, deviceInfo?: LoginDeviceInfo) {
    const email = AuthService.normalizeEmail(emailInput);
    // 사유를 가리지 않는 한 가지 문구(가입 여부 노출 방지)
    const deny = () => new UnauthorizedException('Invalid credentials');
    if (!email || !password || AuthService.isSyntheticProviderEmail(email)) throw deny();

    const lock = this.emailLoginFails.get(email);
    if (lock && lock.count >= AuthService.EMAIL_MAX_FAILS && Date.now() < lock.until) {
      throw new UnauthorizedException('시도 횟수를 초과했습니다. 잠시 후 다시 시도해주세요');
    }
    const fail = () => {
      const cur = this.emailLoginFails.get(email);
      const count = cur && Date.now() < cur.until ? cur.count + 1 : 1;
      if (this.emailLoginFails.size > 5000) this.emailLoginFails.clear();
      this.emailLoginFails.set(email, { count, until: Date.now() + AuthService.EMAIL_LOCK_MS });
      return deny();
    };

    const include = { authProviders: { where: { provider: AuthProvider.email } } } as const;
    let user = await this.prisma.user.findUnique({ where: { email }, include });
    if (!user) {
      // 예전 가입분은 대소문자가 섞여 저장돼 있을 수 있다
      user = await this.prisma.user.findFirst({ where: { email: { equals: email, mode: 'insensitive' } }, include });
    }
    const hash = user?.authProviders[0]?.accessToken;
    if (!user || !hash || !user.isActive || user.isBanned) throw fail();
    if (!await bcrypt.compare(password, hash)) throw fail();

    this.emailLoginFails.delete(email);
    return this.buildLoginResponse(user, await this.issueTokens(user.id, deviceInfo, 'email'), false, 'email');
  }

  /**
   * 방금 바꿔 준 토큰(2분) — 응답을 놓친 앱(뒤로 가며 끊김 · 시간 초과)이나 같이 부른 탭이 같은 옛 토큰으로 다시 오면
   * 새로 만들지 않고 같은 답을 준다. 이게 없으면 옛 토큰은 이미 버려졌으니 로그인이 통째로 풀린다.
   */
  private readonly rotated = new Map<string, { at: number; userId?: string; answer: ReturnType<AuthService['rotate']> }>();
  private readonly ROTATED_MS = 2 * 60 * 1000;

  /** `expiredAccess` = 끝난 출입증(Authorization 머리글) — 옛 토큰의 세션을 빨리 찾는 데만 쓴다 */
  async refresh(refreshToken: string, deviceInfo?: LoginDeviceInfo, expiredAccess?: string) {
    const now = Date.now();
    for (const [old, hit] of this.rotated) if (now - hit.at > this.ROTATED_MS) this.rotated.delete(old);
    const key = createHash('sha256').update(refreshToken).digest('base64');
    const hit = this.rotated.get(key);
    if (hit) return hit.answer;

    const next: { at: number; userId?: string; answer: ReturnType<AuthService['rotate']> } = { at: now, answer: this.rotate(refreshToken, deviceInfo, expiredAccess) };
    this.rotated.set(key, next);
    next.answer.then((r) => { next.userId = r.user?.id; }, () => this.rotated.delete(key));
    return next.answer;
  }

  private async rotate(refreshToken: string, deviceInfo?: LoginDeviceInfo, expiredAccess?: string) {
    // 회원 번호가 맞는지는 갱신 토큰으로 따지므로 서명은 보지 않아도 된다
    const owner = expiredAccess ? (this.jwt.decode(expiredAccess) as { sub?: unknown } | null)?.sub : undefined;
    const id = await this.findSessionId(refreshToken, undefined, typeof owner === 'string' ? owner : undefined);
    const session = id ? await this.prisma.session.findUnique({ where: { id }, include: { user: true } }) : null;
    if (!session) throw new UnauthorizedException('Invalid or expired refresh token');
    // 새 세션을 만든 다음에 옛것을 지운다 — 그 사이 DB 가 끊겨도 로그인이 사라지지 않게
    const was = (session.deviceInfo ?? {}) as LoginDeviceInfo & { via?: LoginVia };
    const via = was.via ?? inferVia((await this.prisma.authProviderRecord.findMany({ where: { userId: session.userId }, select: { provider: true } })).map((a) => a.provider), was.source);
    const tokens = await this.issueTokens(session.userId, deviceInfo || was, via);
    await this.prisma.session.deleteMany({ where: { id: session.id } });
    return { user: { ...session.user, adminAccess: await canOpenAdmin(this.prisma, session.userId, via) }, tokens };
  }

  async logout(userId: string, refreshToken: string) {
    for (const [old, hit] of this.rotated) if (hit.userId === userId) this.rotated.delete(old);
    const id = await this.findSessionId(refreshToken, userId);
    if (id) await this.prisma.session.deleteMany({ where: { id } });
  }

  // 매 인증 요청마다 도는 유저 검증 — DB 왕복(리전 간 지연) 절약용 단기 캐시.
  // 밴/비활성 반영이 최대 30초 지연되는 트레이드오프(수용 가능).
  private userValidationCache = new Map<string, { user: any; ts: number }>();
  private USER_VALIDATION_TTL = 30_000;

  async validateUser(userId: string) {
    const cached = this.userValidationCache.get(userId);
    if (cached && Date.now() - cached.ts < this.USER_VALIDATION_TTL) return cached.user;
    const user = await this.validateUserUncached(userId);
    if (user) {
      if (this.userValidationCache.size > 500) {
        const oldest = this.userValidationCache.keys().next().value;
        if (oldest) this.userValidationCache.delete(oldest);
      }
      this.userValidationCache.set(userId, { user, ts: Date.now() });
    }
    return user;
  }

  private async validateUserUncached(userId: string) {
    // 1차: 정상 활성 유저
    const direct = await this.prisma.user.findUnique({
      where: { id: userId, isActive: true, isBanned: false },
    });
    if (direct) return direct;
    // 2차: 머지된(별칭) 유저 — mergedToUserId 따라 본 계정으로 redirect
    const archived = await this.prisma.user.findUnique({
      where: { id: userId },
      select: { mergedToUserId: true },
    }).catch(() => null);
    if (archived?.mergedToUserId) {
      return this.prisma.user.findUnique({
        where: { id: archived.mergedToUserId, isActive: true, isBanned: false },
      });
    }
    return null;
  }
}
