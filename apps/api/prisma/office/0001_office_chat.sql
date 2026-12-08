-- 0001 · 프리티풀 **사내 채팅 + 캘린더** — 원라인솔루션 사내 채팅 서버 이식(261208)
--
-- 무엇: 원라인 마이그레이션 00368 · 00369 · 00370 · 00371 · 00372 · 00387 · 00390 (+ 00289 의 dev_inbox_items 표 하나)을 순서대로 한 파일로.
--   표는 전부 **전용 스키마 office** 에 둔다 — Prisma(datasource = public)는 이 스키마를 모른다 → prisma db push(--accept-data-loss)가 보지도 지우지도 않는다.
--   코드 = apps/api/src/office-chat(raw SQL · pg 전용 풀). Supabase 전용 몫(RLS · anon/authenticated 회수 · 저장소 버킷)은 뺐다(Railway Postgres · 서버만 접속).
--   바뀐 이름: public.office_* → office.office_* · public.platform_master_accounts → office.office_members(새 표) · public.dev_inbox_items → office.dev_inbox_items.
--   더한 표: office.office_members(사내 계정 = public.users.id) · office.office_files(파일 바이트 — 원라인 Supabase 비공개 버킷 office-chat 자리).
--   씨앗: 기본 방 '프리티풀 사내'(원라인과 같은 고정 id …c1) · 최고 관리자(root) = users.email 'campkjh@nate.com' 계정.
--
-- 영업 중 안전: 새 스키마 · 새 표 · 색인뿐 — 기존 public 표의 행·칸·잠금 0(public.users 는 씨앗에서 읽기만).
-- 재실행 무해: if not exists · on conflict do nothing · 제약은 있는지 보고 더한다.
-- 되돌리기(데이터 생긴 뒤엔 하지 말 것): 사내 채팅 코드를 뺀 버전 배포 → drop schema office cascade;
begin;
set local lock_timeout = '3s';
set local statement_timeout = '60s';

create schema if not exists office;

-- ── 사내 계정 (원라인 platform_master_accounts 자리) ─────────────────────────────
-- id = public.users.id(text 지만 uuid 꼴) · login_id = 이메일 · 없으면 전화번호 숫자 · 없으면 id(화면엔 전화번호를 가려 낸다)
-- staff_perms = jsonb 객체 { chat?: boolean, calendar?: boolean } — false 인 것만 막는다(null = 전부) · is_root = 늘 전부 + 사내 계정 관리(staff_*)
create table if not exists office.office_members (
  id          uuid primary key,
  login_id    text not null,
  nickname    text,
  is_root     boolean not null default false,
  is_active   boolean not null default true,
  deleted_at  timestamptz,
  staff_perms jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint office_members_login_len check (char_length(login_id) between 1 and 200),
  constraint office_members_perms check (staff_perms is null or jsonb_typeof(staff_perms) = 'object')
);
comment on table office.office_members is '프리티풀 사내 계정 (원라인 platform_master_accounts 자리). id = public.users.id. 사내 채팅·캘린더는 살아 있는 행만.';

-- ── 파일 (원라인 Supabase 비공개 버킷 office-chat 자리) ─────────────────────────────
-- path = office/<YYYY-MM>/<uuid>/<ascii 이름> · mime = 올릴 때 적힌 Content-Type(줄 때 inline 안전 꼴만 그대로) · 읽기·올리기 = HMAC 서명 짧은 주소로만
create table if not exists office.office_files (
  path       text primary key,
  mime       text not null,
  size       int not null,
  data       bytea not null,
  created_at timestamptz not null default now(),
  constraint office_files_size check (size >= 0 and size <= 52428800)
);
-- 사진·동영상은 거의 압축이 안 된다 — 압축 없이 TOAST 에 두어 substring(Range 요청)이 앞에서부터 풀지 않고 그 조각만 읽게
alter table office.office_files alter column data set storage external;
comment on table office.office_files is '사내 채팅 첨부 파일 바이트 (원라인 저장소 버킷 자리). 서명 주소 /api/v1/office-chat/file · upload 로만.';

