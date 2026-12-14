import { Body, Controller, Get, Header, Param, Patch, Post, Query, UseGuards } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { AdminGuard } from '../common/guards/admin.guard';
import { SalesService } from './sales.service';

/**
 * 플래너 판매 제휴(261214) — 로그인 없는 링크 화면 3개(플래너 · 고객 결제 · 업체 관리자).
 * 링크 조각이 열쇠라 추측 못 하게 길다(플래너 22자 · 업체 24자 · 견적 10자, 헷갈리는 글자 뺀 57종).
 * 요청 수 제한(ThrottlerGuard)은 일부러 안 건다 — 앱 전체가 Vercel 프록시 뒤라 IP 가 한 덩어리로 보여 손님 전체가 함께 막힌다.
 */
@ApiTags('planner-sales')
@Controller('planner-sales')
export class SalesPublicController {
  constructor(private readonly sales: SalesService) {}

  @Get('planner/:token')
  @Header('Cache-Control', 'private, no-store')
  plannerHome(@Param('token') token: string, @Query('month') month?: string) {
    return this.sales.plannerHome(token, month);
  }

  @Post('planner/:token/orders')
  plannerCreate(@Param('token') token: string, @Body() body: unknown) {
    return this.sales.plannerCreateOrder(token, body);
  }

  @Post('planner/:token/orders/:code/cancel')
  plannerCancel(@Param('token') token: string, @Param('code') code: string) {
    return this.sales.plannerCancelOrder(token, code);
  }

  @Get('pay/:code')
  @Header('Cache-Control', 'private, no-store')
  quote(@Param('code') code: string) {
    return this.sales.publicQuote(code);
  }

  @Post('pay/:code/order')
  payOrder(@Param('code') code: string) {
    return this.sales.createPayOrder(code);
  }

  @Post('pay/:code/confirm')
  confirm(@Param('code') code: string, @Body() body: { paymentKey?: string; orderId?: string; amount?: number }) {
    return this.sales.confirmPay(code, body);
  }

  @Get('partner/:token')
  @Header('Cache-Control', 'private, no-store')
  partnerHome(@Param('token') token: string, @Query('month') month?: string) {
    return this.sales.partnerHome(token, month);
  }
}

/** 어드민 — 업체·플래너 · 판매 집계 · 입금 확인 · 환불 · 사회자 배정 */
@ApiTags('admin-planner-sales')
@UseGuards(AdminGuard)
@Controller(['admin/planner-sales', 'api/v1/admin/planner-sales'])
export class SalesAdminController {
  constructor(private readonly sales: SalesService) {}

  @Get('overview')
  @Header('Cache-Control', 'private, no-store')
  overview(@Query('month') month?: string) {
    return this.sales.adminOverview(month);
  }

  @Get('orders')
  @Header('Cache-Control', 'private, no-store')
  orders(
    @Query('status') status?: string,
    @Query('partnerId') partnerId?: string,
    @Query('plannerId') plannerId?: string,
    @Query('month') month?: string,
    @Query('search') search?: string,
  ) {
    return this.sales.adminOrders({ status, partnerId, plannerId, month, search });
  }

  @Get('pros')
  @Header('Cache-Control', 'private, no-store')
  pros(@Query('q') q?: string) {
    return this.sales.adminSearchPros(q ?? '');
  }

  @Post('partners')
  createPartner(@Body() body: unknown) {
    return this.sales.adminCreatePartner(body);
  }

  @Patch('partners/:id')
  updatePartner(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminUpdatePartner(id, body);
  }

  @Post('partners/:id/planners')
  addPlanners(@Param('id') id: string, @Body() body: { text?: string }) {
    return this.sales.adminAddPlanners(id, body?.text ?? '');
  }

  @Patch('planners/:id')
  updatePlanner(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminUpdatePlanner(id, body);
  }

  @Patch('orders/:id')
  updateOrder(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminUpdateOrder(id, body);
  }

  @Post('orders/:id/paid')
  markPaid(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminMarkPaid(id, body);
  }

  @Post('orders/:id/unpaid')
  unmarkPaid(@Param('id') id: string) {
    return this.sales.adminUnmarkPaid(id);
  }

  @Post('orders/:id/refund')
  refund(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminRefund(id, body);
  }
}
