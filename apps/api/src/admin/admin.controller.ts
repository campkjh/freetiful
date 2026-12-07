import {
  Controller,
  Post,
  Get,
  Patch,
  Put,
  Delete,
  Param,
  Query,
  Body,
  UseGuards,
  UseInterceptors,
  UploadedFile,
  Logger,
  Req,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiConsumes } from '@nestjs/swagger';
import { AdminService } from './admin.service';
import { AdminCommunityService } from './admin-community.service';
import { AdminOperatorService } from './admin-operator.service';
import { AdminAuditService, actorFrom } from './admin-audit.service';
import { AdminFunnelService } from './admin-funnel.service';
import { AdminDailyBriefingService } from './admin-daily-briefing.service';
import { AdminAlimtalkService } from './admin-alimtalk.service';
import { AdminGuard } from '../common/guards/admin.guard';
import { checkGeminiHealth } from '../ai/ai-health';

@ApiTags('admin')
@UseGuards(AdminGuard)
// 두 경로 모두 허용 (Railway 배포 타이밍 이슈 방지):
// - /api/v1/admin/* : 글로벌 prefix + 'admin'
// - /api/v1/api/v1/admin/* : 글로벌 prefix + 'api/v1/admin' (구 배포 호환)
@Controller(['admin', 'api/v1/admin'])
export class AdminController {
  private readonly logger = new Logger(AdminController.name);

  constructor(
    private adminService: AdminService,
    private community: AdminCommunityService,
    private operator: AdminOperatorService,
    private audit: AdminAuditService,
    private funnelService: AdminFunnelService,
    private dailyBriefing: AdminDailyBriefingService,
    private alimtalk: AdminAlimtalkService,
  ) {}

  @Get('daily-briefing')
  briefing() {
    return this.dailyBriefing.get();
  }

  // 홈 전환 퍼널 — 홈 방문 → 퀵매칭 → 견적 요청 → 대화 → 견적 → 결제(261005)
  @Get('funnel')
  funnel(@Query('days') days?: string) {
    return this.funnelService.funnel(days ? Number(days) : 30);
  }

  // 홈 '오늘 방문'(홈페이지·앱) — 261005
  @Get('visits')
  visits() {
    return this.funnelService.visitsToday();
  }

  // 알림톡 발송 확인 — NCP·Solapi 대행사 발송 기록(실제 도착·실패 사유) + 대행사 전 실패(261207)
  @Get('alimtalk')
  alimtalkList(
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('result') result?: string,
    @Query('template') template?: string,
    @Query('reason') reason?: string,
    @Query('q') q?: string,
    @Query('page') page?: string,
    @Query('limit') limit?: string,
  ) {
    return this.alimtalk.list({ startDate, endDate, result, template, reason, q, page: page ? Number(page) : 1, limit: limit ? Number(limit) : 50 });
  }

  // 홈 '새 퀵매칭' — /quick-match 견적 요청 최근 순(261005)
  @Get('quick-matches')
  quickMatches(@Query('limit') limit?: string) {
    return this.funnelService.quickMatches(limit ? Number(limit) : 20);
  }

  // ─── 운영 콘텐츠(운영 프로필 · 운영 글 · 반응 수치 · 변경 이력, 261004) ─────────────
  @Get('operator/env')
  operatorEnv() {
    return this.operator.env();
  }

  @Get('operator/profiles')
  operatorProfiles() {
    return this.operator.listProfiles();
  }

  @Post('operator/profiles')
  operatorProfileCreate(@Req() req: any, @Body() body: any) {
    return this.operator.createProfile(actorFrom(req), body);
  }

  @Patch('operator/profiles/:id')
  operatorProfileUpdate(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.operator.updateProfile(actorFrom(req), id, body);
  }

  @Get('operator/posts')
  operatorPosts(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('status') status?: string,
    @Query('profileId') profileId?: string,
    @Query('q') q?: string,
  ) {
    return this.operator.listPosts({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 20, status, profileId, q });
  }

