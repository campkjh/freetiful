import { Module } from '@nestjs/common';
import { JwtModule } from '@nestjs/jwt';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { PrismaModule } from '../prisma/prisma.module';
import { DiscoveryModule } from '../discovery/discovery.module';
import { NotificationModule } from '../notification/notification.module';
import { ImageModule } from '../image/image.module';
import { ChatModule } from '../chat/chat.module';
import { BizTalkModule } from '../biztalk/biztalk.module';
import { UsersController } from './users.controller';
import { UsersService } from './users.service';
import { AccountMergeService } from './account-merge.service';

@Module({
  imports: [
    PrismaModule, DiscoveryModule, NotificationModule, ImageModule, ChatModule, BizTalkModule,
    // 계정 합치기 — 기기에 저장된 비회원 토큰 서명 확인(match.module 과 같은 비밀키)
    JwtModule.registerAsync({
      imports: [ConfigModule],
      inject: [ConfigService],
      useFactory: (config: ConfigService) => ({ secret: config.get('JWT_SECRET') }),
    }),
  ],
  controllers: [UsersController],
  providers: [UsersService, AccountMergeService],
  exports: [UsersService],
})
export class UsersModule {}
