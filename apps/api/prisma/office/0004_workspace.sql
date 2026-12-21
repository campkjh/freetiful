-- 사내 워크스페이스(261221 사장 — 업무용 구글 드라이브 ↔ 사내 채팅 · 이사진별 시트를 앱에서 보고 고치기 · 캘린더에 시트 날짜 저절로).
-- 구글 쪽 = 업무용 계정의 Apps Script 웹 앱('다리') — 서버(workspace-server.ts)만 부른다. 비밀값은 이 표에만(화면엔 CTO·루트 설정 화면만).
-- 다시 돌려도 되게(if not exists · 제약은 지우고 다시).

create table if not exists office.office_ws_settings (
  id            smallint primary key default 1,
  bridge_url    text,
  bridge_secret text not null,
  bridge_email  text,
  checked_at    timestamptz,
  last_error    text,
  updated_by    uuid,
  updated_at    timestamptz not null default now(),
  constraint office_ws_settings_one check (id = 1),
  constraint office_ws_settings_url check (bridge_url is null or bridge_url ~ '^https://script\.google\.com/')
);

-- 이사 직함 ↔ 드라이브 폴더·시트(폴더면 안의 구글 시트 전부)
create table if not exists office.office_ws_sources (
  id         uuid primary key default gen_random_uuid(),
  exec_role  text not null,
  kind       text not null,
  drive_id   text not null,
  title      text not null default '',
  url        text not null default '',
  added_by   uuid,
  created_at timestamptz not null default now(),
  deleted_at timestamptz,
  constraint office_ws_sources_kind check (kind in ('folder', 'sheet')),
  constraint office_ws_sources_len  check (char_length(exec_role) between 1 and 20 and char_length(drive_id) between 10 and 200)
);
create unique index if not exists uq_office_ws_sources on office.office_ws_sources (exec_role, drive_id) where deleted_at is null;

-- 직함별로 찾은 구글 시트(폴더를 풀어 낸 결과)
create table if not exists office.office_ws_files (
  exec_role        text not null,
  file_id          text not null,
  source_id        uuid,
  title            text not null default '',
  url              text not null default '',
  folder           text,
  drive_updated_at timestamptz,
  seen_at          timestamptz not null default now(),
  primary key (exec_role, file_id)
);
create index if not exists idx_office_ws_files_file on office.office_ws_files (file_id);

-- 시트 내용 보관(다리에서 읽은 그대로 — 표시 값·날짜·수식 칸)
create table if not exists office.office_ws_cache (
  file_id          text primary key,
  title            text,
  url              text,
  drive_updated_at timestamptz,
  fetched_at       timestamptz,
  synced_at        timestamptz,
  data             jsonb,
  error            text
);

-- 캘린더 = 시트 날짜 줄이 저절로(source 'sheet')
alter table office.office_calendar_events
  add column if not exists ws_key     text,
  add column if not exists ws_file_id text,
  add column if not exists ws_sheet   text,
  add column if not exists ws_row     integer,
  add column if not exists ws_role    text;

alter table office.office_calendar_events drop constraint if exists office_calendar_events_source;
alter table office.office_calendar_events add constraint office_calendar_events_source check (source in ('ai', 'rule', 'manual', 'sheet'));

create unique index if not exists uq_office_calendar_events_ws_key on office.office_calendar_events (ws_key) where ws_key is not null and deleted_at is null;
create index if not exists idx_office_calendar_events_ws_file on office.office_calendar_events (ws_file_id) where ws_file_id is not null and deleted_at is null;

comment on table office.office_ws_settings is '사내 워크스페이스 구글 다리(Apps Script 웹 앱) 설정 — 한 줄(261221)';
comment on table office.office_ws_sources  is '사내 워크스페이스 — 이사 직함별 드라이브 폴더·시트(261221)';
comment on table office.office_ws_files    is '사내 워크스페이스 — 직함별로 찾은 구글 시트(폴더 풀이 결과, 261221)';
comment on table office.office_ws_cache    is '사내 워크스페이스 — 시트 내용 보관(다리에서 읽은 표시 값, 261221)';