  @Get('operator/posts/:id')
  operatorPost(@Param('id') id: string) {
    return this.operator.getPost(id);
  }

  @Post('operator/posts')
  operatorPostCreate(@Req() req: any, @Body() body: any) {
    return this.operator.createPost(actorFrom(req), body);
  }

  @Patch('operator/posts/:id')
  operatorPostUpdate(@Req() req: any, @Param('id') id: string, @Body() body: any) {
    return this.operator.updatePost(actorFrom(req), id, body);
  }

  @Delete('operator/posts/:id')
  operatorPostDelete(@Req() req: any, @Param('id') id: string, @Query('reason') reason?: string) {
    return this.operator.deletePost(actorFrom(req), id, reason);
  }

  @Get('operator/metrics')
  operatorMetrics(@Query('page') page?: string, @Query('limit') limit?: string, @Query('kind') kind?: string, @Query('q') q?: string) {
    return this.operator.metrics({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 20, kind, q });
  }

  @Patch('operator/metrics/:postId/views')
  operatorCorrectViews(@Req() req: any, @Param('postId') postId: string, @Body() body: any) {
    return this.operator.correctViews(actorFrom(req), postId, body);
  }

  @Get('audit-logs')
  auditLogs(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('group') group?: string,
    @Query('targetId') targetId?: string,
    @Query('q') q?: string,
  ) {
    return this.audit.list({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 30, group, targetId, q });
  }

  // ─── 커뮤니티 관리(웨딩숲 글·댓글·신고, 261004) ───────────────────────────
  @Get('community/summary')
  communitySummary() {
    return this.community.summary();
  }

  @Get('community/groups')
  communityGroups() {
    return this.community.groups();
  }

  @Get('community/posts')
  communityPosts(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('q') q?: string,
    @Query('groupId') groupId?: string,
    @Query('status') status?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('kind') kind?: string,
  ) {
    return this.community.listPosts({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 20, q, groupId, status, startDate, endDate, kind });
  }

  @Get('community/posts/:id')
  communityPost(@Param('id') id: string) {
    return this.community.getPost(id);
  }

  @Patch('community/posts/:id')
  communityPostUpdate(@Req() req: any, @Param('id') id: string, @Body() body: { isActive?: boolean }) {
    return this.community.setPostActive(actorFrom(req), id, body?.isActive !== false);
  }

  @Delete('community/posts/:id')
  communityPostDelete(@Req() req: any, @Param('id') id: string) {
    return this.community.deletePost(actorFrom(req), id);
  }

  @Get('community/comments')
  communityComments(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('q') q?: string,
    @Query('status') status?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.community.listComments({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 20, q, status, startDate, endDate });
  }

  @Patch('community/comments/:id')
  communityCommentUpdate(@Req() req: any, @Param('id') id: string, @Body() body: { isActive?: boolean }) {
    return this.community.setCommentActive(actorFrom(req), id, body?.isActive !== false);
  }

  // 웨딩숲 닉네임 — 부적절한 닉네임을 관리자가 바꾸기(261004)
  @Get('community/members')
  communityMembers(@Query('page') page?: string, @Query('limit') limit?: string, @Query('q') q?: string, @Query('source') source?: string) {
    return this.community.listMembers({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 30, q, source });
  }

  /** AI(Gemini) 상태 — 크레딧 소진(402)이면 어드민 화면 위에 경고(261006 사장 '크레딧 떨어지면 어드민에서 확인, 유저는 못 보게').
   *  10분마다 한 번 아주 짧은 확인 호출(출력 1토큰) — force=1 이면 바로 다시 확인 */
  @Get('ai-health')
  aiHealth(@Query('force') force?: string) {
    return checkGeminiHealth(force === '1');
  }

  @Get('community/nickname-suggestions')
  communityNicknameSuggestions() {
    return this.community.suggestNicknames();
  }

  @Get('community/members/:userId/nickname')
  communityGetNickname(@Param('userId') userId: string) {
    return this.community.getNickname(userId);
  }

