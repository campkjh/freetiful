import {
  Controller,
  Get,
  Put,
  Post,
  Body,
  Param,
  UseGuards,
  Req,
  UseInterceptors,
  UploadedFile,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiBearerAuth } from '@nestjs/swagger';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { UsersService } from './users.service';
import { AccountMergeService } from './account-merge.service';
import { PrismaService } from '../prisma/prisma.service';
import { canOpenAdmin } from '../common/admin-access';
import { Request } from 'express';

@ApiTags('users')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UsersController {
  constructor(
    private readonly usersService: UsersService,
    private readonly accountMerge: AccountMergeService,
    private readonly prisma: PrismaService,
  ) {}

  /* 같은 번호로 쓰던 비회원 계정 합치기(261207) — ① 이 기기에 저장된 비회원 토큰 ② 카카오 알림톡 인증번호 */
  @Post('me/merge-guest/check')
  mergeGuestCheck(@Req() req: Request, @Body() body: { guestToken?: string }) {
    return this.accountMerge.checkByToken((req.user as any).id, body?.guestToken);
  }

  @Post('me/merge-guest')
  mergeGuest(@Req() req: Request, @Body() body: { guestToken?: string }) {
    return this.accountMerge.mergeByToken((req.user as any).id, body?.guestToken);
  }

  @Post('me/merge-guest/phone')
  mergeGuestPhone(@Req() req: Request, @Body() body: { phone?: string }) {
    return this.accountMerge.phoneCandidate((req.user as any).id, body?.phone);
  }

  @Post('me/merge-guest/phone/send')
  mergeGuestPhoneSend(@Req() req: Request, @Body() body: { phone?: string }) {
    return this.accountMerge.sendPhoneCode((req.user as any).id, body?.phone);
  }

  @Post('me/merge-guest/phone/verify')
  mergeGuestPhoneVerify(@Req() req: Request, @Body() body: { phone?: string; code?: string }) {
    return this.accountMerge.verifyPhoneCode((req.user as any).id, body?.phone, body?.code);
  }

  /* 내 이용 상태(261208) — 거래 정지면 앱이 정지 안내 팝업을 띄운다 · 막힌 채팅 글 횟수(경고) */
  @Get('me/standing')
  async getStanding(@Req() req: Request) {
    return this.usersService.getStanding((req.user as any).id);
  }

  /* 경고 팝업 '확인했어요'(261208) — 본인 확인 기록, 그 뒤로는 안 뜬다 */
  @Post('me/standing/ack-warning')
  async ackWarning(@Req() req: Request) {
    return this.usersService.ackWarning((req.user as any).id);
  }

  @Get('profile')
  async getProfile(@Req() req: Request) {
    const me = req.user as any;
    const [profile, adminAccess] = await Promise.all([this.usersService.getProfile(me.id), canOpenAdmin(this.prisma, me.id, me.loginVia)]);
    return profile && { ...profile, adminAccess };
  }

  @Put('profile')
  async updateProfile(
    @Req() req: Request,
    @Body() body: { name?: string; phone?: string; profileImageUrl?: string; profileImageDataUrl?: string },
  ) {
    const userId = (req.user as any).id;
    return this.usersService.updateProfile(userId, body);
  }

  @Post('profile/image')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  async uploadProfileImage(
    @Req() req: Request,
    @UploadedFile() file: Express.Multer.File,
  ) {
    const userId = (req.user as any).id;
    return this.usersService.uploadProfileImage(userId, file);
  }

  @Get('notification-settings')
  async getNotificationSettings(@Req() req: Request) {
    const userId = (req.user as any).id;
    return this.usersService.getNotificationSettings(userId);
  }

  @Put('notification-settings')
  async updateNotificationSettings(
    @Req() req: Request,
    @Body() body: Record<string, boolean>,
  ) {
    const userId = (req.user as any).id;
    return this.usersService.updateNotificationSettings(userId, body);
  }

  @Post('delete-account')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  async deleteAccount(@Req() req: Request) {
    const userId = (req.user as any).id;
    return this.usersService.deleteAccount(userId);
  }

  @Get('referral-event')
  async getReferralEventStatus(@Req() req: Request) {
    const userId = (req.user as any).id;
    return this.usersService.getReferralEventStatus(userId);
  }

  @Post('referral-event/code')
  async applyReferralEventCode(
    @Req() req: Request,
    @Body() body: { code?: string },
  ) {
    const userId = (req.user as any).id;
    return this.usersService.applyReferralEventCode(userId, body.code || '');
  }

  @Post('referral-event/rewards/:step/claim')
  async claimReferralEventReward(
    @Req() req: Request,
    @Param('step') step: string,
  ) {
    const userId = (req.user as any).id;
    return this.usersService.claimReferralEventReward(userId, Number(step));
  }

  @Post('referral-event/claim')
  async submitReferralEventClaim(
    @Req() req: Request,
    @Body() body: { bankName?: string; accountHolder?: string; accountNumber?: string },
  ) {
    const userId = (req.user as any).id;
    return this.usersService.submitReferralEventClaim(userId, body);
  }
}
