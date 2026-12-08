import { Module } from '@nestjs/common';
import { OfficeChatController } from './office-chat.controller';
import { OfficeChatCron } from './office-chat.cron';

/**
 * 사내 채팅·캘린더(원라인 이식, 261208). 표 = Postgres 스키마 office(prisma/office/0001_office_chat.sql — Prisma 밖) · raw SQL(pg 전용 풀).
 * 파일 올리기(PUT /office-chat/upload)의 원본 바이트 파서는 main.ts 에서 json 파서보다 먼저 건다(파일 mime 이 application/json 이어도 원본 그대로).
 */
@Module({
  controllers: [OfficeChatController],
  providers: [OfficeChatCron],
})
export class OfficeChatModule {}