  @Put('community/members/:userId/nickname')
  communitySetNickname(@Req() req: any, @Param('userId') userId: string, @Body() body: any) {
    return this.community.setNickname(actorFrom(req), userId, body);
  }

  @Delete('community/members/:userId/nickname')
  communityResetNickname(@Req() req: any, @Param('userId') userId: string, @Query('reason') reason?: string) {
    return this.community.resetNickname(actorFrom(req), userId, reason);
  }

  @Get('community/reports')
  communityReports(@Query('page') page?: string, @Query('limit') limit?: string, @Query('status') status?: string) {
    return this.community.listReports({ page: page ? Number(page) : 1, limit: limit ? Number(limit) : 20, status });
  }

  @Patch('community/reports/:id')
  communityReportResolve(@Req() req: any, @Param('id') id: string, @Body() body: { action?: string }) {
    return this.community.resolveReport(actorFrom(req), id, String(body?.action || ''));
  }

  private getFallbackStats() {
    const now = Date.now();
    const kstOffset = 9 * 60 * 60 * 1000;
    const dayMs = 24 * 60 * 60 * 1000;
    const dailySeries = Array.from({ length: 14 }, (_, idx) => {
      const key = new Date(now + kstOffset - (13 - idx) * dayMs).toISOString().slice(0, 10);
      return { dateKey: key, date: key.slice(5).replace('-', '.'), users: 0, matchRequests: 0, payments: 0, chats: 0, messages: 0, revenue: 0 };
    });
    const zeroStatus = { pending: 0, completed: 0, cancelled: 0, settled: 0 };

    return {
      totalUsers: 0,
      allUsers: 0,
      activeUsers: 0,
      inactiveUsers: 0,
      bannedUsers: 0,
      newUsersToday: 0,
      newUsers7d: 0,
      newUsers30d: 0,
      userRoles: { general: 0, pro: 0, business: 0, admin: 0 },
      totalPros: 0,
      pendingPros: 0,
      totalReviews: 0,
      visibleReviews: 0,
      thisMonthRevenue: 0,
      totalRevenue: 0,
      revenue: { today: 0, last7d: 0, last30d: 0, thisMonth: 0, total: 0 },
      profiles: {
        proViews: 0,
        businessViews: 0,
        totalViews: 0,
        avgRating: 0,
        avgResponseRate: 0,
        proStatus: { approved: 0, pending: 0, draft: 0, rejected: 0, suspended: 0 },
        businessTotal: 0,
        businessStatus: { approved: 0, pending: 0, draft: 0, rejected: 0 },
      },
      engagement: {
        chatRooms: 0,
        chatRooms7d: 0,
        messages: 0,
        messages7d: 0,
        notifications: 0,
        unreadNotifications: 0,
        sentPushNotifications: 0,
        activePushTokens: 0,
        pushSubscriptions: 0,
      },
      funnel: {
        profileViews: 0,
        matchRequests: 0,
        deliveries: 0,
        viewedDeliveries: 0,
        repliedDeliveries: 0,
        chatRooms: 0,
        quotations: 0,
        paidQuotations: 0,
        payments: 0,
        completedPayments: 0,
        reviews: 0,
      },
      rates: {
        chatCtr: 0,
        deliveryViewRate: 0,
        deliveryReplyRate: 0,
        quotationPaidRate: 0,
        paymentSuccessRate: 0,
        reviewWriteRate: 0,
        pushSendRate: 0,
      },
      matchRequests: { total: 0, open: 0, matched: 0, cancelled: 0, expired: 0 },
      quotations: { total: 0, pending: 0, accepted: 0, paid: 0, cancelled: 0, refunded: 0, expired: 0 },
      payments: { total: 0, pending: 0, completed: 0, failed: 0, refunded: 0, escrowed: 0, settled: 0, completedAmount: 0, refundedAmount: 0 },
      settlements: { ...zeroStatus, pendingAmount: 0, settledAmount: 0 },
      dailySeries,
      topLists: { viewedPros: [], revenuePros: [] },
      degraded: true,
    };
  }

