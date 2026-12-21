import { Controller, Get, Post, Put, Req, Res, UseGuards } from '@nestjs/common';
import type { Request as ExpressRequest, Response as ExpressResponse } from 'express';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { handleOffice } from './lib/server';
import { officeDeps } from './office-deps';
import { handleOfficeFile, handleOfficeUpload } from './file-server';
import { handleWsMedia } from './workspace-media-http';

/**
 * 사내 채팅·캘린더 API(원라인 /api/office-chat 이식, 261208).
 *  POST /api/v1/office-chat        — JwtAuthGuard. 본문 = 원라인 화면 그대로 { action, … } → handleOffice(WHATWG Request) → 상태·헤더·본문 그대로.
 *                                     '나' = req.user.id 를 deps.authUserId 로만 넘긴다(본문 employee_id·session_token 은 handleOffice 가 지운다).
 *  PUT  /api/v1/office-chat/upload — 서명 주소(JWT 아님) · 원본 바이트(main.ts 가 이 길에 express.raw 50MB).
 *  GET  /api/v1/office-chat/file   — 서명 주소(JWT 아님) · Range 지원.
 *  GET  /api/v1/office-chat/ws-media — 워크스페이스 사진·영상(구글 드라이브 대리) · 서명 주소(JWT 아님) · Range 지원.
 */
@Controller('office-chat')
export class OfficeChatController {
  @Post()
  @UseGuards(JwtAuthGuard)
  async call(@Req() req: ExpressRequest & { user?: { id?: string } }, @Res() res: ExpressResponse): Promise<void> {
    const userId = typeof req.user?.id === 'string' ? req.user.id : null;
    const body = req.body && typeof req.body === 'object' && !Array.isArray(req.body) && !Buffer.isBuffer(req.body) ? req.body : {};
    const request = new Request('http://office-chat.local/api/office-chat', {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: JSON.stringify(body),
    });
    const out = await handleOffice(request, officeDeps(userId));
    res.status(out.status);
    out.headers.forEach((value, key) => res.setHeader(key, value));
    res.end(Buffer.from(await out.arrayBuffer()));
  }

  @Put('upload')
  async upload(@Req() req: ExpressRequest, @Res() res: ExpressResponse): Promise<void> {
    await handleOfficeUpload(req, res);
  }

  @Get('file')
  async file(@Req() req: ExpressRequest, @Res() res: ExpressResponse): Promise<void> {
    await handleOfficeFile(req, res);
  }

  @Get('ws-media')
  async wsMedia(@Req() req: ExpressRequest, @Res() res: ExpressResponse): Promise<void> {
    await handleWsMedia(req, res);
  }
}
