import { Body, Controller, Delete, Get, Header, Param, Patch, Post, Query, Req, UseGuards } from '@nestjs/common';
import { ApiTags } from '@nestjs/swagger';
import { Request } from 'express';
import { AdminGuard } from '../common/guards/admin.guard';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { SalesService } from './sales.service';

/**
 * 플래너 판매 제휴(261214).
 *  · 플래너 = 로그인 계정(role planner, 어드민 회원관리에서 업체 배정) — me/* 는 JwtAuthGuard. 견적서를 쓰면 고객 결제 링크가 생긴다.
 *  · 업체 관리자 링크(24자) · 고객 결제 링크(견적 10자)는 로그인 없이 링크 조각이 열쇠(헷갈리는 글자 뺀 57종).
 * 요청 수 제한(ThrottlerGuard)은 일부러 안 건다 — 앱 전체가 Vercel 프록시 뒤라 IP 가 한 덩어리로 보여 손님 전체가 함께 막힌다.
 */
@ApiTags('planner-sales')
@Controller('planner-sales')
export class SalesPublicController {
  constructor(private readonly sales: SalesService) {}

  @Get('me')
  @UseGuards(JwtAuthGuard)
  @Header('Cache-Control', 'private, no-store')
  me(@Req() req: Request, @Query('month') month?: string) {
    return this.sales.plannerMe((req.user as any).id, month);
  }

  @Post('me/bills')
  @UseGuards(JwtAuthGuard)
  createBill(@Req() req: Request, @Body() body: unknown) {
    return this.sales.plannerCreateBill((req.user as any).id, body);
  }

  @Post('me/bills/:code/cancel')
  @UseGuards(JwtAuthGuard)
  cancelBill(@Req() req: Request, @Param('code') code: string) {
    return this.sales.plannerCancelBill((req.user as any).id, code);
  }

  // 고객 관리(CRM, 261215) — 플래너 본인 고객만
  @Post('me/customers')
  @UseGuards(JwtAuthGuard)
  createCustomer(@Req() req: Request, @Body() body: unknown) {
    return this.sales.plannerCreateCustomer((req.user as any).id, body);
  }

  @Patch('me/customers/:id')
  @UseGuards(JwtAuthGuard)
  updateCustomer(@Req() req: Request, @Param('id') id: string, @Body() body: unknown) {
    return this.sales.plannerUpdateCustomer((req.user as any).id, id, body);
  }

  @Delete('me/customers/:id')
  @UseGuards(JwtAuthGuard)
  deleteCustomer(@Req() req: Request, @Param('id') id: string) {
    return this.sales.plannerDeleteCustomer((req.user as any).id, id);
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

/** 어드민 — 업체·플래너(회원 배정) · 판매 집계 · 결제 확인 · 환불 · 사회자 배정 */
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

  @Get('users')
  @Header('Cache-Control', 'private, no-store')
  users(@Query('q') q?: string) {
    return this.sales.adminSearchUsers(q ?? '');
  }

  @Get('partners')
  @Header('Cache-Control', 'private, no-store')
  partners() {
    return this.sales.adminPartnerList();
  }

  @Get('users/:userId/planner')
  @Header('Cache-Control', 'private, no-store')
  userPlanner(@Param('userId') userId: string) {
    return this.sales.adminUserPlanner(userId);
  }

  @Post('users/:userId/assign')
  assignUser(@Param('userId') userId: string, @Body() body: unknown) {
    return this.sales.adminAssignUser(userId, body);
  }

  @Post('users/:userId/unassign')
  unassignUser(@Param('userId') userId: string) {
    return this.sales.adminUnassignUser(userId);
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

  @Post('planners/:id/link')
  linkPlanner(@Param('id') id: string, @Body() body: unknown) {
    return this.sales.adminLinkPlanner(id, body);
  }

  @Post('planners/:id/unlink')
  unlinkPlanner(@Param('id') id: string) {
    return this.sales.adminUnlinkPlanner(id);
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