  @Post('transfer-pro-profile')
  async transferProProfile(
    @Body('sourceEmail') sourceEmail: string,
    @Body('targetEmail') targetEmail: string,
  ) {
    return this.adminService.transferProProfile(sourceEmail, targetEmail);
  }

  @Get('pros')
  async getPros(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('status') status?: string,
    @Query('search') search?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('quickMatch') quickMatch?: string,
  ) {
    return this.adminService.getPros({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      status,
      search,
      startDate,
      endDate,
      quickMatch: quickMatch === '1' || quickMatch === 'true',
    });
  }

  @Get('pros/:id')
  async getProDetail(@Param('id') id: string) {
    return this.adminService.getProDetail(id);
  }

  @Patch('pros/:id')
  async updatePro(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updatePro(id, body);
  }

  @Patch('pros/:id/full')
  async fullUpdatePro(@Param('id') id: string, @Body() body: any) {
    return this.adminService.fullUpdatePro(id, body);
  }

  @Patch('pros/:id/approve')
  async approvePro(@Param('id') id: string) {
    return this.adminService.approvePro(id);
  }

  @Patch('pros/:id/reject')
  async rejectPro(@Param('id') id: string, @Body('reason') reason?: string) {
    return this.adminService.rejectPro(id, reason);
  }

  @Patch('pros/:id/toggle-logo')
  async toggleLogo(@Param('id') id: string) {
    return this.adminService.togglePartnersLogo(id);
  }

  @Patch('pros/:id/featured')
  async toggleFeatured(@Param('id') id: string) {
    return this.adminService.toggleFeatured(id);
  }

  // 퀵매칭 노출(지정 사회자) 스위치(261005) — body { designated: boolean, gender?: 'male' | 'female' } → { id, quickMatchDesignated, quickMatchGender, quickMatchCount, quickMatchEditable }
  @Patch('pros/:id/quick-match')
  async setQuickMatch(@Req() req: any, @Param('id') id: string, @Body() body: { designated?: unknown; on?: unknown; gender?: unknown }) {
    const actor = actorFrom(req);
    return this.adminService.setProQuickMatch(id, body ?? {}, {
      updatedBy: actor.id,
      audit: (db, before, after) =>
        this.audit.log(
          actor,
          {
            action: 'pro.quick_match',
            targetType: 'pro_profile',
            targetId: id,
            before: { quickMatchDesignated: !!before, quickMatchGender: before?.gender ?? null },
            after: { quickMatchDesignated: !!after, quickMatchGender: after?.gender ?? null },
          },
          db,
        ),
    });
  }

  @Get('stats')
  async getStats() {
    try {
      return await this.adminService.getStats();
    } catch (error) {
      const message = error instanceof Error ? error.message : String(error);
      this.logger.error(`Admin stats failed: ${message}`);
      return this.getFallbackStats();
    }
  }

  @Get('users')
  async getUsers(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('search') search?: string,
    @Query('role') role?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.adminService.getUsers({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      search,
      role,
      startDate,
      endDate,
    });
  }

  @Patch('users/:id/role')
  async updateUserRole(@Param('id') id: string, @Body('role') role: string) {
    return this.adminService.updateUserRole(id, role);
  }

  @Delete('users/:id')
  async deleteUser(@Param('id') id: string) {
    return this.adminService.deleteUser(id);
  }

  @Get('users/diagnose')
  async findUsersByEmail(@Query('email') email?: string) {
    return this.adminService.findUsersByEmail(email || '');
  }

  @Patch('users/:id/archive')
  async archiveUser(@Param('id') id: string) {
    return this.adminService.archiveUser(id);
  }

  @Get('users/:id')
  async getUserDetail(@Param('id') id: string) {
    return this.adminService.getUserDetail(id);
  }

  @Patch('users/:id')
  async updateUser(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateUser(id, body);
  }

  @Get('referral-event')
  async getReferralEventParticipants(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('search') search?: string,
    @Query('status') status?: string,
  ) {
    return this.adminService.getReferralEventParticipants({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      search,
      status,
    });
  }

