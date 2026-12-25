import { Module } from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { AdminGuard } from '../common/guards/admin.guard';
import { PrismaModule } from '../prisma/prisma.module';
import { TmController } from './tm.controller';
import { TmService } from './tm.service';

/** TM 상담 연결(261226) — 자료는 TM 서비스(Supabase)에만 있다. Prisma · Jwt · Config 는 AdminGuard 용 */
@Module({
  imports: [PrismaModule, ConfigModule, JwtModule.register({})],
  controllers: [TmController],
  providers: [TmService, AdminGuard],
})
export class TmModule {}
