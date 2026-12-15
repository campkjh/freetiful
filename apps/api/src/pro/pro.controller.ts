import {
  Controller,
  Get,
  Post,
  Put,
  Delete,
  Body,
  Param,
  Query,
  UseGuards,
  UseInterceptors,
  UploadedFile,
  Req,
} from '@nestjs/common';
import { AuthGuard } from '@nestjs/passport';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiBearerAuth, ApiOperation, ApiConsumes } from '@nestjs/swagger';
import { ProService } from './pro.service';
import { UpdateProProfileDto, UpdateProVisibilityDto } from './dto/pro.dto';

@ApiTags('pro')
@Controller('pro')
export class ProController {
  constructor(private readonly proService: ProService) {}

  // ─── My Profile ──────────────────────────────────────────────────────────

  @Get('profile')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 프로 프로필 조회 (images/services/faqs/categories 포함)' })
  getMyProfile(@Req() req) {
    return this.proService.getProfile(req.user.id);
  }

  @Put('profile')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 프로 프로필 업데이트 (없으면 draft 생성)' })
  updateMyProfile(@Req() req, @Body() dto: UpdateProProfileDto) {
    return this.proService.updateProfile(req.user.id, dto);
  }

  @Put('profile/visibility')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 프로 프로필 공개/숨김 설정' })
  updateMyProfileVisibility(@Req() req, @Body() dto: UpdateProVisibilityDto) {
    return this.proService.updateProfileVisibility(req.user.id, dto);
  }

  @Post('profile')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 프로 프로필 생성 (draft)' })
  createMyProfile(@Req() req) {
    return this.proService.createProfile(req.user.id);
  }

  @Get('profile-handover/candidates')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '기존 프로필 인수 후보 목록' })
  getProfileHandoverCandidates(
    @Req() req,
    @Query('search') search?: string,
    @Query('limit') limit?: string,
  ) {
    return this.proService.getProfileHandoverCandidates(req.user.id, search, Number(limit) || 30);
  }

  @Post('profile-handover/:proProfileId/claim')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '기존 프로필을 현재 계정으로 인수' })
  claimProfileHandover(@Req() req, @Param('proProfileId') proProfileId: string) {
    return this.proService.claimProfileHandover(req.user.id, proProfileId);
  }

  // ─── Registration ────────────────────────────────────────────────────────

  @Post('register')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '파트너 신청 제출 — proProfile 생성/업데이트 후 status=pending' })
  submitRegistration(
    @Req() req,
    @Body()
    body: {
      name?: string;
      phone?: string;
      gender?: string;
      shortIntro?: string;
      mainExperience?: string;
      careerYears?: number;
      awards?: string;
      youtubeUrl?: string;
      detailHtml?: string;
      photos?: string[];
      mainPhotoIndex?: number;
      services?: { title: string; description?: string; basePrice?: number }[];
      faqs?: { question: string; answer: string }[];
      languages?: string[];
      category?: string;
      regions?: string[];
      tags?: string[];
      isProfileHidden?: boolean;
      articleLinks?: string[];
    },
  ) {
    return this.proService.submitRegistration(req.user.id, body);
  }

  // ─── 언론 기사 링크 미리보기(261215) ─────────────────────────────────────

  @Post('article-preview')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '기사 링크 카드 미리보기(그림·제목·설명 — 카톡 링크 카드처럼)' })
  articlePreview(@Req() req, @Body() body: { url?: string }) {
    return this.proService.articlePreview(req.user.id, body?.url);
  }

  // ─── 소개영상 직접 업로드 ────────────────────────────────────────────────

  @Post('profile/video')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '소개영상 직접 업로드 (원본 저장, 비율 유지)' })
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 100 * 1024 * 1024 } }))
  uploadIntroVideo(@Req() req, @UploadedFile() file: Express.Multer.File) {
    return this.proService.uploadIntroVideo(req.user.id, file);
  }

  // ─── Profile Images ──────────────────────────────────────────────────────

  @Post('profile/images')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '프로필 이미지 업로드 (WebP 변환 + 얼굴 인식)' })
  @ApiConsumes('multipart/form-data')
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  uploadImage(
    @Req() req,
    @UploadedFile() file: Express.Multer.File,
    @Body('brightness') brightness?: string,
    @Body('contrast') contrast?: string,
    @Body('saturation') saturation?: string,
    @Body('sharpen') sharpen?: string,
    @Body('cropX') cropX?: string,
    @Body('cropY') cropY?: string,
    @Body('cropWidth') cropWidth?: string,
    @Body('cropHeight') cropHeight?: string,
  ) {
    return this.proService.uploadImage(req.user.id, file, {
      brightness: brightness ? parseFloat(brightness) : undefined,
      contrast: contrast ? parseFloat(contrast) : undefined,
      saturation: saturation ? parseFloat(saturation) : undefined,
      sharpen: sharpen === 'true',
      cropX: cropX ? parseFloat(cropX) : undefined,
      cropY: cropY ? parseFloat(cropY) : undefined,
      cropWidth: cropWidth ? parseFloat(cropWidth) : undefined,
      cropHeight: cropHeight ? parseFloat(cropHeight) : undefined,
    });
  }

  @Get('profile/images')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '프로필 이미지 목록 조회' })
  getImages(@Req() req) {
    return this.proService.getImages(req.user.id);
  }

  @Delete('profile/images/:id')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '프로필 이미지 삭제' })
  deleteImage(@Req() req, @Param('id') id: string) {
    return this.proService.deleteImage(req.user.id, id);
  }

  @Put('profile/images/reorder')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '프로필 이미지 순서 변경' })
  reorderImages(@Req() req, @Body() body: { ids: string[]; primaryId?: string }) {
    return this.proService.reorderImages(req.user.id, body.ids || [], body.primaryId);
  }

  @Put('profile/images/:id/adjust')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '프로필 이미지 보정 (밝기/대비/채도/자르기)' })
  adjustImage(
    @Req() req,
    @Param('id') id: string,
    @Body() body: {
      brightness?: number;
      contrast?: number;
      saturation?: number;
      sharpen?: boolean;
      cropX?: number;
      cropY?: number;
      cropWidth?: number;
      cropHeight?: number;
    },
  ) {
    return this.proService.adjustImage(req.user.id, id, body);
  }

  // ─── Revenue ──────────────────────────────────────────────────────────────

  @Get('revenue')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '사회자 수익 현황' })
  getRevenue(@Req() req) {
    return this.proService.getRevenue(req.user.id);
  }

  @Get('settlements')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '사회자 월별 정산 내역' })
  getSettlements(@Req() req) {
    return this.proService.getSettlements(req.user.id);
  }

  // ─── Analytics ────────────────────────────────────────────────────────────

  @Get('analytics')
  @UseGuards(AuthGuard('jwt'))
  @ApiBearerAuth()
  @ApiOperation({ summary: '사회자 대시보드 주간 통계 (조회수/문의/전환율)' })
  getAnalytics(@Req() req) {
    return this.proService.getAnalytics(req.user.id);
  }

  // ─── Profile View Increment ───────────────────────────────────────────────

  @Post(':proProfileId/view')
  @ApiOperation({ summary: '프로필 조회 카운트 증가' })
  incrementView(@Param('proProfileId') proProfileId: string) {
    return this.proService.incrementProfileView(proProfileId);
  }

}
