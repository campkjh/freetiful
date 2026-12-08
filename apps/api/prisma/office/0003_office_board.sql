-- 사내 채팅 서랍 '노션' 탭 = 회사 판(261208 사장 지시) — 원라인 QA 보드 자리.
--  · 방 대화를 AI 가 읽어 '누가 무엇을 해야 하는지' 할 일로 뽑는다 → 이사별(CEO·COO·CTO·CMO·CPO·CFO·본부장) 요청 / 진행중 / 완료 목록.
--  · 회사 현황 · 타임라인 · 이사진 히스토리(지금까지 해 온 일)를 방마다 한 줄(briefs)에 둔다.
--  · 카톡 단톡방 기록(2025-03 ~ 2026-12, 15,445글)을 넣고 처음 분석한 결과가 source = 'import'.

create table if not exists office.office_board_todos (
  id            uuid primary key default gen_random_uuid(),
  room_id       uuid not null references office.office_chat_rooms(id),
  exec_role     text,
  assignee      text not null default '',
  assignee_id   uuid,
  title         text not null,
  detail        text not null default '',
  status        text not null default 'requested',
  area          text,
  requested_by  text,
  first_date    date,
  last_date     date,
  evidence      jsonb not null default '[]'::jsonb,
  source        text not null default 'ai',
  created_by    uuid,
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  done_at       timestamptz,
  deleted_at    timestamptz,
  constraint office_board_todos_status check (status in ('requested', 'in_progress', 'done', 'dropped')),
  constraint office_board_todos_source check (source in ('ai', 'user', 'import')),
  constraint office_board_todos_title_len check (char_length(title) between 1 and 200),
  constraint office_board_todos_detail_len check (char_length(detail) <= 2000),
  constraint office_board_todos_role_len check (exec_role is null or char_length(exec_role) between 1 and 20),
  constraint office_board_todos_evidence check (jsonb_typeof(evidence) = 'array')
);
create index if not exists idx_office_board_todos_room on office.office_board_todos (room_id, status, last_date desc) where deleted_at is null;
comment on table office.office_board_todos is '사내 판 할 일(이사별 요청·진행중·완료) — AI 가 방 대화에서 뽑거나 사람이 넣는다(261208)';

create table if not exists office.office_board_briefs (
  room_id          uuid primary key references office.office_chat_rooms(id),
  overview         jsonb not null default '{}'::jsonb,
  timeline         jsonb not null default '[]'::jsonb,
  people           jsonb not null default '[]'::jsonb,
  analyzed_until   timestamptz,
  analyzed_at      timestamptz,
  analyzing_since  timestamptz,
  model            text,
  updated_at       timestamptz not null default now(),
  constraint office_board_briefs_timeline check (jsonb_typeof(timeline) = 'array'),
  constraint office_board_briefs_people check (jsonb_typeof(people) = 'array'),
  constraint office_board_briefs_overview check (jsonb_typeof(overview) = 'object')
);
comment on table office.office_board_briefs is '사내 판 방별 요약 — 회사 현황(overview) · 타임라인 · 이사진 히스토리(people) · AI 가 어디까지 읽었나(analyzed_until)';
