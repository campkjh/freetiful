-- 플래너 판매 제휴(261214 조앤힐컨설팅부터) — 코드 배포 전에 운영에 적용. 다시 돌려도 안전(IF NOT EXISTS · 외래키는 표 안에)
CREATE TABLE IF NOT EXISTS "sales_partners" (
  "id" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "commissionRate" INTEGER NOT NULL DEFAULT 30,
  "products" JSONB NOT NULL,
  "accessToken" TEXT NOT NULL,
  "isActive" BOOLEAN NOT NULL DEFAULT true,
  "memo" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "sales_partners_pkey" PRIMARY KEY ("id")
);

CREATE TABLE IF NOT EXISTS "sales_planners" (
  "id" TEXT NOT NULL,
  "partnerId" TEXT NOT NULL,
  "name" TEXT NOT NULL,
  "phone" TEXT,
  "accessToken" TEXT NOT NULL,
  "isActive" BOOLEAN NOT NULL DEFAULT true,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "sales_planners_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "sales_planners_partnerId_fkey" FOREIGN KEY ("partnerId") REFERENCES "sales_partners"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE TABLE IF NOT EXISTS "sales_orders" (
  "id" TEXT NOT NULL,
  "code" TEXT NOT NULL,
  "partnerId" TEXT NOT NULL,
  "plannerId" TEXT NOT NULL,
  "productName" TEXT NOT NULL,
  "amount" INTEGER NOT NULL,
  "commissionRate" INTEGER NOT NULL,
  "customerName" TEXT NOT NULL,
  "customerPhone" TEXT,
  "weddingDate" DATE,
  "weddingTime" TEXT,
  "venue" TEXT,
  "memo" TEXT,
  "status" TEXT NOT NULL DEFAULT 'sent',
  "payMethod" TEXT,
  "tossOrderId" TEXT,
  "tossPaymentKey" TEXT,
  "paidAt" TIMESTAMP(3),
  "refundAmount" INTEGER NOT NULL DEFAULT 0,
  "refundedAt" TIMESTAMP(3),
  "refundReason" TEXT,
  "assignStatus" TEXT NOT NULL DEFAULT 'waiting',
  "assignedProProfileId" TEXT,
  "assignedProName" TEXT,
  "assignedAt" TIMESTAMP(3),
  "adminNote" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL,
  CONSTRAINT "sales_orders_pkey" PRIMARY KEY ("id"),
  CONSTRAINT "sales_orders_partnerId_fkey" FOREIGN KEY ("partnerId") REFERENCES "sales_partners"("id") ON DELETE RESTRICT ON UPDATE CASCADE,
  CONSTRAINT "sales_orders_plannerId_fkey" FOREIGN KEY ("plannerId") REFERENCES "sales_planners"("id") ON DELETE RESTRICT ON UPDATE CASCADE
);

CREATE UNIQUE INDEX IF NOT EXISTS "sales_partners_accessToken_key" ON "sales_partners"("accessToken");
CREATE UNIQUE INDEX IF NOT EXISTS "sales_planners_accessToken_key" ON "sales_planners"("accessToken");
CREATE INDEX IF NOT EXISTS "sales_planners_partnerId_idx" ON "sales_planners"("partnerId");
CREATE UNIQUE INDEX IF NOT EXISTS "sales_orders_code_key" ON "sales_orders"("code");
CREATE UNIQUE INDEX IF NOT EXISTS "sales_orders_tossOrderId_key" ON "sales_orders"("tossOrderId");
CREATE UNIQUE INDEX IF NOT EXISTS "sales_orders_tossPaymentKey_key" ON "sales_orders"("tossPaymentKey");
CREATE INDEX IF NOT EXISTS "sales_orders_partnerId_status_idx" ON "sales_orders"("partnerId", "status");
CREATE INDEX IF NOT EXISTS "sales_orders_plannerId_createdAt_idx" ON "sales_orders"("plannerId", "createdAt");
CREATE INDEX IF NOT EXISTS "sales_orders_paidAt_idx" ON "sales_orders"("paidAt");
