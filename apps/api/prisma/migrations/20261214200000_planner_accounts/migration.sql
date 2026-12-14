-- 플래너 계정·빌지(261214 사장 '플래너가 빌지 작성해서 우리한테 넘기는거로') — 코드 배포 전에 운영에 적용. 다시 돌려도 안전
ALTER TYPE "UserRole" ADD VALUE IF NOT EXISTS 'planner';
ALTER TABLE "sales_partners" ADD COLUMN IF NOT EXISTS "depositGuide" TEXT;
ALTER TABLE "sales_planners" ADD COLUMN IF NOT EXISTS "userId" TEXT;
ALTER TABLE "sales_orders" ADD COLUMN IF NOT EXISTS "detail" TEXT;
ALTER TABLE "sales_orders" ADD COLUMN IF NOT EXISTS "depositorName" TEXT;
CREATE UNIQUE INDEX IF NOT EXISTS "sales_planners_userId_key" ON "sales_planners"("userId");
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'sales_planners_userId_fkey') THEN ALTER TABLE "sales_planners" ADD CONSTRAINT "sales_planners_userId_fkey" FOREIGN KEY ("userId") REFERENCES "users"("id") ON DELETE SET NULL ON UPDATE CASCADE; END IF; END $$;
