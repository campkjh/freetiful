-- 결제 링크(261226) — 어드민이 만들어 보내는 결제 페이지. 켜질 때마다 실행해도 되는 더하기만
CREATE TABLE IF NOT EXISTS "pay_links" (
  "id" TEXT PRIMARY KEY,
  "code" TEXT NOT NULL,
  "kind" TEXT NOT NULL,
  "title" TEXT NOT NULL,
  "amount" INTEGER NOT NULL,
  "detail" TEXT,
  "single" BOOLEAN NOT NULL DEFAULT true,
  "expiresOn" DATE,
  "closedAt" TIMESTAMP(3),
  "claimId" TEXT,
  "createdById" TEXT NOT NULL,
  "createdByName" TEXT NOT NULL,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE UNIQUE INDEX IF NOT EXISTS "pay_links_code_key" ON "pay_links" ("code");
CREATE INDEX IF NOT EXISTS "pay_links_createdAt_idx" ON "pay_links" ("createdAt");

CREATE TABLE IF NOT EXISTS "pay_link_payments" (
  "id" TEXT PRIMARY KEY,
  "linkId" TEXT NOT NULL REFERENCES "pay_links" ("id") ON DELETE RESTRICT,
  "orderId" TEXT NOT NULL,
  "paymentKey" TEXT,
  "amount" INTEGER NOT NULL,
  "payerName" TEXT NOT NULL,
  "payerPhone" TEXT NOT NULL,
  "status" TEXT NOT NULL DEFAULT 'started',
  "method" TEXT,
  "receiptUrl" TEXT,
  "vaBank" TEXT,
  "vaNumber" TEXT,
  "vaDue" TIMESTAMP(3),
  "paidAt" TIMESTAMP(3),
  "refundAmount" INTEGER NOT NULL DEFAULT 0,
  "refundedAt" TIMESTAMP(3),
  "refundReason" TEXT,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updatedAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);
CREATE UNIQUE INDEX IF NOT EXISTS "pay_link_payments_orderId_key" ON "pay_link_payments" ("orderId");
CREATE UNIQUE INDEX IF NOT EXISTS "pay_link_payments_paymentKey_key" ON "pay_link_payments" ("paymentKey");
CREATE INDEX IF NOT EXISTS "pay_link_payments_linkId_status_idx" ON "pay_link_payments" ("linkId", "status");
CREATE INDEX IF NOT EXISTS "pay_link_payments_paidAt_idx" ON "pay_link_payments" ("paidAt");
-- 공개 API(PostgREST)로는 못 보게 — 이름 · 번호가 들어 있다
ALTER TABLE "pay_links" ENABLE ROW LEVEL SECURITY;
ALTER TABLE "pay_link_payments" ENABLE ROW LEVEL SECURITY;
