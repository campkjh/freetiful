import { Body, Controller, Header, Headers, HttpCode, HttpException, Logger, Post, UseGuards } from '@nestjs/common';
import { ApiOperation, ApiTags } from '@nestjs/swagger';
import { AdminGuard } from '../common/guards/admin.guard';
import { TmError } from './rpc';
import { TmShared } from './tm.shared';

/** 어드민 — TM 상담(따로 떠 있는 TM 서비스를 우리 어드민에서). 요청 · 응답 모양은 contract.ts */
@ApiTags('admin-tm')
@UseGuards(AdminGuard)
@Controller(['admin/tm', 'api/v1/admin/tm'])
export class TmController {
  private readonly log = new Logger('TM');
  constructor(private readonly tm: TmShared) {}

  @Post('login')
  @HttpCode(200)
  @Header('Cache-Control', 'private, no-store')
  @ApiOperation({ summary: 'TM 서비스 로그인 { google, nonce, share? } 또는 { email, password, share? } → { token, me, shared }' })
  login(@Body() body: Record<string, unknown>) {
    return this.safe('login', () => this.tm.login(body));
  }

  @Post()
  @HttpCode(200)
  @Header('Cache-Control', 'private, no-store')
  @ApiOperation({ summary: '읽기 · 바꾸기 한 길 { action, … } — 머리글 x-tm-token' })
  run(@Headers('x-tm-token') token: string | undefined, @Body() body: Record<string, unknown>) {
    return this.safe(String(body?.action || ''), () => this.tm.run(token, body));
  }

  /** 뜻밖의 오류에는 손님 연락처 · 비밀번호가 섞일 수 있어 이름만 남긴다 */
  private async safe<T>(what: string, fn: () => Promise<T>): Promise<T> {
    try {
      return await fn();
    } catch (e) {
      if (e instanceof HttpException) throw e;
      this.log.error(`${what.slice(0, 20)} 실패: ${(e as Error)?.name || '오류'}`);
      throw new TmError('down', '처리하지 못했어요. 잠시 뒤 다시 시도해주세요');
    }
  }
}
