import { CanActivate, ExecutionContext, ForbiddenException, Injectable, UnauthorizedException } from '@nestjs/common';
import { JwtService } from '@nestjs/jwt';
import { ConfigService } from '@nestjs/config';
import { PrismaService } from '../../prisma/prisma.service';
import { adminDoor } from '../admin-access';

/**
 * 어드민 문지기 — 소셜로 로그인했고 어드민 허락이 켜진 계정만(기준은 common/admin-access.ts 한 곳).
 *
 * 상태 코드:
 *   401 — 토큰 없음/만료/서명 불일치 (프론트 axios interceptor 가 refresh 후 재시도)
 *   403 — 토큰은 맞지만 들어올 수 없는 계정(code: ADMIN_SOCIAL = 소셜로 다시 로그인 · ADMIN_GRANT = 허락 없음)
 */
@Injectable()
export class AdminGuard implements CanActivate {
  constructor(
    private jwtService: JwtService,
    private config: ConfigService,
    private prisma: PrismaService,
  ) {}

  async canActivate(ctx: ExecutionContext): Promise<boolean> {
    const req = ctx.switchToHttp().getRequest();
    const authHeader = req.headers.authorization as string | undefined;
    if (!authHeader?.startsWith('Bearer ')) {
      throw new UnauthorizedException('로그인이 필요합니다');
    }
    let payload: any;
    try {
      payload = await this.jwtService.verifyAsync(authHeader.slice(7), {
        secret: this.config.get<string>('JWT_SECRET'),
      });
    } catch {
      throw new UnauthorizedException('토큰이 만료되었습니다');
    }
    const userId = payload?.sub || payload?.id;
    if (!userId) throw new UnauthorizedException('유효하지 않은 토큰입니다');

    const door = await adminDoor(this.prisma, String(userId), payload.via);
    if (door.ok === false) {
      if (door.why === 'gone') throw new UnauthorizedException('유효하지 않은 토큰입니다');
      throw new ForbiddenException(door.why === 'social'
        ? { statusCode: 403, code: 'ADMIN_SOCIAL', message: '카카오 · 네이버 같은 소셜 계정으로 다시 로그인해 주세요' }
        : { statusCode: 403, code: 'ADMIN_GRANT', message: '어드민 허락을 받은 계정만 들어올 수 있어요' });
    }
    req.user = door.user;
    return true;
  }
}
