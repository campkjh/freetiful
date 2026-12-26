import {
  Controller,
  Get,
  Post,
  Patch,
  Put,
  Delete,
  Body,
  Param,
  Query,
  Request,
  UseGuards,
  UseInterceptors,
  UploadedFile,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import { ApiTags, ApiBearerAuth, ApiOperation } from '@nestjs/swagger';
import { CommunityService } from './community.service';
import { PrismaService } from '../prisma/prisma.service';
import { canOpenAdmin } from '../common/admin-access';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard';
import { OptionalJwtAuthGuard } from '../common/guards/optional-jwt-auth.guard';

@ApiTags('community')
@Controller('community')
export class CommunityController {
  constructor(private readonly community: CommunityService, private readonly prisma: PrismaService) {}

  /** 남의 글까지 다루는 건 어드민에 들어올 수 있는 로그인만(common/admin-access.ts) */
  private isAdmin(req: any): Promise<boolean> {
    return canOpenAdmin(this.prisma, req.user.id, req.user.loginVia);
  }

  // ── 카테고리 ──
  @Get('groups')
  @ApiOperation({ summary: '커뮤니티 카테고리(그룹/태그) 목록' })
  listGroups() {
    return this.community.listGroups();
  }

  @Get('tags')
  @ApiOperation({ summary: '태그 목록(그룹별)' })
  listTags(@Query('groupId') groupId?: string) {
    return this.community.listTags(groupId);
  }

  // ── 피드 ──
  @Get('posts')
  @UseGuards(OptionalJwtAuthGuard)
  @ApiOperation({ summary: '피드 목록' })
  listPosts(
    @Request() req: any,
    @Query('groupId') groupId?: string,
    @Query('tagId') tagId?: string,
    @Query('q') q?: string,
    @Query('popular') popular?: string,
    @Query('sort') sort?: string,
  ) {
    return this.community.listPosts({ groupId, tagId, q, popular, sort, viewerId: req.user?.id });
  }

  @Post('posts')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '글 작성' })
  createPost(@Request() req: any, @Body() body: any) {
    return this.community.createPost(req.user.id, body);
  }

  @Get('posts/:id')
  @UseGuards(OptionalJwtAuthGuard)
  @ApiOperation({ summary: '글 상세 + 댓글' })
  getPost(
    @Param('id') id: string,
    @Request() req: any,
    @Query('sort') sort?: string,
    @Query('track') track?: string,
  ) {
    return this.community.getPost(id, { viewerId: req.user?.id, sort, track: track === '1' });
  }

  @Patch('posts/:id')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '글 수정' })
  async updatePost(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.updatePost(id, req.user.id, await this.isAdmin(req), body);
  }

  @Delete('posts/:id')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '글 삭제' })
  async deletePost(@Param('id') id: string, @Request() req: any) {
    return this.community.deletePost(id, req.user.id, await this.isAdmin(req));
  }

  // ── 댓글 ──
  @Get('posts/:id/comments')
  @UseGuards(OptionalJwtAuthGuard)
  @ApiOperation({ summary: '댓글 목록' })
  async listComments(@Param('id') id: string, @Request() req: any, @Query('sort') sort?: string) {
    const { comments } = await this.community.getPost(id, {
      viewerId: req.user?.id,
      sort,
      track: false,
    });
    return { comments, currentUserId: req.user?.id || null };
  }

  @Post('posts/:id/comments')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '댓글 작성' })
  createComment(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.createComment(id, req.user.id, body);
  }

  // ── 리액션/투표/퀴즈/핀 ──
  @Post('posts/:id/like')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '글 리액션(6종)' })
  reactPost(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.reactPost(id, req.user.id, body?.type);
  }

  @Post('posts/:id/vote')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '투표' })
  vote(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.votePoll(id, req.user.id, body?.optionId);
  }

  @Post('posts/:id/quiz')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'OX 퀴즈 응답' })
  quiz(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.answerQuiz(id, req.user.id, body?.questionId, !!body?.answer);
  }

  @Post('posts/:id/pin')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '댓글 고정' })
  async pin(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.pinComment(id, req.user.id, await this.isAdmin(req), body?.commentId ?? null);
  }

  @Patch('comments/:id')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '댓글 수정' })
  async updateComment(@Param('id') id: string, @Request() req: any, @Body() body: any) {
    return this.community.updateComment(id, req.user.id, await this.isAdmin(req), body?.content);
  }

  @Delete('comments/:id')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '댓글 삭제' })
  async deleteComment(@Param('id') id: string, @Request() req: any) {
    return this.community.deleteComment(id, req.user.id, await this.isAdmin(req));
  }

  @Post('comments/:id/like')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '댓글 좋아요 토글' })
  likeComment(@Param('id') id: string, @Request() req: any) {
    return this.community.likeComment(id, req.user.id);
  }

  // ── 신고/차단 ──
  @Post('reports')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '신고' })
  report(@Request() req: any, @Body() body: any) {
    return this.community.createReport(req.user.id, body);
  }

  @Get('blocks')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '차단 목록' })
  listBlocks(@Request() req: any) {
    return this.community.listBlocks(req.user.id);
  }

  @Post('blocks')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '차단 토글' })
  toggleBlock(@Request() req: any, @Body() body: any) {
    return this.community.toggleBlock(req.user.id, body?.userId);
  }

  // ── 팔로우 ──
  @Post('follows')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '팔로우 토글' })
  toggleFollow(@Request() req: any, @Body() body: any) {
    return this.community.toggleFollow(req.user.id, body?.userId);
  }

  // ── 내 웨딩숲 닉네임(260928) — 허용된 계정만 직접 정한다, 나머지는 '꾸밈말 동물' 랜덤 ──
  @Get('me/nickname')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 웨딩숲 닉네임(보이는 이름·직접 정한 이름·정할 수 있는지)' })
  myNickname(@Request() req: any) {
    return this.community.getMyNickname(req.user.id);
  }

  @Put('me/nickname')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '내 웨딩숲 닉네임 정하기(허용 계정만, 계정당 하나)' })
  setMyNickname(@Request() req: any, @Body() body: any) {
    return this.community.setMyNickname(req.user.id, body);
  }

  @Post('me/nickname/suggest')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'AI 닉네임 추천 6개(꾸밈말+동물, 그 동물 사진) — 허용 계정만' })
  suggestMyNicknames(@Request() req: any) {
    return this.community.suggestMyNicknames(req.user.id);
  }

  // ── 운영진 에디터 이름·사진 바꾸기(261001) — 허용 계정만, 앞의 '프리티풀' 고정 · 바꿔도 예전 글은 그때 이름 ──
  @Put('editors/:id')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '운영진 에디터 이름·사진 바꾸기(허용 계정만)' })
  renameEditor(@Request() req: any, @Param('id') id: string, @Body() body: any) {
    return this.community.renameEditor(req.user.id, id, body);
  }

  @Get('me/comments')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '내가 댓글 단 글 목록' })
  myComments(@Request() req: any) {
    return this.community.myComments(req.user.id);
  }

  // ── 글쓰기 보조: AI 카테고리·태그 추천 / 이미지 업로드 ──
  @Post('suggest')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: '본문으로 소분류·태그 추천(AI, 실패 시 규칙)' })
  suggest(@Body() body: any) {
    return this.community.suggestMeta(String(body?.content || ''), body?.groupId || null);
  }

  @Post('uploads')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @UseInterceptors(FileInterceptor('file', { limits: { fileSize: 10 * 1024 * 1024 } }))
  @ApiOperation({ summary: '커뮤니티 이미지 업로드' })
  upload(@UploadedFile() file: any) {
    return this.community.uploadImage(file);
  }

  // ── 기타 ──
  @Get('latest')
  @ApiOperation({ summary: '최신 글 시각(새 글 배지용)' })
  latest() {
    return this.community.latest();
  }

  @Get('quiz-quota')
  @UseGuards(JwtAuthGuard)
  @ApiBearerAuth()
  @ApiOperation({ summary: 'OX 퀴즈 작성 가능 수' })
  quizQuota(@Request() req: any) {
    return this.community.quizQuota(req.user.id);
  }
}
