-- 워크스페이스 새 업로드 알림(261221 사장 "새로운 게 업로드되면 사내 채팅방에 누가 올렸는지 나오게 · 바로가기로 이동").
--  · uploads_seen_at = 업무용 드라이브에서 '여기까지 새 파일을 봤다' 시각(workspace-notify.ts) — 처음(null)엔 지금으로만 적고 옛 파일은 알리지 않는다.
--  · 다시 돌려도 되게(if not exists).
alter table office.office_ws_settings add column if not exists uploads_seen_at timestamptz;
