import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { PrismaModule } from '../prisma/prisma.module';
import { AdminGuard } from '../common/guards/admin.guard';
import { SalesAdminController, SalesPublicController } from './sales.controller';
import { SalesService } from './sales.service';

/** 플래너 판매 제휴(261214 조앤힐컨설팅부터). PaymentModule 이 가져다 토스 웹훅을 넘긴다. JwtModule · ConfigModule = AdminGuard 용 */
@Module({
  imports: [PrismaModule, ConfigModule, JwtModule.register({})],
  controllers: [SalesPublicController, SalesAdminController],
  providers: [SalesService, AdminGuard],
  exports: [SalesService],
})
export class SalesModule {}
