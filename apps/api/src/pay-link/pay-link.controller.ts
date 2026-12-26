import { Body, Controller, Delete, Get, Header, HttpCode, Param, Patch, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { AdminGuard } from '../common/guards/admin.guard';
import { PayLinkService } from './pay-link.service';

/** 고객 — 로그인 없이. 링크 조각(10자)과 주문번호가 열쇠다 */
@ApiTags('pay-links')
@Controller('pay-links')
export class PayLinkPublicController {
  constructor(private readonly links: PayLinkService) {}

  @Get(':code')
  @Header('Cache-Control', 'private, no-store')
  link(@Param('code') code: string) { return this.links.publicLink(code); }

  @Post(':code/order')
  @HttpCode(200)
  order(@Param('code') code: string, @Body() body: unknown) { return this.links.startPay(code, body); }

  @Post(':code/confirm')
  @HttpCode(200)
  confirm(@Param('code') code: string, @Body() body: { paymentKey?: string; orderId?: string; amount?: number }) { return this.links.confirmPay(code, body); }

  @Get(':code/orders/:orderId')
  @Header('Cache-Control', 'private, no-store')
  result(@Param('code') code: string, @Param('orderId') orderId: string) { return this.links.result(code, orderId); }
}

/** 어드민 — 들어올 수 있는 사람이면 모두 만들고 보내고 환불한다(261226 사장 '어드민계정들 전부 권한을 줘') */
@ApiTags('admin-pay-links')
@UseGuards(AdminGuard)
@Controller('admin/pay-links')
export class PayLinkAdminController {
  constructor(private readonly links: PayLinkService) {}

  @Get()
  @Header('Cache-Control', 'private, no-store')
  list(@Query() q: Record<string, string>) { return this.links.list(q); }

  @Post()
  create(@Req() req: any, @Body() body: unknown) { return this.links.create(req.user, body); }

  @Get(':id')
  @Header('Cache-Control', 'private, no-store')
  get(@Param('id') id: string) { return this.links.get(id); }

  @Patch(':id')
  update(@Param('id') id: string, @Body() body: unknown) { return this.links.update(id, body); }

  @Delete(':id')
  remove(@Param('id') id: string) { return this.links.remove(id); }

  @Post('payments/:id/refund')
  @HttpCode(200)
  refund(@Param('id') id: string, @Body() body: unknown) { return this.links.refund(id, body); }
}