  @Patch('referral-event/claims/:id')
  async updateReferralEventClaim(
    @Param('id') id: string,
    @Body() body: { status?: string; adminNote?: string },
  ) {
    return this.adminService.updateReferralEventClaim(id, body);
  }

  @Post('cleanup-empty-profiles')
  async cleanupEmptyProfiles() {
    return this.adminService.cleanupEmptyProProfiles();
  }

  /** 구 /auth/kakao/mobile 쉼이 만든 합성 이메일 유저(kakao_{id}@kakao.freetiful.com) 목록 + 매칭되는 native 계정 정보 */
  @Get('legacy-kakao-pairs')
  async listLegacyKakaoPairs() {
    return this.adminService.listLegacyKakaoPairs();
  }

  /** 모든 레거시 카카오 합성 계정 → 매칭되는 native 계정으로 일괄 합병 (채팅/결제/견적 이관) */
  @Post('legacy-kakao-pairs/merge-all')
  async mergeAllLegacyKakaoPairs() {
    return this.adminService.mergeAllLegacyKakaoPairs();
  }

  @Get('bookings')
  async getBookings(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('status') status?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.adminService.getBookings({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      status,
      startDate,
      endDate,
    });
  }

  @Get('payments')
  async getPayments(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('status') status?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    // 돋보기(고객·사회자 이름·연락처·행사·주문번호) · 정렬 paid_desc|paid_asc|event_asc|event_desc (261026)
    @Query('search') search?: string,
    @Query('sort') sort?: string,
  ) {
    return this.adminService.getPayments({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      status,
      startDate,
      endDate,
      search,
      sort,
    });
  }

  @Get('reviews')
  async getReviews(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.adminService.getReviews({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      startDate,
      endDate,
    });
  }

  @Post('reviews')
  async createReview(@Body() body: any) {
    return this.adminService.createReview(body);
  }

  @Delete('reviews/:id')
  async deleteReview(@Param('id') id: string) {
    return this.adminService.deleteReview(id);
  }

  @Patch('reviews/:id')
  async updateReview(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateReview(id, body);
  }

  @Patch('quotations/:id')
  async updateQuotation(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateQuotation(id, body);
  }

  @Delete('quotations/:id')
  async deleteQuotation(@Param('id') id: string) {
    return this.adminService.deleteQuotation(id);
  }

  @Patch('payments/:id')
  async updatePayment(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updatePayment(id, body);
  }

  @Delete('payments/:id')
  async deletePayment(@Param('id') id: string) {
    return this.adminService.deletePayment(id);
  }

  @Patch('match-requests/:id')
  async updateMatchRequest(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateMatchRequest(id, body);
  }

  @Delete('match-requests/:id')
  async deleteMatchRequest(@Param('id') id: string) {
    return this.adminService.deleteMatchRequest(id);
  }

  @Patch('match-deliveries/:id')
  async updateMatchDelivery(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateMatchDelivery(id, body);
  }

  @Delete('match-deliveries/:id')
  async deleteMatchDelivery(@Param('id') id: string) {
    return this.adminService.deleteMatchDelivery(id);
  }

  @Patch('notifications/:id')
  async updateNotification(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateNotification(id, body);
  }

  @Delete('notifications/:id')
  async deleteNotification(@Param('id') id: string) {
    return this.adminService.deleteNotification(id);
  }

  @Delete('chat-rooms/:id')
  async deleteChatRoom(@Param('id') id: string) {
    return this.adminService.deleteChatRoom(id);
  }

  @Delete('messages/:id')
  async deleteMessage(@Param('id') id: string) {
    return this.adminService.deleteMessage(id);
  }

  // ─── 웨딩 파트너 업체 (BusinessProfile) 관리 ─────────────────────────────
  @Get('businesses')
  async getBusinesses(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('search') search?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
  ) {
    return this.adminService.getBusinesses({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      search,
      startDate,
      endDate,
    });
  }

