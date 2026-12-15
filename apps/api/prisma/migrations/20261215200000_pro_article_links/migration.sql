-- 사회자 언론 기사 링크(261215) — 카드 값까지 JSON 배열로. 더하기만(옛 코드와 함께 돌아도 안전)
ALTER TABLE "pro_profiles" ADD COLUMN IF NOT EXISTS "articleLinks" JSONB NOT NULL DEFAULT '[]';
