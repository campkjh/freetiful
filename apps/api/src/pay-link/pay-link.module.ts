import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { AdminGuard } from '../common/guards/admin.guard';
import { NotificationModule } from '../notification/notification.module';
import { PrismaModule } from '../prisma/prisma.module';
import { PayLinkAdminController, PayLinkPublicController } from './pay-link.controller';
import { PayLinkService } from './pay-link.service';

/** 결제 링크(261226). PaymentModule 이 가져다 토스 웹훅을 넘긴다. JwtModule · ConfigModule = AdminGuard 용 */
@Module({
  imports: [PrismaModule, ConfigModule, NotificationModule, JwtModule.register({})],
  controllers: [PayLinkPublicController, PayLinkAdminController],
  providers: [PayLinkService, AdminGuard],
  exports: [PayLinkService],
})
export class PayLinkModule {}