-- ── 00368 사내 채팅 + 캘린더 ──────────────────────────────────────────────────
create table if not exists office.office_chat_rooms (
  id         uuid primary key default gen_random_uuid(),
  name       text not null,
  created_at timestamptz not null default now(),
  constraint office_chat_rooms_name_len check (char_length(name) between 1 and 60)
);
insert into office.office_chat_rooms (id, name) values ('00000000-0000-0000-0000-0000000000c1', '프리티풀 사내')
  on conflict (id) do nothing;

create table if not exists office.office_chat_messages (
  id              uuid primary key default gen_random_uuid(),
  room_id         uuid not null references office.office_chat_rooms(id),
  sender_id       uuid not null,
  sender_login    text not null,
  sender_name     text not null default '',
  body            text not null default '',
  category        text not null default 'free',
  category_source text not null default 'default',
  attachment      jsonb,
  image_summary   text,
  ai_status       text not null default 'pending',
  ai_error        text,
  client_id       text,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  deleted_at      timestamptz,
  constraint office_chat_messages_category check (category in ('bug', 'feature', 'notice', 'free', 'meeting', 'account')),
  constraint office_chat_messages_cat_src  check (category_source in ('user', 'ai', 'rule', 'default')),
  constraint office_chat_messages_ai       check (ai_status in ('pending', 'done', 'failed', 'skipped')),
  constraint office_chat_messages_body_len check (char_length(body) <= 4000),
  constraint office_chat_messages_not_empty check (char_length(body) > 0 or attachment is not null)
);
create index if not exists idx_office_chat_messages_room_time on office.office_chat_messages (room_id, created_at desc) where deleted_at is null;
create index if not exists idx_office_chat_messages_category  on office.office_chat_messages (category, created_at desc) where deleted_at is null;
create unique index if not exists uq_office_chat_messages_client on office.office_chat_messages (sender_id, client_id) where client_id is not null;

create table if not exists office.office_chat_credentials (
  id            uuid primary key default gen_random_uuid(),
  dedupe_key    text not null,
  folder        text not null default '기타 계정',
  folder_source text not null default 'rule',
  login         text not null,
  secret        text not null,
  url           text,
  note          text,
  message_ids   uuid[] not null default '{}',
  first_seen    timestamptz not null default now(),
  last_seen     timestamptz not null default now(),
  deleted_at    timestamptz,
  constraint office_chat_credentials_src check (folder_source in ('ai', 'rule', 'user')),
  constraint office_chat_credentials_len check (char_length(login) <= 200 and char_length(secret) <= 200 and char_length(folder) <= 60)
);
create unique index if not exists uq_office_chat_credentials_key on office.office_chat_credentials (dedupe_key);

create table if not exists office.office_chat_issues (
  id                 uuid primary key default gen_random_uuid(),
  message_id         uuid not null references office.office_chat_messages(id),
  category           text not null,
  title              text not null,
  explanation        text not null default '',
  features           jsonb not null default '[]'::jsonb,
  prompt             text not null default '',
  ai                 boolean not null default false,
  status             text not null default 'new',
  dev_inbox_item_id  uuid,
  submitted_by       uuid,
  submitted_by_login text,
  submitted_at       timestamptz,
  created_at         timestamptz not null default now(),
  updated_at         timestamptz not null default now(),
  constraint office_chat_issues_status check (status in ('new', 'submitted', 'dismissed')),
  constraint office_chat_issues_len    check (char_length(title) between 1 and 200 and char_length(prompt) <= 30000)
);
create unique index if not exists uq_office_chat_issues_message on office.office_chat_issues (message_id);
create index if not exists idx_office_chat_issues_created on office.office_chat_issues (created_at desc);

