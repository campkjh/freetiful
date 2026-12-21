-- 워크스페이스 사진·영상 폴더(261221 사장 "이미지나 영상 같은 거 폴더도 워크스페이스에 등록하고 볼 수 있게").
--  · office_ws_sources.kind 에 'media' — 드라이브 폴더를 사진첩으로 연결(안의 사진·영상을 앱에서 본다 · 시트 찾기·캘린더와는 따로).
--  · 같은 폴더를 한 직함에 '시트 폴더'와 '사진첩'으로 함께 넣을 수 있게 — 고유 색인에 kind 를 넣는다.
--  · 다시 돌려도 되게(제약은 지우고 다시 · 색인은 if (not) exists).
--  · 운영 적용 순서(돌아가는 옛 서버가 안 깨지게): ① 이 파일의 제약 + 새 색인 → ② 새 서버 배포 → ③ 맨 아래 옛 색인 지우기.

alter table office.office_ws_sources drop constraint if exists office_ws_sources_kind;
alter table office.office_ws_sources add constraint office_ws_sources_kind check (kind in ('folder', 'sheet', 'media'));

create unique index if not exists uq_office_ws_sources_kind on office.office_ws_sources (exec_role, kind, drive_id) where deleted_at is null;

-- ③ 새 서버(on conflict (exec_role, kind, drive_id)) 배포 뒤
drop index if exists office.uq_office_ws_sources;
