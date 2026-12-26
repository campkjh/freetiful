import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { PaymentController } from './payment.controller';
import { PaymentService } from './payment.service';
import { PrismaModule } from '../prisma/prisma.module';
import { NotificationModule } from '../notification/notification.module';
import { ChatModule } from '../chat/chat.module';
import { SalesModule } from '../sales/sales.module';
import { PayLinkModule } from '../pay-link/pay-link.module';

@Module({
  imports: [PrismaModule, ConfigModule, NotificationModule, ChatModule, SalesModule, PayLinkModule],
  controllers: [PaymentController],
  providers: [PaymentService],
  exports: [PaymentService],
})
export class PaymentModule {}