create table if not exists office.office_calendar_events (
  id                uuid primary key default gen_random_uuid(),
  title             text not null,
  note              text,
  kind              text not null default 'manual',
  start_date        date not null,
  end_date          date not null,
  start_time        text,
  approximate       boolean not null default false,
  source            text not null default 'manual',
  source_message_id uuid references office.office_chat_messages(id),
  created_by        uuid,
  created_by_login  text,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  deleted_at        timestamptz,
  constraint office_calendar_events_kind   check (kind in ('meeting', 'eta', 'manual')),
  constraint office_calendar_events_source check (source in ('ai', 'rule', 'manual')),
  constraint office_calendar_events_range  check (end_date >= start_date and end_date - start_date <= 366),
  constraint office_calendar_events_time   check (start_time is null or start_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'),
  constraint office_calendar_events_len    check (char_length(title) between 1 and 120 and char_length(coalesce(note, '')) <= 2000)
);
create index if not exists idx_office_calendar_events_range on office.office_calendar_events (start_date, end_date) where deleted_at is null;
create index if not exists idx_office_calendar_events_msg   on office.office_calendar_events (source_message_id) where source_message_id is not null;

comment on table office.office_chat_messages    is '사내 채팅 글 (원라인 00368). 사내 계정만 — 서버 라우트(/api/v1/office-chat) 전용.';
comment on table office.office_chat_credentials is '사내 채팅 계정정보 묶음 (00368). 같은 로그인+비번은 한 행(dedupe_key). 비번은 화면에서 가리고 reveal 로만.';
comment on table office.office_chat_issues      is '사내 채팅 버그·추가개발 AI 설명 카드 (00368).';
comment on table office.office_calendar_events  is '사내 캘린더 (00368). AI/규칙이 글에서 뽑은 일정 + 손으로 만든 일정. 날짜 KST.';

-- ── 00369 카톡형 2단계 ─────────────────────────────────────────────────────────
alter table office.office_chat_messages add column if not exists reply_to_id  uuid;
alter table office.office_chat_messages add column if not exists reactions    jsonb not null default '{}'::jsonb;
alter table office.office_chat_messages add column if not exists mentions     text[] not null default '{}';
alter table office.office_chat_messages add column if not exists scheduled_at timestamptz;

create index if not exists idx_office_chat_messages_room_eff
  on office.office_chat_messages (room_id, (coalesce(scheduled_at, created_at)) desc) where deleted_at is null;
create index if not exists idx_office_chat_messages_scheduled
  on office.office_chat_messages (sender_id, scheduled_at) where scheduled_at is not null and deleted_at is null;
create index if not exists idx_office_chat_messages_room_eff_all
  on office.office_chat_messages (room_id, (coalesce(scheduled_at, created_at)));
create index if not exists idx_office_chat_messages_room_updated
  on office.office_chat_messages (room_id, updated_at);
create index if not exists idx_office_chat_messages_room_sched
  on office.office_chat_messages (room_id, scheduled_at) where scheduled_at is not null;

alter table office.office_chat_rooms add column if not exists notice_message_id uuid;
alter table office.office_chat_rooms add column if not exists created_by        uuid;
alter table office.office_chat_rooms add column if not exists created_by_name   text;
alter table office.office_chat_rooms add column if not exists deleted_at        timestamptz;
alter table office.office_chat_rooms add column if not exists private_owner     uuid;
alter table office.office_chat_rooms add column if not exists updated_at        timestamptz not null default now();

create unique index if not exists uq_office_chat_rooms_private_owner on office.office_chat_rooms (private_owner) where private_owner is not null and deleted_at is null;

create table if not exists office.office_chat_reads (
  room_id      uuid not null references office.office_chat_rooms(id),
  member_id    uuid not null,
  last_read_at timestamptz not null default now(),
  primary key (room_id, member_id)
);

create table if not exists office.office_chat_member_prefs (
  room_id      uuid not null references office.office_chat_rooms(id),
  member_id    uuid not null,
  muted        boolean not null default false,
  favorite     boolean not null default false,
  input_locked boolean not null default false,
  wallpaper    text,
  bookmarks    uuid[] not null default '{}',
  left_at      timestamptz,
  updated_at   timestamptz not null default now(),
  primary key (room_id, member_id),
  constraint office_chat_member_prefs_wallpaper check (wallpaper is null or wallpaper ~ '^[a-z0-9-]{1,24}$'),
  constraint office_chat_member_prefs_bookmarks check (coalesce(array_length(bookmarks, 1), 0) <= 500)
);

comment on table office.office_chat_reads        is '사내 채팅 읽음 (00369). 방 × 계정 마지막 읽은 시각.';
comment on table office.office_chat_member_prefs is '사내 채팅 방별 내 설정 (00369). 알림 끔 · 즐겨찾기 · 입력창 잠금 · 배경 · 책갈피 · 나감.';

-- ── 00370 캘린더 할 일·반복·장소 ────────────────────────────────────────────────
alter table office.office_calendar_events
  add column if not exists item_type      text    not null default 'event',
  add column if not exists done           boolean not null default false,
  add column if not exists done_dates     jsonb   not null default '[]'::jsonb,
  add column if not exists end_time       text,
  add column if not exists location       text,
  add column if not exists attendees      jsonb   not null default '[]'::jsonb,
  add column if not exists remind_minutes integer,
  add column if not exists repeat         text    not null default 'none',
  add column if not exists category       text,
  add column if not exists color          text;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'office_calendar_events_item_type' and conrelid = 'office.office_calendar_events'::regclass) then
    alter table office.office_calendar_events add constraint office_calendar_events_item_type check (item_type in ('event', 'todo'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_calendar_events_end_time' and conrelid = 'office.office_calendar_events'::regclass) then
    alter table office.office_calendar_events add constraint office_calendar_events_end_time check (end_time is null or end_time ~ '^([01][0-9]|2[0-3]):[0-5][0-9]$');
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_calendar_events_repeat' and conrelid = 'office.office_calendar_events'::regclass) then
    alter table office.office_calendar_events add constraint office_calendar_events_repeat check (repeat in ('none', 'daily', 'weekly', 'monthly', 'yearly'));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_calendar_events_remind' and conrelid = 'office.office_calendar_events'::regclass) then
    alter table office.office_calendar_events add constraint office_calendar_events_remind check (remind_minutes is null or remind_minutes between 0 and 10080);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_calendar_events_extra_len' and conrelid = 'office.office_calendar_events'::regclass) then
    alter table office.office_calendar_events add constraint office_calendar_events_extra_len check (
      char_length(coalesce(location, '')) <= 200
      and char_length(coalesce(category, '')) <= 20
      and (color is null or color ~ '^#[0-9A-Fa-f]{6}$')
      and jsonb_typeof(attendees) = 'array' and jsonb_array_length(attendees) <= 50
      and jsonb_typeof(done_dates) = 'array' and jsonb_array_length(done_dates) <= 400
    );
  end if;
end $$;

create index if not exists idx_office_calendar_events_repeat on office.office_calendar_events (start_date) where deleted_at is null and repeat <> 'none';
create index if not exists idx_office_calendar_events_todo   on office.office_calendar_events (start_date) where deleted_at is null and item_type = 'todo' and done = false;

-- ── 00371 첨부 경로 색인(같은 파일 다시 보내기 검사) ─────────────────────────────
create index if not exists idx_office_chat_messages_att_path
  on office.office_chat_messages ((attachment->>'path')) where attachment is not null;

-- ── 00372 자동응답(프리티풀은 켜는 사람 없음 — canHandOff = false · 칸·표는 같은 꼴로) ──────
alter table office.office_chat_rooms add column if not exists auto_reply    boolean not null default false;
alter table office.office_chat_rooms add column if not exists auto_reply_by text;
alter table office.office_chat_rooms add column if not exists auto_reply_at timestamptz;

alter table office.office_chat_messages add column if not exists auto_reply boolean not null default false;

create table if not exists office.office_chat_bot_threads (
  id                uuid primary key default gen_random_uuid(),
  room_id           uuid not null references office.office_chat_rooms(id),
  kind              text not null,
  status            text not null default 'asking',
  title             text not null default '',
  area              text,
  detail            text,
  how               text,
  requester_id      uuid,
  requester_name    text,
  message_ids       uuid[] not null default '{}',
  dev_inbox_item_id uuid,
  todo_event_id     uuid,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint office_chat_bot_threads_kind   check (kind in ('bug', 'feature')),
  constraint office_chat_bot_threads_status check (status in ('asking', 'handed', 'todo', 'closed')),
  constraint office_chat_bot_threads_len    check (char_length(title) <= 200 and char_length(coalesce(area, '')) <= 400
    and char_length(coalesce(detail, '')) <= 2000 and char_length(coalesce(how, '')) <= 1000 and char_length(coalesce(requester_name, '')) <= 60
    and coalesce(array_length(message_ids, 1), 0) <= 60)
);
create index if not exists idx_office_chat_bot_threads_room on office.office_chat_bot_threads (room_id, updated_at desc);
create index if not exists idx_office_chat_bot_threads_dev  on office.office_chat_bot_threads (dev_inbox_item_id) where dev_inbox_item_id is not null;

-- ── 00387 QA 보드 ─────────────────────────────────────────────────────────────
create table if not exists office.office_qa_cards (
  id                   uuid primary key default gen_random_uuid(),
  title                text not null,
  kind                 text not null default 'bug',
  status               text not null default 'todo',
  feature              text not null default '',
  sub_feature          text not null default '',
  devices              jsonb not null default '[]'::jsonb,
  test_date            date,
  project              jsonb not null default '{}'::jsonb,
  steps                jsonb not null default '[]'::jsonb,
  photos               jsonb not null default '[]'::jsonb,
  requests             jsonb not null default '[]'::jsonb,
  recheck              jsonb not null default '{}'::jsonb,
  source               text not null default 'manual',
  office_chat_issue_id uuid,
  dev_inbox_item_id    uuid,
  dev_origin           text,
  dev_status_seen      text,
  status_by_login      text,
  status_at            timestamptz,
  handed_by            uuid,
  handed_by_login      text,
  handed_at            timestamptz,
  created_by           uuid,
  created_by_login     text,
  created_by_name      text not null default '',
  created_at           timestamptz not null default now(),
  updated_at           timestamptz not null default now(),
  deleted_at           timestamptz,
  constraint office_qa_cards_title_len check (char_length(title) between 1 and 200),
  constraint office_qa_cards_kind      check (kind in ('bug', 'feature')),
  constraint office_qa_cards_status    check (status in ('todo', 'redo', 'doing', 'done', 'hold')),
  constraint office_qa_cards_source    check (source in ('manual', 'issue', 'dev_inbox')),
  constraint office_qa_cards_origin    check (dev_origin is null or dev_origin in ('office', 'kakao')),
  constraint office_qa_cards_len       check (char_length(feature) <= 40 and char_length(sub_feature) <= 40),
  constraint office_qa_cards_json      check (jsonb_typeof(devices) = 'array' and jsonb_typeof(steps) = 'array' and jsonb_typeof(photos) = 'array'
                                              and jsonb_typeof(requests) = 'array' and jsonb_typeof(project) = 'object' and jsonb_typeof(recheck) = 'object'),
  constraint office_qa_cards_link      check ((source <> 'issue' or office_chat_issue_id is not null) and (source <> 'dev_inbox' or dev_inbox_item_id is not null))
);
create unique index if not exists uq_office_qa_cards_issue      on office.office_qa_cards (office_chat_issue_id) where office_chat_issue_id is not null;
create unique index if not exists uq_office_qa_cards_dev_source on office.office_qa_cards (dev_inbox_item_id) where source = 'dev_inbox';
create index if not exists idx_office_qa_cards_dev     on office.office_qa_cards (dev_inbox_item_id) where dev_inbox_item_id is not null;
create index if not exists idx_office_qa_cards_updated on office.office_qa_cards (updated_at desc) where deleted_at is null;

create table if not exists office.office_qa_comments (
  id           uuid primary key default gen_random_uuid(),
  card_id      uuid not null references office.office_qa_cards(id),
  author_id    uuid not null,
  author_login text not null,
  author_name  text not null default '',
  body         text not null,
  created_at   timestamptz not null default now(),
  deleted_at   timestamptz,
  constraint office_qa_comments_body_len check (char_length(body) between 1 and 1000)
);
create index if not exists idx_office_qa_comments_card on office.office_qa_comments (card_id, created_at) where deleted_at is null;

-- ── 00390 1:1 대화 ────────────────────────────────────────────────────────────
alter table office.office_chat_rooms add column if not exists dm_a uuid;
alter table office.office_chat_rooms add column if not exists dm_b uuid;

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'office_chat_rooms_dm_pair' and conrelid = 'office.office_chat_rooms'::regclass) then
    alter table office.office_chat_rooms add constraint office_chat_rooms_dm_pair check ((dm_a is null) = (dm_b is null));
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_chat_rooms_dm_order' and conrelid = 'office.office_chat_rooms'::regclass) then
    alter table office.office_chat_rooms add constraint office_chat_rooms_dm_order check (dm_a is null or dm_a < dm_b);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'office_chat_rooms_dm_private' and conrelid = 'office.office_chat_rooms'::regclass) then
    alter table office.office_chat_rooms add constraint office_chat_rooms_dm_private check (dm_a is null or private_owner = id);
  end if;
