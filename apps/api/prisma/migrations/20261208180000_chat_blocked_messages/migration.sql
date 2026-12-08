-- 채팅 연락처·외부 유도로 막힌 글(261208) — 코드 배포 전에 운영에 적용
CREATE TABLE IF NOT EXISTS "chat_blocked_messages" (
  "id" TEXT PRIMARY KEY,
  "roomId" TEXT NOT NULL,
  "senderId" TEXT NOT NULL,
  "kind" TEXT NOT NULL,
  "content" TEXT NOT NULL,
  "createdAt" TIMESTAMP(3) NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS "chat_blocked_messages_senderId_createdAt_idx"
  ON "chat_blocked_messages" ("senderId", "createdAt");
CREATE INDEX IF NOT EXISTS "chat_blocked_messages_createdAt_idx"
  ON "chat_blocked_messages" ("createdAt");