  @Get('businesses/:id')
  async getBusinessDetail(@Param('id') id: string) {
    return this.adminService.getBusinessDetail(id);
  }

  @Post('businesses')
  async createBusiness(@Body() body: any) {
    return this.adminService.createBusiness(body);
  }

  @Patch('businesses/:id')
  async updateBusiness(@Param('id') id: string, @Body() body: any) {
    return this.adminService.updateBusiness(id, body);
  }

  @Delete('businesses/:id')
  async deleteBusiness(@Param('id') id: string) {
    return this.adminService.deleteBusiness(id);
  }

  @Post('businesses/:id/images')
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async uploadBusinessImage(
    @Param('id') id: string,
    @UploadedFile() file: Express.Multer.File,
  ) {
    return this.adminService.uploadBusinessImage(id, file);
  }

  // 리치텍스트 에디터(상세페이지 HTML) 인라인 이미지 업로드
  @Post('editor-images')
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async uploadEditorImage(@UploadedFile() file: Express.Multer.File) {
    return this.adminService.uploadEditorImage(file);
  }

  // 사회자 소개영상 업로드 (어드민 수정 화면용) — 원본 저장, /uploads/:id 반환
  @Post('upload/video')
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 100 * 1024 * 1024 } }))
  async uploadVideo(@UploadedFile() file: Express.Multer.File) {
    return this.adminService.uploadVideo(file);
  }

  @Delete('businesses/:id/images/:imageId')
  async deleteBusinessImage(
    @Param('id') id: string,
    @Param('imageId') imageId: string,
  ) {
    return this.adminService.deleteBusinessImage(id, imageId);
  }

  @Patch('businesses/:id/images/reorder')
  async reorderBusinessImages(
    @Param('id') id: string,
    @Body('ids') ids: string[],
  ) {
    return this.adminService.reorderBusinessImages(id, ids || []);
  }

  @Get('business-categories')
  async getBusinessCategories() {
    return this.adminService.getBusinessCategories();
  }

  // 채팅 매칭 현황 (사회자↔유저 연결/채팅 + 매칭률)
  @Get('chat-connections')
  async getChatConnections(
    @Query('page') page?: string,
    @Query('limit') limit?: string,
    @Query('search') search?: string,
    @Query('status') status?: string,
    @Query('startDate') startDate?: string,
    @Query('endDate') endDate?: string,
    @Query('matchRequestId') matchRequestId?: string,
  ) {
    return this.adminService.getChatConnections({
      page: page ? Number(page) : 1,
      limit: limit ? Number(limit) : 20,
      search,
      status,
      matchRequestId,
      startDate,
      endDate,
    });
  }

  // 홈 '지출 · 수입' 줄 — 지난달 1일~오늘 날마다 수입(결제 완료)·지출(정산 지급+환불)
  @Get('money-summary')
  async getMoneySummary() {
    return this.adminService.getMoneySummary();
  }

  @Get('revenue-breakdown')
  getRevenueBreakdown(@Query('from') from: string, @Query('to') to: string) {
    return this.adminService.getRevenueBreakdown(from, to);
  }

  // 사회자별 응답시간 분석 (상단 그래프)
  @Get('chat-response-stats')
  async getChatResponseStats(@Query('limit') limit?: string) {
    return this.adminService.getChatResponseStats(limit ? Number(limit) : 15);
  }

  // 특정 연결(방)의 대화 내역 (셀 클릭 → 채팅 히스토리)
  @Get('chat-connections/:roomId/messages')
  async getChatRoomMessages(@Param('roomId') roomId: string) {
    return this.adminService.getChatRoomMessages(roomId);
  }

  // 사회자 랭킹 (드래그앤드롭 수동 정렬)
  @Get('pro-ranking')
  async getProRanking() {
    return this.adminService.getProRanking();
  }

  @Patch('pro-ranking')
  async saveProRanking(@Body('orderedIds') orderedIds: string[]) {
    return this.adminService.saveProRanking(orderedIds || []);
  }
}