end $$;

create unique index if not exists uq_office_chat_rooms_dm on office.office_chat_rooms (dm_a, dm_b) where dm_a is not null and deleted_at is null;
create index if not exists idx_office_chat_rooms_dm_b on office.office_chat_rooms (dm_b) where dm_b is not null;

-- ── 00289 작업함(dev_inbox_items) — 사내 채팅 이슈 넘기기·QA 보드가 읽고 쓴다(프리티풀엔 러너가 없어 넘기기는 꺼져 있다) ──
create table if not exists office.dev_inbox_items (
  id                  uuid primary key default gen_random_uuid(),
  kind                text not null default 'other',
  title               text not null,
  summary             text not null default '',
  evidence            jsonb not null default '[]'::jsonb,
  relevance           jsonb not null default '{}'::jsonb,
  prompt              text not null default '',
  warnings            jsonb not null default '[]'::jsonb,
  needs_clarification boolean not null default false,
  status              text not null default 'new',
  room_id             text,
  room_name           text,
  run_id              uuid,
  model               text,
  dedupe_key          text,
  seen_at             timestamptz,
  submitted_by        uuid,
  submitted_by_login  text,
  submitted_at        timestamptz,
  edited_prompt       text,
  claimed_at          timestamptz,
  heartbeat_at        timestamptz,
  attempts            int not null default 0,
  finished_at         timestamptz,
  result_note         text,
  result_seen_at      timestamptz,
  dismissed_at        timestamptz,
  dismissed_by        uuid,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  constraint dev_inbox_items_kind   check (kind in ('bug', 'request', 'other')),
  constraint dev_inbox_items_status check (status in ('new', 'seen', 'submitted', 'in_progress', 'done', 'failed', 'dismissed')),
  constraint dev_inbox_items_title_len  check (char_length(title) between 1 and 200),
  constraint dev_inbox_items_prompt_len check (char_length(prompt) <= 30000 and char_length(coalesce(edited_prompt, '')) <= 30000),
  constraint dev_inbox_items_note_len   check (char_length(coalesce(result_note, '')) <= 8000)
);
create unique index if not exists uq_dev_inbox_items_one_in_progress on office.dev_inbox_items ((true)) where status = 'in_progress';
create unique index if not exists uq_dev_inbox_items_dedupe_open on office.dev_inbox_items (dedupe_key)
  where dedupe_key is not null and status in ('new', 'seen', 'submitted', 'in_progress');
create index if not exists idx_dev_inbox_items_created on office.dev_inbox_items (created_at desc);
create index if not exists idx_dev_inbox_items_status  on office.dev_inbox_items (status, submitted_at);

-- ── 씨앗: 최고 관리자(root) = campkjh@nate.com 계정 ───────────────────────────────
insert into office.office_members (id, login_id, nickname, is_root)
  select u.id::uuid, lower(btrim(u.email)), nullif(btrim(u.name), ''), true
    from public.users u
   where lower(btrim(u.email)) = 'campkjh@nate.com'
     and u.id ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
  on conflict (id) do nothing;

-- 읽음 백필(00369 와 같은 뜻) — 사내 계정 전원 × 기본 방 = 지금 읽음
insert into office.office_chat_reads (room_id, member_id, last_read_at)
  select '00000000-0000-0000-0000-0000000000c1'::uuid, m.id, now() from office.office_members m
  on conflict (room_id, member_id) do nothing;

commit;
