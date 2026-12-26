import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { ThrottlerModule } from '@nestjs/throttler';
import { ScheduleModule } from '@nestjs/schedule';
import { PrismaModule } from './prisma/prisma.module';
import { ImageModule } from './image/image.module';
import { AuthModule } from './auth/auth.module';
import { UsersModule } from './users/users.module';
import { ProModule } from './pro/pro.module';
import { BusinessModule } from './business/business.module';
import { DiscoveryModule } from './discovery/discovery.module';
import { MatchModule } from './match/match.module';
import { ChatModule } from './chat/chat.module';
import { QuotationModule } from './quotation/quotation.module';
import { PaymentModule } from './payment/payment.module';
import { ReviewModule } from './review/review.module';
import { NotificationModule } from './notification/notification.module';
import { PushModule } from './push/push.module';
import { AdminModule } from './admin/admin.module';
import { RefDataModule } from './ref-data/ref-data.module';
import { PlanTemplateModule } from './plan-template/plan-template.module';
import { BannerModule } from './banner/banner.module';
import { AiModule } from './ai/ai.module';
import { AnnouncementModule } from './announcement/announcement.module';
import { FaqModule } from './faq/faq.module';
import { SettlementModule } from './settlement/settlement.module';
import { BusinessInquiryModule } from './business-inquiry/business-inquiry.module';
import { PolicyModule } from './policy/policy.module';
import { AutoReplyModule } from './auto-reply/auto-reply.module';
import { LandingModule } from './landing/landing.module';
import { CommunityModule } from './community/community.module';
import { GameModule } from './game/game.module';
import { ReceptionModule } from './reception/reception.module';
import { WelcomeMissionModule } from './mission/welcome-mission.module';
import { SalesModule } from './sales/sales.module';
import { PayLinkModule } from './pay-link/pay-link.module';
import { TmModule } from './tm/tm.module';
import { OfficeChatModule } from './office-chat/office-chat.module';
import { HealthController } from './health.controller';

@Module({
  imports: [
    ConfigModule.forRoot({ isGlobal: true }),
    ThrottlerModule.forRoot([{ ttl: 60000, limit: 100 }]),
    ScheduleModule.forRoot(),
    PrismaModule,
    ImageModule,
    AuthModule,
    UsersModule,
    ProModule,
    BusinessModule,
    DiscoveryModule,
    MatchModule,
    ChatModule,
    QuotationModule,
    PaymentModule,
    ReviewModule,
    NotificationModule,
    PushModule,
    AdminModule,
    RefDataModule,
    PlanTemplateModule,
    BannerModule,
    AiModule,
    AnnouncementModule,
    FaqModule,
    SettlementModule,
    BusinessInquiryModule,
    PolicyModule,
    AutoReplyModule,
    LandingModule,
    CommunityModule,
    GameModule, // 웨딩런 미니게임(261011)
    ReceptionModule, // 송년회 /reception 이벤트·설문(261108)
    WelcomeMissionModule, // 신규가입 5,000원 미션 /mission(261110)
    PayLinkModule, // 결제 링크 /pay/link · 어드민 /admin/payments/links(261226)
    SalesModule, // 플래너 판매 제휴 /planner · /pay · /partner · 어드민 /admin/planner-sales(261214 조앤힐컨설팅)
    TmModule, // TM 상담 — 따로 떠 있는 TM 서비스를 어드민에서 /admin/tm(261226)
    OfficeChatModule, // 사내 채팅·캘린더 /office-chat(원라인 이식, 261208)
  ],
  controllers: [HealthController],
})
export class AppModule {}
