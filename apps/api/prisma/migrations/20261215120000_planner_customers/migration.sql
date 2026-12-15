-- 플래너 고객 관리(CRM, 261215 사장 '고객 CRM도 되게끔') — 코드 배포 전에 운영에 적용. 다시 돌려도 안전
CREATE TABLE IF NOT EXISTS "sales_customers" (
    "id" TEXT NOT NULL,
    "plannerId" TEXT NOT NULL,
    "name" TEXT NOT NULL,
    "phone" TEXT,
    "weddingDate" DATE,
    "weddingTime" TEXT,
    "venue" TEXT,
    "memo" TEXT,
    "stage" TEXT NOT NULL DEFAULT 'lead',
    "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
    "updatedAt" TIMESTAMP(3) NOT NULL,
    CONSTRAINT "sales_customers_pkey" PRIMARY KEY ("id")
);
CREATE INDEX IF NOT EXISTS "sales_customers_plannerId_updatedAt_idx" ON "sales_customers"("plannerId", "updatedAt");
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'sales_customers_plannerId_fkey') THEN ALTER TABLE "sales_customers" ADD CONSTRAINT "sales_customers_plannerId_fkey" FOREIGN KEY ("plannerId") REFERENCES "sales_planners"("id") ON DELETE CASCADE ON UPDATE CASCADE; END IF; END $$;
ALTER TABLE "sales_orders" ADD COLUMN IF NOT EXISTS "customerId" TEXT;
CREATE INDEX IF NOT EXISTS "sales_orders_customerId_idx" ON "sales_orders"("customerId");
DO $$ BEGIN IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'sales_orders_customerId_fkey') THEN ALTER TABLE "sales_orders" ADD CONSTRAINT "sales_orders_customerId_fkey" FOREIGN KEY ("customerId") REFERENCES "sales_customers"("id") ON DELETE SET NULL ON UPDATE CASCADE; END IF; END $$;
-- 이미 쓴 견적서 → 고객(플래너별 같은 휴대폰, 없으면 이름+예식일로 묶음)
WITH src AS (
  SELECT DISTINCT ON ("plannerId", k) "plannerId", k, "customerName", "customerPhone", "weddingDate", "weddingTime", "venue", "createdAt"
  FROM (SELECT *, COALESCE("customerPhone", "customerName" || '|' || COALESCE("weddingDate"::text, '')) AS k FROM "sales_orders" WHERE "customerId" IS NULL) x
  ORDER BY "plannerId", k, "createdAt" DESC
), ins AS (
  INSERT INTO "sales_customers" ("id", "plannerId", "name", "phone", "weddingDate", "weddingTime", "venue", "stage", "createdAt", "updatedAt")
  SELECT gen_random_uuid()::text, "plannerId", "customerName", "customerPhone", "weddingDate", "weddingTime", "venue", 'lead', "createdAt", now() FROM src
  RETURNING "id", "plannerId", "phone", "name", "weddingDate"
)
UPDATE "sales_orders" o SET "customerId" = ins."id" FROM ins
WHERE o."customerId" IS NULL AND o."plannerId" = ins."plannerId"
  AND COALESCE(o."customerPhone", o."customerName" || '|' || COALESCE(o."weddingDate"::text, '')) = COALESCE(ins."phone", ins."name" || '|' || COALESCE(ins."weddingDate"::text, ''));
